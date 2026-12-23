extends RefCounted
## The smallest game of a raider's career: bands out of a crowded home, and six planets on a ring, too remote for help in time.
## A season: planets recover and hear news, each band makes one visit or goes home, planets bring in what is left.
## Money is in seasons of one planet's full output. Who chooses is in career_bots.gd. Held by tests/check_career.gd.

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
const TANK := 62.0
## A full crew is a force of 1: its price, the parts that leave in a season abroad, die in a beaten raid, die in an expedition.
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

var dice := RandomNumberGenerator.new()
var bands: int
var season := 0
## By band: crew, fuel, loot aboard, money safe (or debt), the planet it is at or HOME, the planet it holds land on.
var force: PackedFloat64Array
var fuel: PackedFloat64Array
var loot: PackedFloat64Array
var hoard: PackedFloat64Array
var place: PackedInt32Array
var land: PackedInt32Array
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
## Everything that happened: [season, what, band, planet, amount], and after "home" the cost of the refit.
var history: Array[Array] = []


func _init(from_seed: int, of_bands: int = 4) -> void:
	dice.seed = from_seed
	bands = of_bands
	force = _row(bands, 1.0)
	fuel = _row(bands, TANK)
	loot = _row(bands, 0.0)
	hoard = _row(bands, 0.0)
	place = PackedInt32Array(Array(_row(bands, HOME)))
	land = PackedInt32Array(Array(_row(bands, NOBODY)))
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
			force[item[2]] *= STRUCK
	news = news.filter(func(item: Array) -> bool: return item[0] > season)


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


## Loot is put by, crew and tank are filled. Home is friendly: who cannot pay owes.
func go_home(band: int) -> void:
	fuel[band] -= HOME_LY
	var cost := (1.0 - force[band]) * CREW_PRICE + (TANK - fuel[band]) * NewsRules.ENERGY_PRICE
	history.append([season, "home", band, HOME, loot[band], cost])
	hoard[band] += loot[band] - cost
	loot[band] = 0.0
	force[band] = 1.0
	fuel[band] = TANK
	place[band] = HOME


func travel(band: int, planet: int) -> void:
	fuel[band] -= HOME_LY if place[band] == HOME else BandRules.HOP_LY
	place[band] = planet


## The band tries to take `part` of the output. Returns whether it could.
func raid(band: int, planet: int, part: float) -> bool:
	if dice.randf() < chance(force[band], help(planet)):
		return _plunder(band, planet, part, "raid", -1.0)
	force[band] *= 1.0 - LOSS
	history.append([season, "beaten", band, planet, 0.0])
	if holder[planet] != NOBODY:
		history.append([season, "defended", holder[planet], planet, 0.0])
		tell(planet, holder[planet], -1.0, 1.0)
	return false


func _plunder(band: int, planet: int, part: float, what: String, kept_word: float) -> bool:
	var loss := part * output[planet]
	output[planet] -= loss
	loot[band] += BandRules.LOOT_KEPT * loss
	history.append([season, what, band, planet, loss])
	tell(planet, band, loss, kept_word)
	if NewsRules.response_worth(loss, SPONSOR_LY):
		news.append([season + EXPEDITION_LAG, NOBODY, band, 0.0, 0.0])
	return true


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
	history.append([season, "land", band, planet, part])


func dismiss(planet: int, what: String = "dismissed") -> void:
	history.append([season, what, holder[planet], planet, 0.0])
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
	season += 1


func score(band: int) -> float:
	return hoard[band] + loot[band]
