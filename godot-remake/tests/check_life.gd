extends Node
## Holds scripts/core/life.gd and the chart of life_play.gd: that a person's moves are what any band's are, that the chart
## tells only what ships have brought, and that the same answers give the same life. Lives are led by answers drawn at random.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_life.tscn

const Career = preload("res://scripts/core/career.gd")
const Land = preload("res://scripts/core/land.gd")
const Court = preload("res://scripts/core/small_court.gd")
const Bots = preload("res://scripts/core/career_bots.gd")
const Habits = preload("res://tests/life_habits.gd")
const Life = preload("res://scripts/core/life.gd")
const Play = preload("res://tests/life_play.gd")
const Run = preload("res://tests/evolve_run.gd")
const Worlds = preload("res://tests/check_career.gd")

const LIVES := 40
const TWINS := 60
const PARTS: Array[String] = ["raiding", "on land"]


## life_play.gd with its answers drawn at random and its text kept.
class Scripted:
	extends Play
	var said := PackedStringArray()
	var asked := ""
	var dice := RandomNumberGenerator.new()
	var check: Callable
	var led: Life
	var tally := [0, 0]  # answers in each part
	var seasons := [0, 0]
	var most := 0  # answers in one season
	var _now := 0
	var _part := 0

	func _say(text: String) -> void:
		asked = text
		if text.begins_with("\nSEASON"):
			_part = int(led != null and led.game.land[led.you] != Career.NOBODY)
			seasons[_part] += 1
			_now = 0
		super(text)

	func _put(line: String) -> void:
		said.append(line)

	func _read() -> String:
		tally[_part] += 1
		_now += 1
		most = maxi(most, _now)
		var draw := dice.randi_range(0, 9)
		if draw < 3:
			return ""
		if asked.begins_with("Go where"):
			return "h" if draw > 7 or asked.contains("no fuel") else LETTERS[dice.randi_range(0, Career.planets - 1)]
		if asked.contains("n nothing"):
			if draw == 9 and asked.contains("x leave"):
				return "x"
			return "%s %d" % ["l" if draw > 6 or not asked.contains("r raid") else "a" if draw > 4 and asked.contains("a ask") else "r", dice.randi_range(1, 9)]
		if asked.begins_with("  They offer") or asked.begins_with("  They would"):
			return str(draw % 2)
		if asked.begins_with("  Your answer"):
			return str(dice.randi_range(1, 4))
		if asked.begins_with("  Spend"):
			return str(10 * draw)
		return str(draw % 3)

	func turn(life: Life) -> void:
		led = life
		check.call(self, life)
		super(life)


var _bad := 0
var _checked := 0
var _pairs: Array[Array] = []


func _ready() -> void:
	_refused()
	_land()
	_price()
	_choices()
	_groups()
	_lodged()
	_twins()
	_lives()
	print("life: %d checked, %d wrong" % [_checked, _bad])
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


## Whatever really becomes of the places, his own land aside, leaves his screen as it is, and so does what others see and have in their books.
func _screen_is_blind(play: Play, life: Life) -> void:
	var game := life.game
	var other := 1 if life.you == 0 else 0
	if other >= game.force.size():
		return
	var before := play.chart(life) + play.places(life, play._sites(life))
	var seen := game.seen[other].duplicate()
	game.seen[other].append([game.place[life.you], 0.99, Land.EMPTY, Career.NOBODY, Vector3i(-1, 0, 0), 0.0])
	var were := game.places.map(func(site: Array) -> Array: return site.duplicate())
	var books: Array = game.folk_books.values() + range(game.force.size()).filter(func(band: int) -> bool: return band != life.you).map(
		func(band: int) -> Array: return game.band_books[band])
	var said := books.map(func(book: Array) -> Array: return book.duplicate())
	for site in game.places:
		if site[Land.NUMBER] != maxi(game.land[life.you], game.lodging[life.you]):
			site[Land.PEOPLE] = 0.5
			site[Land.LIVING] = 0.99
	var lies := Career.Books.blank(Career.planets + 1)
	for site in game.places:
		lies[site[Land.PLANET]][site[Land.NUMBER]] = [game.season * Career.Books.DAY, Land.EMPTY, 0.99, 0.5]
	for book: Array in books:
		book.assign(lies)
	for line in before.split("\n"):
		_is("a row fits: " + line, line.length() <= Play.WIDE)
	_is("the screen shows only what he has seen and ships have brought", play.chart(life) + play.places(life, play._sites(life)) == before)
	game.seen[other].assign(seen)
	for i in were.size():
		game.places[i].assign(were[i])
	for i in books.size():
		books[i].assign(said[i])


