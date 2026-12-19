extends RefCounted
## A second toy economy for bot play: a REALM (a government, its owners and a huge planet) against one
## settler BAND. One round is one turn of the world: the realm taxes the planet and pays for its army, an
## outside raid may fall, and the band -- unsettled or settled -- acts. Everything is measured in
## planet-output units: the planet makes OUTPUT 1.0 a round, so a raid or a tribute is a small fraction of
## it. Nothing here is a screen: a round is plain dictionaries in, changed in place, an outcome out. Every
## number below is a first guess to be tuned by play; tests/check_realm_rules.gd holds the arithmetic and
## tests/realm_run.gd plays many rounds headless.

## The share of output the government takes as revenue, its own defence strength, and what that army
## costs in a round.
const TAX_RATE := 0.10
const ARMY := 0.4
const ARMY_COST := 0.06

## An outside raid -- not the band: how often one comes, how big it is, and what it does to output for
## each unit of threat the defence does not cover.
const THREAT_CHANCE := 0.5
const THREAT_MIN := 0.2
const THREAT_MAX := 0.8
const DAMAGE_RATE := 0.05

## What a raid takes, what the realm pays to be left alone and for service, what selling fetches, and
## what a raid does to output even when it wins.
const LOOT := 0.03
const TRIBUTE := 0.02
const PAY := 0.03
const SELL_INCOME := 0.02
const RAID_OUTPUT_DAMAGE := 0.01

## What a grant gives the band, and the most it will ever be given.
const GRANT_TITLE := 0.02
const GRANT_SEATS := 2
const TITLE_CAP := 0.34
const SEATS_CAP := 33

## The band's force where it starts, how fast a settled band grows (with its title), and the most it
## grows to; what it loses of its force in a fight it may still win.
const FORCE_START := 0.3
const FORCE_GROWTH := 0.5
const FORCE_CAP := 2.0
const LOSS_SHARE := 0.3

## What unpaid service does to the band's loyalty, and what paying does.
const ARREARS_LOYALTY_LOSS := 0.2
const PAID_LOYALTY_GAIN := 0.1

## Output never falls below this, however much threat comes.
const OUTPUT_FLOOR := 0.1

## What a band does by policy, as numbers only: it turns while its loyalty is under `turn_below_loyalty`
## or its force is over `turn_force_ratio` times the realm's army; a band that sells in arrears sells
## rather than serves while the realm owes it. A figure of 1e9 switches that turn off, and 0.0 never
## turns on loyalty alone (loyalty exactly 0 does not trigger it).
const BAND_POLICIES := {
	"loyal": {"turn_below_loyalty": 0.0, "turn_force_ratio": 1e9, "sell_in_arrears": false},
	"mercenary": {"turn_below_loyalty": 0.3, "turn_force_ratio": 1e9, "sell_in_arrears": true},
	"ambitious": {"turn_below_loyalty": 0.0, "turn_force_ratio": 1.5, "sell_in_arrears": false},
}

## What the realm answers a band by policy: `first` while the band is unsettled, `settled` once it holds
## land.
const GOV_POLICIES := {
	"resister": {"first": "RESIST", "settled": "HOLD"},
	"payer": {"first": "TRIBUTE", "settled": "HOLD"},
	"granter": {"first": "GRANT", "settled": "HOLD"},
	"generous": {"first": "GRANT", "settled": "GRANT"},
}


## A new realm: its planet making output, a little in the treasury, no owners seated yet.
static func new_realm() -> Dictionary:
	return {"output": 1.0, "treasury": 0.1, "title": 0.0, "seats": 0, "arrears": 0.0, "ruled_by_band": false}


## A new settler band: a force, no land held yet, loyal, and nothing in credits.
static func new_band() -> Dictionary:
	return {"force": FORCE_START, "settled": false, "loyalty": 1.0, "credits": 0.0}


## What a band following `policy` does this round: it raids while it holds no land; once settled it turns
## against the realm while its loyalty is under the policy's figure or its force is over the ratio's share
## of the army, sells rather than serves if the policy says so and the realm owes it, and serves otherwise.
static func choose_action(policy: Dictionary, realm: Dictionary, band: Dictionary) -> String:
	if not band.settled:
		return "RAID"
	var loyalty := float(band.loyalty)
	var below := float(policy.turn_below_loyalty)
	var ratio := float(policy.turn_force_ratio)
	if loyalty < below or float(band.force) > ratio * ARMY:
		return "TURN"
	if bool(policy.sell_in_arrears) and float(realm.arrears) > 0.0:
		return "SELL"
	return "SERVE"


