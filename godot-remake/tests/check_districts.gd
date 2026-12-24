extends Node
## Holds scripts/core/districts.gd and what life.gd makes of it: the districts add up to the planet they are, reading them changes
## nothing, the governor weighs a guard by the ruler's district and by no other, and only where the person lives.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_districts.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Districts = preload("res://scripts/core/districts.gd")
const Habits = preload("res://tests/life_habits.gd")
const Life = preload("res://scripts/core/life.gd")
const Measured = preload("res://tests/districts_run.gd")
const Play = preload("res://tests/life_play.gd")

const SEEDS := 60
const GIVES := [0.0, 0.0, 0.0, 1.0]  ## a governor who doubts nobody and looks one season ahead

var _bad := 0
var _checked := 0


func _ready() -> void:
	_by_hand()
	_whole()
	_same()
	_judges()
	_folds()
	print("districts: %d checked, %d wrong" % [_checked, _bad])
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


func _row(what: String, got: PackedFloat64Array, want: Array) -> void:
	for seat in 4:
		_near("%s, district %d" % [what, seat + 1], got[seat], want[seat])


func _sum(values: PackedFloat64Array) -> float:
	return values[0] + values[1] + values[2] + values[3]


## A raid for 0.3 empties the first district and takes 0.05 of the second. Two seasons later 0.0975 of what is missing is back, and one
## for 0.02 takes no more than the first has. A raid beaten off, a tribute, a grant and a refusal take nothing.
func _by_hand() -> void:
	var game := Career.new(1, 3)
	var fresh := Districts.new(game.ledgers[2], 5)
	_row("nobody has raided", fresh.makes, [0.25, 0.25, 0.25, 0.25])
	for seat in 4:
		_near("nobody is harmed more", fresh.harm(seat), 1.0)
	game.season = 3
	game.write("raid", 1, 2, 0.3)
	game.write("beaten", 1, 2)
	game.write("paid", 1, 2, 0.1)
	game.write("land", 1, 2, 0.2)
	game.write("refused", 1, 2, 0.2)
	_is("three of these are calls", game.calls[2] == 3 and game.calls[1] == 0)
	var after := Districts.new(game.ledgers[2], 3)
	_row("raided", after.makes, [0.0, 0.2, 0.25, 0.25])
	_row("lost", after.lost, [0.25, 0.05, 0.0, 0.0])
	_near("harm beside the mean", after.harm(0), 0.25 * 4.0 / 0.3)
	_near("and none", after.harm(3), 0.0)
	game.season = 5
	game.write("betrayal", 2, 2, 0.02)
	var later := Districts.new(game.ledgers[2], 6)
	var first := 0.25 * 0.0975 - 0.02
	_row("regrown", later.makes, [0.25 - (0.25 - first) * 0.95, 0.25 - 0.05 * 0.95 ** 3, 0.25, 0.25])
	_row("lost in all", later.lost, [0.27, 0.05, 0.0, 0.0])
	_is("the last there", later.last[0].slice(0, 2) == [5, 2] and later.last[1].slice(0, 2) == [3, 1] and later.last[2].is_empty())
	_near("and for how much", later.last[0][2], 0.02)


## Among the evolved, every season on every planet.
func _whole() -> void:
	var run: Dictionary = Bots.evolved()[0]
	var pool: Array = run.bands.map(func(style: Array) -> PackedFloat64Array: return PackedFloat64Array(style))
	var governors: Array = range(Career.planets).map(func(i: int) -> PackedFloat64Array: return PackedFloat64Array(run.governors[i % run.governors.size()]))
	for from_seed in 4:
		var game := Career.new(from_seed)
		var bands := []
		while game.season < Career.SEASONS:
			Bots.play_season(game, bands, governors, pool)
			for planet in Career.planets:
				var districts := Districts.new(game.ledgers[planet], game.season - 1)
				_near("they make what the planet makes", _sum(districts.makes), game.output[planet], 1e-7)
				var lost := 0.0
				for line: Array in game.ledgers[planet]:
					lost += line[Career.AMOUNT] if line[Career.WHAT] in ["raid", "betrayal"] else 0.0
				_near("they lost what it lost", _sum(districts.lost), lost, 1e-6)
				for seat in 4:
					_is("no district is below nothing or above full", districts.makes[seat] >= 0.0 and districts.makes[seat] <= 0.25 + 1e-9)
					_is("the open lose first", seat == 0 or districts.lost[seat] <= districts.lost[seat - 1] + 1e-9)


