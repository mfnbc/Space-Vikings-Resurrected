extends RefCounted
## The smallest game of a raider's career: bands out of a crowded home, and six planets on a ring, too remote for help in time.
## A season: planets recover and hear news, each band makes one visit or goes home, planets bring in what is left.
## Money is in seasons of one planet's full output. Who chooses is in career_bots.gd. Held by tests/check_career.gd.
## A band sets out with a full crew, a full tank, no money and no name. Nobody lends to it, it knows only what has reached the
## place it is at, and it can end; then another sets out in its seat, a stranger. One set of rules for all, persons too.
## Whoever loses a raid, attacker or protector, loses the same. A protector fills his crew as at home, with his
## own money, but for what a court wore away (life.gd).

const BandRules = preload("res://scripts/rules/band_rules.gd")
const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")
const NewsRules = preload("res://scripts/rules/news_rules.gd")

const PLANETS := 6
const SEASONS := 60
const NOBODY := -1
const HOME := -1
## From a planet to its sponsor, who sends expeditions, and to the bands' home; what a ship holds.
const SPONSOR_LY := 30.0
const HOME_LY := 15.0
const HOME_LATE := 3  ## seasons news takes home, as long as to the far side of the ring; also until a dead band is replaced
const TANK := 62.0
## A full crew is a force of 1: its price, the parts that leave in a season abroad, die in a lost raid, die in an expedition.
const CREW_PRICE := 0.3
const DESERT := 0.05
const LOSS := 0.25
const STRUCK := 0.5
const GUARD := 0.5  ## a planet's own
const EXPEDITION_LAG := 2  ## seasons from a great raid or payment to the expedition; it must then find the band, and win
const BETRAYAL := 0.5  ## the share of the output a protector takes when he turns
const LEARN := 0.5  ## how far a loss heard of moves a danger
const RISE := 0.1  ## how far a word kept lifts a word; a word broken is worth nothing at once
const FADE := 0.97  ## what is left of a danger after a season without news
## The deeds travellers tell of.
const DEEDS: Array[String] = ["raid", "beaten", "paid", "land", "turned", "betrayal", "dismissed", "dead", "left", "rule"]

var dice := RandomNumberGenerator.new()
var bands: int
var season := 0
## By band: crew, fuel, loot aboard, money safe, the planet it is at or HOME, the planet it holds land on, the season it sets out.
var force: PackedFloat64Array
var fuel: PackedFloat64Array
var loot: PackedFloat64Array
var hoard: PackedFloat64Array
var place: PackedInt32Array
var land: PackedInt32Array
var due: PackedInt32Array
## The crew a protector may hire: what he lacked when he got land and lost to raids and expeditions since, less whom he hired.
var lost: PackedFloat64Array
## What band b knows of planet p, at b * PLANETS + p, and by planet all that was ever told of it: {"season", "output", "holder",
## "upto" (how much of the history had happened)}. A planet where something happened is told of as it was at the season's end.
var heard: Array[Dictionary] = []
var reports: Array[Array] = [[], [], [], [], [], []]
## By planet: output, what its governor kept, his protector and that man's share of the output.
var output := _row(PLANETS, 1.0)
var kept := _row(PLANETS, 0.0)
var holder: PackedInt32Array = [NOBODY, NOBODY, NOBODY, NOBODY, NOBODY, NOBODY]
var share := _row(PLANETS, 0.0)
## What planet p thinks of band b, at p * bands + b: the loss it expects of a raid, and how good his word is (0 to 1).
var danger: PackedFloat64Array
var word: PackedFloat64Array
## Under way: [season due, planet, band, loss or -1, word or -1]. Planet NOBODY: an expedition.
var news: Array[Array] = []
## Everything that happened: [season, what, band, planet, amount], and after "home" the cost of the refit. A protector is
## "overrun" when a raid gets past him, and the amount of "hired" is what he paid for new crew. After "dead" the
## amounts are what he had put by, which his kin keep, and what was lost with him. Neither comes back into the game.
var history: Array[Array] = []

var _reported := 0  # how much of the history the reports cover


func _init(from_seed: int, of_bands: int = 4) -> void:
	dice.seed = from_seed
	bands = of_bands
	force = _row(bands, 1.0)
	fuel = _row(bands, TANK)
	loot = _row(bands, 0.0)
	hoard = _row(bands, 0.0)
	lost = _row(bands, 0.0)
	place = PackedInt32Array(Array(_row(bands, HOME)))
	land = PackedInt32Array(Array(_row(bands, NOBODY)))
	due = PackedInt32Array(Array(_row(bands, -1.0)))
	for i in bands * PLANETS:
		heard.append(_report(i % PLANETS))
	danger = _row(PLANETS * bands, 0.0)
	word = _row(PLANETS * bands, 0.5)


