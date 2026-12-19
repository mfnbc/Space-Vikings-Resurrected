extends Control
## RADAR as a vector display laid over the front window, in the manner of an
## early arcade game: thin glowing lines, wire-frame craft, nothing filled. It
## is drawn live over the flight, which goes on behind it: a plan of the world
## from above (the original's units, +-20000 a side, north, the original's +z,
## at the top) with the planet, the stars, the firing box, the defender as its
## own wire-frame model and the ship as an arrow along its heading; and, with
## SPACE (or "I"), the SHIP I.D.: the defender's wire-frame, large, turning slowly at the
## side. Everything written goes on the console's display (`console.page`), as
## what the original's I.D. program says of it does. At the arrival at a star it shows the
## approach instead: the passes the ship may make, each plotted and numbered as the console's
## menu has it (`show_approach`). A transfer between two rungs can be shown over the orbital map
## (`show_transfer`, `pick_transfer`, `end_transfer`): the planned path dashed, what is flown solid amber.
## What the radar does and where it goes
## back to is scripts/rules/radar_rules.gd, held to the real game
## (tests/check_radar_rules.gd).

const RadarRules = preload("res://scripts/rules/radar_rules.gd")
const CombatRules = preload("res://scripts/rules/combat_rules.gd")
const DisplayList = preload("res://scripts/world/display_list.gd")
const BlockFont = preload("res://scripts/flight/block_font.gd")
const ApproachRules = preload("res://scripts/rules/approach_rules.gd")
const MapRules = preload("res://scripts/rules/map_rules.gd")
const NavigatorRules = preload("res://scripts/rules/navigator_rules.gd")

signal closed(to_console: bool)

const WORLD := 20000.0
const PHOSPHOR := Color(0.7, 1.0, 0.82)
const AMBER := Color(1.0, 0.62, 0.2)
const CYAN := Color(0.45, 0.85, 1.0)

var identify := false
## The approach being chosen or flown, or empty: {"cards": the passes, "v_inf", "chosen": the one
## picked (-1 for none), "u": how far along it the ship is, -1 to 1 (or 2 for not yet begun),
## "defender": whether there is one}.
var approach := {}
## A transfer between two rungs being flown, or empty: {"r1", "r2", "angle", "u"}.
var transfer := {}

## The flight's display panel (hud_overlay.gd): the radar writes its page there.
var console: Control
var _model_lines := PackedVector3Array()
var _model_scale := 1.0
var _model_centre := Vector3.ZERO
var _model_for := -1
var _turn := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## @witness RADAR 10
## Shows the radar; with it shot away it draws nothing and goes straight back.
func open(with_id := false) -> void:
	if not RadarRules.works():
		close()
		return
	identify = with_id
	visible = true
	AudioManager.play_ping()


func close() -> void:
	visible = false
	identify = false
	_release_console()
	closed.emit(RadarRules.back() == RadarRules.Goes.COM)


## The radar on its own at the edge of a planet's well: the passes laid out. Takes the whole display
## except for the keys, which are the console's menu's.
func show_approach(cards: Array, v_inf: float, defender: bool) -> void:
	approach = {"cards": cards, "v_inf": v_inf, "chosen": -1, "u": 2.0, "defender": defender}
	identify = false
	visible = true
	AudioManager.play_ping()


## One pass picked, and how far along it the ship is (2 to not have begun).
func pick_approach(chosen: int, u := 2.0) -> void:
	approach.chosen = chosen
	approach.u = u


func end_approach() -> void:
	approach = {}
	visible = false
	_release_console()


## Show a transfer between two rungs over the orbital map (no ping, so it does not interrupt).
func show_transfer(r1: float, r2: float, angle := 0.0) -> void:
	transfer = {"r1": r1, "r2": r2, "angle": angle, "u": 0.0}
	identify = false
	visible = true


## Set how far along the transfer the ship is (only when a transfer is showing).
func pick_transfer(u: float) -> void:
	if not transfer.is_empty():
		transfer.u = u


func end_transfer() -> void:
	transfer = {}
	visible = false
	_release_console()


