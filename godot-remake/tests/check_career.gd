extends Node
## Holds scripts/core/career.gd and its bots: deeds worked by hand, and what must be true of every history.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_career.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Measures = preload("res://tests/career_measures.gd")
const StarChart = preload("res://scripts/core/star_chart.gd")
const Voyages = preload("res://scripts/core/voyages.gd")

const SEEDS := 60
## A crew no guard can stop, and one that cannot win.
const SURE := 1e15
const HOPELESS := 0.0


## A game that notes every ship: what a place comes to know must be what the ship's last place knew when it set out.
class Traced:
	extends Career
	var due_books: Array[PackedInt32Array] = []  # what the places must know, by the ships and their own deeds alone
	var sent: Array[PackedInt32Array] = []  # what the ships now arriving knew
	var ships := 0
	var astray := 0
	var unknown := 0  # visitors of whom the planet did not know all once they had come
	var unasked := 0  # seasons in which others set out than those whom news come since the last sent, or the one if nobody is abroad
	var sailed := 0
	var blind := 0  # expeditions that went by a line older than last season's of another planet: they should have looked on
	var lost_way := 0  # voyages that are none, or that leave no fuel for the way home
	var stops := 0  # voyages home that ended on the way
	var before: PackedInt32Array

	func _init(from_seed: int) -> void:
		super(from_seed)
		due_books.assign(_copy())
		before = due_books[HOME]

	func _copy() -> Array:
		return books.map(func(book: PackedInt32Array) -> PackedInt32Array: return book.duplicate())

	func write(what: String, who: int, at: int, amount: float = 0.0, spent: float = 0.0, date: int = season) -> void:
		super(what, who, at, amount, spent, date)
		due_books[at][at] += 1
		if what == "gone":
			sent.assign([books[at].duplicate()])  # he knows that he leaves

	func _bring(book: PackedInt32Array, to: int) -> void:
		ships += 1
		astray += int(book not in sent)
		for at in book.size():
			due_books[to][at] = maxi(due_books[to][at], book[at])
		super(book, to)

	func _visits() -> void:
		sent.assign(_copy())
		super()

	func travel(band: int, planet: int) -> void:
		sent.assign([books[place[band]].duplicate()])
		var way := voyages.homeward[place[band]] == planet  # on it he may be without the fuel for anything else
		lost_way += int(not (way or planet in Bots.reach(self, band)))
		super(band, planet)
		unknown += int(deeds[band].any(func(line: Array) -> bool: return line[LINE] >= books[planet][line[PLACE]]))

	func _followers() -> int:
		var gains := 0.0
		for at in planets + 1:
			for i in range(before[at], due_books[HOME][at]):
				var line: Array = ledgers[at][i]
				gains += line[4] if line[1] == "home" else 20.0 * line[4] * line[6] if line[1] == "land" else 0.0
		before = due_books[HOME].duplicate()
		var roams := {}
		for line in history:
			if line[LINE] < before[line[3]] and line[1] != "struck":
				roams[line[2]] = line[1] in ["gone", "raid", "beaten", "paid", "refused", "turned", "betrayal", "dismissed"]
		var abroad := roams.values().has(true)
		var many := super()
		var fair := gains / 0.424
		unasked += int(many < floori(fair) or many > floori(fair) + 1 or many < int(not abroad)) if abroad or fair >= 1.0 else int(many != 1)
		return many

	func _hunt(hunt: Array) -> void:
		var was := ships
		sent.assign([books[hunt[1]].duplicate()])
		super(hunt)
		sailed += ships - was
		blind += int(hunt[2][SEASON] < season - 1 and hunt[2][PLACE] != hunt[1])

	func go_home(band: int) -> void:
		super(band)
		stops += int(place[band] != HOME)


var _bad := 0
var _checked := 0


func _ready() -> void:
	_voyages()
	_ways()
	_fuel()
	_visitors()
	_raids()
	_ledgers()
	_setting_out()
	_lives()
	_strangers()
	_opinions()
	_expeditions()
	_hunts()
	_abroad()
	_home()
	_deaths()
	_protectors()
	_hopes()
	_deals()
	_choices()
	_histories()
	print("career: %d checked, %d wrong" % [_checked, _bad])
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


## Every voyage against all routes there are, tried one by one: no jump above 8 light-years, no more than 4 of them, and none shorter in all.
## Worlds left out are those from which no voyage goes to any place. Then the worked cases.
func _voyages() -> void:
	var chart := StarChart.new()
	var voyages := Career.voyages
	var number := {}
	for i in chart.systems.size():
		number[chart.systems[i].name] = i
	var joined := 0
	for world in chart.inhabitable():
		var best := {}
		_try(chart, PackedInt32Array([world]), 0.0, best)
		var place := voyages.systems.find(world)
		var others := Array(voyages.systems).filter(func(system: int) -> bool: return system != world)
		_is("%s has a place if a voyage goes to one" % chart.systems[world].name, (place >= 0) == others.any(func(system: int) -> bool: return best.has(system)))
		if place < 0:
			continue
		joined += 1
		var routes := Voyages.routes(chart, world)
		for other in voyages.systems.size():
			var to := voyages.systems[other]
			if to == world:
				continue
			_is("he may sail it", (other in voyages.near[place]) == (best.has(to) and to != 0))
			if best.has(to):
				_near("the least light-years", voyages.ly[place][other], best[to], 1e-4)
				var far := 0.0
				var at := world
				for stop: int in routes[to][1]:
					_is("no jump is too long", chart.places[at].distance_to(chart.places[stop]) <= 8.0)
					far += chart.places[at].distance_to(chart.places[stop])
					at = stop
				_near("it is as long as its jumps", voyages.ly[place][other], far, 1e-4)
				_is("and has no more than four", voyages.jumps[place][other] == routes[to][1].size() and voyages.jumps[place][other] <= 4)
	_is("Sol and 12 of the 14 others", joined == 13 and Career.planets == 12 and chart.inhabitable().size() == 15)
	var route := func(from: String, to: String) -> Array: return Array(Voyages.routes(chart, number[from]).get(number[to], [0.0, []])[1]).map(
		func(stop: int) -> String: return chart.systems[stop].name)
	_is("direct", route.call("Sol", "Alpha Centauri") == ["Alpha Centauri"])
	_near("as far as it is", voyages.ly[Career.HOME][0], 4.340, 0.001)
	_is("past two stars without a world", route.call("Sol", "Procyon") == ["Wolf 359", "DX Cancri", "Procyon"])
	_near("7.858 and 7.585 and 4.954", voyages.ly[Career.HOME][1], 20.397, 0.001)
	_is("three jumps", voyages.jumps[Career.HOME][1] == 3)
	_is("none", route.call("Sol", "GJ 3323").is_empty() and voyages.ly[Career.HOME][9] == INF)
	_is("nor for those with only each other", route.call("Sol", "Eta Cassiopeiae").is_empty() and "Eta Cassiopeiae" not in voyages.names)


