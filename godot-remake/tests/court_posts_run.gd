extends "res://tests/court_run.gd"
## What the two rules on trial do to scripts/core/court_core.gd, "spoils" and "posts": neither, each alone, and both. For
## each: a ruler of a fixed style against three schemers and against mixed bots; four schemers and the check on the first
## seat; how a ruler who keeps few in posts falls; and what backing a striker brings. The games are played and told with the
## means of court_run.gd. It is NOT a check: it asserts nothing, prints its tables and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/court_posts_run.tscn

const SETTINGS := {
	"neither": {}, "spoils": {"spoils": true}, "posts": {"posts": true}, "both": {"spoils": true, "posts": true},
}
const RULERS: Array[String] = ["narrow", "wide", "buyer", "balancer"]
const RULER_PAIRS: Array = [["narrow", "wide"], ["buyer", "wide"], ["narrow", "balancer"]]
## Games a line by the others at the table, and a column of the four schemers. The whole must end in 6 minutes.
const RULER_GAMES := {"schemers": 60, "mixed": 100}
const FOUR_GAMES := 100
## A seat is able if its strike at the ruler succeeds more often than this.
const ABLE := 0.5
const COLUMNS: Array[String] = ["score", "on top", "falls at", "others'", "product.", "able", "alone"]

var _began := Time.get_ticks_msec()
## What came of the games of tables 1 and 2, by [crowd, land, setting, style of the opening holder], for the tables after them.
var _kept := {}


func _ready() -> void:
	for crowd: String in RULER_GAMES:
		_tell_rulers(crowd)
	_tell_time()
	for land in LANDS:
		_tell_four(land)
	_tell_time()
	_tell_falls()
	_tell_built_in()
	_tell_backing()
	_tell_time()
	print("done")
	get_tree().quit()


func _tell_time() -> void:
	print("   %.0f s" % ((Time.get_ticks_msec() - _began) / 1000.0))


## As in court_run.gd, but under the game's rules. Adds to what came of the game what _watch_ruler, _watch_fall and
## _watch_backing tell. A game that is "unwasted" loses no productivity by the posts, which the core has no switch for.
func _play_round(core: CourtCore, game: Dictionary, result: Dictionary) -> void:
	if core.state.round == 0:
		core.state.rules = CourtCore.RULES.merged(game.rules, true)
		result.watched = {
			"productivity": 0.0, "ruled": 0, "able": 0, "alone": 0, "keys": 0, "by_key": 0, "by_out": 0, "falls": 0, "to_key": 0, "to_out": 0,
			"key_helped": 0, "key_force": 0.0, "with_keys": 0, "backings": 0, "unpaid": 0, "expected": 0.0,
		}
	var seats := range(CourtCore.SEATS)
	var first := GovernmentRules.ruler(core.state.government, CourtCore.THREAT)
	core.give_orders(seats.map(func(seat: int) -> Dictionary: return CourtBots.orders(game.styles[seat], core.view(seat))))
	var choices := []
	for seat: int in seats:
		var forbidden: String = "back" if game.get("seat", -1) == seat else ""
		choices.append(CourtBots.choose(game.styles[seat], core.view(seat), core.legal_actions(seat), forbidden))
		var did := {
			choices[seat].action.get_slice(":", 0): true, "back": choices[seat].backs != CourtCore.NOBODY,
			"pay": core.state.pays[seat].max() > 0.0, "works": core.state.works[seat] > 0.0, "deal": not core.state.deal[seat].is_empty(),
			"shut out": seat == first and core.state.posts.has(false),
		}
		for kind: String in did:
			result.picks[seat][kind] = result.picks[seat].get(kind, 0) + int(did[kind])
	for seat: int in seats:
		var deal: Dictionary = core.state.deal[seat]
		result.count.deals += int(not deal.is_empty())
		result.count.accepted += int(not deal.is_empty() and choices[deal.to].backs == seat)
	var opening: Dictionary = core.state.duplicate(true)
	result.watched.productivity += opening.productivity / CourtCore.ROUNDS
	var events := core.apply_round(choices)
	if not core.state.owed.is_empty():
		events.append_array(core.settle(core.state.owed.map(func(owed: Dictionary) -> bool: return CourtBots.keeps(core.view(owed.seat)))))
	if game.get("unwasted", false):
		var works: float = _sum(events[-1].works)
		core.state.productivity = lerpf(opening.productivity, CourtCore.productivity_for(works), CourtCore.WORKS_PACE)
	_count(events, result)
	if first == 0:
		_watch_ruler(opening, choices, result.watched)
		if GovernmentRules.ruler(core.state.government, CourtCore.THREAT) != 0:
			_watch_fall(opening, core.state.government, events, result.watched)
	_watch_backing(opening, events, result.watched)