## @witness RADAR 2050-2056
## @witness RADAR 2056-2059
## @witness RADAR 5000-5005
## "X" (or R, or Escape) goes back, to the console if it ran the radar; the
## I.D. of what is in orbit is "I", and "I" there is the radar again. Returns
## whether the key was the radar's.
func handle_key(key: InputEventKey) -> bool:
	if not visible or not key.pressed or key.echo or not approach.is_empty():
		return false
	match key.keycode:
		KEY_X, KEY_ESCAPE, KEY_R:
			close()
		KEY_I, KEY_SPACE: # the manual's SPACE BAR scans and identifies the ship in orbit, and again returns to the radar
			identify = not identify
		_:
			return false
	return true


func _process(delta: float) -> void:
	if visible:
		position = Vector2.ZERO
		size = get_viewport_rect().size # a canvas layer has no layout to fill
		_turn += delta
		_write_console()
		queue_redraw()


# --- drawing ------------------------------------------------------------------


func _draw() -> void:
	var width := 960.0 if identify else minf(size.x - 40.0, 1100.0)
	var area := Rect2(size.x * 0.5 - width / 2.0, 28.0, width, size.y - HudOverlay.panel_height(size.x) - 48.0)
	# the window's glass, a little darker (and darker still at an arrival, where the flight behind it is not wanted)
	draw_rect(area, Color(0.0, 0.03, 0.02, 0.78 if approach.is_empty() else 0.94))
	_brackets(area)
	var flicker := 1.0 - 0.04 * absf(sin(_turn * 31.0) * sin(_turn * 9.7))
	var side: float
	if identify:
		side = minf(area.size.y - 48.0, 440.0)
	else:
		side = minf(area.size.y - 48.0, area.size.x - 48.0)
	var map := Rect2(area.position + Vector2(24.0, 24.0), Vector2.ONE * side)
	if not identify:
		map.position.x = area.get_center().x - side / 2.0
	if approach.is_empty():
		_orbital_map(map, flicker)
		if not transfer.is_empty():
			_transfer_path(map, flicker)
	else:
		_approach_plan(map, flicker)
	if identify:
		var big := Rect2(map.end.x + 24.0, area.position.y + 16.0, area.end.x - map.end.x - 48.0, area.size.y - 32.0)
		_ship_id(big, flicker)


## What the radar writes on the console's display: the numbers and the keys, or
## what the I.D. program says of the ship in orbit.
func _write_console() -> void:
	if console == null:
		return
	console.hide_target = true
	if not approach.is_empty():
		return # the menu has the display
	if not transfer.is_empty():
		return # the program writes its own text on the console
	var columns: Callable = console.columns
	if identify:
		var text: Array = RadarRules.ship_id_text(RadarRules.ship_id_program(GameState.orbital_defender_tier))
		var lines: Array = [text[0], ""]
		lines.append_array(BlockFont.wrap(" ".join(text.slice(1)), 1.0, 40.0 * BlockFont.ADVANCE)) # the description, run on across the forty columns
		lines.append("")
		lines.append(columns.call("SPACE  RADAR", "X  CLOSE"))
		console.page = lines
		return
	var lines: Array = ["-RADAR-",
			columns.call("X %d" % (GameState.ship_x / 2), "HEADING %d" % roundi(GameState.ship_heading * 1.41)),
			columns.call("Y %d" % (GameState.ship_y / 2), "")]
	lines[2] = columns.call("Y %d" % (GameState.ship_y / 2), _defender_line())
	lines.append("Z %d" % (GameState.ship_z / 2))
	lines.append("")
	lines.append(columns.call("SPACE  SHIP I.D.", "X  CLOSE"))
	console.page = lines


func _defender_line() -> String:
	if GameState.orbital_defender_tier != 0 and not GameState.gf_planet_surrendered:
		return "DEFENDER %d" % roundi(Vector3(GameState.ship_x, GameState.ship_y, GameState.ship_z).distance_to(CombatRules.DEFENDER) / 2.0)
	return "NO DEFENDER"


func _release_console() -> void:
	if console != null:
		console.page = []
		console.hide_target = false


const HudOverlay = preload("res://scripts/flight/hud_overlay.gd")


