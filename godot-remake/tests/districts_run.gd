extends Node
## Is a planet the same opened as folded (scripts/core/districts.gd), and what do its districts change? The same lives, a seed a life, are led
## three times: with the planet folded, with it opened and read each season but judged as one, and as the game does, where the
## governor weighs a guard by the ruler's own district.
## It is NOT a check: it asserts nothing, prints its tables and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/districts_run.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Court = preload("res://scripts/core/small_court.gd")
const Habits = preload("res://tests/life_habits.gd")
const Life = preload("res://scripts/core/life.gd")
const Old = preload("res://tests/evolve_measures.gd")
const Run = preload("res://tests/evolve_run.gd")

const LIVES := 4000
const WAYS: Array[String] = ["folded", "judged as one", "opened"]
const HABITS: Array[String] = ["as the evolved do, serve", "ask at once, serve", "a name, ask, serve", "a name, ask, challenge above 60%"]
const FACTS: Array[String] = ["seasons on land", "first stay", "his planet makes", "raids tried", "raids won", "crew lost", "sent away", "dead",
	"money"]

var _habit := ""
var _lives: Array[Array] = []


class Folded:
	extends Life

	func _harm() -> float:
		return 1.0


## Reads the districts as a person at the terminal does, and goes by none of it.
class Blind:
	extends Folded
	var read := 0.0

	func _harm() -> float:
		for one in districts(game.season).lost:
			read += one
		return super()


func _ready() -> void:
	for named in HABITS:
		_habit = named
		_lives.clear()
		_lives.resize(LIVES)
		Run.parallel(_lead_all, LIVES)
		_tell()
	print("done")
	get_tree().quit()


func _lead_all(index: int) -> void:
	_lives[index] = WAYS.map(func(way: String) -> Dictionary: return _lead(index, way))


func _lead(index: int, way: String) -> Dictionary:
	var starts: int = hash([index, "starts"]) % (Career.SEASONS - Career.LIFE + 1)
	var life: Life = {"folded": Folded, "judged as one": Blind, "opened": Life}[way].new(index, starts)
	var dials: Array = Habits.HABITS[_habit]
	var habit: Object = Habits.Twin.new(life, life.pool[index % life.pool.size()]) if dials == ["twin"] else Habits.Habit.new(dials)
	var told := {"way": way, "seat": -1, "ruler": -1, "want": _row(), "all": 0.0, "whole": 0.0, "harm": _row(), "ruled": _row(), "raids": []}
	for fact in FACTS:
		told[fact] = 0.0
	var stays := 0
	while not life.over():
		var since := life.game.history.size()
		var before := life.court
		life.play_season(habit)
		if before == null and life.court != null:
			stays += 1
			if stays == 1:
				told.seat = life.seat
				told.ruler = life.court.ruler
		if before != null:
			told["crew lost"] += float(life.game.history.slice(since).filter(func(deed: Array) -> bool:
				return deed[2] == life.you and deed[1] == "overrun").size())
			told["sent away"] += float(life.game.history.slice(since).any(func(deed: Array) -> bool:
				return deed[2] == life.you and deed[1] == "dismissed"))
		if before == null or life.court != before:
			continue
		told["seasons on land"] += 1.0
		told["first stay"] += float(stays == 1)
		told["his planet makes"] += life.game.output[life.planet]
		told.ruled[life.court.ruler] += 1.0
		for deed in life.game.history.slice(since):
			if deed[3] == life.planet and deed[2] != life.you and deed[1] in ["raid", "beaten"]:
				told["raids tried"] += 1.0
				told["raids won"] += float(deed[1] == "raid")
				if deed[1] == "raid":
					told.raids.append(deed[4])
		_judge(life, told)
	told.dead = float(not life.game.alive(life.you))
	told.money = 100.0 * life.game.score(life.you)
	return told


## What the governor would say of the person if each district in turn were the one that counts.
func _judge(life: Life, told: Dictionary) -> void:
	if life.game.holder[life.planet] != life.you:
		return
	var districts := life.districts(life.game.season)
	var part := life.game.share[life.planet]
	told.all += 1.0
	told.whole += float(Bots.grants(life.governors[life.planet], life.game, life.planet, life.you, part))
	for seat in Court.SEATS:
		told.harm[seat] += districts.harm(seat)
		told.want[seat] += float(Bots.grants(life.governors[life.planet], life.game, life.planet, life.you, part, districts.harm(seat)))