## Whether seat 0, who rules, counts this seat among his keys: it holds a post while others do not, or else he pays it.
func _is_key(opening: Dictionary, seat: int) -> bool:
	return opening.posts[seat] and (opening.posts.has(false) or opening.pays[0][seat] > 0.0)


## The rounds seat 0 rules in: how many others are able to topple him, if all he does not pay or has shut out back them and
## all others back him, and how many "alone", if nobody backs anybody; how many keys he has, and how many keys and others
## strike at him.
func _watch_ruler(opening: Dictionary, choices: Array, watched: Dictionary) -> void:
	watched.ruled += 1
	for seat in range(1, CourtCore.SEATS):
		var backs := range(CourtCore.SEATS).map(func(i: int) -> int: return 0 if opening.posts[i] and opening.pays[0][i] > 0.0 else seat)
		watched.able += int(CourtCore.strike_chance(opening.government, seat, 0, CourtCore.THREAT, backs) > ABLE)
		watched.alone += int(CourtCore.strike_chance(opening.government, seat, 0, CourtCore.THREAT) > ABLE)
		var key := _is_key(opening, seat)
		watched.keys += int(key)
		watched["by_key" if key else "by_out"] += int(choices[seat].action == "strike:0")


## A round after which seat 0 rules no more. He falls to whoever won a strike at him, to the most powerful of several.
func _watch_fall(opening: Dictionary, government: Dictionary, events: Array[Dictionary], watched: Dictionary) -> void:
	watched.falls += 1
	var keys := range(1, CourtCore.SEATS).filter(func(seat: int) -> bool: return _is_key(opening, seat))
	if not keys.is_empty():
		watched.with_keys += 1
		watched.key_force += keys.map(func(key: int) -> float: return opening.government.actors[key].force).max()
	var victor := CourtCore.NOBODY
	var helped := false
	for event in events:
		if event.type == "strike" and event.target == 0 and event.won:
			helped = helped or event.backers.any(func(seat: int) -> bool: return keys.has(seat))
			if victor == CourtCore.NOBODY or _power(government, event.seat) > _power(government, victor):
				victor = event.seat
	if victor != CourtCore.NOBODY:
		watched["to_key" if keys.has(victor) else "to_out"] += 1
		watched.key_helped += int(helped and not keys.has(victor))


func _power(government: Dictionary, seat: int) -> float:
	return GovernmentRules.power(government, seat, CourtCore.THREAT)


## Every declared backing of a strike: whether the striker pays for it, and what part of the target's shares it is
## expected to bring the backer if spoils are shared.
func _watch_backing(opening: Dictionary, events: Array[Dictionary], watched: Dictionary) -> void:
	for event in events:
		if event.type != "strike":
			continue
		var parts := CourtCore.spoils(opening.government, event.seat, event.backers)
		for backer: int in event.backers:
			watched.backings += 1
			var promised: bool = opening.deal[event.seat].get("to", CourtCore.NOBODY) == backer
			watched.unpaid += int(opening.pays[event.seat][backer] == 0.0 and not promised)
			watched.expected += event.chance * CourtCore.STRUCK * parts[backer] if opening.rules.spoils else 0.0


func _watched(results: Array, name_of: String) -> Array[float]:
	return _numbers(results, func(result: Dictionary) -> float: return result.watched[name_of])


## The part of one watched count in another, in the games of a set, and its standard error.
func _rate(results: Array, part: String, whole: String, times: float = 100.0) -> Array:
	var below := _watched(results, whole)
	if _sum(below) == 0.0:
		return [0.0, 0.0]
	var ratio := _ratio(_watched(results, part), below)
	return [times * ratio.ratio, times * ratio.error]


