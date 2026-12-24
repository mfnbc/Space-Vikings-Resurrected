extends Node
## Holds scripts/core/small_court.gd and its bots: rounds worked by hand, and what must be true of every history.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_small_court.tscn

const Bots = preload("res://scripts/core/small_court_bots.gd")
const Court = preload("res://scripts/core/small_court.gd")

const SEEDS := 100
const ROLLS := 4000

var _bad := 0
var _checked := 0


func _ready() -> void:
	_payments()
	_promises()
	_clashes()
	_choices()
	_histories()
	print("small court: %d checked, %d wrong" % [_checked, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func _near(what: String, got: float, want: float, tolerance: float = 1e-9) -> void:
	_checked += 1
	if absf(got - want) > tolerance:
		_bad += 1
		print("WRONG %s: got %.9f, want %.9f" % [what, got, want])


func _is(what: String, ok: bool) -> void:
	_checked += 1
	if not ok:
		_bad += 1
		print("WRONG ", what)


func _all_near(what: String, got: PackedFloat64Array, want: Array) -> void:
	for seat in want.size():
		_near("%s, seat %d" % [what, seat], got[seat], want[seat])


## Seat 0 rules.
func _court(land: float, from_seed: int = 1) -> Court:
	var court := Court.new(from_seed, land)
	court.ruler = 0
	return court


func _payments() -> void:
	_near("one has all", Court.spread([1.0, 0.0, 0.0, 0.0]), 0.0)
	_near("all alike", Court.spread([0.25, 0.25, 0.25, 0.25]), 1.0)
	_near("half and half", Court.spread([0.5, 0.5, 0.0, 0.0]), 2.0 / 3.0)
	var court := _court(0.5)
	court.pay([0.6, 0.4, 0.0, 0.0])
	_near("the first revenue is whole", court.revenue, 1.0)
	_all_near("force after a round", court.force, [0.225, 0.325, 0.225, 0.225])
	court.pay([0.6, 0.4, 0.0, 0.0])
	# squares 0.36 + 0.16 = 0.52, spread 0.64, revenue 0.5 + 0.32
	_near("the second is what the split left", court.revenue, 0.82)
	_all_near("money", court.kept, [0.6 + 0.492, 0.4 + 0.328, 0.0, 0.0])
	for i in 8:
		court.pay([0.6, 0.4, 0.0, 0.0])
	# a quarter, less a tenth of itself ten times: 0.25 * 0.9^10
	_near("a shut-out seat's force", court.force[2], 0.0871696100, 1e-9)
	_near("and the ruler's, whatever he keeps", court.force[0], 0.0871696100, 1e-9)
	_near("all the rest is his one key's", court.force[1], 1.0 - 3.0 * 0.0871696100, 1e-9)
	court = _court(0.0)
	court.force = [0.4, 0.3, 0.2, 0.1]
	court.pay([0.5, 0.3, 0.2, 0.0])
	# a tenth of all is lost: 0.36, 0.27, 0.18, 0.09; the 0.1 is split 3 to 2
	_all_near("two paid", court.force, [0.36, 0.33, 0.22, 0.09])
	court.force = [0.4, 0.3, 0.2, 0.1]
	court.pay([1.0, 0.0, 0.0, 0.0])
	_all_near("nobody paid, so alike", court.force, [0.36, 0.27 + 0.1 / 3.0, 0.18 + 0.1 / 3.0, 0.09 + 0.1 / 3.0])
	_all_near("he scores all he keeps", court.kept, [1.5, 0.3, 0.2, 0.0])
	court = _court(1.0)
	court.pay([1.0, 0.0, 0.0, 0.0])
	court.pay([0.7, 0.3, 0.0, 0.0])
	_near("land nobody was paid to tend gives nothing", court.revenue, 0.0)
	court.pay([1.0, 0.0, 0.0, 0.0])
	_near("and recovers", court.revenue, 0.56)


func _promises() -> void:
	var court := _court(0.0)
	court.owed = [0.0, 0.2, 0.1, 0.0]
	court.pay([0.7, 0.2, 0.1, 0.0])
	_is("a promise kept", court.word == 1 and court.trust[0] == 1.0)
	court.owed = [0.0, 0.2, 0.1, 0.0]
	court.pay([0.7, 0.3, 0.0, 0.0])
	_is("broken to one of two", court.word == -1 and court.trust[0] == 0.5)
	court.pay([1.0, 0.0, 0.0, 0.0])
	_is("due once", court.word == 0 and court.trust[0] == 0.5)
	court.owed = [0.0, 0.2, 0.0, 0.0]
	court.pay([0.8, 0.2, 0.0, 0.0])
	_near("trust comes back by half", court.trust[0], 0.75)


func _clashes() -> void:
	var wins := 0
	for i in ROLLS:
		var court := _court(0.0, i)
		court.force = [0.4, 0.3, 0.2, 0.1]
		var sides: PackedInt32Array = [0, 0, 1, -1]
		if i == 0:
			_near("the chance", Court.chance(court.force, 1, 0, sides), 0.5)
			_near("the chance with nobody", Court.chance(court.force, 1, 0, [0, 0, 0, 0]), 3.0 / 7.0)
		var won := court.clash(1, 0.15, sides)
		wins += int(won)
		if won:
			# 0.1 and 0.025 taken, split 3 to 2
			_all_near("force when he wins", court.force, [0.3, 0.375, 0.25, 0.075])
			_all_near("what he owes", court.owed, [0.0, 0.0, 0.15, 0.0])
		else:
			# 0.075 and 0.05 taken, split 4 to 1
			_all_near("force when he loses", court.force, [0.5, 0.225, 0.15, 0.125])
			_all_near("he owes nothing", court.owed, [0.0, 0.0, 0.0, 0.0])
		_is("who rules", court.ruler == (1 if won else 0))
	_near("the chance told is the chance rolled", float(wins) / ROLLS, 0.5, 4.0 * 0.5 / sqrt(ROLLS))


func _style(give: float, even: float, strong: float, honest: float = 0.0, turn: float = 0.0) -> PackedFloat64Array:
	return [give, even, strong, 0.5, 0.5, honest, turn]


func _choices() -> void:
	var court := _court(0.0)
	court.force = [0.4, 0.1, 0.3, 0.2]
	_all_near("all to the strongest", Bots.shares(_style(0.5, 0.0, 1.0), court), [0.5, 0.0, 0.5, 0.0])
	_all_near("all to the weakest", Bots.shares(_style(0.5, 0.0, 0.0), court), [0.5, 0.5, 0.0, 0.0])
	_all_near("alike", Bots.shares(_style(0.6, 1.0, 0.0), court), [0.4, 0.2, 0.2, 0.2])
	# of three alike each comes first in some court, whatever his seat
	var firsts := {}
	for from_seed in Court.SEATS:
		var alike := _court(0.0, from_seed)
		alike.force = [0.4, 0.2, 0.2, 0.2]
		firsts[Bots.shares(_style(0.5, 0.0, 1.0), alike).find(0.5, 1)] = true
	_is("no seat is favoured", firsts.size() == 3)
	_all_near("each half the one before", Bots.shares(_style(0.7, 0.5, 1.0), court), [0.3, 0.1, 0.4, 0.2])
	court.owed = [0.0, 0.2, 0.0, 0.0]
	_all_near("an honest man pays what he owes", Bots.shares(_style(0.5, 0.0, 1.0, 1.0), court), [0.8, 0.2, 0.0, 0.0])
	_all_near("a liar does not", Bots.shares(_style(0.5, 0.0, 1.0), court), [0.5, 0.0, 0.5, 0.0])
	_is("he turns for more", Bots.side(_style(0.5, 0.0, 0.0), 0.1, 0.14) == 1)
	_is("stays out when it is not enough more", Bots.side(_style(0.5, 0.0, 0.0, 0.0, 0.5), 0.1, 0.14) == 0)
	_is("defends his payer against less", Bots.side(_style(0.5, 0.0, 0.0), 0.1, 0.07) == -1)
	_is("and nobody for nothing", Bots.side(_style(0.5, 0.0, 0.0), 0.0, 0.0) == 0)
	# a round by hand: the ruler keeps 0.9 and pays the strongest 0.1, so force is 0.36, 0.09, 0.37, 0.18. Seat 3 alone is
	# bold: he hopes for both and promises half each. To seat 1 that is worth 0.5 * 0.27 / 0.63 = 0.214, he turns; to seat 2
	# 0.5 * 0.55 / 0.91 = 0.302 against 0.1, but less than that once discounted by 0.9, so he stays out
	court = _court(0.0)
	court.force = [0.4, 0.1, 0.3, 0.2]
	var styles: Array[PackedFloat64Array] = [_style(0.1, 0.0, 1.0), _style(0.0, 0.0, 1.0), _style(0.0, 0.0, 1.0), _style(0.0, 0.0, 1.0)]
	styles[1][Bots.NERVE] = 1.0
	styles[2][Bots.NERVE] = 1.0
	styles[2][Bots.TURN] = 0.9
	styles[3][Bots.NERVE] = 0.4
	styles[3][Bots.PROMISE] = 1.0
	Bots.play_round(court, styles)
	_is("only the bold one challenges", court.challenger == 3)
	if court.ruler == 3:
		_all_near("the round, won", court.force, [0.27, 0.12, 0.37, 0.24])
		_all_near("one is owed", court.owed, [0.0, 0.5, 0.0, 0.0])
	else:
		_all_near("the round, lost", court.force, [0.4275, 0.0675, 0.37, 0.135])


func _histories() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	for i in SEEDS:
		var styles: Array[PackedFloat64Array] = []
		for seat in Court.SEATS:
			styles.append(Bots.random_style(dice))
		var court := Court.new(i, i % 3 * 0.5)
		var again := Court.new(i, i % 3 * 0.5)
		var money := 0.0
		for turn in Court.ROUNDS:
			Bots.play_round(court, styles)
			Bots.play_round(again, styles)
			money += court.revenue
			_near("force is whole", _sum(court.force), 1.0)
			_near("the split is whole", _sum(court.split), 1.0)
			_near("money paid is the revenue", _sum(court.kept), money, 1e-7)
			_is("nobody is below nothing", court.force[0] >= 0.0 and court.force[1] >= 0.0 and court.force[2] >= 0.0 and court.force[3] >= 0.0)
			_is("the same seed plays the same", court.kept == again.kept and court.force == again.force and court.ruler == again.ruler)


func _sum(values: PackedFloat64Array) -> float:
	return values[0] + values[1] + values[2] + values[3]
