extends "res://scripts/core/lands.gd"
## The smallest game of a raider's career: bands out of a crowded home, Sol, and the planets of the real stars that voyages join
## to it (voyages.gd).
## A season is about half a year, as in sim_rules.gd: people visit each other, those without room set out for land, each band makes one visit or
## goes home, holdings bring in their living. Money is in seasons of the best holding's living. Who chooses is in career_bots.gd. Held by
## tests/check_career.gd and tests/check_settlers.gd.
## A planet is huge: no band is a match for one, good land on it does not run out, and nothing a band does wears it. What a band deals
## with is a holding, a place somebody lives. Only places somebody has dealt with are kept; a country nobody has seen is drawn when
## somebody comes to it. Land is worth at most what its soil and air allow, and yields what the people on it make.
## A band sets out with a full crew, fit, a full tank, no money and a new name. Nobody lends to it, and it can end. How many set out
## follows from what is known at home (_followers). One set of rules for all, persons too.
## Without weight a crew weakens, and only living under a planet's gravity, at home or on land, mends it.
## Every ship and every holding has a book of its own and goes by it, which with the places is in lands.gd. People without a ship and guests
## are in settlers.gd.

const NewsRules = preload("res://scripts/rules/news_rules.gd")

const SEASONS := 200
const LIFE := 60  ## the seasons over which a band's life is judged, and a person's lasts
const MOST := 100  ## living bands without land, for the computer's sake only
const TANK := 62.0  ## the light-years a ship has fuel for; every place sells it, at one price
const CREW_PRICE := 0.3  ## of a full crew, which is a force of 1
const OUTFIT := CREW_PRICE + TANK * NewsRules.ENERGY_PRICE  ## what a new band's crew and tank are worth
## Of exercises/land_and_ruin.py: the chance that a raid by a fit crew slips through; what it costs the raided and what the raider
## carries off, in parts of the holding's living in a season; and what a holder misses of his own by going.
const SLIP := 0.9
const HARM := 0.4
const TAKE := 0.3
const AWAY := 0.5
const LOSS := 0.25  ## the part of a fit crew that dies in a raid that does not slip through
## Crews of the space station, after about half a year without weight and with exercise: strength 8 to 17 % down in the mean of 37
## (English and others 2015, pubmed 26630197), and mostly back within a month; bone 2 to 9 % down, half of that back within nine months
## (Sibonga and others 2007, ntrs 20070032016), which is 0.37 a season; a year later the shin bones of most were still 1 to 2 % weaker
## (Gabel and others 2022, PMC9247070). So: the part of its fitness a crew loses in a season in space, the part of what is missing that a
## season under gravity gives back, which is as slow as bone, the slowest, and the part of each loss that never returns.
const WEAR := 0.125
const MEND := 0.35
const SCAR := 0.1
## The people of a crew as a part of those the best land can feed: a ship's company of sixty, as the Viking Ship Museum's longship has,
## beside the village of Land.FEEDS. What it costs to bring as many more, with what they need until the first
## harvest, is what it costs to send a crew out. How fast people grow in number where there is room, a season: settlers in North America
## about 3 % a year, immigration left out, as they doubled in some 25 years (Popular Science Monthly 48, 1895, after Franklin).
const CREW := 60.0 / Land.FEEDS
const PEOPLE_PRICE := OUTFIT / CREW
const GROWTH := 0.015
## A deed. SPENT is the cost of the refit after "home", and what was lost with a band after "dead", whose AMOUNT is what it had put by, which its
## kin keep: neither comes back into the game. SITE is the number of the place it is about.
## A band is "gone" when it leaves home, "forth" if it sets out from a holding. It has "settled" an empty place it found, was "given" one, or
## a "shared" part of a holding. People without a ship, WHO being FOLK, are "sent" from a full holding and have "founded" another, and they or
## a band are "let in" at one, or "went" from it: AMOUNT is then the part they keep of what they make.
enum { SEASON, WHAT, WHO, PLACE, AMOUNT, SPENT, SITE }
const LANDED: Array[String] = ["settled", "given", "shared"]
## The figures an experiment may change (tests/career_measures.gd).
var wear := WEAR:
	set(value):
		wear = value
		sounds.clear()
