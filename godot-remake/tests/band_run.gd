extends Node
## Plays scripts/rules/band_rules.gd to see what emerges: how many raider bands settle and what they earn as a region
## fills with them, and how the turning point moves with two of the guesses. It is NOT a check: it holds no
## answers, asserts nothing, prints two tables and quits. Run it to look at the numbers while tuning them.
##
##   godot --headless --fixed-fps 60 --path . res://tests/band_run.tscn

const BandRules = preload("res://scripts/rules/band_rules.gd")

## Too far for the sponsor's help to be in time.
const LY := 5.0
const BANDS: Array[float] = [0.05, 0.1, 0.3, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]
const RECOVERIES: Array[float] = [0.02, 0.05, 0.10, 0.20]
const LOOTS_KEPT: Array[float] = [0.3, 0.5, 0.8]


func _ready() -> void:
	_regions()
	print("")
	_sensitivity()
	print("done")
	get_tree().quit()


## With every province guarded there is no unguarded one to show, nor a pressure to price a fee by: "-".
func _regions() -> void:
	print("a region at %.1f ly from the sponsor" % LY)
	print("%-15s %-9s %-9s %-10s %-17s %-11s" % [
		"bands/province", "settled", "roaming", "pressure", "unguarded output", "band earns"
	])
	for bands in BANDS:
		var settled := BandRules.settled_share(bands, LY)
		var row := "%-15.2f %-9.4f %-9.4f " % [bands, settled, bands - settled]
		if settled >= 1.0:
			print(row + "%-10s %-17s %-11s" % ["-", "-", "-"])
			continue
		var pressure := BandRules.roaming_pressure(bands, settled)
		print(row + "%-10.4f %-17.4f %-11.4f" % [
			pressure,
			BandRules.output_under(pressure),
			# Nobody settles unless both trades earn the same, so the raid income is what every band earns.
			BandRules.raid_income(pressure, LY),
		])


func _sensitivity() -> void:
	print("pressure above which a band settles, at %.1f ly" % LY)
	var heading := "%-10s" % "recovery"
	for loot_kept in LOOTS_KEPT:
		heading += " %-9s" % ("kept %.1f" % loot_kept)
	print(heading)
	for recovery in RECOVERIES:
		var row := "%-10.2f" % recovery
		for loot_kept in LOOTS_KEPT:
			var point := BandRules.settling_pressure(LY, recovery, loot_kept)
			row += " %-9s" % ("never" if point <= 0.0 else "%.4f" % point)
		print(row)
