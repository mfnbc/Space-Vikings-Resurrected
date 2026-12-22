extends RefCounted
## The bots of court_core.gd: static functions on what a seat may know, its view and its menu, so a bot cannot cheat.
## Every constant is an assumption about a style and not a rule of the game. A bot answers three questions: orders(), what
## to pay and to offer; choose(), what to do and whom to back; keeps(), whether to pay what it owes for a deal.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_court_core.tscn

const CourtCore = preload("res://scripts/core/court_core.gd")
const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

## The styles tables are drawn from. The "buyer" is not among them, so that what is drawn stays what it was: he pays every seat
## the price of its support, and is there to be stopped.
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
## How many deals a round he expects to owe for from now on.
const DEALS := 0.3
## The least a schemer offers a man who would gain enough by his strike without it: the offer tells him of it.
const TOKEN := 0.01


## The orders of a bot of this style, all told anew: {"pays", "works", "deal"}, and "posts" from a ruler who thinks of them.
static func orders(style: String, view: Dictionary, forbidden: String = "") -> Dictionary:
	var order := {"pays": [0.0, 0.0, 0.0, 0.0], "works": 0.0, "deal": {}}
	var ruling: bool = GovernmentRules.ruler(view.government, view.threat) == view.seat
	match style:
		"narrow":
			if ruling:
				var keys := _fewest_keys(view) if view.rules.posts else _strongest_keys(view)
				order.pays = _pay_the_price(view, keys)
				if view.rules.posts:
					order.posts = range(CourtCore.SEATS).map(func(seat: int) -> bool: return seat == view.seat or keys.has(seat))
		"buyer":
			if ruling:
				order.pays = _pay_the_price(view, range(CourtCore.SEATS).filter(func(seat: int) -> bool: return seat != view.seat))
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
			if ruling and view.rules.posts:
				order.posts = _posts_that_pay(view, order.pays)
	match forbidden:
		"pay":
			order.pays = [0.0, 0.0, 0.0, 0.0]
		"works":
			order.works = 0.0
		"deal":
			order.deal = {}
	return order


## What a bot of this style does: {"action", "backs"}. A forbidden kind of action is as if it were not on the menu.
static func choose(style: String, view: Dictionary, menu: Array[Dictionary], forbidden: String = "") -> Dictionary:
	if forbidden != "":
		menu = menu.filter(func(action: Dictionary) -> bool: return action.kind != forbidden)
	return {"action": _act(style, view, menu), "backs": CourtCore.NOBODY if forbidden == "back" else _back(view)}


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


## Whether bots weigh backing by what it brings in the rounds a schemer looks ahead, and not in this one alone: only if a
## strike can bring more than money.
static func _looks_ahead(view: Dictionary) -> bool:
	return view.rules.spoils or view.rules.posts


## Whom a seat backs, of any style: whoever pays it most this round, a deal counted at the trust in the man who offers it
## times the odds that he wins with this seat behind him. If it looks ahead, the pay of all those rounds counts, and what the
## seat gains by the strike it expects of each man. What it gets from the target it weighs by backing him instead.
static func _back(view: Dictionary) -> int:
	var ahead := _looks_ahead(view)
	var rounds := _rounds_ahead(view) if ahead else 1
	var worth: Array[float] = []
	for seat in CourtCore.SEATS:
		# Who paid less than he ordered last round is believed no more than he paid.
		var short: bool = view.got[seat] > 0.0 and view.got[seat] < view.gets[seat]
		worth.append((view.got[seat] if short else view.gets[seat]) * rounds)
	for offer: Dictionary in view.offers:
		var sure := {view.seat: offer.from}
		var odds := _odds_as_before(view, offer.from, offer.target, sure) if ahead else _odds(view, offer.from, offer.target, sure)
		worth[offer.from] += offer.pay * view.trust[offer.from] * odds
	for seat in CourtCore.SEATS:
		var target := _expected_target(view, seat)
		if ahead and target != CourtCore.NOBODY:
			worth[seat] += _gain_by_backing(view, view.seat, seat, target)
	var most: float = worth.max()
	return worth.find(most) if most > 0.0 else CourtCore.NOBODY


