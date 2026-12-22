extends RefCounted
## The bots of court_core.gd: static functions on what a seat may know, its view and its menu, so a bot cannot cheat.
## Every constant is an assumption about a style and not a rule of the game. A bot answers three questions: orders(), what
## to pay and to offer; choose(), what to do and whom to back; keeps(), whether to pay what it owes for a deal.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_court_core.tscn

const CourtCore = preload("res://scripts/core/court_core.gd")
const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

const STYLES: Array[String] = ["soldier", "courtier", "quiet", "usurper", "balancer", "schemer", "narrow", "wide"]
## What a bot can be forbidden beside the kinds of action.
const ORDERS: Array[String] = ["pay", "works", "deal", "break", "back"]
## The chance above which a bot dares a gamble its style calls for.
const DARES := 0.5
## How many rounds of income a schemer counts a share for.
const SIGHT := 10
## How far above what a rival could pay a bot goes.
const PREMIUM := 1.05
## The part of his income a wide ruler pays each other seat, and the most of it he gives to public works.
const WIDE_PAY := 0.05
const WIDE_WORKS := 0.25
## The part of the target's income a schemer guesses the target pays the man he wants to buy.
const GUESSED_PAY := 0.1
## By what a bot of a fixed style may spare a ruler who paid it last round: "" by nothing, "cost" if the pay was at least what
## a strike costs, "worth" if as much pay in every round ahead is at least what the strike is expected to bring in them.
const SPARES: Array[String] = ["", "cost", "worth"]
## How many deals a round he expects to owe for from now on.
const DEALS := 0.3


## The orders of a bot of this style, all told anew: {"pays", "works", "deal"}.
static func orders(style: String, view: Dictionary, forbidden: String = "") -> Dictionary:
	var order := {"pays": [0.0, 0.0, 0.0, 0.0], "works": 0.0, "deal": {}}
	var ruling: bool = GovernmentRules.ruler(view.government, view.threat) == view.seat
	match style:
		"narrow":
			if ruling:
				order.pays = _pay_the_keys(view)
		"wide":
			if ruling:
				var income := _income(view, view.seat)
				for seat in CourtCore.SEATS:
					order.pays[seat] = WIDE_PAY * income if seat != view.seat else 0.0
				order.works = minf(_missing_works(view), WIDE_WORKS * income)
		"schemer":
			order.pays = _pay_for_defence(view)
			order.works = _works_that_pay(view)
			order.deal = _best_deal(view)
	match forbidden:
		"pay":
			order.pays = [0.0, 0.0, 0.0, 0.0]
		"works":
			order.works = 0.0
		"deal":
			order.deal = {}
	return order


## What a bot of this style does: {"action", "backs"}. A forbidden kind of action is as if it were not on the menu.
## "spares" is one of SPARES.
static func choose(
	style: String, view: Dictionary, menu: Array[Dictionary], forbidden: String = "", spares: String = ""
) -> Dictionary:
	if forbidden != "":
		menu = menu.filter(func(action: Dictionary) -> bool: return action.kind != forbidden)
	return {"action": _act(style, view, menu, spares), "backs": CourtCore.NOBODY if forbidden == "back" else _back(view)}


## Whether a bot pays what it owes for a deal: only a schemer makes any. A broken word costs him what he must offer more for
## the same in each deal until it is forgotten, so what counts is how many rounds are left, and not what he owes.
static func keeps(view: Dictionary, forbidden: String = "") -> bool:
	if forbidden == "break":
		return true
	var trust: float = view.trust[view.seat]
	var lost := minf(CourtCore.TRUST_LOST, trust)
	var dearer := 0.0
	for ahead in range(1, mini(ceili(lost / CourtCore.TRUST_REGAINED), CourtCore.ROUNDS - view.round)):
		var then := minf(trust + ahead * CourtCore.TRUST_REGAINED, 1.0)
		dearer += DEALS * (then / (trust - lost + ahead * CourtCore.TRUST_REGAINED) - 1.0)
	return dearer > 1.0


## Whom a seat backs, of any style: whoever pays it most this round, a deal counted at the trust in the man who offers it
## times the odds that he wins with this seat behind him.
static func _back(view: Dictionary) -> int:
	var worth: Array[float] = []
	for seat in CourtCore.SEATS:
		# Who paid less than he ordered last round is believed no more than he paid.
		var short: bool = view.got[seat] > 0.0 and view.got[seat] < view.gets[seat]
		worth.append(view.got[seat] if short else view.gets[seat])
	for offer: Dictionary in view.offers:
		worth[offer.from] += offer.pay * view.trust[offer.from] * _odds(view, offer.from, offer.target, {view.seat: offer.from})
	var most: float = worth.max()
	return worth.find(most) if most > 0.0 else CourtCore.NOBODY


