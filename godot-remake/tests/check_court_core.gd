extends Node
## Holds scripts/core/court_core.gd: each action's outcome worked by hand, what must be true of every history (shares stay
## whole, a refused round changes nothing, the same seed and choices play the same), and that the chance on the menu is
## the chance rolled.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_court_core.tscn

const CourtCore = preload("res://scripts/core/court_core.gd")
const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

## The hand-worked figures are rounded to four places.
const HAND := 1e-4
const SEEDS := 40
## How many seeds the chances are counted over, and how many standard errors they may be off.
const ROLLS := 4000
const ERRORS := 4.0
const ALL_QUIET: Array[String] = ["quiet", "quiet", "quiet", "quiet"]

var _bad := 0
var _checked := 0


func _ready() -> void:
	_menus()
	_commanders()
	_war()
	_court()
	_strikes()
	_office()
	_clashes()
	_round_by_hand()
	_refusals()
	_same_seed()
	_histories()
	_chances()
	_bots()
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


func _core(from: int, government: Dictionary = {}, threat: float = CourtCore.THREAT) -> CourtCore:
	var core := CourtCore.new()
	core.setup(from, threat)
	if not government.is_empty():
		core.state.government = government
	return core


func _shares(what: String, government: Dictionary, kind: String, want: Array[float]) -> void:
	for i in want.size():
		_near("%s: %s of %d" % [what, kind, i], government.actors[i][kind], want[i], HAND)


func _all_shares(what: String, government: Dictionary, want: Array[float]) -> void:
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
	# power 0.5 is a third of the way from a quarter to 1: 0.2 + 0.3 / 3 against 0.5
	_near("strike at the great", CourtCore.strike_chance(_figurehead(), 2, 1, 0.2), 0.375, HAND)
	_near("strike at the small: nobody joins", CourtCore.strike_chance(_figurehead(), 1, 2, 0.2), 0.7143, HAND)
	var government := _figurehead()
	CourtCore.end_strikes(government, [{"seat": 2, "target": 1, "won": true}])
	_all_shares("strike won", government, [0.1, 0.375, 0.325, 0.2])
	government = _figurehead()
	CourtCore.end_strikes(government, [{"seat": 2, "target": 1, "won": false}])
	# 0.05 over 0.1, 0.5 and 0.2
	_all_shares("strike lost", government, [0.10625, 0.53125, 0.15, 0.2125])
	var strikes: Array[Dictionary] = [
		{"seat": 0, "target": 1, "won": true}, {"seat": 1, "target": 2, "won": false}, {"seat": 2, "target": 1, "won": true},
		{"seat": 3, "target": 1, "won": true},
	]
	government = _figurehead()
	CourtCore.end_strikes(government, strikes)
	# 1 loses three quarters to them and the last to his own failure, 0.125 over 0.1, 0.2 and 0.2
	_all_shares("all strike", government, [0.25, 0.0, 0.375, 0.375])
	strikes.reverse()
	var reversed := _figurehead()
	CourtCore.end_strikes(reversed, strikes)
	_all_shares("strikes have no order", reversed, [0.25, 0.0, 0.375, 0.375])


## The office moves through a whole round, with the shares taken from GovernmentRules and drifted as it does.
func _office() -> void:
	_near("assert on the menu", CourtCore.find(_core(1, _figurehead()).legal_actions(0), "assert").chance, 0.5, HAND)
	# 0.5 / (0.5 + 0.1 + 0.8 * 0.4)
	_near("usurp on the menu", CourtCore.find(_core(1, _figurehead()).legal_actions(1), "usurp").chance, 0.5435, HAND)
	var core := _core(1, _figurehead(), 0.0)
	var events := core.apply_round(["quiet", "replace", "quiet", "quiet"])
	_is("replaced", _event(events, "replace") == {"type": "replace", "seat": 1, "target": 0})
	var want := _figurehead()
	GovernmentRules.end_assertion(want, 1, false)
	_near("replaced: before drift", want.actors[1].revenue, 0.55)
	GovernmentRules.drift(want)
	GovernmentRules.grow_used(want, 0.0)
	_is("replaced: as after a lost assertion", core.state.government == want)
	# claim 0.403 and prestige 0.803 lend 0.6427, so a surplus of 0.8213
	_near("replaced: income", _event(events, "income").earned[1], want.actors[1].revenue * 0.8213, HAND)
	for kind: String in ["assert", "usurp"]:
		var seen := {}
		for from in SEEDS:
			core = _core(from, _figurehead(), 0.0)
			var event := _event(core.apply_round(["assert", "quiet", "quiet", "quiet"] if kind == "assert" else ["quiet", "usurp", "quiet", "quiet"]), kind)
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
			var events := core.apply_round(["assert", move, "quiet", "quiet"])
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
	var events := core.apply_round(ALL_QUIET)
	_is("a quiet round has only income", events.size() == 1)
	# 0.97 * 0.7 + 0.03 * (0.98 * 0.5 + 0.005), at a full surplus
	_near("the holder's income", events[0].earned[0], 0.69385)
	_near("the holder's treasury", core.state.treasury[0], 0.79385)
	core = _core(1, {}, 0.0)
	events = core.apply_round(["lead", "court", "strike:0", "quiet"])
	var paid: Array[float] = [0.02, 0.02, 0.05, 0.0]
	for seat in CourtCore.SEATS:
		_near("cost of seat %d" % seat, 0.1 + _event(events, "income").earned[seat] - core.state.treasury[seat], paid[seat])
	_is("who courts and who is away", _event(events, "court") == {"type": "court", "seats": [1], "away": [0]})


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
		var events := core.apply_round(choices)
		_is("%s is refused" % [choices], events.size() == 1 and events[0].type == "illegal")
		_is("%s changes nothing" % [choices], core.state == before and core.rng.state == dice)
	core.state.round = CourtCore.ROUNDS
	_is("nothing is legal when it is over", core.apply_round(ALL_QUIET)[0].type == "illegal")


