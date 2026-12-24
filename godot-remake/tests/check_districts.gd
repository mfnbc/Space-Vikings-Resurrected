extends Node
## Holds scripts/core/districts.gd and what life.gd makes of it: the districts add up to the planet they are, a life in which they are
## read is the life in which they are not, and who holds which decides nothing.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_districts.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Districts = preload("res://scripts/core/districts.gd")
const Habits = preload("res://tests/life_habits.gd")
const LandRules = preload("res://scripts/rules/land_rules.gd")
const Life = preload("res://scripts/core/life.gd")
const Play = preload("res://tests/life_play.gd")

const SEEDS := 60
const GIVES := [0.0, 0.0, 0.0, 1.0]  ## a governor who doubts nobody and looks one season ahead

## A crew no guard can stop.
const SURE := 1e15


## Looks at every raid.
class Watched:
	extends Career
	var seen := 0
	var amiss := 0

	func _plunder(band: int, planet: int, part: float, what: String) -> void:
		var before := districts[planet].duplicate()
		var most: float = Array(before).max()
		var wants := part * output[planet]
		super(band, planet, part, what)
		var hit := range(4).filter(func(i: int) -> bool: return districts[planet][i] != before[i])
		seen += 1
		amiss += int(hit != [before.find(most)] or absf(before[hit[0]] - districts[planet][hit[0]] - minf(wants, most)) > 1e-9)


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


## Full districts are alike, and the first is raided first: for a tenth, then the second for all it has, as 0.3 of the 0.9 left is more. A
## raid beaten off, a tribute, a grant and a refusal take nothing. Two seasons later 0.0975 of what is missing is back. Whoever turns on
## the planet then takes the third, and from the fourth on it is the turn of whichever has most.
func _by_hand() -> void:
	var game := Career.new(1, 3)
	var fresh := Districts.new(game.ledgers[2], 5)
	_row("nobody has raided", fresh.makes, [0.25, 0.25, 0.25, 0.25])
	_near("he may take what he wants", LandRules.haul(game.districts[2], 0.1), 0.1)
	_near("up to a district", LandRules.haul(game.districts[2], 0.3), 0.25)
	game.force[1] = SURE
	_is("he raids for a tenth", game.raid(1, 2, 0.1) and absf(game.history[-1][4] - 0.1) < 1e-9)
	_is("he raids for more", game.raid(1, 2, 0.3) and absf(game.history[-1][4] - 0.25) < 1e-9)
	_near("half of each carried off", game.loot[1], 0.175)
	game.write("beaten", 1, 2)
	game.write("paid", 1, 2, 0.1)
	game.write("land", 1, 2, 0.2)
	game.write("refused", 1, 2, 0.2)
	_is("four of these are calls", game.calls[2] == 4 and game.calls[1] == 0)
	var after := Districts.new(game.ledgers[2], 0)
	_row("raided", after.makes, [0.15, 0.0, 0.25, 0.25])
	_near("the planet makes that", game.output[2], 0.65)
	_row("lost", after.lost, [0.1, 0.25, 0.0, 0.0])
	for season in 2:
		game.season += 1
		game.begin()
	_near("regrown", game.output[2], 0.65 + 0.35 * 0.0975)
	game.travel(2, 2)
	game.settle(2, 2, 0.1)
	game.betray(2)
	var later := Districts.new(game.ledgers[2], 3)
	_row("a season on", later.makes, [0.25 - 0.1 * 0.95 ** 3, 0.25 - 0.25 * 0.95 ** 3, 0.0125, 0.25])
	_row("lost in all", later.lost, [0.1, 0.25, 0.25, 0.0])
	_is("the last there", later.last[0].slice(0, 2) == [0, 1] and later.last[2].slice(0, 2) == [2, 2] and later.last[3].is_empty())
	_near("and for how much", later.last[2][2], 0.25)
	_near("he takes a district and no more", game.output[2], 0.65 + 0.35 * 0.0975 - 0.25)
	_is("then the last has most", LandRules.landing(game.districts[2]) == 3)


