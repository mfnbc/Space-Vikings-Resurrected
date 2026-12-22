extends RefCounted  # gdlint: ignore=max-public-methods
## One shared government as a game for four seats, who take it by force, at court, or with money. No Node, no screen, no
## autoload; one seeded RandomNumberGenerator, so the same seed and the same choices give the same history. The government
## itself (power, claim, prestige, drift) is scripts/rules/government_rules.gd. Every constant is a first guess. The bots
## are in court_bots.gd.
##
## A round has three calls:
## 1. give_orders: what each seat pays each other seat and gives to public works every round until changed, and at most one
##    deal a seat, for this round: "back me if I strike X, and I pay you Y if it succeeds". No call, nothing new.
## 2. apply_round: one action a seat, and whom it backs. In order: costs are paid; war, if it comes; court; strikes; the
##    figurehead's assertion; the ruler's usurpation or replacement; what the shut out lose; drift, the growing used, and
##    income.
## 3. settle, only if somebody now owes for a deal: he pays or breaks his word. Then the standing payments and public works.
##
## Two rules on trial, each switched on in setup() and off if it is not named:
## - "spoils": who declared for a striker shares what his strike takes, the striker and they by their force. Who merely joins
##   him (see strike_chance) gets nothing. The striker alone bears the loss of a failure.
## - "posts": the ruler decides in his orders which other seats hold a post, until he decides again. A seat without one loses
##   a part of all it has every round to those with one, and commands no war. The fewer hold posts, the less productive the
##   people become. When somebody else comes to rule, everybody has a post again, and nobody loses anything in that round.
##
## Who may know what: payments and deals are known to the two they concern, a treasury to its owner. Whom a seat backs is
## known when the round is over, and public works, posts, trust and a broken word to all. A player or a bot is shown view(), his
## legal_actions() and told(), never the state.
##
## How clashes end:
## - Who rules, who commands and every chance are fixed as the round opens. Only the size of what changes hands follows from
##   what the earlier steps left.
## - All strikes land at once, on the shares as they stood before the first of them. Three of them and a failure of his
##   own cost a man all he has and no more.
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
const HEIR_CLAIM := 0.2
## The part of a fallen man's shares that is scattered.
const HEIR_LOSS := 0.5
## No outside authority blesses anybody in this game.
const SANCTION := 0.0

## How far the target must stand above the next man for everybody to join against him.
const CLEAR := 0.5

## Backing nobody.
const NOBODY := -1
## What breaking his word costs a man of the trust others have in him, which is 1 at first, and what he regains in a round.
const TRUST_LOST := 0.25
const TRUST_REGAINED := 0.01
## How much of the revenue comes from the people of a planet and not from belts and depots, 0 to 1.
const LAND := 0.5
## How productive the people become without public works, how much more by all the works of a round, and how far they move
## there in a round. They open at 1, the most.
const NEGLECTED := 0.4
const WORKS_GAIN := 3.0
const WORKS_PACE := 0.05
## The part of each of its shares a seat without a post loses in a round, and the part of the productivity to come that is
## lost with each such seat.
const OUT_LOSS := 0.05
const OUT_WASTE := 0.15
## The rules on trial.
const RULES := {"spoils": false, "posts": false}

## {"seed", "round" (played so far), "threat", "land", "productivity", "government" (a GovernmentRules state), "rules" (as
## RULES)}, by seat
## {"treasury", "trust", "last" (the id of its last action), "backed" (whom it backed then), "works" (a round), "pays" (a
## round, to each seat), "got" (what came of that last round, from each seat), "deal" ({} or {"to", "target", "pay"}),
## "asked" (its deal of last round), "posts" (whether it holds one)}, and "owed" (the deals to settle, {"seat", "to", "target", "pay"} each).
var state: Dictionary = {}
var rng := RandomNumberGenerator.new()


func setup(seed_value: int, threat: float = THREAT, land: float = LAND, rules: Dictionary = {}) -> void:
	rng.seed = seed_value
	state = {
		"seed": seed_value, "round": 0, "threat": threat, "land": land, "productivity": 1.0,
		"government": GovernmentRules.new_state(),
		"treasury": _each(START_TREASURY), "trust": _each(1.0), "last": _each("quiet"), "backed": _each(NOBODY),
		"works": _each(0.0), "pays": _each(_each(0.0)), "got": _each(_each(0.0)), "deal": _each({}), "asked": _each({}),
		"owed": [], "rules": RULES.merged(rules, true), "posts": _each(true),
	}