## Every route of up to four jumps on from the end of `route`, by its light-years.
func _try(chart: StarChart, route: PackedInt32Array, far: float, best: Dictionary) -> void:
	for to in chart.places.size():
		var leg := chart.places[route[-1]].distance_to(chart.places[to])
		if to in route or leg > 8.0:
			continue
		best[to] = minf(best.get(to, INF), far + leg)
		if route.size() < 4:
			_try(chart, route + PackedInt32Array([to]), far + leg, best)


## The way home, and what a tank reaches. GJ 3323 is 11.048 from Luyten's Star, and that 20.924 from Sol: two voyages, two seasons. By Procyon
## it would be 11.768 and 20.397. There and back takes more than a tank, so nobody goes there who has not first filled it on the way.
func _ways() -> void:
	var voyages := Career.voyages
	for place in Career.planets:
		var stop := voyages.homeward[place]
		_near("the way home goes on from the first stop", voyages.home_ly[place], voyages.ly[place][stop] + voyages.home_ly[stop])
		for other in voyages.near[place]:
			_is("and none is shorter", voyages.home_ly[place] <= voyages.ly[place][other] + voyages.home_ly[other] + 1e-9)
	_is("a full tank from Sol", voyages.reach(Career.HOME, 62.0) == PackedInt32Array([0, 1, 2, 4, 7, 8, 11]))
	_is("a tank too small", 9 in voyages.near[1] and 9 not in voyages.reach(1, 62.0 - 20.397) and 9 in voyages.reach(1, 64.2 - 20.397))
	_is("just enough for the nearest", voyages.reach(Career.HOME, 8.69) == PackedInt32Array([0]) and voyages.reach(Career.HOME, 8.67).is_empty())
	var game := Career.new(1, 2)
	game.place[0] = 9
	game.fuel[0] = 32.0
	game.loot[0] = 0.1
	game.write("raid", 0, 9, 0.2)
	_is("on 32 he can raid nowhere but on the way home", voyages.reach(9, 32.0) == PackedInt32Array([4]))
	_is("his loot fills the tank, and he can go wherever a voyage goes", Bots.reach(game, 0) == voyages.near[9])
	game.go_home(0)
	_is("to Luyten's Star first", game.place[0] == 4 and voyages.names[4] == "Luyten's Star")
	_near("for 11 light-years of a full tank", game.fuel[0], 50.952, 0.001)
	_near("30 of them bought", game.loot[0], 0.04)
	_is("which hears of his raid, and home does not", game.newest(4, 9)[1] == "raid" and game.newest(Career.HOME, 9)[1] == "")
	game.write("raid", 1, 4, 0.1)
	game.go_home(0)
	_is("then home, which hears of both", game.place[0] == Career.HOME and game.newest(Career.HOME, 9)[1] == "raid" and game.newest(Career.HOME, 4)[1] == "raid")
	_near("in all he has bought 50 with his 0.1, wherever", game.fuel[0], 32.0 - 31.972 + 50.0, 0.001)
	# a style that would winter does nothing at the stop
	game = Career.new(1, 1)
	game.place[0] = 9
	game.fuel[0] = 32.0
	game.force[0] = 0.5
	var style: PackedFloat64Array = [1.0, 1.0, 1.0, 1.0, 0.0, 1.0]
	for stop: int in [4, Career.HOME]:
		Bots.act(game, 0, [style], [])
		_is("one voyage", game.place[0] == stop and game.history.size() == (1 if stop == 4 else 2 + int(not game.alive(0))))


## Band 0 sails from Procyon (1) to Luyten's Star (4), 1.073 light-years, with 40 light-years of fuel. A tank lacks 22, for 0.044. With 0.1
## aboard he fills it, with 0.01 he buys 5, with nothing none. What he has put by stays where it is. Reach goes by the same: on 41.603, as
## one who has just come from Sol, he cannot come home from GJ 3323 (9), which takes 43.740, but with 0.005 for 2.5 more he can.
func _fuel() -> void:
	for case: Array in [[0.1, 62.0, 0.056], [0.044, 62.0, 0.0], [0.01, 45.0, 0.0], [0.0, 40.0, 0.0]]:
		var game := Career.new(1, 1)
		game.place[0] = 1
		game.fuel[0] = 40.0
		game.loot[0] = case[0]
		game.hoard[0] = 1.0
		_near("what he will leave with", Bots.filled(game, 0), case[1])
		game.travel(0, 4)
		_near("he left with it", game.fuel[0], case[1] - 1.073, 0.001)
		_near("and paid", game.loot[0], case[2])
		_near("no more than that", game.fuel_money, case[0] - case[2])
		_near("nor out of what is put by", game.hoard[0], 1.0)
	for loot: float in [0.0, 0.004, 0.005]:
		var game := Career.new(1, 1)
		game.travel(0, 1)
		game.loot[0] = loot
		_is("GJ 3323 for %.3f" % loot, (9 in Bots.reach(game, 0)) == (loot == 0.005))

## Ordinary ships go by both outputs over the jumps: from Sol to Alpha Centauri always, to Procyon one time in three, and from planet 2, which
## makes 0.5, to planet 8, which makes 0.8, by two jumps one in five. Whoever goes comes back: both ends learn.
func _visitors() -> void:
	var met := [0, 0, 0]
	for i in 3000:
		var game := Career.new(i, 1)
		for at: int in [Career.HOME, 0, 1, 2, 8]:
			game.write("refused", 0, at)
		game.output[2] = 0.5
		game.output[8] = 0.8
		var ends := [[Career.HOME, 0], [Career.HOME, 1], [2, 8]]
		game._visits()
		for k in 3:
			var one: int = ends[k][0]
			var two: int = ends[k][1]
			_is("both or neither", (game.newest(one, two)[1] == "refused") == (game.newest(two, one)[1] == "refused"))
			met[k] += int(game.newest(one, two)[1] == "refused")
	_near("one jump", met[0] / 3000.0, 1.0)
	_near("three", met[1] / 3000.0, 1.0 / 3.0, 0.03)
	_near("two between the poorer", met[2] / 3000.0, 0.2, 0.03)


