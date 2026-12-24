extends RefCounted
## Measures and prints what career_run.gd bred. A figure a+-b is the mean and standard deviation over runs.
## A life is judged by its first Career.LIFE seasons, and only lives begun early enough to have them within the game.

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const NewsRules = preload("res://scripts/rules/news_rules.gd")
const Old = preload("res://tests/evolve_measures.gd")
const Run = preload("res://tests/evolve_run.gd")

const SHOWN: Array[int] = [0, 60, 120]
const LAST := 2
const BAND_NAMES: Array[String] = ["take", "demand", "leave", "ask", "betray", "winter"]
const GOVERNOR_NAMES: Array[String] = ["fear", "trust", "look", "give"]
const CAUSES: Array[String] = ["beaten", "overrun", "struck", "home"]
const FATES: Array[String] = ["never settled", "served to the end", "turned on it", "thrown out", "killed on it"]
const GAMES := 20
## The last season in which a life that can be judged begins.
const JUDGED := Career.SEASONS - Career.LIFE
## Life by the season it began, up to the one before the next of these.
const BORN: Array[int] = [0, 1, 5, 10, 20, 40, 80, JUDGED + 1]
## Where numbers are looked at season by season, and where they should have settled if they ever do.
const EARLY := 60
const SETTLED := 100
const SPAN := 5  ## seasons either side of a peak that are near it
const DATES: Array[int] = [1, 3, 5, 7, 9, 11, 13, 15, 20, 25, 30, 40, 60, 100, 150, 200]
const LAGS: Array[int] = [2, 5, 10, 15, 20, 25, 30, 40, 50]
const HAPPENINGS := {"set out": "new", "die": "dead", "raids": "raid", "beaten": "beaten", "tributes": "paid", "grants": "land", "homes": "home"}
## Where a man is when an expedition comes back to the planet that asked for it.
const WHEREABOUTS: Array[String] = ["there still", "a voyage off", "further off", "on his land", "at home", "dead"]
const BARS := " ▁▂▃▄▅▆▇█"
## The ways the number of bands is settled: as the game does, with home knowing at once whatever is known anywhere, and with four
## for good, where another replaces a dead one after LATE seasons.
const WORLDS: Array[String] = ["evolved", "at once", "four"]
const LATE := 3
## A governor fears a band when he expects its raid to cost more than this; a region is ruined when its planets make less than RUINED.
const FEARS := 0.1
const RUINED := 0.5

var _jobs: Array[Dictionary] = []


class AtOnce:
	extends Career

	func _followers() -> int:
		for at in books.size():
			books[HOME][at] = ledgers[at].size()
		return super()


class Four:
	extends Career

	func _followers() -> int:
		var many := 4 if season == 0 else 0
		for i in range(history.size() - 1, -1, -1):
			if history[i][SEASON] < season - LATE:
				break
			many += int(history[i][SEASON] == season - LATE and history[i][WHAT] == "dead")
		return many


static func career_of(kind: String, from_seed: int) -> Career:
	return AtOnce.new(from_seed) if kind == "at once" else Four.new(from_seed) if kind == "four" else Career.new(from_seed)


func report(runs: Array[Dictionary]) -> void:
	var by := func(kind: String) -> Array: return runs.filter(func(run: Dictionary) -> bool: return run.kind == kind)
	var drift: Array = by.call("drift")
	var evolved: Array = by.call("evolved")
	for kind: String in ["drift"] + WORLDS:
		if not by.call(kind).is_empty():
			print("\nDIALS, %s (%d runs); (spread within a population); z from drift" % [kind, by.call(kind).size()])
			_dials(by.call(kind), drift, "bands", BAND_NAMES)
			_dials(by.call(kind), drift, "governors", GOVERNOR_NAMES)
	var jobs := {}
	for kind in WORLDS:
		if not by.call(kind).is_empty():
			jobs[kind] = _do(by.call(kind).map(func(run: Dictionary) -> Dictionary:
				return _job(run).merged({"tally": {}} if kind == "evolved" else {})))
		if kind != "evolved":
			jobs[kind + ", evolved"] = _do(evolved.map(func(run: Dictionary) -> Dictionary: return _job(run, kind)))
	_seasons(jobs.evolved)
	_single(evolved)
	_waves(jobs)
	_quiet(jobs)
	_careers(evolved, jobs)
	_births(jobs)
	_ventures(jobs)
	_expeditions(jobs)
	_books(jobs.evolved)
	_guards(evolved, jobs.evolved)
	_ways(evolved)
	_chronicle(evolved)


func _told(values: Array, form: String = "%.2f") -> String:
	return (form + "+-" + form) % [Old.mean(values), Old.deviation(values)]


func _style(style: PackedFloat64Array) -> String:
	return " ".join(Array(style).map(func(dial: float) -> String: return "%.2f" % dial))


func _mean_style(people: Array) -> PackedFloat64Array:
	return PackedFloat64Array(range(people[0].size()).map(func(dial: int) -> float:
		return Old.mean(people.map(func(style: PackedFloat64Array) -> float: return style[dial]))))


func _dials(runs: Array, drift: Array, who: String, names: Array[String]) -> void:
	for dial in names.size():
		var line := "  %-7s" % names[dial]
		var ends := func(of: Array, shown: int) -> Array: return of.map(func(run: Dictionary) -> float: return _mean_style(run[who][shown])[dial])
		for shown in SHOWN.size():
			line += "  gen %3d %s (%.2f)" % [SHOWN[shown], _told(ends.call(runs, shown)), Old.mean(runs.map(func(run: Dictionary) -> float:
				return Old.deviation(run[who][shown].map(func(style: PackedFloat64Array) -> float: return style[dial]))))]
		var own: Array = ends.call(runs, LAST)
		var other: Array = ends.call(drift, LAST)
		line += "  z %5.1f" % ((Old.mean(own) - Old.mean(other)) / sqrt(Old.deviation(own) ** 2 / own.size() + Old.deviation(other) ** 2 / other.size()))
		print(line + "  by run " + " ".join(own.map(func(value: float) -> String: return "%.2f" % value)) if runs != drift else line)