func is_over() -> bool:
	return state.round >= ROUNDS


## What a seat knows, beyond its menu: what is public, and of the secrets only its own and those it shares: "treasury",
## "pays" and "gets" (a round, to and from each seat), "got" (what came of "gets" last round), "deal" and "asked" (its own
## of this round and the last), "offers" (the deals offered to it, {"from", "target", "pay"} each).
func view(seat: int) -> Dictionary:
	var offers: Array[Dictionary] = []
	for other in SEATS:
		var deal: Dictionary = state.deal[other]
		if not deal.is_empty() and deal.to == seat:
			offers.append({"from": other, "target": deal.target, "pay": deal.pay})
	return {
		"seat": seat, "round": state.round, "threat": state.threat, "land": state.land, "productivity": state.productivity,
		"government": state.government.duplicate(true), "trust": state.trust.duplicate(), "last": state.last.duplicate(),
		"backed": state.backed.duplicate(), "works": state.works.duplicate(),
		"treasury": state.treasury[seat], "pays": state.pays[seat].duplicate(),
		"gets": state.pays.map(func(row: Array) -> float: return row[seat]), "got": state.got[seat].duplicate(),
		"deal": state.deal[seat].duplicate(), "asked": state.asked[seat].duplicate(), "offers": offers,
		"rules": state.rules.duplicate(), "posts": state.posts.duplicate(),
	}


## The events of a round as a seat may know them: only its own payments, and of a deal kept only its own.
static func told(events: Array[Dictionary], seat: int) -> Array[Dictionary]:
	var known: Array[Dictionary] = []
	for event in events:
		if event.type == "payments":
			var got: Array = event.paid.map(func(row: Array) -> float: return row[seat])
			known.append({"type": "payments", "gave": event.paid[seat], "got": got, "works": event.works, "short": event.short[seat]})
		elif event.type != "promise" or seat in [event.seat, event.to]:
			known.append(event)
		elif not event.kept:
			known.append({"type": "promise", "seat": event.seat, "to": event.to, "kept": false})
	return known


## Takes the orders of all seats: {"pays" (one a seat), "works", "deal"} each, and "posts" (whether each seat holds one) from
## the ruler if that rule is on, where what is left out stays as it was.
## Returns nothing, or one "illegal" event (seat, id: what is wrong) if any is refused, and then changes nothing.
func give_orders(orders: Array) -> Array[Dictionary]:
	for seat in SEATS:
		var wrong := _wrong_order(seat, orders[seat]) if orders.size() == SEATS else "orders"
		if wrong != "":
			return [{"type": "illegal", "seat": seat, "id": wrong}]
	for seat in SEATS:
		state.pays[seat].assign(orders[seat].get("pays", state.pays[seat]))
		state.works[seat] = orders[seat].get("works", state.works[seat])
		state.deal[seat] = orders[seat].get("deal", state.deal[seat]).duplicate()
		state.posts = orders[seat].get("posts", state.posts).duplicate()
	return []


## What is wrong with an order, or "". A deal must be one the seat can pay after the strike, whatever else it pays.
func _wrong_order(seat: int, order: Dictionary) -> String:
	if is_over() or not state.owed.is_empty():
		return "orders"
	var pays: Array = order.get("pays", state.pays[seat])
	if pays.size() != SEATS or pays[seat] != 0.0 or pays.any(func(pay: float) -> bool: return not (pay >= 0.0 and is_finite(pay))):
		return "pays"
	var works: float = order.get("works", 0.0)
	if not (works >= 0.0 and is_finite(works)):
		return "works"
	if order.has("posts") and not _may_post(seat, order.posts):
		return "posts"
	var deal: Dictionary = order.get("deal", {})
	if deal.is_empty():
		return ""
	var seats := range(SEATS)
	if not (deal.to in seats and deal.target in seats) or deal.to == seat or deal.target in [seat, deal.to]:
		return "deal"
	return "" if deal.pay > 0.0 and deal.pay <= most_to_offer(state.treasury[seat]) else "deal"


## Whether a seat may decide on the posts like this: only the ruler may, and he keeps his own.
func _may_post(seat: int, posts: Array) -> bool:
	if not state.rules.posts or GovernmentRules.ruler(state.government, state.threat) != seat:
		return false
	return posts.size() == SEATS and posts.all(func(post: Variant) -> bool: return post is bool) and posts[seat]