## At whom a seat expects another to strike: whom his offer names, else whom he struck last round, else the ruler if he has
## shut him out. NOBODY if at none, or at the seat itself.
static func _expected_target(view: Dictionary, seat: int) -> int:
	var target := CourtCore.NOBODY
	if not view.posts[seat]:
		target = GovernmentRules.ruler(view.government, view.threat)
	if view.last[seat].begins_with("strike:"):
		target = view.last[seat].get_slice(":", 1).to_int()
	for offer: Dictionary in view.offers:
		if offer.from == seat:
			target = offer.target
	return target if seat != view.seat and target != view.seat else CourtCore.NOBODY


## What a helper gains by a strike he backs, beside any pay: his part of the spoils, and what he keeps by not being shut out.
static func _gain_by_backing(view: Dictionary, helper: int, striker: int, target: int) -> float:
	var sure := {helper: striker}
	return _odds_as_before(view, striker, target, sure) * _won_by(view, helper, striker, target, sure)


## What a strike that succeeds brings the striker or a backer of his in the rounds the schemer looks ahead, if each other
## seat backs whom it backed last round, but for these.
static func _won_by(view: Dictionary, seat: int, striker: int, target: int, sure: Dictionary) -> float:
	var backers := []
	if view.rules.spoils:
		backers = range(CourtCore.SEATS).filter(func(i: int) -> bool: return not i in [striker, target] and sure.get(i, view.backed[i]) == striker)
	return CourtCore.spoils(view.government, striker, backers)[seat] * _prize(view, target) + _relief(view, seat, target)


## What a seat without a post would lose for it in the rounds the schemer looks ahead, if the target is he who shut it out.
static func _relief(view: Dictionary, seat: int, target: int) -> float:
	if view.posts[seat] or target != GovernmentRules.ruler(view.government, view.threat):
		return 0.0
	var lost := 0.0
	for ahead in range(1, _rounds_ahead(view) + 1):
		lost += 1.0 - pow(1.0 - CourtCore.OUT_LOSS, ahead)
	return lost * _share(view.government, seat) * CourtCore.pool(view.government, view.land, view.productivity)


## The odds of a strike if these seats back these men and nobody else backs anybody.
static func _odds(view: Dictionary, seat: int, target: int, sure: Dictionary) -> float:
	var backs := range(CourtCore.SEATS).map(func(i: int) -> int: return sure.get(i, CourtCore.NOBODY))
	return CourtCore.strike_chance(view.government, seat, target, view.threat, backs)


## The odds of a strike if each seat backs whom it backed last round, but for these.
static func _odds_as_before(view: Dictionary, seat: int, target: int, sure: Dictionary = {}) -> float:
	var backs := range(CourtCore.SEATS).map(func(i: int) -> int: return sure.get(i, view.backed[i]))
	return CourtCore.strike_chance(view.government, seat, target, view.threat, backs)


## What a seat earns a round as things stand.
static func _income(view: Dictionary, seat: int) -> float:
	return view.government.actors[seat].revenue * CourtCore.pool(view.government, view.land, view.productivity)


static func _struck_me(view: Dictionary, seat: int) -> bool:
	return view.last[seat] == "strike:%d" % view.seat


## A little more than a rival could offer a seat for its help against the payer: a round of the rival's income, at the trust
## in him times the odds that he wins with that help, and the part of the spoils the seat could then expect, spread over the
## rounds a schemer looks ahead. What the rival has saved the payer cannot see.
static func _price(view: Dictionary, key: int) -> float:
	var most := 0.0
	for rival in CourtCore.SEATS:
		if rival != key and rival != view.seat:
			var odds := _odds(view, rival, view.seat, {key: rival})
			var offered: float = _income(view, rival) * view.trust[rival] * odds
			if view.rules.spoils:
				offered += odds * CourtCore.spoils(view.government, rival, [key])[key] * _prize(view, view.seat) / _rounds_ahead(view)
			most = maxf(most, offered)
	return PREMIUM * most


static func _pay_the_price(view: Dictionary, keys: Array) -> Array:
	var pays := [0.0, 0.0, 0.0, 0.0]
	for key: int in keys:
		pays[key] = _price(view, key)
	return pays