func _any(core: CourtCore, dice: RandomNumberGenerator) -> Array[String]:
	var choices: Array[String] = []
	for seat in CourtCore.SEATS:
		var menu := core.legal_actions(seat)
		choices.append(menu[dice.randi() % menu.size()].id)
	return choices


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
		var events := core.apply_round(_any(core, dice))
		story.append([events, core.state.duplicate(true)])
	return story


func _histories() -> void:
	var seen := {}
	for from in SEEDS:
		var core := _core(from, _figurehead() if from % 2 == 0 else {}, 0.5)
		var dice := RandomNumberGenerator.new()
		dice.seed = from
		while not core.is_over():
			for event in core.apply_round(_any(core, dice)):
				seen[event.type] = true
			_whole("seed %d, round %d" % [from, core.state.round], core)
	for type: String in ["offer", "war", "court", "strike", "assert", "usurp", "replace", "void", "income"]:
		_is("some history has %s" % type, seen.has(type))
	_is("no menu choice is refused", not seen.has("illegal"))


func _whole(what: String, core: CourtCore) -> void:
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
	for treasury: float in core.state.treasury:
		in_range = in_range and treasury >= 0.0
	_is("%s: all in range" % what, in_range)


## Every chance on the menus of the hand-worked state, against how often it comes true. Seat 3 courts and seat 2 strikes
## as well, so the choices of the others are seen not to change a chance.
func _chances() -> void:
	for move: Array in [[0, "assert"], [1, "usurp"], [1, "strike:2"], [2, "strike:1"], [0, "strike:1"]]:
		var seat: int = move[0]
		var shown: float = CourtCore.find(_core(0, _figurehead()).legal_actions(seat), move[1]).chance
		var choices: Array[String] = ["quiet", "quiet", "strike:1", "court"]
		choices[seat] = move[1]
		var won := 0
		var as_shown := true
		for from in ROLLS:
			for event in _core(from, _figurehead()).apply_round(choices):
				if event.type == String(move[1]).get_slice(":", 0) and event.seat == seat:
					won += int(event.won)
					as_shown = as_shown and event.chance == shown
		_is("%s of %d: the event has the menu's chance" % [move[1], seat], as_shown)
		_often("%s of %d" % [move[1], seat], won, ROLLS, shown)
	var wars := 0
	var victories := 0
	var falls := 0
	var lead := CourtCore.find(_core(0).legal_actions(0), "lead")
	for from in ROLLS:
		var war := _event(_core(from).apply_round(["lead", "quiet", "quiet", "quiet"]), "war")
		if not war.is_empty():
			wars += 1
			victories += int(war.won)
			falls += int(war.fell)
	_often("war", wars, ROLLS, lead.war_chance)
	_often("war won", victories, wars, lead.chance)
	_often("commander falls", falls, wars - victories, 0.2)


func _often(what: String, times: int, of: int, chance: float) -> void:
	_near("%s: as often as shown" % what, float(times) / of, chance, ERRORS * sqrt(chance * (1.0 - chance) / of))


func _bots() -> void:
	var start := _core(1)
	var opening := {"soldier": "lead", "courtier": "court", "quiet": "quiet", "usurper": "lead", "balancer": "court"}
	for style: String in opening:
		_is("%s opens with %s" % [style, opening[style]], start.policy(style, 1) == opening[style])
	_is("a usurper usurps at 0.54", _core(1, _figurehead()).policy("usurper", 1) == "usurp")
	var weak := _figurehead()
	weak.actors[1].force = 0.3
	weak.actors[2].force = 0.4
	# (0.4 + 0.3 * joining) against 0.3
	_is("a balancer strikes the ruler when he can", _core(1, weak).policy("balancer", 2) == "strike:1")
	_is("a balancer who rules courts", _core(1, weak).policy("balancer", 1) == "court")
	for style in CourtCore.STYLES:
		var core := _core(2)
		var dice := core.rng.state
		var legal := true
		while not core.is_over():
			var choices: Array[String] = []
			for seat in CourtCore.SEATS:
				var before := core.state.duplicate(true)
				choices.append(core.policy(style, seat))
				legal = legal and core.state == before and core.rng.state == dice
			legal = legal and core.apply_round(choices)[0].type != "illegal"
			dice = core.rng.state
		_is("%s plays by the rules and touches nothing" % style, legal)