func _tint(colour: Color, flicker: float) -> Color:
	return Color(colour.r * flicker, colour.g * flicker, colour.b * flicker, colour.a)


## A line of light: a faint wide glow under a bright thin core.
func _vline(from: Vector2, to: Vector2, colour: Color, width := 1.6) -> void:
	draw_line(from, to, Color(colour, colour.a * 0.16), width * 4.0, true)
	draw_line(from, to, colour, width, true)


func _vpoly(points: PackedVector2Array, colour: Color, closed_loop := true, width := 1.6) -> void:
	var line := points.duplicate()
	if closed_loop:
		line.append(points[0])
	draw_polyline(line, Color(colour, colour.a * 0.16), width * 4.0, true)
	draw_polyline(line, colour, width, true)


func _brackets(area: Rect2) -> void:
	var arm := 26.0
	for corner in [[area.position, Vector2(1, 1)], [Vector2(area.end.x, area.position.y), Vector2(-1, 1)],
			[area.end, Vector2(-1, -1)], [Vector2(area.position.x, area.end.y), Vector2(1, -1)]]:
		var at: Vector2 = corner[0]
		var direction: Vector2 = corner[1]
		_vline(at, at + Vector2(arm * direction.x, 0.0), PHOSPHOR)
		_vline(at, at + Vector2(0.0, arm * direction.y), PHOSPHOR)


## A ring of short dashes: the cue that a distance is read off a scale rather than seen as an orbit.
func _dotted_arc(centre: Vector2, radius: float, colour: Color) -> void:
	for i in range(60):
		var from := float(i) * 6.0 * PI / 180.0
		draw_arc(centre, radius, from, from + 3.0 * PI / 180.0, 4, colour, 1.0, true)


