extends RefCounted
## All the places of the planets in career.gd, who lives there, and what everybody knows of them. A planet is a plain of places without end,
## drawn as they are seen; only those somebody has dealt with are kept. Every ship and every holding has a book of its own (books.gd), and
## goes by it. Held by tests/check_settlers.gd.

const Books = preload("res://scripts/core/books.gd")
const Land = preload("res://scripts/core/land.gd")
const Voyages = preload("res://scripts/core/voyages.gd")

const NOBODY := -1
const HOME := -1
## Of exercises/land_and_ruin.py: the part of places that are worth more than half the best, and how many places a country has, as many of
## its hundred as can be seen from one.
const GOOD := 0.2
const COUNTRY := 4
const HELD := 0.5  ## the chance that somebody lives at a place: about as in the middle of that exercise's run
const BESIDE: Array[Vector3i] = [Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

static var voyages := Voyages.new()
static var planets := voyages.names.size() - 1  # how many; a planet's number is its place in voyages.gd

var dice := RandomNumberGenerator.new()
var season := 0
## Every place somebody has dealt with by its number, the same by planet, and how each was when it got its number, as a word in a book.
var places: Array[Array] = []
var sites: Array[Array] = []
var first: Array[Array] = []
## By planet, every place there is by where it is. Where a ship lands is far from everywhere else, a plain of its own, the vector's x; a plain
## has no end. The country round a place is the COUNTRY cells beside it, so neighbours have the same places between them.
var cells: Array[Dictionary] = []
## By place: the places cut out of it, or it was cut from.
var parts: Array[PackedInt32Array] = []
var home_book: Array
var band_books: Array[Array] = []
var folk_books := {}  # by place that folk hold
## By place, those let in to live on it: {yield, what their work brings a season; share, the part of it they keep, the rest being his who holds the
## place; origin; band, or NOBODY}.
var guests := {}

var _words := 0  # written this season


func _init(from_seed: int) -> void:
	dice.seed = from_seed
	for at in planets + 1:
		sites.append([])
		cells.append({})
	home_book = Books.blank(planets + 1)


## A place nobody has dealt with yet.
func _draw(planet: int, cell: Vector3i) -> Array:
	var living := pow(dice.randf(), log(0.5) / log(1.0 - GOOD))
	var held := dice.randf() < HELD
	return _inhabit([planet, living, Land.FOLK, NOBODY, cell, float(held)])


## Folk hold a place if at least one of them is there; else it is empty.
func _inhabit(site: Array) -> Array:
	if not Land.peopled(site):
		site[Land.PEOPLE] = 0.0
		site[Land.HOLDER] = Land.EMPTY
	return site


## The country round a cell of a planet.
func country(planet: int, cell: Vector3i) -> Array:
	return BESIDE.map(func(step: Vector3i) -> Array:
		if cell + step not in cells[planet]:
			cells[planet][cell + step] = _draw(planet, cell + step)
		return cells[planet][cell + step])


func around(site: Array) -> Array:
	return country(site[Land.PLANET], site[Land.CELL])


## How many steps it is overland from cell to cell; there is no way to another plain.
static func overland(one: Vector3i, other: Vector3i) -> int:
	var way := one - other
	return absi(way.y) + absi(way.z) if way.x == 0 else 100000


## Gives a place its number, if it has none. Folk who live there have a book from then on.
func number_of(site: Array) -> int:
	if site[Land.NUMBER] == NOBODY:
		site[Land.NUMBER] = places.size()
		places.append(site)
		sites[site[Land.PLANET]].append(site)
		parts.append(PackedInt32Array())
		first.append(_word(site))
		if site[Land.HOLDER] == Land.FOLK:
			folk_books[site[Land.NUMBER]] = Books.blank(planets + 1)
			sight(site)
	return site[Land.NUMBER]


func _word(site: Array) -> Array:
	_words += 1
	return [season * Books.DAY + _words, site[Land.HOLDER], site[Land.LIVING], site[Land.PEOPLE]]


## Somebody sees how it is at a place that has a number, or who lives there tells.
func enter(book: Array, site: Array) -> void:
	Books.write(book, site[Land.PLANET], site[Land.NUMBER], _word(site))


func _mark(book: Array, band: int, roams: bool) -> void:
	_words += 1
	Books.write(book, planets, band, [season * Books.DAY + _words, roams])


## Who lives at a place knows how it is there, and sees whether somebody lives beside it.
func sight(site: Array) -> void:
	for other: Array in [site] + around(site):
		if other[Land.NUMBER] != NOBODY:
			enter(book_at(site[Land.NUMBER]), other)


## The book of who holds a place.
func book_at(number: int) -> Array:
	var holder: int = places[number][Land.HOLDER]
	return band_books[holder] if holder >= 0 else folk_books[number]


## What somebody knows of the places on a planet, as such places, but for one: what his book says, and what he saw of `those`, places that may
## have had no number then.
func told(book: Array, planet: int, but: int, those: Array) -> Array:
	var all := []
	for number: int in book[planet]:
		if number != but:
			all.append(_as_told(number, book[planet][number]))
	for site: Array in those:
		var number: int = site[Land.NUMBER]
		if site[Land.PLANET] == planet and number == NOBODY:
			all.append(site)
		elif site[Land.PLANET] == planet and number != but and number not in book[planet]:
			all.append(_as_told(number, first[number]))
	return all


func _as_told(number: int, word: Array) -> Array:
	return [places[number][Land.PLANET], word[Books.LIVING], word[Books.HOLDER], number, places[number][Land.CELL], word[Books.PEOPLE]]


## The place itself, of one that somebody was told of.
func real(site: Array) -> Array:
	return site if site[Land.NUMBER] == NOBODY else places[site[Land.NUMBER]]


## Those who live on a planet a ship may call at: any one.
func _port(planet: int) -> int:
	var all := sites[planet].filter(func(site: Array) -> bool: return site[Land.HOLDER] != Land.EMPTY)
	return NOBODY if all.is_empty() else all[dice.randi_range(0, all.size() - 1)][Land.NUMBER]


## Between planets one voyage apart people visit the less the more jumps it takes, and call at one holding. On a planet the same rule holds
## for holdings, a step being from one to another in its country: up to JUMPS steps, the less the more steps. Who lives in sight of a place
## sees too when nobody does. All set out at the end of the last season, so with them news moves one voyage or visit a season.
func _visits() -> void:
	var pairs := []
	for from in range(HOME, planets):
		for to in voyages.near[from]:
			if to > from and dice.randf() < 1.0 / voyages.jumps[from][to]:
				var one := NOBODY if from == HOME else _port(from)
				var two := _port(to)
				if two != NOBODY and (from == HOME or one != NOBODY):
					pairs.append([one, two])
	var steps := _steps()
	for number in places.size():
		if places[number][Land.HOLDER] == Land.EMPTY:
			continue
		var seen_here := {number: _word(places[number])}
		var within := _within(steps, number)
		for other: int in within:
			var many: int = within[other]
			if places[other][Land.HOLDER] == Land.EMPTY:
				if many == 1:
					seen_here[other] = _word(places[other])
			elif other > number and dice.randf() < 1.0 / many:
				pairs.append([number, other])
		var book := book_at(number)
		book[places[number][Land.PLANET]] = book[places[number][Land.PLANET]].merged(seen_here, true)
	var book_of := func(number: int) -> Array: return home_book if number == NOBODY else book_at(number)
	var old := {}
	for pair: Array in pairs:
		for number: int in pair:
			if number not in old:
				old[number] = Books.copy(book_of.call(number))
	for pair: Array in pairs:
		Books.meet(book_of.call(pair[0]), book_of.call(pair[1]), old[pair[0]], old[pair[1]])


## By place, the places a step away.
func _steps() -> Array:
	var steps := parts.map(func(near: PackedInt32Array) -> Array: return Array(near))
	for site in places:
		for step in BESIDE:
			var other: Array = cells[site[Land.PLANET]].get(site[Land.CELL] + step, [])
			if not other.is_empty() and other[Land.NUMBER] != NOBODY:
				steps[site[Land.NUMBER]].append(other[Land.NUMBER])
				steps[other[Land.NUMBER]].append(site[Land.NUMBER])
	return steps


## The places up to JUMPS steps away, and how many.
static func _within(steps: Array, from: int) -> Dictionary:
	var found := {from: 0}
	var last := [from]
	for step in Voyages.JUMPS:
		var next := []
		for at: int in last:
			for to: int in steps[at]:
				if to not in found:
					found[to] = step + 1
					next.append(to)
		last = next
	found.erase(from)
	return found


## What of the yield of a place belongs to its guests.
func owed(number: int) -> float:
	return guests.get(number, []).reduce(func(sum: float, guest: Dictionary) -> float: return sum + guest.share * guest.yield, 0.0)


static func yield_of(of: Array) -> float:
	return of.reduce(func(sum: float, guest: Dictionary) -> float: return sum + guest.yield, 0.0)
