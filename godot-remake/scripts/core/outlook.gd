extends RefCounted
## What anybody in career.gd expects over HORIZON seasons of land, of guests on it, and of raiding. All go by the same: bands, settlers, the raided.

const Career = preload("res://scripts/core/career.gd")
const Land = preload("res://scripts/core/land.gd")

const HORIZON := 20  ## seasons anybody with land in mind looks ahead

## What a raid finds in a country nobody has told of: the living of the best of its holdings, on average. As much is to be expected of the best
## of its empty places, as half of all are empty.
static var promise := _promise()


static func _promise() -> float:
	var sum := 0.0
	for i in 1000:
		var above := 1.0 - pow((i + 0.5) / 1000.0, log(1.0 - Career.GOOD) / log(0.5))
		sum += (1.0 - pow(1.0 - Career.HELD * above, Career.COUNTRY)) / 1000.0
	return sum


## The chance that a fit crew is wiped out in a raid.
static func risk() -> float:
	return (1.0 - Career.SLIP) * Career.LOSS


## What land that can yield `living` and has `people` would leave a season, if of `purse` and all it brings the part `spend` goes into people.
static func promises(game: Career, living: float, people: float, purse: float, spend: float) -> float:
	return Land.prospect(living, people, purse, spend, game.price, game.growth, HORIZON)


## What so many people without money make in so many seasons on empty land.
static func made(game: Career, living: float, size: float, seasons: int) -> float:
	return 0.0 if seasons <= 0 else seasons * Land.prospect(living, Land.manned(size, living), 0.0, 0.0, game.price, game.growth, seasons)


## Of `size` more people at a place besides `others`, a part of those it feeds: what they make in so many seasons, and what the holder gains by
## them, as they leave his own less room, if he spends all he has on people: [made, the gain].
static func joined(game: Career, living: float, others: float, size: float, seasons: int, money: float) -> Array:
	var with := others + size / living
	var all := Land.prospect(living, with, 0.0, 0.0, game.price, game.growth, seasons)
	var spend := float(money > 0.0)
	var gain := Land.prospect(living, with, money, spend, game.price, game.growth, seasons) \
		- Land.prospect(living, others, money, spend, game.price, game.growth, seasons)
	return [seasons * all * (size / living) / with, seasons * gain]


## What a crew without land that slips in with this chance would carry off from a planet, if the richest there it knows of yields `rich`.
static func raiding(game: Career, planet: int, slip: float, rich: float) -> float:
	return sound(game, planet) * slip * game.take * maxf(promise, rich) / (1.0 + risk() * HORIZON)


## The fitness of a crew in the seasons it raids, one a season, summed over HORIZON seasons. Space wears it and home mends it: it goes home from
## this planet and rests there as often and as long as is best.
static func sound(game: Career, planet: int) -> float:
	if planet in game.sounds:
		return game.sounds[planet]
	var voyages := 1
	var at := Career.voyages.homeward[planet]
	while at != Career.planets and at != Career.HOME:
		at = Career.voyages.homeward[at]
		voyages += 1
	var most := 0.0
	for raids in range(1, HORIZON + 1):
		for rest in range(voyages, HORIZON + 1):
			most = maxf(most, _sound(game.wear, raids, voyages, rest))
	game.sounds[planet] = most
	return most


## So many raids, then so many seasons on the way home and there, over and over. The season it comes home mends already.
static func _sound(wear: float, raids: int, voyages: int, rest: int) -> float:
	var fit := 1.0
	var best := 1.0
	var sum := 0.0
	for season in HORIZON:
		var turn := season % (raids + rest)
		sum += fit if turn < raids else 0.0
		if turn < raids + voyages - 1:
			best -= Career.SCAR * wear * fit
			fit -= wear * fit
		else:
			fit += Career.MEND * (best - fit)
	return sum