## The same life with the planet folded, and with it open and read each season but judged as one. The game's own differs from these, but
## not before he has land.
func _same() -> void:
	var stayed := 0
	var parted := 0
	for from_seed in SEEDS:
		var lives := [Measured.Folded.new(from_seed), Measured.Blind.new(from_seed), Life.new(from_seed)]
		for life: Life in lives:
			var person := Habits.Habit.new(Habits.HABITS["a name, ask, serve"])
			while not life.over():
				life.play_season(person)
		var folded: Career = lives[0].game
		var read: Career = lives[1].game
		_is("reading changes no deed", folded.history == read.history)
		_is("nor any money", folded.hoard == read.hoard and folded.kept == read.kept and folded.output == read.output)
		_is("nor what is known", folded.books == read.books)
		stayed += int(lives[1].read > 0.0)
		var landed := folded.deeds[lives[0].you].find_custom(func(line: Array) -> bool: return line[Career.WHAT] == "land")
		var until: int = folded.deeds[lives[0].you][landed][Career.SEASON] if landed >= 0 else Career.SEASONS
		var up_to := func(game: Career) -> Array: return game.history.filter(func(line: Array) -> bool: return line[Career.SEASON] <= until)
		_is("all is one until he has land", up_to.call(folded) == up_to.call(lives[2].game))
		parted += int(folded.history != lives[2].game.history)
	_is("many had land to read of", stayed > SEEDS / 4)
	_is("and districts count for something then", parted > 0)
	print("  %d lives: %d read their districts, %d went otherwise by them" % [SEEDS, stayed, parted])


## The person guards planet 2, where only the first district has ever lost anything, for a share the planet as one would give.
func _guard(ruler: int) -> Life:
	var life := Life.new(3)
	var game := life.game
	for band in 2:
		game.set_out()
		life.bands.append(life.pool[0])
	life.governors[2] = PackedFloat64Array(GIVES)
	game.travel(life.you, 2)
	for i in 8:
		game.write("raid", life.you, 2, 0.02)
	_is("he has land", life.ask_land(0.05))
	life.court.ruler = ruler
	life.seat = (ruler + 1) % 4
	return life


func _judges() -> void:
	for ruler in 4:
		var life := _guard(ruler)
		_near("the harm that counts", life._harm(), 4.0 if ruler == 0 else 0.0)
		_is("the ruler's district decides", life.grants(life.game, 2, life.you, 0.05) == (ruler == 0))
		_is("he is out with that", (life.court != null) == (ruler == 0))
	# four times the harm is worth four times the share, and not more
	var game := _guard(0).game
	var worth := 0.02 * (1.0 - 0.5 ** 8) * 2.0 / 3.0 * 8.0  # he has called eight times in one season
	for beside: float in [1.0, 4.0, 0.5]:
		_is("worth it", Bots.grants(GIVES, game, 2, 0, worth * beside * 0.999, beside))
		_is("not worth it", not Bots.grants(GIVES, game, 2, 0, worth * beside * 1.001, beside))


## Gone from the planet or dead, it is one line again. While he is there the terminal shows it by district and the chart does not.
func _folds() -> void:
	var life := _guard(3)
	_near("open", life._harm(), 0.0)
	var play := Play.new()
	play._names = ["Orm", "Rolf", "Sten", "Tove"]
	play._you = life.seat
	life.game.season += 1
	var text := play.land(life).split("\n")
	_is("a line a district and one above", text.size() == 5)
	_is("his own is his", text[1].contains(" you ") and text[2].contains("Rolf"))
	_is("the first has been raided", text[1].contains("in season 1"))
	_is("the last has not", text[4].ends_with("none"))
	for line in text:
		_is("it fits", line.length() <= Play.WIDE)
	var chart := play.chart(life)
	_is("the chart has the planet as one", not chart.contains("district") and not chart.contains("Rolf"))
	play.free()
	life._leave()
	_near("folded when he leaves", life._harm(), 1.0)
	life = _guard(3)
	life.game._die(life.you)
	_near("folded when he dies", life._harm(), 1.0)