## The person is alone in the world with two bands who set out after him.
func _alone(from_seed: int) -> Life:
	var life := Life.new(from_seed)
	for i in 2:
		life.game.set_out()
		life.bands.append(life.pool[0])
	return life


## A person who settles the first season on land worth 0.6 and does nothing more.
class Settler:
	extends Habits.Habit
	var raided := 0

	func _init() -> void:
		super([0, false, 0.0, 1.0])

	func turn(life: Life) -> void:
		life.visit(2)
		var site := [2, 0.6, Land.EMPTY, Career.NOBODY, Vector3i(-1, 0, 0), 0.0]
		life.game.cells[2][site[Land.CELL]] = site
		life.settle(site)

	func answers(_life: Life, _site: Array, _band: int, choices: Array) -> Array:
		raided += 1
		return choices.filter(func(choice: Array) -> bool: return choice[1] == "pay")[0]


## He lives there with his crew, brings people for what they cost any band, and has what they make. He leaves when he likes.
func _land() -> void:
	var life := Life.new(3)
	var game := life.game
	life.play_season(Settler.new())
	_near("a crew is a sixth of what 0.6 feeds", life.holding()[Land.PEOPLE], Land.grown(1.0 / 6.0, 0.015))
	_near("the first season is his", game.hoard[life.you], 0.1)
	life.bring(0.05)
	_near("for 4.24 a season each", Land.yields(life.holding()), 0.6 * Land.grown(1.0 / 6.0, 0.015) + 0.05 / 4.24)
	game.fit[life.you] = 0.5
	life.leave()
	_near("and is as fit as he was", game.fit[life.you], 0.5)
	_is("who leaves has no land", game.land[life.you] == Career.NOBODY)
	var gone: WeakRef = weakref(life)
	life = null
	_is("a life that is done with is freed", gone.get_ref() == null)


## What the screen says 10 more a season cost is what he is charged for them, both in hundredths, and so is what it says will fill his land.
func _price() -> void:
	var life := Life.new(3)
	var game := life.game
	var play := Asked.new()
	play._texts.merge(Play.LEARNT)
	life.play_season(Settler.new())
	game.hoard[life.you] = 5.0
	play._bring(life)
	var told := RegEx.create_from_string("People come for money: (\\d+) for each 10 more").search(play.said)
	var full := RegEx.create_from_string("of your 500 on people\\? (\\d+) fill your land").search(play.said)
	_is("he is told both", told != null and full != null)
	var before := Land.yields(life.holding())
	life.bring(told.get_string(1).to_int() / 100.0)
	_near("so much brings 10 more", 100.0 * (Land.yields(life.holding()) - before), 10.0, 0.15)
	_near("and is what he pays", 100.0 * game.hoard[life.you], 500.0 - told.get_string(1).to_int(), 1e-6)
	life.bring((full.get_string(1).to_int() - told.get_string(1).to_int()) / 100.0)
	_near("so much fills his land", life.holding()[Land.PEOPLE], 1.0, 1e-9)
	_near("and no more", 100.0 * game.hoard[life.you], 500.0 - full.get_string(1).to_int(), 1.0)
	play.free()


