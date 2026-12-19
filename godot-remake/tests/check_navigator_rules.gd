extends Node
## Holds scripts/rules/navigator_rules.gd: the rungs the ship parks at, the moves between them, what a stay
## at a rung costs, the way across and how it is written down. The move figures are vis-viva worked by hand
## (a half ellipse from r1 to r2 has axis (r1 + r2) / 2); what is held here is that a move costs what that
## says, that L2 and FLAT cannot be reached from one another, whether the way goes through the defender's
## shell, that more energy aboard makes a burn dearer, that holding a place costs what the places table
## says, that the track runs from one radius to the other without doubling back, and that a whole voyage
## read off the moves takes weeks and little energy.
##
##   godot --headless --path godot-remake res://tests/check_navigator_rules.tscn

const NavigatorRules = preload("res://scripts/rules/navigator_rules.gd")
const PlacesRules = preload("res://scripts/rules/places_rules.gd")
const ApproachRules = preload("res://scripts/rules/approach_rules.gd")

var _bad := 0
var _checked := 0


func _ready() -> void:
	_rungs()
	_moves()
	_hold()
	_words()
	_track()
	_ledger()
	_burn()
	print("navigator rules: %d checked, %d wrong" % [_checked, _bad])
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


## The move from `place` to `to`, or an empty Dictionary when there is none.
func _move(place: String, to: String, energy: float = ApproachRules.ENERGY_FULL) -> Dictionary:
	for row in NavigatorRules.moves(place, energy):
		if row.to == to:
			return row
	return {}


func _rungs() -> void:
	_near("L2 is far out", NavigatorRules.radius("L2"), 235.0)
	_near("LOW is just above the air", NavigatorRules.radius("LOW"), 1.1)
	_near("FLAT is the edge of the well", NavigatorRules.radius("FLAT"), 25.0)
	# Geosync: a day of 107 surface orbits, so (spin / TAU) ^ (2/3).
	var geosync := pow(ApproachRules.PLANET.spin / TAU, 2.0 / 3.0)
	_near("GEOSYNC is worked out from the day", NavigatorRules.radius("GEOSYNC"), geosync)
	for key in NavigatorRules.NAMES.keys():
		_is("%s has a name" % key, NavigatorRules.NAMES[key] is String)


func _moves() -> void:
	# Geosync to flat space: axis (5.86 + 25) / 2 = 15.43, so the burn at the geosync circle is
	# sqrt(2/5.86 - 1/15.43) - 1/sqrt(5.86) = 0.100, and half an ellipse of that axis takes 2.0 days.
	var out := _move("GEOSYNC", "FLAT")
	_near("geosync to flat space dv", out.dv, 0.100, 0.005)
	_near("geosync to flat space days", out.days, 2.0, 0.3)

	# Low orbit to flat space: axis (1.1 + 25) / 2 = 13.05, so sqrt(2/1.1 - 1/13.05) - 1/sqrt(1.1)
	# = 0.366, and half an ellipse of that axis takes 1.5 days.
	var low_out := _move("LOW", "FLAT")
	_near("low orbit to flat space dv", low_out.dv, 0.366, 0.01)
	_near("low orbit to flat space days", low_out.days, 1.5, 0.3)

	# L2 to geosync: axis (235 + 5.86) / 2 = 120.4, so half of it takes 41.5 days.
	var l2_up := _move("L2", "GEOSYNC")
	_near("L2 to geosync days", l2_up.days, 41.5, 3.0)

	# L2 is already flat space: no move either way.
	_is("no move from L2 to FLAT", _move("L2", "FLAT").is_empty())
	_is("no move from FLAT to L2", _move("FLAT", "L2").is_empty())

	# The defender's shell is 3.3 to 5.7 radii: geosync is outside it, low orbit inside.
	_is("geosync to flat space is not exposed", not out.exposed)
	_is("low orbit to flat space is exposed", low_out.exposed)

	# The same burn costs more propellant the fuller the tank (62 against 10).
	var full := _move("LOW", "FLAT", 62.0)
	var light := _move("LOW", "FLAT", 10.0)
	_is("the same dv costs more with more energy aboard", full.energy > light.energy)

	# A move dearer than the energy aboard cannot be made: nothing is left of it.
	var poor := _move("LOW", "FLAT", 0.1)
	_is("a dear move is not affordable", not poor.affordable)
	_near("a dear move leaves nothing", poor.left, 0.0)

	# The moves are listed the way they go: up first, then down, cheapest within each group.
	var geo_moves := NavigatorRules.moves("GEOSYNC", ApproachRules.ENERGY_FULL)
	_is("from GEOSYNC the first move is UP TO FLAT SPACE", geo_moves[0].name == "UP TO FLAT SPACE")
	_is("from GEOSYNC the last move is DOWN TO LOW ORBIT", geo_moves[-1].name == "DOWN TO LOW ORBIT")

	var low_moves := NavigatorRules.moves("LOW", ApproachRules.ENERGY_FULL)
	_is("from LOW the first move is UP TO FLAT SPACE", low_moves[0].name == "UP TO FLAT SPACE")

	var l2_moves := NavigatorRules.moves("L2", ApproachRules.ENERGY_FULL)
	var all_down := true
	for row in l2_moves:
		if not String(row.name).begins_with("DOWN TO"):
			all_down = false
	_is("from L2 every move goes down", all_down)

	var flat_moves := NavigatorRules.moves("FLAT", ApproachRules.ENERGY_FULL)
	_is("from FLAT the first move is DOWN TO GEOSYNC", flat_moves[0].name == "DOWN TO GEOSYNC")


