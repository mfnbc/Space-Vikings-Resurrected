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
const Land = preload("res://scripts/core/land.gd")
const Life = preload("res://scripts/core/life.gd")
const Measures = preload("res://tests/evolve_measures.gd")
const Play = preload("res://tests/life_play.gd")

const GAMES := 100
const TWINS := 600
const FIRST := 5  ## seasons that are the first few
const WEARS: Array[float] = [1.0, 2.0]  ## in parts of Career.WEAR
const NEAR := 10  ## bands that set out in as many seasons up to his are those he is compared with
## The habits that are tried under other wear too.
const RAIDS := {"settle at once": 0, "raid once, settle": 1, "raid 2 times, settle": 2, "raid 3 times, settle": 3, "raid 5 times, settle": 5,
	"raid 8 times, settle": 8, "raid for life, stay out": 999}

## By name: the raids he tries before he takes land, whether he takes each loot home, the fitness below which he rests at home, and the part
## of his money he spends each season on people for his land.
const HABITS := {
	"do nothing": [],
	"settle at once": [0, false, 0.0, 1.0],
	"raid once, settle": [1, false, 0.0, 1.0],
	"raid 2 times, settle": [2, false, 0.0, 1.0],
	"raid 3 times, settle": [3, false, 0.0, 1.0],
	"raid 5 times, settle": [5, false, 0.0, 1.0],
	"raid 8 times, settle": [8, false, 0.0, 1.0],
	"raid for life, stay out": [999, false, 0.0, 1.0],
	"raid for life, take it home": [999, true, 0.0, 1.0],
	"raid for life, rest when unfit": [999, true, 0.8, 1.0],
	"raid 5 times and rest, settle": [5, true, 0.8, 1.0],
	"settle at once, bring nobody": [0, false, 0.0, 0.0],
	"settle at once, bring people slowly": [0, false, 0.0, 0.3],
	"Enter at every question": ["play"],
	"as the evolved do": ["twin"],
}


class Habit:
	extends RefCounted
	var dials: Array

	func _init(of: Array) -> void:
		dials = of

	func turn(life: Life) -> void:
		var game := life.game
		var you := life.you
		if dials.is_empty():
			return
		if game.place[you] == Career.HOME and game.fit[you] < dials[2] * game.best[you]:
			return
		if game.place[you] != Career.HOME and (life.reach().is_empty() or minf(game.force[you], game.fit[you] / game.best[you]) < maxf(0.5, dials[2])
				or (dials[1] and game.loot[you] > 0.0)):
			life.go_home()
			return
		var style: PackedFloat64Array = [INF, 0.0, 0.0, 0.0, dials[3]]
		var best := life.reach()[0] if game.place[you] == Career.HOME else game.place[you]
		for to in life.reach():
			if Bots.hopes(game, you, to, style) > Bots.hopes(game, you, best, style) + 1e-6:
				best = to
		life.visit(best)
		if not settles(life):
			life.raid(Bots.prey(game, you))
		else:
			Bots.resettle(game, you, life.all)
		at_home(life)

	func settles(life: Life) -> bool:
		return life.game.deeds[life.you].filter(func(deed: Array) -> bool: return deed[1] in ["raid", "beaten"]).size() >= dials[0]

	func takes(life: Life, site: Array) -> bool:
		return not site.is_empty() and life.game.land[life.you] == Career.NOBODY and settles(life) \
			and Play.Measures.Counted.good(life.game, life.you, site, dials[3])

	func answers(_life: Life, _site: Array, _band: int, choices: Array) -> Array:
		return choices[0]

	func lets(_life: Life, _asked: Dictionary) -> bool:
		return true

	func at_lodging(_life: Life) -> void:
		pass

	func at_home(life: Life) -> void:
		if life.game.land[life.you] != Career.NOBODY:
			life.bring(dials[3] * life.game.hoard[life.you])


## Does by a person's moves what career_bots.gd does with a style.
class Twin:
	extends Habit
	var style: PackedFloat64Array

	func _init(by: PackedFloat64Array) -> void:
		super([0, false, 0.0, by[Bots.BRING]])
		style = by

	func turn(life: Life) -> void:
		var game := life.game
		var you := life.you
		if Bots.winters(game, you, style[Bots.WINTER]):
			life.go_home()
			return
		life.visit(Bots.target(game, you, style))
		if not Bots.resettle(game, you, life.all) and not Bots.lodge(game, you, style[Bots.LEAST], life.all):
			_raid(life, style[Bots.RAID])
		super.at_home(life)

	func _raid(life: Life, often: float) -> void:
		if life.game.dice.randf() < often:
			life.raid(Bots.prey(life.game, life.you))

	func takes(life: Life, site: Array) -> bool:
		var all := []
		all.resize(life.you + 1)
		all[life.you] = style
		return Bots.takes(life.game, life.you, site, all)

	func at_home(life: Life) -> void:
		if not Bots.resettle(life.game, life.you, life.all):
			_raid(life, style[Bots.FEUD])
		super.at_home(life)

	func at_lodging(life: Life) -> void:
		Bots.resettle(life.game, life.you, life.all)
		super.at_home(life)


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
	print("in the %d seasons up to his have (rivals), and the share of lives he ends richer than each; the share that die and get land, with the" % NEAR)
	print("median season of it; raids tried; what the crew's fitness is at the end")
	print("%-38s %-12s %6s  %4s  %-10s %-10s %6s %5s" % ["", "money", "rivals", "wins", "dead", "land", "raids", "fit"])
	for named: String in HABITS:
		_lead_all(HABITS[named])
		money[named] = _all("money")
		print("%-38s %5.0f (%2.0f)   %6.0f  %3.0f%%  %-10s %-10s %6.1f %4.0f%%" % [named, Measures.mean(money[named]),
			Measures.deviation(money[named]) / sqrt(GAMES), Measures.mean(_all("rivals")), 100.0 * Measures.mean(_all("won")), _when("dead"),
			_when("land"), Measures.mean(_all("raids")), 100.0 * Measures.mean(_all("fit"))])
	print("\nBY THE WEAR OF A SEASON IN SPACE: money of the same habits (standard error), in brackets what they earned in %d seasons, spent or not" % FIRST)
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


## A person by evolved dials beside a band with the same that sets out with him.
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
	life.bands.append(style)
	var early := [-1.0, -1.0]
	for season in Career.LIFE:
		life.play_season(person)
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
			early = Play.Measures.earned(life.game, life.you) if life.game.age(life.you) <= FIRST else early
	var game := life.game
	var fit := game.fit[life.you]
	# the others live on
	while game.age(life.you) < Career.LIFE:
		Bots.play_season(game, life.bands, life.pool)
	var told := {"dead": -1.0, "money": 100.0 * game.score(life.you), "land": -1.0, "rivals": 0.0, "won": 1.0,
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
		if what in ["dead", "land"] and told[what] < 0.0:
			told[what] = age
		told.raids += float(what in ["raid", "beaten"])
	_lives[index] = told