## What is known of the first planets and, last, of home.
func _book(of: Array) -> PackedInt32Array:
	var book := PackedInt32Array(Array(Career._row(Career.planets + 1, 1.0)))
	for planet in of.size() - 1:
		book[planet] = of[planet]
	book[Career.HOME] = of[-1]
	return book


func _raids() -> void:
	_near("a full crew against a guard", Career.chance(1.0, 0.0), 2.0 / 3.0)
	_near("and a full crew beside it", Career.chance(1.0, 1.0), 0.4)
	var game := Career.new(1, 4)
	game.force[0] = SURE
	game.travel(0, 2)
	_near("fuel from home", game.fuel[0], 38.758, 0.001)
	_is("he takes it", game.raid(0, 2, 0.3))
	_near("no more than a district has", game.output[2], 0.75)
	_near("half is carried off", game.loot[0], 0.125)
	game.travel(0, 7)
	_near("fuel to the next, on a tank filled again", game.fuel[0], 57.150, 0.001)
	game.force[2] = HOPELESS
	game.settle(1, 7, 0.1)
	game.travel(2, 7)
	_is("another is beaten", not game.raid(2, 7, 0.3))
	_near("nothing is lost", game.output[7], 1.0)
	_near("the protector has kept his word", game.opinion(7, 1)[1], 0.55)
	game.force[0] = 1.0
	game.end()
	_near("crew leaves abroad", game.force[0], 0.95)
	_near("not from land", game.force[1], 1.0)
	_near("nor at home", game.force[3], 1.0)
	_near("the raided governor", game.kept[2], 0.75)
	_near("the protected one", game.kept[7], 0.9)
	_near("his protector", game.hoard[1], 0.1)
	game.begin()
	_near("a twentieth grows back", game.output[2], 0.7625)


## The world begins with one, as nobody is abroad. An outfit is 0.3 for the crew and 62 * 0.002 for the tank, 0.424. Loot of 2.5 outfits
## brought home sends two or three the season after and then nobody. Land for a tenth of a full planet counts for 20 seasons
## of it, 2, or 4.7 outfits: it sends four or five, but no sooner than a ship tells of it. Nothing is made here, so no ordinary ship goes.
func _setting_out() -> void:
	var game := Career.new(1)
	_near("an outfit", Career.OUTFIT, 0.424)
	_is("nobody to begin with", game.out.is_empty())
	_is("then one", _sent(game) == 1 and game.history == [[0, "new", 0, Career.HOME, 0.0, 0.0, 1.0, Career.NOBODY, 1]])
	_near("with a full crew", game.force[0], 1.0)
	_near("a full tank", game.fuel[0], 62.0)
	_near("and no money", game.hoard[0] + game.loot[0], 0.0)
	_is("another while he is not gone", _sent(game) == 1)
	game.travel(0, 7)
	for season in 5:
		_is("nobody while one is known to be abroad", _sent(game) == 0)
	game._die(0)
	game._die(1)
	_is("nor when all are dead and home has not heard", _sent(game) == 0 and game.out.is_empty())
	game._bring(game.books[7], Career.HOME)
	_is("but when it has", _sent(game) == 1 and game.out == PackedInt32Array([2]))
	var three := 0
	var five := 0
	for i in 1000:
		game = Career.new(i, 2)
		game.travel(1, 7)
		game.travel(0, 2)
		game.loot[0] = 2.5 * 0.424
		game.write("raid", 0, 2, 0.9)
		game.pay(0, 2, 0.0)
		_is("loot not yet home sends nobody", _sent(game) == 0)
		game.fuel[0] = 62.0
		game.go_home(0)
		var many := _sent(game)
		three += int(many == 3)
		_is("two or three", many in [2, 3])
		_is("and nobody a second time", _sent(game) == 0)
		game.settle(1, 7, 0.1)
		_is("land nobody has heard of", _sent(game) == 0 and _sent(game) == 0)
		game._bring(game.books[7], 2)
		_is("nor when it is known elsewhere", _sent(game) == 0)
		game._bring(game.books[2], Career.HOME)
		many = _sent(game)
		five += int(many == 5)
		_is("land", many in [4, 5])
		_is("once as well, and then one, as nobody is known to roam", _sent(game) == 1)
	_near("a fraction is a chance", three / 1000.0, 0.5, 0.05)
	_near("and of land", five / 1000.0, 2.0 / 0.424 - 4.0, 0.05)
	for what: String in ["raid", "paid", "betrayal", "struck", "dead", "hired", "new", "refused"]:
		_near("no gain in: " + what, Career._gain([0, what, 0, 1, 0.9, 0.0, 1.0, 0, 1]), 0.0)
	game = Career.new(1, 2)
	game.travel(1, 7)
	_return(game, 1000.0)
	_is("no more than the cap", _sent(game) == Career.MOST - 2 and game.out.size() == Career.MOST)
	game._die(5)
	_return(game, 1000.0)
	_is("one for one who died", _sent(game) == 1)
	# he knows what home does: that planet 4 made 0.4 after a raid, and not that planet 5 did
	game = Career.new(1, 2)
	game.output[4] = 0.4
	game.output[5] = 0.4
	game.write("raid", 0, 4, 0.6)
	game.write("raid", 0, 5, 0.6)
	game._bring(game.books[4], Career.HOME)
	var band := game.set_out()
	_near("who knows what home does", game.hopes(band, 4), 0.4 * 2.0 / 3.0)
	_near("and no more", game.hopes(band, 5), 2.0 / 3.0)
	for planet in Career.planets:
		_is("without a name, good or bad", game.opinion(planet, band) == PackedFloat64Array([0.0, 0.5]))
	# the two controls: four for good, and a home that hears at once
	var four := Measures.Four.new(1)
	_is("four set out", _sent(four) == 4)
	four._die(2)
	four.season += 1
	_is("nobody in one season", _sent(four) == 0)
	four.season += 1
	_is("or two", _sent(four) == 0)
	four.season += 1
	_is("another in three", _sent(four) == 1)
	four.season += 1
	_is("and that is all", _sent(four) == 0)
	var once := Measures.AtOnce.new(1, 2)
	once.travel(1, 7)
	once.settle(1, 7, 0.1)
	_is("land heard of at once", _sent(once) in [4, 5])