func _hold() -> void:
	# L2 costs upkeep_dv per day (0.004), so ten days is 0.04 of delta-v, and the energy for it is what
	# the places table says: about 0.16 of a full tank.
	var l2 := NavigatorRules.hold("L2", 10.0, 62.0)
	_near("holding L2 costs what the places table says", l2.energy, PlacesRules.upkeep_energy("L2", 10.0, 62.0))
	_near("holding L2 for ten days is about 0.16 energy", l2.energy, 0.16, 0.02)
	_near("holding L2 for ten days is 0.04 of delta-v", l2.dv, 0.04)
	_is("the hold card says how long", l2.name == "HOLD 10 DAYS")
	_is("a hold is not exposed", not l2.exposed)

	# A circular orbit holds itself: geosync costs nothing at all.
	var geo := NavigatorRules.hold("GEOSYNC", 30.0, 62.0)
	_near("holding geosync costs nothing", geo.energy, 0.0)
	_near("holding geosync needs no delta-v", geo.dv, 0.0)


func _words() -> void:
	_is("no days says NONE", NavigatorRules.days_text(0.0) == "NONE")
	_is("a short stay is named to a tenth", NavigatorRules.days_text(1.5) == "1.5D")
	_is("a long stay is named in whole days", NavigatorRules.days_text(41.4) == "41D")

	var two := NavigatorRules.film_seconds(2.0)
	_is("a two day film runs between five and seven seconds", two >= 5.0 and two <= 7.0)
	_near("a long film is cut to ten seconds", NavigatorRules.film_seconds(100.0), 10.0)


func _track() -> void:
	for pair in [["LOW", "FLAT"], ["FLAT", "LOW"], ["L2", "GEOSYNC"]]:
		var r1 := NavigatorRules.radius(pair[0])
		var r2 := NavigatorRules.radius(pair[1])
		var points := NavigatorRules.track(r1, r2, 20)
		_near("%s to %s starts on its own radius" % [pair[0], pair[1]], points[0].length(), r1, 1e-3)
		_near("%s to %s ends on the other's" % [pair[0], pair[1]], points[points.size() - 1].length(), r2, 1e-3)
		# The radius rises and falls steadily as the film runs: it never doubles back.
		var last: float = NavigatorRules.state_at(r1, r2, 0.0).range
		var monotone := true
		for k in range(1, 11):
			var now: float = NavigatorRules.state_at(r1, r2, float(k) / 10.0).range
			if r1 <= r2 and now < last - 1e-9:
				monotone = false
			if r1 > r2 and now > last + 1e-9:
				monotone = false
			last = now
		_is("%s to %s keeps one way" % [pair[0], pair[1]], monotone)

	var start := NavigatorRules.state_at(1.1, 25.0, 0.0)
	_near("the film starts where the ship is parked", start.range, 1.1, 1e-3)
	var end := NavigatorRules.state_at(1.1, 25.0, 1.0)
	_near("the film ends on the other radius", end.range, 25.0, 1e-3)
	var half := NavigatorRules.state_at(1.1, 25.0, 0.5)
	_is("half way is between the two radii", half.range > 1.1 and half.range < 25.0)
	# Going down is the same ellipse read backwards: the film covers the same ground.
	var down := NavigatorRules.state_at(25.0, 1.1, 0.5)
	_near("the way down is the way up run backwards", down.range, half.range, 1e-6)