func _row() -> PackedFloat64Array:
	return Career._row(Court.SEATS, 0.0)


func _mean(values: Array) -> String:
	return "%8.3f (%.3f)" % [Old.mean(values), Old.deviation(values) / sqrt(maxi(values.size(), 1))]


func _sum(rows: Array) -> float:
	return rows.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0)


func _tell() -> void:
	var landed := _lives.filter(func(ways: Array) -> bool: return ways[0].seat >= 0)
	print("\n%s: %d lives, of which %d have land; of these, a life, mean (standard error), and z of the paired difference from folded" % [
		_habit.to_upper(), LIVES, landed.size()])
	print("  %-18s" % "" + "".join(WAYS.map(func(way: String) -> String: return "%-24s" % way)))
	for fact in FACTS:
		var line := "  %-18s" % fact
		var rows := landed
		if fact == "his planet makes":
			rows = landed.filter(func(ways: Array) -> bool: return ways.all(func(told: Dictionary) -> bool: return told["seasons on land"] > 0.0))
		for way in WAYS.size():
			var of := func(ways: Array, i: int) -> float: return ways[i][fact] / (ways[i]["seasons on land"] if fact == "his planet makes" else 1.0)
			var gaps := rows.map(func(ways: Array) -> float: return of.call(ways, way) - of.call(ways, 0))
			var spread := Old.deviation(gaps) / sqrt(rows.size())
			line += "%s %-6s" % [_mean(rows.map(of.bind(way))), "" if way == 0 else "same" if spread == 0.0 else "%.1f" % (Old.mean(gaps) / spread)]
		print(line)
	var opened := landed.map(func(ways: Array) -> Dictionary: return ways[2])
	var raids := []
	for told: Dictionary in opened:
		raids.append_array(told.raids)
	print("  raids won on his planet: %d; more than a district makes %.0f%%, more than three do %.0f%%; mean loss %.2f" % [raids.size(),
		100.0 * raids.filter(func(loss: float) -> bool: return loss > 0.25).size() / maxi(raids.size(), 1),
		100.0 * raids.filter(func(loss: float) -> bool: return loss > 0.75).size() / maxi(raids.size(), 1), Old.mean(raids)])
	# asked of the folded, whom no district has yet judged
	var folded := landed.map(func(ways: Array) -> Dictionary: return ways[0]).filter(func(told: Dictionary) -> bool: return told.all > 0.0)
	var rules := func(rows: Array, seat: int) -> String: return _mean(rows.filter(func(told: Dictionary) -> bool:
		return told["seasons on land"] > 0.0).map(func(told: Dictionary) -> float: return told.ruled[seat] / told["seasons on land"]))
	print("  by district, the first the most open: harm beside the mean and share of seasons it would keep him, a folded life; share of seasons its")
	print("  holder rules, a life, opened and folded; seasons of the first stay and crew lost in a life if it is his; first stay if it is the ruler's as he comes")
	for seat in Court.SEATS:
		var his := opened.filter(func(told: Dictionary) -> bool: return told.seat == seat)
		var under := opened.filter(func(told: Dictionary) -> bool: return told.ruler == seat)
		var of := func(rows: Array, fact: String) -> String: return _mean(rows.map(func(told: Dictionary) -> float: return told[fact]))
		print("  %d  harm %s  keeps %s  rules %s folded %s | his: stay %s crew lost %s | ruler's: stay %s" % [seat + 1,
			_mean(folded.map(func(told: Dictionary) -> float: return told.harm[seat] / told.all)),
			_mean(folded.map(func(told: Dictionary) -> float: return told.want[seat] / told.all)),
			rules.call(opened, seat), rules.call(folded, seat),
			of.call(his, "first stay"), of.call(his, "crew lost"), of.call(under, "first stay")])
	print("  the planet as one would keep him %s; the first district more than the last by %s" % [
		_mean(folded.map(func(told: Dictionary) -> float: return told.whole / told.all)),
		_mean(folded.map(func(told: Dictionary) -> float: return (told.want[0] - told.want[3]) / told.all))])
