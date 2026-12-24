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
## A crew no guard can stop.
const SURE := 1e15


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
			return "turn"
		if draw < 3:
			return ""
		if asked.begins_with("Go where"):
			return "h" if draw > 7 or asked.contains("no fuel") else LETTERS[dice.randi_range(0, Career.planets - 1)]
		if asked.begins_with("  r raid"):
			return ["r", "r 18", "r 60", "t 10", "t 30", "l 5", "l 2"][draw - 3]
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
	_sent_away()
	_overrun()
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


## Whatever happens on the planets he is not at leaves the chart as it is.
func _chart_is_blind(play: Play, life: Life) -> void:
	var game := life.game
	var other := 1 if life.you == 0 else 0
	var before := play.chart(life)
	var output := game.output.duplicate()
	for planet in Career.planets:
		if planet != game.place[life.you]:
			game.output[planet] = 0.123
			game.write("raid", other, planet, 0.77)
	for line in before.split("\n"):
		_is("a row fits: " + line, line.length() <= Play.WIDE)
	_is("the chart shows only what ships have brought", play.chart(life) == before)
	game.output = output
	for planet in Career.planets:
		if planet != game.place[life.you]:
			game.ledgers[planet].pop_back()
			game.books[planet][planet] -= 1
			game.calls[planet] -= 1
			game.deeds[other].pop_back()
			game.history.pop_back()


## The person is alone in the world with two bands who set out after him.
func _alone(from_seed: int) -> Life:
	var life := Life.new(from_seed)
	for i in 2:
		life.game.set_out()
		life.bands.append(life.pool[0])
	return life


## Planet `at` knows the person for terrible raids and for a man of his word.
func _make_name(life: Life, at: int) -> void:
	var game := life.game
	for i in 60:
		game.write("defended", life.you, at)
	for i in 8:
		game.write("raid", life.you, at, 0.9)


## His crew becomes his seat's force and his seat's force his crew.
func _seats() -> void:
	for crew: float in [1.0, 0.6, 0.1]:
		var life := _alone(3)
		var game := life.game
		game.travel(life.you, 2)
		game.force[life.you] = crew
		_make_name(life, 2)
		_is("he is given land", life.ask_land(0.01) and game.holder[2] == life.you)
		_near("a quarter a crew", life.court.force[life.seat], crew / 4.0)
		_near("one in all", _sum(life.court.force), 1.0)
		_is("he does not rule", not life.rules())
		life._leave()
		_near("he leaves with his crew", game.force[life.you], crew)
		_is("and without land", life.court == null and game.land[life.you] == Career.NOBODY and game.holder[2] == Career.NOBODY)
		_near("having sacked a district as any band does", game.output[2], 0.75)
		_near("and broken his word", game.opinion(2, life.you)[1], 0.0)
	var life := _alone(3)
	life.game.force[life.you] = SURE
	life.go(0)
	life.raid(0.18)
	_near("18 is 18", life.game.history[-1][4], 0.18, 1e-8)
	_is("and brings nobody", life.game.hunts.is_empty())


## He sails no farther than a band may, and comes home by way of a stop: GJ 3323 (9) is two voyages from Sol, by Luyten's Star (4).
func _refused() -> void:
	var life := _alone(3)
	_is("there is no such voyage", not life.go(9) and life.game.place[life.you] == Career.HOME and life.game.fuel[life.you] == Career.TANK)
	_is("this one there is", life.go(1) and life.game.place[life.you] == 1)
	_is("no farther without loot", not life.go(9) and life.game.place[life.you] == 1)
	life.game.loot[life.you] = 0.1
	_is("with it, on a full tank", life.go(9) and life.game.place[life.you] == 9)
	_near("which he has paid for", life.game.loot[life.you], 0.1 - 0.0408, 0.0001)
	life.game.fuel[life.you] = 32.0
	life.go_home()
	_is("half way", life.game.place[life.you] == 4)
	life.go_home()
	_is("home", life.game.place[life.you] == Career.HOME)


