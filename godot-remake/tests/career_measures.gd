extends RefCounted
## Measures and prints what career_run.gd bred. A figure a+-b is the mean and standard deviation over runs.

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Old = preload("res://tests/evolve_measures.gd")
const Run = preload("res://tests/evolve_run.gd")

const SHOWN: Array[int] = [0, 60, 120]
const LAST := 2
const BAND_NAMES: Array[String] = ["take", "demand", "leave", "ask", "betray", "winter"]
const GOVERNOR_NAMES: Array[String] = ["fear", "trust", "look", "give"]
const CAUSES: Array[String] = ["beaten", "overrun", "struck", "home"]
const FATES: Array[String] = ["never settled", "served to the end", "turned on it", "thrown out", "killed on it"]
const GAMES := 100
const TEST_GAMES := 50
## The share of the output the fixed band of the direct test asks for.
const PLAIN_ASK := 0.1
const TAKES: Array[float] = [0.0, 0.1, 0.18, 0.4, 1.0]
const RANDOMS := 100
const SCREEN_GAMES := 24
const FINAL_GAMES := 80
const FINALISTS := 4
const SURE := 2.0
## A governor fears a band when he expects its raid to cost more than this; a region is ruined when its planets make less than RUINED.
const FEARS := 0.1
const RUINED := 0.5

var _jobs: Array[Dictionary] = []


## The bands of a game, watched: how many of their trips were wasted, to a planet that made less than three quarters of what they
## knew or had a guard they did not know of. With `truth` every place knows every ledger to the end before each visit.
class Watch:
	extends RefCounted
	var styles: Array
	var governors: Array
	var truth: bool
	var wasted := 0

	func _init(of: Array, under: Array, by_truth: bool) -> void:
		styles = of
		governors = under
		truth = by_truth

	func act(game: Career, band: int) -> void:
		var landed := game.land[band] != Career.NOBODY
		if truth:
			for book in game.books:
				for at in book.size():
					book[at] = game.ledgers[at].size()
		var known := range(Career.PLANETS).map(func(planet: int) -> Array: return game.newest(game.place[band], planet))
		var output := game.output.duplicate()
		var holder := game.holder.duplicate()
		var since := game.history.size()
		Bots.act(game, band, styles, governors)
		var deed: Array = game.history[since] if game.history.size() > since else [0, "", band, Career.HOME]
		if landed or deed[3] == Career.HOME:
			return
		var line: Array = known[deed[3]]
		wasted += int(output[deed[3]] < 0.75 * line[Career.MAKES] or (holder[deed[3]] != Career.NOBODY and line[Career.GUARD_NAME] == Career.NOBODY))


## A career in which the word of whoever has the first seat is held at `word`, whatever he does.
class Held:
	extends Career
	var word: float

	func opinion(at: int, who: int) -> PackedFloat64Array:
		return [super(at, who)[0], word if who == names[0] else super(at, who)[1]]


func report(runs: Array[Dictionary]) -> void:
	var by := func(kind: String) -> Array: return runs.filter(func(run: Dictionary) -> bool: return run.kind == kind)
	var drift: Array = by.call("drift")
	var evolved: Array = by.call("evolved")
	for kind: String in ["drift", "evolved", "unpaid"]:
		print("\nDIALS, %s (%d runs); (spread within a population); z from drift" % [kind, by.call(kind).size()])
		_dials(by.call(kind), drift, "bands", BAND_NAMES)
		_dials(by.call(kind), drift, "governors", GOVERNOR_NAMES)
	_careers(evolved, by.call("unpaid"))
	_lives(evolved, by.call("unpaid"))
	_news(evolved)
	_books(evolved)
	_guards(evolved)
	_direct(evolved)
	_ways(evolved, by.call("unpaid"))
	_runaway(evolved, "bands")
	_runaway(evolved, "governors")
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