func _draw(people: Array, count: int, dice: RandomNumberGenerator) -> Array:
	return range(count).map(func(_i: int) -> PackedFloat64Array: return people[dice.randi_range(0, people.size() - 1)])


func _do(jobs: Array) -> Array[Dictionary]:
	_jobs.assign(jobs)
	Run.parallel(_watch, _jobs.size())
	return _jobs.duplicate()


func _job(run: Dictionary, world: String = run.kind, shown: int = LAST) -> Dictionary:
	return {"pool": run.bands[shown], "governors": run.governors[shown], "world": world}


## Plays "games" games in the job's "world" with "governors" and bands of the "pool", the first "barren" planets giving nobody
## land. With "one" given a band of that style sets out as well, in a season drawn for each game, and the game ends with
## its life. With "tally" given what is known is added up in it. Leaves "worlds", one a game, and "careers", a dictionary for each
## life that can be judged, or of "one".
func _watch(index: int) -> void:
	var job := _jobs[index]
	job.careers = []
	job.worlds = []
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([index, 7])
	for i in job.get("games", GAMES):
		var governors := _draw(job.governors, Career.planets, dice)
		for planet in job.get("barren", 0):
			governors[planet] = governors[planet].duplicate()
			governors[planet][Bots.GIVE] = -1.0
		var game := career_of(job.world, dice.randi())
		var starts := dice.randi_range(0, JUDGED)
		var bands := []
		var told := {"bands": PackedInt32Array(), "makes": PackedFloat64Array(), "land": PackedInt32Array(), "earned": PackedFloat64Array()}
		var one := Career.NOBODY
		while game.season < Career.SEASONS and (one == Career.NOBODY or (game.alive(one) and game.age(one) < Career.LIFE)):
			if job.has("one") and game.season == starts:
				one = game.set_out()
				bands.append(job.one)
			Bots.play_season(game, bands, governors, job.pool)
			note(game, told)
			if job.has("tally"):
				survey(game, job.tally)
		job.worlds.append(world(game, told))
		for band in ([one] if job.has("one") else range(game.force.size())):
			if game.deeds[band][0][0] <= JUDGED:
				job.careers.append(career(game, band))


## Adds a season to what is told of a game: the bands alive at its end, what a planet makes, planets with a protector.
static func note(game: Career, told: Dictionary) -> void:
	told.bands.append(game.out.size())
	told.makes.append(Old.mean(Array(game.output)))
	told.land.append(Array(game.holder).filter(func(band: int) -> bool: return band != Career.NOBODY).size())
	for planet in Career.planets:
		if game.holder[planet] != Career.NOBODY:
			told.earned.append(game.share[planet] * game.output[planet])


## What happened in a game: how often each of HAPPENINGS by season, and in all how often protectors were overrun and hired; the
## planet-seasons with a protector; raids tried on planets with one and without, and those won; what a planet kept in the
## mean, and what the first did. "gains" is what the lines about land told, "earned" what land brought its protectors.
static func world(game: Career, told: Dictionary) -> Dictionary:
	told.merge({"overrun": 0, "hired": 0, "guarded": 0, "tried on guard": 0, "won on guard": 0, "tried on open": 0, "won on open": 0,
		"raids at": Career._row(Career.planets, 0.0), "tributes at": Career._row(Career.planets, 0.0),
		"kept": Old.mean(Array(game.kept)), "first": game.kept[0], "gains": 0.0, "grants told": 0})
	for name: String in HAPPENINGS:
		var row := PackedInt32Array()
		row.resize(game.season)
		told[name] = row
	var held := {}
	for deed in game.history:
		for name: String in HAPPENINGS:
			if deed[1] == HAPPENINGS[name]:
				told[name][deed[0]] += 1
		if deed[1] in ["overrun", "hired"]:
			told[deed[1]] += 1
		if deed[1] in ["raid", "beaten"]:
			var on := " on guard" if held.has(deed[3]) else " on open"
			told["tried" + on] += 1
			told["won" + on] += int(deed[1] == "raid")
			told["raids at"][deed[3]] += 1.0
		elif deed[1] == "paid":
			told["tributes at"][deed[3]] += 1.0
		elif deed[1] == "land":
			held[deed[3]] = deed[2]
			told.gains += Career._gain(deed)
			told["grants told"] += 1
		elif deed[1] in ["turned", "dismissed", "dead"] and held.get(deed[3], Career.NOBODY) == deed[2]:
			held.erase(deed[3])
	told.merge({"great raids": 0, "great tributes": 0, "asked": 0, "known dead": 0, "known at home": 0, "sailed": 0, "met": 0, "struck": 0,
		"seasons roaming": 0, "seasons landed": 0, "met roaming": 0, "met landed": 0})
	for kind in WHEREABOUTS:
		told.merge({"asked " + kind: 0, "met " + kind: 0, "sailed " + kind: 0})
	for band in game.deeds.size():
		_pursued(game, band, told)
	for season: int in game.hunts:
		for hunt: Array in game.hunts[season]:
			if hunt.size() < 4:
				continue  # the game ended first
			var kind := _whereabouts(game, hunt[0], hunt[1], season)
			var sailed: bool = hunt[2][Career.WHAT] != "dead" and hunt[2][Career.PLACE] != Career.HOME
			told.asked += 1
			told["asked " + kind] += 1
			told["known dead"] += int(hunt[2][Career.WHAT] == "dead")
			told["known at home"] += int(hunt[2][Career.PLACE] == Career.HOME)
			told.sailed += int(sailed)
			told["sailed " + kind] += int(sailed)
			told.met += int(hunt[3])
			told["met " + kind] += int(hunt[3])
			told["met landed" if kind == "on his land" else "met roaming"] += int(hunt[3])
	told.guarded = Array(told.land).reduce(func(sum: int, one: int) -> int: return sum + one, 0)
	return told


