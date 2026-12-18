extends RefCounted
## What the orbital map draws: the planet, its air, the orbits and shells around it, flat space, and
## the defender's own size -- a list of markers in planet radii, nothing else. No screen in it; no
## drawing here either. tests/check_map_rules.gd holds the list to the numbers it is built from.

const ApproachRules = preload("res://scripts/rules/approach_rules.gd")

## The planet's radius, in metres (Earth's: a first guess until planets differ).
const PLANET_RADIUS_M := 6.371e6
## A defender's size across, in metres (a first guess).
const DEFENDER_SIZE_M := 1000.0


## What the map draws, from the planet out: each a Dictionary of "kind", "label" and its lengths in
## planet radii ("radius", or "inner"/"outer" for a shell); the last is the defender itself, with its
## true size so the map can say how small it is.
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
			"size_m": DEFENDER_SIZE_M, "size": DEFENDER_SIZE_M / PLANET_RADIUS_M,
		},
	]
