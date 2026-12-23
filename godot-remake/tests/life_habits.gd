extends Node
## Is there a plain habit that beats every other in scripts/core/life.gd, or a part of the life never reached or never worth
## it? Habits a person may fall into lead the same lives, knowing only what he would, among the same evolved rivals.
## It is NOT a check: it asserts nothing, prints its tables and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/life_habits.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Court = preload("res://scripts/core/small_court.gd")
const CourtBots = preload("res://scripts/core/small_court_bots.gd")
const Life = preload("res://scripts/core/life.gd")
const Measures = preload("res://tests/evolve_measures.gd")
const Play = preload("res://tests/life_play.gd")

const GAMES := 300
const ALWAYS := 0.0
const NEVER := 2.0
const NAME := 3  ## raids won that make a name

## By name: the loss he raids for, whether he takes each loot home, the raids he wins before he asks for land, the share he
## asks, and the chance alone above which he challenges a ruler (promising each backer a quarter). As ruler he pays the
## strongest seat 30%, keeps his word, pays a raider what he may lose and keeps the post, or with "post" gives it away. With
## "tribute" he demands half of what a planet makes before he raids, and leaves when paid.
const HABITS := {
	"do nothing": [],
	"raid hard, stay out": [1.0, false, 999, 0.0, NEVER],
	"raid hard, take it home": [1.0, true, 999, 0.0, NEVER],
	"raid a little, take it home": [0.18, true, 999, 0.0, NEVER],
	"ask at once, serve": [0.18, true, 0, 0.1, NEVER],
	"a name, ask, serve": [1.0, true, NAME, 0.1, NEVER],
	"ask at once, challenge always": [0.18, true, 0, 0.1, ALWAYS],
	"a name, ask, challenge always": [1.0, true, NAME, 0.1, ALWAYS],
	"ask at once, challenge above 60%": [0.18, true, 0, 0.1, 0.6],
	"a name, ask, challenge above 60%": [1.0, true, NAME, 0.1, 0.6],
	"a name, ask 25%, challenge above 60%": [1.0, true, NAME, 0.25, 0.6],
	"a name, live on tribute": [1.0, true, 999, 0.0, NEVER, "tribute"],
	"ask at once, above 60%, give the post": [0.18, true, 0, 0.1, 0.6, "post"],
	"Enter at every question": ["play"],
}


class Habit:
	extends RefCounted
	var dials: Array
	var seat := 0  # at court
	var visits := 0  # of rivals who want something of him as ruler

	func _init(of: Array) -> void:
		dials = of

	func turn(life: Life) -> void:
		var game := life.game
		var here := game.place[Life.YOU]
		if dials.is_empty():
			return
		if here != Career.HOME and (not life.can_go() or game.force[Life.YOU] < 0.5 or (dials[1] and game.loot[Life.YOU] > 0.0)):
			life.go_home()
			return
		var best := 0 if here != 0 else 1
		for to in Career.PLANETS:
			if to != here and _hopes(life, to) > _hopes(life, best) + 1e-6:
				best = to
		life.go(best)
		var won := game.history.filter(func(deed: Array) -> bool: return deed[2] == Life.YOU and deed[1] == "raid").size()
		if won >= dials[2] and life.ask_land(dials[3]):
			return
		if "tribute" in dials and life.demand(0.5 * game.output[best]):
			game.pay(Life.YOU, best, 0.5 * game.output[best], true)
			return
		life.raid(dials[0])

	func _hopes(life: Life, to: int) -> float:
		return life.heard[to].output * Career.chance(life.game.force[Life.YOU], 0.0 if life.heard[to].holder == Career.NOBODY else 1.0)

	func at_court(life: Life, _pot: float, _since: int) -> void:
		seat = life.seat

	func leaves() -> bool:
		return false

	func pays_off(life: Life, band: int, ask: float) -> bool:
		visits += 1
		return Bots.pays([0.5, 0.0, 0.0, 0.0], life.game, life.planet, band, ask)

	func gives_land(_life: Life, _band: int, _part: float) -> bool:
		visits += 1
		return "post" in dials

	func shares(court: Court) -> PackedFloat64Array:
		return CourtBots.shares([0.3, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0], court)

	func promise(court: Court) -> float:
		return 0.25 if Court.chance(court.force, seat, court.ruler, [0, 0, 0, 0]) > dials[4] else -1.0

	func side(court: Court, who: int, promised: float) -> int:
		var on := court.force[who] + court.force[seat]
		return CourtBots.side([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], court.split[seat], promised * court.trust[who] * on / (on + court.force[court.ruler]))