## Where a band was as `season` began, seen from a planet: one of WHEREABOUTS.
static func _whereabouts(game: Career, band: int, from: int, season: int) -> String:
	var held := false
	var last: Array
	for line in game.deeds[band]:
		if line[Career.SEASON] >= season:
			break
		held = line[Career.WHAT] == "land" or (held and line[Career.WHAT] not in ["turned", "dismissed"])
		last = line
	if last[Career.WHAT] == "dead" or last[Career.PLACE] == Career.HOME:
		return "dead" if last[Career.WHAT] == "dead" else "at home"
	if held:
		return "on his land"
	var to: int = last[Career.PLACE]
	return "there still" if to == from else "a voyage off" if to in Career.voyages.near[from] else "further off"


## Adds how often a band was struck and did what brings expeditions, and the seasons it lived after the first of these, with land and without.
static func _pursued(game: Career, band: int, told: Dictionary) -> void:
	var held := false
	var wanted := -1  # the season up to which its life since is counted
	for line in game.deeds[band]:
		var what: String = line[Career.WHAT]
		if wanted >= 0:
			told["seasons landed" if held else "seasons roaming"] += line[Career.SEASON] - wanted
			wanted = line[Career.SEASON]
		if what == "dead":
			return
		held = what == "land" or (held and what not in ["turned", "dismissed"])
		told.struck += int(what == "struck")
		if what in ["raid", "paid", "betrayal"] and NewsRules.response_worth(line[Career.AMOUNT], Career.SPONSOR_LY):
			told["great tributes" if what == "paid" else "great raids"] += 1
			wanted = line[Career.SEASON]
	if wanted >= 0:
		told["seasons landed" if held else "seasons roaming"] += game.season - wanted


## The first Career.LIFE seasons of a band, read from the history, all seasons counted from the one it set out in ("born"): when
## it first got land (-1 never), what it had done by then, the order of its firsts, its fate (an index of FATES), its
## money, the season (-1 never) and cause of its death, of when it first "turned" on a planet, and how many seasons later it
## had land "again"; and the gains that lines about it "told" of.
static func career(game: Career, band: int) -> Dictionary:
	var born: int = game.deeds[band][0][0]
	var life := {"born": born, "land": -1, "raids": 0, "paid": 0, "homes": 0, "order": PackedStringArray(), "fate": 0, "score": game.score(band),
		"seasons": 0, "struck": 0, "tributes": 0, "dead": -1, "cause": "", "turned": -1, "again": -1, "told": 0.0}
	var since := 0
	var held := false
	var before := "new"
	for deed in game.deeds[band]:
		var what: String = deed[1]
		var age: int = deed[0] - born
		if age >= Career.LIFE:
			break
		if what == "dead":
			life.dead = age
			life.cause = before
			life.seasons += age - since if held else 0
			life.fate = 4 if held else life.fate
			return life
		before = what
		held = what == "land" or (held and what not in ["turned", "dismissed"])
		if what in ["raid", "home", "paid", "land", "turned", "dismissed"] and what not in life.order:
			life.order.append(what)
		life.told += Career._gain(deed)
		life.struck += int(what == "struck")
		life.tributes += int(what == "paid")
		if life.land < 0:
			life.raids += int(what in ["raid", "beaten"])
			life.paid += int(what == "paid")
			life.homes += int(what == "home")
		match what:
			"land":
				life.land = age if life.land < 0 else life.land
				since = age
				life.again = age - life.turned if life.turned >= 0 and life.again < 0 else life.again
				life.fate = maxi(life.fate, 1) if life.fate != 3 else 1
			"turned":
				life.fate = 2
				life.turned = age if life.turned < 0 else life.turned
				life.seasons += age - since
			"dismissed":
				life.fate = 3 if life.fate == 1 else life.fate
				life.seasons += age - since
	if held:
		life.seasons += mini(game.season - born, Career.LIFE) - since
	return life


func _of(careers: Array, key: String) -> Array:
	return careers.map(func(life: Dictionary) -> Variant: return life[key])


func _landed(careers: Array) -> Array:
	return careers.filter(func(life: Dictionary) -> bool: return life.land >= 0)


func _part(lives: Array, which: Callable) -> float:
	return float(lives.filter(which).size()) / maxi(lives.size(), 1)


func _all(jobs: Array, key: String) -> Array:
	var all := []
	for job: Dictionary in jobs:
		all.append_array(job[key])
	return all


## The mean over games of a row, over seasons `from` to before `to`.
func _over(worlds: Array, key: String, from: int, to: int) -> float:
	return Old.mean(worlds.map(func(world: Dictionary) -> float: return Old.mean(Array(world[key].slice(from, to)))))


func _seasons(jobs: Array) -> void:
	var worlds := _all(jobs, "worlds")
	print("\nBY SEASON, mean of %d games of the evolved: living bands (a mark each half band), and in a season how many set out, die," % worlds.size())
	print("raid, are beaten, are paid, get land and go home; planets with a protector and what a planet makes")
	var names: Array[String] = ["set out", "die", "raids", "beaten", "tributes", "grants", "homes", "land", "makes"]
	print("  seasons  bands " + "".join(names.map(func(name: String) -> String: return "%9s" % name)))
	var from := 0
	while from < Career.SEASONS:
		var to := from + (1 if from < 4 else 2 if from < 20 else 5 if from < 40 else 20)
		var bands := _over(worlds, "bands", from, to)
		print("  %3d-%-3d %6.1f " % [from + 1, to, bands] + "".join(names.map(func(name: String) -> String:
			return "%9.2f" % _over(worlds, name, from, to))) + "  " + "#".repeat(roundi(2.0 * bands)))
		from = to
	print("  the cap of %d bands was reached in %d of %d games; the most ever alive %d; bands that ever set out, a game %.0f" % [Career.MOST,
		worlds.filter(func(world: Dictionary) -> bool: return Array(world.bands).max() >= Career.MOST).size(), worlds.size(),
		worlds.map(func(world: Dictionary) -> int: return Array(world.bands).max()).max(), _over(worlds, "set out", 0, Career.SEASONS) * Career.SEASONS])