static func _row(count: int, value: float) -> PackedFloat64Array:
	var row := PackedFloat64Array()
	row.resize(count)
	row.fill(value)
	return row


static func apart(a: int, b: int) -> int:
	return mini(absi(a - b), PLANETS - absi(a - b))


## The chance of a raid by `crew` where `helper` stands beside the guard.
static func chance(crew: float, helper: float) -> float:
	return crew / (crew + GUARD + helper)


func help(planet: int) -> float:
	return force[holder[planet]] if holder[planet] != NOBODY else 0.0


func begin() -> void:
	var strike := GovernanceRules.WIN * GovernanceRules.order_fits_chance(SPONSOR_LY)
	for planet in PLANETS:
		output[planet] += BandRules.RECOVERY * (1.0 - output[planet])
	for i in danger.size():
		danger[i] *= FADE
	for item in news:
		if item[0] == season and item[1] != NOBODY:
			_learn(item[1], item[2], item[3], item[4])
		elif item[0] == season and place[item[2]] != HOME and dice.randf() < strike:
			history.append([season, "struck", item[2], place[item[2]], loot[item[2]]])
			loot[item[2]] = 0.0
			_lose(item[2], STRUCK)
	news = news.filter(func(item: Array) -> bool: return item[0] > season)
	for band in bands:
		if due[band] == season:
			history.append([season, "new", band, HOME, 0.0])
			for planet in PLANETS:
				danger[planet * bands + band] = 0.0
				word[planet * bands + band] = 0.5


func alive(band: int) -> bool:
	return due[band] <= season


## A band that lost keeps `part` of its crew, and is wiped out with a chance of what it then lacks of a full one.
func _lose(band: int, part: float) -> void:
	lost[band] += (1.0 - part) * force[band]
	force[band] *= part
	if dice.randf() < 1.0 - force[band]:
		_die(band)


## His land falls empty. By the time another sets out in his seat everybody has heard, and nothing about him is under way.
func _die(band: int) -> void:
	history.append([season, "dead", band, place[band], hoard[band], loot[band]])
	if land[band] != NOBODY:
		_empty(land[band])
	hoard[band] = 0.0
	loot[band] = 0.0
	force[band] = 1.0
	fuel[band] = TANK
	place[band] = HOME
	due[band] = season + HOME_LATE
	for planet in PLANETS:
		heard[band * PLANETS + planet] = {"season": 0, "output": 1.0, "holder": NOBODY, "upto": 0}


## What is true of a planet now.
func _report(planet: int) -> Dictionary:
	return {"season": season, "output": output[planet], "holder": holder[planet], "upto": history.size()}


## The band sees the planet it is at.
func look(band: int) -> void:
	if place[band] != HOME:
		heard[band * PLANETS + place[band]] = _report(place[band])


## The band takes in the news that has reached the place it is at: a season late for each step round the ring.
func hear(band: int) -> void:
	for planet in PLANETS:
		var late := HOME_LATE if place[band] == HOME else apart(place[band], planet)
		var told := reports[planet]
		var i := told.size() - 1
		while i >= 0 and told[i].season + late > season:
			i -= 1
		if i >= 0 and told[i].season >= heard[band * PLANETS + planet].season:
			heard[band * PLANETS + planet] = told[i]


## What a raid promises the band by what it has heard. A guard it cannot see it takes to have a full crew.
func hopes(band: int, planet: int) -> float:
	var known := heard[band * PLANETS + planet]
	return known.output * chance(force[band], 0.0 if known.holder == NOBODY else 1.0)


## Everybody hears of a deed: the planet itself now, the others a season late for each step round the ring.
func tell(planet: int, band: int, loss: float, kept_word: float) -> void:
	_learn(planet, band, loss, kept_word)
	for other in PLANETS:
		if other != planet:
			news.append([season + apart(planet, other), other, band, loss, kept_word])


func _learn(planet: int, band: int, loss: float, kept_word: float) -> void:
	var i := planet * bands + band
	if loss >= 0.0:
		danger[i] += LEARN * (loss - danger[i])
	if kept_word >= 0.0:
		word[i] = word[i] + RISE * (1.0 - word[i]) if kept_word > 0.0 else 0.0


## Hires the `missing` part of a full crew, as far as `purse` goes. Returns the cost.
func _hire(band: int, missing: float, purse: float) -> float:
	var hire := minf(missing, maxf(purse, 0.0) / CREW_PRICE)
	force[band] += hire
	return hire * CREW_PRICE