## Plays "games" games of the job's "governors" and "rivals", with the style "one" in seat 0 if there is one, his word held
## at "word" if that is given, and with the first "barren" planets giving nobody land. With "tally" given what is known is added up in it.
## Leaves "careers", a dictionary a band and game (only of "one" if there is one), and "worlds", one a game. With "truth" given the bands are watched.
func _watch(index: int) -> void:
	var job := _jobs[index]
	job.careers = []
	job.worlds = []
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([index, 7])
	for i in job.get("games", GAMES):
		var bands: Array = [job.one] if job.has("one") else []
		bands.append_array(_draw(job.rivals, job.get("seats", 4) - bands.size(), dice))
		var governors := _draw(job.governors, Career.PLANETS, dice)
		for planet in job.get("barren", 0):
			governors[planet] = governors[planet].duplicate()
			governors[planet][Bots.GIVE] = -1.0
		var game := Held.new(dice.randi(), bands.size()) if job.has("word") else Career.new(dice.randi(), bands.size())
		if job.has("word"):
			game.word = job.word
		var watch := Watch.new(bands, governors, job.get("truth", false))
		for season in Career.SEASONS:
			Bots.play_season(game, range(bands.size()).map(func(_i: int) -> Object: return watch) if job.has("truth") else bands, governors)
			if job.has("tally"):
				survey(game, job.tally)
		job.worlds.append(world(game).merged({"wasted": watch.wasted}))
		for band in (1 if job.has("one") else bands.size()):
			job.careers.append(career(game, band))


## What happened in a game, all bands and all who took their places together: how often each deed, how many trips to a
## planet, what they took by raids in all, and the longest spell a planet was neither raided nor paid, mean of the planets.
## And "guarded", the planet-seasons with a protector; raids tried on planets with one and without, and those won; what a planet
## kept in the mean, and what the first did.
static func world(game: Career) -> Dictionary:
	var told := {"trips": 0, "raid": 0, "beaten": 0, "paid": 0, "refused": 0, "dead": 0, "land": 0, "struck": 0, "loss": 0.0, "peace": 0.0,
		"overrun": 0, "hired": 0, "guarded": 0, "tried on guard": 0, "won on guard": 0, "tried on open": 0, "won on open": 0,
		"kept": Old.mean(Array(game.kept)), "first": game.kept[0]}
	var held := {}  # by planet with a protector: [band, since]
	var last := PackedInt32Array()
	last.resize(Career.PLANETS)
	var spells := last.duplicate()
	var trips := {}
	for deed in game.history:
		if deed[1] in ["raid", "beaten", "paid", "refused", "land"]:
			trips[[deed[0], deed[2]]] = true
		if deed[1] in told:
			told[deed[1]] += 1
		if deed[1] in ["raid", "beaten"]:
			var on := " on guard" if held.has(deed[3]) else " on open"
			told["tried" + on] += 1
			told["won" + on] += int(deed[1] == "raid")
		elif deed[1] == "land":
			held[deed[3]] = [deed[2], deed[0]]
		elif deed[1] in ["turned", "dismissed", "dead"] and held.has(deed[3]) and held[deed[3]][0] == deed[2]:
			told.guarded += deed[0] - held[deed[3]][1]
			held.erase(deed[3])
		if deed[1] in ["raid", "paid", "betrayal"]:
			spells[deed[3]] = maxi(spells[deed[3]], deed[0] - last[deed[3]])
			last[deed[3]] = deed[0]
			told.loss += deed[4] if deed[1] == "raid" else 0.0
	told.trips = trips.size()
	for post: Array in held.values():
		told.guarded += game.season - post[1]
	for planet in Career.PLANETS:
		told.peace += float(maxi(spells[planet], game.season - last[planet])) / Career.PLANETS
	return told