## One mark for each two seasons.
func _bars(row: Array, most: float) -> String:
	return "".join(range(0, row.size(), 2).map(func(i: int) -> String:
		return BARS[clampi(ceili((row[i] + row[i + 1]) / 2.0 / most * 8.0), 0, 8)]))


func _single(evolved: Array) -> void:
	print("\nSINGLE GAMES of the evolved, a mark for two seasons: living bands (full at the most), what a planet makes (full at 1), land held")
	print("(full at %d)" % Career.planets)
	for from_seed in 2 * mini(evolved.size(), 6):
		var told := {"bands": PackedInt32Array(), "makes": PackedFloat64Array(), "land": PackedInt32Array(), "earned": PackedFloat64Array()}
		_game(evolved, from_seed, told)
		var most: int = Array(told.bands).max()
		print("  game %-2d bands %3d |%s|" % [from_seed, most, _bars(Array(told.bands), most)])
		print("          makes     |%s|" % _bars(Array(told.makes), 1.0))
		print("          land      |%s|" % _bars(Array(told.land), Career.planets))


## How far numbers a season apart by LAGS go together in one game, from season `from` on.
func _echo(row: Array, lag: int) -> float:
	var mean := Old.mean(row)
	var both := 0.0
	var own := 0.0
	for i in row.size():
		own += (row[i] - mean) ** 2
		both += (row[i] - mean) * (row[i + lag] - mean) if i + lag < row.size() else 0.0
	return both / own * row.size() / (row.size() - lag) if own > 0.0 else 0.0


## Is there a peak, do numbers settle, do they come in waves, and when is land granted?
func _waves(jobs: Dictionary) -> void:
	print("\nRISE, FALL AND WAVES. 'x, evolved' are the styles of 'evolved' in the other world. The mean number of living bands by season:")
	print("  %-18s" % "" + "".join(DATES.map(func(date: int) -> String: return "%6d" % date)))
	for kind: String in jobs:
		var worlds := _all(jobs[kind], "worlds")
		print("  %-18s" % kind + "".join(DATES.map(func(date: int) -> String: return "%6.1f" % _over(worlds, "bands", date - 1, date))))
	print("  game by game: the most bands alive in the first %d seasons, and to compare in the last %d; later: from season %d on; swing: the" % [
		EARLY, EARLY, SETTLED + 1])
	print("  deviation of numbers over their mean, inside one game; by chance alone about 1 / sqrt(mean)")
	print("  %-18s" % "" + "".join(["peak", "in season", "last peak", "later mean", "swing %d-%d" % [51, 125], "swing %d-200" % 126, "makes later", "land later",
		"raids later"].map(func(name: String) -> String: return " %-13s" % name)))
	for kind: String in jobs:
		var line := "  %-18s" % kind
		var by := func(which: Callable, form: String) -> String: return " %-13s" % _told(jobs[kind].map(func(job: Dictionary) -> float:
			return Old.mean(job.worlds.map(which))), form)
		var peak := func(world: Dictionary) -> int: return Array(world.bands).slice(0, EARLY).max()
		var later := func(world: Dictionary) -> float: return Old.mean(Array(world.bands).slice(SETTLED))
		var swing := func(world: Dictionary, from: int, to: int) -> float:
			var row := Array(world.bands).slice(from, to)
			return Old.deviation(row) / Old.mean(row)
		line += by.call(peak, "%.1f")
		line += by.call(func(world: Dictionary) -> float: return Array(world.bands).find(peak.call(world)) + 1.0, "%.0f")
		line += by.call(func(world: Dictionary) -> int: return Array(world.bands).slice(-EARLY).max(), "%.1f")
		line += by.call(later, "%.1f")
		line += by.call(func(world: Dictionary) -> float: return swing.call(world, 50, 125), "%.2f")
		line += by.call(func(world: Dictionary) -> float: return swing.call(world, 125, 200), "%.2f")
		for name: String in ["makes", "land", "raids"]:
			line += by.call(func(world: Dictionary) -> float: return Old.mean(Array(world[name].slice(SETTLED))), "%.2f")
		print(line)
	print("  how alike the numbers of one game are this many seasons apart, from season %d on (waves: below 0, then well above 0 again):" % (EARLY + 1))
	print("  %-18s" % "" + "".join(LAGS.map(func(lag: int) -> String: return "%7d" % lag)))
	for kind: String in jobs:
		var worlds := _all(jobs[kind], "worlds")
		print("  %-18s" % kind + "".join(LAGS.map(func(lag: int) -> String: return "%+7.2f" % Old.mean(worlds.map(func(world: Dictionary) -> float:
			return _echo(Array(world.bands).slice(EARLY), lag))))))
	print("  land: grants within %d seasons of the first peak as a share of all in the game, and the share of seasons that is; grants a season" % SPAN)
	print("  then and otherwise; grants a season in the fifth of a game's seasons with most bands, and in the other four")
	for kind: String in jobs:
		var near := []
		var span := []
		var crowded := [0.0, 0.0]
		for world: Dictionary in _all(jobs[kind], "worlds"):
			var bands := Array(world.bands)
			var top := bands.find(bands.slice(0, EARLY).max())
			var from := maxi(top - SPAN, 0)
			near.append(_sum(Array(world.grants).slice(from, top + SPAN + 1)))
			span.append([_sum(Array(world.grants)), top + SPAN + 1 - from])
			var order := range(bands.size())
			order.sort_custom(func(a: int, b: int) -> bool: return bands[a] > bands[b] or (bands[a] == bands[b] and a < b))
			for i in order.size():
				crowded[int(i >= order.size() / 5)] += float(world.grants[order[i]])
		var games := float(near.size())
		var grants := _sum(_col(span, 0))
		var seasons := _sum(_col(span, 1))
		print("  %-18s %3.0f%% in %2.0f%% of the seasons; %.2f and %.2f; %.2f and %.2f" % [kind, 100.0 * _sum(near) / maxf(grants, 1.0),
			100.0 * seasons / games / Career.SEASONS, _sum(near) / seasons, (grants - _sum(near)) / (games * Career.SEASONS - seasons),
			crowded[0] / games / (Career.SEASONS / 5), crowded[1] / games / (Career.SEASONS * 4 / 5)])


