extends Node
## Drives the navigator program (scripts/flight/navigator_program.gd) the way a player would:
## O in the flight, keys put into Godot's input queue, on the console's own clock, and a look at what
## the display says and where each choice goes. What the moves cost is held to the real game in
## check_navigator_rules.gd; this is for the program round them.
##
##   godot --headless --fixed-fps 60 --path . res://tests/drive_navigator.tscn

const FLIGHT := "res://scenes/native_flight.tscn"
const QUICK := 0.02
const TIMEOUT_FRAMES := 60 * 30

var _driver := false
var _bad := 0
var _scene: Node
var _console: Node
var _overlay: Control


## The scenes replace one another, so the driver is a node of its own under the root.
func _ready() -> void:
	if _driver:
		_drive.call_deferred()
		return
	var driver := Node.new()
	driver.set_script(get_script())
	driver._driver = true
	driver.name = "NavigatorDriver"
	get_tree().root.add_child.call_deferred(driver)


func _drive() -> void:
	GameState.start_new_game()
	GameState.parked_at = "L2"
	GameState.ship_energy = 62.0
	GameState.stardate = 100.0
	GameState.goto_scene(FLIGHT)
	await _frames(4)
	_scene = get_tree().current_scene
	_console = _scene.get("_console")
	_overlay = _scene.get_node("Hud/Overlay")
	_console.pace = QUICK

	_tap(KEY_O)
	await _frames(6)

	_check("O opens the navigator: title is ORBITAL MOVES", _title() == "ORBITAL MOVES")
	var has_geosync := false
	for line in _lines():
		if str(line).contains("DOWN TO GEOSYNC"):
			has_geosync = true
			break
	_check("one of the lines contains DOWN TO GEOSYNC", has_geosync)

	var energy_before := GameState.ship_energy
	var stardate_before := GameState.stardate
	_tap(KEY_1)
	await _frames(2)

	await _until(func() -> bool: return _title() == "ORBITAL MOVES")

	_check("parked_at is GEOSYNC", GameState.parked_at == "GEOSYNC")

	var energy_charged := energy_before - GameState.ship_energy
	_check("energy charged for L2->GEOSYNC is between 0.7 and 0.9", energy_charged >= 0.7 and energy_charged <= 0.9)

	var stardate_gone_up := GameState.stardate - stardate_before
	_check("stardate gone up by between 38.0 and 45.0", stardate_gone_up >= 38.0 and stardate_gone_up <= 45.0)

	print("predicted 0.82 energy, 41.5 days; charged %.3f energy, %.1f days" % [energy_charged, stardate_gone_up])

	energy_before = GameState.ship_energy
	stardate_before = GameState.stardate
	_tap(KEY_1)
	await _frames(2)

	await _until(func() -> bool: return _title() == "ORBITAL MOVES")

	_check("parked_at is FLAT after the second move", GameState.parked_at == "FLAT")

	var charged := energy_before - GameState.ship_energy
	var days := GameState.stardate - stardate_before
	_check("energy charged for GEOSYNC->FLAT is between 0.3 and 0.5", charged >= 0.3 and charged <= 0.5)
	_check("stardate gone up by between 1.5 and 2.5 on the second move", days >= 1.5 and days <= 2.5)

	print("predicted 0.40 energy, 2.0 days; charged %.3f energy, %.1f days" % [charged, days])

	_tap(KEY_ESCAPE)
	await _frames(6)

	print("Console active after Escape: ", _console.active())
	_check("Escape closes the console", not _console.active())

	print("navigator driven: %d wrong" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


func _lines() -> Array:
	return _overlay.program


func _title() -> String:
	return str(_lines()[0]).trim_prefix("-").trim_suffix("-") if not _lines().is_empty() else ""


func _until(done: Callable) -> void:
	for i in TIMEOUT_FRAMES:
		if done.call():
			return
		await get_tree().process_frame
	_check("waited for too long", false)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _tap(keycode: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = down
		if keycode >= KEY_0 and keycode <= KEY_9:
			event.unicode = keycode
		elif keycode >= KEY_A and keycode <= KEY_Z:
			event.unicode = keycode + 32
		Input.parse_input_event(event)


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok   " if ok else "WRONG", what])
	if not ok:
		_bad += 1
		if not _lines().is_empty():
			print("   page: ", _lines())