## The odds of a strike if these seats back these men and nobody else backs anybody.
static func _odds(view: Dictionary, seat: int, target: int, sure: Dictionary) -> float:
	var backs := range(CourtCore.SEATS).map(func(i: int) -> int: return sure.get(i, CourtCore.NOBODY))
	return CourtCore.strike_chance(view.government, seat, target, view.threat, backs, view.exponent)


## The odds of a strike if each seat backs whom it backed last round, but for these.
static func _odds_as_before(view: Dictionary, seat: int, target: int, sure: Dictionary = {}) -> float:
	var backs := range(CourtCore.SEATS).map(func(i: int) -> int: return sure.get(i, view.backed[i]))
	return CourtCore.strike_chance(view.government, seat, target, view.threat, backs, view.exponent)


## What a seat earns a round as things stand.
static func _income(view: Dictionary, seat: int) -> float:
	return view.government.actors[seat].revenue * CourtCore.pool(view.government, view.land, view.productivity)


static func _struck_me(view: Dictionary, seat: int) -> bool:
	return view.last[seat] == "strike:%d" % view.seat


## A little more than a rival could offer a seat for its help against the payer: a round of the rival's income, at the trust
## in him times the odds that he wins with that help. What the rival has saved the payer cannot see.
static func _price(view: Dictionary, key: int) -> float:
	var most := 0.0
	for rival in CourtCore.SEATS:
		if rival != key and rival != view.seat:
			most = maxf(most, _income(view, rival) * view.trust[rival] * _odds(view, rival, view.seat, {key: rival}))
	return PREMIUM * most


## Pays the fewest seats whose force and his own are more than the rest, the strongest first. Nobody pays a man who struck
## at him last round.
static func _pay_the_keys(view: Dictionary) -> Array:
	var actors: Array = view.government.actors
	var pays := [0.0, 0.0, 0.0, 0.0]
	var keys := range(CourtCore.SEATS).filter(func(i: int) -> bool: return i != view.seat and not _struck_me(view, i))
	keys.sort_custom(func(one: int, other: int) -> bool: return actors[one].force > actors[other].force)
	var behind: float = actors[view.seat].force
	for key: int in keys:
		if behind > 0.5:
			break
		pays[key] = _price(view, key)
		behind += actors[key].force
	return pays


## The public works still missing for full productivity, beside what the others gave last round.
static func _missing_works(view: Dictionary) -> float:
	var given := 0.0
	for seat in CourtCore.SEATS:
		given += view.works[seat] if seat != view.seat else 0.0
	return maxf((1.0 - CourtCore.NEGLECTED) / CourtCore.WORKS_GAIN - given, 0.0)


## A schemer pays each seat which, were it behind him, would save him more than its price from those who struck at him last
## round, if they strike again.
static func _pay_for_defence(view: Dictionary) -> Array:
	var pays := [0.0, 0.0, 0.0, 0.0]
	var strikers := range(CourtCore.SEATS).filter(func(seat: int) -> bool: return _struck_me(view, seat))
	for key in CourtCore.SEATS:
		if key == view.seat or strikers.is_empty() or strikers.has(key):
			continue
		var saved := 0.0
		for striker: int in strikers:
			saved += _odds_as_before(view, striker, view.seat, {key: CourtCore.NOBODY})
			saved -= _odds_as_before(view, striker, view.seat, {key: view.seat})
		var price := _price(view, key)
		if saved * _prize(view, view.seat) > price:
			pays[key] = price
	return pays


## A schemer gives what is missing to public works, up to his income, if a standing amount brings him more than it costs by
## the end of the game, his share of the revenue staying as it is. Works are slow, so here he looks that far.
static func _works_that_pay(view: Dictionary) -> float:
	var rounds: int = CourtCore.ROUNDS - view.round
	var pace := 1.0 - CourtCore.WORKS_PACE
	# How many rounds of the full effect he gets: the effect is 1 - pace^n after n rounds.
	var felt := rounds - pace * (1.0 - pow(pace, rounds)) / CourtCore.WORKS_PACE
	var whole: float = view.land * GovernmentRules.surplus(CourtCore.accepted(view.government))
	var gain: float = CourtCore.WORKS_GAIN * view.government.actors[view.seat].revenue * whole * felt
	return minf(_missing_works(view), _income(view, view.seat)) if gain > rounds else 0.0