## Band 0 comes home from Alpha Centauri on a tank that was full, with `with` aboard.
func _return(game: Career, with: float) -> void:
	game.place[0] = 0
	game.fuel[0] = 62.0
	game.loot[0] = with
	game.go_home(0)


## How many set out at the start of a season in which no ordinary ship goes.
func _sent(game: Career) -> int:
	var makes := game.output.duplicate()
	var before := game.force.size()
	game.output.fill(0.0)
	game.begin()
	game.output = makes
	return game.force.size() - before


## A life is worth what the band has after 60 seasons, whatever comes after, or had put by when it ended before.
func _lives() -> void:
	for died: int in [59, 60, 99]:
		var game := Career.new(1)
		game.season = 7
		var band := game.set_out()
		for age in 70:
			_is("its age", game.age(band) == age)
			if age == died:
				game._die(band)
			game.hoard[band] = age + 1.0 if game.alive(band) else 0.0
			game.end()
		_near("dead at %d" % died, game.score(band), 59.0 if died == 59 else 60.0)


## Two books of what is known of the planets and home; then three in a chain, with so much made on every planet that all ships go: what happens
## on planet 0 is known at home and on the six planets a voyage away a season later, on the five others after two, and never
## sooner. With nothing made anywhere nobody comes, and with nothing on 1 and 4 the news comes to planet 9 by the long way round.
func _ledgers() -> void:
	var game := Career.new(1, 4)
	game.books[1] = _book([3, 5, 1, 1, 2, 1, 1])
	game.books[2] = _book([1, 4, 6, 1, 3, 1, 2])
	game._bring(game.books[1], 2)
	_is("the more of each", game.books[2] == _book([3, 5, 6, 1, 3, 1, 2]))
	_is("the other has not heard back", game.books[1] == _book([3, 5, 1, 1, 2, 1, 1]))
	game._bring(game.books[2], 1)
	_is("until a ship returns", game.books[1] == game.books[2])
	game._bring(game.books[2], 1)
	_is("and a second brings nothing", game.books[1] == game.books[2])
	for case: Array in [["full", [0, 1, 1, 2, 1, 2, 2, 1, 1, 2, 2, 1, 1]], ["empty", [0, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99]],
		["ruined", [0, 99, 1, 2, 99, 2, 2, 1, 1, 3, 2, 1, 1]]]:
		game = Career.new(1, 4)
		game.write("raid", 0, 0, 0.1)
		for season in 6:
			for at in Career.planets + 1:
				_is("%s: place %d in season %d" % [case[0], at, season], (game.newest(at, 0)[1] == "raid") == (season >= case[1][at]))
			game.end()
			game.output.fill(0.0 if case[0] == "empty" else 5.0)
			if case[0] == "ruined":
				game.output[1] = 0.0
				game.output[4] = 0.0
			game.begin()
	# from 0 to 7 to 2 by bands in one season, and nobody has told 0 or home
	game = Career.new(1, 4)
	game.write("raid", 3, 0, 0.1)
	game.travel(0, 0)
	game.travel(0, 7)
	game.travel(1, 7)
	game.travel(1, 2)
	_is("three books in a chain", game.newest(2, 0)[1] == "raid" and game.newest(7, 0)[1] == "raid")
	_is("nobody else", [3, 4, 5, Career.HOME].all(func(at: int) -> bool: return game.newest(at, 0)[1] == ""))
	game.write("raid", 3, 7, 0.1)
	_is("he knows what has happened while he was there", game.newest(7, 7)[1] == "raid" and game.newest(2, 7)[1] == "")
	game.travel(0, 8)
	_is("and brings it", game.newest(8, 7)[1] == "raid")
	game.go_home(0)
	_is("home as well", game.newest(Career.HOME, 0)[1] == "raid" and game.newest(Career.HOME, 7)[1] == "raid")


## Band 1 raids planet 2 and dies on planet 7. Planet 2 fears it still, planet 7 knows better, home knows nothing. Nobody
## fears the stranger who sets out next. Two like governors, on 2 and 8, disagree about band 0 until a ship has passed.
func _strangers() -> void:
	var game := Career.new(1, 4)
	game.force[1] = SURE
	game.travel(1, 2)
	game.raid(1, 2, 0.2)
	game.travel(1, 7)
	_near("he brings his own name", game.opinion(7, 1)[0], 0.1)
	game._die(1)
	_near("he is feared where he is not known to be dead", game.opinion(2, 1)[0], 0.1)
	_near("not where he fell", game.opinion(7, 1)[0], 0.0)
	_is("home has not heard of him", game.newest(Career.HOME, 2)[1] == "" and game.newest(Career.HOME, 7)[1] == "")
	game.season = 3
	_is("a stranger", game.set_out() == 4 and game.history[-1].slice(0, 4) == [3, "new", 4, Career.HOME])
	game.travel(4, 2)
	_is("is no dead man", game.opinion(2, 4) == PackedFloat64Array([0.0, 0.5]))
	_near("who is feared still", game.opinion(2, 1)[0], 0.1 * pow(0.97, 3))
	var fearful: PackedFloat64Array = [1.0, 0.0, 0.0, 1.0]
	_is("so the stranger may guard against him", Bots.grants(fearful, game, 2, 4, 0.1 * pow(0.97, 3) * (2.0 / 3.0 - 0.4) / 3.0 - 1e-6))
	_is("and for no more", not Bots.grants(fearful, game, 2, 4, 0.1 * pow(0.97, 3) * (2.0 / 3.0 - 0.4) / 3.0 + 1e-6))
	game.go_home(4)
	game.travel(2, 7)
	game.travel(2, 2)
	_near("until somebody tells of his death", game.opinion(2, 1)[0], 0.0)
	game = Career.new(1, 4)
	game.write("raid", 0, 2, 0.4)
	_is("one pays", Bots.pays(fearful, game, 2, 0, 0.2))
	_is("the other does not", not Bots.pays(fearful, game, 8, 0, 0.2))
	game.travel(1, 2)
	_is("nor yet", not Bots.pays(fearful, game, 8, 0, 0.2))
	game.travel(1, 8)
	_is("then both do", Bots.pays(fearful, game, 8, 0, 0.2) and game.opinion(8, 0) == game.opinion(2, 0))


