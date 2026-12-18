extends RefCounted
## What the orbital map draws: the planet, its air, the orbits and shells around it, flat space, and
## the defender -- a list of markers in planet radii, nothing else. No screen in it; no drawing here
## either. tests/check_map_rules.gd holds the list to the numbers it is built from.

const ApproachRules = preload("res://scripts/rules/approach_rules.gd")

## How far from the planet the map shows, in planet radii: it holds the planet, the air, geosync and
## the defender's reach band, and not flat space.
const VIEW_RADIUS := 8.0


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
	]
