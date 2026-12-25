extends "res://scripts/core/outlook.gd"
## One way of playing career.gd for all bands: a style is a few dials in 0..1, one line of logic each, and nothing looks ahead by
## playing on. Which dials do well is left to evolve (tests/career_run.gd). What the raided do has no dials: they answer as is cheapest
## to themselves, as in exercises/land_and_ruin.py.
## A person may stand in the list where a style would: any object with act(game, band, bands), takes(game, band, living) and
## answers(game, site, band, choices) and lets(game, band, asked).

const NewsRules = preload("res://scripts/rules/news_rules.gd")
const Settlers = preload("res://scripts/core/settlers.gd")

## Written by tests/career_run.gd: a list of runs, each a list of styles that are used to each other.
const EVOLVED := "res://data/career_styles.json"

enum {
	LEAST,  ## the least a place must promise him a season, as he judges it (own), for him to settle on it or take it as a gift
	RAID,  ## how often he raids where he has not settled
	FEUD,  ## how often a season he raids though he has land
	WINTER,  ## he goes home when crew or fitness is below this part of what it can be, and rests there until he is fit
	BRING,  ## the part of his money that he spends each season on people for his land, while there is room
	BAND_DIALS,
}

const ENOUGH := 1.05  ## how much better than raiding a gift must be that he then keeps quiet


static func evolved() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(EVOLVED))


static func random_style(dials: int, dice: RandomNumberGenerator) -> PackedFloat64Array:
	var style := PackedFloat64Array()
	for dial in dials:
		style.append(dice.randf())
	return style


## A whole game. For `bands` and `pool` see play_season.
static func play(game: Career, bands: Array, pool: Array, seasons: int = Career.SEASONS) -> Career:
	while game.season < seasons:
		play_season(game, bands, pool)
	return game


## `bands` has the style of each band by its number. Those who set out without one have one of `pool`, which is added to it.
static func play_season(game: Career, bands: Array, pool: Array) -> void:
	game.begin()
	while bands.size() < game.force.size():
		bands.append(pool[game.dice.randi_range(0, pool.size() - 1)])
	Settlers.spread(game, bands, pool)
	var order := game.out.duplicate()
	var first := game.dice.randi()
	for i in order.size():
		act(game, order[(first + i) % order.size()], bands)
	game.end()


## One band's season: a person's own, or what the style does.
static func act(game: Career, band: int, bands: Array) -> void:
	if not game.alive(band):
		return
	if bands[band] is Object:
		bands[band].act(game, band, bands)
		return
	var style: PackedFloat64Array = bands[band]
	var roams := game.roams(band)
	if roams and winters(game, band, style[WINTER]):
		game.go_home(band)
		return
	if roams:
		game.visit(band, target(game, band, style))
	if not resettle(game, band, bands) and not (roams and lodge(game, band, style[LEAST], bands)):
		if game.lodging[band] == Career.NOBODY and game.dice.randf() < style[RAID if roams else FEUD]:
			raid(game, band, prey(game, band), bands)
	if game.land[band] != Career.NOBODY:
		game.bring(band, style[BRING] * game.hoard[band])


## He goes to live at the best empty place he knows of here, if he would have it, and if he finds somebody there at the next best.
static func resettle(game: Career, band: int, bands: Array) -> bool:
	while true:
		var empty := Land.pick(game.known(band), true)
		if not takes(game, band, empty, bands):
			return false
		if game.settle(band, empty, "settled"):
			return true
	return false


## He asks to be let in where, by what he knows, his share would be worth most to him, if it is worth `least` a season to him.
static func lodge(game: Career, band: int, least: float, bands: Array) -> bool:
	var best := Career.NOBODY
	var most := 0.0
	for site: Array in game.known(band):
		if site[Land.HOLDER] != Land.EMPTY and site[Land.PEOPLE] < 1.0:
			var gain := joined(game, site[Land.LIVING], site[Land.PEOPLE], game.company * game.force[band], HORIZON, 0.0)[1] as float
			if gain > most:
				most = gain
				best = game.number_of(game.real(site))
	if best == Career.NOBODY or most / HORIZON < least:
		return false
	var offered := Settlers.offer(game, band, best)
	return offered[1] >= least and Settlers.lodge(game, band, best, offered[0], bands)


