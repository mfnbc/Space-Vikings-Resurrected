extends RefCounted
## The smallest game of a raider's career: bands out of a crowded home, Sol, and the planets of the real stars that voyages join
## to it (voyages.gd).
## A season is about half a year, as in sim_rules.gd: ordinary ships arrive, each band makes one visit or goes home, holdings bring in
## their living. Money is in seasons of the best holding's living. Who chooses is in career_bots.gd. Held by tests/check_career.gd.
## A planet is huge: no band is a match for one, good land on it does not run out, and nothing a band does wears it. What a band deals
## with is a holding, a place somebody lives. Only holdings bands have dealt with are kept; a country nobody has seen is drawn when
## somebody comes to it.
## A band sets out with a full crew, fit, a full tank, no money and a new name. Nobody lends to it, and it can end. How many set out
## follows from what is known at home (_followers). One set of rules for all, persons too.
## Without weight a crew weakens, and only living under a planet's gravity, at home or on land of its own, mends it.
## What is known: each place writes what happens there in its own ledger, a line a deed, and no line ever changes. What a place
## knows of the others changes only when a ship arrives, which brings all that was known where it came from. So a place
## knows an unbroken run of each ledger from its first line, and its book need only say how many lines. A ship knows what
## the place it is at knows, until it leaves and when it has arrived. A band knows besides the countries it has seen itself.

const NewsRules = preload("res://scripts/rules/news_rules.gd")
const Voyages = preload("res://scripts/core/voyages.gd")

const SEASONS := 200
const LIFE := 60  ## the seasons over which a band's life is judged, and a person's lasts
const MOST := 100  ## living bands without land, for the computer's sake only
const NOBODY := -1
const HOME := -1
const TANK := 62.0  ## the light-years a ship has fuel for; every place sells it, at one price
const CREW_PRICE := 0.3  ## of a full crew, which is a force of 1
const OUTFIT := CREW_PRICE + TANK * NewsRules.ENERGY_PRICE  ## what a new band's crew and tank are worth
## Of exercises/land_and_ruin.py: the part of places that are worth more than half the best; how many places a country has, as many of
## its hundred as can be seen from one; the chance that a raid by a fit crew slips through; what it costs the raided and what the raider
## carries off, in parts of the holding's living in a season; and what a holder misses of his own by going.
const GOOD := 0.2
const COUNTRY := 4
const SLIP := 0.9
const HARM := 0.4
const TAKE := 0.3
const AWAY := 0.5
const HELD := 0.5  ## the chance that somebody lives at a place: about as in the middle of that exercise's run
const LOSS := 0.25  ## the part of a fit crew that dies in a raid that does not slip through
## As crews of space stations have fared, roughly: half a year without weight takes 10 to 20 % of their strength though they train; back
## on the ground about half of the bone lost is there again after nine months, which is 0.37 a season, and some of it not after years.
## So: the part of its fitness a crew loses in a season in space, the part of what is missing that a season under gravity gives back,
## and the part of each loss that never returns.
const WEAR := 0.15
const MEND := 0.35
const SCAR := 0.1
## A line of a ledger. SPENT is the cost of the refit after "home", and what was lost with a band after "dead", whose AMOUNT is what
## it had put by, which its kin keep: neither comes back into the game. SITE is the number of the holding it is about. RICHEST and ROOM
## are the best living of the holdings and of the empty places the planet knows of after the deed, LINE its number in the ledger.
## A band is "gone" when it leaves home. It has "settled" an empty place it found, was "given" one, or a "shared" part of a holding.
enum { SEASON, WHAT, WHO, PLACE, AMOUNT, SPENT, SITE, RICHEST, ROOM, LINE }
## A place on a planet: which planet, the living it yields in a season, who holds it (a band's number, FOLK or EMPTY), its number once
## a band has dealt with it, and the country around it once somebody who lives there has looked, a list of such places.
enum { PLANET, LIVING, HOLDER, NUMBER, AROUND }
const FOLK := -1
const EMPTY := -2
const LANDED: Array[String] = ["settled", "given", "shared"]

