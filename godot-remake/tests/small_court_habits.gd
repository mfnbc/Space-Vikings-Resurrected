extends Node
## Is there a simple habit that beats the evolved styles of small_court.gd, a hole a player would find? Habits a person may
## fall into play the seat of one of them, and an evolved style plays it for comparison. Then: whom the best paid key
## backs when another seat challenges.
## It is NOT a check: it asserts nothing, prints its tables and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/small_court_habits.tscn

const Bots = preload("res://scripts/core/small_court_bots.gd")
const Court = preload("res://scripts/core/small_court.gd")

const LANDS: Array[float] = [0.0, 0.5, 1.0]
const GAMES := 1000
## As evolve_measures.gd has them.
const PAID := 0.05
const AHEAD := 0.01


## One way to play a person's seat. As ruler he pays the strongest seat `give` and keeps his word; he challenges when his
## chance alone is above `least`; and he backs whoever offers him more, as an evolved seat that discounts nothing would.
class Habit:
	extends RefCounted
	var seat: int
	var give: float
	var least: float
	var offer: float

	func _init(of_seat: int, given: float, from: float, offered: float) -> void:
		seat = of_seat
		give = given
		least = from
		offer = offered

	func shares(court: Court) -> PackedFloat64Array:
		return Bots.shares([give, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0], court)

	func promise(court: Court) -> float:
		return offer if Court.chance(court.force, seat, court.ruler, [0, 0, 0, 0]) > least else -1.0

	func side(court: Court, who: int, promised: float) -> int:
		var on := court.force[who] + court.force[seat]
		return Bots.side([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], court.split[seat], promised * court.trust[who] * on / (on + court.force[court.ruler]))


## By name: given to one key, least chance to challenge at, and promised to each backer. The evolved style has none.
const HABITS := {
	"evolved style": [],
	"never challenge, give 5%": [0.05, 1.0, 0.0],
	"pay one key 40%, always challenge": [0.4, 0.0, 0.25],
	"challenge above 50% alone, give 15%": [0.15, 0.5, 0.25],
	# found while playing: an unpaid seat backs a challenger for any promise at all
	"always challenge promising 1%, give 15%": [0.15, 0.0, 0.01],
	"the same, give 30%": [0.3, 0.0, 0.01],
}

var _land := 0.0
var _habit := []
var _run := 0
var _runs := []
var _games: Array[Dictionary] = []


func _ready() -> void:
	for land in LANDS:
		_land = land
		var bred := Bots.evolved(land)
		print("\nLAND %.1f: money of his seat over the mean of the others' (standard error), won, ruled; the ratio against each run" % land)
		for named: String in HABITS:
			_habit = HABITS[named]
			_runs = bred
			_play()
			var line := "  %-40s %s |" % [named, _told()]
			var watched := _games.duplicate()
			for run in bred.size():
				_games.assign(watched.filter(func(game: Dictionary) -> bool: return game.run == run))
				line += " %.2f" % (_mean("his") / _mean("theirs"))
			print(line)
			if _habit.is_empty():
				_games = watched
				_tell_keys()
	print("done")
	get_tree().quit()


func _play() -> void:
	_games.clear()
	_games.resize(GAMES)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_play_one, GAMES, -1, true))


func _mean(what: String) -> float:
	return _games.reduce(func(sum: float, game: Dictionary) -> float: return sum + game[what], 0.0) / _games.size()


func _told() -> String:
	var his := _mean("his")
	var theirs := _mean("theirs")
	var ratio := his / theirs
	var squares := 0.0
	for game in _games:
		squares += (game.his - ratio * game.theirs) ** 2
	return "%.2f (%.2f) %3.0f%% %3.0f%%" % [ratio, sqrt(squares) / _games.size() / theirs, 100.0 * _mean("won"), 100.0 * _mean("ruled")]


func _play_one(index: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([index, _land])
	var run := index % _runs.size()
	var styles := Bots.table([_runs[run]], dice)
	var you := index % Court.SEATS
	var person: Habit = null if _habit.is_empty() else Habit.new(you, _habit[0], _habit[1], _habit[2])
	var court := Court.new(dice.randi(), _land)
	# for the best paid, other paid and unpaid key: how often he backed nobody, the challenger and (last) the ruler
	var game := {"run": run, "ruled": 0.0, "keys": [[0, 0, 0], [0, 0, 0], [0, 0, 0]]}
	for turn in Court.ROUNDS:
		var ruler := court.ruler
		game.ruled += float(ruler == you) / Court.ROUNDS
		Bots.play_round(court, styles, Court.NOBODY if person == null else you, person)
		if court.challenger != Court.NOBODY:
			for seat in Court.SEATS:
				if seat != ruler and seat != court.challenger:
					game.keys[_place(court.split, seat, ruler)][court.backing[seat]] += 1
	game.his = court.kept[you]
	game.theirs = (court.kept[0] + court.kept[1] + court.kept[2] + court.kept[3] - court.kept[you]) / 3.0
	game.won = float(court.kept[you] >= Array(court.kept).max())
	_games[index] = game


## 0 the best paid key, 1 another who is paid, 2 one who is not.
func _place(shares: PackedFloat64Array, seat: int, ruler: int) -> int:
	if shares[seat] < PAID:
		return 2
	for other in Court.SEATS:
		if other != seat and other != ruler and shares[other] > shares[seat] - AHEAD:
			return 1
	return 0


func _tell_keys() -> void:
	for place in 3:
		var sums := [0, 0, 0]
		for game in _games:
			for i in 3:
				sums[i] += game.keys[place][i]
		var all := maxf(sums[0] + sums[1] + sums[2], 1.0)
		print("    when another challenges, the %s backs the ruler %.0f%%, the challenger %.0f%%, nobody %.0f%% (of %d)" % [
			["best paid key", "other paid key", "unpaid seat"][place], 100.0 * sums[2] / all, 100.0 * sums[1] / all, 100.0 * sums[0] / all, all])