## Band 0 raids planet 1 for 0.4 in season 0, is paid on planet 3 in season 2 and goes, is paid on planet 4 in season 5 and raids it
## for 0.2 all the same, and as protector of planet 1 beats somebody off in season 7. It is season 8. The order in which the
## news came does not matter. Who has not heard of planet 4 thinks better of him.
func _opinions() -> void:
	var game := Career.new(1, 4)
	for deed: Array in [["raid", 1, 0.4, 0], ["paid", 3, 0.1, 2], ["paid", 4, 0.1, 5], ["raid", 4, 0.2, 5], ["defended", 1, 0.0, 7]]:
		game.write(deed[0], 0, deed[1], deed[2], 0.0, deed[3])
	game.season = 8
	_is("nobody is known of on planet 0", game.opinion(0, 0) == PackedFloat64Array([0.0, 0.5]))
	game._bring(game.books[4], 0)
	_near("by planet 4 alone", game.opinion(0, 0)[0], 0.1 * pow(0.97, 3))
	_near("he breaks his word", game.opinion(0, 0)[1], 0.0)
	game._bring(game.books[1], 0)
	game._bring(game.books[3], 0)
	_near("by all", game.opinion(0, 0)[0], (0.2 * pow(0.97, 5) * 0.5 + 0.1) * pow(0.97, 3))
	_near("broken, then kept once", game.opinion(0, 0)[1], 0.1)
	game._bring(game.books[1], 2)
	_near("by planet 1 alone", game.opinion(2, 0)[0], 0.2 * pow(0.97, 8))
	game._bring(game.books[3], 2)
	_near("without planet 4", game.opinion(2, 0)[0], 0.2 * pow(0.97, 8))
	_near("a man of his word", game.opinion(2, 0)[1], 0.595)


## Expeditions come for more than 3 jumps of 30 light-years at 0.002 each: 0.18.
func _expeditions() -> void:
	for part: float in [0.17, 0.19]:
		var game := Career.new(1, 4)
		game.force[0] = SURE
		game.raid(0, 0, part)
		_is("an expedition for %.2f" % part, game.hunts.is_empty() != (part > 0.18))
		game = Career.new(1, 4)
		game.pay(0, 0, part)
		_is("and for a payment of %.2f" % part, game.hunts.is_empty() != (part > 0.18))
	var caught := 0
	var ended := 0
	for i in 3000:
		var game := Career.new(i, 4)
		game.force[0] = SURE
		game.travel(0, 0)
		game.raid(0, 0, 0.5)
		game.force[0] = 1.0
		if i % 3 == 0:
			game.go_home(0)
			game._bring(game.books[Career.HOME], 0)
		for season in 3:
			game.begin()
			game.season += 1
		if game.history.any(func(deed: Array) -> bool: return deed[1] == "struck"):
			caught += 1
			_is("not at home", i % 3 != 0)
			_near("without loot", game.loot[0], 0.0)
			if game.alive(0):
				_near("half the crew", game.force[0], 0.5)
			else:
				ended += 1
	_near("caught as often as the chance says", caught / 2000.0, 0.6, 0.04)
	_near("and half of them die", float(ended) / caught, 0.5, 0.06)


## An expedition that cannot fail to win asked for by planet 0 in season 0, after a raid of 0.5 there, comes back in season 2. Meanwhile nothing
## is made, so no ordinary ship goes, and band 0 does one thing more in season 1. Who tells planet 0 of it is band 3.
func _hunts() -> void:
	var told := {"found": 0, "struck": 0}
	for i in 300:
		# he stays: planet 0 knows no better, and he is there
		var game := _raided(i)
		_come(game)
		_is("found where he raided", game.hunts[2][0][3] and game.hunts[2][0][2][1] == "raid")
		told.found += 1
		told.struck += int(game.history[-1][1] in ["struck", "dead"])
		# he has moved on to planet 7, and planet 0 has not heard: it looks there and calls nowhere else
		game = _raided(i)
		game.travel(0, 7)
		game.write("refused", 0, 7)
		var books := _books(game)
		_come(game)
		_is("too late", not game.hunts[2][0][3] and game.hunts[2][0][2][3] == 0 and _unhurt(game))
		_is("and nobody has learnt a thing", books == _books(game))
		# the same, but planet 0 has heard: it goes to planet 7, which learns all that planet 0 knew, and planet 0 nothing
		game = _raided(i)
		game.travel(0, 7)
		game.write("refused", 0, 7)
		_tell(game, 7)
		game.write("raid", 2, 0, 0.1)
		books = _books(game)
		_come(game)
		_is("news came before it", game.hunts[2][0][3] and game.hunts[2][0][2].slice(0, 4) == [1, "refused", 0, 7])
		_is("the planet he is on learns what the other knew", books[7][0] < books[0][0] and game.books[7][0] == books[0][0])
		_is("the one that asked learns nothing", game.books[0] == books[0])
		_is("nor any other", range(Career.HOME, Career.planets).all(func(at: int) -> bool:
			return at in [0, 7] or game.books[at] == books[at]))
		# it has heard of planet 7, and he went on to 8 in the same breath: the ship calls at 7 and goes home
		game = _raided(i)
		game.travel(0, 7)
		game.write("refused", 0, 7)
		_tell(game, 7)
		game.travel(0, 8)
		game.write("refused", 0, 8)
		game._bring(game.books[8], 7)
		_come(game)
		_is("it looks once, though planet 7 knows more", not game.hunts[2][0][3] and game.hunts[2][0][2][3] == 7 and _unhurt(game))
		# he has got land on planet 7, which is known or not; a line of his that is older than the land does not mislead
		for known: bool in [false, true]:
			game = _raided(i)
			game.travel(0, 7)
			game.settle(0, 7, 0.1)
			if known:
				_tell(game, 7)
			_come(game)
			_is("a landholder is found if his land is known", game.hunts[2][0][3] == known and (known or _unhurt(game)))
		# he is dead on planet 7, which is known or not
		for known: bool in [false, true]:
			game = _raided(i)
			game.travel(0, 7)
			game._die(0)
			if known:
				_tell(game, 7)
			books = _books(game)
			var deeds := game.history.size()
			_come(game)
			_is("nobody sails after a dead man or finds him", not game.hunts[2][0][3] and game.history.size() == deeds and books == _books(game))
			_is("and by the book", (game.hunts[2][0][2][1] == "dead") == known)
		# he is at home, or has been and left for planet 0 again: known to be at home, he is let be; not known, he is not found
		for known: bool in [false, true]:
			game = _raided(i)
			game.go_home(0)
			if known:
				game._bring(game.books[Career.HOME], 0)
			books = _books(game)
			_come(game)
			_is("nobody looks for him at home", not game.hunts[2][0][3] and books == _books(game) and _unhurt(game))
			_is("nor sails if it is known", (game.hunts[2][0][2][1] == "home") == known)
	_near("struck as often as ever", float(told.struck) / told.found, 0.6, 0.08)