static var voyages := Voyages.new()
static var planets := voyages.names.size() - 1  # how many; a planet's number is its place in voyages.gd

## The figures an experiment may change (tests/career_measures.gd).
var wear := WEAR
var take := TAKE
var dice := RandomNumberGenerator.new()
var season := 0
## The living bands in the order they set out. A band's number is its name, and no number is used twice.
var out: PackedInt32Array
## By band: crew, its fitness and the most that can still mend to, fuel, loot aboard, money safe, the planet it is at or HOME, the
## number of its holding, the part of this season's living it has missed, what it had after LIFE seasons.
var force: PackedFloat64Array
var fit: PackedFloat64Array
var best: PackedFloat64Array
var fuel: PackedFloat64Array
var loot: PackedFloat64Array
var hoard: PackedFloat64Array
var place: PackedInt32Array
var land: PackedInt32Array
var missed: PackedFloat64Array
var worth: PackedFloat64Array
## By band: the places it has seen that have no number, and the numbers of the holdings that pay it.
var seen: Array[Array] = []
var payers: Array[Dictionary] = []
## Every place a band has dealt with by its number, and the same by planet.
var places: Array[Array] = []
var sites: Array[Array] = []
## By place, HOME last: its ledger, which all know to begin with nothing done, and its book, how many lines of each ledger it knows.
var ledgers: Array[Array] = []
var books: Array[PackedInt32Array] = []
## The same lines by band, and all as they were written. The second is for tests and tellers, nobody in the game reads it.
var deeds: Array[Array] = []
var history: Array[Array] = []
var fuel_money := 0.0  ## what all have paid for fuel abroad; no line tells of it

var _heard: PackedInt32Array  # home's book when people last set out


func _init(from_seed: int, of_bands: int = 0) -> void:
	dice.seed = from_seed
	for at in planets + 1:
		sites.append([])
		ledgers.append([[0, "", NOBODY, at, 0.0, 0.0, NOBODY, 0.0, 0.0, 0]])
		books.append(PackedInt32Array(Array(_row(planets + 1, 1.0))))
	_heard = books[HOME].duplicate()
	for band in of_bands:
		set_out()


static func _row(count: int, value: float) -> PackedFloat64Array:
	var row := PackedFloat64Array()
	row.resize(count)
	row.fill(value)
	return row


## A place nobody has dealt with yet.
func _draw(planet: int) -> Array:
	return [planet, pow(dice.randf(), log(0.5) / log(1.0 - GOOD)), FOLK if dice.randf() < HELD else EMPTY, NOBODY, []]


func _country(planet: int) -> Array:
	return range(COUNTRY).map(func(_i: int) -> Array: return _draw(planet))


## The country around a holding, which those who live there know.
func around(site: Array) -> Array:
	if site[AROUND].is_empty():
		site[AROUND] = _country(site[PLANET])
	return site[AROUND]


## Gives a place its number, if it has none.
func _number(site: Array) -> int:
	if site[NUMBER] == NOBODY:
		site[NUMBER] = places.size()
		places.append(site)
		sites[site[PLANET]].append(site)
	return site[NUMBER]


## All the places a band knows on the planet it is on, but its own: those the planet's ledger tells of, the country it has seen, and the country
## around its holding.
func known(band: int) -> Array:
	var here := place[band]
	var own := land[band]
	var fresh := seen[band] + (around(places[own]) if own != NOBODY else [])
	return sites[here].filter(func(site: Array) -> bool: return site[NUMBER] != own) + fresh.filter(
		func(site: Array) -> bool: return site[NUMBER] == NOBODY and site[PLANET] == here)


## The best of the empty places among `of`, or of the holdings, or [] if there is none.
static func pick(of: Array, empty: bool) -> Array:
	var found := []
	for site: Array in of:
		if (site[HOLDER] == EMPTY) == empty and (found.is_empty() or site[LIVING] > found[LIVING]):
			found = site
	return found


static func _most(of: Array, empty: bool) -> float:
	var found := pick(of, empty)
	return 0.0 if found.is_empty() else found[LIVING]