## @witness RADAR 2000-2042
## @witness-asm 24576, 37936
## The original's radar was the flight's view from straight above (CALL 24576);
## this is the orbital map in its place: the near region around the planet,
## one linear scale, to size (markers come from scripts/rules/map_rules.gd),
## the defender an icon of fixed pixel size.
func _orbital_map(map: Rect2, flicker: float) -> void:
	_scope_frame(map, flicker)
	var centre := map.get_center()
	var half := map.size.x * 0.5
	var ring_index := 0
	for marker in MapRules.markers():
		match marker.kind:
			"planet":
				var r: float = half * MapRules.radial(marker.radius)
				draw_arc(centre, r, 0.0, TAU, 96, _tint(CYAN, flicker), 1.6, true)
				draw_arc(centre, r, 0.0, TAU, 96, Color(CYAN, 0.16), 6.0, true)
				# lit side: a bright arc over the half facing the sun, and a second one just outside it;
				# the dark half is drawn faint rather than left to the plain circle
				draw_arc(centre, r, -(MapRules.SUN_ANGLE + PI / 2.0), -(MapRules.SUN_ANGLE - PI / 2.0), 96, CYAN, 4.0, true)
				draw_arc(centre, r + 3.0, -(MapRules.SUN_ANGLE + PI / 2.0), -(MapRules.SUN_ANGLE - PI / 2.0), 96, Color(CYAN, 0.6), 1.4, true)
				draw_arc(centre, r, -(MapRules.SUN_ANGLE - PI / 2.0), -(MapRules.SUN_ANGLE + PI / 2.0), 96, Color(CYAN, 0.35), 1.2, true)
				_vline(centre + Vector2(-r, 0), centre + Vector2(r, 0), CYAN, 1.0)
				_vline(centre + Vector2(0, -r), centre + Vector2(0, r), CYAN, 1.0)
			"air":
				draw_arc(centre, half * MapRules.radial(marker.radius), 0.0, TAU, 96, Color(CYAN, 0.2), 1.0, true)
			"orbit":
				if marker.label == "GEOSYNC":
					var gr: float = half * MapRules.radial(marker.radius)
					draw_arc(centre, gr, 0.0, TAU, 96, _tint(Color(PHOSPHOR, 0.5), flicker), 1.2, true)
					BlockFont.draw(self, "GEOSYNC", centre + Vector2(-35.0, -gr - 14.0), 1.0, Color(PHOSPHOR, 0.6))
				elif marker.label == "DEFENDER":
					if GameState.orbital_defender_tier != 0 and not GameState.gf_planet_surrendered:
						draw_arc(centre, half * MapRules.radial(marker.radius), 0.0, TAU, 96, _tint(Color(AMBER, 0.45), flicker), 1.0, true)
			"shell":
				if GameState.orbital_defender_tier != 0 and not GameState.gf_planet_surrendered:
					draw_arc(centre, half * MapRules.radial(marker.inner), 0.0, TAU, 96, Color(AMBER, 0.16), 1.0, true)
					draw_arc(centre, half * MapRules.radial(marker.outer), 0.0, TAU, 96, Color(AMBER, 0.16), 1.0, true)
			"flat":
				pass # outside the view
			"defender":
				if GameState.orbital_defender_tier != 0 and not GameState.gf_planet_surrendered:
					var angle: float = marker.angle
					var spot: Vector2 = centre + Vector2(cos(angle), -sin(angle)) * half * MapRules.radial(marker.radius)
					_wire_icon(spot, RadarRules.ship_id_program(GameState.orbital_defender_tier), 30.0, _tint(AMBER, flicker))
			"lagrange":
				var angle: float = marker.angle
				var spot: Vector2 = centre + Vector2(cos(angle), -sin(angle)) * half * MapRules.radial(marker.radius)
				_vline(spot + Vector2(-3.0, 0.0), spot + Vector2(3.0, 0.0), PHOSPHOR, 1.0)
				_vline(spot + Vector2(0.0, -3.0), spot + Vector2(0.0, 3.0), PHOSPHOR, 1.0)
				BlockFont.draw(self, marker.label, spot + Vector2(6.0, -6.0), 1.0, PHOSPHOR)
			"sun":
				var angle: float = marker.angle
				var dir := Vector2(cos(angle), -sin(angle))
				# draw a short line from radial 0.93 to 0.99 along the angle, in AMBER
				var r_in := half * 0.93
				var r_out := half * 0.99
				_vline(centre + dir * r_in, centre + dir * r_out, AMBER, 1.6)
				var label_pos: Vector2 = centre + dir * (half * 0.84)
				BlockFont.draw(self, "SUN", label_pos + Vector2(-50.0, -14.0), 1.0, AMBER)
			"scale_ring":
				var ring_radius := half * MapRules.radial(marker.radius)
				_dotted_arc(centre, ring_radius, Color(PHOSPHOR, 0.18))
				var a := 0.35 * float(ring_index + 1)
				BlockFont.draw(self, marker.label, centre + Vector2(cos(a), sin(a)) * ring_radius + Vector2(4.0, 0.0), 1.0, Color(PHOSPHOR, 0.45))
				ring_index += 1
			"far":
				var angle: float = marker.angle
				var dir := Vector2(cos(angle), -sin(angle))
				_vline(centre + dir * (half * 0.90), centre + dir * (half * 0.97), Color(PHOSPHOR, 0.7), 1.6)
				var label_pos: Vector2 = centre + dir * (half * 0.84)
				BlockFont.draw(self, marker.label, label_pos + Vector2(-10.0, -14.0), 1.0, PHOSPHOR)
				if marker.label == "L3":
					BlockFont.draw(self, "BEHIND SUN", label_pos + Vector2(-40.0, -2.0), 1.0, Color(PHOSPHOR, 0.6))
	# part (d): the ring where the scale stops being linear; beyond it distances are logarithmic
	var scale_r := half * MapRules.NEAR_SHARE
	_dotted_arc(centre, scale_r, Color(PHOSPHOR, 0.25))
	BlockFont.draw(self, "LINEAR", centre + Vector2(-18.0, -scale_r + 12.0), 1.0, Color(PHOSPHOR, 0.35))
	BlockFont.draw(self, "LOG", centre + Vector2(-10.0, -scale_r - 20.0), 1.0, Color(PHOSPHOR, 0.35))


