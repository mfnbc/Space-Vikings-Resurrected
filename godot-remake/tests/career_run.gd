extends Node
## Lets bands and governors evolve against each other in scripts/core/career.gd, as two populations that never mix: all
## play in games drawn at random, the better half of each by money are copied with small changes, a few newcomers join.
## A band's money is its Career.score, what it had after Career.LIFE seasons or at its death, whenever it set out, and only bands
## that set out in time to have as many are judged. Controls: "drift", where chance picks the better half; "at once" and
## "four", other rules for how many set out (career_measures.gd). What came of it is measured and printed there.
## It is NOT a check: it asserts nothing, prints its tables and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/career_run.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Measures = preload("res://tests/career_measures.gd")
const Run = preload("res://tests/evolve_run.gd")

const BANDS := 80
const GOVERNORS := 60
const GENERATIONS := 120
## Games a generation, which seat every governor three times; how far a copy's dials stray (one standard deviation); the part that are
## newcomers.
const GAMES := 15
const STRAY := 0.05
const NEW := 0.05
## Every style is seated as often as any other, this many times a game; whoever sets out after them all is not judged.
const SEATINGS := 5
## Styles kept of each evolved run's bands and governors for a person to live among: copies of its best, never newcomers.
const SAVED := 8

var kinds := {"evolved": 6, "drift": 12}
## Runs to evolve, each {"kind", "run"}; _evolve adds "bands" and "governors", each a list of the populations at each of
## Measures.SHOWN.
var _runs: Array[Dictionary] = []
var _games: Array[Dictionary] = []  # of all runs in one generation


func _ready() -> void:
	var clock := Time.get_ticks_msec()
	for kind: String in kinds:
		for run in kinds[kind]:
			_runs.append({"kind": kind, "run": run})
	_evolve()
	print("evolved in %d s" % ((Time.get_ticks_msec() - clock) / 1000))
	_save()
	Measures.new().report(_runs)
	print("done in %d s" % ((Time.get_ticks_msec() - clock) / 1000))
	get_tree().quit()


## Writes what each evolved run bred to Bots.EVOLVED.
func _save() -> void:
	var runs := []
	for run in _runs.filter(func(one: Dictionary) -> bool: return one.kind == "evolved"):
		var lists := []
		for who: String in ["bands", "governors"]:
			var people: Array = run[who][Measures.LAST]
			var first := ceili(people.size() * NEW)
			lists.append("\t\t\"%s\": [\n\t\t\t%s\n\t\t]" % [who, ",\n\t\t\t".join(people.slice(first, first + SAVED).map(
				func(style: PackedFloat64Array) -> String: return "[%s]" % ", ".join(Array(style).map(func(dial: float) -> String: return "%.3f" % dial))))])
		runs.append("\t{\n%s\n\t}" % ",\n".join(lists))
	var file := FileAccess.open(Bots.EVOLVED, FileAccess.WRITE)
	file.store_string("[\n%s\n]\n" % ",\n".join(runs))


## All runs side by side, a generation at a time, so that the games of all are shared out over the computer's threads.
func _evolve() -> void:
	for run in _runs:
		var dice := RandomNumberGenerator.new()
		dice.seed = hash([run.kind, run.run])
		run.dice = dice
		run.people = [range(BANDS).map(func(_i: int) -> PackedFloat64Array: return Bots.random_style(Bots.BAND_DIALS, dice)),
			range(GOVERNORS).map(func(_i: int) -> PackedFloat64Array: return Bots.random_style(Bots.GOVERNOR_DIALS, dice))]
		run.bands = []
		run.governors = []
	for generation in GENERATIONS + 1:
		_games.clear()
		for run in _runs:
			if generation in Measures.SHOWN:
				run.bands.append(run.people[0])
				run.governors.append(run.people[1])
			run.games = [] if run.kind == "drift" else _seated(run)
			_games.append_array(run.games)
		Run.parallel(_play, _games.size())
		for run in _runs:
			var scores := _scores(run)
			run.people = [_next(run.people[0], scores[0], run.dice), _next(run.people[1], scores[1], run.dice)]


## The games of a run in a generation: who has which seat, by number, and the seed.
func _seated(run: Dictionary) -> Array[Dictionary]:
	var games: Array[Dictionary] = []
	var posts := []
	for turn in GAMES:
		var who := []
		for seating in SEATINGS:
			who.append_array(Run.shuffled(BANDS, run.dice))
		# a list of whole shuffles seats every governor equally often
		if posts.is_empty():
			posts = Run.shuffled(GOVERNORS, run.dice)
		games.append({"kind": run.kind, "people": run.people, "who": who, "where": posts.slice(0, Career.planets), "seed": run.dice.randi()})
		posts = posts.slice(Career.planets)
	return games


## Leaves "lives", the band and money of each that is judged, and "kept", by planet.
func _play(index: int) -> void:
	var seats := _games[index]
	var who: Array = seats.who
	var bands: Array = seats.people[0]
	var governors: Array = seats.people[1]
	var game := Bots.play(Measures.career_of(seats.kind, seats.seed), who.map(func(i: int) -> PackedFloat64Array: return bands[i]),
		seats.where.map(func(i: int) -> PackedFloat64Array: return governors[i]), bands)
	seats.lives = []
	for band in mini(who.size(), game.force.size()):
		if game.deeds[band][0][Career.SEASON] <= Measures.JUDGED:
			seats.lives.append([who[band], game.score(band)])
	seats.kept = game.kept


## The mean money of a life of every band style, and the money of every governor.
func _scores(run: Dictionary) -> Array[PackedFloat64Array]:
	var result: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
	result[0].resize(BANDS)
	result[1].resize(GOVERNORS)
	if run.kind == "drift":
		for list in result:
			for i in list.size():
				list[i] = run.dice.randf()
		return result
	var lives := PackedInt32Array()
	lives.resize(BANDS)
	for seats: Dictionary in run.games:
		for life: Array in seats.lives:
			result[0][life[0]] += life[1]
			lives[life[0]] += 1
		for i in Career.planets:
			result[1][seats.where[i]] += seats.kept[i]
	for i in BANDS:
		result[0][i] /= maxi(lives[i], 1)
	return result


func _next(people: Array, scores: PackedFloat64Array, dice: RandomNumberGenerator) -> Array:
	var count := people.size()
	var order := range(count)
	order.sort_custom(func(a: int, b: int) -> bool: return scores[a] > scores[b])
	var result := []
	for i in count:
		if i < count * NEW:
			result.append(Bots.random_style(people[0].size(), dice))
			continue
		var style: PackedFloat64Array = people[order[i % (count / 2)]].duplicate()
		for dial in style.size():
			style[dial] = clampf(style[dial] + dice.randfn(0.0, STRAY), 0.0, 1.0)
		result.append(style)
	return result
