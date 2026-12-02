extends Node
## Holds scripts/rules/approach_rules.gd, the arrival at a star and the choice of a pass, to the textbook.
## The rules are the new game's own and no recording exists, so each answer here is worked out another way:
## the track is flown by a stepped simulation of the motion and its closest point, its time and the time it
## spends low are read off that; the burn that moves the aim is the angular momentum it must change; the
## table of what a planet does is read cell by cell.
##
##   godot --headless --path godot-remake res://tests/check_approach_rules.tscn

const ApproachRules = preload("res://scripts/rules/approach_rules.gd")
const OrbitRules = preload("res://scripts/rules/orbit_rules.gd")

var _bad := 0
var _checked := 0


func _ready() -> void:
	_geometry()
	_base()
	_flown()
	_cards()
	_planet()
	print("approach rules: %d checked, %d wrong" % [_checked, _bad])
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


func _geometry() -> void:
	var v := ApproachRules.base_speed()
	_is("space is not flat inside the radius, and is at it", not ApproachRules.flat_enough(24.9) and ApproachRules.flat_enough(25.0))
	_is("a planet may say its own", ApproachRules.flat_enough(40.0, {"flat": 40.0}) and not ApproachRules.flat_enough(39.0, {"flat": 40.0}))
	for rp in [1.03, 1.1, 4.5, 7.7, 11.0]:
		var b := ApproachRules.impact_parameter(rp, v)
		_near("the aim of a pass at %.2f gives it back" % rp, ApproachRules.pass_radius(b, v), rp, 1e-9)
		# the angular momentum is the aim times the speed at a distance, and a pass's own is the root of its
		# parameter: the two are one way of saying the same orbit
		var e: float = 1.0 + rp * v * v
		_near("the angular momentum at %.2f" % rp, b * v, sqrt(rp * (1.0 + e)), 1e-9)
	_near("moving the aim by nothing costs nothing", ApproachRules.midcourse_dv(7.0, 7.0, v), 0.0)
	_near("moving it by ten radii, from the edge", ApproachRules.midcourse_dv(5.0, 15.0, v), 10.0 * v / 25.0, 1e-12)
	_is("a bigger nudge costs more", ApproachRules.midcourse_dv(5.0, 15.0, v) > ApproachRules.midcourse_dv(5.0, 10.0, v))
	# the arrival comes from the dice, between the ends of the range
	var low := ApproachRules.arrival(func() -> float: return 0.0)
	var high := ApproachRules.arrival(func() -> float: return 1.0)
	_near("the lowest aim the jump leaves", low.b, ApproachRules.ARRIVAL_AIM.x)
	_near("the highest", high.b, ApproachRules.ARRIVAL_AIM.y)
	_is("the lowest does not hit the air", ApproachRules.pass_radius(low.b, low.v_inf) > 1.0 + ApproachRules.PLANET.atmosphere)
	# a burn's cost is the rocket equation in the ship, and is dearer the more the ship holds
	_near("a burn is the rocket equation", ApproachRules.energy_cost(0.1, 60.0), OrbitRules.propellant_for(0.1, 160.0, ApproachRules.SHIP.ve), 1e-12)
	_is("a fuller ship pays more for the same", ApproachRules.energy_cost(0.1, 60.0) > ApproachRules.energy_cost(0.1, 10.0))
	_is("a span of nothing is none", ApproachRules.span_text(0.0) == "NONE")
	_is("a short one is in minutes", ApproachRules.span_text(1.0) == "14M")
	_is("a long one is in hours", ApproachRules.span_text(10.0) == "2.4H")


## Flies a pass step by step from where the track begins and reads it back: {"periapsis", "t_periapsis"
## (time from the start), "low" (the time inside `within`), "sample" (the radius at `sample_at`)}.
func _fly(rp: float, v: float, within: float, sample_at: float) -> Dictionary:
	var start := ApproachRules.track(rp, v, 1)[0]
	var e := 1.0 + rp * v * v
	var h := sqrt(rp * (1.0 + e))
	var pos := Vector2(cos(start.y), sin(start.y)) * start.x
	var out := pos / start.x
	var around := Vector2(-sin(start.y), cos(start.y))
	var speed := sqrt(v * v + 2.0 / start.x)
	var along := h / start.x
	var vel := -out * sqrt(speed * speed - along * along) + around * along
	var dt := 0.001
	var t := 0.0
	var found := {"periapsis": INF, "t_periapsis": 0.0, "low": 0.0, "sample": -1.0, "swept": 0.0}
	var began := pos.angle()
	while true:
		var r := pos.length()
		if r < found.periapsis:
			found.periapsis = r
			found.t_periapsis = t
		if r <= within:
			found.low += dt
		if found.sample < 0.0 and t >= sample_at:
			found.sample = r
		if t > found.t_periapsis and r >= start.x:
			found.swept = pos.angle() - began
			break
		vel += -pos / (r * r * r) * dt * 0.5 # kick, drift, kick
		pos += vel * dt
		var r2 := pos.length()
		vel += -pos / (r2 * r2 * r2) * dt * 0.5
		t += dt
	return found