## The scope's frame and the ticks along its edges.
func _scope_frame(map: Rect2, flicker: float) -> void:
	var frame := PackedVector2Array([map.position, Vector2(map.end.x, map.position.y), map.end, Vector2(map.position.x, map.end.y)])
	_vpoly(frame, _tint(Color(PHOSPHOR, 0.55), flicker), true, 1.2)
	for i in range(1, 8):
		var f := i / 8.0
		_vline(Vector2(map.position.x + f * map.size.x, map.end.y), Vector2(map.position.x + f * map.size.x, map.end.y - 6.0), Color(PHOSPHOR, 0.5), 1.0)
		_vline(Vector2(map.position.x, map.position.y + f * map.size.y), Vector2(map.position.x + 6.0, map.position.y + f * map.size.y), Color(PHOSPHOR, 0.5), 1.0)


## The colour of a pass by how much it frightens the planet.
func _menace_colour(menace: int) -> Color:
	return [PHOSPHOR, AMBER, Color(1.0, 0.38, 0.32)][menace]


## The approach: the planet at the middle, the defender's orbit and shell, the edge of flat space, and each
## pass from the arrival at the bottom to where it leaves, numbered as the menu has it. The distance is
## squared-rooted so that a skim, a pass through the defender and a stand-off can be seen on the one scope.
func _approach_plan(map: Rect2, flicker: float) -> void:
	_scope_frame(map, flicker)
	var v: float = approach.v_inf
	var cards: Array = approach.cards
	var chosen: int = approach.chosen
	var half := map.size.x * 0.5
	var centre := map.get_center()
	var out := ApproachRules.FLAT_RADIUS * 1.06
	var entry_angle := -PI / 2.0
	var at := func(r: float, theta: float) -> Vector2:
		return centre + Vector2(cos(theta), -sin(theta)) * half * sqrt(r / out)
	# what the scope shows: the edge of flat space, the defender's orbit and shell, the planet and the height it is acted on from
	draw_arc(centre, half * sqrt(ApproachRules.FLAT_RADIUS / out), 0.0, TAU, 96, _tint(Color(PHOSPHOR, 0.5), flicker), 1.2, true)
	BlockFont.draw(self, "FLAT SPACE", centre + Vector2(-35.0, -half * 0.97 - 14.0), 1.0, Color(PHOSPHOR, 0.6))
	if approach.defender:
		var orbit: float = ApproachRules.PLANET.defender
		var shell: float = orbit + ApproachRules.PLANET.range
		draw_arc(centre, half * sqrt(orbit / out), 0.0, TAU, 96, _tint(Color(AMBER, 0.45), flicker), 1.0, true)
		draw_arc(centre, half * sqrt(shell / out), 0.0, TAU, 96, Color(AMBER, 0.16), 1.0, true)
		_wire_icon(at.call(orbit, 0.9), RadarRules.ship_id_program(maxi(GameState.orbital_defender_tier, 1)), 20.0, _tint(AMBER, flicker))
	var planet_ring: float = half * sqrt(1.0 / out)
	draw_arc(centre, half * sqrt((1.0 + ApproachRules.PLANET.reach) / out), 0.0, TAU, 48, Color(CYAN, 0.2), 1.0, true)
	draw_arc(centre, planet_ring, 0.0, TAU, 48, _tint(CYAN, flicker), 1.6, true)
	draw_arc(centre, planet_ring, 0.0, TAU, 48, Color(CYAN, 0.16), 6.0, true)
	_vline(centre + Vector2(-5, 0), centre + Vector2(5, 0), CYAN, 1.0)
	_vline(centre + Vector2(0, -5), centre + Vector2(0, 5), CYAN, 1.0)
	# the passes
	for i in cards.size():
		var card: Dictionary = cards[i]
		var colour := _menace_colour(card.menace)
		var reach := ApproachRules.entry_anomaly(card.rp, v)
		var line := PackedVector2Array()
		for point in ApproachRules.track(card.rp, v, 60):
			line.append(at.call(point.x, entry_angle + point.y + reach))
		var strength := 0.85 if chosen < 0 else (0.9 if i == chosen else 0.2)
		_vpoly(line, _tint(Color(colour, strength), flicker), false, 2.4 if i == chosen else 1.4)
		# its number, on its way out where the passes are furthest apart, each at its own distance
		var label_r := maxf(ApproachRules.FLAT_RADIUS * (0.3 + 0.13 * i), card.rp * 1.08)
		var p: float = card.rp * (1.0 + 1.0 + card.rp * v * v)
		var e: float = 1.0 + card.rp * v * v
		var nu := acos(clampf((p / label_r - 1.0) / e, -1.0, 1.0))
		var spot: Vector2 = at.call(label_r, entry_angle + nu + reach)
		BlockFont.draw(self, str(i + 1), spot + Vector2(6.0, -6.0), 2.0, _tint(Color(colour, 0.5 if chosen >= 0 and i != chosen else 1.0), flicker))
	# the flight along the chosen pass: what is behind the ship bright, and the ship itself
	if chosen >= 0 and approach.u <= 1.0:
		var card: Dictionary = cards[chosen]
		var reach := ApproachRules.entry_anomaly(card.rp, v)
		var trail := PackedVector2Array()
		var steps := 48
		for k in steps + 1:
			var state := ApproachRules.state_at(card.rp, v, lerpf(-1.0, approach.u, float(k) / steps))
			trail.append(at.call(state.x, entry_angle + state.y + reach))
		_vpoly(trail, _tint(PHOSPHOR, flicker), false, 2.6)
		var now := ApproachRules.state_at(card.rp, v, approach.u)
		var soon := ApproachRules.state_at(card.rp, v, minf(approach.u + 0.01, 1.0))
		var from: Vector2 = at.call(now.x, entry_angle + now.y + reach)
		var heading: Vector2 = (at.call(soon.x, entry_angle + soon.y + reach) - from).normalized()
		if heading == Vector2.ZERO:
			heading = Vector2.UP
		var side := Vector2(-heading.y, heading.x)
		_vpoly(PackedVector2Array([from + heading * 11.0, from - heading * 7.0 + side * 6.0, from - heading * 4.0, from - heading * 7.0 - side * 6.0]),
				_tint(PHOSPHOR, flicker), true, 1.8)
	else:
		var start: Vector2 = at.call(ApproachRules.FLAT_RADIUS, entry_angle) # the ship, come out of hyperspace
		_vpoly(PackedVector2Array([start + Vector2(0, -12), start + Vector2(-7, 7), start + Vector2(0, 3), start + Vector2(7, 7)]),
				_tint(PHOSPHOR, flicker), true, 1.8)
		BlockFont.draw(self, "ARRIVAL", start + Vector2(-24.0, 14.0), 1.0, Color(PHOSPHOR, 0.7))


