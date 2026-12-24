extends Node
## Holds scripts/core/career.gd and its bots: deeds worked by hand, and what must be true of every history.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_career.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Land = preload("res://scripts/core/land.gd")
const StarChart = preload("res://scripts/core/star_chart.gd")
const Voyages = preload("res://scripts/core/voyages.gd")

const SEEDS := 60
const TRIES := 4000


## A game that notes every ship: what a place comes to know must be what the ship's last place knew when it set out.
class Traced:
	extends Career
	var due_books: Array[PackedInt32Array] = []  # what the places must know, by the ships and their own deeds alone
	var sent: Array[PackedInt32Array] = []  # what the ships now arriving knew
	var ships := 0
	var astray := 0
	var unknown := 0  # visitors of whom the planet did not know all once they had come
	var unasked := 0  # seasons in which others set out than those whom news come since the last sent, or the one if nobody is abroad
	var lost_way := 0  # voyages that are none, or that leave no fuel for the way home
	var stops := 0  # voyages home that ended on the way
	var harvested := 0.0
	var before: PackedInt32Array

	func _init(from_seed: int) -> void:
		super(from_seed)
		due_books.assign(_copy())
		before = due_books[HOME]

	func _copy() -> Array:
		return books.map(func(book: PackedInt32Array) -> PackedInt32Array: return book.duplicate())

	func write(what: String, who: int, at: int, amount: float = 0.0, spent: float = 0.0, site: int = NOBODY, date: int = season) -> void:
		super(what, who, at, amount, spent, site, date)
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

	func _travel(band: int, planet: int) -> void:
		sent.assign([books[place[band]].duplicate()])
		var way := voyages.homeward[place[band]] == planet  # on it he may be without the fuel for anything else
		lost_way += int(not (way or planet in Bots.reach(self, band)))
		super(band, planet)
		unknown += int(deeds[band].any(func(line: Array) -> bool: return line[LINE] >= books[planet][line[PLACE]]))

	func _followers() -> int:
		var gains := 0.0
		for at in planets + 1:
			for i in range(before[at], due_books[HOME][at]):
				gains += ledgers[at][i][4] if ledgers[at][i][1] == "home" else 0.0
		before = due_books[HOME].duplicate()
		var roams := {}
		for line in history:
			if line[LINE] < before[line[3]] and line[1] not in ["raid", "beaten", "paid", "struck"]:
				roams[line[2]] = line[1] in ["gone", "left"]
		var abroad := roams.values().has(true)
		var many := super()
		var fair := gains / 0.424
		unasked += int(many < floori(fair) or many > floori(fair) + 1 or many < int(not abroad)) if abroad or fair >= 1.0 else int(many != 1)
		return many

	func end() -> void:
		for band in out:
			if land[band] != NOBODY:
				harvested += places[land[band]][1] * places[land[band]][5] * maxf(1.0 - missed[band], 0.0)
		super()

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
	_country()
	_raids()
	_wear()
	_holdings()
	_people()
	_prospects()
	_moves()
	_answers()
	_offers()
	_knowing()
	_setting_out()
	_abroad()
	_home()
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
	# a style that would winter does nothing at the stop, and rests at home until it is fit
	game = Career.new(1, 1)
	game.place[0] = 9
	game.fuel[0] = 32.0
	game.fit[0] = 0.5
	game.best[0] = 0.9
	game.hoard[0] = 1.0
	for stop: int in [4, Career.HOME, Career.HOME]:
		Bots.act(game, 0, [PackedFloat64Array([0.0, 1.0, 1.0, 0.6, 0.0])])
		_is("one voyage", game.place[0] == stop and game.land[0] == Career.NOBODY)
	game.fit[0] = 0.55
	Bots.act(game, 0, [PackedFloat64Array([1.0, 0.0, 1.0, 0.6, 0.0])])
	_is("fit for him is of what he can still be", game.place[0] != Career.HOME)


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
		game._travel(0, 4)
		_near("he left with it", game.fuel[0], case[1] - 1.073, 0.001)
		_near("and paid", game.loot[0], case[2])
		_near("no more than that", game.fuel_money, case[0] - case[2])
		_near("nor out of what is put by", game.hoard[0], 1.0)
	for loot: float in [0.0, 0.004, 0.005]:
		var game := Career.new(1, 1)
		game._travel(0, 1)
		game.loot[0] = loot
		_is("GJ 3323 for %.3f" % loot, (9 in Bots.reach(game, 0)) == (loot == 0.005))