## A governor who gives nothing keeps nobody: the person is out before he acts, his seat with his land, and roams that season.
func _sent_away() -> void:
	var life := _alone(3)
	var person := Habits.Habit.new([1.0, true, 999, 0.0, Habits.NEVER])
	_make_name(life, 2)
	life.go(2)
	_is("he has land", life.ask_land(0.01))
	life.governors[2] = PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	life.play_season(person)
	_is("and is told to go", life.game.history.any(func(deed: Array) -> bool: return deed.slice(0, 4) == [0, "dismissed", life.you, 2]))
	_is("from the court too", life.court == null and life.game.land[life.you] == Career.NOBODY)
	_is("and raids elsewhere at once", life.game.history.any(func(deed: Array) -> bool:
		return deed[2] == life.you and deed[1] in ["raid", "beaten"] and deed[3] != 2))


## Band 1 gets past the person at his court on planet 2. His seat, a quarter of the court's force, loses a quarter of itself and then
## has the men he hires: all with 1 put by, 0.05 of a crew with 0.015, none with nothing. One time in four he dies there. A seat
## worth two crews loses a quarter too, and its hired men join it.
func _overrun() -> void:
	var dead := 0
	for i in 400:
		var life := _alone(i)
		var game := life.game
		_make_name(life, 2)
		life.governors[2] = PackedFloat64Array([0.0, 0.0, 0.0, 1.0])
		life.go(2)
		_is("he has land", life.ask_land(0.01))
		game.force[1] = SURE
		game.travel(1, 2)
		_is("they get past him", game.raid(1, 2, 0.3))
		if not game.alive(life.you):
			dead += 1
			_is("his land is empty", game.holder[2] == Career.NOBODY)
			life.play_season(Habits.Habit.new([]))
			_is("and his seat", life.court == null and life.planet == Career.NOBODY and not life.rules())
			continue
		if i % 4 == 0:
			life.court.force[life.seat] = 0.5
		var money: float = [1.0, 0.015, 0.0][i % 3]
		game.hoard[life.you] = money
		game.share[2] = 0.0
		game.end()
		life._feel()
		var hired: float = [0.25, 0.05, 0.0][i % 3]
		_near("his crew", game.force[life.you], 0.75 + hired)
		_near("his seat", life.court.force[life.seat], (0.375 if i % 4 == 0 else 0.1875) + hired / 4.0)
		_near("his money", game.hoard[life.you], money - 0.3 * hired)
		life._feel()
		_near("and only once", life.court.force[life.seat], (0.375 if i % 4 == 0 else 0.1875) + hired / 4.0)
	# what the court wore away stays away: of 0.8 of a crew a raid leaves 0.6, and he hires back 0.2
	for i in 8:
		var life := _alone(i)
		var game := life.game
		_make_name(life, 2)
		life.governors[2] = PackedFloat64Array([0.0, 0.0, 0.0, 1.0])
		life.go(2)
		life.ask_land(0.01)
		game.hoard[life.you] = 1.0
		life.court.force[life.seat] = 0.2
		game.force[life.you] = life._crew()
		game.end()
		life._feel()
		_near("a seat worn by the court hires nobody", life.court.force[life.seat], 0.2)
		_near("nor pays", game.hoard[life.you], 1.0 + 0.01)
		game.force[1] = SURE
		game.raid(1, 2, 0.3)
		if game.alive(life.you):
			game.end()
			life._feel()
			_near("a raid's dead are replaced and no more", life.court.force[life.seat], 0.2)
	# who comes with 0.8 of a crew has a fifth of the court, hires the rest the same season, and nobody for what the court then wears
	var late := _alone(3)
	late.governors[2] = PackedFloat64Array([0.0, 0.0, 0.0, 1.0])
	_make_name(late, 2)
	late.go(2)
	late.game.force[late.you] = 0.8
	late.game.hoard[late.you] = 1.0
	_is("he comes short and has land", late.ask_land(0.01))
	_near("a fifth of the court", late.court.force[late.seat], 0.2)
	for season in 2:
		late.game.end()
		late._feel()
		_near("then a quarter, then what the court left him", late.court.force[late.seat], [0.25, 0.225][season])
		_near("paid for once", late.game.hoard[late.you], 1.0 - 0.06 + 0.01 * (season + 1))
		late.court.force[late.seat] = 0.225
		late.game.force[late.you] = late._crew()
	_near("one in four dies at court", dead / 400.0, 0.25, 0.08)


