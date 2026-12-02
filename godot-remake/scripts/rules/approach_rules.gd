extends RefCounted
## The arrival at a star and the hyperbolic pass: what replaces the jump's random landing. Not the
## original's (it put the ship anywhere at least 7000 off): this is the new game's, and nothing here
## is held to a recording; tests/check_approach_rules.gd holds it to the textbook answers and to
## scripts/rules/orbit_rules.gd, whose units it is in (length in planet radii, speed in the surface
## orbit's speed, time in the surface orbit's period over TAU). No screen in it.
##
## The one rule: the hyperdrive will not come out where the planet's gravity bends space too much
## (as in Robotech's fold, it wants somewhere flat), so the ship arrives at FLAT_RADIUS, a long
## way out, going at the arrival speed on whatever track the jump left it. The track is a pass:
## a hyperbola, its closest point and the time it spends low down both set by where it aims.
##
## The player picks the pass. The track the jump left is free; any other aim costs a burn made at
## the edge, the cost of nudging the aim (the further it is moved, the more it costs, the same
## nudge made late costs far more, and this is made as early as it can be). A pass reads out what
## it costs in energy, how long it keeps the ship near enough to act on the planet, and whether it
## goes through the defender's shell. What the planet makes of it follows from the table below.

const OrbitRules = preload("res://scripts/rules/orbit_rules.gd")

enum Menace { DISTANT, CLOSE, LOW }
enum Reaction { INVITE, TRIBUTE, SHUT }

## Planet radii from the planet's middle, where space is flat enough to come out of hyperspace.
const FLAT_RADIUS := 25.0
## The most any ship accelerates, in the planet's surface gravity (the crew's: a ship goes above it
## only at a cost, which is not built yet).
const G_CAP := 1.0
## The range of aims the jump leaves the ship on (impact parameter, planet radii; at the speed it
## arrives at the aim is nearly the closest pass): from well inside the defender's orbit to well outside it.
const ARRIVAL_AIM := Vector2(2.0, 12.0)
## The ship, for the rocket equation: its mass without energy, and its exhaust speed (a torch: forty
## surface-orbit speeds, so that braking from the jump's speed costs a quarter of a full tank). Energy
## is the propellant (one point is one unit of mass), so the more there is in the ship the dearer a burn is.
const SHIP := {"dry": 100.0, "ve": 40.0}
## A planet as the passes see it: the air, the defender's orbit and weapon range, the height
## the ship can act on the surface from, the day. (The same for every planet until they differ.)
const PLANET := {"atmosphere": 0.02, "defender": 4.5, "range": 1.2, "reach": 0.15, "spin": 107.0}
## A surface orbit takes ninety minutes: what a unit of time is in minutes.
const MINUTES := 90.0 / TAU
## The most energy the ship holds (the report's 100%).
const ENERGY_FULL := 62.0
## Credits a planet pays for each of its population, for each level of fright.
const TRIBUTE_RATE := 10.0
## Energy a planet pays in with the tribute, from the stock at its outpost.
const RESUPPLY := 20.0
## The ship's own burn to dock with an outpost's tender: a trim only. The tender comes out to the ship
## and does the matching (it is light and the ship is massive, so the lighter craft does the work, and
## its cost is the planet's, not ours). A generic figure until outposts are placed.
const OUTPOST_DV := 0.15

## What each planet does, by how much the pass frightens it (rows: distant, close, low) and by
## how strong it is (columns: weak, middling, strong).
const REACTIONS := [
	[Reaction.INVITE, Reaction.INVITE, Reaction.INVITE],
	[Reaction.TRIBUTE, Reaction.INVITE, Reaction.SHUT],
	[Reaction.TRIBUTE, Reaction.TRIBUTE, Reaction.SHUT],
]


# --- the arrival -------------------------------------------------------------------------


## Space is flat enough to come out of hyperspace, or to go into it, at this radius.
static func flat_enough(r: float, planet: Dictionary = PLANET) -> bool:
	return r >= planet.get("flat", FLAT_RADIUS)


## How far the planet's middle is from the line the ship would fly if there were no gravity.
static func impact_parameter(rp: float, v_inf: float) -> float:
	return sqrt(rp * rp + 2.0 * rp / (v_inf * v_inf))


## The closest pass of a ship that aims `b` off and arrives at v_inf.
static func pass_radius(b: float, v_inf: float) -> float:
	var k := 1.0 / (v_inf * v_inf)
	return -k + sqrt(k * k + b * b)


