extends "res://tests/court_run.gd"
## What two switches do to scripts/core/court_core.gd: the exponent of the odds of a strike (a rule), and whether bots of a
## fixed style spare a ruler who paid them (the bots' own, CourtBots.SPARES). For each: a ruler who pays few against one who
## pays all; four schemers and the check on the first seat; and how often a schemer wins at mixed tables. The games are
## played and told with the means of court_run.gd. It is NOT a check: it asserts nothing, prints its tables and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/court_odds_run.tscn

const EXPONENTS: Array[float] = [1.0, 2.0, 3.0]
## Games a line of the opening holders by the others at the table, a column of the four schemers, and the draws of the mixed
## tables. Few, as three schemers think for long and the differences among them are wide: the whole must end in 6 minutes.
const ODDS_HOLDER_GAMES := {"schemers": 30, "mixed": 60}
const ODDS_SCHEMER_GAMES := 100
const ODDS_DRAWS := 40
const PAIRS: Array = [["narrow", "wide"], ["narrow", "balancer"], ["wide", "balancer"]]
## The columns of the holder's table, each with what it takes of a game.
const HOLDER_COLUMNS: Array[String] = ["score", "on top", "falls at", "others'", "struck"]


func _ready() -> void:
	var began := Time.get_ticks_msec()
	for crowd: String in ["schemers", "mixed"]:
		_tell_holders(crowd)
	print("   %.0f s" % ((Time.get_ticks_msec() - began) / 1000.0))
	for land in LANDS:
		_tell_schemers(land)
	print("   %.0f s" % ((Time.get_ticks_msec() - began) / 1000.0))
	_tell_mixed()
	print("done in %.0f s" % ((Time.get_ticks_msec() - began) / 1000.0))
	get_tree().quit()


## As in court_run.gd, but at the game's exponent and with what its bots spare. Adds to what came of the game "calm" and
## "struck": the rounds seat 0 opens with most power, and how many of them he is struck in.
func _play_round(core: CourtCore, game: Dictionary, result: Dictionary) -> void:
	core.state.exponent = game.exponent
	var first := GovernmentRules.ruler(core.state.government, CourtCore.THREAT) == 0
	core.give_orders(range(CourtCore.SEATS).map(func(seat: int) -> Dictionary: return CourtBots.orders(game.styles[seat], core.view(seat))))
	var choices := []
	for seat in CourtCore.SEATS:
		choices.append(CourtBots.choose(game.styles[seat], core.view(seat), core.legal_actions(seat), "", game.spares))
		var kind: String = choices[seat].action.get_slice(":", 0)
		result.picks[seat][kind] = result.picks[seat].get(kind, 0) + 1
		var deal: Dictionary = core.state.deal[seat]
		result.count.deals += int(not deal.is_empty())
	for seat in CourtCore.SEATS:
		var deal: Dictionary = core.state.deal[seat]
		result.count.accepted += int(not deal.is_empty() and choices[deal.to].backs == seat)
	var events := core.apply_round(choices)
	result.calm = result.get("calm", 0) + int(first)
	result.struck = result.get("struck", 0) + int(first and core.state.last.has("strike:0"))
	if not core.state.owed.is_empty():
		events.append_array(core.settle(core.state.owed.map(func(owed: Dictionary) -> bool: return CourtBots.keeps(core.view(owed.seat)))))
	_count(events, result)


## The opening holder of each of HOLDERS among the same three others from the same seeds.
func _tell_holders(crowd: String) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = DRAW_SEED
	var others := []
	for i: int in ODDS_HOLDER_GAMES[crowd]:
		others.append(range(3).map(func(_seat: int) -> String:
			return "schemer" if crowd == "schemers" else CourtBots.STYLES[dice.randi() % CourtBots.STYLES.size()]))
	print("1. the opening holder among three %s, %d games a line, the same seeds and others for each; +- is the standard error" % [
		"schemers" if crowd == "schemers" else "of any styles", ODDS_HOLDER_GAMES[crowd]
	])
	print("   on top: rounds with most power; falls at: the round he first is not; others': their mean score;")
	print("   struck: % of the rounds he opens with most power in which he is struck at; a-b is the paired difference")
	var heading := "%-6s %4s %2s %-9s" % ["spares", "land", "e", "holder"]
	print(heading + "".join(HOLDER_COLUMNS.map(func(name_of: String) -> String: return "%9s %5s" % [name_of, "+-"])))
	for land in LANDS:
		for exponent in EXPONENTS:
			var unspared := ""
			for spares in CourtBots.SPARES:
				var lines := "\n".join(_holder_lines(others, land, exponent, spares))
				var start := "%-6s %4.0f %2.0f " % [spares if spares != "" else "off", land, exponent]
				if lines == unspared:
					print(start + "the same as off in every number")
					continue
				if spares == "":
					unspared = lines
				for line in lines.split("\n"):
					print(start + line)


func _holder_lines(others: Array, land: float, exponent: float, spares: String) -> Array[String]:
	var games: Array[Dictionary] = []
	for style in HOLDERS:
		for i in others.size():
			games.append({"styles": [style] + others[i], "seed": i, "land": land, "exponent": exponent, "spares": spares})
	var results := _play(games)
	var parts := {}
	var lines: Array[String] = []
	for style in HOLDERS:
		var own := results.slice(parts.size() * others.size(), (parts.size() + 1) * others.size())
		parts[style] = [
			_numbers(own, func(result: Dictionary) -> float: return result.scores[0]),
			_numbers(own, func(result: Dictionary) -> float: return result.on_top[0]),
			_numbers(own, func(result: Dictionary) -> float: return result.tenure),
			_numbers(own, func(result: Dictionary) -> float: return (_sum(result.scores) - result.scores[0]) / 3.0),
			_numbers(own, func(result: Dictionary) -> float: return 100.0 * result.struck / result.calm),
		]
		lines.append(_holder_line(style, parts[style]))
	for pair: Array in PAIRS:
		var gaps := range(HOLDER_COLUMNS.size()).map(func(part: int) -> Array[float]:
			var gap: Array[float] = []
			for i in others.size():
				gap.append(parts[pair[0]][part][i] - parts[pair[1]][part][i])
			return gap)
		lines.append(_holder_line("%s-%s" % [pair[0].left(4), pair[1].left(4)], gaps))
	return lines


