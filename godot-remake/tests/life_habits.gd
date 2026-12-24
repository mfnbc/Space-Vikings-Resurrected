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
const ALWAYS := 0.0
const NEVER := 2.0
const FIRST := 5  ## seasons that are the first few
const WEARS: Array[float] = [0.0, 0.5, 1.0, 2.0]  ## in parts of Career.WEAR
const NEAR := 10  ## bands that set out in as many seasons up to his are those he is compared with
const GOOD := 0.5  ## the least land a habit settles for
## The habits that are tried under other wear too.
const RAIDS := {"settle at once": 0, "raid once, settle": 1, "raid 2 times, settle": 2, "raid 3 times, settle": 3, "raid 5 times, settle": 5,
	"raid 8 times, settle": 8, "raid for life, stay out": 999}

## By name: the raids he tries before he takes land, whether he takes each loot home, the chance alone above which he challenges a
## ruler (promising each backer a quarter), and the fitness below which he rests at home. As ruler he pays the strongest seat 30% and
## keeps his word.
const HABITS := {
	"do nothing": [],
	"settle at once": [0, false, NEVER, 0.0],
	"raid once, settle": [1, false, NEVER, 0.0],
	"raid 2 times, settle": [2, false, NEVER, 0.0],
	"raid 3 times, settle": [3, false, NEVER, 0.0],
	"raid 5 times, settle": [5, false, NEVER, 0.0],
	"raid 8 times, settle": [8, false, NEVER, 0.0],
	"raid for life, stay out": [999, false, NEVER, 0.0],
	"raid for life, take it home": [999, true, NEVER, 0.0],
	"raid for life, rest when unfit": [999, true, NEVER, 0.8],
	"settle at once, challenge always": [0, false, ALWAYS, 0.0],
	"settle at once, challenge above 60%": [0, false, 0.6, 0.0],
	"Enter at every question": ["play"],
	"as the evolved do": ["twin"],
}


class Habit:
	extends RefCounted
	var dials: Array
	var seat := 0  # at court

	func _init(of: Array) -> void:
		dials = of

	func turn(life: Life) -> void:
		var game := life.game
		var you := life.you
		if dials.is_empty():
			return
		if game.place[you] == Career.HOME and game.fit[you] < dials[3] * game.best[you]:
			return
		if game.place[you] != Career.HOME and (life.reach().is_empty() or minf(game.force[you], game.fit[you] / game.best[you]) < maxf(0.5, dials[3])
				or (dials[1] and game.loot[you] > 0.0)):
			life.go_home()
			return
		var least := GOOD if settles(life) else INF
		var best := life.reach()[0] if game.place[you] == Career.HOME else game.place[you]
		for to in life.reach():
			if Bots.hopes(game, you, to, least) > Bots.hopes(game, you, best, least) + 1e-6:
				best = to
		life.visit(best)
		var empty := Career.pick(game.known(you), true)
		if not settles(life):
			life.raid(Bots.prey(game, you))
		elif not empty.is_empty() and empty[Career.LIVING] >= GOOD:
			life.settle(empty)

	func settles(life: Life) -> bool:
		return life.game.deeds[life.you].filter(func(deed: Array) -> bool: return deed[1] in ["raid", "beaten"]).size() >= dials[0]

	func takes(life: Life, living: float) -> bool:
		return living >= GOOD and settles(life)

	func answers(_life: Life, _site: Array, _band: int, choices: Array) -> Array:
		return choices[0]

	func at_home(_life: Life) -> void:
		pass

	func at_court(life: Life, _pot: float, _since: int) -> void:
		seat = life.seat

	func shares(court: Court) -> PackedFloat64Array:
		return CourtBots.shares([0.3, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0], court)

	func promise(court: Court) -> float:
		return 0.25 if Court.chance(court.force, seat, court.ruler, [0, 0, 0, 0]) > dials[2] else -1.0

	func side(court: Court, who: int, promised: float) -> int:
		var on := court.force[who] + court.force[seat]
		return CourtBots.side([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], court.split[seat], promised * court.trust[who] * on / (on + court.force[court.ruler]))


## Does by a person's moves what career_bots.gd does with a style. At court he serves.
class Twin:
	extends Habit
	var style: PackedFloat64Array

	func _init(by: PackedFloat64Array) -> void:
		super([0, false, NEVER, 0.0])
		style = by

	func turn(life: Life) -> void:
		var game := life.game
		var you := life.you
		if Bots.winters(game, you, style[Bots.WINTER]):
			life.go_home()
			return
		life.visit(Bots.target(game, you, style[Bots.LEAST]))
		var empty := Career.pick(game.known(you), true)
		if not empty.is_empty() and empty[Career.LIVING] >= style[Bots.LEAST]:
			life.settle(empty)
		elif game.dice.randf() < style[Bots.RAID]:
			life.raid(Bots.prey(game, you))

	func takes(life: Life, living: float) -> bool:
		var game := life.game
		return living > life.holding()[Career.LIVING] if game.land[life.you] != Career.NOBODY else living >= style[Bots.LEAST]

	func at_home(life: Life) -> void:
		if life.game.dice.randf() < style[Bots.FEUD]:
			life.raid(Bots.prey(life.game, life.you))


