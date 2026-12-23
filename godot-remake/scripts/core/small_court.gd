extends RefCounted
## The smallest game of rulers and their keys. Four seats, one rules. A round: the ruler splits the whole revenue as he
## likes (pay), force drifts from him to those he paid, then at most one seat challenges him (clash). A seat's score is the
## money it got.
## The rules only: who chooses what is in small_court_bots.gd. Held by tests/check_small_court.gd.

const SEATS := 4
const ROUNDS := 100
const NOBODY := -1
## The part of all force that goes to those the ruler pays in a round, what a loser gives of his force, and how far trust moves
## when a promise is kept or broken.
const DRIFT := 0.1
const LOSS := 0.25
const LEARN := 0.5

## How much of the revenue depends on how evenly the last money was split: 0 (a mine) to 1 (a land that must be tended).
var land: float
var dice := RandomNumberGenerator.new()
var ruler: int
var force: PackedFloat64Array = [0.25, 0.25, 0.25, 0.25]
var kept: PackedFloat64Array = [0.0, 0.0, 0.0, 0.0]
var trust: PackedFloat64Array = [1.0, 1.0, 1.0, 1.0]
## The shares of the last revenue. The world before the game was even.
var split: PackedFloat64Array = [0.25, 0.25, 0.25, 0.25]
## The shares a new ruler promised those who backed him, until his first payment.
var owed: PackedFloat64Array = [0.0, 0.0, 0.0, 0.0]
## What came of the last round: the revenue, whether a promise was kept (1), broken (-1) or not due (0), and who challenged.
var revenue := 0.0
var word := 0
var challenger := NOBODY
## Of the last clash: the side of each seat (1 the challenger's, -1 the ruler's, 0 neither) and the chance he had.
var backing: PackedInt32Array = [0, 0, 0, 0]
var odds := 0.0


func _init(from_seed: int, of_land: float) -> void:
	dice.seed = from_seed
	land = of_land
	ruler = dice.randi_range(0, SEATS - 1)


## 0 when one has all, 1 when all have the same: one less the sum of the squared shares, scaled.
static func spread(shares: PackedFloat64Array) -> float:
	var squares := 0.0
	for share in shares:
		squares += share * share
	return (1.0 - squares) * SEATS / (SEATS - 1.0)


## The force after `whom` has paid by `shares`. Everybody loses a tenth, and what was lost goes to the others as he paid
## them, or alike if he paid nobody. What he keeps gives him none: nobody rules alone.
static func drifted(forces: PackedFloat64Array, shares: PackedFloat64Array, whom: int) -> PackedFloat64Array:
	var result := forces.duplicate()
	var paid := 0.0
	for seat in SEATS:
		paid += shares[seat] if seat != whom else 0.0
	for seat in SEATS:
		result[seat] *= 1.0 - DRIFT
		if seat != whom:
			result[seat] += DRIFT * (shares[seat] / paid if paid > 0.0 else 1.0 / (SEATS - 1))
	return result


## The ruler divides the revenue by `shares`, which sum to 1.
func pay(shares: PackedFloat64Array) -> void:
	revenue = 1.0 - land + land * spread(split)
	split = shares
	force = drifted(force, shares, ruler)
	word = 0
	challenger = NOBODY
	for seat in SEATS:
		kept[seat] += shares[seat] * revenue
		if owed[seat] > 0.0 and word >= 0:
			word = 1 if shares[seat] >= owed[seat] - 1e-9 else -1
	if word != 0:
		trust[ruler] += LEARN * ((1.0 if word > 0 else 0.0) - trust[ruler])
		owed.fill(0.0)


## The chance of `who` against the ruler. `sides` has one a seat: 1 backs the challenger, -1 the ruler, 0 nobody.
static func chance(forces: PackedFloat64Array, who: int, whom: int, sides: PackedInt32Array) -> float:
	var on := forces[who]
	var against := forces[whom]
	for seat in SEATS:
		if seat != who and seat != whom:
			on += forces[seat] if sides[seat] > 0 else 0.0
			against += forces[seat] if sides[seat] < 0 else 0.0
	return on / (on + against)


## `who` challenges, promising `promise` of the revenue to each who backs him. Returns whether he won.
func clash(who: int, promise: float, sides: PackedInt32Array) -> bool:
	challenger = who
	odds = chance(force, who, ruler, sides)
	var won := dice.randf() < odds
	backing = sides
	sides[who] = 1
	sides[ruler] = -1
	var winners := 0.0
	var taken := 0.0
	for seat in SEATS:
		if sides[seat] == (1 if won else -1):
			winners += force[seat]
		elif sides[seat] != 0:
			taken += LOSS * force[seat]
			force[seat] *= 1.0 - LOSS
	for seat in SEATS:
		if sides[seat] == (1 if won else -1):
			force[seat] += taken * force[seat] / winners
		owed[seat] = promise if won and sides[seat] > 0 and seat != who else 0.0
	if won:
		ruler = who
	return won
