extends RefCounted
## One shared government as a game for four seats: each round every seat picks one action in secret, then all resolve in
## a fixed order. No Node, no screen, no autoload; one seeded RandomNumberGenerator, so the same seed and the same
## choices give the same history. The government itself (power, claim, prestige, drift) is scripts/rules/government_rules.gd.
## Every constant is a first guess.
##
## A round, in order: costs are paid; war, if it comes; court; strikes; the figurehead's assertion; the ruler's usurpation
## or replacement; then drift, the growing used, and income. How clashes end:
## - Who rules, who commands and every chance are fixed as the round opens, so the chance on the menu is the chance rolled.
##   Only the size of what changes hands follows from what the earlier steps left.
## - All strikes land at once, on the shares as they stood before the first of them.
## - A holder who wins his assertion stops the ruler's usurpation or replacement in the same round. After an assertion
##   lost, a usurpation goes on against the new man, and a replacement is void, as he is one already.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_court_core.tscn

const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

const SEATS := 4
const NAMES: Array[String] = ["A", "B", "C", "D"]
const ROUNDS := 100
## The chance of a war in a round.
const THREAT := 0.2
## What a seat opens with: nothing can be paid for before the first income otherwise.
const START_TREASURY := 0.1
const COST := {"quiet": 0.0, "lead": 0.02, "court": 0.02, "strike": 0.05, "assert": 0.05, "usurp": 0.05, "replace": 0.05}

const WAR_WON := 0.7
## The force a commander loses by a lost war, and the chance that he falls in it.
const WAR_LOSS := 0.10
const WAR_FALL := 0.2
## The part of his appointments a man loses to those at court for being away, and to those who court anybody.
const ABSENCE := 0.05
const COURTED := 0.05
const COURT_CLAIM := 0.01
## The part of the target's shares a strike takes, or of his own the striker loses.
const STRUCK := 0.25
## The fair share of power: nobody combines against a man who has no more.
const FAIR := 0.25
const HEIR_CLAIM := 0.2
## The part of a fallen man's shares that is scattered.
const HEIR_LOSS := 0.5
## No outside authority blesses anybody in this game.
const SANCTION := 0.0

const STYLES: Array[String] = ["soldier", "courtier", "quiet", "usurper", "balancer", "schemer"]
## The chance above which a bot dares a gamble its style calls for.
const DARES := 0.5
## How many rounds of income a schemer counts a share for. An assumption about the schemer, not a rule of the game.
const SIGHT := 10

## {"seed", "round" (played so far), "threat", "treasury" (one a seat), "government" (a GovernmentRules state)}.
var state: Dictionary = {}
var rng := RandomNumberGenerator.new()


func setup(seed_value: int, threat: float = THREAT) -> void:
	rng.seed = seed_value
	var treasury: Array[float] = []
	treasury.resize(SEATS)
	treasury.fill(START_TREASURY)
	state = {
		"seed": seed_value, "round": 0, "threat": threat, "treasury": treasury, "government": GovernmentRules.new_state(),
	}


func is_over() -> bool:
	return state.round >= ROUNDS


## The menu of a seat now: {"id", "kind", "label", "cost"}, with "target" where there is one, "chance" (of success)
## where something is rolled, and for lead "war_chance" too, as its chance only counts if war comes. Empty when over.
func legal_actions(seat: int) -> Array[Dictionary]:
	var menu: Array[Dictionary] = []
	if is_over() or seat < 0 or seat >= SEATS:
		return menu
	var government: Dictionary = state.government
	var ruling := GovernmentRules.ruler(government, state.threat)
	_offer(menu, seat, "quiet", "Stay quiet")
	_offer(menu, seat, "lead", "Offer to command, if war comes", {"chance": WAR_WON, "war_chance": state.threat})
	_offer(menu, seat, "court", "Stay at court and win appointments")
	for target in SEATS:
		if target != seat:
			_offer(menu, seat, "strike", "Strike at " + NAMES[target], {
				"target": target, "chance": strike_chance(government, seat, target, state.threat),
			})
	if ruling == government.holder:
		return menu
	if seat == government.holder:
		_offer(menu, seat, "assert", "Assert yourself against " + NAMES[ruling], {
			"target": ruling, "chance": GovernmentRules.assert_chance(government, state.threat),
		})
	elif seat == ruling:
		_offer(menu, seat, "usurp", "Take the office from " + NAMES[government.holder], {
			"target": government.holder, "chance": GovernmentRules.usurp_chance(government, seat, SANCTION),
		})
		_offer(menu, seat, "replace", "Put a pliant holder in the place of " + NAMES[government.holder], {
			"target": government.holder,
		})
	return menu


