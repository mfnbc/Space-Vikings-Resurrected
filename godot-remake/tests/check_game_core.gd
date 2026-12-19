extends Node
## Holds scripts/core/game_core.gd: that setup puts the ship at L2 with a full tank, that legal_actions()
## lists one entry per affordable move plus a hold and every entry carries the whole menu shape, that an
## unknown id changes nothing, that a move charges the tank and moves the ship and the stardate on, that a
## hold costs time and keeps the place, and that a long random game never breaks the state.
##
##   godot --headless --path . res://tests/check_game_core.tscn

const GameCore = preload("res://scripts/core/game_core.gd")
const NavigatorRules = preload("res://scripts/rules/navigator_rules.gd")

## The keys every menu entry has.
const ACTION_KEYS := ["id", "kind", "label", "to", "energy", "days", "burn", "share", "exposed", "left"]
## The places the ship can be parked at in this slice.
const PLACES := ["L2", "GEOSYNC", "LOW", "FLAT"]

var _bad := 0
var _checked := 0


func _ready() -> void:
	_setup()
	_menu()
	_illegal()
	_move()
	_hold()
	_random_game()
	_replay()
	_ends()
	print("game core: %d checked, %d wrong" % [_checked, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func _near(what: String, got: float, want: float, tolerance: float = 1e-6) -> void:
	_checked += 1
	if absf(got - want) > tolerance:
		_bad += 1
		print("WRONG %s: got %.6f, want %.6f" % [what, got, want])


func _is(what: String, ok: bool) -> void:
	_checked += 1
	if not ok:
		_bad += 1
		print("WRONG %s" % what)


## A fresh core at `seed_value`, for a check that wants its own state.
func _core(seed_value: int = 1) -> RefCounted:
	var core := GameCore.new()
	core.setup(seed_value)
	return core


func _setup() -> void:
	var core := _core(1)
	_is("the ship starts at L2", String(core.state.parked_at) == "L2")
	_near("the tank starts full", float(core.state.energy), 62.0)
	_near("the stardate starts at 100", float(core.state.stardate), GameCore.START_STARDATE)
	_is("no turn has been taken", int(core.state.turn) == 0)
	_is("the seed is kept", int(core.state.seed) == 1)


func _menu() -> void:
	var core := _core(1)
	var legal: Array = core.legal_actions()
	_is("from L2 there are three choices", legal.size() == 3)
	var ids: Array = []
	for action in legal:
		ids.append(String(action.id))
		for key in ACTION_KEYS:
			_is("the entry %s has a %s" % [action.id, key], action.has(key))
	_is("from L2 the moves are to geosync and low orbit", ids == ["move:GEOSYNC", "move:LOW", "hold"])
	var hold_action: Dictionary = legal[2]
	_is("the hold is named for its length", String(hold_action.label) == "HOLD 10 DAYS")
	_is("a hold stays where the ship is", String(hold_action.to) == "L2")
	_near("a hold does not burn", float(hold_action.burn), 0.0)


func _illegal() -> void:
	var core := _core(1)
	var before: Dictionary = core.state.duplicate(true)
	var events: Array = core.apply("nonsense")
	_is("an unknown id answers with one event", events.size() == 1)
	_is("the event says it is illegal", String(events[0].type) == "illegal")
	_is("the event names the id", String(events[0].id) == "nonsense")
	for key in before.keys():
		_near("an unknown id leaves %s alone" % key, float(core.state[key]), float(before[key]))


func _move() -> void:
	var core := _core(1)
	var events: Array = core.apply("move:GEOSYNC")
	_is("a move answers with one event", events.size() == 1)
	_is("the event says it is a move", String(events[0].type) == "move")
	_is("the event says where it came from", String(events[0].from) == "L2")
	_is("the event says where it went to", String(events[0].to) == "GEOSYNC")
	_near("geosync is about 41.5 days down from L2", float(events[0].stardate), 141.5, 1.0)
	_is("the move costs a little of the tank", float(core.state.energy) >= 61.0 and float(core.state.energy) <= 61.4)
	_near("the event's energy is what was charged", float(events[0].energy), 62.0 - float(core.state.energy))
	_is("one turn has been taken", int(core.state.turn) == 1)
	_is("the ship is parked where the move went", String(core.state.parked_at) == "GEOSYNC")
	var legal: Array = core.legal_actions()
	_is("from GEOSYNC the first choice is flat space", String(legal[0].id) == "move:FLAT")


func _hold() -> void:
	var core := _core(1)
	core.apply("move:GEOSYNC")
	var stardate_before := float(core.state.stardate)
	var energy_before := float(core.state.energy)
	var events: Array = core.apply("hold")
	_is("a hold answers with one event", events.size() == 1)
	_is("the event says it is a hold", String(events[0].type) == "hold")
	_near("a hold takes ten days", float(core.state.stardate) - stardate_before, 10.0 * NavigatorRules.STARDATE_PER_DAY)
	_is("a hold leaves the place", String(core.state.parked_at) == "GEOSYNC")
	_near("holding geosync costs nothing", float(core.state.energy), energy_before)


## Twenty seeded games of up to sixty random choices each: the tank never runs negative or over-full, time
## only goes forward, and the ship is always at a place it can be.
func _random_game() -> void:
	for seed_value in range(1, 21):
		var core := _core(seed_value)
		var steps := 0
		while steps < 60 and not bool(core.is_over()):
			var legal: Array = core.legal_actions()
			if legal.is_empty():
				break
			var last_stardate := float(core.state.stardate)
			core.apply(String(legal[core.rng.randi() % legal.size()].id))
			steps += 1
			_is("seed %d step %d: the tank is not negative" % [seed_value, steps], float(core.state.energy) >= 0.0)
			_is("seed %d step %d: the tank is not over full" % [seed_value, steps], float(core.state.energy) <= 62.0)
			_is("seed %d step %d: time only goes forward" % [seed_value, steps], float(core.state.stardate) >= last_stardate)
			_is("seed %d step %d: the ship is somewhere it can be" % [seed_value, steps], PLACES.has(String(core.state.parked_at)))


## Ten seeds played twice with the same choices: every event of the second game is the first game's, word
## for word. Nothing but the seed and the action ids goes into an event, so the two lists must be equal.
func _replay() -> void:
	for seed_value in range(1, 11):
		var choices: Array = []
		var first := _played(seed_value, choices)
		var second := _played(seed_value, choices)
		_is("seed %d replays the same events" % seed_value, first == second)


## One seeded game of up to forty random actions, its events written down as strings. The ids it chose go
## into `choices`, so a second core can be played with exactly the same choices.
func _played(seed_value: int, choices: Array) -> Array:
	var core := _core(seed_value)
	var said: Array = []
	for step in 40:
		var legal: Array = core.legal_actions()
		if legal.is_empty() or bool(core.is_over()):
			break
		var id := String(legal[core.rng.randi() % legal.size()].id)
		choices.append(id)
		for event in core.apply(id):
			said.append(str(event))
	return said


## Past the campaign's last day there is no game left: is_over() says so and the menu is empty.
func _ends() -> void:
	var core := _core(3)
	core.state.stardate = GameCore.START_STARDATE + GameCore.MAX_DAYS + 1.0
	_is("the campaign is over past its last day", bool(core.is_over()))
	var legal: Array = core.legal_actions()
	_is("an ended game offers nothing", legal.size() == 0)

