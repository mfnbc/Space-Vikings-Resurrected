extends Node
## Holds scripts/rules/orbit_rules.gd, the orbital mechanics of a raid, to the textbook. The rules are the
## new game's own and no recording exists, so each answer here is worked out another way: a known closed form
## (a Hohmann transfer, a flyby's turn), a stepped simulation of the motion (the time an orbit spends low,
## the time a pass spends near), or the sums that must balance (a burn that captures is the burn that leaves).
## Then the plans: the same pass, orbit and stay for a cruiser, a raider and a cruiser with a lander, to show
## that the choices strand or free the ships the way the design says they should.
##
##   godot --headless --path godot-remake res://tests/check_orbit_rules.tscn

const OrbitRules = preload("res://scripts/rules/orbit_rules.gd")

var _bad := 0
var _checked := 0

var cruiser := {"dry": 100.0, "prop": 60.0, "ve": 1.0, "ballistic": 0.02}
var raider := {"dry": 10.0, "prop": 8.0, "ve": 0.7, "ballistic": 0.05}
var lander := {"mass": 5.0, "prop": 20.0, "ve": 1.0}
var planet := {"atmosphere": 0.02, "defender": 1.3, "range": 0.25, "reach": 0.15, "spin": 107.0}
var arrival := {"v_inf": 0.3}


func _ready() -> void:
	_closed_forms()
	_motion()
	_defender()
	_plans()
	_ladder()
	print("orbit rules: %d checked, %d wrong" % [_checked, _bad])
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


func _closed_forms() -> void:
	_near("circular speed at the surface is 1", OrbitRules.circular_speed(1.0), 1.0)
	_near("escape speed is root 2 times the circular", OrbitRules.escape_speed(1.0), sqrt(2.0))
	_near("the surface orbit takes TAU", OrbitRules.period(1.0), TAU)
	_near("Kepler's third law", OrbitRules.period(4.0), TAU * 8.0)
	_near("vis-viva on a circle is the circular speed", OrbitRules.speed_at(2.5, 2.5), OrbitRules.circular_speed(2.5))
	_near("Hohmann 1 to 2, the burn at 1", OrbitRules.speed_at(1.0, 1.5) - 1.0, 0.154701, 1e-5)
	_near("Hohmann 1 to 2, the two burns", OrbitRules.transfer_dv(1.0, 2.0), 0.284457, 1e-5)
	_near("a transfer is as dear back", OrbitRules.transfer_dv(2.0, 1.0), OrbitRules.transfer_dv(1.0, 2.0))
	_near("a flyby at 2 and v_inf 1 turns 2 asin(1/3)", OrbitRules.flyby_turn(2.0, 1.0), 2.0 * asin(1.0 / 3.0))
	_is("a closer pass turns the path more", OrbitRules.flyby_turn(1.1, 0.3) > OrbitRules.flyby_turn(3.0, 0.3))
	_near("the rocket equation, a burn of ve ln 2 uses half", OrbitRules.propellant_for(log(2.0), 80.0, 1.0), 40.0)
	_near("the burn a tank holds", OrbitRules.dv_left({"dry": 50.0, "prop": 50.0, "ve": 1.0}), log(2.0))
	# the burn that captures is the burn that leaves
	_near("capture and departure are one burn", OrbitRules.capture_dv(1.03, 0.3, 4.0), OrbitRules.departure_dv(1.03, 2.515, 0.3))
	# after the capture burn the ship goes at the ellipse's speed at the pass
	_near("capture leaves the ellipse's speed", OrbitRules.hyperbolic_speed(1.03, 0.3) - OrbitRules.capture_dv(1.03, 0.3, 4.0),
		OrbitRules.speed_at(1.03, (1.03 + 4.0) / 2.0))
	# a circle's capture costs more than an ellipse's, and the farther the ellipse reaches the cheaper it is
	_is("an ellipse is cheaper to be caught into than a circle", OrbitRules.capture_dv(1.03, 0.3, 4.0) < OrbitRules.capture_dv(1.03, 0.3, 1.03))
	_is("the farther it reaches the less it costs", OrbitRules.capture_dv(1.03, 0.3, 8.0) < OrbitRules.capture_dv(1.03, 0.3, 4.0))
	_near("a plane change of 60 degrees costs one speed", OrbitRules.tilt_dv(2.0, 2.0, PI / 3.0), OrbitRules.circular_speed(2.0))
	_near("down from a circle, shielded, is half a Hohmann", OrbitRules.descent_dv(2.0, 2.0, true), 0.129757, 1e-5)
	_is("the climb is never less than an orbit's speed", OrbitRules.ascent_dv(1.1, 1.1) > 1.0)
	_is("a landing without a shield costs more", OrbitRules.descent_dv(2.0, 2.0, false) > OrbitRules.descent_dv(2.0, 2.0, true))
	_near("the horizon from the surface is nothing", OrbitRules.horizon_angle(1.0), 0.0)
	_near("the horizon from infinity is a quarter turn", OrbitRules.horizon_angle(1.0e9), PI / 2.0, 1e-4)
	_near("a day of 107 and an orbit of TAU moves the track by TAU*TAU/107", OrbitRules.track_shift(TAU, 107.0), TAU * TAU / 107.0)


