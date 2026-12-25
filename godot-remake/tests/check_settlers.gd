extends Node
## Holds scripts/core/lands.gd, books.gd, outlook.gd and settlers.gd: what everybody knows and from whom, and what people do who need land.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_settlers.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Books = preload("res://scripts/core/books.gd")
const Career = preload("res://scripts/core/career.gd")
const Land = preload("res://scripts/core/land.gd")
const Outlook = preload("res://scripts/core/outlook.gd")
const Settlers = preload("res://scripts/core/settlers.gd")
const Worlds = preload("res://tests/check_career.gd")

const TRIES := 2000
const QUIET: PackedFloat64Array = [2.0, 0.0, 0.0, 0.0, 0.0]


## A game that keeps every word that was ever written, and of which place.
class Heard:
	extends Career
	var words := {}

	func _word(site: Array) -> Array:
		var word := super(site)
		words[word] = site[Land.NUMBER]
		return word


## A person who holds land and lets nobody in, or everybody.
class Host:
	extends RefCounted
	var says := false
	var asked := []

	func _init(of: bool) -> void:
		says = of

	func lets(_game: Career, _band: int, what: Dictionary) -> bool:
		asked.append(what)
		return says


var _bad := 0
var _checked := 0


func _ready() -> void:
	_plain()
	_books()
	_visits()
	_true()
	_set_out()
	_taken()
	_let_in()
	_terms()
	_harvest()
	_guests()
	_lodgers()
	_ships()
	_sound()
	print("settlers: %d checked, %d wrong" % [_checked, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func _near(what: String, got: float, want: float, tolerance: float = 1e-9) -> void:
	_checked += 1
	if absf(got - want) > tolerance:
		_bad += 1
		print("WRONG %s: got %.9f, want %.9f" % [what, got, want])


func _is(what: String, ok: bool) -> void:
	_checked += 1
	if not ok:
		_bad += 1
		print("WRONG ", what)


## A place `right` steps to the right on the plain of `from`, with nothing worth having round it that is not there already.
func _beside(game: Career, from: Array, right: int, living: float, holder: int, people: float = -1.0) -> Array:
	var cell: Vector3i = from[Land.CELL] + Vector3i(0, right, 0)
	var site := [from[Land.PLANET], living, holder, Career.NOBODY, cell, people if people >= 0.0 else float(holder != Land.EMPTY)]
	game.cells[site[Land.PLANET]][cell] = site
	for step in Career.BESIDE:
		if cell + step not in game.cells[site[Land.PLANET]]:
			game.cells[site[Land.PLANET]][cell + step] = [site[Land.PLANET], 1e-9, Land.EMPTY, Career.NOBODY, cell + step, 0.0]
	game.number_of(site)
	return site


func _still(from_seed: int) -> Career:
	var game := Career.new(from_seed)
	game.growth = 0.0
	return game


## Neighbours have the place between them in common. Whoever lands sees a plain nobody has been to.
func _plain() -> void:
	var game := Career.new(1, 2)
	var site := Worlds._site(game, 0.5)
	var next: Array = game.around(site)[0]
	var beyond := game.around(next)
	_is("each is beside the other", beyond.any(func(one: Array) -> bool: return is_same(one, site)))
	var second: Array = game.around(beyond.filter(func(one: Array) -> bool: return not is_same(one, site))[0])
	_is("and the same place whoever looks", second.any(func(one: Array) -> bool: return is_same(one, next)))
	for band in 2:
		game._travel(band, 7)
		game._look(band)
	_is("two landings, two plains", game.seen[0][0][Land.CELL].x != game.seen[1][0][Land.CELL].x)
	_is("steps", Career.overland(Vector3i(1, 2, 3), Vector3i(1, 0, 4)) == 3 and Career.overland(Vector3i(1, 0, 0), Vector3i(2, 0, 0)) > 1000)


## The newer word counts, whoever tells it, and what one writes afterwards the other does not know.
func _books() -> void:
	var one := Books.blank(2)
	var two := Books.blank(2)
	Books.write(one, 0, 5, [3, -1, 0.5, 1.0])
	Books.write(two, 0, 5, [7, -2, 0.5, 0.0])
	Books.write(two, 1, 6, [2, -1, 0.1, 1.0])
	var old := Books.copy(one)
	Books.read(two, one)
	_is("an older word changes nothing", two[0][5][0] == 7)
	Books.meet(one, two)
	_is("both know the newest of all", one == two and one[0][5][0] == 7 and one[1].has(6))
	_is("a copy stays what it was", old[0][5][0] == 3 and old[1].is_empty())
	Books.write(one, 1, 9, [8, -1, 0.1, 1.0])
	_is("nor does one read the other's mind", not two[1].has(9))


## Holdings visit as planets do: always the next, one season in two or three those 2 or 3 steps off, never one 5 steps off. News goes on
## from who was visited a season later at the earliest. The way goes by places somebody has dealt with.
func _visits() -> void:
	var met := [0, 0, 0, 0]
	for i in TRIES:
		var game := Career.new(i)
		var first := Worlds._site(game, 0.5)
		var all := [1, 2, 3, 5].map(func(steps: int) -> Array: return _beside(game, first, steps, 0.5, Land.FOLK))
		_beside(game, first, 4, 1e-9, Land.EMPTY)
		for site: Array in [first] + all:
			game.folk_books[site[Land.NUMBER]] = Books.blank(Career.planets + 1)
		game._visits()
		var book := game.book_at(first[Land.NUMBER])
		for k in 4:
			met[k] += int(book[7].has(all[k][Land.NUMBER]))
		for season in 12:
			game._visits()
		_is("in the end all know of all", game.book_at(first[Land.NUMBER])[7].has(all[3][Land.NUMBER]))
	_near("the next", met[0] / float(TRIES), 1.0)
	_near("two steps", met[1] / float(TRIES), 0.5, 0.04)
	_near("three", met[2] / float(TRIES), 1.0 / 3.0, 0.04)
	_near("five", met[3], 0.0)


## Nothing is in any book that was not so when it was written, and nobody's own land is missing from his.
func _true() -> void:
	for i in 6:
		var game := Heard.new(i)
		var bands := []
		var pool := [PackedFloat64Array([0.2, 0.5, 0.2, 0.5, 0.8]), PackedFloat64Array([0.4, 1.0, 0.0, 0.3, 0.5])]
		while game.season < 80:
			Bots.play_season(game, bands, pool)
		for book: Array in [game.home_book] + game.band_books + game.folk_books.values():
			for planet in Career.planets:
				for number: int in book[planet]:
					_is("it was so once", game.words.get(book[planet][number], -1) == number)
		for site in game.places:
			if site[Land.HOLDER] != Land.EMPTY:
				_is("he knows his land", game.book_at(site[Land.NUMBER])[site[Land.PLANET]].has(site[Land.NUMBER]))


## A holding is full: its people grow all the same, and when they are a crew they go to the best empty land their book tells of, seasons on
## the way counted. The holding is no less for it. The people of a holding with room stay.
func _set_out() -> void:
	var game := Career.new(1)
	var full := Worlds._site(game, 0.8)
	var thin := Worlds._site(game, 0.8, Land.FOLK, [], 0.5)
	for season in 9:
		game.end()
	_near("nine seasons of 0.015 of 0.8", game.spare[full[Land.NUMBER]], minf(9 * 0.012, 0.1))
	_is("where there is room they are as many more", not game.spare.has(thin[Land.NUMBER]) and thin[Land.PEOPLE] > 0.5)
	game = Career.new(1)
	full = Worlds._site(game, 0.8)
	var near := _beside(game, full, 4, 0.5, Land.EMPTY)
	var far := _beside(game, full, 8, 0.55, Land.EMPTY)
	var unknown := _beside(game, full, -4, 0.9, Land.EMPTY)
	for site: Array in [near, far]:
		game.enter(game.book_at(full[Land.NUMBER]), site)
	game.spare[full[Land.NUMBER]] = 0.05
	Settlers.spread(game, [], [])
	_is("half a crew does not go", game.groups.is_empty() and near[Land.HOLDER] == Land.EMPTY)
	game.spare[full[Land.NUMBER]] = 0.1
	Settlers.spread(game, [], [])
	_is("they live there now, by their book", near[Land.HOLDER] == Land.FOLK and far[Land.HOLDER] == Land.EMPTY and unknown[Land.HOLDER] == Land.EMPTY)
	_near("a crew of them", Land.yields(near), 0.1)
	_near("the old holding has as many as before", Land.yields(full), 0.8)
	_near("and none to spare", game.spare[full[Land.NUMBER]], 0.0)
	_is("told", game.history.map(func(deed: Array) -> String: return deed[1]) == ["sent", "founded"])
	_is("they are kin", Settlers.related(game, full[Land.NUMBER], near[Land.NUMBER]))
	# they come back to where they came from, and that ends in no circle
	full[Land.HOLDER] = Land.EMPTY
	full[Land.PEOPLE] = 0.0
	var group := Settlers.depart(game, near[Land.NUMBER], 0.1, near[Land.NUMBER])
	_is("again", Settlers._found(game, group, full) and Settlers.related(game, near[Land.NUMBER], full[Land.NUMBER]))


## The best place is taken, and their book did not say so: they hear it there and go to the next best in the same season if it is not too far.
## With no land in their book they go and look, four steps a season.
func _taken() -> void:
	var game := Career.new(1)
	var full := Worlds._site(game, 0.8)
	var best := _beside(game, full, 2, 0.6, Land.EMPTY)
	var next := _beside(game, full, 4, 0.3, Land.EMPTY)
	for site: Array in [best, next]:
		game.enter(game.book_at(full[Land.NUMBER]), site)
	best[Land.HOLDER] = Land.FOLK
	best[Land.PEOPLE] = 1.0
	game.folk_books[best[Land.NUMBER]] = Books.blank(Career.planets + 1)
	game.spare[full[Land.NUMBER]] = 0.1
	Settlers.spread(game, [], [])
	_is("they live at the next", next[Land.HOLDER] == Land.FOLK and best[Land.HOLDER] == Land.FOLK)
	_near("with all their people", Land.yields(next), 0.1)
	_is("he who was there first knows of the old holding now", game.book_at(best[Land.NUMBER])[7].has(full[Land.NUMBER]))
	_is("and they of him", game.book_at(next[Land.NUMBER])[7][best[Land.NUMBER]][Books.HOLDER] == Land.FOLK)
	game = Career.new(1)
	full = Worlds._site(game, 0.8)
	game.spare[full[Land.NUMBER]] = 0.1
	Settlers.spread(game, [], [])
	_is("they are on their way", game.groups.size() == 1)
	_is("four steps", Career.overland(game.groups[0].at, full[Land.CELL]) == 4)
	_is("and see four places more", game.groups[0].seen.size() == 8)


## Without good land they ask at a holding that has room by their book. A person there is asked, and if he says no they do not ask him again.
func _let_in() -> void:
	for says: bool in [true, false]:
		var game := Career.new(1, 1)
		game._travel(0, 7)
		var full := Worlds._site(game, 0.8)
		var room := _beside(game, full, 3, 0.9, Land.EMPTY)
		game.settle(0, room, "settled")
		room[Land.PEOPLE] = 0.2
		game.enter(game.book_at(full[Land.NUMBER]), room)
		game.spare[full[Land.NUMBER]] = 0.1
		var host := Host.new(says)
		Settlers.spread(game, [host], [])
		_is("he is asked", host.asked.size() == 1 and host.asked[0].origin == full[Land.NUMBER] and not host.asked[0].stay)
		_near("a crew more, or not", Land.yields(room), 0.28 if says else 0.18)
		_is("they are there or on their way", game.groups.is_empty() == says and game.guests.has(room[Land.NUMBER]) == says)
		_is("it is told", (game.history[-1][1] == "let in") == says)
		var before := host.asked.size()
		Settlers.spread(game, [host], [])
		_is("nobody asks twice", host.asked.size() == before)


## Land of 0.8, half of it peopled, no growth. A crew more makes 0.1 a season, 2 in twenty, and that is what the host gains without a share. Who can
## have 1 elsewhere keeps 1.5, three quarters: each is better off by a half. Who can have 2 does not come. No room, no terms.
func _terms() -> void:
	var game := _still(1)
	var site := Worlds._site(game, 0.8, Land.FOLK, [], 0.5)
	var number: int = site[Land.NUMBER]
	_near("three quarters", Settlers.terms(game, number, 0.1, 1.0), 0.75)
	_near("half for who has nothing", Settlers.terms(game, number, 0.1, 0.0), 0.5)
	_near("nothing to gain", Settlers.terms(game, number, 0.1, 2.0), 0.0)
	site[Land.PEOPLE] = 0.9
	_near("no room", Settlers.terms(game, number, 0.1, 0.0), 0.0)
	# where people grow in number they take room from his own, so he gains less by them than they make
	game = Career.new(1)
	site = Worlds._site(game, 0.8, Land.FOLK, [], 0.5)
	var of := Outlook.joined(game, 0.8, 0.5, 0.1, 20, 0.0)
	_is("less", of[1] < of[0])
	_near("the two gain the same", of[0] * Settlers.terms(game, site[Land.NUMBER], 0.1, 0.5) - 0.5,
		of[1] - of[0] * Settlers.terms(game, site[Land.NUMBER], 0.1, 0.5))


## The host has the harvest but for what his guests keep of theirs, and a raid costs all alike. If the land is divided so are they.
func _harvest() -> void:
	var game := _still(1)
	var site := Worlds._site(game, 0.8, Land.FOLK, [], 0.5)
	var number: int = site[Land.NUMBER]
	Settlers.let_in(game, number, 0.1, 0.75, number)
	game.end()
	_near("0.5 less 0.075", game.purse[number], 0.425)
	game._miss(number, 0.4)
	game.end()
	_near("six tenths of it", game.purse[number], 0.425 * 1.6)
	game = Career.new(1, 1)
	game._travel(0, 7)
	site = Worlds._site(game, 0.8, Land.FOLK, [], 0.5)
	Settlers.let_in(game, site[Land.NUMBER], 0.1, 0.75, 0)
	game.divide(0, site, 0.2)
	_near("a quarter of them", game.guests[game.land[0]][0].yield, 0.025)
	_near("the others where they were", game.guests[site[Land.NUMBER]][0].yield, 0.075)
	# when the holder's people are gone the land is theirs
	game = _still(1)
	site = Worlds._site(game, 0.8, Land.EMPTY)
	game.set_out()
	game._travel(0, 7)
	game.settle(0, site, "settled")
	Settlers.let_in(game, site[Land.NUMBER], 0.1, 0.75, 0)
	game.leave(0)
	_is("their own", site[Land.HOLDER] == Land.FOLK and game.guests.get(site[Land.NUMBER], []).is_empty())
	_near("with their people", Land.yields(site), 0.1)


## Guests stay for as much as they could have elsewhere: he gives it if he still gains, and else they go with all their people.
func _guests() -> void:
	for case: Array in [[0.1, 0.98, true, 0, true], [0.1, 0.5, true, 1, true], [0.1, 0.5, false, 1, false], [0.6, 0.5, true, 0, false]]:
		var game := Career.new(1, 1)
		game._travel(0, 7)
		var site := Worlds._site(game, 0.8, Land.EMPTY)
		game.settle(0, site, "settled")
		var other := _beside(game, site, 2, case[0], Land.EMPTY)
		game.enter(game.band_books[0], other)
		Settlers.let_in(game, site[Land.NUMBER], 0.1, case[1], 0)
		var host := Host.new(case[2])
		Settlers.spread(game, [host], [])
		var there: Array = game.guests[site[Land.NUMBER]]
		_is("he is asked if they want more and he can gain", host.asked.size() == case[3] and (host.asked.is_empty() or host.asked[0].stay))
		_is("they stay or go", there.is_empty() != case[4])
		_near("with their people", Land.yields(site), 0.2 if case[4] else 0.1)
		if case[4] and case[3] == 1:
			_near("for what they can hope for elsewhere", there[0].share * Outlook.joined(game, 0.8, 0.125, 0.1, 20, 0.0)[0],
				Outlook.made(game, Outlook.promise, 0.1, 19), 1e-6)
		_is("to that place if it is good", (other[Land.HOLDER] == Land.FOLK) == (case[0] == 0.6))


## A band is let in like others. It has its share, is as good as at home, raids nobody and brings nobody, and leaves with its crew when it knows
## of land that promises more.
func _lodgers() -> void:
	var game := _still(1)
	for band in 2:
		game.set_out()
		game._travel(band, 7)
	var site := Worlds._site(game, 0.8, Land.FOLK, [], 0.5)
	var number: int = site[Land.NUMBER]
	game.take = 0.0  # it has nothing else to hope for
	game.fit[0] = 0.5
	game.enter(game.band_books[0], site)
	var offered := Settlers.offer(game, 0, number)
	_near("half", offered[0], 0.5)
	_near("which is so much a season", offered[1], 0.05)
	_is("who wants more does not ask", not Bots.lodge(game, 0, 0.06, [QUIET, QUIET]))
	_is("who does not does", Bots.lodge(game, 0, 0.04, [QUIET, QUIET]) and game.lodging[0] == number and not game.roams(0))
	_near("its crew is there", Land.yields(site), 0.5)
	game.end()
	_near("its share", game.hoard[0], 0.05)
	_near("it mends", game.fit[0], 0.5 + 0.35 * 0.5)
	_near("who roams does not", game.fit[1], 0.875)
	_near("what it has to expect", Settlers.kept(game, 0), 0.05)
	var lines := game.history.size()
	Bots.act(game, 0, [PackedFloat64Array([0.0, 1.0, 1.0, 0.0, 1.0]), QUIET])
	_is("it stays, and does nothing", game.history.size() == lines and game.lodging[0] == number)
	game.enter(game.band_books[0], _beside(game, site, 3, 0.9, Land.EMPTY))
	Bots.act(game, 0, [PackedFloat64Array([0.0, 1.0, 1.0, 0.0, 1.0]), QUIET])
	_is("it goes to better land", game.land[0] != Career.NOBODY and game.lodging[0] == Career.NOBODY and game.guests[number].is_empty())
	_near("with its crew", Land.yields(site), 0.4)
	var host := Host.new(false)
	site = Worlds._site(game, 0.8, Land.EMPTY)
	game.settle(0, site, "settled")
	site[Land.PEOPLE] = 0.5
	_is("and nowhere if he says no", not Settlers.lodge(game, 1, site[Land.NUMBER], 0.5, [host, QUIET]) and host.asked.size() == 1 and game.roams(1))


## Who has no land buys a ship if raiding promises more than any land, its price paid, and if there is the money for it.
func _ships() -> void:
	for case: Array in [[0.3, 1.0, false], [3.0, 1.0, true], [3.0, 0.4, false]]:
		var game := Career.new(1)
		var full := Worlds._site(game, 1.0)
		game.take = case[0]
		game.purse[full[Land.NUMBER]] = case[1]
		game.spare[full[Land.NUMBER]] = 0.1
		var bands := []
		Settlers.spread(game, bands, [QUIET])
		_is("a ship for %.1f of a holding with %.1f" % [case[0], case[1]], (game.out.size() == 1) == case[2] and bands.size() == game.out.size())
		if case[2]:
			_near("at the full price", game.purse[full[Land.NUMBER]], 1.0 - 0.424)
			_is("from there, as any", game.place[0] == 7 and game.fuel[0] == 62.0 and game.force[0] == 1.0 and game.roams(0))
			_is("knowing what they know there", game.band_books[0][7].has(full[Land.NUMBER]))
	# full land of 1 a season is worth 0.9 * 0.3 of it to one who raids it every season he can, and by the risk 1.5 times less
	var game := Career.new(1)
	_near("what raiding promises", Outlook.raiding(game, 7, 0.9, 1.0), 9.8579 * 0.27 / 1.5, 1e-4)


## What a crew can do in twenty seasons, by playing it: out to raid some seasons, home for others, over and over. Two out and one at home is best.
func _sound() -> void:
	var most := 0.0
	var best := []
	for out in range(1, 6):
		for home in range(1, 4):
			var game := Career.new(1, 1)
			game.hoard[0] = 99.0
			var sum := 0.0
			for season in 20:
				if season % (out + home) < out:
					game.place[0] = 7
					sum += game.fit[0]
				else:
					game.place[0] = Career.HOME
				game.end()
			if sum > most:
				most = sum
				best = [out, home]
	_is("two and one", best == [2, 1])
	_near("so many seasons of a fit crew", Outlook.sound(Career.new(1), 7), most, 1e-9)
	_near("which is", most, 9.8579, 1e-4)
	var game := Career.new(1)
	_is("less from where it takes two voyages", Outlook.sound(game, 9) < most)
	game.wear = 0.0
	_near("without wear all of them", Outlook.sound(game, 9), 20.0)
