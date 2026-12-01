extends RefCounted
## The orbital mechanics of a raid: what a pass, an orbit, a stay and a landing cost in propellant,
## and whether the ship can still get away afterwards. Not the original's (it has no orbits): this
## is the new game's, and nothing here is held to a recording; tests/check_orbit_rules.gd holds it
## to the textbook answers. No screen in it.
##
## One gravity well, the planet, is the only frame. Two-body motion on rails, so everything is a
## formula and a run is the same every time. The units are the planet's: length in planet radii,
## speed in the speed of a circular orbit at the surface, time in the surface orbit's period over
## TAU. In them the planet's gravity parameter is 1, a circular orbit at r goes at 1/sqrt(r), and
## the surface orbit takes TAU. A ship's mass is in any unit, only the ratios matter.
##
## A ship is {"dry": mass, "prop": propellant mass, "ve": exhaust speed, "ballistic": drag factor}.
## A planet is {"atmosphere": height of the air, "defender": radius of the defender's orbit,
## "range": reach of its weapons, "reach": the altitude the support strikes from, "spin": the day}.
## A plan is {"rp": closest pass, "station": orbit to settle in (0 for a flyby), "circular": settle
## in a circle (default) or stay in the capture ellipse, "tilt": plane change, "stay": time on
## station, "exit": speed to leave with (default the arrival's), "lander": {...} or "land_self"}.

## Gravity and the air's drag on a climb or a descent, as a fraction of the surface orbit's speed.
const CLIMB_LOSS := 0.2
## How quickly the air thins with height, in planet radii (about 75 km on a world the size of ours).
const SCALE_HEIGHT := 0.012


# --- the orbit ----------------------------------------------------------------------


static func circular_speed(r: float) -> float:
	return sqrt(1.0 / r)


static func escape_speed(r: float) -> float:
	return sqrt(2.0 / r)


## The speed at the radius r on an orbit of semi-major axis a (negative on a hyperbola).
static func speed_at(r: float, a: float) -> float:
	return sqrt(2.0 / r - 1.0 / a)


## The speed at r of a ship that is still going at v_inf a long way off.
static func hyperbolic_speed(r: float, v_inf: float) -> float:
	return sqrt(v_inf * v_inf + 2.0 / r)


static func period(a: float) -> float:
	return TAU * pow(a, 1.5)


## The burns to go from one circular orbit to another along the ellipse that touches both.
static func transfer_dv(r1: float, r2: float) -> float:
	var a := (r1 + r2) / 2.0
	return absf(speed_at(r1, a) - circular_speed(r1)) + absf(circular_speed(r2) - speed_at(r2, a))


## How far a pass at rp, arriving at v_inf, turns the ship's path: a slingshot's change of direction.
static func flyby_turn(rp: float, v_inf: float) -> float:
	return 2.0 * asin(1.0 / (1.0 + rp * v_inf * v_inf))


## How long a pass spends inside the radius `within` of the planet, in and out (a ship arriving at v_inf).
static func time_within(within: float, rp: float, v_inf: float) -> float:
	if within <= rp:
		return 0.0
	var e := 1.0 + rp * v_inf * v_inf
	var h := acosh((within * v_inf * v_inf + 1.0) / e)
	return 2.0 * (e * sinh(h) - h) / (v_inf * v_inf * v_inf)


## How long an orbit spends below the radius `limit` each time round: the time the support is in reach.
static func time_below(limit: float, rp: float, ra: float) -> float:
	if limit <= rp:
		return 0.0
	if limit >= ra:
		return period((rp + ra) / 2.0)
	var a := (rp + ra) / 2.0
	var e := (ra - rp) / (ra + rp)
	var big_e := acos((1.0 - limit / a) / e)
	return 2.0 * (big_e - e * sin(big_e)) * pow(a, 1.5)


## The angle from the point under the ship to the horizon: how much of the planet it sees.
static func horizon_angle(r: float) -> float:
	return acos(1.0 / r)


## How far the planet's turning moves the ground track on from one orbit to the next, round the equator.
static func track_shift(orbit_period: float, spin: float) -> float:
	return TAU * orbit_period / spin


# --- the burns -------------------------------------------------------------------------


## The burn at the closest pass to be caught into the orbit that reaches out to ra.
static func capture_dv(rp: float, v_inf: float, ra: float) -> float:
	return hyperbolic_speed(rp, v_inf) - speed_at(rp, (rp + ra) / 2.0)


## The burn at radius r of an orbit of semi-major axis a to go away at v_inf.
static func departure_dv(r: float, a: float, v_inf: float) -> float:
	return hyperbolic_speed(r, v_inf) - speed_at(r, a)


