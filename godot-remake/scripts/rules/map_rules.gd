extends RefCounted
## What the orbital map draws: the planet, its air, the orbits and shells around it, flat space, and
## the defender -- a list of markers in planet radii, nothing else. No screen in it; no drawing here
## either. tests/check_map_rules.gd holds the list to the numbers it is built from.

const ApproachRules = preload("res://scripts/rules/approach_rules.gd")

## How far from the planet the map shows, in planet radii: it holds the planet, the air, geosync and
## the defender's reach band, and not flat space.
const VIEW_RADIUS := 8.0

## Where L1 and L2 sit, in planet radii (a first guess: Earth's).
const HILL_RADIUS := 235.0

## The direction of the sun in the map's plane, in radians, measured as the defender marker's angle is.
const SUN_ANGLE := 2.4

## The fraction of the scope's half-width that VIEW_RADIUS takes.
const NEAR_SHARE := 0.7


## The fraction (0 to 1) of the scope's half-width at which a distance r (planet radii) is drawn:
## linear inside VIEW_RADIUS, then logarithmic from NEAR_SHARE at VIEW_RADIUS to 1.0 at HILL_RADIUS.
static func radial(r: float) -> float:
	if r <= VIEW_RADIUS:
		return r / VIEW_RADIUS * NEAR_SHARE
	var t := log(r / VIEW_RADIUS) / log(HILL_RADIUS / VIEW_RADIUS)
	return NEAR_SHARE + (1.0 - NEAR_SHARE) * minf(t, 1.0)


## What the map draws, from the planet out: each a Dictionary of "kind", "label" and its lengths in
## planet radii ("radius", or "inner"/"outer" for a shell); the last is the defender itself.
static func markers(planet: Dictionary = ApproachRules.PLANET) -> Array:
	return [
		{"kind": "planet", "label": "PLANET", "radius": 1.0},
		{"kind": "air", "label": "AIR", "radius": 1.0 + planet.atmosphere},
		{"kind": "orbit", "label": "GEOSYNC", "radius": ApproachRules.geosync_radius(planet.spin)},
		{"kind": "orbit", "label": "DEFENDER", "radius": planet.defender},
		{
			"kind": "shell", "label": "REACH",
			"inner": planet.defender - planet.range,
			"outer": planet.defender + planet.range,
		},
		{"kind": "flat", "label": "FLAT SPACE", "radius": ApproachRules.FLAT_RADIUS},
		{
			"kind": "defender", "label": "DEFENDER", "radius": planet.defender, "angle": 0.0,
		},
		{"kind": "lagrange", "label": "L2", "radius": HILL_RADIUS, "angle": SUN_ANGLE + PI},
		{"kind": "sun", "label": "SUN", "radius": HILL_RADIUS, "angle": SUN_ANGLE},
		{"kind": "far", "label": "L3", "radius": HILL_RADIUS, "angle": SUN_ANGLE},
		{"kind": "far", "label": "L4", "radius": HILL_RADIUS, "angle": SUN_ANGLE - PI / 3.0},
		{"kind": "far", "label": "L5", "radius": HILL_RADIUS, "angle": SUN_ANGLE + PI / 3.0},
		{"kind": "scale_ring", "label": "20", "radius": 20.0},
		{"kind": "scale_ring", "label": "50", "radius": 50.0},
		{"kind": "scale_ring", "label": "100", "radius": 100.0},
	]


## The sun's direction in the world, the same sun the map shows: a unit vector in the map's plane.
static func sun_vector() -> Vector3:
	return Vector3(cos(SUN_ANGLE), 0.0, -sin(SUN_ANGLE))