## Ordinary ships go by the jumps: from Sol to Alpha Centauri always, to Procyon one time in three, and between planets 2 and 8, two jumps
## apart, one in two. Whoever goes comes back: both ends learn.
func _visitors() -> void:
	var met := [0, 0, 0]
	for i in 3000:
		var game := Career.new(i, 1)
		for at: int in [Career.HOME, 0, 1, 2, 8]:
			game.write("beaten", 0, at)
		var ends := [[Career.HOME, 0], [Career.HOME, 1], [2, 8]]
		game._visits()
		for k in 3:
			var one: int = ends[k][0]
			var two: int = ends[k][1]
			_is("both or neither", (game.newest(one, two)[1] == "beaten") == (game.newest(two, one)[1] == "beaten"))
			met[k] += int(game.newest(one, two)[1] == "beaten")
	_near("one jump", met[0] / 3000.0, 1.0)
	_near("three", met[1] / 3000.0, 1.0 / 3.0, 0.03)
	_near("two", met[2] / 3000.0, 0.5, 0.03)


## A place on planet 7 that can yield `living`, fully peopled if somebody holds it, in a country where nothing else is.
func _site(game: Career, living: float, holder: int = Land.FOLK, country: Array = [_empty(1e-9)], people: float = -1.0) -> Array:
	var site := [7, living, holder, Career.NOBODY, country, people if people >= 0.0 else float(holder != Land.EMPTY)]
	game._number(site)
	return site


func _empty(living: float) -> Array:
	return [7, living, Land.EMPTY, Career.NOBODY, [], 0.0]


## A band with land that is already fully peopled.
func _landed(game: Career, band: int, living: float) -> void:
	var site := _site(game, living, Land.EMPTY)
	game.settle(band, site, "settled")
	site[Land.PEOPLE] = 1.0


## A fifth of all places are worth more than half the best and half have somebody living there. There is always more country, and what bands do
## takes nothing from the planet.
func _country() -> void:
	var game := Career.new(5, 1)
	game._travel(0, 7)
	for i in TRIES / 4:
		game._look(0)
	var all := game.known(0)
	_is("as many as he has looked at", all.size() == TRIES)
	_near("few are good", all.filter(func(site: Array) -> bool: return site[1] > 0.5).size() / float(TRIES), 0.2, 0.025)
	var feeding := all.filter(func(site: Array) -> bool: return site[1] >= 1.0 / 600.0)
	_near("half of those that feed anybody are held", feeding.filter(func(site: Array) -> bool: return site[2] == Land.FOLK).size() / float(feeding.size()),
		0.5, 0.03)
	_is("the others are empty", all.all(func(site: Array) -> bool: return site[2] == Land.EMPTY or site[1] >= 1.0 / 600.0))
	var best := Land.pick(all, false)
	_is("those have all their people, the others none", all.all(func(site: Array) -> bool: return site[5] == float(site[2] == Land.FOLK)))
	_is("the best that somebody holds", best[2] == Land.FOLK and all.all(func(site: Array) -> bool: return site[1] <= best[1] or site[2] == Land.EMPTY))
	_is("none is nothing", Land.pick([best], true).is_empty())
	var living: float = best[1]
	for i in 50:
		if game.alive(0):
			game.raid(0, best)
	_is("fifty raids on it leave it what it was", best[1] == living and best[2] == Land.FOLK)
	_is("and it has one number", game.places == [best] and game.sites[7] == [best])