## Turning the orbit's plane by `tilt` at radius r (a circle, or at the pass of an ellipse of axis a).
static func tilt_dv(r: float, a: float, tilt: float) -> float:
	return 2.0 * speed_at(r, a) * sin(tilt / 2.0)


## The burns to come down from an orbit that reaches from rp to ra: one at the far point to lower the pass to
## the surface (cheap when that point is far out), and, with no heat shield, one to kill the speed that is left.
static func descent_dv(rp: float, ra: float, shielded: bool) -> float:
	var lower := speed_at(ra, (rp + ra) / 2.0) - speed_at(ra, (ra + 1.0) / 2.0)
	return lower if shielded else lower + speed_at(1.0, (ra + 1.0) / 2.0)


## The burns to go up from the ground into that orbit: out to its far point, the burn there to match it, and
## what the climb through the air and against gravity costs besides. Whatever the orbit, it is about a
## circular orbit's speed at the least, which is why a landing is dear.
static func ascent_dv(rp: float, ra: float) -> float:
	var out := speed_at(1.0, (ra + 1.0) / 2.0)
	return out + absf(speed_at(ra, (rp + ra) / 2.0) - speed_at(ra, (ra + 1.0) / 2.0)) + CLIMB_LOSS


## What the air takes from an orbit over `stay` that has to be burned to keep it, for a ship with the
## drag factor `ballistic`: the air's density at the pass, along the time spent in it.
static func drag_dv(rp: float, ra: float, ballistic: float, stay: float) -> float:
	var a := (rp + ra) / 2.0
	var orbit := period(a)
	var vp := speed_at(rp, a)
	var in_air := orbit
	var climb := vp * vp / rp - 1.0 / (rp * rp) # how fast the path leaves the pass
	if climb > 1e-9:
		in_air = minf(orbit, sqrt(TAU * SCALE_HEIGHT / climb))
	var per_orbit := ballistic * exp(-(rp - 1.0) / SCALE_HEIGHT) * vp * vp * in_air
	return per_orbit * stay / orbit


## What the rocket equation says: the propellant a burn of dv uses, for a ship of `mass` with the exhaust speed ve.
static func propellant_for(dv: float, mass: float, ve: float) -> float:
	return mass * (1.0 - exp(-dv / ve))


## The burn a ship can still make.
static func dv_left(ship: Dictionary) -> float:
	return ship.ve * log((ship.dry + ship.prop) / ship.dry)


# --- the defender -----------------------------------------------------------------------


## How a circle at `r` meets the defender's circle at `r_def` (the same plane): the closest the two come, how
## fast they close there, how long they are within weapon range at each meeting and how often they meet.
## Going the same way and at the same radius they never part; going against it they cross in a flash.
static func meeting(r: float, r_def: float, retrograde: bool, reach: float) -> Dictionary:
	var w := pow(r, -1.5)
	var w_def := pow(r_def, -1.5)
	var rate := (w + w_def) if retrograde else absf(w - w_def)
	var closing := (circular_speed(r) + circular_speed(r_def)) if retrograde else absf(circular_speed(r) - circular_speed(r_def))
	var closest := absf(r - r_def)
	var out := {"closest": closest, "closing": closing, "window": 0.0, "interval": INF}
	if rate < 1e-9:
		out.window = INF # side by side for good
		return out
	out.interval = TAU / rate
	if closest <= reach:
		var c := clampf((r * r + r_def * r_def - reach * reach) / (2.0 * r * r_def), -1.0, 1.0)
		out.window = 2.0 * acos(c) / rate
	return out


# --- a plan ------------------------------------------------------------------------------


