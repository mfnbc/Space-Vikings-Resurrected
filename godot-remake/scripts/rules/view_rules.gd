extends RefCounted
## How big the defender is on screen and how the bracket finds it. The planet is
## 780 orbit units in radius and 6371 km, so one orbit unit is 6371/780 km. The
## defender is about 1 km long, so its model is about 0.1224 orbit units. Seen
## from 4.5 planet radii it is under a pixel, so the bracket carries it: a
## fixed-size bracket that grows to enclose the hull when the hull is bigger.
## No screen, no randomness; tests/check_view_rules.gd holds the arithmetic.

const PLANET_RADIUS_UNITS := 780.0
const PLANET_RADIUS_KM := 6371.0
const DEFENDER_LENGTH_KM := 1.0 ## a first guess
const BRACKET_MIN_HALF := 22.0
const BRACKET_MARGIN := 8.0


## Kilometres per orbit unit.
static func km_per_unit() -> float:
	return PLANET_RADIUS_KM / PLANET_RADIUS_UNITS


## The scale that makes a model of `model_length` DEFENDER_LENGTH_KM long, in orbit units.
static func defender_scale(model_length: float) -> float:
	return DEFENDER_LENGTH_KM / km_per_unit() / model_length


## The range readout: planet radii and kilometres.
static func range_text(range_units: float) -> String:
	return "%.2f R  %d KM" % [range_units / PLANET_RADIUS_UNITS, roundi(range_units * km_per_unit())]


## The half-size of the bracket: never smaller than BRACKET_MIN_HALF, grows to enclose the hull.
static func bracket_half(hull_px: float) -> float:
	return maxf(BRACKET_MIN_HALF, hull_px / 2.0 + BRACKET_MARGIN)


## The apparent length in pixels of an object of that length at that range, for a camera of that
## vertical field of view. Zero when the range is not above zero.
static func hull_px(length_units: float, range_units: float, fov_degrees: float, screen_height: float) -> float:
	if range_units <= 0.0:
		return 0.0
	return length_units / range_units * screen_height / (2.0 * tan(deg_to_rad(fov_degrees) / 2.0))