## A band's life, read from the history: when it first got land (-1 never), what it had done by then, the order of its firsts,
## its fate (an index of FATES), its money, and the season (-1 never) and cause of its death,
## and of when it first "turned" on a planet, and how many seasons later it had land "again". Not the lives that followed it.
static func career(game: Career, band: int) -> Dictionary:
	var life := {"land": -1, "raids": 0, "paid": 0, "homes": 0, "order": PackedStringArray(), "fate": 0, "score": game.score(band),
		"seasons": 0, "struck": 0, "tributes": 0, "dead": -1, "cause": "", "turned": -1, "again": -1}
	var since := 0
	var held := false
	var before := ""
	for deed in game.deeds[band]:
		var what: String = deed[1]
		if what == "dead":
			life.dead = deed[0]
			life.cause = before
			life.seasons += deed[0] - since if held else 0
			life.fate = 4 if held else life.fate
			return life
		before = what
		held = what == "land" or (held and what not in ["turned", "dismissed"])
		if what in ["raid", "home", "paid", "land", "turned", "dismissed"] and what not in life.order:
			life.order.append(what)
		life.struck += int(what == "struck")
		life.tributes += int(what == "paid")
		if life.land < 0:
			life.raids += int(what in ["raid", "beaten"])
			life.paid += int(what == "paid")
			life.homes += int(what == "home")
		match what:
			"land":
				life.land = deed[0] if life.land < 0 else life.land
				since = deed[0]
				life.again = deed[0] - life.turned if life.turned >= 0 and life.again < 0 else life.again
				life.fate = maxi(life.fate, 1) if life.fate != 3 else 1
			"turned":
				life.fate = 2
				life.turned = deed[0] if life.turned < 0 else life.turned
				life.seasons += deed[0] - since
			"dismissed":
				life.fate = 3 if life.fate == 1 else life.fate
				life.seasons += deed[0] - since
	if held:
		life.seasons += game.season - since
	return life


func _of(careers: Array, key: String) -> Array:
	return careers.map(func(life: Dictionary) -> Variant: return life[key])


func _landed(careers: Array) -> Array:
	return careers.filter(func(life: Dictionary) -> bool: return life.land >= 0)


func _careers(evolved: Array, unpaid: Array) -> void:
	print("\nCAREERS: a game is %d seasons, %d games a run; the first five of bands that got land, up to their first" % [Career.SEASONS, GAMES])
	print("%-9s" % "" + "".join(["get land", "season", "raids by", "tributes by", "homes by", "on land", "tributes", "struck", "money"].map(
		func(name: String) -> String: return " %-11s" % name)) + " " + " / ".join(FATES))
	var settled: Array[Dictionary] = []
	for told: Array in [["random", evolved, 0], ["middle", evolved, 1], ["evolved", evolved, LAST], ["unpaid", unpaid, LAST]]:
		var jobs := _do(told[1].map(func(run: Dictionary) -> Dictionary: return {"rivals": run.bands[told[2]], "governors": run.governors[told[2]]}))
		var line := "%-9s %-11s" % [told[0], _told(jobs.map(func(job: Dictionary) -> float: return float(_landed(job.careers).size()) / job.careers.size()))]
		for key: String in ["land", "raids", "paid", "homes", "seasons", "tributes", "struck", "score"]:
			line += " %-11s" % _told(jobs.map(func(job: Dictionary) -> float:
				return Old.mean(_of(_landed(job.careers) if key in ["land", "raids", "paid", "homes", "seasons"] else job.careers, key))), "%.1f")
		print(line + " " + " / ".join(range(FATES.size()).map(func(fate: int) -> String: return _told(jobs.map(func(job: Dictionary) -> float:
			return float(_of(job.careers, "fate").count(fate)) / job.careers.size())))))
		if told[0] == "evolved":
			settled = jobs
	_orders("evolved", settled)


