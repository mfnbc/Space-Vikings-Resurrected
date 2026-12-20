extends Node
## Holds scripts/rules/view_rules.gd, the scale of the defender and the bracket that finds it.
## The numbers are first guesses to be tuned by play; what is held here is that the planet scale
## is 6371/780 km per unit, the defender model is 0.1224 units long, the bracket never drops below
## its minimum, and the hull pixel size is zero at zero range.
##
##   godot --headless --path godot-remake res://tests/check_view_rules.tscn

const ViewRules = preload("res://scripts/rules/view_rules.gd")

var _bad := 0
var _checked := 0


func _ready() -> void:
	_scale()
	_bracket()
	_hull()
	print("view rules: %d checked, %d wrong" % [_checked, _bad])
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


func _scale() -> void:
	_near("km_per_unit is 8.16795", ViewRules.km_per_unit(), 8.16795, 1e-4)
	_near("defender_scale(460) is 0.000266", ViewRules.defender_scale(460.0), 0.000266, 1e-6)
	_is("range_text(3500) is '4.49 R  28588 KM'", ViewRules.range_text(3500.0) == "4.49 R  28588 KM")
	_is("range_text(780) is '1.00 R  6371 KM'", ViewRules.range_text(780.0) == "1.00 R  6371 KM")


func _bracket() -> void:
	_near("bracket_half(0) is 22", ViewRules.bracket_half(0.0), 22.0)
	_near("bracket_half(100) is 58", ViewRules.bracket_half(100.0), 58.0)
	_near("bracket_half(10) is 22 (below minimum)", ViewRules.bracket_half(10.0), 22.0)


func _hull() -> void:
	_near("hull_px(0.1224, 3500, 90, 1080) is 0.01889", ViewRules.hull_px(0.1224, 3500.0, 90.0, 1080.0), 0.01889, 1e-4)
	_near("hull_px(1.0, 0, 90, 1080) is 0", ViewRules.hull_px(1.0, 0.0, 90.0, 1080.0), 0.0)