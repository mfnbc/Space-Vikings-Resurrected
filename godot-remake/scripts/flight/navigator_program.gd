extends RefCounted
## The navigator's console program: from the key O in the flight, a menu of orbital moves from where the
## ship is parked; the pick is paid for, flown as a film on the orbital map, and the ship's place, energy
## and stardate updated. Rules are scripts/rules/navigator_rules.gd; the map shows the move with
## vector_radar.gd show_transfer / pick_transfer / end_transfer.

const NavigatorRules = preload("res://scripts/rules/navigator_rules.gd")
const ApproachRules = preload("res://scripts/rules/approach_rules.gd")
const MapRules = preload("res://scripts/rules/map_rules.gd")

const NAME_WIDTH := 17

var _console: Node
var _radar: Control


## Runs the navigator to its end (RETURN or a completed move).
func run(console: Node, radar: Control) -> void:
	_console = console
	_radar = radar
	var said: Array = []
	while true:
		var place: String = GameState.parked_at
		if not NavigatorRules.NAMES.has(place):
			await _console.say(["NOT PARKED."], 2.0)
			_console.close()
			return
		var moves: Array = NavigatorRules.moves(place, GameState.ship_energy)
		moves.append(NavigatorRules.hold(place, 10.0, GameState.ship_energy))
		var items := _items(moves)
		items.append("RETURN")
		var header := _header(place)
		var choice: int = await _console.menu("ORBITAL MOVES", items, said, header, items.size())
		if choice == items.size():
			_console.close()
			return
		var move: Dictionary = moves[choice - 1]
		if not move.affordable:
			said = ["NOT ENOUGH ENERGY FOR THAT."]
			continue
		GameState.ship_energy = maxf(GameState.ship_energy - move.energy, 0.0)
		GameState.stardate += move.days * NavigatorRules.STARDATE_PER_DAY
		var is_hold: bool = move.to == place and String(move.name).begins_with("HOLD")
		if is_hold:
			continue
		await _film(place, move.to, move)
		GameState.parked_at = move.to


## The menu's two header lines: where the ship is and what each column is.
func _header(place: String) -> Array:
	var lines: Array = [
			"PARKED AT %s. ENERGY %d" % [NavigatorRules.NAMES[place], int(GameState.ship_energy)],
			"   " + "MOVE".rpad(NAME_WIDTH) + "E".lpad(4) + "DAYS".lpad(5) + "LEFT".lpad(5),
	]
	return lines


func _items(moves: Array) -> Array:
	var items: Array = []
	for move in moves:
		var row: String = String(move.name).rpad(NAME_WIDTH) \
				+ ("%.1f" % move.energy).lpad(4) \
				+ NavigatorRules.days_text(move.days).lpad(5) \
				+ ("%d" % roundi(move.left)).lpad(5) \
				+ (" !DEF" if move.exposed else "")
		if not move.affordable:
			row += " !"
		items.append(row)
	return items


## The transfer flown on the radar, the console reading out where the ship is. A key skips it.
func _film(from_place: String, to_place: String, move: Dictionary) -> void:
	var r1 := NavigatorRules.radius(from_place)
	var r2 := NavigatorRules.radius(to_place)
	var angle := MapRules.SUN_ANGLE if from_place == "L2" or to_place == "L2" else 0.0
	var length: float = NavigatorRules.film_seconds(move.days) * _console.pace
	_radar.show_transfer(r1, r2, angle)
	var tree: SceneTree = _console.get_tree()
	var skipped := [false]
	_console.key_pressed.connect(func(_key: int) -> void: skipped[0] = true, CONNECT_ONE_SHOT)
	var defender := GameState.orbital_defender_tier != 0 and not GameState.gf_planet_surrendered
	var shell_inner := ApproachRules.PLANET.defender - ApproachRules.PLANET.range
	var shell_outer := ApproachRules.PLANET.defender + ApproachRules.PLANET.range
	var elapsed := 0.0
	while elapsed < length and not skipped[0]:
		var u := elapsed / length
		_radar.pick_transfer(u)
		var state: Dictionary = NavigatorRules.state_at(r1, r2, u)
		var lines: Array = ["-ORBITAL MOVE-", String(move.name), "",
				"RANGE %.1f RADII" % state.range, "DAY %s" % NavigatorRules.days_text(state.days)]
		var burn_line := "BURN %s" % NavigatorRules.burn_text(move.burn)
		if move.share >= 0.1:
			burn_line += ", %d%% OF ORBIT" % roundi(move.share * 100.0)
		lines.append(burn_line)
		if defender and state.range >= shell_inner and state.range <= shell_outer:
			lines.append("IN THE DEFENDER'S SHELL")
		_console.show(lines)
		await tree.process_frame
		elapsed += _console.get_process_delta_time()
	_radar.end_transfer()
