extends Node
## The balance of scripts/core/court_core.gd. Four tests of the game among schemers, who think: a, whether they use every
## action and order; b, what each is worth; c, what the holder's start is worth; d, how often the lead changes. Then what
## money does: whether paid men make a ruler safer (e), whether the check on him grows with his power (f), and a ruler who
## pays few against one who pays all (g). Then tournaments of all the bot styles, to see whether any style lacks a check.
## It is NOT a check: it asserts nothing, prints its tables and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/court_run.tscn

const CourtBots = preload("res://scripts/core/court_bots.gd")
const CourtCore = preload("res://scripts/core/court_core.gd")
const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

## Games a cell of the tests among schemers, of the pairings, of the opening holders, and the draws of the mixed tables.
const SCHEMER_GAMES := 80
const GAMES := 12
const HOLDER_GAMES := 100
const DRAWS := 100
## The seed the mixed tables are drawn from. Every land plays the same tables.
const DRAW_SEED := 1
const LANDS: Array[float] = [0.0, 1.0]
const HOLDER_LANDS: Array[float] = [0.0, 0.5, 1.0]
## The styles compared as the opening holder. The balancer does as the other two but pays nobody.
const HOLDERS: Array[String] = ["narrow", "wide", "balancer"]
## The least power of each band the most powerful seat is put in.
const BANDS: Array[float] = [0.25, 0.35, 0.45, 0.55, 0.65]
## A ratio counts as off 1, or a score as off another, when it is by this many standard errors.
const SURE := 2.0

## Games to play, each {"styles" (one a seat), "seed", "land"}, for a game with something forbidden "seat" (whose) and
## "forbidden", and "plain" for one without payments, works, deals and backing. What came of each is in _results, as
## _play_one tells.
var _games: Array[Dictionary] = []
var _results: Array[Dictionary] = []


func _ready() -> void:
	for land in LANDS:
		print("LAND %.0f" % land)
		_among_schemers(land)
		print("")
		_mixed(land)
		print("")
		_verdicts(_pairings(land))
		print("")
	_holders()
	print("done")
	get_tree().quit()