## The radius of a circular orbit that goes round in the planet's day: the one that stays over the same
## ground, where the support is steadiest for a patch the ship means to take.
static func geosync_radius(spin: float) -> float:
	return pow(spin / TAU, 2.0 / 3.0)


## The speed the jump leaves the ship going at, far from the planet: the speed from which braking at the cap
## the whole way in, from the edge of flat space, ends going round at geosynchronous height (the thrust
## against gravity, the ship coming to the speed of that circle). It leaves a ship that could just
## manage it, with no spare, so every other arrival is a departure from this one. (Taken as a straight
## fall: the steering that would turn it into the circle is not counted.)
static func base_speed(planet: Dictionary = PLANET) -> float:
	var station := geosync_radius(planet.spin)
	var at_station := OrbitRules.circular_speed(station)
	var edge_squared := at_station * at_station + 2.0 * ((FLAT_RADIUS - station) * G_CAP - (1.0 / station - 1.0 / FLAT_RADIUS))
	return sqrt(edge_squared - 2.0 / FLAT_RADIUS)


## What the jump leaves the ship on: the arrival speed and where it aims. `rnd` is RND(1).
static func arrival(rnd: Callable, planet: Dictionary = PLANET) -> Dictionary:
	return {"v_inf": base_speed(planet), "b": lerpf(ARRIVAL_AIM.x, ARRIVAL_AIM.y, rnd.call())}


## The burn at the edge that moves the aim from b_from to b_to: an angular momentum of the
## distance out times the nudge, over the speed.
static func midcourse_dv(b_from: float, b_to: float, v_inf: float) -> float:
	return absf(b_to - b_from) * v_inf / FLAT_RADIUS


## Energy a burn of dv uses in a ship holding `energy`.
static func energy_cost(dv: float, energy: float) -> float:
	return OrbitRules.propellant_for(dv, SHIP.dry + energy, SHIP.ve)


# --- the passes --------------------------------------------------------------------------


## How much a pass at rp frightens a planet: whether it is out of the defender's reach, in it, or
## low enough to act on the surface from.
static func menace(rp: float, planet: Dictionary = PLANET) -> int:
	if rp > planet.defender + planet.range:
		return Menace.DISTANT
	if rp > 1.0 + planet.reach:
		return Menace.CLOSE
	return Menace.LOW


## The choices at the edge, from the one furthest out to the lowest, each worked out. A card:
## {"name", "rp", "b", "free" (the track the jump left), "dv", "energy" (the burn's cost), "affordable"
## (it leaves the ship at least a point of energy: none is a lost ship), "window" (the time the
## pass can act on the surface, in the units of time), "exposure" (the time it is inside the
## defender's shell), "turn" (how far it bends the path), "menace"}.
static func cards(arriving: Dictionary, energy: float, planet: Dictionary = PLANET) -> Array:
	var rows: Array = []
	var v: float = arriving.v_inf
	var came := pass_radius(arriving.b, v)
	var wanted := [
		["STAND-OFF", planet.defender + planet.range + 2.0],
		["PAST THE DEFENDER", planet.defender],
		["LOW PASS", 1.0 + planet.reach * 0.7],
		["SKIM", 1.0 + planet.atmosphere * 1.5],
	]
	var free_name := "AS WE CAME"
	rows.append(_card(free_name, came, arriving, energy, planet, true))
	for entry in wanted:
		if absf(entry[1] - came) / came > 0.05: # the free track is that one already
			rows.append(_card(entry[0], entry[1], arriving, energy, planet, false))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.rp > b.rp)
	return rows


static func _card(card_name: String, rp: float, arriving: Dictionary, energy: float, planet: Dictionary, free: bool) -> Dictionary:
	var v: float = arriving.v_inf
	var b := impact_parameter(rp, v)
	var dv := 0.0 if free else midcourse_dv(arriving.b, b, v)
	var cost := energy_cost(dv, energy)
	return {
		"name": card_name, "rp": rp, "b": b, "free": free, "dv": dv, "energy": cost,
		"affordable": energy - cost >= 1.0,
		"window": OrbitRules.time_within(1.0 + planet.reach, rp, v),
		"exposure": OrbitRules.time_within(planet.defender + planet.range, rp, v),
		"turn": OrbitRules.flyby_turn(rp, v),
		"menace": menace(rp, planet),
	}


