extends Node
## Lets styles of rule evolve in scripts/core/small_court.gd: everyone in a population plays at tables drawn at random, the
## better half by money are copied with small changes, a few newcomers join. Beside the evolved runs stand two controls:
## "drift", where chance picks the better half, and "unthreatened", where nobody ever challenges, so that only the revenue
## formula is left to shape a ruler. What came of it is measured and printed by evolve_measures.gd.
## It is NOT a check: it asserts nothing, prints its tables and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/evolve_run.tscn

const Bots = preload("res://scripts/core/small_court_bots.gd")
const Court = preload("res://scripts/core/small_court.gd")
const Measures = preload("res://tests/evolve_measures.gd")

const LANDS: Array[float] = [0.0, 0.5, 1.0]
const RUNS := 6
const POPULATION := 100
const GENERATIONS := 200
## Games each plays in a generation; how far a copy's dials stray (one standard deviation); newcomers a generation.
const GAMES := 4
const STRAY := 0.05
const NEWCOMERS := 5
## Styles kept of each evolved run for others to play against: copies of its best, never newcomers.
const SAVED := 8
const SNAPSHOTS: Array[int] = [0, 50, 100, 200]

## Runs to evolve, each {"land", "kind", "run"}; _evolve adds "means" (the mean dials of each generation) and "snaps" (the
## populations at SNAPSHOTS).
var _runs: Array[Dictionary] = []


func _ready() -> void:
	var clock := Time.get_ticks_msec()
	for land in LANDS:
		for kind: String in ["evolved", "unthreatened"]:
			for run in (RUNS if kind == "evolved" else RUNS / 2):
				_runs.append({"land": land, "kind": kind, "run": run})
	# the land comes in only through the scores, which drift does not look at
	for run in 5 * RUNS:
		_runs.append({"land": 0.0, "kind": "drift", "run": run})
	parallel(_evolve, _runs.size())
	print("evolved in %d s" % ((Time.get_ticks_msec() - clock) / 1000))
	_save()
	Measures.new().report(_runs, LANDS)
	print("done in %d s" % ((Time.get_ticks_msec() - clock) / 1000))
	get_tree().quit()


## Writes what each evolved run bred to Bots.EVOLVED: by land, a list for each run.
func _save() -> void:
	var lands := []
	for land in LANDS:
		var lists := _runs.filter(func(run: Dictionary) -> bool: return run.land == land and run.kind == "evolved").map(
			func(run: Dictionary) -> String: return "\t\t[\n\t\t\t%s\n\t\t]" % ",\n\t\t\t".join(run.snaps[GENERATIONS].slice(0, SAVED).map(
				func(style: PackedFloat64Array) -> String: return "[%s]" % ", ".join(Array(style).map(func(dial: float) -> String: return "%.3f" % dial)))))
		lands.append("\t\"%s\": [\n%s\n\t]" % [land, ",\n".join(lists)])
	DirAccess.make_dir_recursive_absolute(Bots.EVOLVED.get_base_dir())
	var file := FileAccess.open(Bots.EVOLVED, FileAccess.WRITE)
	file.store_string("{\n%s\n}\n" % ",\n".join(lands))


## Shares the calls out over the processors. Each call has its own seed and result, so the order changes nothing.
static func parallel(what: Callable, count: int) -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(what, count, -1, true))


func _evolve(index: int) -> void:
	var run := _runs[index]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([run.land, run.kind, run.run])
	var people: Array[PackedFloat64Array] = []
	for i in POPULATION:
		people.append(Bots.random_style(dice))
	run.means = []
	run.snaps = {}
	for generation in GENERATIONS + 1:
		if run.kind == "unthreatened":
			for style in people:
				style[Bots.NERVE] = 1.0
		run.means.append(Measures.means(people))
		if generation in SNAPSHOTS:
			run.snaps[generation] = people
		people = _next(people, _scores(people, run, dice), dice)


func _scores(people: Array[PackedFloat64Array], run: Dictionary, dice: RandomNumberGenerator) -> PackedFloat64Array:
	var scores := PackedFloat64Array()
	scores.resize(POPULATION)
	if run.kind == "drift":
		for i in POPULATION:
			scores[i] = dice.randf()
		return scores
	for game in GAMES:
		var seats := shuffled(POPULATION, dice)
		for table in range(0, POPULATION, Court.SEATS):
			var styles: Array[PackedFloat64Array] = []
			for seat in Court.SEATS:
				styles.append(people[seats[table + seat]])
			var kept := play(styles, dice.randi(), run.land).kept
			for seat in Court.SEATS:
				scores[seats[table + seat]] += kept[seat]
	return scores


static func play(styles: Array[PackedFloat64Array], from_seed: int, land: float) -> Court:
	var court := Court.new(from_seed, land)
	for turn in Court.ROUNDS:
		Bots.play_round(court, styles)
	return court


## The numbers below `count` in a random order.
static func shuffled(count: int, dice: RandomNumberGenerator) -> Array:
	var order := range(count)
	for i in range(count - 1, 0, -1):
		var other := dice.randi_range(0, i)
		var held: int = order[i]
		order[i] = order[other]
		order[other] = held
	return order


func _next(people: Array[PackedFloat64Array], scores: PackedFloat64Array, dice: RandomNumberGenerator) -> Array[PackedFloat64Array]:
	var order := range(POPULATION)
	order.sort_custom(func(a: int, b: int) -> bool: return scores[a] > scores[b])
	var result: Array[PackedFloat64Array] = []
	for i in POPULATION - NEWCOMERS:
		var style := people[order[i % (POPULATION / 2)]].duplicate()
		for dial in Bots.DIALS:
			style[dial] = clampf(style[dial] + dice.randfn(0.0, STRAY), 0.0, 1.0)
		result.append(style)
	for i in NEWCOMERS:
		result.append(Bots.random_style(dice))
	return result
