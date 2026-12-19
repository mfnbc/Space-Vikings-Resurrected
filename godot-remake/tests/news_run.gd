extends Node
## Plays scripts/rules/news_rules.gd over a spread of distances to see what emerges: how far behind the news
## falls as the jumps get longer, what carrying it costs, and where a response stops paying. It is NOT a check:
## it holds no answers, asserts nothing, prints one table and quits. Run it to look at the numbers while tuning
## them.
##
##   godot --headless --fixed-fps 60 --path . res://tests/news_run.tscn

const NewsRules = preload("res://scripts/rules/news_rules.gd")

## The distances played: a neighbouring system, a mid-range one, and the far end of the chart.
const DISTANCES := [0.5, 1.7, 5.0, 20.0, 60.0]


func _ready() -> void:
	print("%-4s %-9s %-8s %-7s %-8s %-9s %-9s" % [
		"ly", "courier d", "radio y", "energy", "drift %", "worth .02", "worth .10",
	])
	for distance in DISTANCES:
		var ly: float = distance
		print("%-4.1f %-9.2f %-8.3f %-7.1f %-8.2f %-9s %-9s" % [
			ly,
			NewsRules.courier_days(ly),
			NewsRules.radio_days(ly) / NewsRules.LIGHT_DAYS_PER_LY,
			NewsRules.courier_energy(ly),
			100.0 * NewsRules.drift_chance(NewsRules.act_age_days(ly)),
			"yes" if NewsRules.response_worth(0.02, ly) else "no",
			"yes" if NewsRules.response_worth(0.1, ly) else "no",
		])
	print("done")
	get_tree().quit()