## Band 0 has raided planet 0 for half of what it made in season 0, and has a full crew and a full purse. It is season 1.
func _raided(from_seed: int) -> Career:
	var game := Career.new(from_seed, 4)
	game.force[0] = SURE
	game.travel(0, 0)
	game.raid(0, 0, 0.5)
	game.force[0] = 1.0
	game.output.fill(0.0)
	game.season = 1
	return game


## Band 3 comes by way of `from` to planet 0.
func _tell(game: Career, from: int) -> void:
	game.travel(3, from)
	game.travel(3, 0)


func _come(game: Career) -> void:
	game.season = 2
	for planet in Career.planets:
		game.output[planet] = 0.0
	game.begin()
	# those who set out in it write no line anywhere but at home
	while game.history[-1][1] == "new":
		_untell(game)


func _untell(game: Career) -> void:
	game.history.pop_back()
	game.ledgers[Career.HOME].pop_back()
	game.books[Career.HOME][Career.HOME] -= 1


func _unhurt(game: Career) -> bool:
	return game.alive(0) and game.force[0] == 1.0 and game.history.all(func(line: Array) -> bool: return line[1] != "struck")


func _books(game: Career) -> Array:
	return game.books.map(func(book: PackedInt32Array) -> PackedInt32Array: return book.duplicate())


## Band 0 is the only one there is. Who goes is abroad for home, until its book says that he is dead, back, or holds land; what is so and
## has not been told changes nothing. "gone" is home's own line.
func _abroad() -> void:
	var game := Career.new(1, 1)
	_is("at home", _sent(game) == 1)
	game = Career.new(1, 1)
	game.travel(0, 7)
	_is("home has seen him go", game._last_seen(Career.HOME, 0).slice(0, 4) == [0, "gone", 0, Career.HOME] and _sent(game) == 0)
	_is("and his ship knows it", game._last_seen(7, 0)[1] == "gone")
	game.settle(0, 7, 0.0)
	_is("land nobody has told of", _sent(game) == 0)
	game._bring(game.books[7], Career.HOME)
	_is("a protector is not abroad", _sent(game) == 1)
	game._die(1)
	game.write("defended", 0, 7)
	game._bring(game.books[7], Career.HOME)
	_is("whatever he does there", _sent(game) == 1)
	game._die(2)
	game.dismiss(7)
	_is("nor when he is sent away and home has not heard", _sent(game) == 1)
	game._die(3)
	game._bring(game.books[7], Career.HOME)
	_is("then he is again", _sent(game) == 0)
	game.go_home(0)
	_is("until he is back", _sent(game) == 1)
	# two at once
	game = Career.new(1, 2)
	game.travel(0, 7)
	game.travel(1, 8)
	game.settle(0, 7, 0.0)
	game.settle(1, 8, 0.0)
	game._bring(game.books[7], Career.HOME)
	_is("one is known to have land and one is not", _sent(game) == 0)
	game._bring(game.books[8], Career.HOME)
	_is("both are", _sent(game) == 1)


## Home from abroad with half a crew and 30 light-years of fuel: 0.15 for crew and 0.1048 for the 52.397 that fill the tank, as
## Procyon is 20.397 away. With 0.12 the tank is filled first and 0.0152 is left for a twentieth of a crew. With 0.02 the tank gets 10.
## The nearest planet is 4.340 out and as much back: 8.603 is too little.
func _home() -> void:
	var game := Career.new(1, 4)
	game.force[0] = 0.5
	game.fuel[0] = 30.0
	game.loot[0] = 0.4
	game.place[0] = 1
	game.go_home(0)
	_near("what he puts by", game.hoard[0], 0.4 - 0.15 - 0.104794, 1e-5)
	_near("the loot told of is what fuel left of it: 32 before the voyage", game.history[-1][4], 0.4 - 0.064)
	_near("nothing aboard", game.loot[0], 0.0)
	_near("a full crew", game.force[0], 1.0)
	_near("a full tank", game.fuel[0], 62.0)
	for case: Array in [[30.0, 0.12, 0.55068, 62.0, true], [30.0, 0.02, 0.5, 19.603, true], [29.1, 0.0, 0.5, 8.703, true], [29.0, 0.0, 0.5, 8.603, false]]:
		game = Career.new(1, 4)
		game.force[0] = 0.5
		game.fuel[0] = case[0]
		game.loot[0] = case[1]
		game.place[0] = 1
		game.go_home(0)
		_near("he owes nobody", game.hoard[0], 0.0)
		_near("the crew he can pay", game.force[0], case[2], 1e-5)
		_near("the fuel he can pay", game.fuel[0], case[3], 0.001)
		_is("he can go out again or ends", game.alive(0) == case[4])


## A full crew beaten keeps three quarters and dies one time in four. Band 1 dies on its land on planet 7 in season 0 with 0.7 put
## by and 0.2 aboard.
func _deaths() -> void:
	var dead := 0
	for i in 4000:
		var game := Career.new(i, 4)
		if game.raid(0, 0, 0.1):
			continue
		dead += int(not game.alive(0))
		if game.alive(0):
			_near("three quarters live", game.force[0], 0.75)
	_near("a beaten full crew dies", dead / 4000.0, 0.25 / 3.0, 0.015)
	var game := Career.new(1, 4)
	game.travel(1, 7)
	game.settle(1, 7, 0.1)
	game.pay(1, 7, 0.2)
	game.hoard[1] = 0.7
	game.force[1] = HOPELESS
	game._lose(1, Career.STRUCK)
	_is("where he ended and with what", game.history[-1].slice(0, 8) == [0, "dead", 1, 7, 0.7, 0.2, 1.0, Career.NOBODY])
	_is("his land is empty", game.holder[7] == Career.NOBODY and game.land[1] == Career.NOBODY)
	_near("he takes nothing out of the game", game.hoard[1] + game.loot[1], 0.0)
	_near("his life was worth what he put by", game.score(1), 0.7)
	_is("he is not among the living", not game.alive(1) and game.out == PackedInt32Array([0, 2, 3]))
	var before := game.history.size()
	Bots.act(game, 1, [[], [0.1, 1.0, 1.0, 1.0, 0.0, 0.0]], [])
	_is("and does nothing", game.history.size() == before)