func _base() -> void:
	var spin: float = ApproachRules.PLANET.spin
	var station := ApproachRules.geosync_radius(spin)
	_near("the day at geosynchronous height is the planet's", OrbitRules.period(station), spin, 1e-9)
	_is("a few radii out, as for a world with a day of a little over a day", station > 6.0 and station < 7.5)
	# a ship at the flat radius going at the base speed, braking at the cap straight against its motion, with
	# gravity pulling it in, has the speed of the circle there when it reaches geosynchronous height
	var v_inf := ApproachRules.base_speed()
	var r := ApproachRules.FLAT_RADIUS
	var speed := sqrt(v_inf * v_inf + 2.0 / r)
	var dt := 0.0005
	var t := 0.0
	while r > station:
		speed -= (ApproachRules.G_CAP - 1.0 / (r * r)) * dt # braking takes the speed off, and gravity puts some on
		r -= speed * dt
		t += dt
	_near("at the cap, the whole way, it arrives at the speed of the station's circle", speed, OrbitRules.circular_speed(station), 0.01)
	_is("in an hour or two", t * ApproachRules.MINUTES > 60.0 and t * ApproachRules.MINUTES < 120.0)
	_is("with a ship that could not go in any faster and still stop (a little faster, it overshoots)",
			ApproachRules.base_speed() > 5.0 and ApproachRules.base_speed() < 7.0)


func _flown() -> void:
	var v := ApproachRules.base_speed()
	for rp in [1.03, 4.5]:
		var half := ApproachRules.time_to_flat(rp, v)
		var sample_at: float = half * 0.875 # u = -0.5 on the film's cubic clock
		var flown := _fly(rp, v, 1.15, sample_at)
		_near("the closest the stepped pass comes, rp %.2f" % rp, flown.periapsis, rp, rp * 0.002)
		_near("the time to the closest, rp %.2f" % rp, flown.t_periapsis, half, half * 0.003)
		if rp < 1.15:
			var window := OrbitRules.time_within(1.15, rp, v)
			_near("the time it spends low, rp %.2f" % rp, flown.low, window, window * 0.02)
		_near("the angle it sweeps, in to out, rp %.2f" % rp, flown.swept, 2.0 * ApproachRules.entry_anomaly(rp, v), 0.01)
		var state := ApproachRules.state_at(rp, v, -0.5)
		_near("the film at u = -0.5 is where the stepped pass is, rp %.2f" % rp, state.x, flown.sample, flown.sample * 0.004)
	for rp in [1.03, 4.5, 7.7]:
		var edge_in := ApproachRules.state_at(rp, v, -1.0)
		var edge_out := ApproachRules.state_at(rp, v, 1.0)
		var reach := ApproachRules.entry_anomaly(rp, v)
		_near("the film begins at the flat radius, rp %.2f" % rp, edge_in.x, ApproachRules.FLAT_RADIUS, 1e-6)
		_near("and ends there", edge_out.x, ApproachRules.FLAT_RADIUS, 1e-6)
		_near("coming in at the track's angle", edge_in.y, -reach, 1e-6)
		_near("and going out at the other", edge_out.y, reach, 1e-6)
		var middle := ApproachRules.state_at(rp, v, 0.0)
		_near("the film is at the closest pass in the middle", middle.x, rp, 1e-6) # (a Vector2 is single precision)
		_near("at no angle", middle.y, 0.0, 1e-6)
		var points := ApproachRules.track(rp, v, 40)
		_is("the drawn track has its points", points.size() == 41)
		_near("it starts at the flat radius", points[0].x, ApproachRules.FLAT_RADIUS, 1e-6)
		_near("and is nearest in the middle", points[20].x, rp, 1e-6)


