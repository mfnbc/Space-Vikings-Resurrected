extends RefCounted
## A toy economy for one planet and one raider, played in rounds of about six months, so the Viking
## sequence (raid, tribute, land grant, settlement) can be run headless many times over and watched to
## see what emerges. Nothing here is a screen: a round is a plain dictionary in, plain dictionaries
## changed in place, an outcome out. Every number below is a first guess to be tuned by play;
## tests/check_sim_rules.gd holds the arithmetic.

## Credits a city makes in a round.
const CITY_INCOME := 10.0
## The planet's defence cost in a round.
const UPKEEP := 60.0
## How often a round is a bad one, and what a bad year does to income.
const BAD_YEAR_CHANCE := 0.15
const BAD_YEAR_FACTOR := 0.5
## What the planet pays to be left alone, how much land a grant gives, and the most it will give.
const TRIBUTE_ASK := 25.0
const GRANT_STEP := 0.1
const GRANT_CAP := 0.34
## The planet's garrison, and what a raid costs both sides.
const DEFENCE := 800.0
const RAID_LOSS := 200
const RAID_DAMAGE := 0.1
const LOOT_SHARE := 0.3
## Wear on the raider's crew: one round of it each pass, relieved by land held, fatal at the limit.
const WEAR_PER_ROUND := 1.0
const WEAR_RELIEF := 8.0
const WEAR_LIMIT := 10.0
const WEAR_TROOP_LOSS := 100

## The most damage a raid can do to a city before it stops mattering.
const DAMAGE_CAP := 0.9

## What a raider does, as numbers only: it raids while its wear is below this and prospects otherwise.
## So 0.0 never raids (wear starts at 0), 99.0 always raids (wear stops at WEAR_LIMIT, far below it),
## and a figure between the two raids only while the crew is still fresh.
const RAIDER_POLICIES := {
	"prospector": {"raid_below_wear": 0.0},
	"raider": {"raid_below_wear": 99.0},
	"patient": {"raid_below_wear": 5.0},
}

## What the planet answers a raid with, as numbers only: it grants while the treasury is below one
## figure and pays tribute while it is over another. A figure of 1e9 or -1e9 switches that answer off.
const PLANET_POLICIES := {
	"resister": {"tribute_when_treasury_over": 1e9, "grant_when_treasury_below": -1e9},
	"payer": {"tribute_when_treasury_over": TRIBUTE_ASK, "grant_when_treasury_below": -1e9},
	"granter": {"tribute_when_treasury_over": TRIBUTE_ASK, "grant_when_treasury_below": TRIBUTE_ASK},
}


## A new planet: cities enough to cover the upkeep, a little in the treasury, no land granted yet.
static func new_planet() -> Dictionary:
	return {"cities": 8, "damage": 0.0, "treasury": 100.0, "stake": 0.0}


## A new raider: troops enough to fight a raid or two, no credits, no wear yet.
static func new_raider() -> Dictionary:
	return {"troops": 1000, "credits": 0.0, "wear": 0.0}


## What the planet's cities make in one round: what is left of them after damage, times a bad year if
## there is one.
static func income(planet: Dictionary, bad_year: bool) -> float:
	var earned: float = planet.cities * (1.0 - planet.damage) * CITY_INCOME
	return earned * BAD_YEAR_FACTOR if bad_year else earned


## What a raider following `policy` does this round: it raids while its wear is under the policy's
## figure, and prospects once wear has reached it.
static func choose_action(policy: Dictionary, raider: Dictionary) -> String:
	var wear: float = float(raider.wear)
	var below: float = float(policy.raid_below_wear)
	return "RAID" if wear < below else "PROSPECT"


## What the planet answers a raid from `policy`: land while the treasury is short, tribute while it can
## afford the ask, and resistance otherwise.
static func choose_answer(policy: Dictionary, planet: Dictionary) -> String:
	var treasury: float = float(planet.treasury)
	var below: float = float(policy.grant_when_treasury_below)
	var over: float = float(policy.tribute_when_treasury_over)
	if treasury < below:
		return "GRANT"
	if treasury >= over:
		return "TRIBUTE"
	return "RESIST"


## One round of the world, in this order: the year's income and the raider's dividend, the action the
## raider took ("PROSPECT", or "RAID" with the answer "RESIST", "TRIBUTE" or "GRANT"), then wear.
## `planet` and `raider` are changed in place; what came of the round is returned as events.
static func play_round(planet: Dictionary, raider: Dictionary, action: String, answer: String, rng: RandomNumberGenerator) -> Dictionary:
	var bad_year: bool = rng.randf() < BAD_YEAR_CHANCE
	var earned := income(planet, bad_year)
	planet.treasury += earned - UPKEEP
	raider.credits += planet.stake * earned

	var outcome := "prospect"
	if action == "RAID":
		outcome = _raid(planet, raider, answer, earned, rng)

	_wear(raider, planet)
	return {"bad_year": bad_year, "income": earned, "outcome": outcome}


## A raid the planet answers in its own way. Only a resisted raid costs troops; a win damages the
## cities and takes loot out of the treasury.
static func _raid(planet: Dictionary, raider: Dictionary, answer: String, earned: float, rng: RandomNumberGenerator) -> String:
	match answer:
		"TRIBUTE":
			if planet.treasury >= TRIBUTE_ASK:
				planet.treasury -= TRIBUTE_ASK
				raider.credits += TRIBUTE_ASK
				return "tribute"
			return "tribute_unpaid"
		"GRANT":
			planet.stake = minf(planet.stake + GRANT_STEP, GRANT_CAP)
			return "grant"
	var troops := float(raider.troops)
	raider.troops = maxi(0, raider.troops - RAID_LOSS)
	if rng.randf() < troops / (troops + DEFENCE):
		planet.damage = minf(planet.damage + RAID_DAMAGE, DAMAGE_CAP)
		var loot := LOOT_SHARE * earned
		planet.treasury -= loot
		raider.credits += loot
		return "raid_won"
	return "raid_lost"


## One round of wear on the crew, relieved by the land the raider holds; at the limit it costs troops.
static func _wear(raider: Dictionary, planet: Dictionary) -> void:
	raider.wear = maxf(0.0, raider.wear + WEAR_PER_ROUND - WEAR_RELIEF * planet.stake / GRANT_CAP)
	if raider.wear >= WEAR_LIMIT:
		raider.troops = maxi(0, raider.troops - WEAR_TROOP_LOSS)