## The fewest seats whose force and his own are more than the rest, the strongest first. Nobody pays a man who struck at him
## last round.
static func _strongest_keys(view: Dictionary) -> Array:
	var actors: Array = view.government.actors
	var others := range(CourtCore.SEATS).filter(func(i: int) -> bool: return i != view.seat and not _struck_me(view, i))
	others.sort_custom(func(one: int, other: int) -> bool: return actors[one].force > actors[other].force)
	var keys := []
	var behind: float = actors[view.seat].force
	for key: int in others:
		if behind > 0.5:
			break
		keys.append(key)
		behind += actors[key].force
	return keys


## The keys of a ruler who shuts out everybody else: of the sets of fewest seats whose force and his own are more than the
## rest, the one with least force. Who struck at him last round, or backed a man who did, is no key in this one. If all the
## others together are too weak, all of them.
static func _fewest_keys(view: Dictionary) -> Array:
	var actors: Array = view.government.actors
	var loyal := range(CourtCore.SEATS).filter(func(i: int) -> bool: return i != view.seat and not _turned_on_me(view, i))
	var best := loyal
	var least := INF
	for chosen in 1 << loyal.size():
		var keys := range(loyal.size()).filter(func(i: int) -> bool: return chosen & (1 << i)).map(func(i: int) -> int: return loyal[i])
		var force: float = keys.reduce(func(sum: float, key: int) -> float: return sum + actors[key].force, 0.0)
		# No force is above 1, so a seat more counts for more than any force.
		if force + actors[view.seat].force > 0.5 and 2.0 * keys.size() + force < least:
			least = 2.0 * keys.size() + force
			best = keys
	return best


static func _turned_on_me(view: Dictionary, seat: int) -> bool:
	return _struck_me(view, seat) or view.backed[seat] != CourtCore.NOBODY and _struck_me(view, view.backed[seat])


## The posts a schemer who rules lets others hold: those with which he is worth most after a round, less what he expects to
## lose to those who struck at him last round, if they strike again with everybody he shuts out behind them. Whom he pays he
## does not shut out.
static func _posts_that_pay(view: Dictionary, pays: Array) -> Array:
	var works: float = view.works.reduce(func(sum: float, given: float) -> float: return sum + given, 0.0)
	var strikers := range(CourtCore.SEATS).filter(func(seat: int) -> bool: return _struck_me(view, seat))
	var best := []
	var most := -INF
	for shut in 1 << CourtCore.SEATS:
		var posts := range(CourtCore.SEATS).map(func(seat: int) -> bool: return not shut & (1 << seat))
		if range(CourtCore.SEATS).any(func(seat: int) -> bool: return not posts[seat] and (seat == view.seat or pays[seat] > 0.0)):
			continue
		var after: Dictionary = view.government.duplicate(true)
		CourtCore.keep_out(after, posts)
		var productivity := lerpf(view.productivity, CourtCore.productivity_for(works, posts), CourtCore.WORKS_PACE)
		var worth: float = _share(after, view.seat) * CourtCore.pool(after, view.land, productivity) * _rounds_ahead(view)
		for striker: int in strikers:
			var sure := {}
			for seat in CourtCore.SEATS:
				if not posts[seat]:
					sure[seat] = striker
			worth -= _odds_as_before(view, striker, view.seat, sure) * _prize(view, view.seat)
		if worth > most + 1e-9:
			most = worth
			best = posts
	return best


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
	var gain: float = CourtCore.WORKS_GAIN * view.government.actors[view.seat].revenue * whole * felt * CourtCore.staffed(view.posts)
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
			var sure := {helper: view.seat}
			var odds := _odds_as_before(view, view.seat, target, sure)
			var pay := _pay_to_offer(view, helper, target, odds * view.trust[view.seat])
			if pay <= 0.0 or pay > CourtCore.most_to_offer(view.treasury):
				continue
			var prize := _won_by(view, view.seat, view.seat, target, sure)
			var gain := odds * (prize - pay) - (1.0 - odds) * _prize(view, view.seat) - CourtCore.COST.strike
			if gain > most:
				most = gain
				best = {"to": helper, "target": target, "pay": pay}
	return best