## The whole voyage from L2 at full energy: DOWN TO GEOSYNC, DOWN TO LOW ORBIT, UP TO GEOSYNC, UP TO FLAT
## SPACE, each charged against the tank; it prints one line per move, and holds that it takes about 47 days.
func _ledger() -> void:
	var place := "L2"
	var energy := ApproachRules.ENERGY_FULL
	var days := 0.0
	print("ledger from L2 with %.1f energy:" % energy)
	for to in ["GEOSYNC", "LOW", "GEOSYNC", "FLAT"]:
		var row: Dictionary = {}
		for move_row in NavigatorRules.moves(place, energy):
			if move_row.to == to:
				row = move_row
				break
		_is("there is a move from %s to %s" % [place, to], not row.is_empty())
		print("  %-18s dv %.4f  energy %.3f  days %s" % [row.name, row.dv, row.energy, NavigatorRules.days_text(row.days)])
		energy -= row.energy
		days += row.days
		place = to
	print("  total: %d days, %.2f energy left" % [roundi(days), energy])
	_near("the voyage takes about 47 days", days, 41.5 + 2.0 + 2.0 + 2.0, 4.0)
	_is("the voyage leaves most of the tank", energy > 55.0 and energy < 61.0)


## The burn time and its share of the orbit: accel is about 0.1 g, a 1 v0 burn takes about 2.5 hours,
## a small burn at geosync is a tiny fraction of the orbit, a big burn near the planet is half an orbit,
## burn_text writes minutes/hours/days, and every move has positive burn and share while hold has zero.
func _burn() -> void:
	_is("accel is between 0.09 and 0.10", NavigatorRules.accel() >= 0.09 and NavigatorRules.accel() <= 0.10)
	var one_v0_hours := NavigatorRules.burn_time(1.0) * ApproachRules.MINUTES / 60.0
	_is("burn_time(1.0) is between 2.2 and 2.7 hours", one_v0_hours >= 2.2 and one_v0_hours <= 2.7)
	var geo_share := NavigatorRules.burn_share(0.10, 6.62)
	_is("burn_share(0.10, 6.62) is between 0.005 and 0.02", geo_share >= 0.005 and geo_share <= 0.02)
	var low_share := NavigatorRules.burn_share(0.37, 1.1)
	_is("burn_share(0.37, 1.1) is between 0.4 and 0.7", low_share >= 0.4 and low_share <= 0.7)
	_is("burn_text(5.0 / MINUTES) is 5M", NavigatorRules.burn_text(5.0 / ApproachRules.MINUTES) == "5M")
	_is("burn_text(120.0 / MINUTES) is 2.0H", NavigatorRules.burn_text(120.0 / ApproachRules.MINUTES) == "2.0H")
	_is("burn_text(4320.0 / MINUTES) is 3.0D", NavigatorRules.burn_text(4320.0 / ApproachRules.MINUTES) == "3.0D")
	for place in ["L2", "GEOSYNC", "LOW", "FLAT"]:
		var moves := NavigatorRules.moves(place, 62.0)
		for move in moves:
			_is("move from %s to %s has burn > 0" % [place, move.to], move.burn > 0.0)
			_is("move from %s to %s has share > 0" % [place, move.to], move.share > 0.0)
	var hold_card := NavigatorRules.hold("L2", 10.0, 62.0)
	_near("hold card has burn == 0", hold_card.burn, 0.0)