## A fit crew slips through nine times in ten and carries off three tenths. If not, a quarter dies, and it is wiped out one time in four. At
## half its fitness it slips through 45 times in 100, and else has 0.375 of its crew left, and is wiped out 625 times in 1000.
func _raids() -> void:
	for fit: float in [1.0, 0.5]:
		var won := 0
		var dead := 0
		for i in TRIES:
			var game := Career.new(i, 1)
			game._travel(0, 7)
			game.fit[0] = fit
			if game.raid(0, _site(game, 0.6)):
				won += 1
				_near("three tenths of it", game.loot[0], 0.18)
				_near("with all his crew", game.force[0], 1.0)
				_is("it is told", game.history[-1].slice(0, 5) == [0, "raid", 0, 7, 0.3 * 0.6] and game.history[-1][6] == 0)
			else:
				_near("nothing carried off", game.loot[0], 0.0)
				_near("what is left of the crew", game.force[0], 0.75 * fit)
				dead += int(not game.alive(0))
				_is("the dead are told of", game.alive(0) or game.history[-1][1] == "dead")
		_near("slips through", won / float(TRIES), 0.9 * fit, 0.025)
		_near("wiped out", dead / float(TRIES - won), 1.0 - 0.75 * fit, 0.07 if fit == 1.0 else 0.03)
	# a man with land loses half a season's living by going, and four tenths by being raided
	var game := Career.new(3, 3)
	for band in 3:
		game._travel(band, 7)
	_landed(game, 1, 0.8)
	_landed(game, 2, 0.5)
	game.fit[2] = 2.0
	game.raid(2, game.places[game.land[1]])
	game.end()
	_near("the raided has six tenths", game.hoard[1], 0.6 * 0.8)
	_near("the raider half of his own and what he took", game.hoard[2], 0.5 * 0.5 + 0.3 * 0.8)
	game.begin()
	game.end()
	_near("the season after all of it", game.hoard[1], 1.6 * 0.8)


## Season by season without weight 0.875, 0.765625 of the fitness is left, and a tenth of each loss is for good. A raid is no rest. At home, or on
## land, 0.35 of what can mend does, a season.
func _wear() -> void:
	var game := Career.new(1, 3)
	for band in 2:
		game._travel(band, 7)
	game.end()
	_near("after one", game.fit[0], 0.875)
	_near("at best", game.best[0], 0.9875)
	_near("at home all of it", game.fit[2], 1.0)
	game.fit[0] = 2.0
	game.raid(0, _site(game, 0.5))
	game.fit[0] = 0.875
	game.end()
	_near("after two, with a raid", game.fit[0], 0.765625)
	_near("at best", game.best[0], 0.9765625)
	_near("the same without", game.fit[1], 0.765625)
	game.settle(0, _site(game, 0.5, Land.EMPTY), "settled")
	game.end()
	_near("on land", game.fit[0], 0.765625 + 0.35 * (0.9765625 - 0.765625))
	game.go_home(1)
	game.end()
	_near("at home, after three", game.fit[1], 0.669921875 + 0.35 * (0.9669921875 - 0.669921875))
	for season in 200:
		game.end()
	_near("never all", game.fit[1], 0.9669921875, 1e-6)
	_near("so much of the chance", game.slip(1), 0.9 * 0.9669921875, 1e-6)
	game.wear = 0.0
	game._travel(1, 7)
	game.end()
	_near("without wear none", game.fit[1], 0.9669921875, 1e-6)


## Every place has one holder and every holder one place.
func _holdings() -> void:
	var game := Career.new(1, 3)
	for band in 3:
		game._travel(band, 7)
	var empty := _site(game, 0.7, Land.EMPTY)
	game.loot[0] = 0.2
	game.settle(0, empty, "settled")
	_is("he holds it", empty[2] == 0 and game.land[0] == empty[3])
	_near("told with what it can yield", game.history[-1][4], 0.7)
	_near("what he had is put by", game.hoard[0], 0.2)
	game.end()
	_near("his crew has made a tenth of the best", game.hoard[0], 0.2 + 0.1)
	var big := _site(game, 0.9, Land.FOLK, [_empty(1e-9)], 0.5)
	game.divide(1, big, 0.3)
	_near("what is left", big[1], 0.6)
	_near("with as many people to the acre", big[5], 0.5)
	_near("what he has", game.places[game.land[1]][1], 0.3)
	_near("with its share of the people and his crew", Land.yields(game.places[game.land[1]]), 0.15 + 0.1)
	_is("the same country", is_same(game.around(big), game.around(game.places[game.land[1]])))
	var other := _site(game, 0.8, Land.EMPTY)
	empty[5] = 0.5
	game.settle(0, other, "given")
	_is("who moves leaves the old to those he brought there", empty[2] == Land.FOLK and other[2] == 0)
	_near("and takes his crew", Land.yields(empty), 0.35 - 0.1)
	game._die(0)
	_is("where there was only his crew nobody is left", other[2] == Land.EMPTY and other[5] == 0.0 and game.land[0] == Career.NOBODY)
	# sixty on land for 300: 0.7 are born in the first season, 1.5 in two
	for seasons: int in [1, 2]:
		var brief := Career.new(1, 1)
		brief._travel(0, 7)
		var site := _site(brief, 0.5, Land.EMPTY)
		brief.settle(0, site, "settled")
		for i in seasons:
			brief.end()
		brief.leave(0)
		_is("less than one is nobody", (site[2] == Land.EMPTY) == (seasons == 1) and (site[5] == 0.0) == (seasons == 1))
	game.leave(1)
	_is("who leaves has none", game.land[1] == Career.NOBODY and game.history[-1][1] == "left")
	_is("and the others stay", game.places[2][2] == Land.FOLK)