## Who dies, when and of what, and what a life is worth: of the bands that set out first.
func _lives(evolved: Array, unpaid: Array) -> void:
	print("\nLIVES of the first four bands of a game, to the end or to death; the dead are worth what they had put by")
	print("  %-9s %-11s %-7s %-24s %-13s %-11s %-11s %-11s %-13s %s" % ["", "die early", "median", " / ".join(CAUSES), "without land", "dead worth",
		"living", "all", "worth nothing", "deaths a game"])
	for told: Array in [["random", evolved, 0], ["evolved", evolved, LAST], ["unpaid", unpaid, LAST]]:
		var jobs := _do(told[1].map(func(run: Dictionary) -> Dictionary: return {"rivals": run.bands[told[2]], "governors": run.governors[told[2]]}))
		var all := []
		for job: Dictionary in jobs:
			all.append_array(job.careers)
		var dead := all.filter(func(life: Dictionary) -> bool: return life.dead >= 0)
		var seasons := _of(dead, "dead")
		seasons.sort()
		var by_run := func(which: Callable) -> String: return _told(jobs.map(func(job: Dictionary) -> float: return which.call(job.careers)))
		print("  %-9s %-11s %-7d %-24s %-13s %-11s %-11s %-11s %-13s %.1f" % [told[0],
			by_run.call(func(lives: Array) -> float: return float(lives.filter(func(life: Dictionary) -> bool: return life.dead >= 0).size()) / lives.size()),
			seasons[seasons.size() / 2] + 1 if not seasons.is_empty() else 0,
			" / ".join(CAUSES.map(func(cause: String) -> String: return "%.0f%%" % (100.0 * _of(dead, "cause").count(cause) / maxi(dead.size(), 1)))),
			"%.0f%%" % (100.0 * _of(dead, "land").count(-1) / maxi(dead.size(), 1)),
			by_run.call(func(lives: Array) -> float: return _worth(lives.filter(func(life: Dictionary) -> bool: return life.dead >= 0))),
			by_run.call(func(lives: Array) -> float: return _worth(lives.filter(func(life: Dictionary) -> bool: return life.dead < 0))),
			by_run.call(_worth), "%.0f%%" % (100.0 * _of(all, "score").filter(func(score: float) -> bool: return score < 0.01).size() / all.size()),
			Old.mean(jobs.map(func(job: Dictionary) -> float: return Old.mean(_of(job.worlds, "dead"))))])


func _worth(lives: Array) -> float:
	return Old.mean(_of(lives, "score")) if not lives.is_empty() else 0.0


## The evolved as they are, and with every ledger known everywhere.
func _news(evolved: Array) -> void:
	print("\nA GAME of the evolved, all bands and their successors; and the same styles where every place knows every ledger")
	var names: Array[String] = ["trips", "wasted", "raid", "beaten", "loss", "paid", "refused", "struck", "dead", "land", "peace"]
	print("  %-9s" % "" + "".join(names.map(func(name: String) -> String: return " %-11s" % name)))
	var means := []
	for truth: bool in [false, true]:
		var jobs := _do(evolved.map(func(run: Dictionary) -> Dictionary:
			return {"rivals": run.bands[LAST], "governors": run.governors[LAST], "truth": truth}))
		means.append(names.map(func(name: String) -> Array: return jobs.map(func(job: Dictionary) -> float: return Old.mean(_of(job.worlds, name)))))
	means.append(range(names.size()).map(func(i: int) -> Array: return range(evolved.size()).map(func(run: int) -> float:
		return means[0][i][run] - means[1][i][run])))
	for i in 3:
		print("  %-9s" % ["as it is", "all known", "by run"][i] + "".join(means[i].map(func(values: Array) -> String: return " %-11s" % _told(values))))


static func _add(tally: Dictionary, key: String, value: float) -> void:
	var old: Array = tally.get(key, [0.0, 0])
	tally[key] = [old[0] + value, old[1] + 1]