## The most a seat with this treasury can offer in a deal.
static func most_to_offer(treasury: float) -> float:
	return maxf(treasury - COST.strike, 0.0)


## The menu of a seat now: {"id", "kind", "label", "cost"}, with "target" where there is one, "chance" (of success)
## where something is rolled, and for lead "war_chance" too, as its chance only counts if war comes. The chance of a strike is
## the one if nobody backs anybody, and "worst" and "best" are what the others can make of it. Empty when over.
func legal_actions(seat: int) -> Array[Dictionary]:
	var menu: Array[Dictionary] = []
	if is_over() or seat < 0 or seat >= SEATS:
		return menu
	var government: Dictionary = state.government
	var ruling := GovernmentRules.ruler(government, state.threat)
	_offer(menu, seat, "quiet", "Stay quiet")
	if state.posts[seat]:
		_offer(menu, seat, "lead", "Offer to command, if war comes", {"chance": WAR_WON, "war_chance": state.threat})
	_offer(menu, seat, "court", "Stay at court and win appointments")
	for target in SEATS:
		if target != seat:
			_offer(menu, seat, "strike", "Strike at " + NAMES[target], {
				"target": target, "chance": strike_chance(government, seat, target, state.threat),
				# With all the others against him he has his own force, and with all behind him all but the target's.
				"worst": government.actors[seat].force, "best": 1.0 - government.actors[target].force,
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


## Plays a round of one {"action" (an id of the menu), "backs" (another seat or NOBODY)} a seat and returns its events. Each
## is {"type", ...}: "illegal" (seat, id), "offer" (seats: who offered to command), "war" (seat, offered, won, fell), "court"
## (seats, away), "strike", "assert" and "usurp" (seat, target, chance, won), "replace" (seat, target), "void" (seat, id),
## "posts" (seat: who rules, out: who lost for having no post, or nobody if all just got theirs back), "income" (earned) and
## what settle() adds. A strike has its real chance, "backers", "defenders" and "swung" (whether it
## would have ended otherwise without them). An illegal choice refuses the whole round and changes nothing. If state.owed
## is not empty afterward, the round waits for settle().
func apply_round(choices: Array) -> Array[Dictionary]:
	var chosen: Array[Dictionary] = []
	for seat in SEATS:
		var action := {}
		if choices.size() == SEATS and state.owed.is_empty() and choices[seat].backs in range(NOBODY, SEATS) and choices[seat].backs != seat:
			action = find(legal_actions(seat), choices[seat].action)
		if action.is_empty():
			return [{"type": "illegal", "seat": seat, "id": choices[seat].action if seat < choices.size() else ""}]
		chosen.append(action)
	for seat in SEATS:
		state.treasury[seat] -= chosen[seat].cost
		state.last[seat] = choices[seat].action
		state.backed[seat] = choices[seat].backs
	var events: Array[Dictionary] = []
	var away := _who(chosen, "lead")
	var opening: Dictionary = state.government.duplicate(true)
	if not _play_war(away, events):
		# Who offered to command is only away if war came.
		away = []
	_play_court(_who(chosen, "court"), away, events)
	var strikes := _roll_strikes(chosen, opening)
	end_strikes(state.government, strikes, state.rules.spoils)
	events.append_array(strikes)
	_play_office(chosen, events)
	var ruled := GovernmentRules.ruler(opening, state.threat)
	_play_posts(ruled, events)
	GovernmentRules.drift(state.government)
	GovernmentRules.grow_used(state.government, state.threat)
	_open_posts(ruled, events)
	_pay(events)
	_find_owed(strikes)
	if state.owed.is_empty():
		_finish([], events)
	return events


## Ends a round in which somebody owes for a deal: for each of state.owed, whether it is paid. Adds "promise" (seat, to, pay,
## kept) for each and "payments" (paid: by seat to each seat, works, short: who could not pay all he ordered).
func settle(kept: Array) -> Array[Dictionary]:
	if state.owed.is_empty() or kept.size() != state.owed.size():
		return [{"type": "illegal", "seat": NOBODY, "id": "settle"}]
	var events: Array[Dictionary] = []
	_finish(kept, events)
	return events


## The action of a menu with this id, or an empty one.
static func find(menu: Array[Dictionary], id: String) -> Dictionary:
	for action in menu:
		if action.id == id:
			return action
	return {}


## Who commands a war: the holder if he offered, else the strongest who did, the first of equals, else the general. Without a
## post nobody is general: then it is the strongest but the holder of those with one, or the holder if there is no other.
static func commander(government: Dictionary, offered: Array[int], posts: Array = [true, true, true, true]) -> int:
	if offered.is_empty():
		if not posts.has(false):
			return GovernmentRules.general(government)
		for seat in SEATS:
			if posts[seat] and seat != government.holder:
				offered = offered + ([seat] as Array[int])
		if offered.is_empty():
			return government.holder
	if offered.has(government.holder):
		return government.holder
	var best := offered[0]
	for seat in offered:
		if government.actors[seat].force > government.actors[best].force:
			best = seat
	return best


## The chance of a strike when each seat backs whom "backs" says. Of the two seats that are neither striker nor target, who
## backs one of them is with him with all his force, and any other joins the striker, whatever he chose himself, as far as
## the target stands clear of the stronger of the two.
static func strike_chance(
	government: Dictionary, seat: int, target: int, threat: float, backs: Array = [NOBODY, NOBODY, NOBODY, NOBODY]
) -> float:
	var next := 0.0
	for i in SEATS:
		if i != seat and i != target:
			next = maxf(next, GovernmentRules.power(government, i, threat))
	var joining := clampf((GovernmentRules.power(government, target, threat) - next) / CLEAR, 0.0, 1.0)
	var against: float = government.actors[target].force
	var mustered: float = government.actors[seat].force
	for i in SEATS:
		if i != seat and i != target:
			var force: float = government.actors[i].force
			if backs[i] == target:
				against += force
			else:
				mustered += force if backs[i] == seat else joining * force
	return mustered / (mustered + against) if mustered > 0.0 else 0.0


## What the whole revenue is now, of which each seat gets its share.
static func pool(government: Dictionary, land: float, productivity: float) -> float:
	return GovernmentRules.surplus(accepted(government)) * ((1.0 - land) + land * productivity)


## The productivity that this much of public works a round leads to in the end, with these posts held.
static func productivity_for(works: float, posts: Array = [true, true, true, true]) -> float:
	return minf(NEGLECTED + WORKS_GAIN * works, 1.0) * staffed(posts)


## The part of the productivity to come that is left with these posts held: 1 with all four, 0.55 with the ruler's alone.
static func staffed(posts: Array) -> float:
	return 1.0 - OUT_WASTE * posts.count(false)


## How far people accept the man in the office.
static func accepted(government: Dictionary) -> float:
	return GovernmentRules.name_of(government.actors[government.holder].claim, government.prestige)


## The outcome of a war. A commander who falls leaves an heir in his seat, and in the office if he held it.
static func end_war(government: Dictionary, seat: int, won: bool, fell: bool) -> void:
	if won:
		GovernmentRules.fight_war(government, seat)
		return
	var man: Dictionary = government.actors[seat]
	scatter(government, government.duplicate(true), seat, "force", minf(WAR_LOSS, man.force))
	if fell:
		var before := government.duplicate(true)
		for kind in GovernmentRules.KINDS:
			scatter(government, before, seat, kind, HEIR_LOSS * man[kind])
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


## The outcome of all the strikes of a round, each {"seat", "target", "won"}, on the shares as they stood before them. Where
## "won" is a chance and not yet true or false, what is expected to change hands does. If spoils are shared, a strike's
## "backers" have their part of what it takes, and none of the loss.
static func end_strikes(government: Dictionary, strikes: Array[Dictionary], shared: bool = false) -> void:
	var before := government.duplicate(true)
	for strike in strikes:
		var won := float(strike.won)
		var parts := spoils(before, strike.seat, strike.backers if shared else [])
		for kind in GovernmentRules.KINDS:
			if won > 0.0:
				var taken: float = won * STRUCK * before.actors[strike.target][kind]
				for seat in SEATS:
					if parts[seat] > 0.0:
						_move(government, strike.target, seat, kind, parts[seat] * taken)
			if won < 1.0:
				scatter(government, before, strike.seat, kind, (1.0 - won) * STRUCK * before.actors[strike.seat][kind])


## The part each seat has of what a strike takes, if these backers share it with the striker: by force, or all the striker's
## if none of them has any.
static func spoils(government: Dictionary, striker: int, backers: Array) -> Array[float]:
	var sharing: Array = [striker] + backers
	var whole := 0.0
	for seat: int in sharing:
		whole += government.actors[seat].force
	var parts: Array[float] = []
	for seat in SEATS:
		var alone := 1.0 if seat == striker else 0.0
		parts.append((government.actors[seat].force / whole if whole > 0.0 else alone) if sharing.has(seat) else 0.0)
	return parts


## A round without a post: each such seat loses a part of all it has to those with one, by their force, or equally if they
## have none.
static func keep_out(government: Dictionary, posts: Array) -> void:
	var before := government.duplicate(true)
	var whole := 0.0
	for seat in SEATS:
		whole += before.actors[seat].force if posts[seat] else 0.0
	for out in SEATS:
		if posts[out]:
			continue
		for seat in SEATS:
			if posts[seat]:
				var part: float = before.actors[seat].force / whole if whole > 0.0 else 1.0 / posts.count(true)
				for kind in GovernmentRules.KINDS:
					_move(government, out, seat, kind, part * OUT_LOSS * before.actors[out][kind])


## A pliant man in the holder's place. He keeps the shares of the old one.
static func end_replacement(government: Dictionary) -> void:
	government.actors[government.holder].claim = GovernmentRules.PLIANT_CLAIM
	government.prestige = maxf(government.prestige - GovernmentRules.PRESTIGE_LOST, 0.0)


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


## Whether war came.
func _play_war(offered: Array[int], events: Array[Dictionary]) -> bool:
	if not offered.is_empty():
		events.append({"type": "offer", "seats": offered})
	if rng.randf() >= state.threat:
		return false
	var seat := commander(state.government, offered, state.posts)
	var won := rng.randf() < WAR_WON
	var fell := not won and rng.randf() < WAR_FALL
	end_war(state.government, seat, won, fell)
	events.append({"type": "war", "seat": seat, "offered": offered.has(seat), "won": won, "fell": fell})
	return true


func _play_court(present: Array[int], away: Array[int], events: Array[Dictionary]) -> void:
	if present.is_empty():
		return
	hold_court(state.government, present, away)
	events.append({"type": "court", "seats": present, "away": away})


func _roll_strikes(chosen: Array[Dictionary], opening: Dictionary) -> Array[Dictionary]:
	var strikes: Array[Dictionary] = []
	for seat in _who(chosen, "strike"):
		var target: int = chosen[seat].target
		var others := range(SEATS).filter(func(i: int) -> bool: return i != seat and i != target)
		var chance := strike_chance(opening, seat, target, state.threat, state.backed)
		var roll := rng.randf()
		strikes.append({
			"type": "strike", "seat": seat, "target": target, "chance": chance, "won": roll < chance,
			"backers": others.filter(func(i: int) -> bool: return state.backed[i] == seat),
			"defenders": others.filter(func(i: int) -> bool: return state.backed[i] == target),
			"swung": (roll < chance) != (roll < chosen[seat].chance),
		})
	return strikes


## The figurehead's move, then the ruler's.
func _play_office(chosen: Array[Dictionary], events: Array[Dictionary]) -> void:
	var asserted := {}
	for seat in _who(chosen, "assert"):
		asserted = _roll(chosen[seat], seat)
		GovernmentRules.end_assertion(state.government, asserted.target, asserted.won)
		events.append(asserted)
	for seat in _who(chosen, "usurp"):
		if asserted.get("won", false):
			events.append({"type": "void", "seat": seat, "id": "usurp"})
			continue
		var usurped := _roll(chosen[seat], seat)
		GovernmentRules.end_usurpation(state.government, seat, SANCTION, usurped.won)
		events.append(usurped)
	for seat in _who(chosen, "replace"):
		if not asserted.is_empty():
			events.append({"type": "void", "seat": seat, "id": "replace"})
			continue
		end_replacement(state.government)
		events.append({"type": "replace", "seat": seat, "target": chosen[seat].target})


## What the shut out lose, unless the man who ruled as the round opened has fallen.
func _play_posts(ruled: int, events: Array[Dictionary]) -> void:
	_open_posts(ruled, events)
	if state.posts.has(false):
		keep_out(state.government, state.posts)
		events.append({"type": "posts", "seat": ruled, "out": range(SEATS).filter(func(seat: int) -> bool: return not state.posts[seat])})


## Everybody has a post once somebody else rules.
func _open_posts(ruled: int, events: Array[Dictionary]) -> void:
	var ruling := GovernmentRules.ruler(state.government, state.threat)
	if state.posts.has(false) and ruling != ruled:
		state.posts = _each(true)
		events.append({"type": "posts", "seat": ruling, "out": []})


## The event of a move with a chance, decided.
func _roll(action: Dictionary, seat: int) -> Dictionary:
	return {
		"type": action.kind, "seat": seat, "target": action.target, "chance": action.chance, "won": rng.randf() < action.chance,
	}


func _pay(events: Array[Dictionary]) -> void:
	var whole := pool(state.government, state.land, state.productivity)
	var earned: Array[float] = []
	for seat in SEATS:
		earned.append(state.government.actors[seat].revenue * whole)
		state.treasury[seat] += earned[seat]
	events.append({"type": "income", "earned": earned})


## Owed is a deal whose strike succeeded, to a seat that backed it.
func _find_owed(strikes: Array[Dictionary]) -> void:
	for strike in strikes:
		var deal: Dictionary = state.deal[strike.seat]
		if strike.won and not deal.is_empty() and deal.target == strike.target and strike.backers.has(deal.to):
			state.owed.append({"seat": strike.seat, "to": deal.to, "target": deal.target, "pay": deal.pay})


func _finish(kept: Array, events: Array[Dictionary]) -> void:
	for seat in SEATS:
		state.trust[seat] = minf(state.trust[seat] + TRUST_REGAINED, 1.0)
	for i in state.owed.size():
		var owed: Dictionary = state.owed[i]
		if kept[i]:
			state.treasury[owed.seat] -= owed.pay
			state.treasury[owed.to] += owed.pay
		else:
			state.trust[owed.seat] = maxf(state.trust[owed.seat] - TRUST_LOST, 0.0)
		events.append({"type": "promise", "seat": owed.seat, "to": owed.to, "pay": owed.pay, "kept": kept[i]})
	_play_payments(events)
	state.owed = []
	state.asked = state.deal
	state.deal = _each({})
	state.round += 1


## The standing payments and public works, all at once: nobody can pay out of what he is only now paid. Who cannot pay it
## all pays the same part of each.
func _play_payments(events: Array[Dictionary]) -> void:
	var paid := []
	var works: Array[float] = []
	var short: Array[bool] = []
	for seat in SEATS:
		var due: float = state.works[seat] + _sum(state.pays[seat])
		short.append(due > state.treasury[seat])
		var part: float = state.treasury[seat] / due if short[seat] else 1.0
		works.append(part * state.works[seat])
		paid.append(state.pays[seat].map(func(pay: float) -> float: return part * pay))
	for seat in SEATS:
		# Rounding must not leave a treasury below nothing.
		state.treasury[seat] = maxf(state.treasury[seat] - works[seat] - _sum(paid[seat]), 0.0)
	for seat in SEATS:
		state.got[seat] = paid.map(func(row: Array) -> float: return row[seat])
		state.treasury[seat] += _sum(state.got[seat])
	state.productivity = lerpf(state.productivity, productivity_for(_sum(works), state.posts), WORKS_PACE)
	events.append({"type": "payments", "paid": paid, "works": works, "short": short})


static func _sum(numbers: Array) -> float:
	return numbers.reduce(func(sum: float, number: float) -> float: return sum + number, 0.0)


## One of these a seat.
static func _each(value: Variant) -> Array:
	return range(SEATS).map(func(_seat: int) -> Variant: return value.duplicate(true) if value is Array or value is Dictionary else value)


## Moves an amount of a kind, at most what is there: rounding must not leave a share below nothing.
static func _move(government: Dictionary, from: int, to: int, kind: String, amount: float) -> void:
	var moved := minf(amount, government.actors[from][kind])
	government.actors[from][kind] -= moved
	government.actors[to][kind] += moved


## Spreads an amount of a seat's share over the others in proportion to what they had before, equally if they had nothing. A
## negative amount is taken from them.
static func scatter(government: Dictionary, before: Dictionary, seat: int, kind: String, amount: float) -> void:
	var others: float = 0.0
	for i in SEATS:
		others += before.actors[i][kind] if i != seat else 0.0
	for i in SEATS:
		if i != seat:
			var part: float = before.actors[i][kind] / others if others > 0.0 else 1.0 / (SEATS - 1)
			_move(government, seat, i, kind, amount * part)
