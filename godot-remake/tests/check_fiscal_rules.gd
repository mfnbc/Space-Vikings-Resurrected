extends Node
## Holds scripts/rules/fiscal_rules.gd: what it costs to pay a soldier in coin out of the province's tax and
## what it costs to pay him in land, which is cheaper where, how the garrison splits between the two, and how
## the share paid in land moves as collection gets dearer. The figures are worked by hand from the constants;
## what is held here is that a round number comes out as its formula says, that coin wins on an easy province
## at base 0.0 and land wins once collection is dear, that distance makes land dearer and illiquidity dearer
## still for coin, that the split always adds up to the garrison, and that over two hundred provinces the land
## share only ever rises with the base cost.
##
##   godot --headless --path godot-remake res://tests/check_fiscal_rules.tscn

const FiscalRules = preload("res://scripts/rules/fiscal_rules.gd")

var _bad := 0
var _checked := 0


func _ready() -> void:
	_costs()
	_split()
	_share()
	print("fiscal rules: %d checked, %d wrong" % [_checked, _bad])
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


## A province at the given distance and liquidity.
func _province(distance: float, liquidity: float) -> Dictionary:
	return {"distance": distance, "liquidity": liquidity}


## A world at the given base collection cost and arm heaviness.
func _world(base: float, kappa: float = 1.0) -> Dictionary:
	return {"base": base, "kappa": kappa}


func _costs() -> void:
	var easy := _province(0.0, 1.0)

	# Land at distance 0 and liquidity 1: (0.1 / 0.3 + 0.02 * 40.0) * 0.002 = 0.0022666667.
	_near("land cost on an easy province", FiscalRules.land_cost(easy, _world(0.0)), 0.0022666667, 1e-9)
	# Coin there: 0.002 / (1 - 0.0), so the plain support; land is dearer, so coin is the cheaper pay.
	_near("coin cost on an easy province", FiscalRules.coin_cost(easy, _world(0.0)), 0.002, 1e-9)
	_is("coin is the cheaper pay at base 0.0", not FiscalRules.prefers_land(easy, _world(0.0)))

	# Collection cost: base 0.5 with nothing else to lose = 0.5; base 0.0 on an easy province = 0.0.
	_near("collection at base 0.5", FiscalRules.collection_cost(easy, _world(0.5)), 0.5, 1e-9)
	_near("collection on an easy province at base 0.0", FiscalRules.collection_cost(easy, _world(0.0)), 0.0, 1e-9)
	_near("coin cost at base 0.5", FiscalRules.coin_cost(easy, _world(0.5)), 0.004, 1e-9)
	_is("land is the cheaper pay at base 0.5", FiscalRules.prefers_land(easy, _world(0.5)))

	# Distance makes land dearer; liquidity makes coin dearer.
	_is("land cost rises with distance", FiscalRules.land_cost(_province(1.0, 1.0), _world(0.0)) >
		FiscalRules.land_cost(easy, _world(0.0)))
	_is("coin cost falls as liquidity rises", FiscalRules.coin_cost(_province(0.0, 0.0), _world(0.0)) >
		FiscalRules.coin_cost(easy, _world(0.0)))


func _split() -> void:
	var split := FiscalRules.garrison_split(_province(0.5, 0.5), _world(0.2))
	_is("the split adds up to the garrison", int(split.coin) + int(split.land) == FiscalRules.GARRISON)

	# A heavy arm at no collection cost: the tax cannot pay for all of it, so some is landed.
	var heavy := FiscalRules.garrison_split(_province(0.0, 1.0), _world(0.0, 3.0))
	_is("a heavy arm leaves coin short of the garrison", int(heavy.coin) < FiscalRules.GARRISON)
	_near("the rest of a heavy arm is landed", float(int(heavy.land)), float(FiscalRules.GARRISON - int(heavy.coin)))


## Two hundred provinces from an rng seeded with 1, one new_province call each: the land share only rises as
## collection gets dearer, and it starts under half and ends over nine tenths.
func _share() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var provinces: Array = []
	for i in range(200):
		provinces.append(FiscalRules.new_province(rng))

	var last := -1.0
	for base in [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]:
		var share := FiscalRules.land_share(provinces, _world(base))
		print("  base %.1f: land share %.4f" % [base, share])
		_is("the land share never falls as base rises to %.1f" % base, share >= last)
		last = share
	_near("the land share at base 0.0 is under half", FiscalRules.land_share(provinces, _world(0.0)), 0.49, 0.5)
	_is("the land share at base 0.0 is below 0.5", FiscalRules.land_share(provinces, _world(0.0)) < 0.5)
	_is("the land share at base 0.9 is above 0.9", FiscalRules.land_share(provinces, _world(0.9)) > 0.9)
