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


func _ready() -> void:
	var clock := Time.get_ticks_msec()
	for kind: String in kinds:
		for run in kinds[kind]:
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
		if generation in Measures.SHOWN:
			run.bands.append(bands)
			run.governors.append(governors)
		var scores := _scores(bands, governors, run.kind, dice)
		bands = _next(bands, scores[0], dice)
		governors = _next(governors, scores[1], dice)


## The mean money of a life of every band style, and the money of every governor.
func _scores(bands: Array, governors: Array, kind: String, dice: RandomNumberGenerator) -> Array[PackedFloat64Array]:
	var result: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
	result[0].resize(BANDS)
	result[1].resize(GOVERNORS)
	if kind == "drift":
		for list in result:
			for i in list.size():
				list[i] = dice.randf()
		return result
	var lives := PackedInt32Array()
	lives.resize(BANDS)
	var posts := []
	for turn in GAMES:
		var who := []
		for seating in SEATINGS:
			who.append_array(Run.shuffled(BANDS, dice))
		# a list of whole shuffles seats every governor equally often
		if posts.is_empty():
			posts = Run.shuffled(GOVERNORS, dice)
		var where := posts.slice(0, Career.planets)
		posts = posts.slice(Career.planets)
		var game := Bots.play(Measures.career_of(kind, dice.randi()), who.map(func(i: int) -> PackedFloat64Array: return bands[i]),
			where.map(func(i: int) -> PackedFloat64Array: return governors[i]), bands)
		for band in mini(who.size(), game.force.size()):
			if game.deeds[band][0][Career.SEASON] <= Measures.JUDGED:
				result[0][who[band]] += game.score(band)
				lives[who[band]] += 1
		for i in Career.planets:
			result[1][where[i]] += game.kept[i]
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