## Writes a deed into the ledger of the place where it was done, as it left the place.
func write(what: String, who: int, at: int, amount: float = 0.0, spent: float = 0.0, site: int = NOBODY, date: int = season) -> void:
	var line := [date, what, who, at, amount, spent, site, _most(sites[at], false), _most(sites[at], true), ledgers[at].size()]
	ledgers[at].append(line)
	books[at][at] += 1
	deeds[who].append(line)
	history.append(line)


## A ship that knew `book` arrives: the place takes the lines it lacks.
func _bring(book: PackedInt32Array, to: int) -> void:
	for at in book.size():
		books[to][at] = maxi(books[to][at], book[at])


## Between places one voyage apart people visit the less the more jumps it takes. All these ships set out at the end of the last season, so
## with them news moves one voyage a season.
func _visits() -> void:
	var before := books.map(func(book: PackedInt32Array) -> PackedInt32Array: return book.duplicate())
	for from in range(HOME, planets):
		for to in voyages.near[from]:
			if to > from and dice.randf() < 1.0 / voyages.jumps[from][to]:
				_bring(before[from], to)
				_bring(before[to], from)


## The newest line known at a place about a planet.
func newest(at: int, planet: int) -> Array:
	return ledgers[planet][books[at][planet] - 1]


## The lines a place knows that are not in the older book `old`.
func _since(old: PackedInt32Array, at: int) -> Array:
	var lines := []
	for from in old.size():
		if books[at][from] > old[from]:
			lines.append_array(ledgers[from].slice(old[from], books[at][from]))
	return lines


## A band sets out: a stranger with a full crew, a full tank and no money, that knows what home does. Returns its number.
func set_out() -> int:
	var band := force.size()
	force.append(1.0)
	fit.append(1.0)
	best.append(1.0)
	fuel.append(TANK)
	loot.append(0.0)
	hoard.append(0.0)
	missed.append(0.0)
	seen.append([])
	payers.append({})
	worth.append(0.0)
	place.append(HOME)
	land.append(NOBODY)
	deeds.append([])
	out.append(band)
	write("new", band, HOME)
	return band


## How many set out by what home has heard since the last did: as many as the loot brought home would fit out, a fraction being a chance. If
## home knows of nobody abroad one goes all the same: nobody whom its book does not say is dead, at home, or on land of his own.
func _followers() -> int:
	var gains := 0.0
	for line: Array in _since(_heard, HOME):
		gains += _gain(line)
	_heard = books[HOME].duplicate()
	var many := int(gains / OUTFIT + dice.randf())
	return many if many > 0 else int(not range(force.size()).any(_abroad))


## Land feeds who lives on it and sends nothing home.
func _gain(line: Array) -> float:
	return line[AMOUNT] if line[WHAT] == "home" else 0.0


## His newest line that tells where he lives decides, of those known at home.
func _abroad(who: int) -> bool:
	for i in range(deeds[who].size() - 1, -1, -1):
		var line: Array = deeds[who][i]
		if line[LINE] >= books[HOME][line[PLACE]]:
			continue
		if line[WHAT] in ["gone", "left"]:
			return true
		if line[WHAT] in LANDED or line[WHAT] in ["new", "home", "dead"]:
			return false
	return false


func begin() -> void:
	missed.fill(0.0)
	_visits()
	var roaming := Array(out).filter(func(band: int) -> bool: return land[band] == NOBODY).size()
	for i in mini(_followers(), MOST - roaming):
		set_out()


func alive(band: int) -> bool:
	return band in out


## A raid did not slip through: the less fit the crew, the fewer get away. It is wiped out with a chance of what it then lacks of a full one.
func _lose(band: int) -> void:
	force[band] *= (1.0 - LOSS) * fit[band]
	if dice.randf() < 1.0 - force[band]:
		_die(band)


## His land falls empty.
func _die(band: int) -> void:
	_quit(band)
	write("dead", band, place[band], hoard[band], loot[band])
	hoard[band] = 0.0
	loot[band] = 0.0
	out.remove_at(out.find(band))