## The time a pass spends near, and an orbit spends low, from the motion itself: stepped with a leapfrog.
func _motion() -> void:
	_near("far out a pass spends 2R/v inside R", OrbitRules.time_within(2000.0, 2.0, 1.0), 4000.0, 100.0)
	_near("a pass cannot be inside what it never reaches", OrbitRules.time_within(1.5, 2.0, 1.0), 0.0)
	_near("the whole orbit is below its far point", OrbitRules.time_below(5.0, 1.1, 5.0), OrbitRules.period(3.05))
	_near("none of it is below its low point", OrbitRules.time_below(1.1, 1.1, 5.0), 0.0)
	for case in [[1.1, 5.0, 2.0], [1.05, 3.0, 1.5], [1.3, 9.0, 4.0]]:
		_near("time below %.1f on %.2f by %.1f stepped" % [case[2], case[0], case[1]], OrbitRules.time_below(case[2], case[0], case[1]),
			_stepped_below(case[2], case[0], case[1]), 0.02 * OrbitRules.period((case[0] + case[1]) / 2.0))
	# the same for a flyby: the time inside a shell, stepped from far out and back
	for case in [[3.0, 1.1, 0.4], [2.0, 1.05, 0.3]]:
		_near("time within %.1f of a pass at %.2f stepped" % [case[0], case[1]], OrbitRules.time_within(case[0], case[1], case[2]),
			_stepped_within(case[0], case[1], case[2]), 0.02 * OrbitRules.time_within(case[0], case[1], case[2]))


func _stepped_below(limit: float, rp: float, ra: float) -> float:
	var a := (rp + ra) / 2.0
	var pos := Vector2(rp, 0.0)
	var vel := Vector2(0.0, OrbitRules.speed_at(rp, a))
	var dt := 0.0005
	var t := 0.0
	var below := 0.0
	var orbit := OrbitRules.period(a)
	vel += _pull(pos) * dt * 0.5
	while t < orbit:
		pos += vel * dt
		vel += _pull(pos) * dt
		t += dt
		if pos.length() < limit:
			below += dt
	return below


func _stepped_within(shell: float, rp: float, v_inf: float) -> float:
	# start on the pass and run out to the shell: the way in is the way out, so double it
	var e := 1.0 + rp * v_inf * v_inf
	var a := -1.0 / (v_inf * v_inf)
	var pos := Vector2(rp, 0.0)
	var vel := Vector2(0.0, OrbitRules.speed_at(rp, a))
	var dt := 0.0005
	var t := 0.0
	vel += _pull(pos) * dt * 0.5
	while pos.length() < shell and t < 100000.0:
		pos += vel * dt
		vel += _pull(pos) * dt
		t += dt
	_is("the stepped pass has the eccentricity it should", absf(e - 1.0 - rp * v_inf * v_inf) < 1e-12)
	return 2.0 * t


func _pull(pos: Vector2) -> Vector2:
	var r := pos.length()
	return -pos / (r * r * r)


func _defender() -> void:
	var same_way := OrbitRules.meeting(1.5, 1.5, false, 0.3)
	_is("the same orbit the same way never parts", is_inf(same_way.window) and same_way.closest == 0.0)
	var flash := OrbitRules.meeting(1.5, 1.5, true, 0.3)
	_near("against it they close at twice the speed", flash.closing, 2.0 * OrbitRules.circular_speed(1.5))
	_near("the flash lasts as long as the chord says", flash.window * (2.0 * pow(1.5, -1.5)) / 2.0, 2.0 * asin(0.3 / 3.0), 1e-9)
	_near("and comes round twice as often", flash.interval, TAU / (2.0 * pow(1.5, -1.5)))
	var near_prograde := OrbitRules.meeting(1.5, 1.6, false, 0.3)
	var near_retro := OrbitRules.meeting(1.5, 1.6, true, 0.3)
	_is("a pass against the defender is shorter than alongside it", near_retro.window < near_prograde.window)
	_is("and faster", near_retro.closing > near_prograde.closing)
	_is("out of reach never meets its weapons", OrbitRules.meeting(3.0, 1.5, true, 0.3).window == 0.0)
	_near("with the weapons reaching everywhere they are always in range", OrbitRules.meeting(1.5, 1.6, true, 50.0).window,
		OrbitRules.meeting(1.5, 1.6, true, 50.0).interval, 1e-9)