## A person who makes by hand the moves a style would is, deed for deed, a band with that style, until he has land or his life is over,
## whatever season he sets out in.
func _twins() -> void:
	var ends := {"land": 0, "dead": 0, "neither": 0}
	var late := 0
	for from_seed in 4 * LIVES:
		var starts := 0 if from_seed % 4 == 0 else hash(from_seed) % Career.SEASONS
		var life := Life.new(from_seed, starts)
		var style: PackedFloat64Array = life.pool[from_seed % life.pool.size()]
		var person := Habits.Twin.new(life, style)
		var game := Career.new(from_seed)
		var bands := []
		while game.season < starts:
			Bots.play_season(game, bands, life.governors, life.pool)
		_is("he is the next to set out", game.set_out() == life.you and game.season == starts)
		bands.append(style)
		var end := "neither"
		for season in Career.LIFE:
			life.play_season(person)
			Bots.play_season(game, bands, life.governors, life.pool)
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
		_told_of_expeditions(first)
		for deed in first.led.game.history:
			if deed[2] == first.led.you:
				seen[deed[1]] = true
		for part in 3:
			tally[part] += first.tally[part]
			seasons[part] += first.seasons[part]
		most = maxi(most, first.most)
		first.free()
		again.free()
	for what: String in ["raid", "beaten", "paid", "refused", "struck", "home", "land", "defended", "rule", "fell", "failed", "turned", "dismissed",
			"dead", "overrun", "hired"]:
		_is("a life has seen: " + what, seen.has(what))
	for part in 3:
		print("  %-8s %4d seasons in %d lives, %.2f answers a season" % [PARTS[part], seasons[part], LIVES, float(tally[part]) / seasons[part]])
	print("  most answers in one season: %d" % most)


## He hears of the seasons in which expeditions met him, but for one he did not outlive, and of no other.
func _told_of_expeditions(play: Scripted) -> void:
	var game := play.led.game
	var you := play.led.you
	var met := 0
	for season: int in game.hunts:
		met += int(game.hunts[season].any(func(hunt: Array) -> bool: return hunt[0] == you and hunt.size() == 4 and hunt[3]))
	if not game.alive(you) and game.deeds[you][-2][1] == "struck":
		met -= 1
	_near("expeditions told of", Array(play.said).filter(func(line: String) -> bool: return line.begins_with("  An expedition found")).size(), met)


func _lead(from_seed: int) -> Scripted:
	var play := Scripted.new()
	play.dice.seed = from_seed
	play.check = _chart_is_blind
	play.live(from_seed, from_seed * 5 % Career.SEASONS if from_seed % 2 == 1 else 0)
	return play


## What all have is what was made and carried off, less refits, new crew, what expeditions took, and what uneven courts never made.
func _money(life: Life) -> void:
	var game := life.game
	var made := 0.0
	var output := Career._row(Career.planets, 1.0)
	var by := range(game.season).map(func(_season: int) -> Array: return [])
	for deed in game.history:
		by[deed[0]].append(deed)
	for season in game.season:
		for planet in Career.planets:
			output[planet] += 0.05 * (1.0 - output[planet])
		for deed: Array in by[season]:
			if deed[1] in ["raid", "betrayal"]:
				output[deed[3]] -= deed[4]
				made += 0.5 * deed[4]
			elif deed[1] in ["home", "struck", "hired"]:
				made -= deed[5 if deed[1] == "home" else 4]
			elif deed[1] == "dead":
				made -= deed[4] + deed[5]
		made += _sum(output)
	_near("money is whole", _sum(game.kept) + _sum(game.hoard) + _sum(game.loot), made - life.wasted - game.fuel_money, 1e-7)
	_is("uneven rule makes nothing", life.wasted >= 0.0)
	if life.court != null:
		_near("the court's force is whole", _sum(life.court.force), 1.0, 0.2)
		_near("his crew is his seat's", game.force[life.you], minf(1.0, 4.0 * life.court.force[life.seat]))


func _sum(values: PackedFloat64Array) -> float:
	return Array(values).reduce(func(sum: float, value: float) -> float: return sum + value, 0.0)