## What the realm answers a band following `policy`: its first answer while the band is unsettled, its
## settled one once the band holds land.
static func choose_answer(policy: Dictionary, band: Dictionary) -> String:
	return policy.first if not band.settled else policy.settled


## One round of the world, in this order: revenue, an outside threat, what the band does (by whether it
## is settled), then growth. `realm` and `band` are changed in place; what came of the round is returned
## as the outcome and the size of the threat.
static func play_round(realm: Dictionary, band: Dictionary, answer: String, action: String, rng: RandomNumberGenerator) -> Dictionary:
	realm.treasury = float(realm.treasury) + float(realm.output) * TAX_RATE - ARMY_COST

	var threat := _threat(realm, band, action, rng)

	var outcome := "quiet"
	if not band.settled:
		outcome = _unsettled(realm, band, answer, rng)
	else:
		outcome = _settled(realm, band, answer, action, rng)

	if band.settled:
		band.force = minf(float(band.force) + FORCE_GROWTH * float(realm.title), FORCE_CAP)

	return {"outcome": outcome, "threat": threat}


## An outside raid if one comes this round; its size is what the defence does not cover. A settled band
## that serves adds its own force to the defence.
static func _threat(realm: Dictionary, band: Dictionary, action: String, rng: RandomNumberGenerator) -> float:
	if rng.randf() >= THREAT_CHANCE:
		return 0.0
	var threat := rng.randf_range(THREAT_MIN, THREAT_MAX)
	var defence := ARMY
	if band.settled and action == "SERVE":
		defence += float(band.force)
	realm.output = maxf(float(realm.output) - DAMAGE_RATE * maxf(0.0, threat - defence), OUTPUT_FLOOR)
	return threat


## What an unsettled band does: it raids unless the realm pays tribute or grants land, and a tribute the
## treasury cannot pay is fought rather than paid -- there is no unpaid-tribute outcome.
static func _unsettled(realm: Dictionary, band: Dictionary, answer: String, rng: RandomNumberGenerator) -> String:
	if answer == "GRANT":
		band.settled = true
		realm.title = minf(float(realm.title) + GRANT_TITLE, TITLE_CAP)
		realm.seats = mini(int(realm.seats) + GRANT_SEATS, SEATS_CAP)
		return "grant"
	if answer == "TRIBUTE" and float(realm.treasury) >= TRIBUTE:
		realm.treasury = float(realm.treasury) - TRIBUTE
		band.credits = float(band.credits) + TRIBUTE
		return "tribute"

	var force := float(band.force)
	if rng.randf() < force / (force + ARMY):
		realm.treasury = float(realm.treasury) - LOOT
		band.credits = float(band.credits) + LOOT
		realm.output = maxf(float(realm.output) - RAID_OUTPUT_DAMAGE, OUTPUT_FLOOR)
		band.force = force * (1.0 - LOSS_SHARE)
		return "raid_won"
	band.force = force * (1.0 - LOSS_SHARE)
	return "raid_lost"


## What a settled band does: it serves, sells or turns against the realm, or holds the land; a grant on
## top of that raises title and seats and then leaves the action to resolve as usual.
static func _settled(realm: Dictionary, band: Dictionary, answer: String, action: String, rng: RandomNumberGenerator) -> String:
	if answer == "GRANT":
		realm.title = minf(float(realm.title) + GRANT_TITLE, TITLE_CAP)
		realm.seats = mini(int(realm.seats) + GRANT_SEATS, SEATS_CAP)
	match action:
		"SERVE":
			if float(realm.treasury) >= PAY:
				realm.treasury = float(realm.treasury) - PAY
				band.credits = float(band.credits) + PAY
				realm.arrears = 0.0
				band.loyalty = minf(float(band.loyalty) + PAID_LOYALTY_GAIN, 1.0)
			else:
				realm.arrears = float(realm.arrears) + PAY
				band.loyalty = maxf(0.0, float(band.loyalty) - ARREARS_LOYALTY_LOSS)
			return "serve"
		"SELL":
			band.credits = float(band.credits) + SELL_INCOME
			return "sell"
		"TURN":
			var force := float(band.force)
			if rng.randf() < force / (force + ARMY):
				realm.ruled_by_band = true
				return "turn_won"
			band.force = force * 0.5
			band.settled = false
			realm.title = 0.0
			realm.seats = 0
			return "turn_lost"
	return "hold"
