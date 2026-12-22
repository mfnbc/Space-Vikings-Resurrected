extends RefCounted
## A region of provinces and raider bands beyond the sponsor's reach, played round by round: bands raid or settle
## as paid protectors, governors hire them, cut their fees or dismiss them, each on what he has seen and expects.
## It tries out what band_rules.gd works out for a balance. A region is a plain Dictionary that play_round changes in
## place; all chance comes from the RandomNumberGenerator passed in, so a seed gives one history. Money is a share of
## one province's full output per round. tests/check_region_rules.gd holds it, tests/region_run.gd shows what emerges.
## Every constant and dial below is a first guess to be tuned by play.
##
## A province is {output, protector (band index or -1), fee, raid_rate (running average of raids suffered a round)}.
## A band is {home (province index or -1), income (running average of its earnings a round)}.

const BandRules = preload("res://scripts/rules/band_rules.gd")
const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")

const NOBODY := -1
## Any distance at which the sponsor's help comes too late: past that point the band rules do not change with it.
const BEYOND_LY := 5.0
## The weight of the latest round in a running average: about ten rounds are remembered.
const MEMORY := 0.1
## The chance that a band, or a governor, reconsiders in a round: about once in ten rounds, not all together.
const RECONSIDER := 0.1

## foresight: 0 counts only the raid losses averted a round, 1 also the output kept by not being worn down.
## own_threat: how far a governor counts his own protector as a raider if dismissed, 0 to 1.
## share: how much of the most a governor would pay the band gets, 0 to 1.
const DIALS := {"foresight": 0.0, "own_threat": 1.0, "share": 0.5}


## Provinces at full output, nobody settled; nobody has yet suffered or earned anything.
static func new_region(province_count: int, band_count: int) -> Dictionary:
	var provinces: Array[Dictionary] = []
	for i in province_count:
		provinces.append({"output": 1.0, "protector": NOBODY, "fee": 0.0, "raid_rate": 0.0})
	var bands: Array[Dictionary] = []
	for i in band_count:
		bands.append({"home": NOBODY, "income": 0.0})
	return {"provinces": provinces, "bands": bands}


