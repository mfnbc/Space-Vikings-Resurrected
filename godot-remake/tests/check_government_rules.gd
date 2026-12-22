extends Node
## Holds scripts/rules/government_rules.gd: the values of one state and each outcome worked by hand, and what must be
## true of every history: shares stay whole, one holder always, the same seed plays the same.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_government_rules.tscn

const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

## The hand-worked figures are rounded to three or four places.
const HAND := 1e-3
const ROUNDS := 300
const SEEDS := 10
## Force counts 0.5 toward power at this threat.
const THREAT := 0.5

var _bad := 0
var _checked := 0


func _ready() -> void:
	_values()
	_start()
	_war_and_drift()
	_outcomes()
	_same_seed()
	_histories()
	print("government rules: %d checked, %d wrong" % [_checked, _bad])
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
		print("WRONG %s" % what)


func _rng(from: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = from
	return rng


func _actor(share: float, claim: float) -> Dictionary:
	return {"force": share, "revenue": share, "appointments": share, "claim": claim}


## The hand-worked state: holder 0 is a figurehead with a tenth of everything, 1 rules with half.
func _figurehead(claim: float = 1.0) -> Dictionary:
	var actors: Array[Dictionary] = [_actor(0.1, claim), _actor(0.5, 0.2), _actor(0.2, 0.2), _actor(0.2, 0.2)]
	return {"holder": 0, "prestige": 1.0, "actors": actors}


func _values() -> void:
	var state := _figurehead()
	_is("1 rules behind 0", GovernmentRules.ruler(state, THREAT) == 1)
	_near("name_of(0.2, 1)", GovernmentRules.name_of(0.2, 1.0), 0.6, HAND)
	_near("name_of(0.6, 1)", GovernmentRules.name_of(0.6, 1.0), 0.8, HAND)
	_near("name_of(0.4, 0.2)", GovernmentRules.name_of(0.4, 0.2), 0.46, HAND)
	_near("surplus(0.2)", GovernmentRules.surplus(0.2), 0.6, HAND)
	_near("keep_value", GovernmentRules.keep_value(state, 1), 0.45, HAND)
	_near("usurp_chance, own claim", GovernmentRules.usurp_chance(state, 1, 0.0), 0.5435, HAND)
	_near("usurp_value, own claim", GovernmentRules.usurp_value(state, 1, 0.0), 0.2609, HAND)
	_near("usurp_chance, sanction 0.8", GovernmentRules.usurp_chance(state, 1, 0.8), 0.7353, HAND)
	_near("usurp_value, sanction 0.8", GovernmentRules.usurp_value(state, 1, 0.8), 0.4191, HAND)
	_near("usurp_chance, sanction 1", GovernmentRules.usurp_chance(state, 1, 1.0), 0.8333, HAND)
	_near("usurp_value, sanction 1", GovernmentRules.usurp_value(state, 1, 1.0), 0.5, HAND)
	_near("assert_chance", GovernmentRules.assert_chance(state, THREAT), 0.5, HAND)
	_near("assert_value", GovernmentRules.assert_value(state, THREAT), 0.175, HAND)
	_near("accept_value", GovernmentRules.accept_value(state), 0.15, HAND)
	var doubted := _figurehead(0.6)
	_near("keep_value, claim 0.6", GovernmentRules.keep_value(doubted, 1), 0.40, HAND)
	_near("assert_chance, claim 0.6", GovernmentRules.assert_chance(doubted, THREAT), 0.4565, HAND)
	_near("assert_value, claim 0.6", GovernmentRules.assert_value(doubted, THREAT), 0.1438, HAND)
	_near("accept_value, claim 0.6", GovernmentRules.accept_value(doubted), 0.14, HAND)


func _start() -> void:
	var state := GovernmentRules.new_state()
	_whole("start", state)
	_is("the holder rules at the start", not GovernmentRules.has_figurehead(state, THREAT))
	# 0.5 * 0.5 + 0.5 * 0.75
	_near("power of the holder at the start", GovernmentRules.power(state, 0, THREAT), 0.625)


func _war_and_drift() -> void:
	var state := _figurehead()
	_is("the strongest but the holder is the general", GovernmentRules.general(state) == 1)
	GovernmentRules.fight_war(state, 1)
	_near("war: the winner's force", state.actors[1].force, 0.55)
	# a tenth of what the others have
	_near("war: the holder's force", state.actors[0].force, 0.09)
	GovernmentRules.drift(state)
	# deputies leave 0.98 * 0.55 + 0.005 = 0.544; less 0.03 of the way to 0.5; 0.5 and 0.03 of the way to 0.544
	_near("drift: force", state.actors[1].force, 0.54268)
	_near("drift: revenue", state.actors[1].revenue, 0.50132)
	_whole("war and drift", state)
	state = _figurehead(0.6)
	state.prestige = 0.5
	GovernmentRules.grow_used(state, THREAT)
	_near("used to: the holder's claim", state.actors[0].claim, 0.603)
	_near("used to: the ruler's claim", state.actors[1].claim, 0.203)
	_near("used to: a rival's claim", state.actors[2].claim, 0.2)
	_near("used to: prestige", state.prestige, 0.503)
	_commanders()


## Who commands the wars of a holder who never leads them, and of one who always does.
func _commanders() -> void:
	for leads: float in [0.0, 1.0]:
		var state := GovernmentRules.new_state()
		var rng := _rng(1)
		var as_told := true
		for i in ROUNDS:
			var holder: int = state.holder
			for event in GovernmentRules.play_round(state, 1.0, 0.0, rng, leads):
				if event.kind == "war":
					as_told = as_told and (event.actor == holder) == (leads == 1.0)
		_is("the holder commands at leads %.0f and not otherwise" % leads, as_told)


func _outcomes() -> void:
	var state := _figurehead()
	GovernmentRules.end_assertion(state, 1, true)
	_shares("assertion won", state, [0.35, 0.25, 0.2, 0.2])
	_near("assertion won: prestige", state.prestige, 1.0)
	state = _figurehead()
	GovernmentRules.end_assertion(state, 1, false)
	_shares("assertion lost", state, [0.05, 0.55, 0.2, 0.2])
	_near("assertion lost: claim", state.actors[0].claim, 0.4)
	_near("assertion lost: prestige", state.prestige, 0.8)
	state = _figurehead()
	GovernmentRules.end_usurpation(state, 1, 0.5, true)
	_shares("usurpation won", state, [0.0, 0.6, 0.2, 0.2])
	_near("usurpation won: prestige", state.prestige, 0.8)
	_near("usurpation won: old holder's claim", state.actors[0].claim, 0.2)
	_near("usurpation won: new holder's claim", state.actors[1].claim, 0.5)
	_is("usurpation won: the usurper holds the office", state.holder == 1)
	state = _figurehead()
	GovernmentRules.end_usurpation(state, 1, 0.0, false)
	_shares("usurpation lost", state, [0.15, 0.25, 0.3, 0.3])
	_is("usurpation lost: the holder stays", state.holder == 0)
	_near("usurpation lost: prestige", state.prestige, 1.0)
	_is("the label turns at 0.25", GovernmentRules.drops_office(0.24) and not GovernmentRules.drops_office(0.25))


func _shares(what: String, state: Dictionary, want: Array[float]) -> void:
	for kind in GovernmentRules.KINDS:
		for i in want.size():
			_near("%s: %s of %d" % [what, kind, i], state.actors[i][kind], want[i])


func _whole(what: String, state: Dictionary) -> void:
	for kind in GovernmentRules.KINDS:
		var total := 0.0
		var in_range := true
		for actor: Dictionary in state.actors:
			total += actor[kind]
			in_range = in_range and actor[kind] >= 0.0 and actor[kind] <= 1.0 + 1e-9
		_near("%s: %s sums to 1" % [what, kind], total, 1.0)
		_is("%s: %s in 0..1" % [what, kind], in_range)


func _same_seed() -> void:
	var first := _story(1)
	var again := _story(1)
	_is("the same seed gives the same history", first == again)
	_is("another seed gives another", first != _story(2))


func _story(from: int) -> Array:
	var state := _figurehead()
	var rng := _rng(from)
	var story := []
	for i in ROUNDS:
		var events := GovernmentRules.play_round(state, THREAT, 0.5, rng)
		story.append([events, state.duplicate(true)])
	return story


## Histories from the usual start and from a figurehead, so that assertions and usurpations are played as well. With
## little threat the ruler's rivals last longer, and with them the figurehead's chances.
func _histories() -> void:
	var seen := {}
	for from in SEEDS:
		for threat: float in [0.05, THREAT]:
			for sanction: float in [0.0, 0.8, 1.0]:
				_history(GovernmentRules.new_state(), threat, sanction, from, seen)
				_history(_figurehead(), threat, sanction, from, seen)
	for what: String in ["assertion won", "assertion lost", "usurpation won", "usurpation lost"]:
		_is("some history has an %s" % what, seen.has(what))


func _history(state: Dictionary, threat: float, sanction: float, from: int, seen: Dictionary) -> void:
	var rng := _rng(from)
	var one_holder := true
	var in_range := true
	for i in ROUNDS:
		var holder: int = state.holder
		for event in GovernmentRules.play_round(state, threat, sanction, rng):
			if event.kind == "war":
				continue
			seen["%s %s" % [event.kind, "won" if event.won else "lost"]] = true
			if event.kind == "usurpation" and event.won:
				holder = event.actor
		in_range = in_range and state.prestige >= 0.0 and state.prestige <= 1.0
		for actor: Dictionary in state.actors:
			in_range = in_range and actor.claim >= 0.0 and actor.claim <= 1.0
		one_holder = one_holder and state.holder == holder and holder >= 0 and holder < state.actors.size()
		_whole("seed %d, threat %.2f, sanction %.1f, round %d" % [from, threat, sanction, i], state)
	_is("one holder, changed only by usurpation: seed %d, threat %.2f, sanction %.1f" % [from, threat, sanction], one_holder)
	_is("claims and prestige in 0..1: seed %d, threat %.2f, sanction %.1f" % [from, threat, sanction], in_range)
