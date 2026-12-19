extends Node
## Holds scripts/rules/news_rules.gd: how old news is when it crosses a jump, what carrying it costs, and when a
## response is worth sending at all. The figures are worked by hand from the constants (a jump of D light-years
## takes D + 0.3 days and costs D energy; light lags 365.25 days per light-year); what is held here is that each
## clock comes out as its formula says, that a courier always beats a radio between stars, that drift grows with
## the age of the news, and that a response pays only once the loss beats the three jumps it takes.
##
##   godot --headless --path godot-remake res://tests/check_news_rules.tscn

const NewsRules = preload("res://scripts/rules/news_rules.gd")

var _bad := 0
var _checked := 0


func _ready() -> void:
	_courier()
	_drift()
	_response()
	print("news rules: %d checked, %d wrong" % [_checked, _bad])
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


## The courier's clock and its price, and the radio's.
func _courier() -> void:
	# Within one system there is no journey to make.
	_near("courier_days(0.0)", NewsRules.courier_days(0.0), 0.0, 1e-9)
	_near("courier_days(-3.0)", NewsRules.courier_days(-3.0), 0.0, 1e-9)
	# The jump's own time: its length plus the fixed 0.3 days.
	_near("courier_days(0.5)", NewsRules.courier_days(0.5), 0.8, 1e-9)
	_near("courier_days(1.7)", NewsRules.courier_days(1.7), 2.0, 1e-9)
	_near("courier_days(5.0)", NewsRules.courier_days(5.0), 5.3, 1e-9)
	_near("courier_days(20.0)", NewsRules.courier_days(20.0), 20.3, 1e-9)

	# A jump of D light-years costs D energy; nothing is carried for free.
	_near("courier_energy(20.0)", NewsRules.courier_energy(20.0), 20.0, 1e-9)
	_near("courier_energy(0.0)", NewsRules.courier_energy(0.0), 0.0, 1e-9)

	# Light: 20 light-years at 365.25 days a light-year.
	_near("radio_days(20.0)", NewsRules.radio_days(20.0), 7305.0, 1e-9)
	_near("radio_days(0.0)", NewsRules.radio_days(0.0), 0.0, 1e-9)

	# Between stars nothing is faster than a ship: the courier lands long before the signal is sent.
	for ly in [0.5, 5.0, 60.0]:
		_is("the courier beats the radio at %.1f ly" % ly, NewsRules.courier_days(ly) < NewsRules.radio_days(ly))


## How old the news is by the time a force acts on it, and how much of it has drifted away.
func _drift() -> void:
	# The report out and the force back: 2 * (1.7 + 0.3) = 4.0 days.
	_near("act_age_days(1.7)", NewsRules.act_age_days(1.7), 4.0, 1e-9)
	_near("act_age_days(0.0)", NewsRules.act_age_days(0.0), 0.0, 1e-9)

	# Drift as an exponential: 1 - exp(-0.01 * 5.3) = 0.0516 and 1 - exp(-0.01 * 60.0) = 0.4512.
	_near("drift_chance(0.0)", NewsRules.drift_chance(0.0), 0.0, 0.001)
	_near("drift_chance(5.3)", NewsRules.drift_chance(5.3), 0.0516, 0.001)
	_near("drift_chance(60.0)", NewsRules.drift_chance(60.0), 0.4512, 0.001)


## Whether a response pays: the loss against the three jumps it takes.
func _response() -> void:
	# Three jumps to 1.7 ly cost 3 * 1.7 * 0.002 = 0.0102, so a loss of 0.02 beats them.
	_is("a raid worth answering at 1.7 ly", NewsRules.response_worth(0.02, 1.7))
	# Three jumps to 5.0 ly cost 3 * 5.0 * 0.002 = 0.03, more than the loss.
	_is("a raid not worth answering at 5.0 ly", not NewsRules.response_worth(0.02, 5.0))
	# Nothing to carry within one system: any loss is worth answering.
	_is("any loss is worth answering in-system", NewsRules.response_worth(0.02, 0.0))
	# Three jumps to 20 ly cost 3 * 20 * 0.002 = 0.12: 0.2 beats them, 0.1 does not.
	_is("a big loss is worth answering at 20 ly", NewsRules.response_worth(0.2, 20.0))
	_is("a small loss is not worth answering at 20 ly", not NewsRules.response_worth(0.1, 20.0))