## Runs of seasons in which nobody sets out.
func _quiet(jobs: Dictionary) -> void:
	print("\nQUIET SPELLS, seasons on end in which nobody sets out: the longest of a game (mean, median, the longest of all), the share of games with one")
	print("above 20 and above 50, the share of all seasons spent in spells above 20, and the seasons in which nobody was alive")
	for kind: String in jobs:
		var longest := []
		var within := 0
		var empty := 0
		var worlds := _all(jobs[kind], "worlds")
		for world: Dictionary in worlds:
			var spells := [0]
			for many: int in world["set out"]:
				if many > 0:
					spells.append(0)
				else:
					spells[-1] += 1
			longest.append(spells.max())
			within += int(_sum(spells.filter(func(spell: int) -> bool: return spell > 20)))
			empty += Array(world.bands).count(0)
		var above := func(many: int) -> float: return 100.0 * longest.filter(func(spell: int) -> bool: return spell > many).size() / longest.size()
		print("  %-18s mean %5.1f, median %3.0f, most %3d; above 20 %3.0f%%, above 50 %3.0f%%; in them %4.1f%% of seasons; nobody alive %4.1f%%" % [kind,
			Old.mean(longest), _median(longest), longest.max(), above.call(20), above.call(50), 100.0 * within / worlds.size() / Career.SEASONS,
			100.0 * empty / worlds.size() / Career.SEASONS])


func _expeditions(jobs: Dictionary) -> void:
	print("\nEXPEDITIONS, a game: great raids and tributes, which ask for one; those that came back in time to be told of; of these, not sent on as")
	print("he was known to be dead or at home, sailed, met him, struck him, and came too late, as a part of those that sailed")
	var names: Array[String] = ["great raids", "great tributes", "asked", "known dead", "known at home", "sailed", "met", "struck"]
	print("  %-18s" % "" + "".join((names + ["too late"]).map(func(name: String) -> String: return "%15s" % name)))
	for kind: String in jobs:
		var worlds := _all(jobs[kind], "worlds")
		var line := "  %-18s" % kind + "".join(names.map(func(name: String) -> String: return "%15.1f" % Old.mean(_of(worlds, name))))
		print(line + "%14.0f%%" % (100.0 - 100.0 * _sum(_of(worlds, "met")) / maxf(_sum(_of(worlds, "sailed")), 1.0)))
	print("  by where he was when it was back, seen from the planet that asked: share of all asked, and of these sailed and met")
	print("  %-18s" % "" + "".join(WHEREABOUTS.map(func(name: String) -> String: return "%20s" % name)))
	for kind: String in jobs:
		var worlds := _all(jobs[kind], "worlds")
		var asked := _sum(_of(worlds, "asked"))
		print("  %-18s" % kind + "".join(WHEREABOUTS.map(func(name: String) -> String:
			var here := _sum(_of(worlds, "asked " + name))
			return "%20s" % ("%.0f%%: %.0f%%, %.0f%%" % [100.0 * here / asked, 100.0 * _sum(_of(worlds, "sailed " + name)) / maxf(here, 1.0),
				100.0 * _sum(_of(worlds, "met " + name)) / maxf(here, 1.0)]))))
	print("  bands that have ever brought one on themselves: how often one meets them in 100 seasons with land and in 100 without")
	for kind: String in jobs:
		var worlds := _all(jobs[kind], "worlds")
		print("  %-18s" % kind + " and ".join(["landed", "roaming"].map(func(state: String) -> String:
			return "%.1f" % (100.0 * _sum(_of(worlds, "met " + state)) / maxf(_sum(_of(worlds, "seasons " + state)), 1.0)))))


func _col(rows: Array, column: int) -> Array:
	return rows.map(func(row: Array) -> float: return row[column])


func _sum(row: Array) -> float:
	return row.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0)


func _careers(evolved: Array, jobs: Dictionary) -> void:
	print("\nCAREERS: lives of up to %d seasons; the first five of bands that got land, up to their first" % Career.LIFE)
	print("%-18s" % "" + "".join(["get land", "age", "raids by", "tributes by", "homes by", "on land", "tributes", "struck", "die", "money"].map(
		func(name: String) -> String: return " %-11s" % name)) + " " + " / ".join(FATES))
	var shown := {"random": _do(evolved.map(func(run: Dictionary) -> Dictionary: return _job(run, "evolved", 0))),
		"middle": _do(evolved.map(func(run: Dictionary) -> Dictionary: return _job(run, "evolved", 1)))}.merged(jobs)
	for kind: String in shown:
		var line := "%-18s %-11s" % [kind, _told(shown[kind].map(func(job: Dictionary) -> float: return float(_landed(job.careers).size()) / job.careers.size()))]
		for key: String in ["land", "raids", "paid", "homes", "seasons", "tributes", "struck", "dead", "score"]:
			line += " %-11s" % _told(shown[kind].map(func(job: Dictionary) -> float:
				if key == "dead":
					return _part(job.careers, func(life: Dictionary) -> bool: return life.dead >= 0)
				var lives: Array = _landed(job.careers) if key in ["land", "raids", "paid", "homes", "seasons"] else job.careers
				return Old.mean(_of(lives, key))), "%.2f" if key in ["dead", "score"] else "%.1f")
		print(line + " " + " / ".join(range(FATES.size()).map(func(fate: int) -> String: return _told(shown[kind].map(func(job: Dictionary) -> float:
			return float(_of(job.careers, "fate").count(fate)) / job.careers.size())))))
	_orders("evolved", jobs.evolved)


