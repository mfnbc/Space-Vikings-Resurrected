extends Node
## Holds scripts/core/life.gd and the chart of life_play.gd: what the bridge between career and court keeps, that the chart
## tells only what ships have brought, and that the same answers give the same life. Lives are led by answers drawn at random.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_life.tscn

const Career = preload("res://scripts/core/career.gd")
const Court = preload("res://scripts/core/small_court.gd")
const Bots = preload("res://scripts/core/career_bots.gd")
const Habits = preload("res://tests/life_habits.gd")
const Life = preload("res://scripts/core/life.gd")
const Play = preload("res://tests/life_play.gd")

const LIVES := 60
const PARTS: Array[String] = ["raiding", "on land", "ruling"]


## life_play.gd with its answers drawn at random and its text kept.
class Scripted:
	extends Play
	var said := PackedStringArray()
	var asked := ""
	var dice := RandomNumberGenerator.new()
	var check: Callable
	var led: Life
	var tally := [0, 0, 0]  # answers in each part
	var seasons := [0, 0, 0]
	var most := 0  # answers in one season
	var _now := 0
	var _part := 0

	func _say(text: String) -> void:
		asked = text
		if text.begins_with("\nSEASON"):
			_part = 0 if led == null or led.court == null else 2 if led.rules() else 1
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
		if _part == 1 and dice.randf() < 0.1:
			return "leave"
		if draw < 3:
			return ""
		if asked.begins_with("Go where"):
			return "h" if draw > 7 or asked.contains("no fuel") else LETTERS[dice.randi_range(0, Career.planets - 1)]
		if asked.begins_with("  r raid"):
			return "%s %d" % ["l" if draw > 6 and asked.contains("l live") else "r", dice.randi_range(1, 9)]
		if asked.begins_with("  They offer"):
			return str(draw % 2)
		if asked.begins_with("  Your answer"):
			return str(dice.randi_range(1, 4))
		if asked.begins_with("Split"):
			return "%d %d 5" % [draw, 4 * draw]
		if asked.begins_with("Challenge"):
			return str(3 * draw)
		return str(draw % 3)

	func turn(life: Life) -> void:
		led = life
		check.call(self, life)
		super(life)

	func at_court(life: Life, pot: float, since: int) -> void:
		led = life
		super(life, pot, since)


var _bad := 0
var _checked := 0


func _ready() -> void:
	_refused()
	_seats()
	_choices()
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


## Whatever happens on the planets he is not at leaves the chart as it is, and so does a country only others have seen the list of places.
func _screen_is_blind(play: Play, life: Life) -> void:
	var game := life.game
	var other := 1 if life.you == 0 else 0
	if other >= game.force.size():
		return
	var before := play.chart(life) + play.places(life, play._sites(life))
	var seen := game.seen[other].duplicate()
	game.seen[other].append([game.place[life.you], 0.99, Career.EMPTY, Career.NOBODY, []])
	for planet in Career.planets:
		if planet != game.place[life.you]:
			game.write("raid", other, planet, 0.77)
	for line in before.split("\n"):
		_is("a row fits: " + line, line.length() <= Play.WIDE)
	_is("the screen shows only what he has seen and ships have brought", play.chart(life) + play.places(life, play._sites(life)) == before)
	game.seen[other].assign(seen)
	for planet in Career.planets:
		if planet != game.place[life.you]:
			game.ledgers[planet].pop_back()
			game.books[planet][planet] -= 1
			game.deeds[other].pop_back()
			game.history.pop_back()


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
		super([0, false, Habits.NEVER, 0.0])

	func turn(life: Life) -> void:
		life.visit(2)
		life.settle([2, 0.6, Career.EMPTY, Career.NOBODY, []])

	func answers(_life: Life, _site: Array, _band: int, choices: Array) -> Array:
		raided += 1
		return choices.filter(func(choice: Array) -> bool: return choice[1] == "pay")[0]


## His crew becomes his seat's force and his seat's force his crew, the court has what four such holdings bring in, and it splits it.
func _seats() -> void:
	for crew: float in [1.0, 0.6, 0.1]:
		var life := Life.new(3)
		var game := life.game
		var person := Settler.new()
		game.force[life.you] = crew
		life.play_season(person)
		_near("he lives there", life.holding()[Career.LIVING], 0.6)
		_near("the first season is his", game.hoard[life.you], 0.6)
		_near("a quarter a crew", life.court.force[life.seat], crew / 4.0)
		_near("one in all", _sum(life.court.force), 1.0)
		_is("he does not rule", not life.rules())
		var before := game.hoard[life.you]
		life.play_season(person)
		var made := 2.4 * life.court.revenue
		_near("then his part of four holdings", game.hoard[life.you] - before, made * life.court.split[life.seat], 1e-6)
		_near("what was not made", life.wasted, 2.4 - made)
		_near("his crew is his seat's", game.force[life.you], minf(1.0, 4.0 * life.court.force[life.seat]))
		life.leave()
		life.play_season(Habits.Habit.new([]))
		_is("who leaves has no land and no seat", life.court == null and life.seat == Career.NOBODY and game.land[life.you] == Career.NOBODY)


