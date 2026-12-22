extends Node
## Plays scripts/rules/region_rules.gd to see what emerges: how many provinces take a protector, what that does to
## output and to the bands, and whether it lasts. It is NOT a check: it holds no answers, asserts nothing, prints
## two tables and quits. Run it to look at the numbers while tuning them.
##
##   godot --headless --fixed-fps 60 --path . res://tests/region_run.tscn

const RegionRules = preload("res://scripts/rules/region_rules.gd")

const PROVINCES := 20
const ROUNDS := 400
## The last rounds of each history are averaged, and that over the seeds.
const COUNTED := 100
const SEEDS := 10
const BANDS: Array[float] = [0.1, 0.3, 0.6, 0.8, 1.0, 1.3]
const FORESIGHTS: Array[float] = [0.0, 1.0]
const OWN_THREATS: Array[float] = [0.0, 0.5, 1.0]
const SHARE := 0.5


func _ready() -> void:
	print("%d provinces, share %.1f; hired, dismissed and left are per 100 rounds in the whole region" % [PROVINCES, SHARE])
	print("")
	print("by bands per province, own_threat 1")
	_heading()
	for foresight in FORESIGHTS:
		for bands in BANDS:
			_row(bands, foresight, 1.0)
	print("")
	print("by own_threat, 1 band per province")
	_heading()
	for foresight in FORESIGHTS:
		for own_threat in OWN_THREATS:
			_row(1.0, foresight, own_threat)
	print("done")
	get_tree().quit()


func _heading() -> void:
	print("%-10s %-11s %-6s %-8s %-7s %-11s %-12s %-6s %-10s %-6s" % [
		"foresight", "own_threat", "bands", "settled", "output", "raids/prov", "band income", "hired", "dismissed", "left"
	])


func _row(bands: float, foresight: float, own_threat: float) -> void:
	var dials := {"foresight": foresight, "own_threat": own_threat, "share": SHARE}
	var band_count := roundi(bands * PROVINCES)
	var sums := {"settled": 0.0, "output": 0.0, "raids": 0.0, "earned": 0.0, "hired": 0.0, "dismissed": 0.0, "left": 0.0}
	for from in SEEDS:
		_play(band_count, dials, from, sums)
	var rounds := float(COUNTED * SEEDS)
	print("%-10.1f %-11.1f %-6.1f %-8.3f %-7.3f %-11.3f %-12.4f %-6.1f %-10.1f %-6.1f" % [
		foresight,
		own_threat,
		bands,
		sums.settled / rounds / PROVINCES,
		sums.output / rounds / PROVINCES,
		sums.raids / rounds / PROVINCES,
		sums.earned / rounds / band_count,
		sums.hired / rounds * 100.0,
		sums.dismissed / rounds * 100.0,
		sums.left / rounds * 100.0,
	])


## Plays one history and adds its last rounds to the sums.
func _play(band_count: int, dials: Dictionary, from: int, sums: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = from
	var region := RegionRules.new_region(PROVINCES, band_count)
	for i in ROUNDS:
		var events := RegionRules.play_round(region, dials, rng)
		if i < ROUNDS - COUNTED:
			continue
		for what: String in events:
			sums[what] += events[what]
		sums.settled += PROVINCES - RegionRules.unguarded_count(region)
		for province in region.provinces:
			sums.output += province.output
