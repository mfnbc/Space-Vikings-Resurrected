extends Node
## Holds scripts/rules/region_rules.gd: single rounds worked by hand, and what must be true of every history whatever
## the dials: the same seed plays the same, outputs stay between 0 and 1, and a band and its province agree.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_region_rules.tscn

const RegionRules = preload("res://scripts/rules/region_rules.gd")

const PROVINCES := 20
const ROUNDS := 200
const SEED := 7

var _bad := 0
var _checked := 0


func _ready() -> void:
	_raided_round()
	_guarded_round()
	_guard_tried()
	_worth()
	_no_bands()
	_same_seed()
	for band_count: int in [2, 12, 20, 26]:
		for foresight: float in [0.0, 1.0]:
			for own_threat: float in [0.0, 1.0]:
				_history(band_count, {"foresight": foresight, "own_threat": own_threat, "share": 0.5})
	print("region rules: %d checked, %d wrong" % [_checked, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func _near(what: String, got: float, want: float, tolerance: float = 1e-6) -> void:
	_checked += 1
	if absf(got - want) > tolerance:
		_bad += 1
		print("WRONG %s: got %.9f, want %.9f" % [what, got, want])


func _is(what: String, ok: bool) -> void:
	_checked += 1
	if not ok:
		_bad += 1
		print("WRONG %s" % what)


func _rng(from: int = SEED) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = from
	return rng


## One roaming band, one province. The raid takes 0.2: half is loot, less a hop of 0.0034, and 0.05 of the missing
## 0.2 grows back. The offer that follows, 0.5 * 0.15 * 0.1 * 0.7702 = 0.0058, does not beat the income average, so
## the band roams on whether or not it reconsiders.
func _raided_round() -> void:
	var region := RegionRules.new_region(1, 1)
	var events := RegionRules.play_round(region, RegionRules.DIALS, _rng())
	_near("raided: earned", events.earned, 0.0966)
	_near("raided: output", region.provinces[0].output, 0.81)
	_near("raided: raid_rate", region.provinces[0].raid_rate, 0.1)
	_near("raided: income", region.bands[0].income, 0.00966)
	_near("raided: offer", RegionRules.offer(region.provinces[0], RegionRules.DIALS), 0.00578, 1e-5)
	_is("raided: one raid, still roaming", events.raids == 1 and region.bands[0].home == RegionRules.NOBODY)


## The same band settled for 0.02. Dismissed it would raid once a round: worth 0.0313 to the governor to avoid, and
## 0.0174 to the band, so neither ends it.
func _guarded_round() -> void:
	var region := RegionRules.new_region(1, 1)
	RegionRules.settle(region, 0, 0, 0.02)
	var events := RegionRules.play_round(region, RegionRules.DIALS, _rng())
	_near("guarded: earned", events.earned, 0.02)
	_near("guarded: output", region.provinces[0].output, 1.0)
	_near("guarded: income", region.bands[0].income, 0.002)
	_is("guarded: no raid, still settled", events.raids == 0 and region.bands[0].home == 0)


## A second band with only the guarded province to raid: beaten it loses 0.3 and the hop, otherwise it raids as usual.
func _guard_tried() -> void:
	var beaten := 0
	for from in ROUNDS:
		var region := RegionRules.new_region(1, 2)
		RegionRules.settle(region, 0, 0, 0.02)
		var events := RegionRules.play_round(region, RegionRules.DIALS, _rng(from))
		beaten += int(events.raids == 0)
		_near("guard tried: earned", events.earned, 0.02 + (-0.3034 if events.raids == 0 else 0.0966))
		_near("guard tried: output", region.provinces[0].output, 1.0 if events.raids == 0 else 0.81)
	_is("guard tried: beaten about 3 in 4, got %d of %d" % [beaten, ROUNDS], absf(beaten - 0.75 * ROUNDS) < 0.1 * ROUNDS)


## At one raid a round output stands at 0.2083: 0.15 * 0.2083 averted a round, and 0.75 * 0.7917 kept for good.
func _worth() -> void:
	_near("worth, foresight 0", RegionRules.most_worth_paying(1.0, {"foresight": 0.0}), 0.03125)
	_near("worth, foresight 1", RegionRules.most_worth_paying(1.0, {"foresight": 1.0}), 0.625)
	_near("worth, no raids", RegionRules.most_worth_paying(0.0, {"foresight": 1.0}), 0.0)


func _no_bands() -> void:
	var region := RegionRules.new_region(PROVINCES, 0)
	var rng := _rng()
	for i in ROUNDS:
		RegionRules.play_round(region, RegionRules.DIALS, rng)
	for province in region.provinces:
		_near("no bands: output", province.output, 1.0)
		_near("no bands: fee", province.fee, 0.0)


func _same_seed() -> void:
	var first := _story(SEED)
	var again := _story(SEED)
	_is("the same seed gives the same history", first == again)
	_is("another seed gives another", first != _story(SEED + 1))


func _story(from: int) -> Array:
	var region := RegionRules.new_region(PROVINCES, 16)
	var rng := _rng(from)
	var story := []
	for i in ROUNDS:
		var events := RegionRules.play_round(region, RegionRules.DIALS, rng)
		story.append([events, region.duplicate(true)])
	return story


## What holds after every round of a history.
func _history(band_count: int, dials: Dictionary) -> void:
	var region := RegionRules.new_region(PROVINCES, band_count)
	var rng := _rng()
	var where := "%d bands, %s" % [band_count, dials]
	var in_range := true
	var agreed := true
	var counted := true
	var settled := 0
	for i in ROUNDS:
		var events := RegionRules.play_round(region, dials, rng)
		settled += events.hired - events.dismissed - events.left
		var guarded := 0
		for p in PROVINCES:
			var province: Dictionary = region.provinces[p]
			in_range = in_range and province.output >= 0.0 and province.output <= 1.0
			if province.protector == RegionRules.NOBODY:
				agreed = agreed and province.fee == 0.0
			else:
				guarded += 1
				agreed = agreed and region.bands[province.protector].home == p
		# Each guarded province's protector calls it home; as many homes as guarded provinces means no other band does.
		agreed = agreed and band_count - RegionRules.roaming_count(region) == guarded
		counted = counted and settled == guarded
	_is("outputs stay in 0..1: " + where, in_range)
	_is("bands and provinces agree: " + where, agreed)
	_is("hires less endings are the settled: " + where, counted)