## The deal that adds most to a strike of a schemer: he offers a seat a little more than he guesses the target pays it. He
## does not ask the same man twice running if he was refused.
static func _best_deal(view: Dictionary) -> Dictionary:
	var best := {}
	var most := 0.0
	for target in CourtCore.SEATS:
		for helper in CourtCore.SEATS:
			if view.seat in [target, helper] or target == helper or _refused(view, helper):
				continue
			var odds := _odds_as_before(view, view.seat, target, {helper: view.seat})
			var believed: float = odds * view.trust[view.seat]
			var pay := PREMIUM * GUESSED_PAY * _income(view, target) / believed if believed > 0.0 else INF
			if pay <= 0.0 or pay > CourtCore.most_to_offer(view.treasury):
				continue
			var gain := odds * (_prize(view, target) - pay) - (1.0 - odds) * _prize(view, view.seat) - CourtCore.COST.strike
			if gain > most:
				most = gain
				best = {"to": helper, "target": target, "pay": pay}
	return best


static func _refused(view: Dictionary, helper: int) -> bool:
	return view.asked.get("to", CourtCore.NOBODY) == helper and view.backed[helper] != view.seat


static func _act(style: String, view: Dictionary, menu: Array[Dictionary], spares: String) -> String:
	match style:
		"soldier":
			return _first(menu, ["lead"])
		"courtier":
			return _first(menu, ["court"])
		"usurper":
			for id: String in ["usurp", "assert"]:
				if CourtCore.find(menu, id).get("chance", 0.0) > DARES:
					return id
			return _first(menu, ["lead"])
		"balancer", "narrow", "wide":
			# He leaves a government alone in which he himself is the most powerful.
			var strike := CourtCore.find(menu, "strike:%d" % GovernmentRules.ruler(view.government, view.threat))
			var dares: bool = strike.get("chance", 0.0) > DARES and not _spared(view, strike, spares)
			return strike.id if dares else _first(menu, ["court"])
		"schemer":
			return _scheme(view, menu)
	return "quiet"


## Whether what the target of a strike paid the seat last round keeps it from striking. As a schemer does, it takes the pay
## to end with the strike, and to go on without it.
static func _spared(view: Dictionary, strike: Dictionary, spares: String) -> bool:
	var paid: float = view.got[strike.target]
	match spares:
		"cost":
			return paid >= CourtCore.COST.strike
		"worth":
			var gain: float = strike.chance * _prize(view, strike.target) - (1.0 - strike.chance) * _prize(view, view.seat) - strike.cost
			return paid > 0.0 and paid * _rounds_ahead(view) >= gain
	return false


## The first of these actions the seat can afford, else quiet.
static func _first(menu: Array[Dictionary], ids: Array[String]) -> String:
	for id in ids:
		if not CourtCore.find(menu, id).is_empty():
			return id
	return "quiet"


## The action with the best expected worth after it, less its cost, if each other seat does again what it did last round.
## The first of equals. A strike's worth follows from that of staying quiet, as all strikes land on the same shares. He
## counts on the man he offers a deal, and on losing what the target of his strike pays him.
static func _scheme(view: Dictionary, menu: Array[Dictionary]) -> String:
	var others := _repeated(view)
	var war := _after_war(view, others, false)
	var quiet := _worth(view, _after_round(war, others, view.seat))
	var best := "quiet"
	var most := -INF
	for action in menu:
		var expected: float = quiet - action.cost
		match action.kind:
			"strike":
				var deal: Dictionary = view.deal if view.deal.get("target", CourtCore.NOBODY) == action.target else {}
				var odds := _odds_as_before(view, view.seat, action.target, {} if deal.is_empty() else {deal.to: view.seat})
				expected += odds * (_prize(view, action.target) - deal.get("pay", 0.0)) - (1.0 - odds) * _prize(view, view.seat)
				expected -= view.gets[action.target] * _rounds_ahead(view)
			"assert", "usurp":
				var won := _worth(view, _after_round(war, others, view.seat, action, 1.0))
				var failed := _worth(view, _after_round(war, others, view.seat, action, 0.0))
				expected = action.chance * won + (1.0 - action.chance) * failed - action.cost
			"lead":
				expected = _worth(view, _after_round(_after_war(view, others, true), others, view.seat)) - action.cost
			"court", "replace":
				expected = _worth(view, _after_round(war, others, view.seat, action)) - action.cost
		if expected > most + 1e-9:
			most = expected
			best = action.id
	return best


## The kinds drift into each other, so a schemer counts any share as a third of revenue.
static func _share(government: Dictionary, seat: int) -> float:
	var actor: Dictionary = government.actors[seat]
	return (actor.force + actor.revenue + actor.appointments) / 3.0