## Loot is put by, then the tank and after it the crew are filled as far as his money goes. A band without the fuel to go out
## and come back breaks up.
func go_home(band: int) -> void:
	fuel[band] -= HOME_LY
	var purse := hoard[band] + loot[band]
	var fill := minf(TANK - fuel[band], purse / NewsRules.ENERGY_PRICE)
	var refuel := fill * NewsRules.ENERGY_PRICE
	var cost := minf(refuel + _hire(band, 1.0 - force[band], purse - refuel), purse)
	history.append([season, "home", band, HOME, loot[band], cost])
	hoard[band] = purse - cost
	loot[band] = 0.0
	fuel[band] += fill
	place[band] = HOME
	hear(band)
	if fuel[band] < 2.0 * HOME_LY:
		_die(band)


func travel(band: int, planet: int) -> void:
	fuel[band] -= HOME_LY if place[band] == HOME else BandRules.HOP_LY
	place[band] = planet
	hear(band)
	look(band)


## The band tries to take `part` of the output. Whoever loses, it or the protector, loses crew. Returns whether it could.
func raid(band: int, planet: int, part: float) -> bool:
	if dice.randf() < chance(force[band], help(planet)):
		_plunder(band, planet, part, "raid", -1.0)
		var guard := holder[planet]
		if guard != NOBODY:
			history.append([season, "overrun", guard, planet, 0.0])
			_lose(guard, 1.0 - LOSS)
		return true
	history.append([season, "beaten", band, planet, 0.0])
	if holder[planet] != NOBODY:
		history.append([season, "defended", holder[planet], planet, 0.0])
		tell(planet, holder[planet], -1.0, 1.0)
	_lose(band, 1.0 - LOSS)
	return false


func _plunder(band: int, planet: int, part: float, what: String, kept_word: float) -> void:
	var loss := part * output[planet]
	output[planet] -= loss
	loot[band] += BandRules.LOOT_KEPT * loss
	history.append([season, what, band, planet, loss])
	tell(planet, band, loss, kept_word)
	if NewsRules.response_worth(loss, SPONSOR_LY):
		news.append([season + EXPEDITION_LAG, NOBODY, band, 0.0, 0.0])


## The governor pays; whether the band then `leaves` is what its word is worth.
func pay(band: int, planet: int, amount: float, leaves: bool) -> void:
	kept[planet] -= amount
	loot[band] += amount
	if NewsRules.response_worth(amount, SPONSOR_LY):
		news.append([season + EXPEDITION_LAG, NOBODY, band, 0.0, 0.0])
	history.append([season, "paid", band, planet, amount])
	tell(planet, band, -1.0, 1.0 if leaves else 0.0)


func settle(band: int, planet: int, part: float) -> void:
	holder[planet] = band
	share[planet] = part
	land[band] = planet
	lost[band] = 1.0 - force[band]
	history.append([season, "land", band, planet, part])


func dismiss(planet: int, what: String = "dismissed") -> void:
	history.append([season, what, holder[planet], planet, 0.0])
	_empty(planet)


func _empty(planet: int) -> void:
	land[holder[planet]] = NOBODY
	holder[planet] = NOBODY


func betray(band: int) -> void:
	dismiss(land[band], "turned")
	_plunder(band, place[band], BETRAYAL, "betrayal", 0.0)


func end() -> void:
	for planet in PLANETS:
		var part := share[planet] * output[planet] if holder[planet] != NOBODY else 0.0
		kept[planet] += output[planet] - part
		hoard[maxi(holder[planet], 0)] += part
	for band in bands:
		if place[band] != HOME and land[band] == NOBODY:
			force[band] *= 1.0 - DESERT
	var stirred := {}
	for deed in history.slice(_reported):
		stirred[deed[3]] = true
	stirred.erase(HOME)
	for planet: int in stirred:
		reports[planet].append(_report(planet))
	# travellers do not tell of what comes after this
	for band in bands:
		lost[band] = clampf(1.0 - force[band], 0.0, lost[band])  # who has a full crew misses nobody
		if land[band] != NOBODY and lost[band] > 1e-9 and hoard[band] > 0.0:
			var cost := minf(_hire(band, lost[band], hoard[band]), hoard[band])
			hoard[band] -= cost
			lost[band] -= cost / CREW_PRICE
			history.append([season, "hired", band, land[band], cost])
	_reported = history.size()
	season += 1
	for band in bands:
		hear(band)


## What the life of the band that first had this seat was worth: what it has, or had put by when it ended.
func score(band: int) -> float:
	for deed in history:
		if deed[1] == "dead" and deed[2] == band:
			return deed[4]
	return hoard[band] + loot[band]