static func winters(game: Career, band: int, below: float) -> bool:
	var sound := game.fit[band] / game.best[band]
	if game.place[band] == Career.HOME:
		return sound < below
	return reach(game, band).is_empty() or minf(game.force[band], sound) < below


## The fuel a band has when it leaves the place it is at.
static func filled(game: Career, band: int) -> float:
	return minf(Career.TANK, game.fuel[band] + game.loot[band] / NewsRules.ENERGY_PRICE)


## Where a band may go: from there it could come home without another gain, so nobody is ever stranded.
static func reach(game: Career, band: int) -> PackedInt32Array:
	return Career.voyages.reach(game.place[band], filled(game, band))


## Of two planets drawn at random, of those within reach and the one he is on, the one that promises more.
static func target(game: Career, band: int, style: PackedFloat64Array) -> int:
	var near := reach(game, band)
	if game.place[band] != Career.HOME:
		near.append(game.place[band])
	var first := game.dice.randi_range(0, near.size() - 1)
	var one := near[first]
	var two := near[(first + game.dice.randi_range(mini(1, near.size() - 1), near.size() - 1)) % near.size()]
	return one if hopes(game, band, one, style) >= hopes(game, band, two, style) else two


## What a season there promises by the newest he knows, less the fuel: a raid on the richest, or land good enough for him.
static func hopes(game: Career, band: int, planet: int, style: PackedFloat64Array) -> float:
	var here := game.place[band]
	var told := game.told(game.band_books[band], planet, Career.NOBODY, [])
	var gain: float = game.slip(band) * game.take * maxf(promise, Land.most(told, false))
	var empty := Land.most(told, true)
	var room := own(game, band, empty, 0.0, style[BRING]) if empty > 0.0 else 0.0
	return maxf(gain, room if room >= style[LEAST] else 0.0) - (Career.voyages.ly[here][planet] * NewsRules.ENERGY_PRICE if planet != here else 0.0)


## What land that can yield `living` and has `people` would bring him a season, with his crew and money there.
static func own(game: Career, band: int, living: float, people: float, spend: float) -> float:
	return promises(game, living, minf(people + Land.manned(game.company * game.force[band], living), 1.0), game.hoard[band] + game.loot[band], spend)


## Whom he raids of those he knows here: the richest, one who pays counting for more as nothing can happen to him there.
static func prey(game: Career, band: int) -> Array:
	var best := []
	var most := 0.0
	for site: Array in game.known(band):
		var worth: float = 0.0 if site[Land.HOLDER] == Land.EMPTY else Land.yields(site)
		worth *= 1.0 if game.payers[band].has(site[Land.NUMBER]) else 1.0 / (1.0 + risk() * HORIZON)
		if worth > most:
			most = worth
			best = site
	return best


## He raids a holding, or takes what it pays, and hears its answer.
static func raid(game: Career, band: int, site: Array, bands: Array) -> void:
	if site.is_empty():
		return
	site = game.real(site)
	var pays: bool = game.payers[band].has(site[Land.NUMBER]) and site[Land.HOLDER] != Land.EMPTY
	if not pays:
		game.raid(band, site)
	if game.alive(band) and site[Land.HOLDER] != Land.EMPTY:
		answer(game, site, band, bands, pays)