## A sure raider gets past the protector of planet 7, a full crew: he keeps three quarters, or dies one time in four and his land is
## empty. What he lacks costs 0.075. With 0.1 put by he pays it all. With nothing he has his tenth of the 0.8 left, 0.08, which is
## enough too; with a share of 0.05 he has 0.04, for 0.04 / 0.3 of a crew, and the rest a season later.
func _protectors() -> void:
	var dead := 0
	for i in 4000:
		var game := Career.new(i, 4)
		game.travel(1, 7)
		game.settle(1, 7, 0.05 if i % 2 == 0 else 0.1)
		game.hoard[1] = 0.0 if i % 2 == 0 else 0.1
		game.force[0] = SURE
		game.travel(0, 7)
		_is("he gets past", game.raid(0, 7, 0.2))
		_near("the raider loses nothing", game.force[0], SURE)
		_near("and has his loot", game.loot[0], 0.1)
		_is("the protector is overrun", game.history.any(func(deed: Array) -> bool: return deed.slice(0, 4) == [0, "overrun", 1, 7]))
		_near("his word is as it was", game.opinion(7, 1)[1], 0.5)
		if not game.alive(1):
			dead += 1
			_is("he falls where he stood", game.history[-1].slice(0, 6) == [0, "dead", 1, 7, 0.0 if i % 2 == 0 else 0.1, 0.0])
			_is("and his land is empty", game.holder[7] == Career.NOBODY and game.land[1] == Career.NOBODY)
			game.end()
			_near("so the governor has it all", game.kept[7], 0.8)
			continue
		_near("three quarters of him are left", game.force[1], 0.75)
		_is("on his land", game.holder[7] == 1)
		game.end()
		if i % 2 == 1:
			_near("a full crew again", game.force[1], 1.0)
			_near("for his own money", game.hoard[1], 0.1 + 0.08 - 0.075)
			_is("and it is told", game.history[-1].slice(0, 4) == [0, "hired", 1, 7])
			_near("with its price", game.history[-1][4], 0.075)
			continue
		_near("as many as he can pay", game.force[1], 0.75 + 0.04 / 0.3)
		_near("and he is left with nothing", game.hoard[1], 0.0)
		game.end()
		_near("the rest a season later", game.force[1], 1.0)
	for i in 8:
		var game := Career.new(i, 4)
		game.travel(1, 7)
		game.lost[1] = 0.7
		game.force[1] = 0.8
		game.settle(1, 7, 0.1)
		game.hoard[1] = 1.0
		game.end()
		_near("whom he lacked when he got land he hires", game.force[1], 1.0)
		_near("for the price of a fifth", game.history[-1][4], 0.06)
		game.force[0] = SURE
		game.raid(0, 7, 0.2)
		if game.alive(1):
			game.end()
			_near("and whom a raid cost him", game.force[1], 1.0)
			_near("for the price of a quarter", game.history[-1][4], 0.075)
	_near("a full crew overrun dies", dead / 4000.0, 0.25, 0.03)
	var game := Career.new(1, 4)
	game.force[0] = SURE
	game.travel(0, 7)
	game.raid(0, 7, 0.2)
	_is("without a protector nobody is overrun", game.history.size() == 6)
	game.travel(2, 8)
	game.force[2] = 0.5
	game.hoard[2] = 1.0
	game.end()
	_near("nobody abroad without land hires", game.force[2], 0.475)


## A raid by a full crew on what was last known to make 0.4 promises 2/3 of it, 2/5 beside a guard, for the first seat as for any.
func _hopes() -> void:
	for band: int in [0, 2]:
		var game := Career.new(1, 4)
		game.output[2] = 0.4
		_near("nobody has told him", game.hopes(band, 2), 2.0 / 3.0)
		game.travel(band, 2)
		_near("nor does he see it", game.hopes(band, 2), 2.0 / 3.0)
		game.write("refused", band, 2)
		game.travel(band, 7)
		_near("but he remembers what he has done there", game.hopes(band, 2), 0.4 * 2.0 / 3.0)
		game.output[2] = 0.9
		game.settle(3, 2, 0.1)
		_near("and nothing later", game.hopes(band, 2), 0.4 * 2.0 / 3.0)
		game.travel(1, 2)
		game.force[3] = 0.1
		game.travel(1, 7)
		_near("until told of a guard, whose crew he guesses", game.hopes(band, 2), 0.9 * 0.4)
		game = Career.new(1, 4)
		game.output.fill(0.1)
		game.output[11] = 0.2
		for planet in Career.planets:
			game.write("refused", 3, planet)
			game._bring(game.books[planet], Career.HOME)
		game.output[11] = 0.0
		var drawn := range(2000).map(func(_i: int) -> int: return Bots.target(game, band))
		_near("he goes by what is known whenever he thinks of it", drawn.count(11) / 2000.0, 2.0 / 7.0, 0.04)
		_is("and goes no farther than he can", drawn.all(func(planet: int) -> bool: return planet in [0, 1, 2, 4, 7, 8, 11]))


func _deals() -> void:
	var game := Career.new(1, 4)
	game.pay(0, 1, 0.1)
	_near("the governor pays", game.kept[1], -0.1)
	_near("the band has it", game.loot[0], 0.1)
	_near("word kept", game.opinion(1, 0)[1], 0.55)
	game.force[0] = HOPELESS
	game.raid(0, 1, 0.1)
	_near("word broken, though he was beaten", game.opinion(1, 0)[1], 0.0)
	game = Career.new(2, 4)
	game.pay(0, 1, 0.1)
	game.season = 1
	game.force[0] = SURE
	game.raid(0, 1, 0.0)
	_near("a raid a season later breaks none", game.opinion(1, 0)[1], 0.55)
	game.travel(0, 1)
	game.settle(0, 1, 0.2)
	game.betray(0)
	_near("a district", game.output[1], 0.75)
	_near("half of that carried off", game.loot[0], 0.225)
	_near("word broken", game.opinion(1, 0)[1], 0.0)
	_is("he has no land", game.land[0] == Career.NOBODY and game.holder[1] == Career.NOBODY)