## life_play.gd with nobody at the keys but Enter.
class Enter:
	extends Play

	func _put(_line: String) -> void:
		pass

	func _read() -> String:
		return ""


var _dials := []
var _lives: Array[Dictionary] = []


func _ready() -> void:
	var money := {}
	print("%d lives each. Money in hundredths of a season (standard error); median season of the first land and rule; the" % GAMES)
	print("share of lives he ends richer than all rivals; the share of first challenges won; seasons ruled; what rivals asked of him as ruler")
	print("%-38s %-12s %6s  %4s  %-10s %-10s %6s %6s %6s" % ["", "money", "rivals", "wins", "land", "rule", "ruled", "first", "asked"])
	for named: String in HABITS:
		_dials = HABITS[named]
		_lives.clear()
		_lives.resize(GAMES)
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_lead, GAMES, -1, true))
		money[named] = _all("money")
		var tried := _lives.filter(func(life: Dictionary) -> bool: return life.first >= 0)
		print("%-38s %4.0f (%2.0f)    %6.0f  %3.0f%%  %-10s %-10s %6.1f %6s %6.1f" % [named, Measures.mean(money[named]),
			Measures.deviation(money[named]) / sqrt(GAMES), Measures.mean(_all("rivals")), 100.0 * Measures.mean(_all("won")), _when("land"),
			_when("rule"), Measures.mean(_all("ruled")), "-" if tried.is_empty() else "%.0f%%" % (100.0 * Measures.mean(
				tried.map(func(life: Dictionary) -> float: return life.first))), Measures.mean(_all("visits"))])
	print("\nAt the same seed: how often the habit of the row is richer than that of the column (columns in the order of rows), and best")
	for one: String in HABITS:
		var line := "%-38s" % one
		var best := 0
		for other: String in HABITS:
			line += " %4.0f" % (100.0 * range(GAMES).filter(func(i: int) -> bool: return money[one][i] > money[other][i]).size() / GAMES)
		for i in GAMES:
			best += int(HABITS.keys().all(func(other: String) -> bool: return money[one][i] >= money[other][i]))
		print(line + "  best %.0f%%" % (100.0 * best / GAMES))
	print("done")
	get_tree().quit()


func _all(what: String) -> Array:
	return _lives.map(func(life: Dictionary) -> float: return life[what])


func _when(what: String) -> String:
	var seasons := _all(what).filter(func(season: float) -> bool: return season >= 0.0)
	seasons.sort()
	return "%.0f%% s%s" % [100.0 * seasons.size() / GAMES, "-" if seasons.is_empty() else str(int(seasons[seasons.size() / 2]) + 1)]


func _lead(index: int) -> void:
	var life: Life
	var ruled := 0.0
	var visits := 0.0
	if _dials == ["play"]:
		var play := Enter.new()
		life = play.live(index)
		play.free()
	else:
		life = Life.new(index)
		var habit := Habit.new(_dials)
		for season in Career.SEASONS:
			life.play_season(habit)
			ruled += float(life.rules())
		visits = habit.visits
	var game := life.game
	var told := {"money": 100.0 * game.score(Life.YOU), "land": -1.0, "rule": -1.0, "first": -1.0, "ruled": ruled, "visits": visits, "rivals": 0.0, "won": 1.0}
	for band in range(1, game.bands):
		told.rivals += 100.0 * game.score(band) / Life.RIVALS
		told.won *= float(game.score(Life.YOU) > game.score(band))
	for deed in game.history:
		if deed[2] == Life.YOU:
			if deed[1] in ["land", "rule"] and told[deed[1]] < 0.0:
				told[deed[1]] = float(deed[0])
			if deed[1] in ["rule", "failed"] and told.first < 0.0:
				told.first = float(deed[1] == "rule")
	_lives[index] = told
