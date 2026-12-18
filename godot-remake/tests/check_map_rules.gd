extends Node
## Holds scripts/rules/map_rules.gd, the list of markers the orbital map draws. What is held here is
## that the list comes out in order from the planet out, that each length is the one it is built from
## (the air above the planet, geosync between the air and the defender's orbit, the shell around the
## defender), and that VIEW_RADIUS holds the near region but not flat space.
##
##   godot --headless --path godot-remake res://tests/check_map_rules.tscn

const MapRules = preload("res://scripts/rules/map_rules.gd")
const ApproachRules = preload("res://scripts/rules/approach_rules.gd")

var _bad := 0
var _checked := 0


func _ready() -> void:
	_order()
	_lengths()
	_view_radius()
	_radial()
	_lagrange()
	print("map rules: %d checked, %d wrong" % [_checked, _bad])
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


## The furthest length a marker reaches: its outer edge if it is a shell, else its radius.
func _reach(row: Dictionary) -> float:
	if row.has("outer"):
		return row.outer
	return row.radius


func _order() -> void:
	var rows: Array = MapRules.markers()
	_is("the list is not empty", not rows.is_empty())
	var first: Dictionary = rows[0]
	_is("the planet marker comes first", first.kind == "planet")
	_near("the planet's radius is 1.0", first.radius, 1.0)

	var kinds := PackedStringArray()
	for row in rows:
		kinds.append(row.kind)
	var want_kinds := ["planet", "air", "orbit", "orbit", "shell", "flat", "defender", "lagrange", "lagrange", "sun"]
	_is("the markers come out planet, air, orbit, orbit, shell, flat, defender, lagrange, lagrange, sun", kinds == PackedStringArray(want_kinds))


func _lengths() -> void:
	var rows: Array = MapRules.markers()
	var planet: Dictionary = ApproachRules.PLANET

	var air: Dictionary = rows[1]
	_is("the air is above the planet", air.radius > 1.0)

	var geosync: Dictionary = rows[2]
	_near("geosync is the synchronous radius for the day", geosync.radius, ApproachRules.geosync_radius(planet.spin))
	_is("geosync lies outside the air", geosync.radius > air.radius)

	var shell: Dictionary = rows[4]
	_is("geosync lies outside the defender's reach band", geosync.radius > shell.outer)
	_is("the shell's inner is less than the defender's orbit", shell.inner < planet.defender)
	_is("the shell's outer is more than the defender's orbit", shell.outer > planet.defender)

	var flat: Dictionary = rows[5]
	_near("flat space is at ApproachRules.FLAT_RADIUS", flat.radius, ApproachRules.FLAT_RADIUS)
	for row in rows:
		if row.kind == "lagrange" or row.kind == "sun":
			continue
		_is("%s lies inside flat space" % row.label, _reach(row) <= flat.radius)


func _radial() -> void:
	_near("radial(0.0) is 0", MapRules.radial(0.0), 0.0)
	_near("radial(VIEW_RADIUS) equals NEAR_SHARE", MapRules.radial(MapRules.VIEW_RADIUS), MapRules.NEAR_SHARE)
	_near("radial(HILL_RADIUS) is 1.0", MapRules.radial(MapRules.HILL_RADIUS), 1.0)

	var prev := -1.0
	for r in [1.0, 4.5, 8.0, 20.0, 100.0, 235.0]:
		var frac: float = MapRules.radial(r)
		_is("radial grows with r at %.1f" % r, frac > prev)
		prev = frac


func _lagrange() -> void:
	var rows: Array = MapRules.markers()
	var l1: Dictionary = rows[7]
	var l2: Dictionary = rows[8]
	_near("L2 angle is L1 angle plus PI", l2.angle, l1.angle + PI)
	_is("NEAR_SHARE is between 0.5 and 0.9", MapRules.NEAR_SHARE >= 0.5 and MapRules.NEAR_SHARE <= 0.9)


func _view_radius() -> void:
	var geosync_radius := ApproachRules.geosync_radius(ApproachRules.PLANET.spin)
	var shell_outer: float = ApproachRules.PLANET.defender + ApproachRules.PLANET.range
	_is("VIEW_RADIUS is greater than geosync's radius", MapRules.VIEW_RADIUS > geosync_radius)
	_is("VIEW_RADIUS is greater than the shell's outer edge", MapRules.VIEW_RADIUS > shell_outer)
	_is("VIEW_RADIUS is less than the flat-space radius", MapRules.VIEW_RADIUS < ApproachRules.FLAT_RADIUS)