## A span of time in the units of time, in the words the console puts it in.
static func span_text(units: float) -> String:
	var minutes := units * MINUTES
	if minutes < 0.5:
		return "NONE"
	if minutes < 120.0:
		return "%dM" % roundi(minutes)
	return "%.1fH" % (minutes / 60.0)


# --- the track, for the plan ---------------------------------------------------------------


## The true anomaly the path is at when it crosses the flat radius coming in (its negative going out).
static func entry_anomaly(rp: float, v_inf: float) -> float:
	var e := 1.0 + rp * v_inf * v_inf
	var p := rp * (1.0 + e)
	return acos(clampf((p / FLAT_RADIUS - 1.0) / e, -1.0, 1.0))


## The whole pass as points of (radius, true anomaly), from the flat radius in to the flat radius out.
static func track(rp: float, v_inf: float, steps: int) -> PackedVector2Array:
	var e := 1.0 + rp * v_inf * v_inf
	var p := rp * (1.0 + e)
	var reach := entry_anomaly(rp, v_inf)
	var points := PackedVector2Array()
	for k in steps + 1:
		var nu := lerpf(-reach, reach, float(k) / steps)
		points.append(Vector2(p / (1.0 + e * cos(nu)), nu))
	return points


## How long the ship takes from the flat radius to the closest pass.
static func time_to_flat(rp: float, v_inf: float) -> float:
	return OrbitRules.time_within(FLAT_RADIUS, rp, v_inf) / 2.0


## Where the ship is, as (radius, true anomaly), at `u` from -1 (at the flat radius coming in) to
## 1 (going out), 0 the closest pass. The film runs slow near the planet: its time is u cubed.
static func state_at(rp: float, v_inf: float, u: float) -> Vector2:
	var e := 1.0 + rp * v_inf * v_inf
	var mean := pow(absf(u), 3.0) * time_to_flat(rp, v_inf) * v_inf * v_inf * v_inf
	var h := asinh(mean / e) if mean > 0.0 else 0.0
	for i in 40: # Kepler's equation for the hyperbola, by Newton
		var f := e * sinh(h) - h - mean
		var step := f / (e * cosh(h) - 1.0)
		h -= step
		if absf(step) < 1e-13:
			break
	var r := (e * cosh(h) - 1.0) / (v_inf * v_inf)
	var nu := 2.0 * atan(sqrt((e + 1.0) / (e - 1.0)) * tanh(h / 2.0))
	return Vector2(r, nu if u >= 0.0 else -nu)


# --- what the planet does --------------------------------------------------------------------


## 0 weak, 1 middling, 2 strong: from the defender's tier, 0 to 4.
static func strength(tier: int) -> int:
	if tier <= 1:
		return 0
	return 1 if tier <= 3 else 2


## What the planet does of a pass. One that has surrendered is glad of the company; one with no
## people has nothing to pay with and shuts itself up instead.
static func reaction(pass_menace: int, tier: int, population: int, surrendered: bool) -> int:
	if surrendered:
		return Reaction.INVITE
	var answer: int = REACTIONS[pass_menace][strength(tier)]
	if answer == Reaction.TRIBUTE and population <= 0:
		return Reaction.SHUT
	return answer


## The credits a planet pays to be left alone.
static func tribute(pass_menace: int, population: int) -> float:
	return float(population) * TRIBUTE_RATE * float(pass_menace)


## Energy for the ship's trim to dock with the outpost's tender, which does the matching.
static func outpost_cost(energy: float) -> float:
	return energy_cost(OUTPOST_DV, energy)


## What accepting a tribute comes to. The ship does not land: it goes to the planet's outpost out of the
## well, as a gesture of good will, and takes what is paid there. {"reachable" (it has the energy to get
## there and still hold a point), "drain" (energy spent getting there), "credits", "supplies" (energy
## paid in, up to what the ship holds)}; a tribute that cannot be reached is paid nothing.
static func tribute_terms(pass_menace: int, population: int, energy: float) -> Dictionary:
	var drain := outpost_cost(energy)
	var reachable := energy - drain >= 1.0
	var supplies := clampf(ENERGY_FULL - (energy - drain), 0.0, RESUPPLY)
	return {
		"reachable": reachable, "drain": drain,
		"credits": tribute(pass_menace, population) if reachable else 0.0,
		"supplies": supplies if reachable else 0.0,
	}
