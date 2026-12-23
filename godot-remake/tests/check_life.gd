extends Node
## Holds scripts/core/life.gd and the chart of life_play.gd: what the bridge between career and court keeps, that the chart
## tells only what has been heard, and that the same answers give the same life. Lives are led by answers drawn at random.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_life.tscn

const Career = preload("res://scripts/core/career.gd")
const Court = preload("res://scripts/core/small_court.gd")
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
		if draw < 3:
			return ""
		if asked.begins_with("Go where"):
			return "abcdef"[draw % 6]
		if asked.begins_with("  r raid"):
			return ["r", "r 18", "r 60", "t 10", "t 30", "l 10", "h"][draw - 3]
		if asked.begins_with("Split"):
			return "%d %d 5" % [draw, 4 * draw]
		if asked.begins_with("Challenge"):
			return "leave" if draw == 9 and dice.randf() < 0.1 else str(3 * draw)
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
	_news()
	_seats()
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


## Whatever is true of the planets he is not at, changed, leaves the chart as it is.
func _chart_is_blind(play: Play, life: Life) -> void:
	var game := life.game
	var before := play.chart(life)
	var output := game.output.duplicate()
	var holder := game.holder.duplicate()
	var history := game.history.duplicate()
	for planet in Career.PLANETS:
		if planet != game.place[Life.YOU]:
			game.output[planet] = 0.123
			game.holder[planet] = 2
			game.history.append([game.season, "raid", 3, planet, 0.77])
	for line in before.split("\n"):
		_is("a row fits: " + line, line.length() <= Play.WIDE)
	_is("the chart shows only what was heard", play.chart(life) == before)
	game.output = output
	game.holder = holder
	game.history = history


## A raid on planet 0 in the first season, heard of on planet 1 a season later, on planet 3 three later, at home three later.
func _news() -> void:
	for case: Array in [[1, 1], [3, 3], [Career.HOME, 3], [0, 0]]:
		var life := Life.new(1)
		var game := life.game
		game.place[Life.YOU] = case[0]
		game.output[0] = 0.4
		game.history.append([0, "raid", 2, 0, 0.6])
		life._reports.append(life._report(0, 0))
		for season in 5:
			game.season = season
			life._hear()
			_near("heard at %d in season %d" % [case[0], season], life.heard[0].output, 0.4 if season >= case[1] else 1.0)
	var life := Life.new(1)
	life.game.output[2] = 0.3
	life.go(2)
	_near("he sees where he is", life.heard[2].output, 0.3)
	life.game.output[2] = 0.9
	life.go(3)
	_near("and remembers it", life.heard[2].output, 0.3)


## His crew becomes his seat's force and his seat's force his crew.
func _seats() -> void:
	for crew: float in [1.0, 0.6, 0.1]:
		var life := Life.new(3)
		var game := life.game
		game.travel(Life.YOU, 2)
		game.force[Life.YOU] = crew
		game.danger.fill(0.9)
		game.word.fill(1.0)
		_is("he is given land", life.ask_land(0.01) and game.holder[2] == Life.YOU)
		_near("a quarter a crew", life.court.force[life.seat], crew / 4.0)
		_near("one in all", _sum(life.court.force), 1.0)
		_is("he does not rule", not life.rules())
		life._leave()
		_near("he leaves with his crew", game.force[Life.YOU], crew)
		_is("and without land", life.court == null and game.land[Life.YOU] == Career.NOBODY and game.holder[2] == Career.NOBODY)
	var life := Life.new(3)
	life.game.force[Life.YOU] = SURE
	life.go(0)
	life.raid(0.18)
	_near("18 is 18", life.game.history[-1][4], 0.18, 1e-8)
	_is("and brings nobody", not life.game.news.any(func(item: Array) -> bool: return item[1] == Career.NOBODY))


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
			if deed[2] == Life.YOU:
				seen[deed[1]] = true
		for part in 3:
			tally[part] += first.tally[part]
			seasons[part] += first.seasons[part]
		most = maxi(most, first.most)
		first.free()
		again.free()
	for what: String in ["raid", "beaten", "paid", "refused", "struck", "home", "land", "defended", "rule", "fell", "failed", "left"]:
		_is("a life has seen: " + what, seen.has(what))
	for part in 3:
		print("  %-8s %4d seasons in %d lives, %.2f answers a season" % [PARTS[part], seasons[part], LIVES, float(tally[part]) / seasons[part]])
	print("  most answers in one season: %d" % most)


func _lead(from_seed: int) -> Scripted:
	var play := Scripted.new()
	play.dice.seed = from_seed
	play.check = _chart_is_blind
	play.live(from_seed)
	return play


## What all have is what was made and carried off, less refits, what expeditions took, and what uneven courts never made.
func _money(life: Life) -> void:
	var game := life.game
	var made := 0.0
	var output := Career._row(Career.PLANETS, 1.0)
	for season in Career.SEASONS:
		for planet in Career.PLANETS:
			output[planet] += 0.05 * (1.0 - output[planet])
		for deed in game.history:
			if deed[0] == season and deed[1] in ["raid", "betrayal"]:
				output[deed[3]] -= deed[4]
				made += 0.5 * deed[4]
			elif deed[0] == season and deed[1] in ["home", "struck"]:
				made -= deed[5 if deed[1] == "home" else 4]
		made += _sum(output)
	_near("money is whole", _sum(game.kept) + _sum(game.hoard) + _sum(game.loot), made - life.wasted, 1e-7)
	_is("uneven rule makes nothing", life.wasted >= 0.0)
	if life.court != null:
		_near("the court's force is whole", _sum(life.court.force), 1.0, 0.2)
		_near("his crew is his seat's", game.force[Life.YOU], minf(1.0, 4.0 * life.court.force[life.seat]))


func _sum(values: PackedFloat64Array) -> float:
	return Array(values).reduce(func(sum: float, value: float) -> float: return sum + value, 0.0)