## A tenth of the people the best land feeds is a crew, and as many more cost an outfit, 0.424: a holding of 0.5 lacks four such, for 1.696.
## Those who are there grow by 0.015 of themselves a season where there is room, half that where half is taken.
func _people() -> void:
	var game := Career.new(1, 2)
	game._travel(0, 7)
	_near("half a crew", Land.manned(0.05, 0.5), 0.1)
	_near("poor land is full with less", Land.manned(0.05, 0.02), 1.0)
	game.hoard[0] = 1.0
	var site := _site(game, 0.5, Land.EMPTY)
	game.settle(0, site, "settled")
	_near("a crew", site[5], 0.2)
	game.bring(0, 0.424)
	_near("as many more", site[5], 0.4)
	_near("paid for", game.hoard[0], 0.576)
	_is("and told", game.history[-1].slice(1, 5) == ["brought", 0, 7, 0.424])
	game.end()
	_near("they have made", game.hoard[0], 0.576 + 0.2)
	_near("and grown", site[5], 0.4 + 0.015 * 0.4 * 0.6)
	game.bring(0, 100.0)
	_near("no more than he has", game.hoard[0], 0.0)
	game.hoard[0] = 100.0
	game.bring(0, 100.0)
	_near("nor than there is room for", site[5], 1.0)
	var lines := game.history.size()
	game.bring(0, 100.0)
	_is("full is full", game.history.size() == lines and game.hoard[0] > 98.0)
	# a thinly peopled holding is hardly worth raiding
	var thin := _site(game, 0.9, Land.FOLK, [_empty(1e-9)], 0.1)
	game._travel(1, 7)
	game.fit[1] = 2.0
	game.raid(1, thin)
	_near("three tenths of what it yields now", game.loot[1], 0.027)
	_is("whom he raids", Bots.prey(game, 1) == site)
	_near("news tells of what is yielded, and of what empty land could", game.history[-1][7], 0.5)
	game.sites[7].assign([thin])
	game.write("raid", 1, 7)
	_near("news tells what it yields now", game.history[-1][Career.RICHEST], 0.09)


## Over two seasons without growth, land of 0.5 with a crew: 0.1 and 0.1. With 0.424 spent at once 0.2 and 0.2, less that. With all spent that
## it brings, 0.1, then for that 0.1 / 4.24 more people.
func _prospects() -> void:
	_near("nothing spent", Land.prospect(0.5, 0.2, 0.424, 0.0, 4.24, 0.0, 2), 0.1)
	_near("what he brings spent", Land.prospect(0.5, 0.2, 0.0, 1.0, 4.24, 0.0, 2), (0.1 - 0.1 + 0.1 + 0.1 / 4.24) / 2.0)
	_near("his money too", Land.prospect(0.5, 0.2, 0.424, 1.0, 4.24, 0.0, 2), (0.2 + 0.2 + 0.2 / 4.24 - 0.424 - 0.2) / 2.0)
	_near("full land what it yields", Land.prospect(0.5, 1.0, 9.0, 1.0, 4.24, 0.015, 20), 0.5)
	# it says what then happens
	var game := Career.new(1, 1)
	game._travel(0, 7)
	game.hoard[0] = 0.7
	var said := Bots.own(game, 0, 0.8, 0.0, 0.6)
	game.settle(0, _site(game, 0.8, Land.EMPTY), "settled")
	for season in 20:
		game.bring(0, 0.6 * game.hoard[0])
		game.end()
	_near("twenty seasons as foretold", (game.hoard[0] - 0.7) / 20.0, said)


