extends Node
## Holds scripts/rules/places_rules.gd, the table of places and what staying or leaving costs in energy.
## The numbers are first guesses to be tuned by play; what is held here is that the cost comes from
## ApproachRules.energy_cost, that an unknown place costs nothing, and that more energy aboard makes a
## burn dearer for the same delta-v.
##
##   godot --headless --path godot-remake res://tests/check_places_rules.tscn

const PlacesRules = preload("res://scripts/rules/places_rules.gd")

var _bad := 0
var _checked := 0


func _ready() -> void:
	_table()
	_costs()
	print("places rules: %d checked, %d wrong" % [_checked, _bad])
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


func _table() -> void:
	_is("the table holds L1 and L2", PlacesRules.PLACES.has("L1") and PlacesRules.PLACES.has("L2"))
	for key in ["L1", "L2"]:
		var row: Dictionary = PlacesRules.PLACES[key]
		_is("%s has a name" % key, row.get("name") is String)
		_near("%s upkeep_dv is 0.004" % key, row.upkeep_dv, 0.004)
		_near("%s leave_dv is 0.05" % key, row.leave_dv, 0.05)


func _costs() -> void:
	# An unknown place costs nothing.
	_near("unknown place upkeep is 0", PlacesRules.upkeep_energy("NOPE", 10.0, 62.0), 0.0)
	_near("unknown place leave is 0", PlacesRules.leave_energy("NOPE", 62.0), 0.0)

	# Leave energy is positive and less than a full tank.
	var leave := PlacesRules.leave_energy("L2", 62.0)
	_is("leave energy is positive", leave > 0.0)
	_is("leave energy is less than a full tank", leave < 1.0)

	# Upkeep for 30 days costs about 30 times that for one day (within 1 percent).
	var one_day := PlacesRules.upkeep_energy("L1", 1.0, 62.0)
	var thirty_days := PlacesRules.upkeep_energy("L1", 30.0, 62.0)
	_near("thirty days costs about thirty times one day", thirty_days / one_day, 30.0, 0.3)

	# More energy aboard costs more propellant for the same delta-v.
	var light := PlacesRules.leave_energy("L1", 10.0)
	var heavy := PlacesRules.leave_energy("L1", 62.0)
	_is("more energy aboard makes leave dearer", heavy > light)
