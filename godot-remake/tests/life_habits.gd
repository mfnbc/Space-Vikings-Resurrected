extends Node
## Is there a plain habit that beats every other in scripts/core/life.gd, or a part of the life never reached or never worth
## it? Habits a person may fall into lead the same lives, knowing only what he would, in the same worlds of evolved bands,
## setting out in any season of them.
## And is he one band among others? A person who plays by the dials of the evolved is set beside a band with the same dials.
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
const TWINS := 3000
const CAUSES := {"beaten": "in a raid", "overrun": "on land", "struck": "by an expedition", "home": "at home"}
const ALWAYS := 0.0
const NEVER := 2.0
const NEAR := 10  ## bands that set out in as many seasons up to his are those he is compared with
const NAME := 3  ## raids won that make a name

## By name: the loss he raids for, whether he takes each loot home, the raids he wins before he asks for land, the share he
## asks, and the chance alone above which he challenges a ruler (promising each backer a quarter). As ruler he pays the
## strongest seat 30%, keeps his word, pays a raider what he may lose and keeps the post, or with "post" gives it away. With
## "tribute" he demands half of what a raid may take before he raids, and leaves when paid.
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
	"as the evolved do, serve": ["twin"],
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
		var here := game.place[life.you]
		if dials.is_empty():
			return
		if here != Career.HOME and (life.reach().is_empty() or game.force[life.you] < 0.5 or (dials[1] and game.loot[life.you] > 0.0)):
			life.go_home()
			return
		var best := life.reach()[0]
		for to in life.reach():
			if game.hopes(life.you, to) > game.hopes(life.you, best) + 1e-6:
				best = to
		life.go(best)
		var won := game.history.filter(func(deed: Array) -> bool: return deed[2] == life.you and deed[1] == "raid").size()
		if won >= dials[2] and life.ask_land(dials[3]):
			return
		if "tribute" in dials and life.demand(0.5 * Bots.LandRules.haul(game.districts[best], 1.0)):
			game.pay(life.you, best, 0.5 * Bots.LandRules.haul(game.districts[best], 1.0))
			return
		life.raid(dials[0])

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


## Does by a person's moves what career_bots.gd does with a style. At court he serves.
class Twin:
	extends Habit
	var life: Life
	var style: PackedFloat64Array

	func _init(of: Life, by: PackedFloat64Array) -> void:
		super([0.0, false, 0, 0.0, NEVER])
		life = of
		style = by

	func turn(_life: Life) -> void:
		var game := life.game
		if game.place[life.you] != Career.HOME and (life.reach().is_empty() or game.force[life.you] < style[Bots.WINTER]):
			life.go_home()
			return
		var to := Bots.target(game, life.you)
		life.go(to)
		if life.ask_land(style[Bots.ASK] * Bots.LAND):
			return
		var ask := Bots.BandRules.LOOT_KEPT * Bots.LandRules.haul(game.districts[to], style[Bots.TAKE] * game.output[to])
		if game.opinion(to, life.you)[0] > style[Bots.DEMAND] * Bots.FEARED and life.demand(ask):
			game.pay(life.you, to, ask)
			if game.dice.randf() < style[Bots.LEAVE]:
				return
		game.raid(life.you, to, style[Bots.TAKE])

	func leaves() -> bool:
		return life.game.dice.randf() < style[Bots.BETRAY] * Bots.TURNS


## life_play.gd with nobody at the keys but Enter.
class Enter:
	extends Play

	func _put(_line: String) -> void:
		pass

	func _read() -> String:
		return ""


var _dials := []
var _lives: Array[Dictionary] = []
var _pairs: Array[Array] = []


func _ready() -> void:
	var money := {}
	print("%d lives each. Money in hundredths of a season (standard error), for the dead what they had put by; the share of lives" % GAMES)
	print("that end early, the median age, and of what; median age at the first land and rule; the")
	print("share of lives he ends richer than all who set out in the %d seasons up to his (rivals); the share of first challenges won;" % NEAR)
	print("seasons ruled; what rivals asked of him as ruler")
	print("%-38s %-12s %6s  %4s  %-10s %-42s %-10s %-10s %6s %6s %6s" % ["", "money", "rivals", "wins", "dead", " / ".join(CAUSES.values()), "land",
		"rule", "ruled", "first", "asked"])
	for named: String in HABITS:
		_dials = HABITS[named]
		_lives.clear()
		_lives.resize(GAMES)
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_lead, GAMES, -1, true))
		money[named] = _all("money")
		var tried := _lives.filter(func(life: Dictionary) -> bool: return life.first >= 0)
		print("%-38s %4.0f (%2.0f)    %6.0f  %3.0f%%  %-10s %-42s %-10s %-10s %6.1f %6s %6.1f" % [named, Measures.mean(money[named]),
			Measures.deviation(money[named]) / sqrt(GAMES), Measures.mean(_all("rivals")), 100.0 * Measures.mean(_all("won")), _when("dead"),
			" / ".join(CAUSES.keys().map(func(cause: String) -> String: return "%.0f%%" % (100.0 * _all("cause").count(cause) / GAMES))), _when("land"),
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
	_twins()
	print("done")
	get_tree().quit()


func _all(what: String) -> Array:
	return _lives.map(func(life: Dictionary) -> Variant: return life[what])


## A person by evolved dials beside a band with the same that sets out with him, each up to his first land. Then the person's court is left out and his
## seat played as a rival's, so that the money at the end is a protector's for both.
func _twins() -> void:
	_pairs.clear()
	_pairs.resize(TWINS)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_twin, TWINS, -1, true))
	print("\nONE BAND AMONG OTHERS: a person by evolved dials, and a band with the same setting out with him, %d games; z of the difference" % TWINS)
	print("  %-38s %14s %14s %6s" % ["", "person", "rival", "z"])
	for what: String in _pairs[0][0]:
		var one := _pairs.map(func(pair: Array) -> float: return pair[0][what])
		var other := _pairs.map(func(pair: Array) -> float: return pair[1][what])
		var gaps := range(TWINS).map(func(i: int) -> float: return one[i] - other[i])
		var form := func(values: Array) -> String: return "%.2f (%.2f)" % [Measures.mean(values), Measures.deviation(values) / sqrt(TWINS)]
		print("  %-38s %14s %14s %6.1f" % [what, form.call(one), form.call(other), Measures.mean(gaps) / maxf(Measures.deviation(gaps) / sqrt(TWINS), 1e-9)])