## Plays a round of one action id a seat and returns its events. Each is {"type", ...}: "illegal" (seat, id), "offer"
## (seats), "war" (seat, offered, won, fell), "court" (seats, away), "strike", "assert" and "usurp" (seat, target,
## chance, won), "replace" (seat, target), "void" (seat, id) and "income" (earned). An illegal choice refuses the whole
## round and changes nothing.
func apply_round(choices: Array) -> Array[Dictionary]:
	var chosen: Array[Dictionary] = []
	for seat in SEATS:
		var action := find(legal_actions(seat), choices[seat]) if seat < choices.size() else {}
		if action.is_empty() or choices.size() != SEATS:
			return [{"type": "illegal", "seat": seat, "id": choices[seat] if seat < choices.size() else ""}]
		chosen.append(action)
	for seat in SEATS:
		state.treasury[seat] -= chosen[seat].cost
	var events: Array[Dictionary] = []
	var away := _who(chosen, "lead")
	_play_war(away, events)
	_play_court(_who(chosen, "court"), away, events)
	_play_strikes(chosen, events)
	_play_office(chosen, events)
	GovernmentRules.drift(state.government)
	GovernmentRules.grow_used(state.government, state.threat)
	_pay(events)
	state.round += 1
	return events


## The action of a menu with this id, or an empty one.
static func find(menu: Array[Dictionary], id: String) -> Dictionary:
	for action in menu:
		if action.id == id:
			return action
	return {}


## Who commands a war: the holder if he offered, else the strongest who did, the first of equals, else the general.
static func commander(government: Dictionary, offered: Array[int]) -> int:
	if offered.is_empty():
		return GovernmentRules.general(government)
	if offered.has(government.holder):
		return government.holder
	var best := offered[0]
	for seat in offered:
		if government.actors[seat].force > government.actors[best].force:
			best = seat
	return best


## The chance of a strike. The two seats that are neither striker nor target join, whatever they chose themselves, as
## far as the target stands above a fair share of power.
static func strike_chance(government: Dictionary, seat: int, target: int, threat: float) -> float:
	var joining := clampf((GovernmentRules.power(government, target, threat) - FAIR) / (1.0 - FAIR), 0.0, 1.0)
	var against: float = government.actors[target].force
	var mustered: float = government.actors[seat].force
	mustered += joining * maxf(1.0 - against - mustered, 0.0)
	return mustered / (mustered + against) if mustered > 0.0 else 0.0


## How far people accept the man in the office.
static func accepted(government: Dictionary) -> float:
	return GovernmentRules.name_of(government.actors[government.holder].claim, government.prestige)


## The outcome of a war. A commander who falls leaves an heir in his seat, and in the office if he held it.
static func end_war(government: Dictionary, seat: int, won: bool, fell: bool) -> void:
	if won:
		GovernmentRules.fight_war(government, seat)
		return
	var man: Dictionary = government.actors[seat]
	_scatter(government, government.duplicate(true), seat, "force", minf(WAR_LOSS, man.force))
	if fell:
		var before := government.duplicate(true)
		for kind in GovernmentRules.KINDS:
			_scatter(government, before, seat, kind, HEIR_LOSS * man[kind])
		man.claim = HEIR_CLAIM


## Those at court split a part of what each other seat has in appointments, and a further part of what the absent have.
static func hold_court(government: Dictionary, present: Array[int], away: Array[int]) -> void:
	var had: Array = government.actors.map(func(actor: Dictionary) -> float: return actor.appointments)
	for courtier in present:
		for seat in SEATS:
			if seat != courtier:
				var part := COURTED + (ABSENCE if away.has(seat) else 0.0)
				_move(government, seat, courtier, "appointments", had[seat] * part / present.size())
		var man: Dictionary = government.actors[courtier]
		man.claim = minf(man.claim + COURT_CLAIM, 1.0)