func _quit(band: int) -> void:
	if land[band] != NOBODY:
		places[land[band]][HOLDER] = EMPTY
		land[band] = NOBODY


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
		return
	_travel(band, voyages.homeward[place[band]])
	if place[band] != HOME:
		return
	var purse := hoard[band] + loot[band]
	var refuel := _fill(band, purse)
	var cost := minf(refuel + _hire(band, 1.0 - force[band], purse - refuel), purse)
	write("home", band, HOME, loot[band], cost)
	hoard[band] = purse - cost
	loot[band] = 0.0
	if voyages.reach(HOME, fuel[band]).is_empty():
		_die(band)


## He sails to a planet, or stays where he is, and sees a country there.
func visit(band: int, to: int) -> void:
	if to != place[band]:
		_travel(band, to)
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
	_bring(books[place[band]], to)
	place[band] = to


## Another country of the planet it is on, or the first.
func _look(band: int) -> void:
	seen[band].append_array(_country(place[band]))


## The chance of a crew to slip in and out.
func slip(band: int) -> float:
	return SLIP * fit[band]


## A raid on a holding, for `take` of its living. Who has land of his own is missed on it. Returns whether he slipped through.
func raid(band: int, site: Array) -> bool:
	_number(site)
	_miss(band, AWAY)
	if dice.randf() < slip(band):
		loot[band] += take * site[LIVING]
		_miss(site[HOLDER], HARM)
		write("raid", band, site[PLANET], take * site[LIVING], 0.0, site[NUMBER])
		return true
	write("beaten", band, site[PLANET], 0.0, 0.0, site[NUMBER])
	_lose(band)
	return false


## Loses a holder a part of this season's living.
func _miss(holder: int, part: float) -> void:
	if holder >= 0 and land[holder] != NOBODY:
		missed[holder] += part


## The raided goes to the raider's own holding in turn. Folk are not counted, so what they gain or lose by it is not either.
func strike(site: Array, band: int) -> void:
	var who: int = site[HOLDER]
	var other := places[land[band]]
	_miss(who, AWAY)
	if dice.randf() < (slip(who) if who != FOLK else SLIP):
		_miss(band, HARM)
		if who != FOLK:
			loot[who] += take * other[LIVING]
		write("struck", band, other[PLANET], HARM * other[LIVING], 0.0, other[NUMBER])
	elif who != FOLK:
		write("beaten", who, other[PLANET], 0.0, 0.0, other[NUMBER])
		_lose(who)


## What a raid is worth to him beforehand, paid instead: nobody is hurt.
func pay(band: int, site: Array) -> void:
	var amount: float = SLIP * take * site[LIVING]
	_miss(site[HOLDER], SLIP * take)
	loot[band] += amount
	write("paid", band, site[PLANET], amount, 0.0, site[NUMBER])


## He lives there from now on; `how` is one of LANDED. What he had aboard is put by.
func settle(band: int, site: Array, how: String) -> void:
	_quit(band)
	site[HOLDER] = band
	land[band] = _number(site)
	seen[band] = []
	payers[band] = {}
	write(how, band, site[PLANET], site[LIVING], 0.0, site[NUMBER])


## A part of a holding, worth `living`, becomes the band's, with the same country around it.
func divide(band: int, site: Array, living: float) -> void:
	site[LIVING] -= living
	settle(band, [site[PLANET], living, EMPTY, NOBODY, around(site)], "shared")


## He gives up his land and roams again.
func leave(band: int) -> void:
	var site := land[band]
	_quit(band)
	write("left", band, place[band], 0.0, 0.0, site)


func end() -> void:
	for band in out:
		if land[band] != NOBODY:
			hoard[band] += places[land[band]][LIVING] * maxf(1.0 - missed[band], 0.0) + loot[band]
			loot[band] = 0.0
		if land[band] == NOBODY and place[band] != HOME:
			var worn := wear * fit[band]
			fit[band] -= worn
			best[band] -= SCAR * worn
		else:
			fit[band] += MEND * (best[band] - fit[band])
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
