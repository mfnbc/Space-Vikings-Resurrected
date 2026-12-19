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
	_kinds()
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
	var windows := {"CORE": -19.61, "OUTLIER": 111.9, "MOON": 10.89, "YARD": 24.78, "BELT": 288.9, "OUTER": 531.1}
	var tolerances := {"CORE": 0.3, "OUTLIER": 1.5, "MOON": 0.3, "YARD": 0.4, "BELT": 4.0, "OUTER": 8.0}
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


## The new keys: kind, prize, sponsor_ly, rotation_h, force; and the two new functions is_settlement and crew_factor.
func _kinds() -> void:
	var outlier: Dictionary = SurpriseRules.TARGETS.OUTLIER

	# OUTLIER window and raidable.
	_near("OUTLIER window", SurpriseRules.window_hours(outlier), 111.9, 1.5)
	_is("OUTLIER is raidable", SurpriseRules.raidable(outlier))

	# response_hours for OUTLIER includes the jump leg from its sponsor distance.
	_near("OUTLIER response_hours", SurpriseRules.response_hours(outlier), 132.0, 0.1)

	# The jump leg follows the sponsor's distance: 1.7 ly is two jumps of 2.0 days each, 96 hours; a sponsor
	# three times further out costs far more than that.
	_near("OUTLIER sponsor_ly", outlier.sponsor_ly, 1.7, 1e-9)
	var far_outlier: Dictionary = outlier.duplicate()
	far_outlier.sponsor_ly = 5.0
	_is("a farther sponsor lengthens the answer by over 150 hours", \
		SurpriseRules.response_hours(far_outlier) - SurpriseRules.response_hours(outlier) > 150.0)

	# is_settlement.
	_is("CORE is_settlement", SurpriseRules.is_settlement(SurpriseRules.TARGETS.CORE))
	_is("OUTLIER is_settlement", SurpriseRules.is_settlement(outlier))
	_is("MOON is not settlement", not SurpriseRules.is_settlement(SurpriseRules.TARGETS.MOON))

	# Every row has all five new keys.
	for key in SurpriseRules.TARGETS.keys():
		var target: Dictionary = SurpriseRules.TARGETS[key]
		_is("%s has kind" % key, target.has("kind"))
		_is("%s has prize" % key, target.has("prize"))
		_is("%s has sponsor_ly" % key, target.has("sponsor_ly"))
		_is("%s has rotation_h" % key, target.has("rotation_h"))
		_is("%s has force" % key, target.has("force"))

	# Prize contents.
	var core_prize: Array = SurpriseRules.TARGETS.CORE.prize
	_is("CORE prize is a settlement prize with LAND", "LAND" in core_prize)
	var belt_prize: Array = SurpriseRules.TARGETS.BELT.prize
	_is("BELT prize has FUEL", "FUEL" in belt_prize)
	_is("BELT prize does not have LAND", not ("LAND" in belt_prize))

	# crew_factor on MOON (rotation_h 720.0).
	var moon: Dictionary = SurpriseRules.TARGETS.MOON
	_near("crew_factor(MOON, 0.0)", SurpriseRules.crew_factor(moon, 0.0), 2.0, 1e-9)
	_near("crew_factor(MOON, 360.0)", SurpriseRules.crew_factor(moon, 360.0), 1.0, 1e-9)
	_near("crew_factor(MOON, 700.0)", SurpriseRules.crew_factor(moon, 700.0), 0.5, 1e-9)
	_near("crew_factor(MOON, 720.0)", SurpriseRules.crew_factor(moon, 720.0), 2.0, 1e-9)

	# crew_factor on CORE (rotation_h 0.0).
	_near("crew_factor(CORE, 100.0)", SurpriseRules.crew_factor(SurpriseRules.TARGETS.CORE, 100.0), 1.0, 1e-9)