## Who has land moves to empty land he knows if it promises more than his own does as it now is.
func _moves() -> void:
	for case: Array in [[0.2, true], [1.0, false]]:
		var game := Career.new(1, 1)
		game._travel(0, 7)
		var better := _empty(0.9)
		var own := _site(game, 0.5, Land.EMPTY, [better])
		game.settle(0, own, "settled")
		own[5] = case[0]
		Bots.act(game, 0, [PackedFloat64Array([1.0, 0.0, 0.0, 0.0, 1.0])])
		_is("from land peopled %.1f" % case[0], (better[2] == 0) == case[1])


## A holding of 0.8 raided for the first time by a man without land: bearing it costs 1/2 * 0.9 * 0.4 * 0.8 * 20 = 2.88, paying 4.32. He
## keeps quiet for 1.05 * 0.27 * 0.8 / 1.2 = 0.189: to give him so much of its own costs 3.78, an empty place at least as good nothing.
func _answers() -> void:
	var told := func(all: Array) -> Array: return all.map(func(choice: Array) -> String: return choice[1])
	var cost := func(all: Array, what: String) -> float: return all.filter(func(choice: Array) -> bool: return choice[1] == what)[0][0]
	var game := Career.new(1, 2)
	game._travel(0, 7)
	var site := _site(game, 0.8)
	game.write("raid", 0, 7, 0.24, 0.0, site[3])
	var all := Bots.choices(game, site, 0, false)
	_is("bear, share, pay", told.call(all) == ["ignore", "share", "pay"])
	_near("to bear it", all[0][0], 2.88)
	_near("to share", all[1][0], 3.78)
	_near("this much", all[1][2], 0.189)
	_near("to pay", all[2][0], 4.32)
	for i in 3:
		game.write("beaten" if i == 0 else "raid", 0, 7, 0.24, 0.0, site[3])
	all = Bots.choices(game, site, 0, false)
	_is("after four it shares", told.call(all) == ["share", "pay", "ignore"])
	_near("sure as 4 in 5", all[2][0], 4.608)
	_near("a payment refused brings him for sure", cost.call(Bots.choices(game, site, 0, true), "ignore"), 5.76)
	# a crew without money makes of empty land in 20 seasons what prospect says, and that must be enough
	for case: Array in [[0.18, false], [0.2, false], [0.4, true]]:
		site = _site(game, 0.8, Land.FOLK, [_empty(case[0])])
		game.write("raid", 0, 7, 0.24, 0.0, site[3])
		all = Bots.choices(game, site, 0, false)
		_is("an empty place", ("find" in told.call(all)) == case[1])
		_is("if it is good enough", (Land.prospect(case[0], 0.1 / case[0], 0.0, 1.0, 4.24, 0.015, 20) >= 0.189) == case[1])
		_is("costs nothing", not case[1] or (all[0][1] == "find" and all[0][0] == 0.0))
	site = _site(game, 0.8, Land.FOLK, [0.9, 0.5, 0.1, 0.45].map(_empty))
	game.write("raid", 0, 7, 0.24, 0.0, site[3])
	_near("the least that is enough", Bots.choices(game, site, 0, false)[0][2][1], 0.45)
	# half peopled the same land is worth half as much to raid, and what he gives of it must be twice as large
	game = Career.new(1, 2)
	game._travel(0, 7)
	site = _site(game, 0.8, Land.FOLK, [_empty(1e-9)], 0.5)
	game.write("raid", 0, 7, 0.12, 0.0, site[3])
	all = Bots.choices(game, site, 0, false)
	_near("to bear it", all[0][0], 1.44)
	_near("this much", all[1][2], 0.189)
	_near("which costs him", all[1][0], 1.89)
	# with land of 0.6 he keeps quiet for a little more of it, and is raided back only if it would stop him: his 0.216 against 1.4 times his land
	game = Career.new(1, 2)
	game._travel(0, 7)
	_landed(game, 0, 0.6)
	site = _site(game, 0.8)
	game.write("raid", 0, 7, 0.24, 0.0, site[3])
	all = Bots.choices(game, site, 0, false)
	_near("to go back at him", cost.call(all, "strike"), 0.8 - 0.27 * 0.6)
	_is("is cheapest", told.call(all)[0] == "strike" and "share" not in told.call(all))
	game.places[0][1] = 0.154
	_is("who would come all the same is not struck", "strike" not in told.call(Bots.choices(game, site, 0, false)))
	var hit := 0
	for i in TRIES / 4:
		game = Career.new(i, 2)
		for band in 2:
			game._travel(band, 7)
			_landed(game, band, 0.6)
		game.strike(game.places[1], 0)
		game.end()
		if game.history.any(func(deed: Array) -> bool: return deed[1] == "struck"):
			hit += 1
			_near("he loses four tenths", game.hoard[0], 0.36)
			_near("who struck has half his season and three tenths of the other's", game.hoard[1], 0.3 + 0.18)
		else:
			_near("or nothing", game.hoard[0], 0.6)
	_near("nine times in ten", hit / (TRIES / 4.0), 0.9, 0.035)