## Plays one round and returns what happened in it: raids suffered, what all bands earned together, hires,
## protectors dismissed and protectors who left.
static func play_round(region: Dictionary, dials: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var events := {"raids": 0, "earned": 0.0, "hired": 0, "dismissed": 0, "left": 0}
	var suffered: Array[int] = []
	suffered.resize(region.provinces.size())
	# The roaming bands raid in a random order, or the first in the list would always have the best target.
	for i in _shuffled(region.bands.size(), rng):
		var band: Dictionary = region.bands[i]
		var earned: float = region.provinces[band.home].fee if band.home != NOBODY else _raid(region, suffered, rng)
		events.earned += earned
		band.income = lerpf(band.income, earned, MEMORY)
	for i: int in region.provinces.size():
		var province: Dictionary = region.provinces[i]
		province.output += (1.0 - province.output) * BandRules.RECOVERY
		province.raid_rate = lerpf(province.raid_rate, suffered[i], MEMORY)
		events.raids += suffered[i]
	for i in _shuffled(region.bands.size(), rng):
		if rng.randf() < RECONSIDER:
			_band_reconsiders(region, i, dials, events, rng)
	for i in _shuffled(region.provinces.size(), rng):
		if rng.randf() < RECONSIDER:
			_governor_reconsiders(region, i, dials, events)
	return events


## The most a governor would pay a round to be spared raids at this rate. The lasting part is how far below full the
## output would stand; like the losses, a protector averts only PROTECTION of it.
static func most_worth_paying(raid_rate: float, dials: Dictionary) -> float:
	var lasting := GovernanceRules.PROTECTION * (1.0 - BandRules.output_under(raid_rate))
	return BandRules.protection_fee(raid_rate, BEYOND_LY) + dials.foresight * lasting


## What an unguarded province offers a band. Its governor goes by the raids he has suffered himself.
static func offer(province: Dictionary, dials: Dictionary) -> float:
	return dials.share * most_worth_paying(province.raid_rate, dials)


## The raids a guarded province could expect without its protector: the bands now roaming, and its own protector as
## far as own_threat counts him, spread over the unguarded provinces and this one. The governor counts bands here
## because his own raid_rate says nothing: it is low because he is guarded.
static func threat_if_dismissed(region: Dictionary, own_threat: float) -> float:
	return (roaming_count(region) + own_threat) / (unguarded_count(region) + 1.0)


static func roaming_count(region: Dictionary) -> int:
	return region.bands.reduce(func(n: int, band: Dictionary) -> int: return n + int(band.home == NOBODY), 0)


static func unguarded_count(region: Dictionary) -> int:
	return region.provinces.reduce(
		func(n: int, province: Dictionary) -> int: return n + int(province.protector == NOBODY), 0
	)


## Makes a band the protector of a province for a fee.
static func settle(region: Dictionary, band_index: int, province_index: int, fee: float) -> void:
	region.bands[band_index].home = province_index
	region.provinces[province_index].protector = band_index
	region.provinces[province_index].fee = fee


## Ends a province's protection; the band roams again.
static func unsettle(region: Dictionary, province_index: int) -> void:
	var province: Dictionary = region.provinces[province_index]
	region.bands[province.protector].home = NOBODY
	province.protector = NOBODY
	province.fee = 0.0


## One raid by a roaming band; returns what the band earns by it.
static func _raid(region: Dictionary, suffered: Array[int], rng: RandomNumberGenerator) -> float:
	var target := _richest(region, rng)
	if target == NOBODY:
		return 0.0
	var province: Dictionary = region.provinces[target]
	if province.protector != NOBODY and rng.randf() < GovernanceRules.PROTECTION:
		return -BandRules.BEATEN_COST - BandRules.hop_cost()
	var taken: float = province.output * GovernanceRules.RAID_LOSS
	province.output -= taken
	suffered[target] += 1
	return taken * BandRules.LOOT_KEPT - BandRules.hop_cost()


## The unguarded province with the best output, or the best guarded one if none is unguarded. Looking in a random
## order breaks ties by chance.
static func _richest(region: Dictionary, rng: RandomNumberGenerator) -> int:
	var any_unguarded := unguarded_count(region) > 0
	var best := NOBODY
	for i in _shuffled(region.provinces.size(), rng):
		var province: Dictionary = region.provinces[i]
		if any_unguarded and province.protector != NOBODY:
			continue
		if best == NOBODY or province.output > region.provinces[best].output:
			best = i
	return best


## A roaming band takes the best open offer if it beats what it has been earning. A protector leaves if the balance
## income at the pressure he would then roam in, his old province included, beats his fee.
static func _band_reconsiders(
	region: Dictionary, index: int, dials: Dictionary, events: Dictionary, rng: RandomNumberGenerator
) -> void:
	var band: Dictionary = region.bands[index]
	if band.home != NOBODY:
		var pressure := threat_if_dismissed(region, 1.0)
		if BandRules.raid_income(pressure, BEYOND_LY) > region.provinces[band.home].fee:
			unsettle(region, band.home)
			events.left += 1
		return
	var best := NOBODY
	var best_offer: float = band.income
	for i in _shuffled(region.provinces.size(), rng):
		var province: Dictionary = region.provinces[i]
		var offered := offer(province, dials)
		if province.protector == NOBODY and offered > best_offer:
			best = i
			best_offer = offered
	if best != NOBODY and best_offer > 0.0:
		settle(region, index, best, best_offer)
		events.hired += 1


## A governor who pays more than his protector is now worth to him cuts the fee to what he would offer afresh, and
## dismisses the protector if that is nothing. He never raises a fee, nor cuts one that is still worth paying.
static func _governor_reconsiders(region: Dictionary, index: int, dials: Dictionary, events: Dictionary) -> void:
	var province: Dictionary = region.provinces[index]
	if province.protector == NOBODY:
		return
	var most := most_worth_paying(threat_if_dismissed(region, dials.own_threat), dials)
	if most <= 0.0:
		unsettle(region, index)
		events.dismissed += 1
	elif province.fee > most:
		province.fee = dials.share * most


## The numbers 0 to count - 1 in a random order.
static func _shuffled(count: int, rng: RandomNumberGenerator) -> Array[int]:
	var order: Array[int] = []
	order.assign(range(count))
	for i in range(count - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var kept := order[i]
		order[i] = order[other]
		order[other] = kept
	return order