func _holder_line(title: String, parts: Array) -> String:
	return "%-9s" % title + "".join(parts.map(func(numbers: Array[float]) -> String: return "%9.2f %5.2f" % [_mean(numbers), _error(numbers)]))


## Four schemers never spare anybody by a switch, so only the exponent is varied.
func _tell_schemers(land: float) -> void:
	var sets := []
	for exponent in EXPONENTS:
		var games: Array[Dictionary] = []
		for i in ODDS_SCHEMER_GAMES:
			games.append({"styles": _four("schemer"), "seed": i, "land": land, "exponent": exponent, "spares": ""})
		sets.append(["e = %.0f" % exponent, _play(games)])
	print("2. four schemers at land %.0f, %d games a column; the actions in %% of the rounds of a seat" % [land, ODDS_SCHEMER_GAMES])
	print("%-36s" % "" + "".join(sets.map(func(one: Array) -> String: return "%10s %7s" % [one[0], "error"])))
	for kind: String in CourtCore.COST:
		var line := "%-36s" % kind
		for one: Array in sets:
			var shares := _numbers(one[1], func(result: Dictionary) -> float: return _sum(result.picks.map(_share_of.bind(kind))) / CourtCore.SEATS)
			line += "%10.2f %7.2f" % [_mean(shares), _error(shares)]
		print(line)
	_tell_games(sets)
	print("   the check on the most powerful seat, by his power as the round opens, with the standard error over games")
	print("   %-12s %6s %12s %6s %11s %6s %13s %7s" % ["", "rounds", "struck at %", "+-", "toppled %", "+-", "power gained", "+-"])
	for one: Array in sets:
		for band in BANDS.size() + 1:
			_tell_check(one[0], one[1], band)


## A line of the check on the first seat in one of BANDS, or for the band after the last in all of them.
func _tell_check(title: String, results: Array[Dictionary], band: int) -> void:
	var all := band == BANDS.size()
	var part := func(result: Dictionary, i: int) -> float:
		return _sum(result.bands.map(func(one: Array) -> float: return one[i])) if all else result.bands[band][i]
	var rounds := _numbers(results, part.bind(0))
	if _sum(rounds) == 0.0:
		return
	var cells := [title, "any" if all else "%.2f" % BANDS[band], _sum(rounds)]
	for i: int in [1, 2, 3]:
		var ratio := _ratio(_numbers(results, part.bind(i)), rounds)
		var times := 1.0 if i == 3 else 100.0
		cells.append_array([times * ratio.ratio, times * ratio.error])
	print("   %-6s %5s %6d %12.1f %6.1f %11.1f %6.1f %13.4f %7.4f" % cells)


## The tables of court_run.gd: four styles drawn at random, each table from all four turns of the seats. The turns of a table
## are one draw for the error.
func _tell_mixed() -> void:
	print("3. how often a seat wins at mixed tables, %%, by its style (25 is even): %d draws from all four turns of the seats" % ODDS_DRAWS)
	print("%-6s %4s %2s %9s %5s" % ["spares", "land", "e", "schemer", "+-"] + "".join(_fixed().map(func(style: String) -> String: return "%9s" % style)))
	for land in LANDS:
		for exponent in EXPONENTS:
			for spares in CourtBots.SPARES:
				var games := _mixed_games(land, exponent, spares)
				var results := _play(games)
				var schemer := _wins(games, results, "schemer")
				var line := "%-6s %4.0f %2.0f %9.1f %5.1f" % [spares if spares != "" else "off", land, exponent, schemer.ratio, schemer.error]
				for style: String in _fixed():
					line += "%9.1f" % _wins(games, results, style).ratio
				print(line)


func _fixed() -> Array:
	return CourtBots.STYLES.filter(func(style: String) -> bool: return style != "schemer")


func _mixed_games(land: float, exponent: float, spares: String) -> Array[Dictionary]:
	var dice := RandomNumberGenerator.new()
	dice.seed = DRAW_SEED
	var games: Array[Dictionary] = []
	for i in ODDS_DRAWS:
		var drawn := range(CourtCore.SEATS).map(func(_seat: int) -> String: return CourtBots.STYLES[dice.randi() % CourtBots.STYLES.size()])
		for turn in CourtCore.SEATS:
			games.append({"styles": drawn.slice(turn) + drawn.slice(0, turn), "seed": i, "land": land, "exponent": exponent, "spares": spares})
	return games


## The part of its seats, in %, that a style wins with, and its standard error over the draws. A tie is shared.
func _wins(games: Array[Dictionary], results: Array[Dictionary], style: String) -> Dictionary:
	var wins: Array[float] = []
	var seats: Array[float] = []
	for i in games.size():
		if i % CourtCore.SEATS == 0:
			wins.append(0.0)
			seats.append(0.0)
		var scores: Array = results[i].scores
		for seat in CourtCore.SEATS:
			if games[i].styles[seat] == style:
				seats[-1] += 1.0
				wins[-1] += 100.0 / scores.count(scores.max()) if scores[seat] == scores.max() else 0.0
	return _ratio(wins, seats)