## Who will not have what he is offered is dealt with as is next cheapest; who takes it has it. Who is paid is paid each time he comes.
func _offers() -> void:
	for least: float in [0.2, 0.9]:
		var game := Career.new(1, 1)
		game._travel(0, 7)
		game.fit[0] = 2.0
		var site := _site(game, 0.8, Land.FOLK, [_empty(0.6)])
		Bots.raid(game, 0, site, [PackedFloat64Array([least, 1.0, 0.0, 0.0, 1.0])])
		_is("0.6 for one who wants %.1f" % least, (game.land[0] != Career.NOBODY) == (least == 0.2))
		_is("given", least > 0.2 or (game.history[-1][1] == "given" and site[4][0][2] == 0))
	var game := Career.new(1, 1)
	game._travel(0, 7)
	game.fit[0] = 2.0
	var site := _site(game, 0.8)
	var never: PackedFloat64Array = [1.0, 1.0, 0.0, 0.0, 1.0]
	for i in 4:
		Bots.raid(game, 0, site, [never])
	_is("borne three times, then to be paid for", game.payers[0].has(site[3]))
	game.fit[0] = 0.0
	Bots.raid(game, 0, site, [never])
	_near("which takes no slipping in", game.loot[0], 4 * 0.24 + 0.216)
	_is("and goes on", game.payers[0].has(site[3]) and game.history[-1][1] == "paid")
	# who wants no more than a share has it, with the people on it
	game = Career.new(1, 1)
	game._travel(0, 7)
	game.fit[0] = 2.0
	site = _site(game, 0.8)
	for i in 4:
		if game.land[0] == Career.NOBODY:
			Bots.raid(game, 0, site, [PackedFloat64Array([0.15, 1.0, 0.0, 0.0, 1.0])])
	_is("a share", game.history[-1][1] == "shared")
	_near("peopled", Land.yields(game.places[game.land[0]]), 0.189)


## A band knows the places the planet's ledger tells of and the country it has seen. What others have seen, and what is done where no ship has
## come from, it does not.
func _knowing() -> void:
	var game := Career.new(1, 2)
	for band in 2:
		game._travel(band, 7)
	game._look(0)
	_is("his four", game.known(0).size() == 4 and game.known(1).is_empty())
	var one: Array = game.seen[0][0]
	one[2] = Land.FOLK
	game.fit[0] = 2.0
	game.raid(0, one)
	_is("a deed tells of a place", game.known(1) == [one] and game.known(0).size() == 4)
	game.settle(0, game.seen[0][1], "settled")
	_is("who settles knows what is round him", game.known(0).size() == 5 and game.places[game.land[0]] not in game.known(0))
	game._travel(1, 2)
	_is("elsewhere nobody knows a place", game.known(1).is_empty())
	game._look(1)
	_is("but what he sees", game.known(1).size() == 4)
	# a rich holding, and empty land, count only once a ship has told
	game = Career.new(1, 2)
	game.places.clear()
	var style: PackedFloat64Array = [0.1, 0.0, 0.0, 0.0, 1.0]
	var never: PackedFloat64Array = [0.95, 0.0, 0.0, 0.0, 1.0]
	var plain := Bots.hopes(game, 1, 7, style)
	_near("what a raid is worth in a country nobody knows, less the fuel", plain, 0.27 * Bots.promise - 23.121 * 0.002, 1e-3)
	_site(game, 1.0)
	_site(game, 0.9, Land.EMPTY)
	game.write("raid", 0, 7, 0.3, 0.0, 0)
	_near("nobody has told", Bots.hopes(game, 1, 7, style), plain)
	game._bring(game.books[7], Career.HOME)
	_near("the land", Bots.hopes(game, 1, 7, style), Land.prospect(0.9, 0.1 / 0.9, 0.0, 1.0, 4.24, 0.015, 20) - 23.121 * 0.002, 1e-3)
	_near("for one who wants no less the raid", Bots.hopes(game, 1, 7, never), 0.27 - 23.121 * 0.002, 1e-3)
	game.fit[1] = 0.5
	_near("half as much for one half as fit", Bots.hopes(game, 1, 7, never), 0.135 - 23.121 * 0.002, 1e-3)


