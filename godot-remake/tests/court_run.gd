extends Node
## A tournament of the bot styles of scripts/core/court_core.gd, to see whether any style of play lacks a check. It is NOT
## a check: it asserts nothing, prints its tables and quits. Takes three to four minutes.
##
##   godot --headless --fixed-fps 60 --path . res://tests/court_run.tscn

const CourtCore = preload("res://scripts/core/court_core.gd")

const GAMES := 200
const THREATS: Array[float] = [0.05, 0.5]
## The seed the mixed tables are drawn from. Every threat plays the same tables.
const DRAW_SEED := 1
## A ratio counts as off 1, or a score as off another, when it is by this many standard errors.
const SURE := 2.0

## Games to play, each {"styles" (one a seat), "seed", "threat"}, and the treasuries they ended with.
var _games: Array[Dictionary] = []
var _scores: Array = []


func _ready() -> void:
	var pairs := _pairings()
	print("")
	_verdicts(pairs)
	print("")
	_mixed(CourtCore.THREAT)
	print("")
	_by_seat()
	for threat in THREATS:
		print("")
		_mixed(threat)
	print("done")
	get_tree().quit()


## Plays all the games given and returns their final treasuries in order. A game has its own core and seed, so sharing
## them out over the processors changes nothing.
func _play(games: Array[Dictionary]) -> Array:
	_games = games
	_scores = []
	_scores.resize(games.size())
	var task := WorkerThreadPool.add_group_task(_play_one, games.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	return _scores


func _play_one(index: int) -> void:
	var game := _games[index]
	var core := CourtCore.new()
	core.setup(game.seed, game.threat)
	while not core.is_over():
		var choices: Array[String] = []
		for seat in CourtCore.SEATS:
			choices.append(core.policy(game.styles[seat], seat))
		core.apply_round(choices)
	_scores[index] = core.state.treasury


## One style alone among three of another, the lone one a quarter of the games in each seat.
func _pairings() -> Dictionary:
	var games: Array[Dictionary] = []
	for lone in CourtCore.STYLES:
		for crowd in CourtCore.STYLES:
			for i in GAMES:
				var styles: Array[String] = [crowd, crowd, crowd, crowd]
				styles[i % CourtCore.SEATS] = lone
				games.append({"styles": styles, "seed": i, "threat": CourtCore.THREAT})
	var scores := _play(games)
	var pairs := {}
	var at := 0
	for lone in CourtCore.STYLES:
		for crowd in CourtCore.STYLES:
			var alone: Array[float] = []
			var others: Array[float] = []
			for i in GAMES:
				var own: float = scores[at][i % CourtCore.SEATS]
				alone.append(own)
				others.append((_sum(scores[at]) - own) / (CourtCore.SEATS - 1))
				at += 1
			pairs[[lone, crowd]] = _ratio(alone, others)
	print("1. mean score of one (row) among three of another (column), over the mean of the three; %d games a cell" % GAMES)
	_heading("alone")
	for lone in CourtCore.STYLES:
		_row(lone, func(crowd: String) -> String: return "%.2f" % pairs[[lone, crowd]].ratio)
	print("   its standard error")
	for lone in CourtCore.STYLES:
		_row(lone, func(crowd: String) -> String: return "%.2f" % pairs[[lone, crowd]].error)
	print("   mean score of the one alone")
	for lone in CourtCore.STYLES:
		_row(lone, func(crowd: String) -> String: return "%.1f" % pairs[[lone, crowd]].alone)
	print("   mean score of each of the three (columns)")
	for lone in CourtCore.STYLES:
		_row(lone, func(crowd: String) -> String: return "%.1f" % pairs[[lone, crowd]].others)
	return pairs


## Who beats whom: X beats Y if one X does better than three Y and three X do better than one Y.
func _verdicts(pairs: Dictionary) -> void:
	print("1b. X beats Y if it does better both alone among Y and as the crowd round one Y, each by %.0f errors" % SURE)
	for style in CourtCore.STYLES:
		var beats: Array[String] = []
		var beaten: Array[String] = []
		var unsettled: Array[String] = []
		var rare := 0.0
		var common := 0.0
		for other in CourtCore.STYLES:
			if other == style:
				continue
			var alone: Dictionary = pairs[[style, other]]
			var crowd: Dictionary = pairs[[other, style]]
			rare += log(alone.ratio) / (CourtCore.STYLES.size() - 1)
			common -= log(crowd.ratio) / (CourtCore.STYLES.size() - 1)
			var side := _side(alone)
			if side != 0 and _side(crowd) == -side:
				(beats if side > 0 else beaten).append(other)
			else:
				unsettled.append("%s (%s alone, %s as the crowd)" % [other, _word(side), _word(-_side(crowd))])
		var all := CourtCore.STYLES.size() - 1
		var check := "UNCHECKED" if beats.size() == all else "DEAD" if beaten.size() == all else "checked"
		print("%s: %s" % [style, check])
		print("   beats: %s" % _list(beats))
		print("   beaten by: %s" % _list(beaten))
		print("   neither: %s" % _list(unsettled))
		print("   against the rest, geometric mean: %.2f when rare, %.2f when common" % [exp(rare), exp(common)])


## 1 if a ratio is surely above 1, -1 if surely below, 0 if it cannot be told.
func _side(pair: Dictionary) -> int:
	return int(signf(pair.ratio - 1.0)) if absf(pair.ratio - 1.0) > SURE * pair.error else 0


func _word(side: int) -> String:
	return ["worse", "even", "better"][side + 1]


func _list(names: Array[String]) -> String:
	return "nobody" if names.is_empty() else ", ".join(names)


## Tables of four styles drawn at random, repeats allowed, each table played once from each turn of the seats.
func _mixed(threat: float) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = DRAW_SEED
	var games: Array[Dictionary] = []
	for i in GAMES:
		var drawn: Array[String] = []
		for seat in CourtCore.SEATS:
			drawn.append(CourtCore.STYLES[dice.randi() % CourtCore.STYLES.size()])
		for turn in CourtCore.SEATS:
			var styles: Array[String] = drawn.slice(turn) + drawn.slice(0, turn)
			games.append({"styles": styles, "seed": i, "threat": threat})
	var scores := _play(games)
	print("2. mixed tables at threat %.2f: %d draws of four styles, each from all four turns of the seats" % [threat, GAMES])
	print("%-10s %6s %7s %7s %7s %12s %12s" % ["style", "seats", "score", "error", "wins %", "one of it", "more of it"])
	for style in CourtCore.STYLES:
		var own: Array[float] = []
		var single: Array[float] = []
		var several: Array[float] = []
		var wins := 0.0
		for i in games.size():
			var most: float = scores[i].max()
			for seat in CourtCore.SEATS:
				if games[i].styles[seat] != style:
					continue
				own.append(scores[i][seat])
				(single if games[i].styles.count(style) == 1 else several).append(scores[i][seat])
				# A tie is shared.
				wins += 1.0 / scores[i].count(most) if scores[i][seat] == most else 0.0
		print("%-10s %6d %7.2f %7.2f %7.1f %12.2f %12.2f" % [
			style, own.size(), _mean(own), _error(own), 100.0 * wins / own.size(), _mean(single), _mean(several),
		])


func _by_seat() -> void:
	var games: Array[Dictionary] = []
	for i in GAMES:
		games.append({"styles": ["schemer", "schemer", "schemer", "schemer"], "seed": i, "threat": CourtCore.THREAT})
	var scores := _play(games)
	print("3. by seat, four schemers, %d games; A starts as the holder" % GAMES)
	print("%-6s %7s %7s" % ["seat", "score", "error"])
	for seat in CourtCore.SEATS:
		var own: Array[float] = []
		for score: Array in scores:
			own.append(score[seat])
		print("%-6s %7.2f %7.2f" % [CourtCore.NAMES[seat], _mean(own), _error(own)])


func _heading(corner: String) -> void:
	_row(corner, func(style: String) -> String: return style)


func _row(name_of_row: String, cell: Callable) -> void:
	var line := "%-10s" % name_of_row
	for style in CourtCore.STYLES:
		line += "%10s" % cell.call(style)
	print(line)


func _sum(numbers: Array) -> float:
	return numbers.reduce(func(sum: float, number: float) -> float: return sum + number, 0.0)


func _mean(numbers: Array) -> float:
	return _sum(numbers) / numbers.size() if not numbers.is_empty() else 0.0


## The standard error of the mean.
func _error(numbers: Array[float]) -> float:
	var mean := _mean(numbers)
	var squares := _sum(numbers.map(func(number: float) -> float: return (number - mean) * (number - mean)))
	return sqrt(squares) / numbers.size() if not numbers.is_empty() else 0.0


## The ratio of the means of two paired lists, and its standard error.
func _ratio(above: Array[float], below: Array[float]) -> Dictionary:
	var ratio := _mean(above) / _mean(below)
	var off: Array[float] = []
	for i in above.size():
		off.append(above[i] - ratio * below[i])
	return {"ratio": ratio, "error": _error(off) / _mean(below), "alone": _mean(above), "others": _mean(below)}