## The outcome of all the strikes of a round, each {"seat", "target", "won"}, on the shares as they stood before them.
static func end_strikes(government: Dictionary, strikes: Array[Dictionary]) -> void:
	var before := government.duplicate(true)
	for strike in strikes:
		for kind in GovernmentRules.KINDS:
			if strike.won:
				_move(government, strike.target, strike.seat, kind, STRUCK * before.actors[strike.target][kind])
			else:
				_scatter(government, before, strike.seat, kind, STRUCK * before.actors[strike.seat][kind])


## What a bot of this style picks for a seat. It reads the open state and the seat's own menu, as a player does, and
## never the other choices or the dice.
func policy(style: String, seat: int) -> String:
	var menu := legal_actions(seat)
	match style:
		"soldier":
			return _first(menu, ["lead"])
		"courtier":
			return _first(menu, ["court"])
		"usurper":
			for id: String in ["usurp", "assert"]:
				if find(menu, id).get("chance", 0.0) > DARES:
					return id
			return _first(menu, ["lead"])
		"balancer":
			# He leaves a government alone in which he himself is the most powerful.
			var strike := "strike:%d" % GovernmentRules.ruler(state.government, state.threat)
			return strike if find(menu, strike).get("chance", 0.0) > DARES else _first(menu, ["court"])
		"schemer":
			return _scheme(menu, seat)
	return "quiet"


## The first of these actions the seat can afford, else quiet.
static func _first(menu: Array[Dictionary], ids: Array[String]) -> String:
	for id in ids:
		if not find(menu, id).is_empty():
			return id
	return "quiet"


## The action with the best expected worth after it, less its cost, if the others all stayed quiet.
func _scheme(menu: Array[Dictionary], seat: int) -> String:
	var best := "quiet"
	var most := _worth(state.government, seat)
	for action in menu:
		var expected: float = -action.cost
		for prospect: Array in _prospects(action, seat):
			expected += prospect[0] * _worth(prospect[1], seat)
		if expected > most + 1e-9:
			most = expected
			best = action.id
	return best


## What a government is worth to a seat: the kinds drift into each other, so any share counts as a third of revenue,
## for the rounds the schemer looks ahead.
func _worth(government: Dictionary, seat: int) -> float:
	var actor: Dictionary = government.actors[seat]
	var share: float = (actor.force + actor.revenue + actor.appointments) / 3.0
	return share * GovernmentRules.surplus(accepted(government)) * mini(SIGHT, ROUNDS - state.round)


## What may come of an action alone: [chance, the government after it] each.
func _prospects(action: Dictionary, seat: int) -> Array:
	var now: Dictionary = state.government
	var after := func(change: Callable) -> Dictionary:
		var copy := now.duplicate(true)
		change.call(copy)
		return copy
	match action.kind:
		"lead":
			if commander(now, []) == seat:
				# He would command anyway, so the offer buys nothing.
				return [[1.0, now]]
			var lost: float = state.threat * (1.0 - WAR_WON)
			return [
				[1.0 - state.threat, now],
				[state.threat * WAR_WON, after.call(func(to: Dictionary) -> void: end_war(to, seat, true, false))],
				[lost * (1.0 - WAR_FALL), after.call(func(to: Dictionary) -> void: end_war(to, seat, false, false))],
				[lost * WAR_FALL, after.call(func(to: Dictionary) -> void: end_war(to, seat, false, true))],
			]
		"court":
			return [[1.0, after.call(func(to: Dictionary) -> void: hold_court(to, [seat], []))]]
		"strike", "assert", "usurp":
			var won: Dictionary = after.call(func(to: Dictionary) -> void: _end_move(to, action, seat, true))
			var failed: Dictionary = after.call(func(to: Dictionary) -> void: _end_move(to, action, seat, false))
			return [[action.chance, won], [1.0 - action.chance, failed]]
		"replace":
			return [[1.0, after.call(func(to: Dictionary) -> void: GovernmentRules.end_assertion(to, seat, false))]]
	return [[1.0, now]]