## Works a plan through: every burn it needs, in order, what each leaves, whether the ship could still turn
## back after it, and how it ends: "FLYBY" (past and away), "AWAY" (came, stayed and left), "STRANDED" (in orbit
## with too little to leave), "SHORT" (could not even get there), "LANDER SHORT" (the lander cannot get back up)
## or "TOO LOW" (the pass is in the air).
static func evaluate(ship: Dictionary, planet: Dictionary, arrival: Dictionary, plan: Dictionary) -> Dictionary:
	var v_inf: float = arrival.v_inf
	var v_out: float = plan.get("exit", v_inf)
	var rp: float = plan.rp
	var result := {"burns": [], "outcome": "", "prop_left": ship.prop, "turn": flyby_turn(rp, v_inf), "presence": 0.0,
		"exposure": time_within(planet.defender + planet.range, rp, v_inf), "point_of_no_return": ""}
	if rp < 1.0 + planet.atmosphere:
		result.outcome = "TOO LOW"
		return result
	var station: float = plan.get("station", 0.0)
	if station <= 0.0:
		result.outcome = "FLYBY"
		return result
	var lander: Dictionary = plan.get("lander", {})
	var state := {"mass": ship.dry + ship.prop + lander.get("mass", 0.0) + lander.get("prop", 0.0), "prop": ship.prop, "ve": ship.ve}
	var ra := maxf(station, rp)
	var orbit := {"rp": rp, "a": (rp + ra) / 2.0, "ra": ra}
	var circular: bool = plan.get("circular", true)
	var steps: Array = [["capture", capture_dv(rp, v_inf, ra)]]
	if circular and station > rp:
		steps.append(["circularise", circular_speed(station) - speed_at(station, (rp + ra) / 2.0)])
	elif station < rp:
		steps.append(["lower the orbit", transfer_dv(rp, station)])
	# the orbit the ship is in after each step, for what it would cost to leave from there
	var shapes: Array = [orbit]
	if circular and station > rp:
		shapes.append({"rp": station, "a": station, "ra": station})
	elif station < rp:
		shapes.append({"rp": station, "a": station, "ra": station})
	var tilt: float = plan.get("tilt", 0.0)
	var here: Dictionary = shapes.back()
	if tilt != 0.0:
		steps.append(["change the plane", tilt_dv(here.rp, here.a, tilt)])
		shapes.append(here)
	if not lander.is_empty():
		# the lander carries its own propellant for the way down and back; its shield does the braking
		var round_trip := descent_dv(here.rp, here.ra, true) + ascent_dv(here.rp, here.ra)
		result["lander_ok"] = lander.prop >= propellant_for(round_trip, lander.mass + lander.prop, lander.ve) - 1e-12
	var stay: float = plan.get("stay", 0.0)
	if stay > 0.0:
		steps.append(["hold the orbit against the air", drag_dv(here.rp, here.ra, ship.ballistic, stay)])
		shapes.append(here)
	if plan.get("land_self", false):
		steps.append(["land", descent_dv(here.rp, here.ra, false)])
		steps.append(["climb back", ascent_dv(here.rp, here.ra)])
		shapes.append(here)
		shapes.append(here)
	steps.append(["leave", 0.0]) # worked out below, from wherever the ship ends up
	var failed := ""
	for i in steps.size():
		var shape: Dictionary = shapes[mini(i, shapes.size() - 1)]
		var leaving: bool = steps[i][0] == "leave"
		var dv: float = departure_dv(shape.rp, shape.a, v_out) if leaving else steps[i][1]
		var need := propellant_for(dv, state.mass, state.ve)
		if need > state.prop + 1e-12:
			failed = steps[i][0]
			result.burns.append({"name": steps[i][0], "dv": dv, "short": true})
			break
		state.prop -= need
		state.mass -= need
		var turn_back := departure_dv(shape.rp, shape.a, v_out)
		var can_leave: bool = propellant_for(turn_back, state.mass, state.ve) <= state.prop + 1e-12
		result.burns.append({"name": steps[i][0], "dv": dv, "prop_left": state.prop, "can_still_leave": can_leave})
		if not can_leave and result.point_of_no_return == "" and not leaving:
			result.point_of_no_return = steps[i][0]
	result.prop_left = state.prop
	result.presence = time_below(1.0 + planet.reach, here.rp, here.ra) * stay / period(here.a) if stay > 0.0 else 0.0
	if failed == "":
		result.outcome = "AWAY" if result.get("lander_ok", true) else "LANDER SHORT"
	elif failed == "leave" or failed == "climb back":
		result.outcome = "STRANDED"
	else:
		result.outcome = "SHORT"
	return result


## The usual choices, from a pass to a long stay in low orbit, each worked out: a table for the navigator to
## sort and show.
static func ladder(ship: Dictionary, planet: Dictionary, arrival: Dictionary, stays: Array, lander: Dictionary = {}) -> Array:
	var rows: Array = []
	var rp: float = 1.0 + planet.atmosphere * 1.5
	rows.append({"name": "flyby", "plan": {"rp": rp}})
	for station in [4.0, 2.0, 1.4, 1.1]:
		for circular in [false, true]:
			for stay in stays:
				var plan := {"rp": rp, "station": station, "circular": circular, "stay": stay}
				if not lander.is_empty():
					plan["lander"] = lander
				rows.append({"name": "%s orbit at %.1f, stay %.1f" % ["circular" if circular else "elliptical", station, stay], "plan": plan})
	for row in rows:
		row["result"] = evaluate(ship, planet, arrival, row.plan)
	return rows