func _twin(index: int) -> void:
	var life := Life.new(index, _starts(index))
	var game := life.game
	var style: PackedFloat64Array = life.pool[index % life.pool.size()]
	var person := Twin.new(life, style)
	var pair := [{}, {}]
	var seats := [life.you, game.set_out()]
	life.bands[life.you] = style
	life.bands.append(style)
	var early := [-1.0, -1.0]
	for season in Career.LIFE:
		if life.court == null and game.alive(life.you) and early[0] < 0.0:
			life.play_season(person)
		else:
			Bots.play_season(game, life.bands, life.governors, life.pool)
		for i in 2:
			if early[i] < 0.0 and (game.land[seats[i]] != Career.NOBODY or not game.alive(seats[i])):
				early[i] = 100.0 * game.score(seats[i])
	for i in 2:
		var told := {"raids": 0.0, "beaten": 0.0, "paid": 0.0, "home": 0.0, "struck": 0.0}
		var landed := Career.LIFE
		var died := Career.LIFE
		for deed in game.deeds[seats[i]]:
			var age: int = deed[0] - _starts(index)
			if deed[1] == "dead":
				died = age
				break
			if deed[1] == "land":
				landed = mini(landed, age)
			if landed == Career.LIFE and (deed[1] in told or deed[1] == "raid"):
				told["raids" if deed[1] == "raid" else deed[1]] += 1.0
		pair[i] = {"got land": float(landed < Career.LIFE), "seasons without land": float(mini(landed, died)),
			"died without land": float(died < Career.LIFE and landed == Career.LIFE)}
		for what: String in told:
			pair[i]["before land: " + what] = told[what]
		pair[i]["money at first land, death or the end"] = early[i] if early[i] >= 0.0 else 100.0 * game.score(seats[i])
		pair[i]["money of the whole life"] = 100.0 * game.score(seats[i])
	_pairs[index] = pair


func _when(what: String) -> String:
	var seasons := _all(what).filter(func(season: float) -> bool: return season >= 0.0)
	seasons.sort()
	return "%.0f%% s%s" % [100.0 * seasons.size() / GAMES, "-" if seasons.is_empty() else str(int(seasons[seasons.size() / 2]) + 1)]


## The season the lives of a seed begin in, any in which a whole one fits into the world's.
func _starts(index: int) -> int:
	return hash([index, "starts"]) % (Career.SEASONS - Career.LIFE + 1)


func _lead(index: int) -> void:
	var life: Life
	var ruled := 0.0
	var visits := 0.0
	if _dials == ["play"]:
		var play := Enter.new()
		life = play.live(index, _starts(index))
		play.free()
	else:
		life = Life.new(index, _starts(index))
		var habit := Twin.new(life, life.pool[index % life.pool.size()]) if _dials == ["twin"] else Habit.new(_dials)
		while not life.over():
			life.play_season(habit)
			ruled += float(life.rules())
		visits = habit.visits
	var game := life.game
	# the others live on
	while game.age(life.you) < Career.LIFE:
		Bots.play_season(game, life.bands, life.governors, life.pool)
	var told := {"dead": -1.0, "cause": "",
		"money": 100.0 * game.score(life.you), "land": -1.0, "rule": -1.0, "first": -1.0, "ruled": ruled, "visits": visits, "rivals": 0.0, "won": 1.0}
	var others := range(life.you).filter(func(band: int) -> bool: return game.age(band) < Career.LIFE + NEAR)
	for band: int in others:
		told.rivals += 100.0 * game.score(band) / others.size()
		told.won *= float(game.score(life.you) > game.score(band))
	var before := ""
	for deed in game.deeds[life.you]:
		var age := float(deed[0] - _starts(index))
		if deed[1] == "dead":
			told.dead = age
			told.cause = before
			break
		before = deed[1]
		if deed[1] in ["land", "rule"] and told[deed[1]] < 0.0:
			told[deed[1]] = age
		if deed[1] in ["rule", "failed"] and told.first < 0.0:
			told.first = float(deed[1] == "rule")
	_lives[index] = told