## A raid on the person's land is answered by him, with what a rival would weigh, and costs him what it costs a rival.
func _choices() -> void:
	var life := _alone(3)
	var game := life.game
	var person := Settler.new()
	life.play_season(person)
	life._player = person
	game.missed.fill(0.0)
	game.place[1] = 2
	game.fit[1] = 2.0
	var bands := life.bands.duplicate()
	bands[life.you] = life
	Bots.raid(game, 1, life.holding(), bands)
	_is("he was asked", person.raided == 1)
	_near("he loses four tenths", game.missed[life.you], 0.4)
	_is("and did what he chose", game.payers[1].has(game.land[life.you]))
	Bots.raid(game, 1, life.holding(), bands)
	_near("and what he pays", game.missed[life.you], 0.4 + 0.27)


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


## A person who makes by hand the moves a style would is, deed for deed, a band with that style, until he has land or his life is over,
## whatever season he sets out in.
func _twins() -> void:
	var ends := {"land": 0, "dead": 0, "neither": 0}
	var late := 0
	for from_seed in 4 * LIVES:
		var starts := 0 if from_seed % 4 == 0 else hash(from_seed) % Career.SEASONS
		var life := Life.new(from_seed, starts)
		var style: PackedFloat64Array = life.pool[from_seed % life.pool.size()]
		var person := Habits.Twin.new(style)
		var game := Career.new(from_seed)
		var bands := []
		while game.season < starts:
			Bots.play_season(game, bands, life.pool)
		_is("he is the next to set out", game.set_out() == life.you and game.season == starts)
		bands.append(style)
		var end := "neither"
		for season in Career.LIFE:
			life.play_season(person)
			Bots.play_season(game, bands, life.pool)
			end = "land" if life.court != null else "neither" if life.game.alive(life.you) else "dead"
			if end != "neither":
				break
		_is("his life is over", end == "land" or life.over())
		ends[end] += 1
		late += int(starts > 0)
		_is("as many deeds", life.game.history.size() == game.history.size())
		for i in mini(game.history.size(), life.game.history.size()):
			var one: Array = life.game.history[i]
			_is("the same deed", one.slice(0, 4) == game.history[i].slice(0, 4) and absf(one[4] - game.history[i][4]) < 1e-6)
		_is("the same books", life.game.books == game.books)
		_is("as fit", life.game.fit == game.fit and life.game.force.slice(0, life.you) == game.force.slice(0, life.you))
		_is("the same are alive", life.game.out == game.out)
		for band in game.force.size():
			_near("the same money", life.game.score(band), game.score(band), 1e-6)
	print("  %d lives as an evolved band's twin, %d of them begun later than the first season, the same to the first of: %s" % [4 * LIVES, late, ends])


func _lives() -> void:
	var seen := {}
	var tally := [0, 0, 0]
	var seasons := [0, 0, 0]
	var most := 0
	for from_seed in LIVES:
		var first := _lead(from_seed)
		var again := _lead(from_seed)
		_is("same seed and answers, same life", first.said == again.said and first.led.game.hoard == again.led.game.hoard)
		for line in first.said:
			_is("no line is wider than %d: %s" % [Play.WIDE, line], line.length() <= Play.WIDE)
		_money(first.led)
		for deed in first.led.game.history:
			if deed[2] == first.led.you:
				seen[deed[1]] = true
		for part in 3:
			tally[part] += first.tally[part]
			seasons[part] += first.seasons[part]
		most = maxi(most, first.most)
		first.free()
		again.free()
	for what: String in ["raid", "beaten", "home", "settled", "given", "struck", "left", "rule", "fell", "failed", "dead"]:
		_is("a life has seen: " + what, seen.has(what))
	for part in 3:
		print("  %-8s %4d seasons in %d lives, %.2f answers a season" % [PARTS[part], seasons[part], LIVES, float(tally[part]) / seasons[part]])
	print("  most answers in one season: %d" % most)


func _lead(from_seed: int) -> Scripted:
	var play := Scripted.new()
	play.dice.seed = from_seed
	play.check = _screen_is_blind
	play.live(from_seed, from_seed * 5 % Career.SEASONS if from_seed % 2 == 1 else 0)
	return play


## What the court leaves him is what four such holdings brought in, less what the others took and what was never made.
func _money(life: Life) -> void:
	_is("uneven rule makes nothing", life.wasted >= 0.0)
	_is("nobody owes", life.game.hoard[life.you] >= -1e-9)
	if life.game.alive(life.you):
		_near("a life is worth what he ends with", life.game.score(life.you), life.game.hoard[life.you] + life.game.loot[life.you])
	if life.court != null:
		_near("the court's force is whole", _sum(life.court.force), 1.0, 0.2)
		_near("his crew is his seat's", life.game.force[life.you], minf(1.0, 4.0 * life.court.force[life.seat]), 0.26)


func _sum(values: PackedFloat64Array) -> float:
	return Array(values).reduce(func(sum: float, value: float) -> float: return sum + value, 0.0)
