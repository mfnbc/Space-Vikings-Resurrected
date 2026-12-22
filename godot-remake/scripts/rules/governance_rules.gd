extends RefCounted
## The first politics on top of the news layer: how much a distant government (the sponsor) can demand of a
## province before its governor does better by leaving, when news and forces travel only by jump courier. The
## governor weighs the demand against what the sponsor gives (protection, legitimacy) and what it can do to him
## (a punitive force). Plain numbers, no actors, no randomness, no autoload; distances are light-years, money is a
## share of the province's output per round. tests/check_governance_rules.gd holds the arithmetic. Every constant
## below is a first guess to be tuned by play.

const NewsRules = preload("res://scripts/rules/news_rules.gd")

## Days until a raid is over: help that lands later than this only finds the damage.
const RAID_DAYS := 5.0
## The chance a province is raided in a round.
const RAID_CHANCE := 0.5
## What a raid takes when nobody comes, as a share of a round's output.
const RAID_LOSS := 0.20
## The share of a raid's loss that a force arriving in time averts.
const PROTECTION := 0.75
## What recognition and trade under the sponsor are worth to the province a round.
const LEGITIMACY := 0.01
## Rounds ahead both sides count when they weigh a break.
const HORIZON := 20.0
## The chance a punitive force wins.
const WIN := 0.6
## What losing to a punitive force costs the governor, in rounds of output.
const PUNISH := 1.0
## The demand a full province bears.
const FULL_TAX := 0.10
## The least demand still worth calling tribute.
const TRIBUTE_FLOOR := 0.025

## Slack when a demand is compared with legitimacy alone, so rounding does not make a vassal of an ally.
const ROUNDING := 1e-9


## Whether a force sent on the news of a raid lands before the raid is over.
static func help_in_time(ly: float) -> bool:
	return NewsRules.act_age_days(ly) <= RAID_DAYS


## The chance an order still fits the situation when it is carried out.
static func order_fits_chance(ly: float) -> float:
	return 1.0 - NewsRules.drift_chance(NewsRules.act_age_days(ly))


## What the sponsor does about a raid that took loss: "defend" when help lands in time, "punish" when it is too
## late but the loss is worth a force, otherwise "ignore".
static func raid_answer(loss: float, ly: float) -> String:
	if help_in_time(ly):
		return "defend"
	if NewsRules.response_worth(loss, ly):
		return "punish"
	return "ignore"


## What the sponsor's protection saves the province a round: nothing where help cannot land in time.
static func protection(ly: float) -> float:
	return RAID_CHANCE * RAID_LOSS * PROTECTION if help_in_time(ly) else 0.0


## What the threat of a punitive force is worth a round, if one is sent at all: the expected loss over the horizon.
static func punishment(ly: float) -> float:
	return WIN * order_fits_chance(ly) * PUNISH / HORIZON


## Whether the sponsor would send a force over a refused demand: the demand over the horizon must pay for it.
static func enforceable(demand: float, ly: float) -> bool:
	return NewsRules.response_worth(demand * HORIZON, ly)


## Whether the governor does better by staying under this demand. Punishment counts only when the demand is worth
## enforcing, so far out a small demand can fail where a somewhat larger one, worth a force, holds.
static func stays(demand: float, ly: float) -> bool:
	var bearable := protection(ly) + LEGITIMACY
	if enforceable(demand, ly):
		bearable += punishment(ly)
	return demand <= bearable


## The largest demand the province stays under.
static func max_demand(ly: float) -> float:
	var base := protection(ly) + LEGITIMACY
	var full := base + punishment(ly)
	return full if enforceable(full, ly) else base


## What the province is to the sponsor, by the most that can be demanded of it.
static func standing(ly: float) -> String:
	var most := max_demand(ly)
	if most >= FULL_TAX:
		return "province"
	if most >= TRIBUTE_FLOOR:
		return "tributary"
	if most > LEGITIMACY + ROUNDING:
		return "vassal"
	return "ally"