## What a life was worth by the season it began.
func _births(jobs: Dictionary) -> void:
	for kind: String in jobs:
		print("\nLIVES by the season they began, %s: lives a game, money (standard error, by game) and the median, share that die within %d seasons" % [
			kind, Career.LIFE])
		print("and at what age, of what (%s), share that get land and at what age" % " / ".join(CAUSES))
		for i in BORN.size() - 1:
			var games := []
			var lives := []
			for job: Dictionary in jobs[kind]:
				var before := INF
				for life: Dictionary in job.careers:
					if life.born < before:
						games.append([])
					before = life.born
					if life.born >= BORN[i] and life.born < BORN[i + 1]:
						games[-1].append(life.score)
						lives.append(life)
			if lives.is_empty():
				continue
			var means := games.filter(func(game: Array) -> bool: return not game.is_empty()).map(func(game: Array) -> float: return Old.mean(game))
			var dead := lives.filter(func(life: Dictionary) -> bool: return life.dead >= 0)
			print("  seasons %3d-%-3d %6.1f lives  %5.2f (%.2f) median %5.2f  die %3.0f%% at %2.0f (%s)  land %3.0f%% at %2.0f" % [BORN[i] + 1, BORN[i + 1],
				float(lives.size()) / games.size(), Old.mean(_of(lives, "score")), Old.deviation(means) / sqrt(means.size()), _median(_of(lives, "score")),
				100.0 * dead.size() / lives.size(), _median(_of(dead, "dead")) + 1.0,
				" / ".join(CAUSES.map(func(cause: String) -> String: return "%.0f%%" % (100.0 * _of(dead, "cause").count(cause) / maxi(dead.size(), 1)))),
				100.0 * _landed(lives).size() / lives.size(), _median(_of(_landed(lives), "land")) + 1.0])


func _median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	values.sort()
	return values[values.size() / 2]


## What the lines home goes by tell of, and what came of it.
func _ventures(jobs: Dictionary) -> void:
	print("\nWHAT A VENTURE IS WORTH by the lines people set out on, and in truth, a band; an outfit costs %.3f. 'Of those who gained': a band of" % Career.OUTFIT)
	print("whom any gain is told, which is all that is spoken of at home; 'of all': the silent and the dead counted too. A grant: what its")
	print("line counts for and what land then brought its holder, by the grant, before new crew")
	for kind: String in jobs:
		var by := func(which: Callable) -> String: return _told(jobs[kind].map(which))
		print("  %-18s told, of those who gained %-11s of all %-11s true %-11s worth more than an outfit %-11s a grant told %-11s true %s" % [kind,
			by.call(func(job: Dictionary) -> float: return Old.mean(_of(job.careers, "told").filter(func(told: float) -> bool: return told > 0.0))),
			by.call(func(job: Dictionary) -> float: return Old.mean(_of(job.careers, "told"))),
			by.call(func(job: Dictionary) -> float: return Old.mean(_of(job.careers, "score"))),
			by.call(func(job: Dictionary) -> float: return _part(job.careers, func(life: Dictionary) -> bool: return life.score > Career.OUTFIT)),
			by.call(func(job: Dictionary) -> float: return _sum(_of(job.worlds, "gains")) / maxf(_sum(_of(job.worlds, "grants told")), 1.0)),
			by.call(func(job: Dictionary) -> float: return _sum(job.worlds.map(func(world: Dictionary) -> float: return _sum(Array(world.earned)))) / maxf(
				_sum(_of(job.worlds, "grants told")), 1.0))])


static func _add(tally: Dictionary, key: String, value: float) -> void:
	var old: Array = tally.get(key, [0.0, 0])
	tally[key] = [old[0] + value, old[1] + 1]


## Adds to `tally` a sum and a count for what the places know at a season's end. "age": how old the newest known line about another
## planet is, by whether it is one "voyage" away or "further", or at "home"; "late": how much older than the newest there is. Of the living bands, over
## all pairs of governors, "one fears": one does and the other does not, and "both"; "dead": the part of all he fears that is
## dead men. By whether the planets a voyage away are ruined: how "late" its news is, what it makes, and the raids tried on it.
## By planet: what it "makes", whether it is "held", how "late" home's news of it is, and what it "knows" of the others.
static func survey(game: Career, tally: Dictionary) -> void:
	var feared := {}
	for at in range(Career.HOME, Career.planets):
		var late := 0.0
		for planet in Career.planets:
			var where := "home" if at == Career.HOME else "voyage" if planet in Career.voyages.near[at] else "further"
			var gap: int = game.ledgers[planet][-1][0] - game.newest(at, planet)[0]
			if planet != at:
				_add(tally, "age " + where, game.season - game.newest(at, planet)[0])
				_add(tally, "late " + where, gap)
				_add(tally, "%s %d" % ["late" if at == Career.HOME else "knows", planet if at == Career.HOME else at], gap)
				late += float(gap) / (Career.planets - 1)
		if at == Career.HOME:
			continue
		var alive := 0.0
		var all := 0.0
		var names := 0
		for who: int in game.minds(at):
			var fear := game.opinion(at, who)[0]
			all += fear
			names += int(fear > FEARS)
			if game.alive(who):
				alive += fear
				feared[who] = feared.get(who, 0) + int(fear > FEARS)
		if all > 1e-9:
			_add(tally, "dead", 1.0 - alive / all)
		_add(tally, "names feared", names)
		_add(tally, "makes %d" % at, game.output[at])
		_add(tally, "held %d" % at, float(game.holder[at] != Career.NOBODY))
		var near := " ruined" if Old.mean(Array(Career.voyages.near[at]).map(func(planet: int) -> float: return game.output[planet])) < RUINED else " whole"
		_add(tally, "late" + near, late)
		_add(tally, "makes" + near, game.output[at])
		tally["now %d" % at] = near
	for i in range(game.history.size() - 1, -1, -1):
		var deed := game.history[i]
		if deed[0] < game.season - 1:
			break
		if deed[1] in ["raid", "beaten"] and game.season > 1:
			_add(tally, "raids" + tally["then %d" % deed[3]], 1.0)
	for planet in Career.planets:
		if game.season > 1:
			_add(tally, "seasons" + tally["then %d" % planet], 1.0)
		tally["then %d" % planet] = tally["now %d" % planet]
	for who in game.out:
		var pairs := Career.planets * (Career.planets - 1) / 2.0
		var by: int = feared.get(who, 0)
		_add(tally, "one fears", by * (Career.planets - by) / pairs)
		_add(tally, "both", by * (by - 1) / 2.0 / pairs)