## A raid on the person's land is answered by him, with what a rival would weigh, and costs him what it costs a rival.
func _choices() -> void:
	var life := _alone(3)
	var game := life.game
	var person := Settler.new()
	life.play_season(person)
	life._player = person
	game.missed.clear()
	game.place[1] = 2
	game.fit[1] = 2.0
	var bands := life.bands.duplicate()
	bands[life.you] = life
	Bots.raid(game, 1, life.holding(), bands)
	_is("he was asked", person.raided == 1)
	_near("he loses four tenths", game.missed[game.land[life.you]], 0.4)
	_is("and did what he chose", game.payers[1].has(game.land[life.you]))
	Bots.raid(game, 1, life.holding(), bands)
	_near("and what he pays", game.missed[game.land[life.you]], 0.4 + 0.27)


## He sails no farther than a band may, and comes home by way of a stop: GJ 3323 (9) is two voyages from Sol, by Luyten's Star (4).
func _refused() -> void:
	var life := _alone(3)
	_is("there is no such voyage", not life.visit(9) and life.game.place[life.you] == Career.HOME and life.game.fuel[life.you] == Career.TANK)
	_is("this one there is", life.visit(1) and life.game.place[life.you] == 1)
	_is("no farther without loot", not life.visit(9) and life.game.place[life.you] == 1)
	life.game.loot[life.you] = 0.1
	_is("with it, on a full tank", life.visit(9) and life.game.place[life.you] == 9)
	_near("which he has paid for", life.game.loot[life.you], 0.1 - 0.0408, 0.0001)
	life.game.fuel[life.you] = 32.0
	life.go_home()
	_is("half way", life.game.place[life.you] == 4)
	life.go_home()
	_is("home", life.game.place[life.you] == Career.HOME)


## A group asks to live on his land: he is asked, and what he says is done, once or from then on. Then he hears of his own people setting out.
func _groups() -> void:
	var play := Asked.new()
	play._texts.merge(Play.LEARNT)
	var life := Life.new(3)
	life.play_season(Settler.new())
	life._player = play
	var game := life.game
	var number := game.land[life.you]
	var ask := func(origin: int) -> bool: return life.lets(game, life.you, {"size": 0.1, "share": 0.6, "origin": origin, "band": -1, "stay": false})
	for case: Array in [["", true, true], ["0", false, true], ["1", true, true], ["3", false, false], ["", false, false], ["", false, false]]:
		var before := play.questions
		play.next = case[0]
		_is("he is asked and it is done", ask.call(Career.NOBODY) == case[1])
		if case[2] or case[0] == "3":
			_is("once", play.questions == before + 1)
		else:
			_is("no more after he has answered for good", play.questions == before)
	game.mothers[99] = number
	play.next = "2"
	_is("of his own people he is asked apart", ask.call(99) and play.questions == 5 and ask.call(99) and play.questions == 5)
	play.next = "g"
	play.at_home(life)
	var asked := play.questions
	play.next = "0"
	_is("and again if he wants", not ask.call(99) and ask.call(Career.NOBODY) and play.questions == asked + 2)
	game.write("sent", Land.FOLK, 2, 0.1, 0.0, number)
	play.at_home(life)
	_is("he is told when his own set out", play.said.contains("60 of your people set out to find a place"))
	life.all = []
	play.free()


## He asks to be let in and is told what he would keep; there he may stay, or go.
func _lodged() -> void:
	var play := Asked.new()
	play._texts.merge(Play.LEARNT)
	var life := Life.new(3)
	var game := life.game
	life._player = play
	life.all = [life]
	life.visit(1)
	game.take = 0.0
	game.growth = 0.0
	game.seen[life.you] = []
	var site := Worlds._site(game, 0.8, Land.FOLK, [], 0.5, 1)
	_is("no is no", not play._moves_in(life, site) and game.roams(life.you))
	_is("he is told", play.said.contains("They would let you keep 50 in 100 of what your crew makes, about 5 a"))
	play.next = "1"
	_is("yes is yes", play._moves_in(life, site) and game.lodging[life.you] == site[Land.NUMBER])
	life.act(game, life.you, [])
	_is("he is told where he lives", play.said.contains("You are a guest of settlers on Procyon") and game.lodging[life.you] != Career.NOBODY)
	play.next = "x"
	life.act(game, life.you, [])
	_is("he goes", game.roams(life.you) and game.history[-1][1] == "went")
	life.all = []
	play.free()


