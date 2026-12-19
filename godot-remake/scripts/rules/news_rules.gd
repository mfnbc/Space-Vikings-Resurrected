extends RefCounted
## The news layer of the game, layer 0: how old information is when it crosses a hyperspace jump, what carrying
## it costs, and when a response is worth sending at all. Between stars nothing is faster than a ship: a courier
## is a jump, a radio signal crawls at light. Plain numbers, no actors, no screen, no autoload;
## tests/check_news_rules.gd holds the arithmetic. Every number below is a first guess to be tuned by play.

## Days a jump takes per light-year of its length.
const JUMP_DAYS_PER_LY := 1.0
## The fixed part of a jump: the original rule, a jump takes its light-years plus 0.3 days.
const JUMP_FIXED_DAYS := 0.3
## Ship energy a jump costs per light-year; one point is one unit of propellant mass.
const ENERGY_PER_LY := 1.0
## Days a radio signal takes per light-year: light lags the courier by this much.
const LIGHT_DAYS_PER_LY := 365.25
## The chance a situation has changed grows by this much a day, as an exponential.
const DRIFT_PER_DAY := 0.01
## What one unit of ship energy is worth, in the planet-output units the economy uses.
const ENERGY_PRICE := 0.002


## How long a courier takes to carry news ly light-years: no journey within one system, otherwise the jump's own
## time -- its length plus the fixed part.
static func courier_days(ly: float) -> float:
	if ly <= 0.0:
		return 0.0
	return ly * JUMP_DAYS_PER_LY + JUMP_FIXED_DAYS


## What carrying news ly light-years costs in ship energy: a jump of D light-years costs D energy.
static func courier_energy(ly: float) -> float:
	return maxf(ly, 0.0) * ENERGY_PER_LY


## How long a radio signal takes to cross ly light-years: light is slow by the standards of a raid.
static func radio_days(ly: float) -> float:
	return maxf(ly, 0.0) * LIGHT_DAYS_PER_LY


## The chance the situation has drifted since the news was taken: it grows with age as an exponential, so old
## news is never quite trusted and never wholly worthless.
static func drift_chance(age_days: float) -> float:
	return 1.0 - exp(-DRIFT_PER_DAY * maxf(age_days, 0.0))


## How old the news is when a force sent on it arrives: the report out to the sponsor and the force back, each
## by courier. The raid is older still when the force lands.
static func act_age_days(ly: float) -> float:
	return 2.0 * courier_days(ly)


## Whether a response is worth sending: only when the loss beats the three jumps it takes -- the report out, the
## force out and back -- priced in energy at the given price per unit.
static func response_worth(loss: float, ly: float, energy_price: float = ENERGY_PRICE) -> bool:
	return loss > 3.0 * courier_energy(ly) * energy_price