var take := TAKE
var price := PEOPLE_PRICE
var growth := GROWTH
var company := CREW
## The living bands in the order they set out. A band's number is its name, and no number is used twice.
var out: PackedInt32Array
## By band: crew, its fitness and the most that can still mend to, fuel, loot aboard, money safe, the planet it is at or HOME, the
## number of its holding or of the one it is let in at, what it had after LIFE seasons.
var force: PackedFloat64Array
var fit: PackedFloat64Array
var best: PackedFloat64Array
var fuel: PackedFloat64Array
var loot: PackedFloat64Array
var hoard: PackedFloat64Array
var place: PackedInt32Array
var land: PackedInt32Array
var lodging: PackedInt32Array
var worth: PackedFloat64Array
## By band: the places it has seen that have no number, and the numbers of the holdings that pay it.
var seen: Array[Array] = []
var payers: Array[Dictionary] = []
## By place: the part of this season's living that raids, or its holder's own, have cost it.
var missed := {}
## By full holding: the people born there that it cannot feed, until they are a crew. By place of folk: what they have put by. By place, the one
## its people came from.
var spare := {}
var purse := {}
var mothers := {}
## People on their way to land: {size, in crews' measure of people; mother, the place they left; origin, whose people they were first; planet and
## at, the cell they stand at; seen, the places they saw that may have no number; book; asked, the places that did not have them}.
var groups := []
## The deeds by band, and all as they were done. The second is for tests and tellers, nobody in the game reads it.
var deeds: Array[Array] = []
var history: Array[Array] = []
var sounds := {}  ## by planet, see outlook.gd: worked out once for a `wear`
var fuel_money := 0.0  ## what all have paid for fuel abroad; no deed tells of it

var _plains := 0
var _gains := 0.0  # loot brought home since people last set out


func _init(from_seed: int, of_bands: int = 0) -> void:
	super(from_seed)
	for band in of_bands:
		set_out()


static func _row(count: int, value: float) -> PackedFloat64Array:
	var row := PackedFloat64Array()
	row.resize(count)
	row.fill(value)
	return row


## All the places a band knows on the planet it is on, but its own.
func known(band: int) -> Array:
	return [] if place[band] == HOME else told(band_books[band], place[band], land[band], seen[band])


## A deed, for tellers and measures. Nobody in the game reads it, but for those of a raider and the raided, who remember them.
func write(what: String, who: int, at: int, amount: float = 0.0, spent: float = 0.0, site: int = NOBODY, date: int = season) -> void:
	var line := [date, what, who, at, amount, spent, site]
	if who >= 0:
		deeds[who].append(line)
	history.append(line)


## A band sets out: a stranger with a full crew, a full tank and no money, that knows what home does, or the holding its people come from.
## Returns its number.
func set_out(mother: int = NOBODY) -> int:
	var band := force.size()
	force.append(1.0)
	fit.append(1.0)
	best.append(1.0)
	fuel.append(TANK)
	loot.append(0.0)
	hoard.append(0.0)
	seen.append([])
	payers.append({})
	worth.append(0.0)
	place.append(HOME if mother == NOBODY else places[mother][Land.PLANET])
	land.append(NOBODY)
	lodging.append(NOBODY)
	deeds.append([])
	var book := home_book if mother == NOBODY else book_at(mother)
	_mark(book, band, mother != NOBODY)
	band_books.append(Books.copy(book))
	out.append(band)
	write("new" if mother == NOBODY else "forth", band, place[band], 0.0, 0.0, mother)
	return band


## How many set out by what home has heard since the last did: as many as the loot brought home would fit out, a fraction being a chance. If
## home knows of nobody abroad one goes all the same: nobody whom its book does not say is dead, at home, or on land.
func _followers() -> int:
	var many := int(_gains / OUTFIT + dice.randf())
	_gains = 0.0
	return many if many > 0 else int(not home_book[HOME].values().any(func(word: Array) -> bool: return word[Books.ROAMS]))


func begin() -> void:
	missed.clear()
	_words = 0
	_visits()
	for band in out:
		if lodging[band] != NOBODY:
			Books.meet(band_books[band], book_at(lodging[band]))
	var roaming := Array(out).filter(roams).size()
	for i in mini(_followers(), MOST - roaming):
		set_out()