## One season ahead harm counts once. Danger 0.15 from him and one other, both with full crews: his raids cost 0.15 * 2/3, the
## other's fall from 2/3 to 2/5 of 0.15. In all 0.14. Three calls in 10 seasons and two he fears: 0.15 of each a season.
func _choices() -> void:
	var game := Career.new(1, 4)
	game.season = 10
	for line: Array in [["raid", 0], ["raid", 1], ["refused", 1], ["beaten", 1]]:
		game.write(line[0], line[1], 0, 0.3)
	for case: Array in [[0.0, 0.0, 0.14 * 0.15], [1.0, 0.0, 0.14 * 0.15 / 4.0], [0.0, 1.0, 0.14 * 0.15 * (1.0 - pow(0.95, 20.0)) / 0.05]]:
		_is("worth %.4f" % case[2], Bots.grants([0.0, case[0], case[1], 1.0], game, 0, 0, case[2] - 1e-6))
		_is("not more than %.4f" % case[2], not Bots.grants([0.0, case[0], case[1], 1.0], game, 0, 0, case[2] + 1e-6))
	_is("not above his limit", not Bots.grants([0.0, 0.0, 1.0, 0.2], game, 0, 0, 0.11))
	_is("pays what he fears to lose", Bots.pays([0.5, 0.0, 0.0, 0.0], game, 0, 0, 0.0999))
	_is("and no more", not Bots.pays([0.5, 0.0, 0.0, 0.0], game, 0, 0, 0.1001))
	_is("nobody pays a stranger", not Bots.pays([1.0, 0.0, 0.0, 0.0], game, 0, 2, 0.01))


## All money comes from output at a season's end and from loot, and goes to refits, to new crew, to expeditions and with the dead.
func _histories() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var sailed := 0
	var raided := {}
	var stops := 0
	for i in SEEDS:
		var pool := range(1 + i % 4).map(func(_b: int) -> PackedFloat64Array: return Bots.random_style(Bots.BAND_DIALS, dice))
		var bands := []
		var governors := range(Career.planets).map(func(_g: int) -> PackedFloat64Array: return Bots.random_style(Bots.GOVERNOR_DIALS, dice))
		var game := Traced.new(i)
		var again := Bots.play(Career.new(i), [], governors, pool)
		var made := 0.0
		for season in Career.SEASONS:
			Bots.play_season(game, bands, governors, pool)
			made += _sum(game.output)
			for planet in Career.planets:
				var held := game.holder[planet]
				_is("land and holder agree", held == Career.NOBODY or game.land[held] == planet)
				_is("output is a share", game.output[planet] >= 0.0 and game.output[planet] <= 1.0)
			_is("no more than the cap", game.out.size() <= Career.MOST)
			_is("each has a style", bands.size() == game.force.size())
			for band in game.out:
				_is("nobody runs dry", game.fuel[band] >= 0.0 and game.force[band] > 0.0 and game.force[band] <= 1.0)
				_is("nobody owes", game.hoard[band] >= 0.0 and game.loot[band] >= 0.0)
		for deed in game.history:
			match deed[1]:
				"raid", "betrayal":
					raided[deed[3]] = true
					made += 0.5 * deed[4]
				"home":
					made -= deed[5]
				"struck", "hired":
					made -= deed[4]
				"dead":
					made -= deed[4] + deed[5]
		_near("money is whole", _sum(game.kept) + _sum(game.hoard) + _sum(game.loot), made - game.fuel_money, 1e-7)
		for at in Career.planets + 1:
			for who in range(i % 9, game.deeds.size(), 9):
				var held := game.opinion(at, who)
				_is("minds stay in bounds", held[0] >= 0.0 and held[0] <= 1.0 and held[1] >= 0.0 and held[1] <= 1.0)
				var by_hand := _read(game, at, who)
				_is("an opinion is what the lines say", absf(held[0] - by_hand[0]) < 1e-9 and absf(held[1] - by_hand[1]) < 1e-9)
		_is("every number came with a ship", game.books == game.due_books and game.ships > 0 and game.astray == 0)
		_is("a visitor's own deeds come with him", game.unknown == 0)
		_is("no voyage but those there are, with the fuel to come home", game.lost_way == 0)
		_is("no expedition had a trail to follow", game.blind == 0)
		sailed += game.sailed
		stops += game.stops
		_is("whoever set out had heard of a gain, or nobody was abroad", game.unasked == 0)
		_is("the same seed plays the same", game.history == again.history and game.kept == again.kept and game.hoard == again.hoard
			and game.books == again.books and game.hunts == again.hunts)
	_is("expeditions have sailed", sailed > SEEDS)
	_is("every planet has been raided", raided.size() == 12)
	_is("and some have come home by a stop", stops > SEEDS)


func _sum(values: PackedFloat64Array) -> float:
	return Array(values).reduce(func(sum: float, value: float) -> float: return sum + value, 0.0)


## The same as Career.opinion from the ledgers alone, a season at a time.
func _read(game: Career, at: int, who: int) -> Array:
	var lines := []
	for from in Career.planets + 1:
		lines.append_array(game.ledgers[from].slice(0, game.books[at][from]).filter(func(line: Array) -> bool: return line[2] == who))
	var danger := 0.0
	var word := 0.5
	for season in game.season + 1:
		danger *= 0.97 if season > 0 else 1.0
		var now := lines.filter(func(line: Array) -> bool: return line[0] == season)
		var did := func(what: String) -> bool: return now.any(func(line: Array) -> bool: return line[1] == what)
		for line: Array in now:
			danger = (danger + line[4]) / 2.0 if line[1] in ["raid", "betrayal"] else danger
			word = 1.0 - 0.9 * (1.0 - word) if line[1] in ["paid", "defended"] else word
			word = 0.0 if line[1] == "betrayal" or (did.call("paid") and line[1] in ["raid", "beaten"]) else word
		if did.call("dead"):
			return [0.0, 0.5]
	return [danger, word]