## Adds to `tally` a sum and a count for what the places know at a season's end. "age": how old the newest known line about another
## planet is, by the steps between them or at "home"; "late": how much older than the newest there is. Of the living bands, over
## all pairs of governors, "one fears": one does and the other does not, and "both"; "dead": the part of all he fears that is
## dead men. By whether a planet's neighbours are ruined: how "late" its news is, what it makes, and the raids tried on it.
static func survey(game: Career, tally: Dictionary) -> void:
	var out := Array(game.names).filter(func(who: int) -> bool: return game.deeds[who].is_empty() or game.deeds[who][-1][1] != "dead")
	var feared := {}
	for at in range(Career.HOME, Career.PLANETS):
		var late := 0.0
		for planet in Career.PLANETS:
			var steps := mini(absi(at - planet), Career.PLANETS - absi(at - planet))
			var gap: int = game.ledgers[planet][-1][0] - game.newest(at, planet)[0]
			if planet != at:
				_add(tally, "age " + ("home" if at == Career.HOME else str(steps)), game.season - game.newest(at, planet)[0])
				_add(tally, "late " + ("home" if at == Career.HOME else str(steps)), gap)
				late += float(gap) / (Career.PLANETS - 1)
		if at == Career.HOME:
			continue
		var fear := range(game.deeds.size()).map(func(who: int) -> float: return game.opinion(at, who)[0])
		var alive := 0.0
		for who: int in out:
			alive += fear[who]
			feared[who] = feared.get(who, 0) + int(fear[who] > FEARS)
		var all: float = fear.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0)
		if all > 1e-9:
			_add(tally, "dead", 1.0 - alive / all)
		_add(tally, "names feared", fear.filter(func(one: float) -> bool: return one > FEARS).size())
		var near := " ruined" if game.output[(at + 1) % Career.PLANETS] + game.output[at - 1] < 2.0 * RUINED else " whole"
		_add(tally, "late" + near, late)
		_add(tally, "makes" + near, game.output[at])
		tally["now %d" % at] = near
	for i in range(game.history.size() - 1, -1, -1):
		var deed := game.history[i]
		if deed[0] < game.season - 1:
			break
		if deed[1] in ["raid", "beaten"] and game.season > 1:
			_add(tally, "raids" + tally["then %d" % deed[3]], 1.0)
	for planet in Career.PLANETS:
		if game.season > 1:
			_add(tally, "seasons" + tally["then %d" % planet], 1.0)
		tally["then %d" % planet] = tally["now %d" % planet]
	for who: int in out:
		var pairs := Career.PLANETS * (Career.PLANETS - 1) / 2.0
		_add(tally, "one fears", feared[who] * (Career.PLANETS - feared[who]) / pairs)
		_add(tally, "both", feared[who] * (feared[who] - 1) / 2.0 / pairs)


func _books(evolved: Array) -> void:
	print("\nBOOKS of the evolved at each season's end. Seasons between the newest line a place has about another planet and now (age),")
	print("and between it and the newest there is (late), by steps round the ring and for home. A governor fears a band above %.1f" % FEARS)
	var jobs := _do(evolved.map(func(run: Dictionary) -> Dictionary:
		return {"rivals": run.bands[LAST], "governors": run.governors[LAST], "tally": {}}))
	tell_books(jobs.map(func(job: Dictionary) -> Dictionary: return job.tally))


func tell_books(tallies: Array) -> void:
	var shown := func(key: String, form: String = "%.2f") -> String: return _told(tallies.map(func(tally: Dictionary) -> float:
		return tally[key][0] / tally[key][1] if tally.has(key) else 0.0), form)
	print("  %-6s" % "" + "".join(["1 step", "2 steps", "3 steps", "home"].map(func(name: String) -> String: return " %-12s" % name)))
	for what: String in ["age", "late"]:
		print("  %-6s" % what + "".join(["1", "2", "3", "home"].map(func(where: String) -> String: return " %-12s" % shown.call(what + " " + where, "%.1f"))))
	print("  of a living band one of two governors fears it and the other not %s, both do %s" % [shown.call("one fears"), shown.call("both")])
	print("  of what a governor fears %s is dead men; he fears %s names" % [shown.call("dead"), shown.call("names feared", "%.1f")])
	for near: String in [" ruined", " whole"]:
		print("  neighbours %-7s news late %s, makes %s, raids tried in 100 seasons %s" % [near, shown.call("late" + near), shown.call("makes" + near),
			_told(tallies.map(func(tally: Dictionary) -> float:
				return 100.0 * tally["raids" + near][1] / tally["seasons" + near][1] if tally.has("raids" + near) else 0.0), "%.1f")])