static func _end_move(government: Dictionary, action: Dictionary, seat: int, won: bool) -> void:
	match action.kind:
		"strike":
			end_strikes(government, [{"seat": seat, "target": action.target, "won": won}])
		"assert":
			GovernmentRules.end_assertion(government, action.target, won)
		"usurp":
			GovernmentRules.end_usurpation(government, seat, SANCTION, won)


## Puts an action on the menu if the seat can pay for it.
func _offer(menu: Array[Dictionary], seat: int, kind: String, label: String, more: Dictionary = {}) -> void:
	if COST[kind] > state.treasury[seat]:
		return
	var action := {"id": kind, "kind": kind, "label": label, "cost": COST[kind]}
	action.merge(more)
	if kind == "strike":
		action.id = "strike:%d" % more.target
	menu.append(action)


static func _who(chosen: Array[Dictionary], kind: String) -> Array[int]:
	var seats: Array[int] = []
	for seat in chosen.size():
		if chosen[seat].kind == kind:
			seats.append(seat)
	return seats


func _play_war(offered: Array[int], events: Array[Dictionary]) -> void:
	if not offered.is_empty():
		events.append({"type": "offer", "seats": offered})
	if rng.randf() >= state.threat:
		return
	var seat := commander(state.government, offered)
	var won := rng.randf() < WAR_WON
	var fell := not won and rng.randf() < WAR_FALL
	end_war(state.government, seat, won, fell)
	events.append({"type": "war", "seat": seat, "offered": offered.has(seat), "won": won, "fell": fell})


func _play_court(present: Array[int], away: Array[int], events: Array[Dictionary]) -> void:
	if present.is_empty():
		return
	hold_court(state.government, present, away)
	events.append({"type": "court", "seats": present, "away": away})


func _play_strikes(chosen: Array[Dictionary], events: Array[Dictionary]) -> void:
	var strikes: Array[Dictionary] = []
	for seat in _who(chosen, "strike"):
		strikes.append(_roll(chosen[seat], seat))
	end_strikes(state.government, strikes)
	events.append_array(strikes)


## The figurehead's move, then the ruler's.
func _play_office(chosen: Array[Dictionary], events: Array[Dictionary]) -> void:
	var asserted := {}
	for seat in _who(chosen, "assert"):
		asserted = _roll(chosen[seat], seat)
		_end_move(state.government, chosen[seat], seat, asserted.won)
		events.append(asserted)
	for seat in _who(chosen, "usurp"):
		if asserted.get("won", false):
			events.append({"type": "void", "seat": seat, "id": "usurp"})
			continue
		var usurped := _roll(chosen[seat], seat)
		_end_move(state.government, chosen[seat], seat, usurped.won)
		events.append(usurped)
	for seat in _who(chosen, "replace"):
		if not asserted.is_empty():
			events.append({"type": "void", "seat": seat, "id": "replace"})
			continue
		GovernmentRules.end_assertion(state.government, seat, false)
		events.append({"type": "replace", "seat": seat, "target": chosen[seat].target})


## The event of a move with a chance, decided.
func _roll(action: Dictionary, seat: int) -> Dictionary:
	return {
		"type": action.kind, "seat": seat, "target": action.target, "chance": action.chance, "won": rng.randf() < action.chance,
	}


func _pay(events: Array[Dictionary]) -> void:
	var left := GovernmentRules.surplus(accepted(state.government))
	var earned: Array[float] = []
	for seat in SEATS:
		earned.append(state.government.actors[seat].revenue * left)
		state.treasury[seat] += earned[seat]
	events.append({"type": "income", "earned": earned})


## Moves an amount of a kind, at most what is there: rounding must not leave a share below nothing.
static func _move(government: Dictionary, from: int, to: int, kind: String, amount: float) -> void:
	var moved := minf(amount, government.actors[from][kind])
	government.actors[from][kind] -= moved
	government.actors[to][kind] += moved


## Spreads an amount of a seat's share over the others in proportion to what they had before, equally if they had nothing.
static func _scatter(government: Dictionary, before: Dictionary, seat: int, kind: String, amount: float) -> void:
	var others: float = 0.0
	for i in SEATS:
		others += before.actors[i][kind] if i != seat else 0.0
	for i in SEATS:
		if i != seat:
			var part: float = before.actors[i][kind] / others if others > 0.0 else 1.0 / (SEATS - 1)
			_move(government, seat, i, kind, amount * part)
