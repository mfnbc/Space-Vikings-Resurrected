extends Node
## Plays scripts/rules/governance_rules.gd to see what emerges: what a sponsor can ask at each distance, and what
## a realm of provinces yields under flat and graded demands. It is NOT a check: it holds no answers, asserts
## nothing, prints two tables and quits. Run it to look at the numbers while tuning them.
##
##   godot --headless --fixed-fps 60 --path . res://tests/governance_run.tscn

const NewsRules = preload("res://scripts/rules/news_rules.gd")
const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")

const DISTANCES := [0.5, 1.7, 5.0, 20.0, 60.0, 100.0]
## The raid whose answer is shown, as a share of a round's output.
const LOSS := 0.20
## The realm: provinces evenly spaced from the nearest to the farthest, both included.
const PROVINCES := 200
const NEAREST_LY := 0.3
const FARTHEST_LY := 80.0
const FLAT_DEMANDS := [0.10, 0.03, 0.015]


func _ready() -> void:
	_distances()
	print("")
	_policies()
	print("done")
	get_tree().quit()


func _distances() -> void:
	print("%-6s %-12s %-10s %-8s %-11s %-9s" % ["ly", "round trip d", "order fits", "raid .20", "max demand", "standing"])
	for distance in DISTANCES:
		var ly: float = distance
		print("%-6.1f %-12.1f %-10.3f %-8s %-11.4f %-9s" % [
			ly,
			NewsRules.act_age_days(ly),
			GovernanceRules.order_fits_chance(ly),
			GovernanceRules.raid_answer(LOSS, ly),
			GovernanceRules.max_demand(ly),
			GovernanceRules.standing(ly),
		])


## Revenue is in rounds of one province's output, summed over the provinces that stay.
func _policies() -> void:
	print("%-11s %-7s %-13s" % ["policy", "stay %", "revenue/round"])
	for demand in FLAT_DEMANDS:
		var flat: float = demand
		_policy("flat %.3f" % flat, func(_ly: float) -> float: return flat)
	_policy("graded", GovernanceRules.max_demand)


func _policy(title: String, demand_at: Callable) -> void:
	var staying := 0
	var revenue := 0.0
	for i in PROVINCES:
		var ly := lerpf(NEAREST_LY, FARTHEST_LY, i / float(PROVINCES - 1))
		var demand: float = demand_at.call(ly)
		if GovernanceRules.stays(demand, ly):
			staying += 1
			revenue += demand
	print("%-11s %-7.1f %-13.3f" % [title, 100.0 * staying / PROVINCES, revenue])