## life_play.gd that is given one answer, and Enter after it.
class Asked:
	extends Play
	var next := ""
	var said := ""
	var questions := 0

	func _put(line: String) -> void:
		said += line + "\n"

	func _read() -> String:
		questions += 1
		var answer := next
		next = ""
		return answer


## A person who makes by hand the moves a style would is, deed for deed, a band with that style, all his life, whatever season he sets out in.
func _twins() -> void:
	var ends := {"on land": 0, "dead": 0, "neither": 0}
	_pairs.resize(TWINS)
	Run.parallel(_twin, TWINS)
	for pair in _pairs:
		var life: Life = pair[0]
		var game: Career = pair[1]
		ends["dead" if not life.game.alive(life.you) else "neither" if life.game.roams(life.you) else "on land"] += 1
		_is("he is the next to set out", pair[2])
		_is("as many deeds", life.game.history.size() == game.history.size())
		for i in mini(game.history.size(), life.game.history.size()):
			var one: Array = life.game.history[i]
			_is("the same deed", one.slice(0, 4) == game.history[i].slice(0, 4) and absf(one[4] - game.history[i][4]) < 1e-6)
		_is("the same books", hash([life.game.home_book, life.game.band_books, life.game.folk_books]) == hash([game.home_book, game.band_books, game.folk_books]))
		_is("as fit", life.game.fit == game.fit and life.game.force == game.force)
		_is("the same are alive", life.game.out == game.out)
		for band in game.force.size():
			_near("the same money", life.game.score(band), game.score(band), 1e-6)
	print("  %d lives as an evolved band's twin, three in four of them begun later than the first season, the same to the end: %s" % [TWINS, ends])
	_pairs.clear()


func _twin(from_seed: int) -> void:
	var starts := 0 if from_seed % 4 == 0 else hash(from_seed) % Career.SEASONS
	var life := Life.new(from_seed, starts)
	var style: PackedFloat64Array = life.pool[from_seed % life.pool.size()]
	var person := Habits.Twin.new(style)
	var game := Career.new(from_seed)
	var bands := []
	while game.season < starts:
		Bots.play_season(game, bands, life.pool)
	var next := game.set_out() == life.you and game.season == starts
	bands.append(style)
	while not life.over():
		life.play_season(person)
		Bots.play_season(game, bands, life.pool)
	_pairs[from_seed] = [life, game, next]


func _lives() -> void:
	var seen := {}
	var tally := [0, 0]
	var seasons := [0, 0]
	var most := 0
	for from_seed in LIVES:
		var first := _lead(from_seed)
		var again := _lead(from_seed)
		_is("same seed and answers, same life", first.said == again.said and first.led.game.hoard == again.led.game.hoard)
		for line in first.said:
			_is("no line is wider than %d: %s" % [Play.WIDE, line], line.length() <= Play.WIDE)
		for deed in first.led.game.history:
			if deed[2] == first.led.you:
				seen[deed[1]] = true
		for part in 2:
			tally[part] += first.tally[part]
			seasons[part] += first.seasons[part]
		most = maxi(most, first.most)
		first.free()
		again.free()
	for what: String in ["raid", "beaten", "home", "settled", "struck", "left", "brought", "dead"]:
		_is("a life has seen: " + what, seen.has(what))
	for part in 2:
		print("  %-8s %4d seasons in %d lives, %.2f answers a season" % [PARTS[part], seasons[part], LIVES, float(tally[part]) / seasons[part]])
	print("  most answers in one season: %d" % most)


func _lead(from_seed: int) -> Scripted:
	var play := Scripted.new()
	play.dice.seed = from_seed
	play.check = _screen_is_blind
	play.live(from_seed, from_seed * 5 % Career.SEASONS if from_seed % 2 == 1 else 0)
	return play