## What a schemer must offer a helper who believes him this far to outbid the target. If bots look ahead, what the target pays
## counts for all those rounds, a ruler pays nobody he has shut out, and what the helper gains by the strike is taken off.
static func _pay_to_offer(view: Dictionary, helper: int, target: int, believed: float) -> float:
	if believed <= 0.0:
		return INF
	var outbid: float = PREMIUM * GUESSED_PAY * _income(view, target)
	if not _looks_ahead(view):
		return outbid / believed
	if not view.posts[helper] and target == GovernmentRules.ruler(view.government, view.threat):
		outbid = 0.0
	return maxf((outbid * _rounds_ahead(view) - _gain_by_backing(view, helper, view.seat, target)) / believed, TOKEN)


static func _refused(view: Dictionary, helper: int) -> bool:
	return view.asked.get("to", CourtCore.NOBODY) == helper and view.backed[helper] != view.seat


static func _act(style: String, view: Dictionary, menu: Array[Dictionary]) -> String:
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
		"balancer", "narrow", "wide", "buyer":
			# He leaves a government alone in which he himself is the most powerful.
			var strike := "strike:%d" % GovernmentRules.ruler(view.government, view.threat)
			return strike if CourtCore.find(menu, strike).get("chance", 0.0) > DARES else _first(menu, ["court"])
		"schemer":
			return _scheme(view, menu)
	return "quiet"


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
	var quiet := _worth(view, _after_round(view, war, others))
	var best := "quiet"
	var most := -INF
	for action in menu:
		var expected: float = quiet - action.cost
		match action.kind:
			"strike":
				var deal: Dictionary = view.deal if view.deal.get("target", CourtCore.NOBODY) == action.target else {}
				var sure := {} if deal.is_empty() else {deal.to: view.seat}
				var odds := _odds_as_before(view, view.seat, action.target, sure)
				var prize := _won_by(view, view.seat, view.seat, action.target, sure)
				expected += odds * (prize - deal.get("pay", 0.0)) - (1.0 - odds) * _prize(view, view.seat)
				expected -= view.gets[action.target] * _rounds_ahead(view)
			"assert", "usurp":
				var won := _worth(view, _after_round(view, war, others, action, 1.0)) + _relief(view, view.seat, action.target)
				var failed := _worth(view, _after_round(view, war, others, action, 0.0))
				expected = action.chance * won + (1.0 - action.chance) * failed - action.cost
			"lead":
				expected = _worth(view, _after_round(view, _after_war(view, others, true), others)) - action.cost
			"court", "replace":
				expected = _worth(view, _after_round(view, war, others, action)) - action.cost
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


## What the other seats do if each does again what it did last: {"seat", "kind", "target", "won" (the chance), "backers" (of a
## strike)} each. An office move that is no longer his to make is left out, and an offer to command without a post.
static func _repeated(view: Dictionary) -> Array[Dictionary]:
	var government: Dictionary = view.government
	var ruling := GovernmentRules.ruler(government, view.threat)
	var moves: Array[Dictionary] = []
	for seat in CourtCore.SEATS:
		var kind: String = view.last[seat].get_slice(":", 0)
		var move := {"seat": seat, "kind": kind, "target": government.holder, "won": 1.0, "backers": []}
		match kind:
			"strike":
				move.target = view.last[seat].get_slice(":", 1).to_int()
				move.won = _odds_as_before(view, seat, move.target)
				move.backers = range(CourtCore.SEATS).filter(func(i: int) -> bool: return not i in [seat, move.target] and view.backed[i] == seat)
			"assert":
				move.target = ruling
				move.won = GovernmentRules.assert_chance(government, view.threat)
			"usurp":
				move.won = GovernmentRules.usurp_chance(government, seat, CourtCore.SANCTION)
		var out: bool = kind == "assert" and seat != government.holder or kind in ["usurp", "replace"] and seat != ruling
		out = out or kind == "lead" and not view.posts[seat]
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
	var seat := CourtCore.commander(now, offered, view.posts)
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
	view: Dictionary, war: Dictionary, others: Array[Dictionary], action: Dictionary = {}, won: float = 1.0
) -> Dictionary:
	var after := war.duplicate(true)
	var moves := others.duplicate()
	if not action.is_empty():
		moves.append({"seat": view.seat, "kind": action.kind, "target": action.get("target", -1), "won": won})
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
		CourtCore.end_strikes(after, strikes, view.rules.spoils)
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