## The world begins with one, as nobody is abroad. An outfit is 0.3 for the crew and 62 * 0.002 for the tank, 0.424. Loot of 2.5 outfits
## brought home sends two or three the season after and then nobody. Nothing else that is heard of sends anybody.
func _setting_out() -> void:
	var game := Career.new(1)
	_near("an outfit", Career.OUTFIT, 0.424)
	_is("nobody to begin with", game.out.is_empty())
	_is("then one", _sent(game) == 1 and game.history == [[0, "new", 0, Career.HOME, 0.0, 0.0, Career.NOBODY, 0.0, 0.0, 1]])
	_near("with a full crew", game.force[0], 1.0)
	_near("fit", game.fit[0], 1.0)
	_near("a full tank", game.fuel[0], 62.0)
	_near("and no money", game.hoard[0] + game.loot[0], 0.0)
	_is("another while he is not gone", _sent(game) == 1)
	var three := 0
	for i in 1000:
		game = Career.new(i, 3)
		game._travel(1, 7)
		game._travel(0, 7)
		game.loot[0] = 2.5 * 0.424
		_is("loot not yet home sends nobody", _sent(game) == 0)
		game.fuel[0] = 62.0
		game.go_home(0)
		var many := _sent(game)
		three += int(many == 3)
		_is("two or three", many in [2, 3])
		_is("and nobody a second time", _sent(game) == 0)
	_near("a fraction is a chance", three / 1000.0, 0.5, 0.05)
	for what: String in ["raid", "paid", "struck", "dead", "new", "settled", "given", "shared"]:
		_near("no gain in: " + what, Career.new(1)._gain([0, what, 0, 1, 0.9, 0.0, 0, 1.0, 1.0, 1]), 0.0)
	game = Career.new(1, 3)
	game._travel(1, 7)
	game._travel(2, 7)
	game.settle(2, _site(game, 0.5, Land.EMPTY), "settled")
	game.write("home", 0, Career.HOME, 1000.0)
	_is("no more than the cap, those on land not counted", _sent(game) == Career.MOST - 2 and game.out.size() == Career.MOST + 1)


## A season's beginning without ordinary ships. Returns how many set out.
func _sent(game: Career) -> int:
	var before := game.force.size()
	var near := Career.voyages.near
	var none: Array[PackedInt32Array] = []
	none.resize(near.size())
	Career.voyages.near = none
	game.begin()
	Career.voyages.near = near
	return game.force.size() - before


func _abroad() -> void:
	var game := Career.new(1, 1)
	_is("at home", _sent(game) == 1)
	game = Career.new(1, 1)
	game._travel(0, 7)
	_is("home has seen him go", _sent(game) == 0)
	game.settle(0, _site(game, 0.5, Land.EMPTY), "settled")
	_is("land nobody has told of", _sent(game) == 0)
	game._bring(game.books[7], Career.HOME)
	_is("who has land is not abroad", _sent(game) == 1)
	game.write("raid", 0, 7, 0.1)
	game._bring(game.books[7], Career.HOME)
	_is("whatever he does there", _sent(game) == 1)
	game.leave(0)
	_is("nor when he leaves it and home has not heard", _sent(game) == 1)
	game._bring(game.books[7], Career.HOME)
	_is("then he is again", _sent(game) == 0)
	game.go_home(0)
	_is("until he is back", _sent(game) == 1)


