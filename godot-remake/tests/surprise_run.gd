extends Node
## Plays scripts/rules/surprise_rules.gd over the target table at two drives -- the ship's own and one ten times
## harder, the same for raider and defender alike -- to see what emerges: which places a raid can be got into and
## how wide the window is at each. It is NOT a check: it holds no answers, asserts nothing, prints one table per
## drive and quits. Run it to look at the numbers while tuning them.
##
##   godot --headless --fixed-fps 60 --path . res://tests/surprise_run.tscn

const SurpriseRules = preload("res://scripts/rules/surprise_rules.gd")
const NavigatorRules = preload("res://scripts/rules/navigator_rules.gd")

## The drives played: the ship's own (a negative accel_g asks for it), then one ten times harder.
const DRIVES := [-1.0, 1.0]


func _ready() -> void:
	for accel_g in DRIVES:
		var g: float = NavigatorRules.accel() if accel_g < 0.0 else accel_g
		print("drive %.2f g" % g)
		print("%-8s %-9s %-12s %-12s %-10s %-8s" % [
			"target", "kind", "response h", "on target h", "window h", "raidable",
		])
		for key in SurpriseRules.TARGETS.keys():
			var target: Dictionary = SurpriseRules.TARGETS[key]
			print("%-8s %-9s %-12.1f %-12.1f %-10.1f %-8s" % [
				key, target.kind.substr(0, 6),
				SurpriseRules.response_hours(target, accel_g),
				SurpriseRules.on_target_hours(target, accel_g),
				SurpriseRules.window_hours(target, accel_g),
				"yes" if SurpriseRules.raidable(target, accel_g) else "no",
			])
	print("done")
	get_tree().quit()