## A point of the transfer (planet-radii, angle 0 on r1) rotated by `angle`, then placed on the map
## the way the markers are: direction (cos, -sin) at distance half * MapRules.radial(r).
func _on_map(p: Vector2, centre: Vector2, half: float, angle: float) -> Vector2:
	var c := cos(angle)
	var s := sin(angle)
	var rotated := Vector2(p.x * c - p.y * s, p.x * s + p.y * c)
	var dir := Vector2(cos(atan2(rotated.y, rotated.x)), -sin(atan2(rotated.y, rotated.x)))
	return centre + dir * half * MapRules.radial(rotated.length())


## The transfer path over the orbital map: dashed faint planned path, solid amber flown part, amber cross ship.
func _transfer_path(map: Rect2, flicker: float) -> void:
	var centre := map.get_center()
	var half := map.size.x * 0.5
	var r1: float = transfer.r1
	var r2: float = transfer.r2
	var angle: float = transfer.angle
	var u: float = transfer.u
	# the whole planned path, dashed faint
	var track: PackedVector2Array = NavigatorRules.track(r1, r2, 60)
	for i in range(track.size() - 1):
		if i % 2 == 0:
			draw_line(_on_map(track[i], centre, half, angle), _on_map(track[i + 1], centre, half, angle),
					Color(PHOSPHOR, 0.4), 1.0, true)
	# the part already flown, solid amber
	var trail := PackedVector2Array()
	for k in range(31):
		var state: Dictionary = NavigatorRules.state_at(r1, r2, float(k) * u / 30.0)
		trail.append(_on_map(state.pos, centre, half, angle))
	_vpoly(trail, _tint(AMBER, flicker), false, 2.0)
	# the ship as a small cross at its current position
	var now: Dictionary = NavigatorRules.state_at(r1, r2, u)
	var spot: Vector2 = _on_map(now.pos, centre, half, angle)
	_vline(spot + Vector2(-3.0, 0.0), spot + Vector2(3.0, 0.0), AMBER, 1.0)
	_vline(spot + Vector2(0.0, -3.0), spot + Vector2(0.0, 3.0), AMBER, 1.0)