## life_play.gd with nobody at the keys but Enter.
class Enter:
	extends Play

	func _put(_line: String) -> void:
		pass

	func _read() -> String:
		return ""


var _dials := []
var _wear := Career.WEAR
var _lives: Array[Dictionary] = []
var _pairs: Array[Array] = []


func _ready() -> void:
	var money := {}
	print("%d lives each. Money in hundredths of a season of the best land (standard error), for the dead what they had put by; what all who set out" % GAMES)
	print("in the %d seasons up to his have (rivals), and the share of lives he ends richer than each; the share that die, get land and rule, with the" % NEAR)
	print("median season of it; raids tried; what the crew's fitness is at the end; seasons ruled")
	print("%-38s %-12s %6s  %4s  %-10s %-10s %-10s %6s %5s %6s" % ["", "money", "rivals", "wins", "dead", "land", "rule", "raids", "fit", "ruled"])
	for named: String in HABITS:
		_lead_all(HABITS[named])
		money[named] = _all("money")
		print("%-38s %5.0f (%2.0f)   %6.0f  %3.0f%%  %-10s %-10s %-10s %6.1f %4.0f%% %6.1f" % [named, Measures.mean(money[named]),
			Measures.deviation(money[named]) / sqrt(GAMES), Measures.mean(_all("rivals")), 100.0 * Measures.mean(_all("won")), _when("dead"),
			_when("land"), _when("rule"), Measures.mean(_all("raids")), 100.0 * Measures.mean(_all("fit")), Measures.mean(_all("ruled"))])
	print("\nBY THE WEAR OF A SEASON IN SPACE: the money of the same habits (standard error), and in brackets after %d seasons" % FIRST)
	print("  %-26s" % "" + "".join(WEARS.map(func(part: float) -> String: return "%-22.3f" % (part * Career.WEAR))))
	for named: String in RAIDS:
		var line := "  %-26s" % named
		for part in WEARS:
			_wear = part * Career.WEAR
			_lead_all(HABITS[named])
			line += "%-22s" % ("%.0f (%.0f) [%.0f]" % [Measures.mean(_all("money")), Measures.deviation(_all("money")) / sqrt(GAMES), Measures.mean(_all("early"))])
		print(line)
	_wear = Career.WEAR
	_twins()
	print("done")
	get_tree().quit()


func _lead_all(dials: Array) -> void:
	_dials = dials
	_lives.clear()
	_lives.resize(GAMES)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_lead, GAMES, -1, true))


func _all(what: String) -> Array:
	return _lives.map(func(life: Dictionary) -> Variant: return life[what])


## A person by evolved dials beside a band with the same that sets out with him, each up to his first land. Then the person's court is left out and his
## seat played as a rival's, so that the money at the end is a holder's for both.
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
	var person := Twin.new(style)
	var pair := [{}, {}]
	var seats := [life.you, game.set_out()]
	life.bands[life.you] = style
	life.bands.append(style)
	var early := [-1.0, -1.0]
	for season in Career.LIFE:
		if life.court == null and game.alive(life.you) and early[0] < 0.0:
			life.play_season(person)
		else:
			Bots.play_season(game, life.bands, life.pool)
		for i in 2:
			if early[i] < 0.0 and (game.land[seats[i]] != Career.NOBODY or not game.alive(seats[i])):
				early[i] = 100.0 * game.score(seats[i])
	for i in 2:
		var told := {"raids": 0.0, "beaten": 0.0, "paid": 0.0, "home": 0.0}
		var landed := Career.LIFE
		var died := Career.LIFE
		for deed in game.deeds[seats[i]]:
			var age: int = deed[0] - _starts(index)
			if deed[1] == "dead":
				died = age
				break
			if deed[1] in Career.LANDED:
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
	var early := -1.0
	if _dials == ["play"]:
		var play := Enter.new()
		life = play.live(index, _starts(index))
		play.free()
	else:
		life = Life.new(index, _starts(index))
		life.game.wear = _wear
		var habit := Twin.new(life.pool[index % life.pool.size()]) if _dials == ["twin"] else Habit.new(_dials)
		while not life.over():
			life.play_season(habit)
			ruled += float(life.rules())
			early = 100.0 * life.game.score(life.you) if life.game.age(life.you) <= FIRST else early
	var game := life.game
	var fit := game.fit[life.you]
	# the others live on
	while game.age(life.you) < Career.LIFE:
		Bots.play_season(game, life.bands, life.pool)
	var told := {"dead": -1.0, "money": 100.0 * game.score(life.you), "land": -1.0, "rule": -1.0, "ruled": ruled, "rivals": 0.0, "won": 1.0,
		"raids": 0.0, "fit": fit, "early": early}
	var others := range(life.you).filter(func(band: int) -> bool: return game.age(band) < Career.LIFE + NEAR)
	for band: int in others:
		told.rivals += 100.0 * game.score(band) / others.size()
		told.won *= float(game.score(life.you) > game.score(band))
	for deed in game.deeds[life.you]:
		var age := float(deed[0] - _starts(index))
		if age >= Career.LIFE:
			break
		var what: String = "land" if deed[1] in Career.LANDED else deed[1]
		if what in ["dead", "land", "rule"] and told[what] < 0.0:
			told[what] = age
		told.raids += float(what in ["raid", "beaten"])
	_lives[index] = told
