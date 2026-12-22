extends Node
## Holds scripts/core/court_core.gd: each action's outcome worked by hand, what must be true of every history (shares stay
## whole, money is neither made nor lost, a refused round changes nothing, the same seed and choices play the same), that
## the chance told is the chance rolled, and that nobody is shown the secrets of others.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_court_core.tscn

const CourtBots = preload("res://scripts/core/court_bots.gd")
const CourtCore = preload("res://scripts/core/court_core.gd")
const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

## The hand-worked figures are rounded to four places.
const HAND := 1e-4
const SEEDS := 40
## How many seeds the chances are counted over, and how many standard errors they may be off.
const ROLLS := 4000
const ERRORS := 4.0
const ALL_QUIET: Array[String] = ["quiet", "quiet", "quiet", "quiet"]
const NOBODY := CourtCore.NOBODY
const BOTH := {"spoils": true, "posts": true}

var _bad := 0
var _checked := 0


func _ready() -> void:
	_menus()
	_commanders()
	_war()
	_court()
	_strikes()
	_backers()
	_unled_and_absent()
	_office()
	_clashes()
	_round_by_hand()
	_orders()
	_payments()
	_land()
	_promises()
	_secrets()
	_refusals()
	_same_seed()
	_histories()
	_chances()
	_bots()
	_paying_bots()
	_spoils()
	_keeping_out()
	_posts()
	_fallen_rulers()
	_sharing_bots()
	_posting_bots()
	print("court core: %d checked, %d wrong" % [_checked, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func _near(what: String, got: float, want: float, tolerance: float = 1e-6) -> void:
	_checked += 1
	if absf(got - want) > tolerance:
		_bad += 1
		print("WRONG %s: got %.9f, want %.9f" % [what, got, want])


func _is(what: String, ok: bool) -> void:
	_checked += 1
	if not ok:
		_bad += 1
		print("WRONG ", what)


func _actor(share: float, claim: float) -> Dictionary:
	return {"force": share, "revenue": share, "appointments": share, "claim": claim}


## Holder 0 is a figurehead with a tenth of everything, 1 rules with half, 2 and 3 have a fifth each.
func _figurehead() -> Dictionary:
	var actors: Array[Dictionary] = [_actor(0.1, 1.0), _actor(0.5, 0.2), _actor(0.2, 0.2), _actor(0.2, 0.2)]
	return {"holder": 0, "prestige": 1.0, "actors": actors}


func _core(
	from: int, government: Dictionary = {}, threat: float = CourtCore.THREAT, land: float = 0.0, rules: Dictionary = {}
) -> CourtCore:
	var core := CourtCore.new()
	core.setup(from, threat, land, rules)
	if not government.is_empty():
		core.state.government = government
	return core


## A round of these actions, with everybody backing nobody if it is not told.
func _play(core: CourtCore, ids: Array, backs: Array = [NOBODY, NOBODY, NOBODY, NOBODY]) -> Array[Dictionary]:
	return core.apply_round(range(ids.size()).map(func(seat: int) -> Dictionary: return {"action": ids[seat], "backs": backs[seat % CourtCore.SEATS]}))


func _shares(what: String, government: Dictionary, kind: String, want: Array) -> void:
	for i in want.size():
		_near("%s: %s of %d" % [what, kind, i], government.actors[i][kind], want[i], HAND)


func _all_shares(what: String, government: Dictionary, want: Array) -> void:
	for kind in GovernmentRules.KINDS:
		_shares(what, government, kind, want)


func _event(events: Array[Dictionary], type: String) -> Dictionary:
	for event in events:
		if event.type == type:
			return event
	return {}


func _ids(core: CourtCore, seat: int) -> Array:
	return core.legal_actions(seat).map(func(action: Dictionary) -> String: return action.id)


func _menus() -> void:
	var core := _core(1)
	_is("a ruling holder's menu", _ids(core, 0) == ["quiet", "lead", "court", "strike:1", "strike:2", "strike:3"])
	core = _core(1, _figurehead())
	_is("a figurehead may assert", _ids(core, 0) == ["quiet", "lead", "court", "strike:1", "strike:2", "strike:3", "assert"])
	_is("the ruler may usurp or replace", _ids(core, 1).slice(6) == ["usurp", "replace"])
	_is("a bystander may do neither", _ids(core, 2).size() == 6)
	core.state.treasury[1] = 0.03
	_is("only what can be paid for is offered", _ids(core, 1) == ["quiet", "lead", "court"])
	core.state.round = CourtCore.ROUNDS
	_is("no menu when it is over", core.is_over() and core.legal_actions(0).is_empty())


func _commanders() -> void:
	var government := _figurehead()
	_is("nobody offers: the strongest but the holder", CourtCore.commander(government, []) == 1)
	_is("the holder goes before a stronger man", CourtCore.commander(government, [0, 1]) == 0)
	_is("the strongest of those who offer", CourtCore.commander(government, [1, 2, 3]) == 1)
	_is("the first of equals", CourtCore.commander(government, [2, 3]) == 2)


func _war() -> void:
	var government := _figurehead()
	CourtCore.end_war(government, 1, true, false)
	_shares("war won", government, "force", [0.09, 0.55, 0.18, 0.18])
	government = _figurehead()
	CourtCore.end_war(government, 1, false, false)
	# a tenth, over 0.1, 0.2 and 0.2
	_shares("war lost", government, "force", [0.12, 0.4, 0.24, 0.24])
	_shares("war lost", government, "revenue", [0.1, 0.5, 0.2, 0.2])
	government = _figurehead()
	CourtCore.end_war(government, 1, false, true)
	# half of the 0.4 left goes too, and half of the 0.5 of the rest
	_shares("commander fallen", government, "force", [0.16, 0.2, 0.32, 0.32])
	_shares("commander fallen", government, "revenue", [0.15, 0.25, 0.3, 0.3])
	government = _figurehead()
	CourtCore.end_war(government, 0, false, true)
	_is("the heir of a holder has the office", government.holder == 0)
	_near("the heir's claim", government.actors[0].claim, 0.2)
	_near("a tenth of force was all he had", government.actors[0].force, 0.0)


func _court() -> void:
	var government := _figurehead()
	CourtCore.hold_court(government, [2], [])
	_shares("one courts", government, "appointments", [0.095, 0.475, 0.24, 0.19])
	_near("one courts: claim", government.actors[2].claim, 0.21)
	government = _figurehead()
	CourtCore.hold_court(government, [2, 3], [1])
	# 1 loses 0.05 and the others 0.005, split; 2 and 3 take 0.005 of each other
	_shares("two court, one away", government, "appointments", [0.095, 0.45, 0.2275, 0.2275])
	_near("two court: claim", government.actors[3].claim, 0.21)


func _strikes() -> void:
	# 0.5 stands 0.3 clear of 0.2, so three fifths of the 0.3 of the others join: 0.38 against 0.5
	_near("strike at who stands clear", CourtCore.strike_chance(_figurehead(), 2, 1, 0.2), 0.4318, HAND)
	# 0.1 + 0.6 * 0.4 against 0.5
	_near("the holder at the ruler", CourtCore.strike_chance(_figurehead(), 0, 1, 0.2), 0.4048, HAND)
	_near("strike at who does not stand clear", CourtCore.strike_chance(_figurehead(), 1, 2, 0.2), 0.7143, HAND)
	var won: Array[Dictionary] = [{"seat": 2, "target": 1, "won": true}]
	var lost: Array[Dictionary] = [{"seat": 2, "target": 1, "won": false}]
	_all_shares("strike won", _struck(won), [0.1, 0.375, 0.325, 0.2])
	# 0.05 over 0.1, 0.5 and 0.2
	_all_shares("strike lost", _struck(lost), [0.10625, 0.53125, 0.15, 0.2125])
	# 0.4 of the one and 0.6 of the other
	_all_shares("what is expected of a strike", _struck([{"seat": 2, "target": 1, "won": 0.4}]), [0.10375, 0.46875, 0.22, 0.2075])
	var strikes: Array[Dictionary] = [
		{"seat": 0, "target": 1, "won": true}, {"seat": 1, "target": 2, "won": false}, {"seat": 2, "target": 1, "won": true},
		{"seat": 3, "target": 1, "won": true},
	]
	# 1 loses three quarters to them, and to his own failure 0.125 over 0.1, 0.2 and 0.2
	_all_shares("all strike", _struck(strikes), [0.25, 0.0, 0.375, 0.375])
	strikes.reverse()
	_all_shares("strikes have no order", _struck(strikes), [0.25, 0.0, 0.375, 0.375])


func _struck(strikes: Array[Dictionary]) -> Dictionary:
	var government := _figurehead()
	CourtCore.end_strikes(government, strikes)
	return government


## A strike of 2 at 1, with 0 and 3 behind whom they like.
func _backers() -> void:
	var by_hand: Array = [
		# 0 behind the striker with 0.1 and 3 behind the target with 0.2: 0.3 against 0.7
		[[2, NOBODY, NOBODY, 1], 0.3, [0], [3]],
		# 3 behind the striker, and 0 joins with three fifths: 0.46 against 0.5
		[[NOBODY, NOBODY, NOBODY, 2], 0.46 / 0.96, [3], []],
		# 0 behind the target, and 3 joins with three fifths: 0.32 against 0.6
		[[1, NOBODY, NOBODY, NOBODY], 0.32 / 0.92, [], [0]],
		[[2, 2, 1, 2], 0.5, [0, 3], []],
		[[1, 2, 1, 1], 0.2, [], [0, 3]],
		# who backs a bystander backs neither, and what the two in the strike back is nothing
		[[3, 2, 1, 0], 0.38 / 0.88, [], []],
	]
	var strike := CourtCore.find(_core(1, _figurehead()).legal_actions(2), "strike:1")
	_near("the worst case on the menu", strike.worst, 0.2)
	_near("the best case on the menu", strike.best, 0.5)
	for case: Array in by_hand:
		_near("backed by %s" % [case[0]], CourtCore.strike_chance(_figurehead(), 2, 1, 0.2, case[0]), case[1])
		var won := 0
		var swung := 0
		for from in ROLLS:
			var event := _event(_play(_core(from, _figurehead(), 0.0), ["quiet", "quiet", "strike:1", "quiet"], case[0]), "strike")
			won += int(event.won)
			swung += int(event.swung)
			if from < SEEDS:
				var alone := _event(_play(_core(from, _figurehead(), 0.0), ["quiet", "quiet", "strike:1", "quiet"]), "strike")
				_is("seed %d: swung if it ends otherwise alone" % from, event.swung == (event.won != alone.won))
				_near("the event has the real chance", event.chance, case[1])
				_is("the event names the backers", event.backers == case[2] and event.defenders == case[3])
		_often("backed by %s" % [case[0]], won, ROLLS, case[1])
		_often("swung by %s" % [case[0]], swung, ROLLS, absf(case[1] - strike.chance))


## A war nobody offered to lead, and who is away from court when none came.
func _unled_and_absent() -> void:
	_is("the strongest but the holder leads", _event(_play(_core(1, _figurehead(), 1.0), ALL_QUIET), "war").seat == 1)
	for threat: float in [0.0, 1.0]:
		var away: Array = _event(_play(_core(1, {}, threat), ["court", "lead", "quiet", "quiet"]), "court").away
		_is("away at threat %.0f" % threat, away == ([] if threat == 0.0 else [1]))


## The office moves through a whole round, with the shares taken from GovernmentRules and drifted as it does.
func _office() -> void:
	_near("assert on the menu", CourtCore.find(_core(1, _figurehead()).legal_actions(0), "assert").chance, 0.5, HAND)
	# 0.5 / (0.5 + 0.1 + 0.8 * 0.4)
	_near("usurp on the menu", CourtCore.find(_core(1, _figurehead()).legal_actions(1), "usurp").chance, 0.5435, HAND)
	var replaced := _core(1, _figurehead(), 0.0)
	var told := _play(replaced, ["quiet", "replace", "quiet", "quiet"])
	_is("replaced", _event(told, "replace") == {"type": "replace", "seat": 1, "target": 0})
	var after := _figurehead()
	CourtCore.end_replacement(after)
	_all_shares("replaced: he keeps the shares", after, [0.1, 0.5, 0.2, 0.2])
	_near("replaced: claim", after.actors[0].claim, 0.4)
	_near("replaced: prestige", after.prestige, 0.8)
	GovernmentRules.drift(after)
	GovernmentRules.grow_used(after, 0.0)
	_is("replaced: the round does the same", replaced.state.government == after)
	# claim 0.403 and prestige 0.803 lend 0.6427, so a surplus of 0.8213
	_near("replaced: income", _event(told, "income").earned[1], after.actors[1].revenue * 0.8213, HAND)
	var core: CourtCore
	var want: Dictionary
	for kind: String in ["assert", "usurp"]:
		var seen := {}
		for from in SEEDS:
			core = _core(from, _figurehead(), 0.0)
			var event := _event(_play(core, ["assert", "quiet", "quiet", "quiet"] if kind == "assert" else ["quiet", "usurp", "quiet", "quiet"]), kind)
			seen[event.won] = true
			want = _figurehead()
			if kind == "assert":
				GovernmentRules.end_assertion(want, 1, event.won)
			else:
				GovernmentRules.end_usurpation(want, 1, 0.0, event.won)
			GovernmentRules.drift(want)
			GovernmentRules.grow_used(want, 0.0)
			_is("%s, seed %d: as in the rules" % [kind, from], core.state.government == want)
		_is("%s: both ends seen" % kind, seen.size() == 2)


func _clashes() -> void:
	var seen := {}
	for from in SEEDS:
		for move: String in ["usurp", "replace"]:
			var core := _core(from, _figurehead(), 0.0)
			var events := _play(core, ["assert", move, "quiet", "quiet"])
			var won: bool = _event(events, "assert").won
			var stopped := won or move == "replace"
			_is("seed %d: %s after an assertion" % [from, move], _event(events, "void").is_empty() != stopped)
			_is("seed %d: %s happens or is void" % [from, move], _event(events, move).is_empty() == stopped)
			_near("seed %d: a void move is paid for" % from, core.state.treasury[1] - _event(events, "income").earned[1], 0.05)
			seen[[move, won]] = true
	_is("both ends of the assertion seen with both moves", seen.size() == 4)


## The opening round with nobody moving and no war, and what each action costs.
func _round_by_hand() -> void:
	var core := _core(1, {}, 0.0)
	var events := _play(core, ALL_QUIET)
	_is("a quiet round has only income and payments", events.size() == 2)
	# 0.97 * 0.7 + 0.03 * (0.98 * 0.5 + 0.005), at a full surplus
	_near("the holder's income", events[0].earned[0], 0.69385)
	_near("the holder's treasury", core.state.treasury[0], 0.79385)
	core = _core(1, {}, 0.0)
	events = _play(core, ["lead", "court", "strike:0", "quiet"])
	var paid: Array[float] = [0.02, 0.02, 0.05, 0.0]
	for seat in CourtCore.SEATS:
		_near("cost of seat %d" % seat, 0.1 + _event(events, "income").earned[seat] - core.state.treasury[seat], paid[seat])
	_is("who courts and who is away in peace", _event(events, "court") == {"type": "court", "seats": [1], "away": []})


func _pays(to: int, pay: float) -> Array:
	var pays := [0.0, 0.0, 0.0, 0.0]
	pays[to] = pay
	return pays


func _orders() -> void:
	var core := _core(1, _figurehead(), 0.0)
	_is("orders are taken", core.give_orders([{"pays": _pays(1, 0.01), "works": 0.02}, {}, {}, {}]).is_empty())
	_play(core, ALL_QUIET)
	_is("what is left out stays", core.give_orders([{"works": 0.03}, {}, {}, {}]).is_empty() and core.state.pays[0][1] == 0.01)
	_is("the last word on works counts", core.state.works[0] == 0.03)
	core.state.treasury[0] = 0.15
	var before := core.state.duplicate(true)
	var refused: Array = [
		{"pays": [0.1, 0.0, 0.0, 0.0]}, {"pays": _pays(1, -0.1)}, {"pays": _pays(1, NAN)}, {"pays": [0.0]}, {"works": -1.0}, {"works": INF},
		{"deal": {"to": 0, "target": 1, "pay": 0.1}}, {"deal": {"to": 1, "target": 1, "pay": 0.1}}, {"deal": {"to": 1, "target": 0, "pay": 0.1}},
		{"deal": {"to": 1, "target": 2, "pay": 0.0}}, {"deal": {"to": 1, "target": 2, "pay": 0.11}}, {"deal": {"to": 1, "target": 4, "pay": 0.1}},
	]
	for order: Dictionary in refused:
		var events := core.give_orders([order, {"works": 0.5}, {}, {}])
		_is("order %s is refused" % order, events.size() == 1 and events[0].type == "illegal" and core.state == before)
	_is("three orders are refused", core.give_orders([{}, {}, {}])[0].type == "illegal")
	_is("what is left after a strike can be offered", core.give_orders([{"deal": {"to": 1, "target": 2, "pay": 0.09}}, {}, {}, {}]).is_empty())
	_play(core, ALL_QUIET)
	_is("a deal is for one round", core.state.deal[0].is_empty() and core.state.asked[0].to == 1)


## 0 has 0.1 in the treasury and orders 0.3 and 0.1; 1 pays 2 as he ordered.
func _payments() -> void:
	var core := _core(1, _figurehead(), 0.0)
	core.give_orders([{"pays": _pays(1, 0.3), "works": 0.1}, {"pays": _pays(2, 0.05)}, {}, {}])
	core.state.treasury = [0.0, 0.1, 0.0, 0.0]
	core.state.government.actors[0].revenue = 0.0
	core.state.government.actors[1].revenue = 0.6
	var events := _play(core, ALL_QUIET)
	var earned: Array = _event(events, "income").earned
	var paid := _event(events, "payments")
	_is("who falls short is told", paid.short == [true, false, false, false])
	_near("the payment shrinks in proportion", paid.paid[0][1], 0.75 * earned[0])
	_near("and so do the works", paid.works[0], 0.25 * earned[0])
	_near("nothing is left", core.state.treasury[0], 0.0)
	_near("the payer pays and is paid", core.state.treasury[1], 0.1 + earned[1] - 0.05 + 0.75 * earned[0])
	_near("the receiver has it", core.state.treasury[2], earned[2] + 0.05)
	_near("the receiver sees what was ordered", core.view(1).gets[0], 0.3)
	_near("and what came", core.view(1).got[0], 0.75 * earned[0])
	_near("a bystander sees nothing", core.view(3).got.max() + core.view(3).gets.max(), 0.0)


func _land() -> void:
	_near("the whole pool on belts", CourtCore.pool(_figurehead(), 0.0, 0.4), 1.0)
	_near("the whole pool on a neglected planet", CourtCore.pool(_figurehead(), 1.0, 0.4), 0.4)
	_near("half and half", CourtCore.pool(_figurehead(), 0.5, 0.4), 0.7)
	_near("productivity of 0.1 in works", CourtCore.productivity_for(0.1), 0.7)
	_near("productivity has a top", CourtCore.productivity_for(1.0), 1.0)
	var core := _core(1, _figurehead(), 0.0, 1.0)
	core.give_orders([{"works": 0.05}, {"works": 0.05}, {}, {}])
	_near("the opening round pays in full", _sum(_event(_play(core, ALL_QUIET), "income").earned), 1.0)
	# 5% of the way from 1 to 0.7
	_near("productivity moves", core.state.productivity, 0.985)
	_near("and the next round pays less", _sum(_event(_play(core, ALL_QUIET), "income").earned), 0.985)


func _promises() -> void:
	var seen := {}
	for from in SEEDS:
		for kept: bool in [true, false]:
			var core := _core(from, _figurehead(), 0.0)
			core.state.treasury = [1.0, 1.0, 1.0, 1.0]
			core.give_orders([{}, {}, {"deal": {"to": 3, "target": 1, "pay": 0.4}, "pays": _pays(0, 5.0)}, {}])
			_is("the offer is shown to whom it is made", core.view(3).offers == [{"from": 2, "target": 1, "pay": 0.4}])
			var events := _play(core, ["quiet", "quiet", "strike:1", "quiet"], [NOBODY, NOBODY, NOBODY, 2])
			var won: bool = _event(events, "strike").won
			_is("he owes if he won", core.state.owed.size() == int(won))
			if not won:
				_is("and else the round is over", core.state.round == 1 and _event(events, "promise").is_empty())
				continue
			var before: Array = core.state.treasury.duplicate()
			_is("the round waits", core.state.round == 0 and _play(core, ALL_QUIET)[0].type == "illegal")
			_is("and takes no orders", core.give_orders([{}, {}, {}, {}])[0].type == "illegal")
			_is("nor half an answer", core.settle([])[0].type == "illegal")
			events = core.settle([kept])
			seen[kept] = true
			_is("the round is over", core.state.round == 1 and core.state.owed.is_empty())
			_is("a word is told to the two", not _event(CourtCore.told(events, 3), "promise").is_empty())
			_is("and to the others if broken", _event(CourtCore.told(events, 0), "promise").is_empty() == kept)
			_near("the helper is paid or not", core.state.treasury[3] - before[3], 0.4 if kept else 0.0)
			# He ordered more than he has, so what he does not pay for the deal goes to 0.
			_near("the deal goes before the standing payments", core.state.treasury[0] - before[0], before[2] - (0.4 if kept else 0.0))
			_near("trust", core.state.trust[2], 1.0 if kept else 0.75)
			_play(core, ALL_QUIET)
			_near("trust comes back slowly", core.state.trust[2], 1.0 if kept else 0.76)
	_is("a promise kept and one broken seen", seen.size() == 2)
	for helper: Array in [[NOBODY, 1], [2, 0]]:
		var core := _core(1, _figurehead(), 0.0)
		core.state.treasury[2] = 1.0
		core.give_orders([{}, {}, {"deal": {"to": 3, "target": 1, "pay": 0.4}}, {}])
		for from in SEEDS:
			core.rng.seed = from
			core.state.round = 0
			core.state.deal[2] = {"to": 3, "target": 1, "pay": 0.4}
			core.state.treasury[2] = 1.0
			_play(core, ["quiet", "quiet", "strike:%d" % helper[1], "quiet"], [NOBODY, NOBODY, NOBODY, helper[0]])
			_is("nothing is owed to who did not help, or for another strike", core.state.owed.is_empty())


## Two histories that differ only in what 0 and 1 do in secret look the same to 2 and 3, round after round. The treasuries
## are full, as a payment that falls short may show in the public works.
func _secrets() -> void:
	_look_the_same({})
	_look_the_same(BOTH)
	# Whom a seat backs is in no view before the round is played, as it is only told with the actions.
	var core := _core(3, _figurehead(), 0.0)
	core.state.treasury = [1.0, 1.0, 1.0, 1.0]
	core.give_orders([{"deal": {"to": 1, "target": 2, "pay": 0.5}, "pays": _pays(3, 0.123)}, {}, {}, {}])
	_is("the target does not see the deal", core.view(2).offers.is_empty() and not str(core.view(2)).contains("0.123"))
	_is("a kept word is not told to others", CourtCore.told([{"type": "promise", "seat": 0, "to": 1, "pay": 0.5, "kept": true}], 2).is_empty())
	_is("nor the price of a broken one", not CourtCore.told([{"type": "promise", "seat": 0, "to": 1, "pay": 0.5, "kept": false}], 2)[0].has("pay"))


## 1 rules, and shuts out 2 if there are posts.
func _look_the_same(rules: Dictionary) -> void:
	var one := _core(5, _figurehead(), 0.2, 0.5, rules)
	var other := _core(5, _figurehead(), 0.2, 0.5, rules)
	for core: CourtCore in [one, other]:
		core.state.treasury = [100.0, 100.0, 1.0, 1.0]
	other.state.treasury[0] = 50.0
	for i in 10:
		var open := {"posts": [true, true, false, true]} if not rules.is_empty() else {}
		var secret := {"pays": _pays(0, 0.7), "deal": {"to": 0, "target": 3, "pay": 0.1}}
		var taken := one.give_orders([{"pays": _pays(1, 0.3), "works": 0.1, "deal": {"to": 1, "target": 2, "pay": 0.2}}, open, {"works": 0.01}, {}])
		taken += other.give_orders([{"pays": _pays(1, 0.0), "works": 0.1}, open.merged(secret), {"works": 0.01}, {}])
		_is("round %d: the orders are legal" % i, taken.is_empty())
		var differs := one.view(1) != other.view(1) and one.view(0) != other.view(0)
		_is("round %d: the two can tell" % i, differs)
		var told: Array = []
		for core: CourtCore in [one, other]:
			var known := [core.view(2), core.view(3), core.legal_actions(0), core.legal_actions(1), core.legal_actions(2), core.legal_actions(3)]
			var events := _play(core, ["quiet", "court", "strike:0", "lead"], [1, NOBODY, NOBODY, 2])
			known.append_array([CourtCore.told(events, 2), CourtCore.told(events, 3)])
			told.append(known)
		_is("round %d: the others cannot" % i, told[0] == told[1])


func _sum(numbers: Array) -> float:
	return numbers.reduce(func(sum: float, number: float) -> float: return sum + number, 0.0)


func _refusals() -> void:
	var core := _core(3, _figurehead())
	core.state.treasury[3] = 0.01
	var before := core.state.duplicate(true)
	var dice := core.rng.state
	var refused: Array = [
		["assert", "quiet", "assert", "quiet"], ["usurp", "quiet", "quiet", "quiet"], ["strike:0", "quiet", "quiet", "quiet"],
		["quiet", "quiet", "quiet", "court"], ["quiet", "", "quiet", "quiet"], ["quiet", "quiet", "quiet"], [],
		["quiet", "quiet", "quiet", "quiet", "quiet"],
	]
	for choices: Array in refused:
		var events := _play(core, choices)
		_is("%s is refused" % [choices], events.size() == 1 and events[0].type == "illegal")
		_is("%s changes nothing" % [choices], core.state == before and core.rng.state == dice)
	for backs: int in [0, 4, -2]:
		_is("0 cannot back %d" % backs, _play(core, ALL_QUIET, [backs, NOBODY, NOBODY, NOBODY])[0].type == "illegal" and core.state == before)
	core.state.round = CourtCore.ROUNDS
	_is("nothing is legal when it is over", _play(core, ALL_QUIET)[0].type == "illegal")


## A round of anything legal, with orders (on the posts too, if that rule is on) and backing. Returns its events.
func _any(core: CourtCore, dice: RandomNumberGenerator) -> Array[Dictionary]:
	var orders := []
	for seat in CourtCore.SEATS:
		var others := range(CourtCore.SEATS).filter(func(i: int) -> bool: return i != seat)
		var order := {}
		if dice.randf() < 0.2:
			order.pays = _pays(others[dice.randi() % 3], dice.randf() * 0.5)
			order.works = dice.randf() * 0.2
		var most := CourtCore.most_to_offer(core.state.treasury[seat])
		if most > 0.0:
			order.deal = {"to": others[dice.randi() % 3], "pay": most}
			others.erase(order.deal.to)
			order.deal.target = others[dice.randi() % 2]
		if core.state.rules.posts and seat == GovernmentRules.ruler(core.state.government, core.state.threat) and dice.randf() < 0.3:
			order.posts = range(CourtCore.SEATS).map(func(i: int) -> bool: return i == seat or dice.randf() < 0.5)
		orders.append(order)
	var events := core.give_orders(orders)
	var choices := []
	for seat in CourtCore.SEATS:
		var menu := core.legal_actions(seat)
		var backs := dice.randi() % CourtCore.SEATS
		choices.append({"action": menu[dice.randi() % menu.size()].id, "backs": NOBODY if backs == seat else backs})
	events.append_array(core.apply_round(choices))
	if not core.state.owed.is_empty():
		events.append_array(core.settle(core.state.owed.map(func(_owed: Dictionary) -> bool: return dice.randf() < 0.5)))
	return events


func _same_seed() -> void:
	var first := _story(1, 5)
	var again := _story(1, 5)
	_is("the same seed and choices give the same history", first == again)
	_is("another seed gives another", first != _story(2, 5))
	_is("other choices give another", first != _story(1, 6))


func _story(from: int, choosing: int) -> Array:
	var core := _core(from)
	var dice := RandomNumberGenerator.new()
	dice.seed = choosing
	var story := []
	while not core.is_over():
		var events := _any(core, dice)
		story.append([events, core.state.duplicate(true)])
	return story


func _histories() -> void:
	_histories_under({})
	for rules: Dictionary in [{"spoils": true}, {"posts": true}, BOTH]:
		_histories_under(rules)


func _histories_under(rules: Dictionary) -> void:
	var seen := {}
	# The lowest productivity there can be: neglected, and with posts for the ruler alone.
	var least := CourtCore.NEGLECTED * (0.55 if rules.has("posts") else 1.0)
	for from in SEEDS:
		var core := _core(from, _figurehead() if from % 2 == 0 else {}, 0.5, from / (SEEDS - 1.0), rules)
		var dice := RandomNumberGenerator.new()
		dice.seed = from
		while not core.is_over():
			var had := _sum(core.state.treasury)
			var productivity: float = core.state.productivity
			var played: int = core.state.round
			for event in _any(core, dice):
				seen[event.type] = true
				if event.type == "income":
					had += _sum(event.earned)
				elif event.type == "payments":
					had -= _sum(event.works)
			had -= _sum(core.state.last.map(func(id: String) -> float: return CourtCore.COST[id.get_slice(":", 0)]))
			_near("seed %d: income in, costs and works out, no more" % from, _sum(core.state.treasury), had)
			_is("the round is counted once", core.state.round == played + 1)
			_is("productivity moves at most a twentieth", absf(core.state.productivity - productivity) <= 0.05 * (1.0 - least) + 1e-9)
			_whole("seed %d, round %d" % [from, core.state.round], core, least)
	for type: String in ["offer", "war", "court", "strike", "assert", "usurp", "replace", "void", "income", "promise", "payments"]:
		_is("some history has %s" % type, seen.has(type))
	_is("no menu choice is refused", not seen.has("illegal"))
	_is("posts are only told of under their rule", seen.has("posts") == rules.has("posts"))


func _whole(what: String, core: CourtCore, least: float) -> void:
	var government: Dictionary = core.state.government
	var in_range: bool = government.prestige >= 0.0 and government.prestige <= 1.0
	for kind in GovernmentRules.KINDS:
		var total := 0.0
		for actor: Dictionary in government.actors:
			total += actor[kind]
			in_range = in_range and actor[kind] >= 0.0 and actor[kind] <= 1.0 + 1e-9
		_near("%s: %s sums to 1" % [what, kind], total, 1.0)
	for actor: Dictionary in government.actors:
		in_range = in_range and actor.claim >= 0.0 and actor.claim <= 1.0
	for trust: float in core.state.trust:
		in_range = in_range and trust >= 0.0 and trust <= 1.0
	in_range = in_range and core.state.productivity >= least - 1e-9 and core.state.productivity <= 1.0
	for treasury: float in core.state.treasury:
		in_range = in_range and treasury >= 0.0
	_is("%s: all in range" % what, in_range)


## Every chance on the menus of the hand-worked state, against how often it comes true. Seat 3 courts and seat 2 strikes as
## well, so the choices of the others are seen not to change a chance.
func _chances() -> void:
	for move: Array in [[0, "assert"], [1, "usurp"], [1, "strike:2"], [2, "strike:1"], [0, "strike:1"]]:
		var seat: int = move[0]
		var what := "%s of %d" % [move[1], seat]
		var shown: float = CourtCore.find(_core(0, _figurehead()).legal_actions(seat), move[1]).chance
		var choices: Array[String] = ["quiet", "quiet", "strike:1", "court"]
		choices[seat] = move[1]
		var won := 0
		var as_shown := true
		for from in ROLLS:
			for event in _play(_core(from, _figurehead()), choices):
				if event.type == String(move[1]).get_slice(":", 0) and event.seat == seat:
					won += int(event.won)
					as_shown = as_shown and event.chance == shown
		_is("%s: with nobody backing, the event has the menu's chance" % what, as_shown)
		_often(what, won, ROLLS, shown)
	var wars := 0
	var victories := 0
	var falls := 0
	var lead := CourtCore.find(_core(0).legal_actions(0), "lead")
	for from in ROLLS:
		var war := _event(_play(_core(from), ["lead", "quiet", "quiet", "quiet"]), "war")
		if not war.is_empty():
			wars += 1
			victories += int(war.won)
			falls += int(war.fell)
	_often("war", wars, ROLLS, lead.war_chance)
	_often("war won", victories, wars, lead.chance)
	_often("commander falls", falls, wars - victories, 0.2)


func _often(what: String, times: int, of: int, chance: float) -> void:
	_near("%s: as often as shown" % what, float(times) / of, chance, ERRORS * sqrt(chance * (1.0 - chance) / of))


func _pick(core: CourtCore, style: String, seat: int, forbidden: String = "") -> String:
	return CourtBots.choose(style, core.view(seat), core.legal_actions(seat), forbidden).action


func _bots() -> void:
	var start := _core(1)
	var opening := {"soldier": "lead", "courtier": "court", "quiet": "quiet", "usurper": "lead", "balancer": "court"}
	for style: String in opening:
		_is("%s opens with %s" % [style, opening[style]], _pick(start, style, 1) == opening[style])
	_is("a usurper usurps at 0.54", _pick(_core(1, _figurehead()), "usurper", 1) == "usurp")
	var weak := _figurehead()
	weak.actors[1].force = 0.3
	weak.actors[2].force = 0.4
	# (0.4 + 0.3 * joining) against 0.3
	_is("a balancer strikes the ruler when he can", _pick(_core(1, weak), "balancer", 2) == "strike:1")
	_is("a balancer who rules courts", _pick(_core(1, weak), "balancer", 1) == "court")
	var schemer := _core(1, _figurehead())
	for kind: String in CourtCore.COST:
		var picked := _pick(schemer, "schemer", 2, kind).get_slice(":", 0)
		_is("a schemer does not pick a forbidden %s" % kind, picked != kind)
	schemer.state.treasury[2] = 0.0
	_is("but is quiet if nothing else is left", _pick(schemer, "schemer", 2, "quiet") == "quiet")
	for style in CourtBots.STYLES:
		for land: float in [0.0, 1.0]:
			_plays_by_the_rules(style, _core(2, {}, 0.2, land))
	for style: String in CourtBots.STYLES + ["buyer"]:
		for rules: Dictionary in [{"spoils": true}, {"posts": true}, BOTH]:
			_plays_by_the_rules(style, _core(2, {}, 0.2, 0.5, rules))


## Four bots of a style play a game. They are only given copies, and orders and choices must be legal.
func _plays_by_the_rules(style: String, core: CourtCore) -> void:
	var legal := true
	while not core.is_over():
		var before := core.state.duplicate(true)
		var dice := core.rng.state
		var orders := range(CourtCore.SEATS).map(func(seat: int) -> Dictionary: return CourtBots.orders(style, core.view(seat)))
		legal = legal and core.state == before and core.give_orders(orders).is_empty()
		before = core.state.duplicate(true)
		var choices := range(CourtCore.SEATS).map(func(seat: int) -> Dictionary:
			return CourtBots.choose(style, core.view(seat), core.legal_actions(seat)))
		legal = legal and core.state == before and core.rng.state == dice and core.apply_round(choices)[0].type != "illegal"
		if not core.state.owed.is_empty():
			core.settle(core.state.owed.map(func(owed: Dictionary) -> bool: return CourtBots.keeps(core.view(owed.seat))))
	_is("%s plays by the rules and touches nothing" % style, legal)


func _paying_bots() -> void:
	var core := _core(1)
	# The opening holder has just half of the force, and needs one more; a rival has 0.1 of the pool, and with 1 behind him
	# and 3 joining as far as the holder stands clear (0.7244 of power over 0.0919, so in full) even odds against him.
	var pays: Array = CourtBots.orders("narrow", core.view(0)).pays
	_is("narrow pays one key", pays[1] > 0.0 and pays[2] + pays[3] == 0.0)
	_near("as much as a rival could, and a little more", pays[1], 1.05 * 0.1 * 0.5)
	_is("narrow pays nobody when he is not first", CourtBots.orders("narrow", core.view(1)).pays.max() == 0.0)
	core.state.last[1] = "strike:0"
	pays = CourtBots.orders("narrow", core.view(0)).pays
	_is("nor a man who struck at him", pays[1] == 0.0 and pays[2] > 0.0)
	var wide := CourtBots.orders("wide", core.view(0))
	_is("wide pays all", wide.pays[1] > 0.0 and wide.pays[1] == wide.pays[2] and wide.pays[2] == wide.pays[3])
	_near("wide pays for works", wide.works, 0.25 * 0.7)
	_is("wide pays nothing when he is not first", CourtBots.orders("wide", core.view(1)).works == 0.0)
	core = _core(1, _figurehead(), 0.2, 0.0)
	core.state.treasury = [1.0, 1.0, 1.0, 1.0]
	var backs := func() -> int: return CourtBots.choose("quiet", core.view(3), core.legal_actions(3)).backs
	_is("a bot backs nobody for nothing", backs.call() == NOBODY)
	core.give_orders([{"pays": _pays(3, 0.05)}, {}, {"deal": {"to": 3, "target": 1, "pay": 0.1}}, {}])
	# 0.1 at the odds of 0.46 to 0.5 is 0.0479
	_is("he backs who pays more", backs.call() == 0)
	core.give_orders([{}, {}, {"deal": {"to": 3, "target": 1, "pay": 0.2}}, {}])
	_is("or offers more", backs.call() == 2)
	core.state.trust[2] = 0.5
	_is("and is trusted", backs.call() == 0)
	_is("a schemer keeps his word early", CourtBots.keeps(core.view(2)))
	core.state.round = CourtCore.ROUNDS - 1
	_is("and not in the last round", not CourtBots.keeps(core.view(2)))


## A strike of 2 at 1, who has half: 0.125 of each kind changes hands.
func _spoils() -> void:
	_is("both rules are off if they are not named", _core(1).state.rules == {"spoils": false, "posts": false})
	_near("one behind him: half each", CourtCore.spoils(_figurehead(), 2, [3])[3], 0.5)
	_near("two behind him: by force", CourtCore.spoils(_figurehead(), 2, [0, 3])[0], 0.2)
	_near("and all of it is shared", _sum(CourtCore.spoils(_figurehead(), 2, [0, 3])), 1.0)
	var bare := _figurehead()
	bare.actors[2].force = 0.0
	_is("a striker without force has it all if he is alone", CourtCore.spoils(bare, 2, []) == ([0.0, 0.0, 1.0, 0.0] as Array[float]))
	for case: Array in [
		[true, [3], true, [0.1, 0.375, 0.2625, 0.2625]], [true, [0, 3], true, [0.125, 0.375, 0.25, 0.25]],
		[true, [3], false, [0.1, 0.375, 0.325, 0.2]],
		# the striker alone bears the loss: 0.05 over 0.1, 0.5 and 0.2
		[false, [3], true, [0.10625, 0.53125, 0.15, 0.2125]],
	]:
		var government := _figurehead()
		CourtCore.end_strikes(government, [{"seat": 2, "target": 1, "won": case[0], "backers": case[1]}], case[2])
		_all_shares("spoils %s" % [case.slice(0, 3)], government, case[3])
	# Through a round, where 3 declares himself and 0 merely joins.
	var seen := {}
	for from in SEEDS:
		var core := _core(from, _figurehead(), 0.0, 0.0, {"spoils": true})
		var won: bool = _event(_play(core, ["quiet", "quiet", "strike:1", "quiet"], [NOBODY, NOBODY, NOBODY, 2]), "strike").won
		seen[won] = true
		var want := _figurehead()
		CourtCore.end_strikes(want, [{"seat": 2, "target": 1, "won": won, "backers": [3]}], true)
		_near("who merely joins gains nothing", want.actors[0].force, 0.1 if won else 0.10625)
		GovernmentRules.drift(want)
		GovernmentRules.grow_used(want, 0.0)
		_is("seed %d: a round shares the spoils so" % from, core.state.government == want)
	_is("a strike won and one lost seen", seen.size() == 2)


## 1 rules. Each other loses a twentieth if he is out.
func _keeping_out() -> void:
	for case: Array in [
		# 0.01 over 0.1, 0.5 and 0.2
		[[true, true, true, false], [0.10125, 0.50625, 0.2025, 0.19]],
		# 0.02 over 0.1 and 0.5
		[[true, true, false, false], [0.10333, 0.51667, 0.19, 0.19]],
		[[false, true, false, false], [0.095, 0.525, 0.19, 0.19]], [[true, true, true, true], [0.1, 0.5, 0.2, 0.2]],
	]:
		var government := _figurehead()
		CourtCore.keep_out(government, case[0])
		_all_shares("posts %s" % [case[0]], government, case[1])
	_near("productivity without two", CourtCore.productivity_for(1.0, [true, true, false, false]), 0.7)
	_near("with the ruler alone", CourtCore.productivity_for(1.0, [false, true, false, false]), 0.55)
	_near("with all", CourtCore.productivity_for(1.0, [true, true, true, true]), 1.0)
	_near("and with 0.1 in works, without one", CourtCore.productivity_for(0.1, [true, true, true, false]), 0.595)
	_is("nobody offers: the strongest with a post but the holder", CourtCore.commander(_figurehead(), [], [true, false, false, true]) == 3)
	_is("the holder if nobody else has one", CourtCore.commander(_figurehead(), [], [true, false, false, false]) == 0)


func _posts() -> void:
	var out := [true, true, true, false]
	var all := [true, true, true, true]
	var core := _core(1, _figurehead(), 0.0, 1.0, {"posts": true})
	_is("everybody has a post at first", core.view(3).posts == all)
	var before := core.state.duplicate(true)
	for case: Array in [[0, out], [3, all], [1, [true, false, true, true]], [1, [true, true]], [1, [1, 1, 1, 0]]]:
		var orders := [{}, {}, {}, {}]
		orders[case[0]] = {"posts": case[1]}
		_is("posts %s of %d are refused" % [case[1], case[0]], core.give_orders(orders)[0].id == "posts" and core.state == before)
	_is("and all without the rule", _core(1, _figurehead()).give_orders([{}, {"posts": all}, {}, {}])[0].id == "posts")
	_is("the ruler decides", core.give_orders([{}, {"posts": out}, {}, {"works": 1.0}]).is_empty() and core.view(0).posts == out)
	_is("the shut out may not offer to command", _ids(core, 3) == ["quiet", "court", "strike:0", "strike:1", "strike:2"])
	_is("and is not made to choose it", _play(core, ["quiet", "quiet", "quiet", "lead"])[0].type == "illegal")
	core.state.treasury = [9.0, 9.0, 9.0, 9.0]
	var events := _play(core, ALL_QUIET)
	_is("all are told", _event(CourtCore.told(events, 2), "posts") == {"type": "posts", "seat": 1, "out": [3]})
	var want := _figurehead()
	CourtCore.keep_out(want, out)
	GovernmentRules.drift(want)
	GovernmentRules.grow_used(want, 0.0)
	_is("a round takes a twentieth", core.state.government == want)
	# a twentieth of the way from 1 to 0.85
	_near("productivity falls", core.state.productivity, 0.9925)
	core.give_orders([{}, {}, {}, {}])
	_is("his word stands", not _event(_play(core, ALL_QUIET), "posts").is_empty())
	core.give_orders([{}, {"posts": all}, {}, {}])
	_is("until he takes it back", _event(_play(core, ALL_QUIET), "posts").is_empty())


## 1 rules, has shut out 2 and 3, and is struck at by all. If he falls, the round ends as if there had been no posts.
func _fallen_rulers() -> void:
	var seen := {}
	for from in SEEDS:
		var ends := []
		var events: Array[Dictionary] = []
		for rules: Dictionary in [{}, {"posts": true}]:
			var core := _core(from, _figurehead(), 0.0, 0.0, rules)
			if not rules.is_empty():
				core.give_orders([{}, {"posts": [true, true, false, false]}, {}, {}])
			events = _play(core, ["strike:1", "quiet", "strike:1", "strike:1"])
			ends.append(core.state)
		var fell := GovernmentRules.ruler(ends[1].government, 0.0) != 1
		seen[fell] = true
		_is("seed %d: posts for all when he falls" % from, ends[1].posts.has(false) != fell)
		_is("seed %d: and nobody loses by them then" % from, (ends[0].government == ends[1].government) == fell)
		_is("seed %d: it is told" % from, _event(events, "posts").out == ([] if fell else [2, 3]))
	_is("a ruler fallen and one who stands seen", seen.size() == 2)


## Seat 3 weighs what 1 pays him, who has half of everything, against his part of what 2 may take from him.
func _sharing_bots() -> void:
	var core := _core(1, {}, 0.2, 0.0, {"spoils": true})
	# As without spoils 0.1 * 0.5 a round, and besides an even chance of half of a quarter of the holder's two thirds.
	var pays: Array = CourtBots.orders("buyer", core.view(0)).pays
	for seat in range(1, CourtCore.SEATS):
		_near("the price counts the spoils", pays[seat], 1.05 * (0.05 + 0.5 * 0.5 * 0.25 * 2.0 / 3.0))
	_is("a buyer who does not rule pays nobody", CourtBots.orders("buyer", core.view(1)).pays.max() == 0.0)
	pays = CourtBots.orders("buyer", _core(1).view(0)).pays
	_near("without them it is that of narrow", pays[3], 1.05 * 0.05)
	for rules: Dictionary in [{}, {"spoils": true}]:
		core = _core(1, _figurehead(), 0.2, 0.0, rules)
		_is("nobody is expected to strike", _backs(core, 3) == NOBODY)
		core.state.last[2] = "strike:1"
		_is("spoils alone are worth backing him", _backs(core, 3) == (NOBODY if rules.is_empty() else 2))
		_is("the target does not back who strikes at him", _backs(core, 1) == NOBODY)
	# 0.46 / 0.96 * 0.25 * 0.5 * 0.5 a round is 0.02995
	core.give_orders([{}, {"pays": _pays(3, 0.029)}, {}, {}])
	_is("they are worth more than 0.029 a round", _backs(core, 3) == 2)
	core.give_orders([{}, {"pays": _pays(3, 0.031)}, {}, {}])
	_is("and less than 0.031", _backs(core, 3) == 1)


func _backs(core: CourtCore, seat: int) -> int:
	return CourtBots.choose("quiet", core.view(seat), core.legal_actions(seat)).backs


func _posting_bots() -> void:
	var core := _core(1, _figurehead(), 0.2, 0.0, {"posts": true})
	_is("narrow keeps the weakest who suffices", CourtBots.orders("narrow", core.view(1)).posts == [true, true, false, false])
	core.state.last[0] = "strike:1"
	_is("but not one who struck at him", CourtBots.orders("narrow", core.view(1)).posts == [false, true, true, false])
	core.state.backed[2] = 0
	var order := CourtBots.orders("narrow", core.view(1))
	_is("nor one who backed that", order.posts == [false, true, false, true])
	_is("he pays his key and nobody else", order.pays[3] > 0.0 and order.pays[0] + order.pays[2] == 0.0)
	for style: String in ["wide", "buyer", "balancer"]:
		_is("%s shuts nobody out" % style, not CourtBots.orders(style, core.view(1)).has("posts"))
	_is("nor may narrow if he does not rule", not CourtBots.orders("narrow", core.view(0)).has("posts"))
	core = _core(1, _figurehead(), 0.2, 0.0, {"posts": true})
	core.give_orders([{}, {"posts": [true, true, false, false]}, {}, {}])
	_is("the shut out back each other", _backs(core, 3) == 2 and _backs(core, 2) == 3 and _backs(core, 0) == NOBODY)
	# In ten rounds a share loses 2.376 rounds' worth, so 0.2 of all loses 0.4752, at 0.46 / 0.96 0.02277 a round.
	core.give_orders([{}, {"pays": _pays(3, 0.0225)}, {}, {}])
	_is("that is worth more than 0.0225 a round", _backs(core, 3) == 2)
	core.give_orders([{}, {"pays": _pays(3, 0.023)}, {}, {}])
	_is("and less than 0.023", _backs(core, 3) == 1)
	# He has 0.9: shut out, the others bring him 0.005 more, and cost 0.009 of a productivity of 0.97.
	var actors: Array[Dictionary] = [_actor(0.9, 1.0), _actor(0.1 / 3.0, 0.2), _actor(0.1 / 3.0, 0.2), _actor(0.1 / 3.0, 0.2)]
	var strong := {"holder": 0, "prestige": 1.0, "actors": actors}
	for land: float in [0.0, 1.0]:
		var posts: Array = CourtBots.orders("schemer", _core(1, strong, 0.2, land, {"posts": true}).view(0)).posts
		_is("a schemer shuts out if it pays, land %.0f" % land, posts == [true, land == 1.0, land == 1.0, land == 1.0])
