extends RefCounted
## One way of playing small_court.gd for all seats: a style is seven dials in 0..1, and nothing looks ahead. Which dials do
## well is not written here but left to evolve (tests/evolve_run.gd).

const Court = preload("res://scripts/core/small_court.gd")

## Written by tests/evolve_run.gd.
const EVOLVED := "res://data/small_court_styles.json"

enum {
	GIVE,  ## as ruler, the share of the revenue he gives away
	EVEN,  ## how he divides it: each key gets this much of what the key before it gets (0 all to one, 1 all alike)
	STRONG,  ## his first key is the strongest seat (above a half) or the weakest
	NERVE,  ## he challenges when he puts his chance above this
	PROMISE,  ## the share of the revenue he promises the two others, half to each
	HONEST,  ## how often he pays what he promised
	TURN,  ## how much of an offer he discounts before he turns on a ruler who pays him
	DIALS,
}


## The styles tests/evolve_run.gd bred on a land: a list for each run, as each run's are used to each other.
static func evolved(land: float) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(EVOLVED))[str(land)]


## Four styles, one a seat, all out of one of the `runs`.
static func table(runs: Array, dice: RandomNumberGenerator) -> Array[PackedFloat64Array]:
	var run: Array = runs[dice.randi_range(0, runs.size() - 1)]
	var styles: Array[PackedFloat64Array] = []
	for seat in Court.SEATS:
		styles.append(PackedFloat64Array(run[dice.randi_range(0, run.size() - 1)]))
	return styles


static func random_style(dice: RandomNumberGenerator) -> PackedFloat64Array:
	var style := PackedFloat64Array()
	for dial in DIALS:
		style.append(dice.randf())
	return style


## One round among four `styles`, one a seat. What is read often is copied from the court first: in a debug build every
## reach into another object takes a lock all threads share.
## Seat `you` can be a `person` instead, any object with shares(court), promise(court) (to each backer, below 0 not to
## challenge) and side(court, who, promise), which answer as the functions here do. He is asked only when his turn comes.
static func play_round(court: Court, styles: Array[PackedFloat64Array], you: int = Court.NOBODY, person: Object = null) -> void:
	var ruler := court.ruler
	court.pay(person.shares(court) if ruler == you else shares(styles[ruler], court))
	var force := court.force
	var pays := court.split
	var trust := court.trust
	var dice := court.dice
	var first := dice.randi_range(0, 2)
	var step := dice.randi_range(1, 2)
	# the entries of the challenger and the ruler are not read
	var offers := pays.duplicate()
	var sides: PackedInt32Array = [0, 0, 0, 0]
	for i in 3:
		var who := (ruler + 1 + (first + i * step) % 3) % Court.SEATS
		var style := styles[who]
		var promise: float = person.promise(court) if who == you else style[PROMISE] * 0.5
		for seat in Court.SEATS:
			if seat != who and seat != ruler:
				var on := force[who] + force[seat]
				offers[seat] = promise * trust[who] * on / (on + force[ruler])
				# he judges whom the others would back by what he would do in their place
				if who != you:
					sides[seat] = side(style, pays[seat], offers[seat])
		if promise >= 0.0 if who == you else Court.chance(force, who, ruler, sides) > style[NERVE]:
			for seat in Court.SEATS:
				if seat != who and seat != ruler:
					sides[seat] = person.side(court, who, promise) if seat == you else side(styles[seat], pays[seat], offers[seat])
			court.clash(who, promise, sides)
			return


## Whom a seat backs that is paid `pay` and offered `offer`, both as shares of the revenue and the offer already times
## trust and the chance with his help: 1 the challenger, -1 the ruler, 0 nobody.
static func side(style: PackedFloat64Array, pay: float, offer: float) -> int:
	if offer * (1.0 - style[TURN]) > pay:
		return 1
	return -1 if pay > offer else 0


## How a ruler splits the revenue: what he owes if he keeps his word, else as his dials say.
static func shares(style: PackedFloat64Array, court: Court) -> PackedFloat64Array:
	var result := court.owed.duplicate()
	var ruler := court.ruler
	var force := court.force
	var total := result[0] + result[1] + result[2] + result[3]
	if total > 0.0 and court.dice.randf() < style[HONEST]:
		result[ruler] = 1.0 - total
		return result
	total = 0.0
	var lot := posmod(court.dice.seed, Court.SEATS)  # the seat that comes first where force is equal, another in another court
	for seat in Court.SEATS:
		result[seat] = 0.0
		if seat == ruler:
			continue
		var rank := 0
		for other in Court.SEATS:
			if other != ruler and other != seat:
				var ahead := force[other] - force[seat] if style[STRONG] > 0.5 else force[seat] - force[other]
				rank += int(ahead > 0.0 or (ahead == 0.0 and posmod(other - lot, Court.SEATS) < posmod(seat - lot, Court.SEATS)))
		result[seat] = pow(style[EVEN], rank)
		total += result[seat]
	for seat in Court.SEATS:
		result[seat] *= style[GIVE] / total
	result[ruler] = 1.0 - style[GIVE]
	return result