func _books(jobs: Array) -> void:
	print("\nBOOKS of the evolved at each season's end. Seasons between the newest line a place has about another planet and now (age),")
	print("and between it and the newest there is (late), by whether it is one voyage away, and for home. A governor fears a band above %.1f" % FEARS)
	tell_books(jobs.map(func(job: Dictionary) -> Dictionary: return job.tally))
	_worlds(jobs)


## What becomes of each planet, by its way home.
func _worlds(jobs: Array) -> void:
	print("\nWORLDS: light-years and voyages' stops on the way home, planets a voyage away; raids tried and tributes in 100 seasons; share of seasons")
	print("with a protector; what it makes; how much older than the newest home's news of it is, and its of the others")
	for planet in Career.planets:
		var stops := 0
		var at := Career.voyages.homeward[planet]
		while at != Career.HOME:
			stops += 1
			at = Career.voyages.homeward[at]
		var line := "  %-16s %5.1f %d %2d" % [Career.voyages.names[planet], Career.voyages.home_ly[planet], stops, Career.voyages.near[planet].size()]
		for what: String in ["raids", "tributes"]:
			line += "  %-11s" % _told(jobs.map(func(job: Dictionary) -> float: return 100.0 * Old.mean(job.worlds.map(
				func(world: Dictionary) -> int: return world[what + " at"][planet])) / Career.SEASONS), "%.1f")
		for what: String in ["held", "makes", "late", "knows"]:
			line += "  %-11s" % _told(jobs.map(func(job: Dictionary) -> float:
				var sum: Array = job.tally["%s %d" % [what, planet]]
				return sum[0] / sum[1]), "%.2f" if what in ["held", "makes"] else "%.1f")
		print(line)


func tell_books(tallies: Array) -> void:
	var shown := func(key: String, form: String = "%.2f") -> String: return _told(tallies.map(func(tally: Dictionary) -> float:
		return tally[key][0] / tally[key][1] if tally.has(key) else 0.0), form)
	print("  %-6s" % "" + "".join(["one voyage", "further", "home"].map(func(name: String) -> String: return " %-12s" % name)))
	for what: String in ["age", "late"]:
		print("  %-6s" % what + "".join(["voyage", "further", "home"].map(func(where: String) -> String: return " %-12s" % shown.call(what + " " + where, "%.1f"))))
	print("  of a living band one of two governors fears it and the other not %s, both do %s" % [shown.call("one fears"), shown.call("both")])
	print("  of what a governor fears %s is dead men; he fears %s names" % [shown.call("dead"), shown.call("names feared", "%.1f")])
	for near: String in [" ruined", " whole"]:
		print("  neighbours %-7s news late %s, makes %s, raids tried in 100 seasons %s" % [near, shown.call("late" + near), shown.call("makes" + near),
			_told(tallies.map(func(tally: Dictionary) -> float:
				return 100.0 * tally["raids" + near][1] / tally["seasons" + near][1] if tally.has("raids" + near) else 0.0), "%.1f")])


## Raids on planets with a protector and without, and whether planets are better off for having one: the evolved as they are,
## with one planet that gives nobody land, and with all.
func _guards(evolved: Array, as_they_are: Array) -> void:
	print("\nGUARDS: raids tried in 100 seasons of a planet and the share won, with a protector and without; what befell protectors, a game")
	var jobs: Array[Dictionary] = []
	var rate := func(over: Callable) -> String: return _told(jobs.map(func(job: Dictionary) -> float: return over.call(func(key: String) -> float:
		return Old.mean(_of(job.worlds, key)))))
	var all := float(Career.planets * Career.SEASONS)
	var kept := []
	for barren: int in [0, 1, Career.planets]:
		# in place, as `rate` holds this very list
		jobs.assign(as_they_are if barren == 0 else _do(evolved.map(func(run: Dictionary) -> Dictionary:
			return _job(run).merged({"barren": barren}))))
		kept.append("  %-28s %-13s %-13s %-13s" % [["as they are", "the first gives no land", "none gives land"][barren if barren < 2 else 2],
			rate.call(func(of: Callable) -> float: return of.call("first")), rate.call(func(of: Callable) -> float: return of.call("kept")),
			rate.call(func(of: Callable) -> float: return of.call("guarded") / all)])
		if barren > 0:
			continue
		print("  guarded %s of the time; tried on guarded %s, on open %s; won on guarded %s, on open %s" % [
			rate.call(func(of: Callable) -> float: return of.call("guarded") / all),
			rate.call(func(of: Callable) -> float: return 100.0 * of.call("tried on guard") / of.call("guarded")),
			rate.call(func(of: Callable) -> float: return 100.0 * of.call("tried on open") / (all - of.call("guarded"))),
			rate.call(func(of: Callable) -> float: return of.call("won on guard") / of.call("tried on guard")),
			rate.call(func(of: Callable) -> float: return of.call("won on open") / of.call("tried on open"))])
		print("  tried a game on guarded %s, on open %s; protectors overrun %s, who hired new crew %s" % ["tried on guard", "tried on open",
			"overrun", "hired"].map(func(key: String) -> String: return rate.call(func(of: Callable) -> float: return of.call(key))))
	print("  %-28s %-13s %-13s %-13s" % ["a planet kept in a game", "the first", "mean", "guarded"])
	for line: String in kept:
		print(line)


## In what order the bands that got land did things for the first time, all runs together.
func _orders(kind: String, jobs: Array) -> void:
	var orders := {}
	var total := 0
	for job: Dictionary in jobs:
		for life: Dictionary in _landed(job.careers):
			var order := " > ".join(life.order.slice(0, life.order.find("land") + 1))
			orders[order] = orders.get(order, 0) + 1
			total += 1
	var names := orders.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return orders[a] > orders[b])
	print("\nTHE ORDER OF FIRSTS up to land, %s: %d bands got it" % [kind, total])
	for order: String in names.slice(0, 5):
		print("  %4.1f%%  %s" % [100.0 * orders[order] / total, order])