func alive(band: int) -> bool:
	return band in out


## Whether a band lives neither on land of its own nor on another's.
func roams(band: int) -> bool:
	return land[band] == NOBODY and lodging[band] == NOBODY


## A raid did not slip through: the less fit the crew, the fewer get away. It is wiped out with a chance of what it then lacks of a full one.
## Those who caught it know.
func _lose(band: int, witness: Array) -> void:
	force[band] *= (1.0 - LOSS) * fit[band]
	if dice.randf() < 1.0 - force[band]:
		_die(band, witness)


func _die(band: int, witness: Array) -> void:
	_quit(band)
	_mark(witness, band, false)
	write("dead", band, place[band], hoard[band], loot[band])
	hoard[band] = 0.0
	loot[band] = 0.0
	out.remove_at(out.find(band))


## He leaves the land he lives on with his crew. Whoever else he brought there, or was born there, stays; on his own land they hold it.
func _quit(band: int) -> void:
	var number := maxi(land[band], lodging[band])
	if number == NOBODY:
		return
	var site := places[number]
	site[Land.PEOPLE] = maxf(site[Land.PEOPLE] - Land.manned(company * force[band], site[Land.LIVING]), 0.0)
	if lodging[band] != NOBODY:
		guests[number] = guests[number].filter(func(guest: Dictionary) -> bool: return guest.band != band)
		lodging[band] = NOBODY
	else:
		land[band] = NOBODY
		folk_books[number] = Books.copy(band_books[band])
		site[Land.HOLDER] = Land.FOLK
		_inhabit(site)
		_inherit(site)
	if site[Land.HOLDER] != Land.EMPTY:
		enter(book_at(number), site)
	enter(band_books[band], site)
	_mark(band_books[band], band, true)


## Where nobody is left but guests the land is theirs, a band's if there is one among them.
func _inherit(site: Array) -> void:
	var number: int = site[Land.NUMBER]
	var there: Array = guests.get(number, [])
	if site[Land.HOLDER] == Land.EMPTY:
		for what: Dictionary in [spare, purse]:
			what.erase(number)
	elif Land.yields(site) - yield_of(there) >= 1.0 / Land.FEEDS:
		return
	guests.erase(number)
	for guest: Dictionary in there:
		if guest.band != NOBODY and site[Land.HOLDER] == Land.FOLK:
			site[Land.HOLDER] = guest.band
			land[guest.band] = number
			lodging[guest.band] = NOBODY
			var others := there.filter(func(other: Dictionary) -> bool: return other.band != guest.band)
			if not others.is_empty():
				guests[number] = others


## Hires the `missing` part of a full crew, as far as `purse` goes. Returns the cost.
func _hire(band: int, missing: float, purse: float) -> float:
	var hire := minf(missing, maxf(purse, 0.0) / CREW_PRICE)
	force[band] += hire
	return hire * CREW_PRICE


## Fills the tank, as far as `purse` goes. Returns the cost.
func _fill(band: int, purse: float) -> float:
	var cost := minf((TANK - fuel[band]) * NewsRules.ENERGY_PRICE, purse)
	fuel[band] += cost / NewsRules.ENERGY_PRICE
	return cost


## The next voyage of the shortest way home. A stop is all a band does that season. At home loot is put by, then the tank and after it
## the crew are filled as far as his money goes. A band without the fuel to go out and come back breaks up.
## At home already it lives there for a season.
func go_home(band: int) -> void:
	if place[band] == HOME:
		_call(band)
		return
	_travel(band, voyages.homeward[place[band]])
	if place[band] != HOME:
		return
	var money := hoard[band] + loot[band]
	var refuel := _fill(band, money)
	var cost := minf(refuel + _hire(band, 1.0 - force[band], money - refuel), money)
	write("home", band, HOME, loot[band], cost)
	_gains += loot[band]
	_mark(home_book, band, false)
	hoard[band] = money - cost
	loot[band] = 0.0
	if voyages.reach(HOME, fuel[band]).is_empty():
		_die(band, home_book)


## He sails to a planet, or stays where he is, and sees a country there.
func visit(band: int, to: int) -> void:
	if to != place[band]:
		_travel(band, to)
	else:
		_call(band)
	_look(band)