## What the whole of the government brings under this holder in the rounds the schemer looks ahead.
static func _all_income(view: Dictionary, government: Dictionary) -> float:
	return CourtCore.pool(government, view.land, view.productivity) * _rounds_ahead(view)


static func _rounds_ahead(view: Dictionary) -> int:
	return mini(SIGHT, CourtCore.ROUNDS - view.round)


static func _worth(view: Dictionary, government: Dictionary) -> float:
	return _share(government, view.seat) * _all_income(view, government)


## What a strike takes from a seat, as its target or as a striker who fails, in the rounds the schemer looks ahead.
static func _prize(view: Dictionary, from: int) -> float:
	return CourtCore.STRUCK * _share(view.government, from) * _all_income(view, view.government)


## What the other seats do if each does again what it did last: {"seat", "kind", "target", "won" (the chance)} each. An
## office move that is no longer his to make is left out.
static func _repeated(view: Dictionary) -> Array[Dictionary]:
	var government: Dictionary = view.government
	var ruling := GovernmentRules.ruler(government, view.threat)
	var moves: Array[Dictionary] = []
	for seat in CourtCore.SEATS:
		var kind: String = view.last[seat].get_slice(":", 0)
		var move := {"seat": seat, "kind": kind, "target": government.holder, "won": 1.0}
		match kind:
			"strike":
				move.target = view.last[seat].get_slice(":", 1).to_int()
				move.won = _odds_as_before(view, seat, move.target)
			"assert":
				move.target = ruling
				move.won = GovernmentRules.assert_chance(government, view.threat)
			"usurp":
				move.won = GovernmentRules.usurp_chance(government, seat, CourtCore.SANCTION)
		var out: bool = kind == "assert" and seat != government.holder or kind in ["usurp", "replace"] and seat != ruling
		if seat != view.seat and not (out or kind in ["assert", "usurp", "replace"] and ruling == government.holder):
			moves.append(move)
	return moves


## The government a war is expected to leave: what each way it may end moves, times its chance. Who offers to command and
## misses the court for it is not counted.
static func _after_war(view: Dictionary, others: Array[Dictionary], leads: bool) -> Dictionary:
	var offered: Array[int] = []
	for move in others:
		if move.kind == "lead":
			offered.append(move.seat)
	if leads:
		offered.append(view.seat)
	var now: Dictionary = view.government
	var after := now.duplicate(true)
	var seat := CourtCore.commander(now, offered)
	var man: Dictionary = now.actors[seat]
	var won: float = view.threat * CourtCore.WAR_WON
	var lost: float = view.threat - won
	var fallen: float = lost * CourtCore.WAR_FALL * CourtCore.HEIR_LOSS
	var beaten := minf(CourtCore.WAR_LOSS, man.force)
	var gained := minf(GovernmentRules.WAR_GAIN, 1.0 - man.force)
	CourtCore.scatter(after, now, seat, "force", lost * beaten + fallen * (man.force - beaten) - won * gained)
	for kind: String in ["revenue", "appointments"]:
		CourtCore.scatter(after, now, seat, kind, fallen * man[kind])
	after.actors[seat].claim = lerpf(man.claim, CourtCore.HEIR_CLAIM, lost * CourtCore.WAR_FALL)
	return after


## The government after the rest of the round: the strikes of the others leave what is expected of them, their gambles on
## the office end as is likelier. The seat's own action is counted, or nothing, and if it is a gamble it ends as told.
static func _after_round(
	war: Dictionary, others: Array[Dictionary], seat: int, action: Dictionary = {}, won: float = 1.0
) -> Dictionary:
	var after := war.duplicate(true)
	var moves := others.duplicate()
	if not action.is_empty():
		moves.append({"seat": seat, "kind": action.kind, "target": action.get("target", -1), "won": won})
	var present: Array[int] = []
	var strikes: Array[Dictionary] = []
	for move: Dictionary in moves:
		if move.kind == "court":
			present.append(move.seat)
		elif move.kind == "strike":
			strikes.append(move)
	if not present.is_empty():
		CourtCore.hold_court(after, present, [])
	if not strikes.is_empty():
		CourtCore.end_strikes(after, strikes)
	var asserted := false
	for move: Dictionary in moves:
		if move.kind == "assert":
			asserted = true
			GovernmentRules.end_assertion(after, move.target, move.won > DARES)
			if move.won > DARES:
				return after
	for move: Dictionary in moves:
		if move.kind == "usurp":
			GovernmentRules.end_usurpation(after, move.seat, CourtCore.SANCTION, move.won > DARES)
		elif move.kind == "replace" and not asserted:
			CourtCore.end_replacement(after)
	return after
