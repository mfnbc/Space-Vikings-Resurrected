extends Node
## Holds scripts/rules/surprise_rules.gd: the two clocks of a raid -- how long it needs on target, and how long
## the defender needs to answer it -- and their difference, the window. The figures are worked by hand from the
## constants (a rest-to-rest crossing at constant thrust is 2 * sqrt(distance / acceleration), light lags one
## planet radius in 0.0212 s); what is held here is that each clock comes out as its formula says, that a longer
## crossing takes longer, that the window is negative on the defended core and positive everywhere else, and that
## a hotter drive shortens the window at a moon colony.
##
##   godot --headless --path godot-remake res://tests/check_surprise_rules.tscn

const SurpriseRules = preload("res://scripts/rules/surprise_rules.gd")

var _bad := 0
var _checked := 0


func _ready() -> void:
	_travel()
	_light()
	_windows()
	print("surprise rules: %d checked, %d wrong" % [_checked, _bad])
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


## The rest-to-rest crossing at the drive's own acceleration and at a round number of g.
func _travel() -> void:
	# 24 radii is 1.529e8 m and the drive pulls 0.0953 g = 0.935 m/s2, so a rest-to-rest crossing is
	# 2 * sqrt(1.529e8 / 0.935) = 25490 s = 7.08 h; at 1 g it is 2 * sqrt(1.529e8 / 9.81) = 7890 s = 2.19 h.
	_near("travel_hours(24.0)", SurpriseRules.travel_hours(24.0), 7.05, 0.1)
	_near("travel_hours(0.2)", SurpriseRules.travel_hours(0.2), 0.644, 0.01)
	_near("travel_hours(24.0, 1.0)", SurpriseRules.travel_hours(24.0, 1.0), 2.19, 0.05)
	_is("a longer crossing takes longer", \
		SurpriseRules.travel_hours(48.0) > SurpriseRules.travel_hours(24.0))


## Light lag: one planet radius is 6.371e6 m, so 35000 radii lags 35000 * 6.371e6 / 299792458 = 744 s.
func _light() -> void:
	_near("light_lag_hours(35000.0)", SurpriseRules.light_lag_hours(35000.0), 0.2066, 0.005)


## The two clocks on every target and the window between them.
func _windows() -> void:
	var windows := {"CORE": -19.61, "MOON": 10.89, "YARD": 24.78, "BELT": 288.9, "OUTER": 531.1}
	var tolerances := {"CORE": 0.3, "MOON": 0.3, "YARD": 0.4, "BELT": 4.0, "OUTER": 8.0}
	for key in SurpriseRules.TARGETS.keys():
		var target: Dictionary = SurpriseRules.TARGETS[key]
		_near("%s window" % key, SurpriseRules.window_hours(target), windows[key], tolerances[key])
		_is("%s is raidable" % key, SurpriseRules.raidable(target) == (key != "CORE"))
	print("windows: ")
	for key in SurpriseRules.TARGETS.keys():
		var target: Dictionary = SurpriseRules.TARGETS[key]
		print("  %-6s response %.2f h, on target %.2f h, window %.2f h" % [
			key, SurpriseRules.response_hours(target),
			SurpriseRules.on_target_hours(target), SurpriseRules.window_hours(target),
		])

	# The core has a standing force: its answer is the light lag from one radius and the decision alone.
	_near("the core answers in half an hour", \
		SurpriseRules.response_hours(SurpriseRules.TARGETS.CORE), 0.5, 0.001)

	# A hotter drive gets help out sooner, so a moon colony's window closes.
	_is("a hotter drive shortens the moon window", \
		SurpriseRules.window_hours(SurpriseRules.TARGETS.MOON, 1.0) < \
		SurpriseRules.window_hours(SurpriseRules.TARGETS.MOON))
