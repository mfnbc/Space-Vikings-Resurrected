extends Node
## Holds scripts/rules/governance_rules.gd: how much a sponsor can demand of a province at a distance, what it does
## about a raid there, and what the province is to it. The figures are worked by hand from the constants; what is
## also held is that the largest demand never rises with distance, and that it is the edge between staying and leaving.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_governance_rules.tscn

const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")

## The hand-worked figures are rounded to four places.
const HAND := 2e-4
## The sweep over distance, in tenths of a light-year: 0.1 to 120 ly.
const SWEEP_TENTHS := 1200
## How far either side of the largest demand the edge is tried.
const EDGE := 1e-6

var _bad := 0
var _checked := 0


func _ready() -> void:
	_demands()
	_raids()
	_sweep()
	print("governance rules: %d checked, %d wrong" % [_checked, _bad])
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


## The most that can be demanded, and the standing that follows from it.
func _demands() -> void:
	# In time to defend: 0.075 protection + 0.01 legitimacy + 0.03 * exp(-0.01 * age) punishment.
	_demand(0.5, 0.1145, "province")
	_demand(1.7, 0.1138, "province")
	# Too late to defend: legitimacy and punishment only.
	_demand(5.0, 0.0370, "tributary")
	_demand(20.0, 0.0300, "tributary")
	_demand(60.0, 0.0190, "vassal")
	# Not worth a force: 20 rounds of 0.0140 is 0.28, three jumps to 100 ly cost 0.6. Legitimacy alone is left.
	_demand(100.0, 0.0100, "ally")


func _demand(ly: float, most: float, standing: String) -> void:
	_near("max_demand(%.1f)" % ly, GovernanceRules.max_demand(ly), most, HAND)
	var got := GovernanceRules.standing(ly)
	_is("standing(%.1f): got %s, want %s" % [ly, got, standing], got == standing)


## What the sponsor does about a raid that took a fifth of the output.
func _raids() -> void:
	_raid(1.7, "defend")
	_raid(5.0, "punish")
	_raid(20.0, "punish")
	_raid(60.0, "ignore")


func _raid(ly: float, want: String) -> void:
	var got := GovernanceRules.raid_answer(0.20, ly)
	_is("raid_answer(0.20, %.1f): got %s, want %s" % [ly, got, want], got == want)


## Over every distance: the largest demand never rises, and it is the edge between staying and leaving.
func _sweep() -> void:
	var nearer := INF
	for tenths in range(1, SWEEP_TENTHS + 1):
		var ly := tenths / 10.0
		var most := GovernanceRules.max_demand(ly)
		_is("max_demand does not rise at %.1f ly" % ly, most <= nearer)
		_is("stays just under max_demand at %.1f ly" % ly, GovernanceRules.stays(most - EDGE, ly))
		_is("leaves just over max_demand at %.1f ly" % ly, not GovernanceRules.stays(most + EDGE, ly))
		nearer = most