## The same band as extorter for life (it asks for all of the output, which nobody gives), as faithful settler and as traitor,
## at the price it evolved and at .15: one more among a run's evolved bands, setting out in any season, then all alike.
func _ways(evolved: Array) -> void:
	print("\nEXTORTER, SETTLER, TRAITOR: money of the same band in a life (share that got land); a traitor turns after 5 seasons on average")
	var ways := {"extorter": [2.0, 0.0], "settler, own price": [0.0, 0.0], "traitor, own price": [0.0, 1.0], "settler asks .15": [0.3, 0.0],
		"traitor asks .15": [0.3, 1.0]}
	print("  %-22s" % "" + "".join(ways.keys().map(func(way: String) -> String: return " %-20s" % way)))
	for alike: bool in [false, true]:
		var line := "  %-22s" % ("all alike" if alike else "one more")
		var traitors := []
		for way: Array in ways.values():
			var jobs := _do(evolved.map(func(run: Dictionary) -> Dictionary:
				var style := _mean_style(run.bands[LAST])
				style[Bots.ASK] = way[0] if way[0] > 0.0 else style[Bots.ASK]
				style[Bots.BETRAY] = way[1]
				# where all are alike a few games have hundreds of lives
				return _job(run).merged({"pool": [style], "games": GAMES / 4} if alike else {"one": style, "games": 3 * GAMES}, true)))
			if way == ways["traitor, own price"]:
				traitors = jobs
			line += " %-20s" % ("%s (%.2f)" % [_told(jobs.map(func(job: Dictionary) -> float: return Old.mean(_of(job.careers, "score")))),
				Old.mean(jobs.map(func(job: Dictionary) -> float: return float(_landed(job.careers).size()) / job.careers.size()))])
		print(line)
		print("  %-22s traitors who had land again %s, seasons until then %s" % ["", _again(traitors, false), _again(traitors, true)])


func _again(jobs: Array, when: bool) -> String:
	return _told(jobs.map(func(job: Dictionary) -> float:
		var turned: Array = job.careers.filter(func(life: Dictionary) -> bool: return life.turned >= 0)
		var again := turned.filter(func(life: Dictionary) -> bool: return life.again >= 0)
		return Old.mean(_of(again, "again")) if when else float(again.size()) / maxi(turned.size(), 1)))


const STRANDED := "cannot pay for the fuel to go out again, and breaks up."
const TELLING := {
	"raid": "raids %s and destroys or carries off %d%% of a season's output.",
	"beaten": "is beaten off at %s and loses a quarter of its crew.",
	"refused": "demands tribute of %s and is refused.",
	"paid": "is paid %d%% of a season's output by %s to go away.",
	"land": "is given land on %s, with %d%% of all it makes, to keep others out.",
	"defended": "drives another band off from %s.",
	"overrun": "fails to keep raiders off %s and loses a quarter of its crew.",
	"hired": "on %s takes on new crew for %d%% of a season's output.",
	"turned": "turns on %s, which had given it land.",
	"betrayal": "sacks %s from inside: %d%% of the output is gone.",
	"dismissed": "is told by %s that it is no longer needed, and loses its land.",
	"struck": "is caught near %s by an expedition: half the crew dead, the loot taken back.",
	"dead": "is wiped out near %s.",
}


## The median settler by the season of his life he first got land, of all judged bands in GAMES games shared out over the runs.
func _chronicle(evolved: Array) -> void:
	var settlers := []
	for from_seed in GAMES:
		var game := _game(evolved, from_seed)
		for band in game.force.size():
			var life := career(game, band)
			if life.land >= 0 and life.born <= JUDGED:
				settlers.append([life.land, from_seed, band])
	settlers.sort()
	var median: Array = settlers[settlers.size() / 2]
	print("\nA CAREER (game %d, band %d): the median of %d settlers by season of land" % [median[1], median[2], settlers.size()])
	tell(_game(evolved, median[1]), median[2], TELLING, func(text: String) -> void: print(text))


func _game(evolved: Array, from_seed: int, told: Dictionary = {}) -> Career:
	var run: Dictionary = evolved[from_seed % evolved.size()]
	var dice := RandomNumberGenerator.new()
	dice.seed = from_seed
	var game := Career.new(from_seed)
	var bands := []
	var governors := _draw(run.governors[LAST], Career.planets, dice)
	while game.season < Career.SEASONS:
		Bots.play_season(game, bands, governors, run.bands[LAST])
		if not told.is_empty():
			note(game, told)
	return game


static func sentence(deed: Array, telling: Dictionary) -> String:
	var words: Array = [Career.voyages.names[deed[3]]]
	if telling[deed[1]].contains("%d"):
		words.insert(0 if deed[1] == "paid" else 1, roundi(100 * deed[4]))
	return telling[deed[1]] % words


## The life of a band, by `telling`, a sentence for each kind of deed.
static func tell(game: Career, band: int, telling: Dictionary, say: Callable) -> void:
	for deed in game.deeds[band]:
		var what: String = deed[1]
		if what == "gone":
			continue
		if what == "new":
			say.call("  Season %d: sets out." % (deed[0] + 1))
			continue
		if what == "home":
			say.call("  Season %d: goes home with loot worth %d%% of a season's output; crew and fuel cost %d%%." % [
				deed[0] + 1, roundi(100 * deed[4]), roundi(100 * deed[5])])
			continue
		if what == "dead" and deed[3] == Career.HOME:
			say.call("  Season %d: %s" % [deed[0] + 1, STRANDED])
		else:
			say.call("  Season %d: %s" % [deed[0] + 1, sentence(deed, telling)])
		if what == "dead":
			say.call("  It had put by %.2f seasons of a planet's output, and %.2f was lost with it." % [deed[4], deed[5]])
			return
	var ending := "holding land on %s" % Career.voyages.names[game.land[band]] if game.land[band] != Career.NOBODY else "without land"
	say.call("  After %d seasons it is %s, and worth %.2f seasons of a planet's output." % [game.season, ending, game.score(band)])