## Raids on planets with a protector and without, and whether planets are better off for having one: the evolved as they are,
## with one planet that gives nobody land, and with six.
func _guards(evolved: Array) -> void:
	print("\nGUARDS: raids tried in 100 seasons of a planet and the share won, with a protector and without; what befell protectors, a game")
	var jobs: Array[Dictionary] = []
	var rate := func(over: Callable) -> String: return _told(jobs.map(func(job: Dictionary) -> float: return over.call(func(key: String) -> float:
		return Old.mean(_of(job.worlds, key)))))
	var all := float(Career.PLANETS * Career.SEASONS)
	var kept := []
	for barren: int in [0, 1, Career.PLANETS]:
		# in place, as `rate` holds this very list
		jobs.assign(_do(evolved.map(func(run: Dictionary) -> Dictionary:
			return {"rivals": run.bands[LAST], "governors": run.governors[LAST], "barren": barren})))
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


## One band, the mean of its run's evolved bands but asking PLAIN_ASK and never turning, set among that run's bands and
## governors with one thing changed. "Alone" he has no rivals.
func _direct(evolved: Array) -> void:
	print("\nTHE DIRECT TEST: one fixed band, one thing changed. Asks %.2f. Got land (share of games) / season / money" % PLAIN_ASK)
	var changes: Array[Dictionary] = []
	for take in TAKES:
		changes.append({"name": "takes %.2f" % take, "dial": Bots.TAKE, "value": take})
	for leave: float in [0.0, 1.0]:
		changes.append({"name": "leaves when paid %.1f" % leave, "dial": Bots.LEAVE, "value": leave})
	for word: float in [0.0, 0.5, 1.0]:
		changes.append({"name": "word held at %.2f" % word, "word": word})
	print("  %-22s" % "" + "".join(["three rivals", "alone"].map(
		func(name: String) -> String: return " %-29s" % name)))
	for change in changes:
		var line := "  %-22s" % change.name
		for setting: Array in [[evolved, 4], [evolved, 1]]:
			var jobs := _do(setting[0].map(func(run: Dictionary) -> Dictionary:
				var style := _mean_style(run.bands[LAST])
				style[Bots.BETRAY] = 0.0
				style[Bots.ASK] = PLAIN_ASK / Bots.LAND
				var job := {"one": style, "rivals": run.bands[LAST], "governors": run.governors[LAST], "seats": setting[1], "games": TEST_GAMES}
				if change.has("dial"):
					style[change.dial] = change.value
				else:
					job.word = change.word
				return job))
			line += " %-29s" % ("%s / %.0f / %s" % [
				_told(jobs.map(func(job: Dictionary) -> float: return float(_landed(job.careers).size()) / job.careers.size())),
				Old.mean(jobs.map(func(job: Dictionary) -> float: return Old.mean(_of(_landed(job.careers), "land")))),
				_told(jobs.map(func(job: Dictionary) -> float: return Old.mean(_of(job.careers, "score"))))])
		print(line)