func _cards() -> void:
	var v := ApproachRules.base_speed()
	var arriving := {"v_inf": v, "b": 6.0}
	var rows := ApproachRules.cards(arriving, 60.0)
	_is("a free track and four more", rows.size() == 5)
	var names: Array = []
	for row in rows:
		names.append(row.name)
	_is("from the furthest out to the lowest", names == ["STAND-OFF", "AS WE CAME", "PAST THE DEFENDER", "LOW PASS", "SKIM"])
	var came: Dictionary = rows[1]
	_near("the track the jump left is what the aim says", came.rp, ApproachRules.pass_radius(6.0, v), 1e-9)
	_near("and costs nothing", came.energy, 0.0)
	_is("and is free", came.free and came.dv == 0.0)
	var skim: Dictionary = rows[4]
	_near("a skim costs the move of its aim", skim.dv, ApproachRules.midcourse_dv(6.0, skim.b, v), 1e-12)
	_near("in energy", skim.energy, ApproachRules.energy_cost(skim.dv, 60.0), 1e-12)
	_is("the furthest from the aim costs the most of the others", skim.energy > rows[3].energy and rows[0].energy > 0.0)
	_is("a standoff is out of the defender's shell, and its window is none", rows[0].exposure == 0.0 and rows[0].window == 0.0)
	_is("a pass through the defender's orbit is exposed", rows[2].exposure > 0.0)
	_is("the low passes have a window, and the skim has more", rows[3].window > 0.0 and skim.window > rows[3].window)
	_is("the closer, the more it bends the path", skim.turn > rows[0].turn)
	var menaces: Array = []
	for row in rows:
		menaces.append(row.menace)
	_is("how they frighten: distant, distant (it passes just outside the shell), close, low, low", menaces == [0, 0, 1, 2, 2])
	_is("with the energy there is, all can be", rows.all(func(row: Dictionary) -> bool: return row.affordable))
	var thin := ApproachRules.cards(arriving, 3.0)
	var counted := 0
	for row in thin:
		if not row.affordable:
			counted += 1
		_is("a pass that leaves a point is affordable, one that does not is not (%s)" % row.name, row.affordable == (3.0 - row.energy >= 1.0))
	_is("and with so little some are out of reach", counted > 0)
	var skimming := ApproachRules.cards({"v_inf": v, "b": ApproachRules.impact_parameter(1.03, v)}, 60.0)
	_is("a jump that left the ship on the skim has no second one", skimming.size() == 4)


func _planet() -> void:
	var weak := 1
	var middling := 3
	var strong := 4
	_is("the tiers: 0 and 1 weak", ApproachRules.strength(0) == 0 and ApproachRules.strength(1) == 0)
	_is("2 and 3 middling", ApproachRules.strength(2) == 1 and ApproachRules.strength(3) == 1)
	_is("4 strong", ApproachRules.strength(4) == 2)
	var react := ApproachRules.Reaction
	var menace := ApproachRules.Menace
	# the table, cell by cell: (menace, tier) -> what it does
	var table := [
		[menace.DISTANT, weak, react.INVITE], [menace.DISTANT, middling, react.INVITE], [menace.DISTANT, strong, react.INVITE],
		[menace.CLOSE, weak, react.TRIBUTE], [menace.CLOSE, middling, react.INVITE], [menace.CLOSE, strong, react.SHUT],
		[menace.LOW, weak, react.TRIBUTE], [menace.LOW, middling, react.TRIBUTE], [menace.LOW, strong, react.SHUT],
	]
	for cell in table:
		_is("menace %d, tier %d" % [cell[0], cell[1]], ApproachRules.reaction(cell[0], cell[1], 100, false) == cell[2])
	_is("a planet that has surrendered always invites", ApproachRules.reaction(menace.LOW, strong, 100, true) == react.INVITE)
	_is("a planet with no people has nothing to pay with, and shuts up", ApproachRules.reaction(menace.LOW, weak, 0, false) == react.SHUT)
	_is("but a poor planet that is not asked to pay still invites", ApproachRules.reaction(menace.DISTANT, weak, 0, false) == react.INVITE)
	_near("tribute grows with the people and the fright", ApproachRules.tribute(menace.LOW, 100), 2.0 * ApproachRules.tribute(menace.CLOSE, 100))
	_near("and is nothing when nothing frightens", ApproachRules.tribute(menace.DISTANT, 100), 0.0)
	_near("and is the rate for each person", ApproachRules.tribute(menace.CLOSE, 125), 125.0 * ApproachRules.TRIBUTE_RATE)
	# the tribute is taken at an outpost out of the well, at a cost in energy to get there
	_near("getting to the outpost is the burn to match it", ApproachRules.outpost_cost(50.0), ApproachRules.energy_cost(ApproachRules.OUTPOST_DV, 50.0), 1e-12)
	var terms := ApproachRules.tribute_terms(menace.LOW, 90, 40.0)
	_is("with the energy to get there it is reachable", terms.reachable)
	_near("and the drain is what it costs", terms.drain, ApproachRules.outpost_cost(40.0), 1e-12)
	_near("the credits are the tribute", terms.credits, ApproachRules.tribute(menace.LOW, 90))
	_near("and the supplies are the whole of what is paid in, with room in the ship", terms.supplies, ApproachRules.RESUPPLY)
	var full := ApproachRules.tribute_terms(menace.LOW, 90, 61.0)
	_near("a ship nearly full takes only what it will hold", full.supplies, ApproachRules.ENERGY_FULL - (61.0 - full.drain), 1e-9)
	var spent := ApproachRules.tribute_terms(menace.LOW, 90, 1.2)
	_is("a ship too low to get there and keep a point cannot take it", not spent.reachable)
	_is("and is paid nothing", spent.credits == 0.0 and spent.supplies == 0.0)