## Plays all the games given and returns what came of them in order. A game has its own core and seed, so sharing them
## out over the processors changes nothing. High priority, as the pool keeps most of its threads from other tasks.
func _play(games: Array[Dictionary]) -> Array[Dictionary]:
	_games = games
	_results = []
	_results.resize(games.size())
	var task := WorkerThreadPool.add_group_task(_play_one, games.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(task)
	return _results


## What came of a game: "scores" (the treasuries), "picks" (one a seat: in how many rounds each kind of action and order),
## "changes" (of the seat with most power), "tenure" (the rounds until the first), "on_top" (one a seat: rounds with most
## power), "count" (of strikes, swung, deals, accepted, kept, broken, and what payers paid and earned) and "bands" (one for
## each of BANDS: rounds, rounds he was struck at, rounds after which he was no longer the first, his gain in power).
func _play_one(index: int) -> void:
	var game := _games[index]
	var core := CourtCore.new()
	core.setup(game.seed, CourtCore.THREAT, game.land)
	var result := {
		"picks": [{}, {}, {}, {}], "changes": 0, "tenure": CourtCore.ROUNDS, "on_top": [0, 0, 0, 0],
		"count": {"strikes": 0, "swung": 0, "deals": 0, "accepted": 0, "kept": 0, "broken": 0, "paid": 0.0, "earned": 0.0},
		"bands": BANDS.map(func(_least: float) -> Array: return [0, 0, 0, 0.0]),
	}
	while not core.is_over():
		var first := GovernmentRules.ruler(core.state.government, CourtCore.THREAT)
		var power := GovernmentRules.power(core.state.government, first, CourtCore.THREAT)
		_play_round(core, game, result)
		var now := GovernmentRules.ruler(core.state.government, CourtCore.THREAT)
		result.on_top[now] += 1
		if now != first:
			result.tenure = mini(result.tenure, core.state.round)
			result.changes += 1
		var band: Array = result.bands[maxi(BANDS.rfind_custom(func(least: float) -> bool: return power >= least), 0)]
		band[0] += 1
		band[1] += int(core.state.last.has("strike:%d" % first))
		band[2] += int(now != first)
		band[3] += GovernmentRules.power(core.state.government, first, CourtCore.THREAT) - power
	result.scores = core.state.treasury
	_results[index] = result


func _play_round(core: CourtCore, game: Dictionary, result: Dictionary) -> void:
	var plain: bool = game.get("plain", false)
	var forbidden := range(CourtCore.SEATS).map(func(seat: int) -> String: return game.forbidden if game.get("seat", -1) == seat else "")
	if not plain:
		core.give_orders(range(CourtCore.SEATS).map(func(seat: int) -> Dictionary:
			return CourtBots.orders(game.styles[seat], core.view(seat), forbidden[seat])))
	var choices := []
	for seat in CourtCore.SEATS:
		choices.append(CourtBots.choose(game.styles[seat], core.view(seat), core.legal_actions(seat), "back" if plain else forbidden[seat]))
	for seat in CourtCore.SEATS:
		var did := {
			choices[seat].action.get_slice(":", 0): true, "back": choices[seat].backs != CourtCore.NOBODY,
			"pay": core.state.pays[seat].max() > 0.0, "works": core.state.works[seat] > 0.0, "deal": not core.state.deal[seat].is_empty(),
		}
		for kind: String in did:
			result.picks[seat][kind] = result.picks[seat].get(kind, 0) + int(did[kind])
		if did.deal:
			result.count.deals += 1
			result.count.accepted += int(choices[core.state.deal[seat].to].backs == seat)
	var events := core.apply_round(choices)
	if not core.state.owed.is_empty():
		events.append_array(core.settle(core.state.owed.map(func(owed: Dictionary) -> bool:
			return CourtBots.keeps(core.view(owed.seat), forbidden[owed.seat]))))
	_count(events, result)


func _count(events: Array[Dictionary], result: Dictionary) -> void:
	var earned: Array = []
	for event in events:
		match event.type:
			"strike":
				result.count.strikes += 1
				result.count.swung += int(event.swung)
			"income":
				earned = event.earned
			"promise":
				result.count["kept" if event.kept else "broken"] += 1
				if not event.kept:
					result.picks[event.seat]["break"] = result.picks[event.seat].get("break", 0) + 1
			"payments":
				for seat in CourtCore.SEATS:
					var paid := _sum(event.paid[seat])
					result.count.paid += paid
					result.count.earned += earned[seat] if paid > 0.0 else 0.0


func _scores(results: Array[Dictionary]) -> Array:
	return results.map(func(result: Dictionary) -> Array: return result.scores)


func _among_schemers(land: float) -> void:
	var games: Array[Dictionary] = []
	for i in SCHEMER_GAMES:
		games.append({"styles": _four("schemer"), "seed": i, "land": land})
	var alike := _play(games)
	var plain := _play(_plain(games))
	var dice := RandomNumberGenerator.new()
	dice.seed = DRAW_SEED
	var rivals := CourtBots.STYLES.filter(func(style: String) -> bool: return style != "schemer")
	games = []
	for i in SCHEMER_GAMES:
		var styles: Array[String] = []
		for seat in CourtCore.SEATS:
			styles.append("schemer" if seat == i % CourtCore.SEATS else rivals[dice.randi() % rivals.size()])
		games.append({"styles": styles, "seed": i, "land": land})
	var alone := _play(games)
	var worth := _without_an_action(land)
	print("a. in how many rounds a schemer picks each action or gives each order, %%, %d games; b. his score without it, over" % SCHEMER_GAMES)
	print("   the mean of the three full schemers he plays (1.00 is no loss)")
	print("%-10s %14s %7s %14s %7s %12s %7s" % ["", "among schemers", "error", "among others", "error", "b. without", "error"])
	for kind: String in _kinds():
		var four: Array[float] = []
		var one: Array[float] = []
		for i in SCHEMER_GAMES:
			four.append(_sum(alike[i].picks.map(_share_of.bind(kind))) / CourtCore.SEATS)
			one.append(_share_of(alone[i].picks[i % CourtCore.SEATS], kind))
		print("%-10s %14.1f %7.1f %14.1f %7.1f %12.2f %7.2f" % [
			kind, _mean(four), _error(four), _mean(one), _error(one), worth[kind].ratio, worth[kind].error,
		])
	print("c, d and e, four schemers with the money and backing of step 2, and without")
	_tell_games([["with", alike], ["without", plain]])
	print("f. the check on the most powerful seat, by his power as the round opens")
	_tell_bands("with", alike)
	_tell_bands("without", plain)


## The same games without payments, works, deals and backing.
func _plain(games: Array[Dictionary]) -> Array[Dictionary]:
	var plain: Array[Dictionary] = []
	for game in games:
		plain.append(game.merged({"plain": true}))
	return plain


func _kinds() -> Array:
	return CourtCore.COST.keys() + CourtBots.ORDERS


## A column a set of results, each [name, results], with the standard error of every number.
func _tell_games(sets: Array) -> void:
	var lines := {
		"holder's score over the others'": func(results: Array) -> Array:
			var holder := _numbers(results, func(result: Dictionary) -> float: return result.scores[0])
			var others := _numbers(results, func(result: Dictionary) -> float: return (_sum(result.scores) - result.scores[0]) / 3.0)
			return [_ratio(holder, others).ratio, _ratio(holder, others).error],
		"mean score of a seat": _mean_of.bind(func(result: Dictionary) -> float: return _sum(result.scores) / CourtCore.SEATS),
		"changes of the first seat, a game": _mean_of.bind(func(result: Dictionary) -> float: return result.changes),
		"rounds until the opening one falls": _mean_of.bind(func(result: Dictionary) -> float: return result.tenure),
		"strikes a game": _mean_of.bind(func(result: Dictionary) -> float: return result.count.strikes),
		"strikes decided by a backer, %": _part_of.bind("swung", "strikes", 100.0),
		"payments, % of the payer's income": _part_of.bind("paid", "earned", 100.0),
		"deals offered a game": _mean_of.bind(func(result: Dictionary) -> float: return result.count.deals),
		"deals accepted a game": _mean_of.bind(func(result: Dictionary) -> float: return result.count.accepted),
		"deals paid a game": _mean_of.bind(func(result: Dictionary) -> float: return result.count.kept),
		"deals broken a game": _mean_of.bind(func(result: Dictionary) -> float: return result.count.broken),
	}
	print("%-36s" % "" + "".join(sets.map(func(one: Array) -> String: return "%10s %7s" % [one[0], "error"])))
	for line: String in lines:
		var text := "%-36s" % line
		for one: Array in sets:
			var got: Array = lines[line].call(one[1])
			text += "%10.2f %7.2f" % got
		print(text)


func _tell_bands(title: String, results: Array[Dictionary]) -> void:
	print("   %-10s %8s %12s %12s %12s" % [title, "rounds", "struck at %", "toppled %", "power gained"])
	for i in BANDS.size():
		var all := [0, 0, 0, 0.0]
		for result in results:
			for part in all.size():
				all[part] += result.bands[i][part]
		if all[0] > 0:
			print("   from %.2f  %8d %12.1f %12.1f %12.4f" % [BANDS[i], all[0], 100.0 * all[1] / all[0], 100.0 * all[2] / all[0], all[3] / all[0]])


func _numbers(results: Array, number: Callable) -> Array[float]:
	var numbers: Array[float] = []
	for result: Dictionary in results:
		numbers.append(number.call(result))
	return numbers


func _mean_of(results: Array, number: Callable) -> Array:
	var numbers := _numbers(results, number)
	return [_mean(numbers), _error(numbers)]


## The whole of one count over the whole of another, and its standard error.
func _part_of(results: Array, part: String, whole: String, times: float) -> Array:
	var above := _numbers(results, func(result: Dictionary) -> float: return times * result.count[part])
	var below := _numbers(results, func(result: Dictionary) -> float: return result.count[whole])
	if _sum(below) == 0.0:
		return [0.0, 0.0]
	var ratio := _ratio(above, below)
	return [ratio.ratio, ratio.error]


## How often a seat picked a kind of action, in % of the rounds.
func _share_of(picks: Dictionary, kind: String) -> float:
	return 100.0 * picks.get(kind, 0) / CourtCore.ROUNDS


## By action or order: the score of a schemer who may not use it, in each seat in turn, against three who may.
func _without_an_action(land: float) -> Dictionary:
	var games: Array[Dictionary] = []
	for kind: String in _kinds():
		for i in SCHEMER_GAMES:
			games.append({
				"styles": _four("schemer"), "seed": i, "land": land, "seat": i % CourtCore.SEATS, "forbidden": kind,
			})
	var scores := _scores(_play(games))
	var worth := {}
	for kind: String in _kinds():
		worth[kind] = _one_against_three(scores.slice(worth.size() * SCHEMER_GAMES, (worth.size() + 1) * SCHEMER_GAMES))
	return worth


func _four(style: String) -> Array[String]:
	return [style, style, style, style]


## The ratio of one seat's score to the mean of the others', the seat being each in turn from game to game.
func _one_against_three(scores: Array) -> Dictionary:
	var alone: Array[float] = []
	var others: Array[float] = []
	for i in scores.size():
		var own: float = scores[i][i % CourtCore.SEATS]
		alone.append(own)
		others.append((_sum(scores[i]) - own) / (CourtCore.SEATS - 1))
	return _ratio(alone, others)


## One style alone among three of another, the lone one a quarter of the games in each seat.
func _pairings(land: float) -> Dictionary:
	var games: Array[Dictionary] = []
	for lone in CourtBots.STYLES:
		for crowd in CourtBots.STYLES:
			for i in GAMES:
				var styles := _four(crowd)
				styles[i % CourtCore.SEATS] = lone
				games.append({"styles": styles, "seed": i, "land": land})
	var scores := _scores(_play(games))
	var pairs := {}
	for lone in CourtBots.STYLES:
		for crowd in CourtBots.STYLES:
			pairs[[lone, crowd]] = _one_against_three(scores.slice(pairs.size() * GAMES, (pairs.size() + 1) * GAMES))
	print("1. land %.0f: mean score of one (row) among three of another (column), over the mean of the three; %d games a cell" % [land, GAMES])
	_heading("alone")
	for lone in CourtBots.STYLES:
		_row(lone, func(crowd: String) -> String: return "%.2f" % pairs[[lone, crowd]].ratio)
	print("   its standard error")
	for lone in CourtBots.STYLES:
		_row(lone, func(crowd: String) -> String: return "%.2f" % pairs[[lone, crowd]].error)
	return pairs


## Who beats whom: X beats Y if one X does better than three Y and three X do better than one Y.
func _verdicts(pairs: Dictionary) -> void:
	print("1b. X beats Y if it does better both alone among Y and as the crowd round one Y, each by %.0f errors" % SURE)
	for style in CourtBots.STYLES:
		var beats: Array[String] = []
		var beaten: Array[String] = []
		var unsettled: Array[String] = []
		var rare := 0.0
		var common := 0.0
		for other in CourtBots.STYLES:
			if other == style:
				continue
			var alone: Dictionary = pairs[[style, other]]
			var crowd: Dictionary = pairs[[other, style]]
			rare += log(alone.ratio) / (CourtBots.STYLES.size() - 1)
			common -= log(crowd.ratio) / (CourtBots.STYLES.size() - 1)
			var side := _side(alone)
			if side != 0 and _side(crowd) == -side:
				(beats if side > 0 else beaten).append(other)
			else:
				var how := " (%s alone, %s as the crowd)" % [_word(side), _word(-_side(crowd))]
				unsettled.append(other + (how if side != 0 or _side(crowd) != 0 else ""))
		var all := CourtBots.STYLES.size() - 1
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
func _mixed(land: float) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = DRAW_SEED
	var games: Array[Dictionary] = []
	for i in DRAWS:
		var drawn: Array[String] = []
		for seat in CourtCore.SEATS:
			drawn.append(CourtBots.STYLES[dice.randi() % CourtBots.STYLES.size()])
		for turn in CourtCore.SEATS:
			var styles: Array[String] = drawn.slice(turn) + drawn.slice(0, turn)
			games.append({"styles": styles, "seed": i, "land": land})
	var results := _play(games)
	var scores := _scores(results)
	print("2. mixed tables at land %.0f: %d draws of four styles, each from all four turns of the seats" % [land, DRAWS])
	print("%-10s %6s %7s %7s %7s %12s %12s" % ["style", "seats", "score", "error", "wins %", "one of it", "more of it"])
	for style in CourtBots.STYLES:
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
	var plain := _play(_plain(games))
	_tell_games([["with", results], ["without", plain]])
	_tell_bands("with", results)
	_tell_bands("without", plain)


## The opening holder of each of HOLDERS, against the same three others from the same seeds.
func _holders() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = DRAW_SEED
	var crowds := {"schemers": [], "mixed": []}
	for i in HOLDER_GAMES:
		crowds.schemers.append(["schemer", "schemer", "schemer"])
		crowds.mixed.append(range(3).map(func(_seat: int) -> String: return CourtBots.STYLES[dice.randi() % CourtBots.STYLES.size()]))
	print("g. the opening holder among three others, %d games a line, the same seeds and others for each style" % HOLDER_GAMES)
	print("%-9s %5s %-9s %7s %6s %8s %6s %8s %6s %8s %6s" % [
		"others", "land", "holder", "score", "error", "on top", "error", "falls at", "error", "others'", "error"
	])
	for crowd: String in crowds:
		for land in HOLDER_LANDS:
			var by_style := {}
			for style in HOLDERS:
				var games: Array[Dictionary] = []
				for i in HOLDER_GAMES:
					var styles: Array[String] = [style]
					styles.append_array(crowds[crowd][i])
					games.append({"styles": styles, "seed": i, "land": land})
				var results := _play(games)
				by_style[style] = [
					_numbers(results, func(result: Dictionary) -> float: return result.scores[0]),
					_numbers(results, func(result: Dictionary) -> float: return result.on_top[0]),
					_numbers(results, func(result: Dictionary) -> float: return result.tenure),
					_numbers(results, func(result: Dictionary) -> float: return (_sum(result.scores) - result.scores[0]) / 3.0),
				]
				_holder_row([crowd, land, style], by_style[style])
			for pair: Array in [["narrow", "wide"], ["narrow", "balancer"], ["wide", "balancer"]]:
				var less := []
				for part in 4:
					var gap: Array[float] = []
					for i in HOLDER_GAMES:
						gap.append(by_style[pair[0]][part][i] - by_style[pair[1]][part][i])
					less.append(gap)
				_holder_row(["", land, "%s-%s" % [pair[0].left(4), pair[1].left(4)]], less)


func _holder_row(start: Array, parts: Array) -> void:
	var cells := start.duplicate()
	for numbers: Array[float] in parts:
		cells.append_array([_mean(numbers), _error(numbers)])
	print("%-9s %5.1f %-9s %7.2f %6.2f %8.1f %6.1f %8.1f %6.1f %8.2f %6.2f" % cells)


func _heading(corner: String) -> void:
	_row(corner, func(style: String) -> String: return style)


func _row(name_of_row: String, cell: Callable) -> void:
	var line := "%-10s" % name_of_row
	for style in CourtBots.STYLES:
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