## The same band as extorter for life (it asks for all of the output, which nobody gives), as faithful settler and as traitor,
## at the price it evolved and at .15: one of them among three evolved bands, then four alike.
func _ways(evolved: Array, unpaid: Array) -> void:
	print("\nEXTORTER, SETTLER, TRAITOR: money of the same band (share that got land); a traitor turns after 5 seasons on average")
	var ways := {"extorter": [2.0, 0.0], "settler, own price": [0.0, 0.0], "traitor, own price": [0.0, 1.0], "settler asks .15": [0.3, 0.0],
		"traitor asks .15": [0.3, 1.0]}
	print("  %-22s" % "" + "".join(ways.keys().map(func(way: String) -> String: return " %-20s" % way)))
	for setting: Array in [["one, evolved", evolved], ["four, evolved", evolved], ["one, unpaid", unpaid], ["four, unpaid", unpaid]]:
		var line := "  %-22s" % setting[0]
		var traitors := []
		for way: Array in ways.values():
			var jobs := _do(setting[1].map(func(run: Dictionary) -> Dictionary:
				var style := _mean_style(run.bands[LAST])
				style[Bots.ASK] = way[0] if way[0] > 0.0 else style[Bots.ASK]
				style[Bots.BETRAY] = way[1]
				return {"one": style, "rivals": [style] if setting[0].begins_with("four") else run.bands[LAST], "governors": run.governors[LAST]}))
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


## One of "one" among "crowd", as band or governor by "who": "gap" is his money over their mean, "z" its standard errors.
func _face(index: int) -> void:
	var job := _jobs[index]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([index, job.games])
	var gaps := []
	for i in job.games:
		var run: Dictionary = job.against[i % job.against.size()]
		var crowd: Array = job.crowd if job.has("crowd") else run[job.who][LAST]
		var one: Array = job.one if job.has("one") else run[job.who][LAST]
		var seats := 4 if job.who == "bands" else Career.PLANETS
		var styles := _draw(one, 1, dice) + _draw(crowd, seats - 1, dice)
		var game := Bots.play(styles, _draw(run.governors[LAST], Career.PLANETS, dice), dice.randi()) if job.who == "bands" \
			else Bots.play(_draw(run.bands[LAST], 4, dice), styles, dice.randi())
		var money := range(seats).map(func(seat: int) -> float: return game.score(seat) if job.who == "bands" else game.kept[seat])
		gaps.append(money[0] - Old.mean(money.slice(1)))
	job.gap = Old.mean(gaps)
	job.z = job.gap / maxf(Old.deviation(gaps) / sqrt(job.games), 1e-9)


func _faced(jobs: Array) -> Array[Dictionary]:
	_jobs.assign(jobs)
	Run.parallel(_face, _jobs.size())
	return _jobs.duplicate()