## Home from abroad with half a crew and 30 light-years of fuel: 0.15 for crew and 0.1048 for the 52.397 that fill the tank, as
## Procyon is 20.397 away. With 0.12 the tank is filled first and 0.0152 is left for a twentieth of a crew. With 0.02 the tank gets 10.
## The nearest planet is 4.340 out and as much back: 8.603 is too little.
func _home() -> void:
	for case: Array in [[0.4, 0.4 - 0.15 - 0.104794, 1.0, 62.0], [0.12, 0.0, 0.5 + 0.015206 / 0.3, 62.0], [0.02, 0.0, 0.5, 19.603]]:
		var game := Career.new(1, 1)
		game.force[0] = 0.5
		game.fuel[0] = 30.0
		game.loot[0] = case[0]
		game.place[0] = 1
		game.go_home(0)
		_near("what he puts by", game.hoard[0], case[1], 1e-5)
		_near("his crew", game.force[0], case[2], 1e-4)
		_near("his tank", game.fuel[0], case[3], 1e-3)
		var lines := game.history.size()
		game.go_home(0)
		_is("who is at home stays there", game.history.size() == lines)
	var game := Career.new(1, 1)
	game.fuel[0] = 20.397 + 8.603
	game.place[0] = 1
	game.go_home(0)
	_is("who cannot go out again breaks up", not game.alive(0) and game.history[-1][1] == "dead")


## All money comes from land at a season's end and from raids, and goes to refits, to fuel and with the dead.
func _histories() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var raided := {}
	var whats := {}
	var stops := 0
	for i in SEEDS:
		var pool := range(1 + i % 4).map(func(_b: int) -> PackedFloat64Array: return Bots.random_style(Bots.BAND_DIALS, dice))
		var bands := []
		var game := Traced.new(i)
		var again := Bots.play(Career.new(i), [], pool)
		for season in Career.SEASONS:
			Bots.play_season(game, bands, pool)
			_is("no more than the cap", Array(game.out).filter(func(band: int) -> bool: return game.land[band] == Career.NOBODY).size() <= Career.MOST)
			_is("each has a style", bands.size() == game.force.size())
			for band in game.out:
				var own := game.land[band]
				_is("land and holder agree", own == Career.NOBODY or (game.places[own][2] == band and game.places[own][0] == game.place[band]))
				_is("nobody runs dry", game.fuel[band] >= 0.0 and game.force[band] > 0.0 and game.force[band] <= 1.0)
				_is("fitness is a part", game.fit[band] > 0.0 and game.fit[band] <= game.best[band] + 1e-9 and game.best[band] <= 1.0)
				_is("nobody owes", game.hoard[band] >= 0.0 and game.loot[band] >= 0.0)
		for number in game.places.size():
			var site := game.places[number]
			_is("a place is a part", site[1] >= 0.0 and site[1] <= 1.0 and site[5] >= 0.0 and site[5] <= 1.0 and site[3] == number)
			_is("only empty places have nobody", (site[2] == Land.EMPTY) == (site[5] == 0.0))
			_is("the dead hold nothing", site[2] < 0 or game.land[site[2]] == number)
		var made := game.harvested
		var struck := 0.0
		for deed in game.history:
			whats[deed[1]] = true
			match deed[1]:
				"raid", "paid":
					raided[deed[3]] = true
					made += deed[4]
					_is("three tenths at most", deed[4] <= 0.3)
				"home":
					made -= deed[5]
				"brought":
					made -= deed[4]
				"dead":
					made -= deed[4] + deed[5]
				"struck":
					struck += 0.75 * deed[4]  # three tenths are carried off of the four he loses, by those who are counted
		var gap := _sum(game.hoard) + _sum(game.loot) - made + game.fuel_money
		_is("money is whole", gap > -1e-7 and gap < struck + 1e-7)
		_is("every number came with a ship", game.books == game.due_books and game.ships > 0 and game.astray == 0)
		_is("a visitor's own deeds come with him", game.unknown == 0)
		_is("no voyage but those there are, with the fuel to come home", game.lost_way == 0)
		stops += game.stops
		_is("whoever set out had heard of a gain, or nobody was abroad", game.unasked == 0)
		_is("the same seed plays the same", game.history == again.history and game.hoard == again.hoard and game.books == again.books)
	_is("every planet has been raided", raided.size() == 12)
	for what: String in ["raid", "beaten", "paid", "struck", "settled", "given", "shared", "brought", "home", "dead"]:
		_is("there has been: " + what, whats.has(what))
	_is("and some have come home by a stop", stops > 0)


func _sum(values: PackedFloat64Array) -> float:
	return Array(values).reduce(func(sum: float, value: float) -> float: return sum + value, 0.0)