## The opening holder of each of RULERS among the same three others from the same seeds.
func _tell_rulers(crowd: String) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = DRAW_SEED
	var others := []
	for i: int in RULER_GAMES[crowd]:
		others.append(range(3).map(func(_seat: int) -> String:
			return "schemer" if crowd == "schemers" else CourtBots.STYLES[dice.randi() % CourtBots.STYLES.size()]))
	print("1. the opening holder among three %s, %d games a line, the same seeds and others for each; +- is the standard error" % [
		"schemers" if crowd == "schemers" else "of any styles", others.size()
	])
	print("   on top: rounds he ends with most power; falls at: the round he first does not; others': their mean score;")
	print("   product.: mean productivity; able: seats whose strike at him has over 50% while he rules, if all he does not pay")
	print("   or has shut out back it and all others back him; alone: the same if nobody backs anybody;")
	print("   a-b is the paired difference of two holders, and a* what a has more than with neither rule, paired")
	print("%4s %-8s %-10s" % ["land", "rules", "holder"] + "".join(COLUMNS.map(func(column: String) -> String: return "%9s %5s" % [column, "+-"])))
	for land in LANDS:
		var plain := {}
		for setting: String in SETTINGS:
			var parts := {}
			var start := "%4.0f %-8s " % [land, setting]
			for style in RULERS:
				var results := _play(_games_of(style, others, land, SETTINGS[setting]))
				_kept[[crowd, land, setting, style]] = results
				parts[style] = _columns(results)
				print(start + _ruler_line(style, parts[style]))
			for pair: Array in RULER_PAIRS:
				print(start + _ruler_line("%s-%s" % [pair[0].left(4), pair[1].left(4)], _less(parts[pair[0]], parts[pair[1]])))
			if setting == "neither":
				plain = parts
				continue
			for style in RULERS:
				print(start + _ruler_line(style + "*", _less(parts[style], plain[style])))


func _games_of(style: String, others: Array, land: float, rules: Dictionary) -> Array[Dictionary]:
	var games: Array[Dictionary] = []
	for i in others.size():
		games.append({"styles": [style] + others[i], "seed": i, "land": land, "rules": rules})
	return games


func _columns(results: Array[Dictionary]) -> Array:
	return [
		_numbers(results, func(result: Dictionary) -> float: return result.scores[0]),
		_numbers(results, func(result: Dictionary) -> float: return result.on_top[0]),
		_numbers(results, func(result: Dictionary) -> float: return result.tenure),
		_numbers(results, func(result: Dictionary) -> float: return (_sum(result.scores) - result.scores[0]) / 3.0),
		_watched(results, "productivity"),
		_numbers(results, func(result: Dictionary) -> float: return float(result.watched.able) / result.watched.ruled),
		_numbers(results, func(result: Dictionary) -> float: return float(result.watched.alone) / result.watched.ruled),
	]


func _less(one: Array, other: Array) -> Array:
	return range(one.size()).map(func(part: int) -> Array[float]:
		var gap: Array[float] = []
		for i: int in one[part].size():
			gap.append(one[part][i] - other[part][i])
		return gap)


func _ruler_line(title: String, parts: Array) -> String:
	return "%-10s" % title + "".join(parts.map(func(numbers: Array[float]) -> String: return "%9.2f %5.2f" % [_mean(numbers), _error(numbers)]))


func _tell_four(land: float) -> void:
	var sets := []
	for setting: String in SETTINGS:
		var games: Array[Dictionary] = []
		for i in FOUR_GAMES:
			games.append({"styles": _four("schemer"), "seed": i, "land": land, "rules": SETTINGS[setting]})
		sets.append([setting, _play(games)])
		_kept[["four", land, setting, "schemer"]] = sets[-1][1]
	print("2. four schemers at land %.0f, %d games a column; the actions and orders in %% of the rounds of a seat" % [land, FOUR_GAMES])
	print("%-36s" % "" + "".join(sets.map(func(one: Array) -> String: return "%10s %7s" % [one[0], "error"])))
	for kind: String in CourtCore.COST.keys() + ["pay", "works", "deal", "back", "shut out"]:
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
	print("   %-8s %5s %6d %12.1f %6.1f %11.1f %6.1f %13.4f %7.4f" % cells)