## A voyage. Before it he fills the tank as far as his loot goes; at home he has none, and filled it
## when he came.
func _travel(band: int, to: int) -> void:
	var cost := _fill(band, loot[band])
	loot[band] -= cost
	fuel_money += cost
	fuel[band] -= voyages.ly[place[band]][to]
	if place[band] == HOME:
		write("gone", band, HOME)
		_mark(home_book, band, true)
		Books.read(band_books[band], home_book)
	place[band] = to
	_call(band)


## A ship calls at one holding of the planet it comes to or is on, or at home, and both hear what the other knows.
func _call(band: int) -> void:
	if place[band] == HOME:
		Books.meet(band_books[band], home_book)
		return
	var port := _port(place[band])
	if port != NOBODY:
		_talk(band, port)


## A band and who holds a place hear what the other knows.
func _talk(band: int, number: int) -> void:
	enter(book_at(number), places[number])
	if land[band] != NOBODY:
		enter(band_books[band], places[land[band]])
	Books.meet(band_books[band], book_at(number))


## The country round where he lands, another each time.
func _look(band: int) -> void:
	_plains += 1
	seen[band].append_array(country(place[band], Vector3i(_plains, 0, 0)))


## The chance of a crew to slip in and out.
func slip(band: int) -> float:
	return SLIP * fit[band]


## A raid on a holding, for `take` of what it yields. Who has land of his own is missed on it. Raider and raided speak, if he lives. Nothing
## comes of it if nobody lives there any more. Returns whether he slipped through.
func raid(band: int, site: Array) -> bool:
	number_of(site)
	_miss(land[band], AWAY)
	if site[Land.HOLDER] == Land.EMPTY:
		enter(band_books[band], site)
		return false
	var slips := dice.randf() < slip(band)
	if slips:
		loot[band] += take * Land.yields(site)
		_miss(site[Land.NUMBER], HARM)
		write("raid", band, site[Land.PLANET], take * Land.yields(site), 0.0, site[Land.NUMBER])
	else:
		write("beaten", band, site[Land.PLANET], 0.0, 0.0, site[Land.NUMBER])
		_lose(band, book_at(site[Land.NUMBER]))
	if alive(band):
		_talk(band, site[Land.NUMBER])
	return slips


## A holding loses a part of this season's living.
func _miss(number: int, part: float) -> void:
	if number != NOBODY:
		missed[number] = missed.get(number, 0.0) + part


## The raided goes to the raider's own holding in turn. Folk are not counted, so what they gain or lose by it is not either.
func strike(site: Array, band: int) -> void:
	var who: int = site[Land.HOLDER]
	var other := places[land[band]]
	_miss(site[Land.NUMBER], AWAY)
	if dice.randf() < (slip(who) if who != Land.FOLK else SLIP):
		_miss(land[band], HARM)
		if who != Land.FOLK:
			loot[who] += take * Land.yields(other)
		write("struck", band, other[Land.PLANET], HARM * Land.yields(other), 0.0, other[Land.NUMBER])
	elif who != Land.FOLK:
		write("beaten", who, other[Land.PLANET], 0.0, 0.0, other[Land.NUMBER])
		_lose(who, band_books[band])


## What a raid is worth to him beforehand, paid instead: nobody is hurt.
func pay(band: int, site: Array) -> void:
	var amount: float = SLIP * take * Land.yields(site)
	_miss(site[Land.NUMBER], SLIP * take)
	loot[band] += amount
	write("paid", band, site[Land.PLANET], amount, 0.0, site[Land.NUMBER])
	_talk(band, site[Land.NUMBER])


## He goes to live at a place he was told of with his crew; `how` is one of LANDED. What he had aboard is put by. If he finds somebody there he
## does not, and knows better. Returns whether he lives there.
func settle(band: int, told_of: Array, how: String) -> bool:
	var site := real(told_of)
	var number := number_of(site)
	if site[Land.HOLDER] != Land.EMPTY:
		_talk(band, number)
		return false
	_quit(band)
	site[Land.HOLDER] = band
	site[Land.PEOPLE] = minf(site[Land.PEOPLE] + Land.manned(company * force[band], site[Land.LIVING]), 1.0)
	land[band] = number
	come_ashore(band, site)
	write(how, band, site[Land.PLANET], site[Land.LIVING], 0.0, number)
	return true