## The raided does what is cheapest to him, and the next cheapest if the raider will not have what he is offered.
static func answer(game: Career, site: Array, band: int, bands: Array, pays: bool) -> void:
	var all := choices(game, site, band, pays)
	var holder: int = site[Land.HOLDER]
	game.payers[band].erase(site[Land.NUMBER])
	while true:
		var choice: Array = bands[holder].answers(game, site, band, all) if holder >= 0 and bands[holder] is Object else all[0]
		all.erase(choice)
		match choice[1]:
			"ignore":
				return
			"pay":
				game.payers[band][site[Land.NUMBER]] = true
				if pays:
					game.pay(band, site)
				return
			"strike":
				game.strike(site, band)
				return
			"find":
				if takes(game, band, choice[2], bands):
					game.settle(band, choice[2], "given")
					return
			"share":
				if takes(game, band, [site[Land.PLANET], choice[2], Land.EMPTY, Career.NOBODY, site[Land.CELL], site[Land.PEOPLE]], bands):
					game.divide(band, site, choice[2])
					return


## Whether he would have a place: for one who lives on land it must promise more than that does, for one who does not, enough.
static func takes(game: Career, band: int, site: Array, bands: Array) -> bool:
	if site.is_empty():
		return false
	if bands[band] is Object:
		return bands[band].takes(game, band, site)
	var style: PackedFloat64Array = bands[band]
	var least := style[LEAST]
	if game.land[band] != Career.NOBODY:
		var now := game.places[game.land[band]]
		if site[Land.LIVING] <= Land.yields(now):
			return false  # it could never bring more
		least = promises(game, now[Land.LIVING], now[Land.PEOPLE], game.hoard[band], style[BRING]) + 1e-9
	elif game.lodging[band] != Career.NOBODY:
		least = Settlers.kept(game, band) + 1e-9
	return own(game, band, site[Land.LIVING], site[Land.PEOPLE], style[BRING]) >= least


## What the raided may do, each with what it costs him over HORIZON seasons, the cheapest first: [cost, what, and the place or how
## much land he offers]. How surely the raider comes again he judges by how often he has come. One who asks for his pay is sure to. A raider
## without land would be raiding for as long as space lets him, and is content with land that promises as much.
static func choices(game: Career, site: Array, band: int, pays: bool) -> Array:
	var living := Land.yields(site)
	var came := visits(game, site, band)
	var again := 1.0 if pays else came / (came + 1.0)
	var all := [[again * Career.SLIP * Career.HARM * living * HORIZON, "ignore", 0], [Career.SLIP * game.take * living * HORIZON, "pay", 0]]
	var here := game.told(game.book_at(site[Land.NUMBER]), site[Land.PLANET], Career.NOBODY, game.around(site))
	var held := game.land[band]
	var his: float = Land.yields(game.places[held]) if held != Career.NOBODY else 0.0
	var gain: float = Career.SLIP * game.take * maxf(Land.most(here, false), living)
	if held == Career.NOBODY:
		gain *= sound(game, site[Land.PLANET]) / HORIZON
	var need := ENOUGH * maxf(gain / (Career.AWAY + risk() * HORIZON + 0.5 * Career.HARM), his)
	# giving away a place that is not his costs him nothing, and he offers no better one than will do for a crew without money
	var enough := here.filter(func(one: Array) -> bool: return one[Land.HOLDER] == Land.EMPTY and promises(game, one[Land.LIVING],
		Land.manned(game.company * game.force[band], one[Land.LIVING]), 0.0, 1.0) >= need)
	if not enough.is_empty():
		all.append([0.0, "find", enough.reduce(func(a: Array, b: Array) -> Array: return b if b[Land.LIVING] < a[Land.LIVING] else a)])
	if need < living / 2.0:
		all.append([need * HORIZON, "share", need / site[Land.PEOPLE]])
	# he strikes back only if the raider would then rather stay at home
	if held != Career.NOBODY and Career.SLIP * game.take * living < his * (Career.AWAY + risk() * HORIZON + Career.HARM):
		all.append([living * (Career.AWAY + risk() * HORIZON) - Career.SLIP * game.take * his, "strike", 0])
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return all


## How often a holding has been raided by a band, or he was beaten off.
static func visits(game: Career, site: Array, band: int) -> int:
	return game.deeds[band].filter(func(line: Array) -> bool:
		return line[Career.SITE] == site[Land.NUMBER] and line[Career.WHAT] in ["raid", "beaten"]).size()