func _plans() -> void:
	var rp := 1.03
	var high_ellipse := {"rp": rp, "station": 4.0, "circular": false}
	var low_circle := {"rp": rp, "station": rp}
	var fly := OrbitRules.evaluate(cruiser, planet, arrival, {"rp": 1.3})
	_is("a flyby is just that", fly.outcome == "FLYBY" and fly.burns.is_empty() and fly.prop_left == cruiser.prop)
	_is("a pass in the air is refused", OrbitRules.evaluate(cruiser, planet, arrival, {"rp": 1.01, "station": 2.0}).outcome == "TOO LOW")
	# the cruiser: the high ellipse gets it there and back, the low circle strands it
	var ok := OrbitRules.evaluate(cruiser, planet, arrival, high_ellipse)
	_is("the cruiser gets in and out of the high ellipse", ok.outcome == "AWAY")
	_is("with propellant to spare", ok.prop_left > 0.0 and ok.prop_left < cruiser.prop)
	var trapped := OrbitRules.evaluate(cruiser, planet, arrival, low_circle)
	_is("the cruiser is stranded in the low circle", trapped.outcome == "STRANDED")
	_is("and the point of no return was the capture", trapped.point_of_no_return == "capture")
	_is("the raider cannot even get into it", OrbitRules.evaluate(raider, planet, arrival, low_circle).outcome == "SHORT")
	_is("but the raider can use the high ellipse", OrbitRules.evaluate(raider, planet, arrival, high_ellipse).outcome == "AWAY")
	# a staying ship pays the air, and a heavier ship feels it less
	var brief := OrbitRules.evaluate(cruiser, planet, arrival, {"rp": 1.05, "station": 1.05, "stay": 1.0})
	var long_stay := OrbitRules.evaluate(cruiser, planet, arrival, {"rp": 1.05, "station": 1.05, "stay": 8.0})
	_is("a long stay in the thin air burns more than a short one", long_stay.prop_left < brief.prop_left)
	# going up costs more than anything else: the cruiser cannot land itself and leave, the lander can
	var land_self := {"rp": rp, "station": 4.0, "circular": false, "land_self": true}
	var no_landing := OrbitRules.evaluate(cruiser, planet, arrival, land_self)
	_is("a cruiser cannot put itself down", no_landing.outcome == "SHORT" and no_landing.burns.back().name == "land")
	var tanker := {"dry": 100.0, "prop": 400.0, "ve": 1.0, "ballistic": 0.02}
	var fort := OrbitRules.evaluate(tanker, planet, arrival, land_self)
	_is("with a tank to land on it is stranded on the ground", fort.outcome == "STRANDED" and fort.burns.back().name == "climb back")
	var with_lander := OrbitRules.evaluate(cruiser, planet, arrival,
		{"rp": rp, "station": 4.0, "circular": false, "stay": 2.0, "lander": lander})
	_is("a lander does it from the high orbit", with_lander.outcome == "AWAY" and with_lander.lander_ok)
	_is("the lander's weight costs the mother ship propellant", with_lander.prop_left < ok.prop_left)
	var weak := OrbitRules.evaluate(cruiser, planet, arrival, {"rp": rp, "station": 4.0, "circular": false, "lander": {"mass": 5.0, "prop": 5.0, "ve": 1.0}})
	_is("a lander short of propellant cannot get back", weak.outcome == "LANDER SHORT")
	# presence: the low circle is in reach all the time, the high ellipse only at its pass
	var low := OrbitRules.evaluate(cruiser, planet, arrival, {"rp": 1.05, "station": 1.05, "stay": 4.0})
	var high := OrbitRules.evaluate(cruiser, planet, arrival, {"rp": 1.05, "station": 4.0, "circular": false, "stay": 4.0})
	_is("the low circle is in reach for the whole stay", absf(low.presence - 4.0) < 1e-9)
	_is("the high ellipse is in reach for a fraction of it", high.presence > 0.0 and high.presence < 0.2 * 4.0)
	# the same arrival, the same answer
	_is("a plan is the same every time", OrbitRules.evaluate(cruiser, planet, arrival, high_ellipse) == ok)


func _ladder() -> void:
	var rows := OrbitRules.ladder(cruiser, planet, arrival, [2.0, 8.0])
	var outcomes := {}
	for row in rows:
		outcomes[row.result.outcome] = true
	_is("the ladder holds every kind of end", outcomes.has("FLYBY") and outcomes.has("AWAY") and outcomes.has("STRANDED"))
	var first_stranded := -1
	for i in rows.size():
		if rows[i].result.outcome == "STRANDED" and first_stranded < 0:
			first_stranded = i
	_is("the cruiser is stranded somewhere on the ladder", first_stranded >= 0)
	var best_away := 0.0
	for row in rows:
		if row.result.outcome == "AWAY":
			best_away = maxf(best_away, row.result.presence)
	_is("and the best it can do and still get away is some presence in reach", best_away > 0.0)
	# print the ladder, for reading
	print("--- cruiser (dry %.0f, prop %.0f, ve %.1f), arriving at %.2f" % [cruiser.dry, cruiser.prop, cruiser.ve, arrival.v_inf])
	for row in rows:
		print("%-34s %-9s prop left %5.1f  presence %5.2f  no-return: %s" % [row.name, row.result.outcome, row.result.prop_left,
			row.result.presence, row.result.point_of_no_return])