func _dashed_box(rect: Rect2, colour: Color) -> void:
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		var from: Vector2 = corners[i]
		var to: Vector2 = corners[(i + 1) % 4]
		var length := from.distance_to(to)
		var steps := int(length / 10.0)
		for s in range(0, steps, 2):
			var a := from.lerp(to, float(s) / steps)
			var b := from.lerp(to, float(s + 1) / steps)
			draw_line(a, b, colour, 1.2, true)


## The defender's wire-frame seen from above, small, at a point of the plan.
func _wire_icon(at: Vector2, program: int, extent: float, colour: Color) -> void:
	_load_model(program)
	if _model_lines.is_empty():
		_vpoly(PackedVector2Array([at + Vector2(0, -6), at + Vector2(6, 0), at + Vector2(0, 6), at + Vector2(-6, 0)]), colour)
		return
	var scale := extent / maxf(_model_scale, 1.0)
	for i in range(0, _model_lines.size(), 2):
		var a := _model_lines[i] - _model_centre
		var b := _model_lines[i + 1] - _model_centre
		_vline(at + Vector2(a.x, -a.z) * scale, at + Vector2(b.x, -b.z) * scale, colour, 1.2)


func _load_model(program: int) -> void:
	if _model_for == program:
		return
	_model_for = program
	_model_lines = DisplayList.load_file("ship_%d.bin" % program).lines
	var low := Vector3(INF, INF, INF)
	var high := Vector3(-INF, -INF, -INF)
	for p in _model_lines:
		low = low.min(p)
		high = high.max(p)
	_model_centre = (low + high) / 2.0 if not _model_lines.is_empty() else Vector3.ZERO
	_model_scale = maxf(1.0, maxf((high - low).x, maxf((high - low).y, (high - low).z)) / 2.0) if not _model_lines.is_empty() else 1.0


func _ship_id(box: Rect2, flicker: float) -> void:
	var program := RadarRules.ship_id_program(GameState.orbital_defender_tier)
	_load_model(program)
	_brackets_small(box)
	if _model_lines.is_empty():
		return
	var extent := minf(box.size.x, box.size.y) * 0.46
	var scale := extent / _model_scale
	var spin := _turn * 0.6
	var tilt := 0.42
	var centre := box.get_center()
	for i in range(0, _model_lines.size(), 2):
		var a := _project(_model_lines[i] - _model_centre, spin, tilt) * scale
		var b := _project(_model_lines[i + 1] - _model_centre, spin, tilt) * scale
		_vline(centre + a, centre + b, _tint(AMBER, flicker), 1.6)


func _brackets_small(box: Rect2) -> void:
	for corner in [[box.position, Vector2(1, 1)], [Vector2(box.end.x, box.position.y), Vector2(-1, 1)],
			[box.end, Vector2(-1, -1)], [Vector2(box.position.x, box.end.y), Vector2(1, -1)]]:
		var at: Vector2 = corner[0]
		var direction: Vector2 = corner[1]
		_vline(at, at + Vector2(14.0 * direction.x, 0.0), Color(PHOSPHOR, 0.6), 1.0)
		_vline(at, at + Vector2(0.0, 14.0 * direction.y), Color(PHOSPHOR, 0.6), 1.0)


## A point of the model turned about the vertical and tipped, flat to the screen.
func _project(p: Vector3, spin: float, tilt: float) -> Vector2:
	var x := p.x * cos(spin) + p.z * sin(spin)
	var z := -p.x * sin(spin) + p.z * cos(spin)
	var y := p.y * cos(tilt) - z * sin(tilt)
	return Vector2(x, -y)
