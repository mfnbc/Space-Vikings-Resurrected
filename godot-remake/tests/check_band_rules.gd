extends Node
## Holds scripts/rules/band_rules.gd: what a raider band earns by roaming and by settling, which it chooses, and how
## many settle. The figures are worked by hand from the constants; what is also held is that the steady-state output
## is what a direct simulation settles to, that more pressure never earns a roaming band more, that it changes its
## mind once, and that where some settle and some roam both earn the same.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_band_rules.tscn

const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")
const BandRules = preload("res://scripts/rules/band_rules.gd")

## The hand-worked figures are rounded to three or four places.
const HAND := 1e-3
## Too far for the sponsor's help to be in time, and near enough for it.
const FAR_LY := 5.0
const NEAR_LY := 1.7
## The sweep over pressure, in hundredths: 0.01 to 5.
const SWEEP_HUNDREDTHS := 500
## Raids simulated on one province, far more than it takes to settle.
const CYCLES := 1000

var _bad := 0
var _checked := 0


func _ready() -> void:
	_figures()
	_choices()
	_simulation()
	_sweep()
	_balance()
	print("band rules: %d checked, %d wrong" % [_checked, _bad])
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


func _figures() -> void:
	_near("output_under(0)", BandRules.output_under(0.0), 1.0)
	# 0.05 / (1 - 0.8 * 0.95)
	_near("output_under(1)", BandRules.output_under(1.0), 0.2083, HAND)
	# q = 0.95 ^ 10 = 0.5987: 0.4013 / (1 - 0.8 * 0.5987)
	_near("output_under(0.1)", BandRules.output_under(0.1), 0.7702, HAND)
	# 1.7 energy at 0.002
	_near("hop_cost", BandRules.hop_cost(), 0.0034, 1e-9)
	# 0.5 * 0.2 * 0.2083 - 0.0034
	_near("raid_income(1, far)", BandRules.raid_income(1.0, FAR_LY), 0.0174, 2e-4)
	# 1 * 0.2 * 0.75 * 0.2083
	_near("protection_fee(1, far)", BandRules.protection_fee(1.0, FAR_LY), 0.0313, 2e-4)
	_near("protection_fee(1, near)", BandRules.protection_fee(1.0, NEAR_LY), 0.0)
	# output * (0.1 - 0.15 * pressure) = 0.0034
	_near("settling_pressure(far)", BandRules.settling_pressure(FAR_LY), 0.594, HAND)
	_near("settling_pressure(near)", BandRules.settling_pressure(NEAR_LY), 0.0)
	_near("settled_share(0.3, far)", BandRules.settled_share(0.3, FAR_LY), 0.0, HAND)
	# (0.8 - 0.594) / (1 - 0.594)
	_near("settled_share(0.8, far)", BandRules.settled_share(0.8, FAR_LY), 0.508, HAND)
	_near("settled_share(1, far)", BandRules.settled_share(1.0, FAR_LY), 1.0, HAND)
	_near("settled_share(0.8, near)", BandRules.settled_share(0.8, NEAR_LY), 0.0)


func _choices() -> void:
	_choice(0.1, FAR_LY, "raid")
	_choice(1.0, FAR_LY, "settle")
	_choice(0.1, NEAR_LY, "leave")


func _choice(pressure: float, ly: float, want: String) -> void:
	var got := BandRules.choice(pressure, ly)
	_is("choice(%.2f, %.1f): got %s, want %s" % [pressure, ly, got, want], got == want)


## One province from full output, raided and then left to recover for the rounds until the next raid.
func _simulation() -> void:
	for pressure: float in [1.0, 0.2, 0.05]:
		var output := 1.0
		for cycle in CYCLES:
			output *= 1.0 - GovernanceRules.RAID_LOSS
			for i in roundi(1.0 / pressure):
				output += (1.0 - output) * BandRules.RECOVERY
		_near("output_under(%.2f) as simulated" % pressure, BandRules.output_under(pressure), output)


## Over every pressure: raid income never rises, and the choice goes from raiding to settling once.
func _sweep() -> void:
	var lighter := {FAR_LY: INF, NEAR_LY: INF}
	var choices: Array[String] = []
	for hundredths in range(1, SWEEP_HUNDREDTHS + 1):
		var pressure := hundredths / 100.0
		for ly: float in lighter:
			var income := BandRules.raid_income(pressure, ly)
			_is("raid_income does not rise at pressure %.2f, %.1f ly" % [pressure, ly], income <= lighter[ly])
			lighter[ly] = income
		var now := BandRules.choice(pressure, FAR_LY)
		if choices.is_empty() or choices.back() != now:
			choices.append(now)
	_is("choice goes raid to settle once: got %s" % [choices], ", ".join(choices) == "raid, settle")


## Where some bands settle and some roam, both earn the same at the pressure that results.
func _balance() -> void:
	for bands: float in [0.7, 0.8, 0.9]:
		var settled := BandRules.settled_share(bands, FAR_LY)
		_is("some settle and some roam at %.1f bands" % bands, settled > 0.0 and settled < bands)
		var pressure := (bands - settled) / (1.0 - settled)
		_near("roaming_pressure at %.1f bands" % bands, BandRules.roaming_pressure(bands, settled), pressure)
		var fee := BandRules.protection_fee(pressure, FAR_LY)
		_near("fee against raid income at %.1f bands" % bands, fee, BandRules.raid_income(pressure, FAR_LY))
