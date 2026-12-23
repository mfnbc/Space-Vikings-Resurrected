extends Node
## Lets bands and governors evolve against each other in scripts/core/career.gd, as two populations that never mix: all
## play in games drawn at random, the better half of each by money are copied with small changes, a few newcomers join.
## Controls: "drift", where chance picks the better half; "unpaid", where governors never pay tribute. What came of it is
## measured and printed by career_measures.gd.
## It is NOT a check: it asserts nothing, prints its tables and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/career_run.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Measures = preload("res://tests/career_measures.gd")
const Run = preload("res://tests/evolve_run.gd")

const KINDS := {"evolved": 6, "drift": 12, "unpaid": 3}
const RIVALS := 4
const BANDS := 80
const GOVERNORS := 60
const GENERATIONS := 120
## Rounds of games a generation; how far a copy's dials stray (one standard deviation); the part that are newcomers.
const ROUNDS := 3
const STRAY := 0.05
const NEW := 0.05
## Styles kept of each evolved run's bands and governors for a person to live among: copies of its best, never newcomers.
const SAVED := 8

## Runs to evolve, each {"kind", "run"}; _evolve adds "bands" and "governors", each a list of the populations at each of
## Measures.SHOWN.
var _runs: Array[Dictionary] = []


func _ready() -> void:
	var clock := Time.get_ticks_msec()
	for kind: String in KINDS:
		for run in KINDS[kind]:
			_runs.append({"kind": kind, "run": run})
	Run.parallel(_evolve, _runs.size())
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


func _evolve(index: int) -> void:
	var run := _runs[index]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([run.kind, run.run])
	var bands := range(BANDS).map(func(_i: int) -> PackedFloat64Array: return Bots.random_style(Bots.BAND_DIALS, dice))
	var governors := range(GOVERNORS).map(func(_i: int) -> PackedFloat64Array: return Bots.random_style(Bots.GOVERNOR_DIALS, dice))
	run.bands = []
	run.governors = []
	for generation in GENERATIONS + 1:
		if run.kind == "unpaid":
			for style: PackedFloat64Array in governors:
				style[Bots.FEAR] = 0.0
		if generation in Measures.SHOWN:
			run.bands.append(bands)
			run.governors.append(governors)
		var scores := _scores(bands, governors, run.kind, dice)
		bands = _next(bands, scores[0], dice)
		governors = _next(governors, scores[1], dice)


## The money of every band and of every governor. Each round seats every band once.
func _scores(bands: Array, governors: Array, kind: String, dice: RandomNumberGenerator) -> Array[PackedFloat64Array]:
	var result: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
	result[0].resize(BANDS)
	result[1].resize(GOVERNORS)
	if kind == "drift":
		for list in result:
			for i in list.size():
				list[i] = dice.randf()
		return result
	var posts := []
	for turn in ROUNDS:
		var order := Run.shuffled(BANDS, dice)
		for first in range(0, BANDS, RIVALS):
			var who := order.slice(first, first + RIVALS)
			# a list of whole shuffles seats every governor equally often
			if posts.is_empty():
				posts = Run.shuffled(GOVERNORS, dice)
			var where := posts.slice(0, Career.PLANETS)
			posts = posts.slice(Career.PLANETS)
			var game := Bots.play(who.map(func(i: int) -> PackedFloat64Array: return bands[i]),
				where.map(func(i: int) -> PackedFloat64Array: return governors[i]), dice.randi())
			for i in RIVALS:
				result[0][who[i]] += game.score(i)
			for i in Career.PLANETS:
				result[1][where[i]] += game.kept[i]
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
