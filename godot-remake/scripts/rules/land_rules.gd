extends RefCounted
## The land of a planet: a few districts, alike when whole, the first the most open to raiders. A raid lands in one of them, and each
## regrows alone. Money is in seasons of the whole planet, so the districts add up to what it makes. Plain numbers, no actors,
## no randomness, no autoload; tests/check_districts.gd holds the arithmetic.

const BandRules = preload("res://scripts/rules/band_rules.gd")

const DISTRICTS := 4  ## as many as a court has seats, whose holders hold them


## What each makes on a planet nobody has raided.
static func whole() -> PackedFloat64Array:
	var makes := PackedFloat64Array()
	makes.resize(DISTRICTS)
	makes.fill(1.0 / DISTRICTS)
	return makes


## A season's regrowth: a part of what is missing.
static func regrow(makes: PackedFloat64Array) -> void:
	for district in DISTRICTS:
		makes[district] += BandRules.RECOVERY * (1.0 / DISTRICTS - makes[district])


## Where a raid lands: where there is most to take, and of like districts in the more open.
static func landing(makes: PackedFloat64Array) -> int:
	var best := 0
	for district in DISTRICTS:
		if makes[district] > makes[best]:
			best = district
	return best


## What a raid takes that is for `wants`: it is in one place, and takes no more than there is.
static func haul(makes: PackedFloat64Array, wants: float) -> float:
	return minf(wants, makes[landing(makes)])