## Among the evolved, every season on every planet.
func _whole() -> void:
	var run: Dictionary = Bots.evolved()[0]
	var pool: Array = run.bands.map(func(style: Array) -> PackedFloat64Array: return PackedFloat64Array(style))
	var governors: Array = range(Career.planets).map(func(i: int) -> PackedFloat64Array: return PackedFloat64Array(run.governors[i % run.governors.size()]))
	for from_seed in 4:
		var game := Watched.new(from_seed)
		var bands := []
		while game.season < Career.SEASONS:
			Bots.play_season(game, bands, governors, pool)
			for planet in Career.planets:
				var read := Districts.new(game.ledgers[planet], game.season - 1)
				_is("the ledger tells what each district makes", read.makes == game.districts[planet])
				_near("they make what the planet makes", _sum(read.makes), game.output[planet])
				var lost := 0.0
				for line: Array in game.ledgers[planet]:
					lost += line[Career.AMOUNT] if line[Career.WHAT] in ["raid", "betrayal"] else 0.0
				_near("they lost what it lost", _sum(read.lost), lost, 1e-6)
				for seat in 4:
					_is("no district is below nothing or above full", read.makes[seat] >= 0.0 and read.makes[seat] <= 0.25 + 1e-9)
		_is("raids have been seen", game.seen > 100)
		_is("each takes what he wants or all there is, from the one district with most, the more open of like ones", game.amiss == 0)


## The same life with the planet folded, and with it opened: shown by district each season, as at the terminal.
func _same() -> void:
	var stayed := 0
	for from_seed in SEEDS:
		var folded := Life.new(from_seed)
		var opened := Life.new(from_seed)
		var one := Habits.Twin.new(folded, folded.pool[from_seed % folded.pool.size()])
		var other := Habits.Twin.new(opened, opened.pool[from_seed % opened.pool.size()])
		var play := Play.new()
		play._names = ["Orm", "Rolf", "Sten", "Tove"]
		var read := 0
		while not opened.over():
			opened.play_season(other)
			if opened.court != null:
				play._you = opened.seat
				read += play.land(opened).length()
		while not folded.over():
			folded.play_season(one)
		play.free()
		_is("the same deeds", folded.game.history == opened.game.history)
		_is("the same money", folded.game.hoard == opened.game.hoard and folded.game.kept == opened.game.kept)
		_is("the same land", folded.game.output == opened.game.output and folded.game.districts == opened.game.districts)
		_is("the same is known", folded.game.books == opened.game.books)
		_is("the same luck to come", folded.game.dice.state == opened.game.dice.state)
		stayed += int(read > 0)
	_is("many had land to read of", stayed > SEEDS / 4)
	print("  %d lives, %d of them with districts to read" % [SEEDS, stayed])


## The person guards planet 2, where only the first district has ever lost anything, for a share the planet as one would give.
func _guard(ruler: int) -> Life:
	var life := Life.new(3)
	var game := life.game
	for band in 2:
		game.set_out()
		life.bands.append(life.pool[0])
	life.governors[2] = PackedFloat64Array(GIVES)
	game.travel(life.you, 2)
	game.write("raid", life.you, 2, 0.1)
	_is("he has land", life.ask_land(0.02))
	life.court.ruler = ruler
	life.seat = (ruler + 1) % 4
	return life


## He keeps his post for what the governor would give a rival, whoever rules and whichever district was hit.
func _judges() -> void:
	var worth := 0.05 * 2.0 / 3.0  # he has called once in one season
	for ruler in 4:
		for part: float in [worth * 0.999, worth * 1.001]:
			var life := _guard(ruler)
			_is("a rival's terms", life.grants(life.game, 2, life.you, part) == (part < worth))
			_is("he is out without them", (life.court != null) == (part < worth))


## While he is there the terminal shows it by district and the chart does not.
func _folds() -> void:
	var life := _guard(3)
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
