extends RefCounted
## When a raider band does better by settling as a province's paid protector than by going on raiding. A raid wears a
## province down and it recovers slowly, so everything turns on pressure: the raids an unguarded province takes in a
## round. Each roaming band makes one raid a round. Pressure lowers what a raid brings and raises what a governor
## pays to be spared, so bands settle until neither trade is better. Plain numbers, no actors, no randomness, no
## autoload; distances are light-years from the provinces to their sponsor, money is a share of one province's full
## output per round. tests/check_band_rules.gd holds the arithmetic. Every constant below is a first guess to be
## tuned by play.

const NewsRules = preload("res://scripts/rules/news_rules.gd")
const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")

## The share of what a raid takes that the band carries off; the rest is destroyed.
const LOOT_KEPT := 0.5
## The share of a province's missing output that grows back in a round.
const RECOVERY := 0.05
## The length of a jump from one target to the next.
const HOP_LY := 1.7
## The chance a raid is beaten where the sponsor's help is in time.
const BEATEN := 0.6
## What a beaten raid costs the band.
const BEATEN_COST := 0.3

## The pressures between which settling_pressure looks, and how often it halves the gap.
const LEAST_PRESSURE := 0.01
const MOST_PRESSURE := 5.0
const HALVINGS := 60


## The output an unguarded province has recovered to when a raid comes, once the rounds have settled. It solves
## y = 1 - (1 - keep * y) * q: a raid leaves keep of y, and q of what is then missing is still missing at the next.
static func output_under(pressure: float, recovery: float = RECOVERY) -> float:
	if pressure <= 0.0:
		return 1.0
	var q := pow(1.0 - recovery, 1.0 / pressure)
	var keep := 1.0 - GovernanceRules.RAID_LOSS
	return (1.0 - q) / (1.0 - keep * q)


## What the jump to the next target costs.
static func hop_cost() -> float:
	return NewsRules.courier_energy(HOP_LY) * NewsRules.ENERGY_PRICE


## What a roaming band earns a round. Where the sponsor's help is in time, a beaten raid brings no loot and costs
## the band besides.
static func raid_income(
	pressure: float, ly: float, recovery: float = RECOVERY, loot_kept: float = LOOT_KEPT
) -> float:
	var loot := loot_kept * GovernanceRules.RAID_LOSS * output_under(pressure, recovery)
	if GovernanceRules.help_in_time(ly):
		return (1.0 - BEATEN) * loot - BEATEN * BEATEN_COST - hop_cost()
	return loot - hop_cost()


## The most a governor would pay a resident band a round: the raid losses it averts at this pressure, or nothing
## where his sponsor's help is in time and he already has that protection.
static func protection_fee(pressure: float, ly: float, recovery: float = RECOVERY) -> float:
	if GovernanceRules.help_in_time(ly):
		return 0.0
	return pressure * GovernanceRules.RAID_LOSS * GovernanceRules.PROTECTION * output_under(pressure, recovery)


## What the band does best: "settle" for the fee, "raid", or "leave" when neither pays.
static func choice(
	pressure: float, ly: float, recovery: float = RECOVERY, loot_kept: float = LOOT_KEPT
) -> String:
	var fee := protection_fee(pressure, ly, recovery)
	var income := raid_income(pressure, ly, recovery, loot_kept)
	if fee > 0.0 and fee >= income:
		return "settle"
	if income > 0.0 and income > fee:
		return "raid"
	return "leave"


## The pressure at which the fee equals the raid income: below it a band raids, above it a band settles. 0 where
## settling is never the choice. The fee rises with pressure and the income falls, so there is one such point.
static func settling_pressure(ly: float, recovery: float = RECOVERY, loot_kept: float = LOOT_KEPT) -> float:
	if choice(MOST_PRESSURE, ly, recovery, loot_kept) != "settle":
		return 0.0
	var low := LEAST_PRESSURE
	var high := MOST_PRESSURE
	for i in HALVINGS:
		var middle := (low + high) / 2.0
		if choice(middle, ly, recovery, loot_kept) == "settle":
			high = middle
		else:
			low = middle
	return high


## The pressure on the unguarded provinces when a share of all provinces is settled: a guarded province is left
## alone, so the bands still roaming crowd onto the rest. bands is per province in the region. With every province
## guarded there is nothing left to press on, and the answer is 0.
static func roaming_pressure(bands: float, settled: float) -> float:
	if settled >= 1.0:
		return 0.0
	return maxf(bands - settled, 0.0) / (1.0 - settled)


## The share of provinces with a resident protector when no band gains by switching. It solves
## roaming_pressure(bands, share) = settling_pressure.
static func settled_share(
	bands: float, ly: float, recovery: float = RECOVERY, loot_kept: float = LOOT_KEPT
) -> float:
	var balance := settling_pressure(ly, recovery, loot_kept)
	# At a balance of 1 or more this 0 is right only while bands < balance. From there up every province should be
	# settled, as each band that settles then raises the pressure on the rest instead of easing it.
	if balance <= 0.0 or balance >= 1.0:
		return 0.0
	return clampf((bands - balance) / (1.0 - balance), 0.0, 1.0)
