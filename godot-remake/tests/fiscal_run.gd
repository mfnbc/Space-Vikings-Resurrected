extends Node
## Plays scripts/rules/fiscal_rules.gd over the same 200 provinces through three worlds -- collection that
## gets dearer slowly, that jumps once at round 20, and that never changes -- to see what emerges: how fast a
## realm lands its garrison when the tax stops reaching it. It is NOT a check: it holds no answers, asserts
## nothing, prints one table per kappa and quits. Run it to look at the numbers while tuning them.
##
##   godot --headless --path . res://tests/fiscal_run.tscn

const FiscalRules = preload("res://scripts/rules/fiscal_rules.gd")

## The provinces every world is played over, and how many rounds a world runs.
const PROVINCES := 200
const ROUNDS := 40
## Print one line every STEP rounds, round 0 included.
const STEP := 5

## The base collection cost of each world: gradual rises from START to END over the run, sudden holds START
## until SUDDEN_AT and then jumps to SUDDEN_BASE, stable never moves off START.
const START := 0.05
const END := 0.60
const SUDDEN_AT := 20
const SUDDEN_BASE := 0.60

## The arm heavinesses played: the plainest soldier, then one three times as dear to keep.
const KAPPAS := [1.0, 3.0]


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var provinces: Array = []
	for i in range(PROVINCES):
		provinces.append(FiscalRules.new_province(rng))

	for kappa in KAPPAS:
		print("kappa %.0f" % kappa)
		print("%-6s %-8s %-7s %-7s" % ["round", "gradual", "sudden", "stable"])
		for round in range(0, ROUNDS + 1, STEP):
			print("%-6d %-8s %-7s %-7s" % [
				round, _percent(provinces, _gradual_base(round), kappa),
				_percent(provinces, _sudden_base(round), kappa),
				_percent(provinces, START, kappa),
			])
	print("done")
	get_tree().quit()


## The base collection cost of the gradual world at `round`.
func _gradual_base(round: int) -> float:
	return START + (END - START) * round / float(ROUNDS)


## The base collection cost of the sudden world at `round`.
func _sudden_base(round: int) -> float:
	return SUDDEN_BASE if round >= SUDDEN_AT else START


## The share of the garrisons paid in land, as a percent to one decimal.
func _percent(provinces: Array, base: float, kappa: float) -> String:
	return "%.1f" % (FiscalRules.land_share(provinces, {"base": base, "kappa": kappa}) * 100.0)
