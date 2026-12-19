extends RefCounted
## The cost of keeping a garrison: what it takes to pay one soldier in coin out of the province's tax, and
## what it costs to pay him in land. Layer 0 of the economy -- plain numbers, no actors, no screen, no
## autoload; tests/check_fiscal_rules.gd holds the arithmetic. Every number below is a first guess to be
## tuned by play.

## The share of a province's output the centre takes as revenue.
const TAX_RATE := 0.10
## What a province makes in a round, in output units.
const PROVINCE_OUTPUT := 1.0
## The share of the land's output a landed soldier takes from those who work it.
const RENT_SHARE := 0.30
## The support one soldier needs a round, in output units, for the plainest arm.
const SOLDIER_BASE := 0.002
## The soldiers a province must field.
const GARRISON := 30
## The collection cost added by distance 1.
const FRICTION := 0.20
## The collection cost added by liquidity 0.
const ILLIQUID := 0.30
## The chance a landed soldier defects in a round.
const DEFECT_BASE := 0.02
## The rounds of service lost by a defection.
const LOSS_HORIZON := 40.0
## How much a defection costs the more, per unit of distance from the centre.
const DISTANCE_RISK := 5.0
## Collection never takes all of the output: whatever is left over is what the province keeps.
const COLLECTION_CAP := 0.95


## The share of the province's output lost in collecting its tax: the world's base cost, plus distance and
## illiquidity. Capped so that some output always reaches the centre.
static func collection_cost(province: Dictionary, world: Dictionary) -> float:
	return clampf(
		world.base + FRICTION * province.distance + ILLIQUID * (1.0 - province.liquidity),
		0.0, COLLECTION_CAP
	)


## What one soldier needs a round to live on, in output units: the plainest arm times the world's heaviness.
static func soldier_support(world: Dictionary) -> float:
	return SOLDIER_BASE * world.kappa


## The revenue the centre must collect to pay one soldier in coin: his support grossed up for what
## collection loses on the way.
static func coin_cost(province: Dictionary, world: Dictionary) -> float:
	return soldier_support(world) / (1.0 - collection_cost(province, world))


## The cost of paying one soldier in land: the rent he takes from those who work it, grossed up for what a
## defection costs him and for how far away the province is.
static func land_cost(province: Dictionary, world: Dictionary) -> float:
	return (TAX_RATE / RENT_SHARE + DEFECT_BASE * LOSS_HORIZON * (1.0 + DISTANCE_RISK * province.distance)) \
		* soldier_support(world)


## Whether land is the cheaper pay for this province: it depends on how dear collection is and how far the
## province is from the centre.
static func prefers_land(province: Dictionary, world: Dictionary) -> bool:
	return land_cost(province, world) < coin_cost(province, world)


## How the garrison is paid: all in land where that is cheaper, otherwise as much in coin as the tax can
## reach and the rest in land.
static func garrison_split(province: Dictionary, world: Dictionary) -> Dictionary:
	if prefers_land(province, world):
		return {"coin": 0, "land": GARRISON, "prefers_land": true}
	var coin := mini(GARRISON, int(floorf(TAX_RATE * PROVINCE_OUTPUT / coin_cost(province, world))))
	return {"coin": coin, "land": GARRISON - coin, "prefers_land": false}


## A province drawn from the rng: how far it is from the centre and how liquid it is, both 0..1.
static func new_province(rng: RandomNumberGenerator) -> Dictionary:
	return {"distance": rng.randf(), "liquidity": rng.randf()}


## The share of all the garrisons in `provinces` that are paid in land; 0.0 for an empty array.
static func land_share(provinces: Array, world: Dictionary) -> float:
	if provinces.is_empty():
		return 0.0
	var soldiers := 0
	var landed := 0
	for province in provinces:
		var split: Dictionary = garrison_split(province, world)
		soldiers += int(split.coin) + int(split.land)
		landed += int(split.land)
	return float(landed) / float(soldiers)