func _tell_falls() -> void:
	print("3. how a narrow ruler falls, every time he does in the games of table 1. A key is who holds a post while others do not,")
	print("   or else whom he pays. To a key, to another: who won a strike at him; the rest: no strike at him won. Helped: he fell to")
	print("   another whom a key backed. Key force: the share of force of his strongest key as that round opened")
	print("%-9s %4s %-8s %6s %8s %5s %8s %5s %8s %8s %9s %6s %10s %10s" % [
		"others", "land", "rules", "falls", "to key %", "+-", "to other", "+-", "the rest", "helped %", "key force", "keys", "key hits %", "other hits",
	])
	for at: Array in _kept:
		if at[3] != "narrow":
			continue
		var results: Array = _kept[at]
		var key := _rate(results, "to_key", "falls")
		var out := _rate(results, "to_out", "falls")
		var ruled := _sum(_watched(results, "ruled"))
		var keys := _sum(_watched(results, "keys"))
		print("%-9s %4.0f %-8s %6d %8.1f %5.1f %8.1f %5.1f %8.1f %8.1f %9.3f %6.2f %10.1f %10.1f" % (at.slice(0, 3) + [
			_sum(_watched(results, "falls")), key[0], key[1], out[0], out[1], 100.0 - key[0] - out[0], _rate(results, "key_helped", "falls")[0],
			_rate(results, "key_force", "with_keys", 1.0)[0], keys / ruled, 100.0 * _sum(_watched(results, "by_key")) / maxf(keys, 1.0),
			100.0 * _sum(_watched(results, "by_out")) / maxf(3.0 * ruled - keys, 1.0),
		]))
	print("   keys: how many he has in a round he rules; hits: in how many % of those rounds a key, or another, strikes at him")


## The part of wide's lead over narrow at land 1 that the lower productivity with fewer posts makes by itself.
func _tell_built_in() -> void:
	print("4. wide less narrow at land 1 among three schemers, as the rule is and if posts did not touch productivity; paired")
	var others := range(RULER_GAMES.schemers).map(func(_i: int) -> Array[String]: return ["schemer", "schemer", "schemer"])
	print("%-9s %-9s" % ["rules", "waste"] + "".join(COLUMNS.map(func(column: String) -> String: return "%9s %5s" % [column, "+-"])))
	for setting: String in ["posts", "both"]:
		for unwasted: bool in [false, true]:
			var parts := {}
			for style: String in ["wide", "narrow"]:
				var games := _games_of(style, others, 1.0, SETTINGS[setting])
				for game in games:
					game.unwasted = true
				parts[style] = _columns(_play(games) if unwasted else _kept[["schemers", 1.0, setting, style]])
			print("%-9s " % setting + _ruler_line("none" if unwasted else "as it is", _less(parts.wide, parts.narrow)))


## Whether backing a striker is free money: what it is expected to bring, for nothing risked, and what a schemer scores who
## may back nobody.
func _tell_backing() -> void:
	print("5. backing among four schemers, %d games a line. Unpaid: backings of a strike the striker gives and offers nothing for;" % FOUR_GAMES)
	print("   brings: the part of the target's shares a backing is expected to bring; without: the score of a schemer who may back")
	print("   nobody over the mean of three who may")
	print("%4s %-8s %14s %10s %5s %10s %5s %10s %5s" % ["land", "rules", "backings/game", "unpaid %", "+-", "brings %", "+-", "without", "+-"])
	for land in LANDS:
		for setting: String in SETTINGS:
			var barred: Array[Dictionary] = []
			for i in FOUR_GAMES:
				barred.append({"styles": _four("schemer"), "seed": i, "land": land, "rules": SETTINGS[setting], "seat": i % CourtCore.SEATS})
			var results: Array[Dictionary] = _kept[["four", land, setting, "schemer"]]
			var without := _one_against_three(_scores(_play(barred)))
			print("%4.0f %-8s %14.1f %10.1f %5.1f %10.2f %5.2f %10.2f %5.2f" % ([land, setting, _mean(_watched(results, "backings"))]
				+ _rate(results, "unpaid", "backings") + _rate(results, "expected", "backings") + [without.ratio, without.error]))