## A band lives on land from now on.
func come_ashore(band: int, site: Array) -> void:
	hoard[band] += loot[band]
	loot[band] = 0.0
	seen[band] = around(site)
	payers[band] = {}
	_mark(band_books[band], band, false)
	sight(site)


## A part of a holding that can yield `living` becomes the band's, with its share of the people and the same country around it. Guests are
## divided like the rest; a crew among them has to go.
func divide(band: int, site: Array, living: float) -> void:
	var number: int = site[Land.NUMBER]
	for guest: Dictionary in guests.get(number, []).filter(func(one: Dictionary) -> bool: return one.band != NOBODY):
		leave(guest.band)
	var rest: float = 1.0 - living / site[Land.LIVING]
	site[Land.LIVING] -= living
	var part := [site[Land.PLANET], living, Land.EMPTY, NOBODY, site[Land.CELL], site[Land.PEOPLE]]
	parts[number_of(part)].append(number)
	parts[number].append(part[Land.NUMBER])
	for guest: Dictionary in guests.get(number, []):
		var other := guest.duplicate()
		other.yield *= 1.0 - rest
		guest.yield *= rest
		guests.get_or_add(part[Land.NUMBER], []).append(other)
	settle(band, part, "shared")
	for book: Array in [book_at(number), band_books[band]]:
		enter(book, site)
		enter(book, part)


## He spends up to `money` on bringing people to his land, who are there for the season's harvest.
func bring(band: int, money: float) -> void:
	var site := places[land[band]]
	var full: float = price * site[Land.LIVING]
	var cost := minf(minf(money, hoard[band]), full * (1.0 - site[Land.PEOPLE]))
	if cost <= 0.0:
		return
	hoard[band] -= cost
	site[Land.PEOPLE] = minf(site[Land.PEOPLE] + cost / full, 1.0)
	write("brought", band, site[Land.PLANET], cost, 0.0, site[Land.NUMBER])


## He gives up his land, or his lodging, and roams again.
func leave(band: int) -> void:
	var own := land[band] != NOBODY
	var number := maxi(land[band], lodging[band])
	_quit(band)
	write("left" if own else "went", band, place[band], 0.0, 0.0, number)


## The harvest, of what raids have left; then people grow in number, where there is room or, on full land, to be a crew that has to go.
func end() -> void:
	for site in places:
		var number: int = site[Land.NUMBER]
		var left := maxf(1.0 - missed.get(number, 0.0), 0.0)
		var own := (Land.yields(site) - owed(number)) * left
		if site[Land.HOLDER] >= 0:
			hoard[site[Land.HOLDER]] += own
		elif site[Land.HOLDER] == Land.FOLK:
			purse[number] = purse.get(number, 0.0) + own
		var grown := Land.grown(site[Land.PEOPLE], growth)
		for guest: Dictionary in guests.get(number, []):
			if guest.band != NOBODY:
				hoard[guest.band] += guest.share * guest.yield * left
			guest.yield *= grown / site[Land.PEOPLE]
		site[Land.PEOPLE] = grown
		if site[Land.HOLDER] != Land.EMPTY and (1.0 - grown) * site[Land.LIVING] * Land.FEEDS < 1.0:
			spare[number] = minf(spare.get(number, 0.0) + growth * site[Land.LIVING], company)
	for band in out:
		if roams(band) and place[band] != HOME:
			var worn := wear * fit[band]
			fit[band] -= worn
			best[band] -= SCAR * worn
		else:
			fit[band] += MEND * (best[band] - fit[band])
		if not roams(band):
			hoard[band] += loot[band]
			loot[band] = 0.0
	season += 1
	for band in out:
		if age(band) == LIFE:
			worth[band] = hoard[band] + loot[band]


## Seasons since a band set out.
func age(band: int) -> int:
	return season - deeds[band][0][SEASON]


## What a life of at most LIFE seasons was worth: what the band had then, or has, or had put by when it ended before.
func score(band: int) -> float:
	var last: Array = deeds[band][-1]
	if last[WHAT] == "dead" and last[SEASON] - deeds[band][0][SEASON] < LIFE:
		return last[AMOUNT]
	return worth[band] if age(band) >= LIFE else hoard[band] + loot[band]
