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

## How much of a fight force landed within the realm's reach is worth less: it is exposed there. The
## share of a band's force that has landed (`landed`, 0.0 to 1.0) is what the government can read before
## it grants anything, so it counts at `force * (1 - EXPOSURE * landed)` in the two win chances only.
const EXPOSURE := 0.6

## Output never falls below this, however much threat comes.
const OUTPUT_FLOOR := 0.1

## What a band does by policy, as numbers only: it turns while its loyalty is under `turn_below_loyalty`
## or its force is over `turn_force_ratio` times the realm's army; a band that sells in arrears sells
## rather than serves while the realm owes it. A figure of 1e9 switches that turn off, and 0.0 never
## turns on loyalty alone (loyalty exactly 0 does not trigger it). `commit` is how much of its force the
## band lands before it is granted anything: a band that means to serve does not mind the exposure, one
## that means to turn does -- the faker lands like the loyal and turns only when it is strong enough to
## make up for what it landed.
const BAND_POLICIES := {
	"loyal": {"turn_below_loyalty": 0.0, "turn_force_ratio": 1e9, "sell_in_arrears": false, "commit": 1.0},
	"mercenary": {"turn_below_loyalty": 0.3, "turn_force_ratio": 1e9, "sell_in_arrears": true, "commit": 0.5},
	"ambitious": {"turn_below_loyalty": 0.0, "turn_force_ratio": 1.5, "sell_in_arrears": false, "commit": 0.0},
	"faker": {"turn_below_loyalty": 0.0, "turn_force_ratio": 2.0, "sell_in_arrears": false, "commit": 1.0},
}

## What the realm answers a band by policy: `first` while the band is unsettled, `settled` once it holds
## land.
const GOV_POLICIES := {
	"resister": {"first": "RESIST", "settled": "HOLD"},
	"payer": {"first": "TRIBUTE", "settled": "HOLD"},
	"granter": {"first": "GRANT", "settled": "HOLD"},
	"generous": {"first": "GRANT", "settled": "GRANT"},
}

## What the government believes before it reads anything: each of the three honest types is as likely as
## the next. The faker is not a type it knows -- it lands like the loyal and turns like the ambitious.
const PRIOR := 1.0 / 3.0

## How likely each level of landed force is, given a type. A level is where the band's commitment stands:
## "aloft" (nothing landed), "parked" (some) or "landed" (all of it).
const LIKELIHOOD := {
	"loyal": {"aloft": 0.05, "parked": 0.15, "landed": 0.80},
	"mercenary": {"aloft": 0.15, "parked": 0.70, "landed": 0.15},
	"ambitious": {"aloft": 0.80, "parked": 0.15, "landed": 0.05},
}

## What an answer is worth by what it does over the long run: the mean output a rollout leaves the realm,
## less this much if the band ends up ruling it. The government weighs each honest type by its belief and
## picks the answer with the most to lose or gain.
const RULED_PENALTY := 5.0
## A whole game of rounds: an ambitious band grows at FORCE_GROWTH * title (0.01 a round for a 2% grant),
## so it takes about 30 rounds to turn; a shorter lookahead never sees a takeover and the calculating
## government grants to everyone.
const PAYOFF_HORIZON := 60
const PAYOFF_ROLLOUTS := 6


## A new realm: its planet making output, a little in the treasury, no owners seated yet.
static func new_realm() -> Dictionary:
	return {"output": 1.0, "treasury": 0.1, "title": 0.0, "seats": 0, "arrears": 0.0, "ruled_by_band": false}


## A new settler band: a force, no land held yet, loyal, and nothing in credits. `landed` is the share of
## its force (0.0 to 1.0) it puts within the realm's reach before it is granted anything; that force is
## exposed, so it counts for less in a fight (see `effective_force`).
static func new_band(landed: float = 0.0) -> Dictionary:
	return {"force": FORCE_START, "settled": false, "loyalty": 1.0, "credits": 0.0, "landed": landed}


## The force a band can bring to a fight: what it has landed is exposed to the realm's reach and counts
## for less. Only the two win chances read this -- losses, growth and the defence against an outside
## threat still use the band's whole `force`.
static func effective_force(band: Dictionary) -> float:
	return float(band.force) * (1.0 - EXPOSURE * float(band.landed))


## The band a policy starts as: it lands the share of its force its policy commits to before it is
## granted anything.
static func band_for(policy: Dictionary) -> Dictionary:
	return new_band(float(policy.commit))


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


