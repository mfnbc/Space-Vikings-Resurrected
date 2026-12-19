extends RefCounted
## The navigator: where the ship is parked, which moves it can make from there to another rung, what a stay
## at a rung costs, how both are written down, and the way across for the film. No screen in it;
## tests/check_navigator_rules.gd holds the figures to vis-viva worked by hand.
##
## The units are orbit_rules.gd's (length in planet radii, speed in the surface circular speed v0, time
## in the surface orbit's period over TAU); days come from ApproachRules.MINUTES.

const OrbitRules = preload("res://scripts/rules/orbit_rules.gd")
const ApproachRules = preload("res://scripts/rules/approach_rules.gd")
const PlacesRules = preload("res://scripts/rules/places_rules.gd")

## Where the ship can park, in planet radii. GEOSYNC is worked out from the day, not typed here.
const RADII := {"L2": 235.0, "LOW": 1.1, "FLAT": 25.0}

## What each place is called on the console.
const NAMES := {"L2": "L2 SADDLE", "GEOSYNC": "GEOSYNC", "LOW": "LOW ORBIT", "FLAT": "FLAT SPACE"}

## Stardate units per day of in-game time (one stardate unit = one day).
const STARDATE_PER_DAY := 1.0


## The radius of a place, in planet radii.
static func radius(place: String) -> float:
	if place == "GEOSYNC":
		return ApproachRules.geosync_radius(ApproachRules.PLANET.spin)
	return RADII[place]


## A span of time in the units of time, in days.
static func days_of(units: float) -> float:
	return units * ApproachRules.MINUTES / 1440.0


## Staying at `place` for `days`, as a card of the same shape as a move: {"name", "to", "dv", "energy",
## "days", "affordable", "left", "exposed"}. A place with no upkeep in the table costs nothing to hold.
static func hold(place: String, days: float, energy: float) -> Dictionary:
	var known: bool = PlacesRules.PLACES.has(place)
	var dv := float(PlacesRules.PLACES[place].upkeep_dv) * days if known else 0.0
	var cost := PlacesRules.upkeep_energy(place, days, energy)
	return {
		"name": "HOLD %d DAYS" % roundi(days),
		"to": place,
		"dv": dv,
		"energy": cost,
		"days": days,
		"affordable": energy >= cost,
		"left": maxf(energy - cost, 0.0),
		"exposed": false, # the ship is where it was parked, not on the way anywhere
	}


## A span of days in the words the console puts it in.
static func days_text(days: float) -> String:
	if days < 0.05:
		return "NONE"
	if days < 10.0:
		return "%.1fD" % days
	return "%dD" % roundi(days)


## How long the film of a stay runs, in seconds: quick for a night, slow for a long watch, and never
## more than ten.
static func film_seconds(days: float) -> float:
	return clampf(4.0 + 2.0 * log(1.0 + days), 4.0, 10.0)


# --- the way across -------------------------------------------------------------------------


## The half of the transfer ellipse from r1 to r2 as points in planet radii, the planet at the origin:
## the ship starts at angle 0 on its own radius and is at angle PI on the other's. Going down it is the
## same ellipse read the other way round, so those points come back reversed.
static func track(r1: float, r2: float, steps: int) -> PackedVector2Array:
	var a := (r1 + r2) / 2.0
	var e := absf(r2 - r1) / (r1 + r2)
	var points := PackedVector2Array()
	for k in steps + 1:
		var nu := PI * float(k) / steps
		var r := a * (1.0 - e * e) / (1.0 + e * cos(nu))
		points.append(Vector2(r * cos(nu), r * sin(nu)))
	if r1 > r2:
		points.reverse()
	return points


## Where the ship is on that ellipse at `u` of the way, as a fraction of the transfer's TIME (the film
## slows near the planet, so time and angle are not proportional): {"pos", "range", "days"}.
static func state_at(r1: float, r2: float, u: float) -> Dictionary:
	var e := absf(r2 - r1) / (r1 + r2)
	var a := (r1 + r2) / 2.0
	# Going down is the same ellipse from the far end: run it backwards and mirror the angle.
	var back := r1 > r2
	var mean := PI * (1.0 - u if back else u)
	var ecc := mean # Kepler's equation M = E - e sin E, by Newton
	for i in 8:
		ecc -= (ecc - e * sin(ecc) - mean) / (1.0 - e * cos(ecc))
	var nu := 2.0 * atan2(sqrt(1.0 + e) * sin(ecc / 2.0), sqrt(1.0 - e) * cos(ecc / 2.0))
	if back:
		nu = -nu
	var r := a * (1.0 - e * e) / (1.0 + e * cos(nu))
	return {"pos": Vector2(r * cos(nu), r * sin(nu)), "range": r, "days": u * days_of(OrbitRules.period(a) / 2.0)}


## The moves from `place` to every other place, nearest first within each way of going (up, then down),
## each {"to", "name", "dv", "energy", "days", "affordable", "left", "exposed"}. There is no move between
## L2 and FLAT: L2 is already flat space.
static func moves(place: String, energy: float) -> Array:
	var rows: Array = []
	for to in NAMES.keys():
		if to == place or (place == "L2" and to == "FLAT") or (place == "FLAT" and to == "L2"):
			continue
		rows.append(_move(place, to, energy))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_up: bool = radius(a.to) > radius(place)
		var b_up: bool = radius(b.to) > radius(place)
		if a_up != b_up:
			return a_up # the moves that go up come first
		return a.dv < b.dv
	)
	return rows


## One move from `place` to `to`, worked out.
static func _move(place: String, to: String, energy: float) -> Dictionary:
	var r1 := radius(place)
	var r2 := radius(to)
	var a := (r1 + r2) / 2.0
	# Out to flat space is the departure burn only: the ship coasts out and jumps from there.
	var dv := OrbitRules.speed_at(r1, a) - OrbitRules.circular_speed(r1) if to == "FLAT" and r1 < r2 \
		else OrbitRules.transfer_dv(r1, r2)
	var cost := ApproachRules.energy_cost(dv, energy)
	return {
		"to": to,
		"name": ("UP TO " if r2 > r1 else "DOWN TO ") + NAMES[to],
		"dv": dv,
		"energy": cost,
		"days": days_of(OrbitRules.period(a) / 2.0),
		"affordable": energy >= cost,
		"left": maxf(energy - cost, 0.0),
		"exposed": minf(r1, r2) < ApproachRules.PLANET.defender + ApproachRules.PLANET.range \
			and maxf(r1, r2) > ApproachRules.PLANET.defender - ApproachRules.PLANET.range,
	}