## Does one style beat everything, rare and common? The entrants are each run's mean dials and the random styles that did
## best alone; the champion, who gains most both ways, then meets every random style.
func _runaway(evolved: Array, who: String) -> void:
	print("\nRUNAWAY, %s: money of one over the mean of the others at his table; 'beats' is by %.0f standard errors" % [who, SURE])
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var dials: int = evolved[0][who][LAST][0].size()
	var randoms := range(RANDOMS).map(func(_i: int) -> Array: return [Bots.random_style(dials, dice)])
	var into := _faced(randoms.map(func(one: Array) -> Dictionary: return {"who": who, "against": evolved, "one": one, "games": SCREEN_GAMES}))
	print("  a random style alone among the evolved: %s, beats them %d, loses %d of %d" % [_told(into.map(func(job: Dictionary) -> float: return job.gap)),
		into.filter(func(job: Dictionary) -> bool: return job.z > SURE).size(), into.filter(func(job: Dictionary) -> bool: return job.z < -SURE).size(), RANDOMS])
	var order := range(RANDOMS)
	order.sort_custom(func(a: int, b: int) -> bool: return into[a].gap > into[b].gap)
	var entrants := evolved.map(func(run: Dictionary) -> Array: return [_mean_style(run[who][LAST])])
	entrants.append_array(order.slice(0, FINALISTS).map(func(i: int) -> Array: return randoms[i]))
	var champion := []
	var most := -INF
	for entrant: Array in entrants:
		var rare := _faced(evolved.map(func(run: Dictionary) -> Dictionary: return {"who": who, "against": [run], "one": entrant, "games": FINAL_GAMES}))
		var common := _faced(evolved.map(func(run: Dictionary) -> Dictionary: return {"who": who, "against": [run], "crowd": entrant, "games": FINAL_GAMES}))
		var shown := func(job: Dictionary, sign: int) -> String: return "%+.2f%s" % [sign * job.gap, "*" if absf(job.z) > SURE else ""]
		print("  %s  rare %s  common %s" % [_style(entrant[0]), " ".join(rare.map(func(job: Dictionary) -> String: return shown.call(job, 1))),
			" ".join(common.map(func(job: Dictionary) -> String: return shown.call(job, -1)))])
		var gain := Old.mean(rare.map(func(job: Dictionary) -> float: return job.gap)) - Old.mean(common.map(func(job: Dictionary) -> float: return job.gap))
		if gain > most:
			most = gain
			champion = entrant
	print("  the champion is %s" % _style(champion[0]))
	for common: bool in [false, true]:
		var pair := func(other: Array, games: int) -> Dictionary:
			return {"who": who, "against": evolved, "one": other if common else champion, "crowd": champion if common else other, "games": games}
		var others := randoms.filter(func(style: Array) -> bool: return style != champion)
		var first := _faced(others.map(func(other: Array) -> Dictionary: return pair.call(other, SCREEN_GAMES)))
		var near := others.filter(func(other: Array) -> bool: return (first[others.find(other)].gap >= 0.0) == common)
		var again := _faced(near.map(func(other: Array) -> Dictionary: return pair.call(other, FINAL_GAMES))) if not near.is_empty() else first.slice(0, 0)
		var sign := 1.0 if common else -1.0
		print("    %s: of %d random styles %d near him, %d hold on many games, %d beat him" % ["one other among him" if common else "he alone among others",
			others.size(), near.size(), again.filter(func(job: Dictionary) -> bool: return job.z * sign > -SURE).size(),
			again.filter(func(job: Dictionary) -> bool: return job.z * sign > SURE).size()])


const STRANDED := "cannot pay for the fuel to go out again, and breaks up."
const PLACES: Array[String] = ["Aldby", "Brannoch", "Corrie", "Dunmore", "Elsing", "Farrow"]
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


## The median settler by the season he first got land, of all bands in GAMES games shared out over the runs.
func _chronicle(evolved: Array) -> void:
	var settlers := []
	for from_seed in GAMES:
		var game := _game(evolved, from_seed)
		for band in game.bands:
			var life := career(game, band)
			if life.land >= 0:
				settlers.append([life.land, from_seed, band])
	settlers.sort()
	var median: Array = settlers[settlers.size() / 2]
	print("\nA CAREER (game %d, band %d): the median of %d settlers by season of land" % [median[1], median[2], settlers.size()])
	tell(_game(evolved, median[1]), median[2], TELLING, func(text: String) -> void: print(text))


func _game(evolved: Array, from_seed: int) -> Career:
	var run: Dictionary = evolved[from_seed % evolved.size()]
	var dice := RandomNumberGenerator.new()
	dice.seed = from_seed
	return Bots.play(_draw(run.bands[LAST], 4, dice), _draw(run.governors[LAST], Career.PLANETS, dice), from_seed)


static func sentence(deed: Array, telling: Dictionary) -> String:
	var words: Array = [PLACES[deed[3]]]
	if telling[deed[1]].contains("%d"):
		words.insert(0 if deed[1] == "paid" else 1, roundi(100 * deed[4]))
	return telling[deed[1]] % words


## The life of the band that first had a seat, by `telling`, a sentence for each kind of deed.
static func tell(game: Career, band: int, telling: Dictionary, say: Callable) -> void:
	for deed in game.deeds[band]:
		var what: String = deed[1]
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
	var ending := "holding land on %s" % PLACES[game.land[band]] if game.land[band] != Career.NOBODY else "without land"
	say.call("  After %d seasons it is %s, and worth %.2f seasons of a planet's output." % [game.season, ending, game.score(band)])