## The level of a band's commitment: where its landed share stands among the three the government reads.
static func level_name(landed: float) -> String:
	if landed < 0.25:
		return "aloft"
	if landed < 0.75:
		return "parked"
	return "landed"


## What the government believes about a band once it has read how much force it landed: one weight per
## honest type, PRIOR times that type's likelihood of the level seen, scaled so the weights add to 1.
## `faker_share` is how common fakers are among the bands that land like this; over 0.0 it takes that share
## off the loyal weight and gives it to a "faker" weight -- the same reading as the loyal, but turning like
## the ambitious once it is strong enough. At 0.0 nothing changes: no "faker" key, the three honest types
## alone.
static func belief(band: Dictionary, faker_share: float = 0.0) -> Dictionary:
	var level := level_name(float(band.landed))
	var weights := {}
	var total := 0.0
	for type in LIKELIHOOD:
		var weight := PRIOR * float(LIKELIHOOD[type][level])
		if type == "loyal" and faker_share > 0.0:
			weights["faker"] = weight * faker_share
			total += weight * faker_share
			weight *= 1.0 - faker_share
		weights[type] = weight
		total += float(weights[type])
	var beliefs := {}
	for type in weights:
		beliefs[type] = float(weights[type]) / total
	return beliefs


## What the realm answers an unsettled band, by payoff: for each answer it rolls out PAYOFF_ROLLOUTS games
## of PAYOFF_HORIZON rounds against each believed type -- rollout k seeded with k + 1, so the same game is
## replayed for every answer -- and scores a game by the mean output it leaves the realm, less
## RULED_PENALTY if the band rules it. Each answer's score is the types' beliefs times their mean scores;
## the best wins, and a tie goes to the earlier of RESIST, TRIBUTE, GRANT. `faker_share` is passed on to
## `belief`, so a government that knows fakers are common weighs them too. Neither `realm` nor `band` is
## changed: every rollout plays on its own copy.
static func payoff_answer(realm: Dictionary, band: Dictionary, fear: float = RULED_PENALTY, faker_share: float = 0.0) -> String:
	var beliefs := belief(band, faker_share)
	var best := ""
	var best_score := -INF
	for answer in ["RESIST", "TRIBUTE", "GRANT"]:
		var score := 0.0
		for type in beliefs:
			score += float(beliefs[type]) * _type_score(realm, band, type, answer, fear)
		if score > best_score:
			best = answer
			best_score = score
	return best


## What one answer is worth against one honest type: the mean of its rollouts' scores.
static func _type_score(realm: Dictionary, band: Dictionary, type: String, answer: String, fear: float) -> float:
	var total := 0.0
	for k in PAYOFF_ROLLOUTS:
		total += _rollout(realm, band, type, answer, k + 1, fear)
	return total / PAYOFF_ROLLOUTS


## One game of the payoff: a copy of the realm and the band, played PAYOFF_HORIZON rounds by a band of
## `type` (with its real landed figure) against an answer that holds once it holds land. Returns the mean
## output the copies are left with, less `fear` if the band rules the realm; it stops early once that
## happens. The rollout's own rng is seeded with `seed`, so the game replays.
static func _rollout(realm: Dictionary, band: Dictionary, type: String, answer: String, seed: int, fear: float) -> float:
	var copy_realm := realm.duplicate(true)
	var copy_band := band.duplicate(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rounds := 0
	var output := 0.0
	for i in PAYOFF_HORIZON:
		var action := choose_action(BAND_POLICIES[type], copy_realm, copy_band)
		var reply := answer if not bool(copy_band.settled) else "HOLD"
		play_round(copy_realm, copy_band, reply, action, rng)
		rounds += 1
		output += float(copy_realm.output)
		if bool(copy_realm.ruled_by_band):
			break
	var score := output / rounds
	return score - fear if bool(copy_realm.ruled_by_band) else score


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

	var force := effective_force(band)
	if rng.randf() < force / (force + ARMY):
		realm.treasury = float(realm.treasury) - LOOT
		band.credits = float(band.credits) + LOOT
		realm.output = maxf(float(realm.output) - RAID_OUTPUT_DAMAGE, OUTPUT_FLOOR)
		band.force = float(band.force) * (1.0 - LOSS_SHARE)
		return "raid_won"
	band.force = float(band.force) * (1.0 - LOSS_SHARE)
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
			var force := effective_force(band)
			if rng.randf() < force / (force + ARMY):
				realm.ruled_by_band = true
				return "turn_won"
			band.force = float(band.force) * 0.5
			band.settled = false
			realm.title = 0.0
			realm.seats = 0
			return "turn_lost"
	return "hold"
