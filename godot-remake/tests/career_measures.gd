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
const FATES: Array[String] = ["never settled", "served to the end", "turned on it", "thrown out"]
const GAMES := 100
const TEST_GAMES := 50
## The share of the output that a band is supposed to ask when only a governor's mind is measured.
const PLAIN_ASK := 0.1
const DANGERS: Array[float] = [0.02, 0.05, 0.1, 0.2, 0.35, 9.0]
const WORDS := 5
## Raids count as near when at most one step round the ring and this many seasons old.
const RECENT := 4
const TAKES: Array[float] = [0.0, 0.05, 0.1, 0.18, 0.25, 0.4, 0.7, 1.0]
const RANDOMS := 100
const SCREEN_GAMES := 24
const FINAL_GAMES := 80
const FINALISTS := 4
const SURE := 2.0

var _jobs: Array[Dictionary] = []


func report(runs: Array[Dictionary]) -> void:
	var by := func(kind: String) -> Array: return runs.filter(func(run: Dictionary) -> bool: return run.kind == kind)
	var drift: Array = by.call("drift")
	var evolved: Array = by.call("evolved")
	for kind: String in ["drift", "evolved", "unpaid", "betrayed", "alone"]:
		print("\nDIALS, %s (%d runs); (spread within a population); z from drift" % [kind, by.call(kind).size()])
		_dials(by.call(kind), drift, "bands", BAND_NAMES)
		_dials(by.call(kind), drift, "governors", GOVERNOR_NAMES)
	_careers(evolved, drift, by.call("unpaid"), by.call("betrayed"), by.call("alone"))
	_direct(evolved, by.call("unpaid"), by.call("alone"))
	_ways(evolved, by.call("unpaid"), by.call("betrayed"))
	_runaway(evolved, "bands")
	_runaway(evolved, "governors")
	_chronicle(evolved[0])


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
## at "word" if that is given. Leaves "careers", a dictionary a band and game (only of "one" if there is one), and "cells".
func _watch(index: int) -> void:
	var job := _jobs[index]
	job.careers = []
	job.cells = {}
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([index, 7])
	for i in job.get("games", GAMES):
		var bands: Array = [job.one] if job.has("one") else []
		bands.append_array(_draw(job.rivals, job.get("seats", 4) - bands.size(), dice))
		var governors := _draw(job.governors, Career.PLANETS, dice)
		var game := Career.new(dice.randi(), bands.size())
		for season in Career.SEASONS:
			if job.has("word"):
				for planet in Career.PLANETS:
					game.word[planet * game.bands] = job.word
			Bots.play_season(game, bands, governors)
			_probe(game, bands, governors, job)
		for band in (1 if job.has("one") else bands.size()):
			job.careers.append(career(game, band))


## What would each governor without a protector say to each band without land, if it asked now? Counted as [pairs, yes to what
## the band asks, yes to PLAIN_ASK] by danger and word, and by the raids others made nearby.
func _probe(game: Career, bands: Array, governors: Array, job: Dictionary) -> void:
	var raids := game.history.filter(func(deed: Array) -> bool: return deed[0] >= game.season - RECENT and deed[1] in ["raid", "beaten", "betrayal"])
	for planet in Career.PLANETS:
		if game.holder[planet] != Career.NOBODY:
			continue
		for band in (1 if job.has("one") else game.bands):
			if game.land[band] != Career.NOBODY:
				continue
			var danger := game.danger[planet * game.bands + band]
			var row := 0
			while danger >= DANGERS[row]:
				row += 1
			var near := raids.filter(func(deed: Array) -> bool: return deed[2] != band and Career.apart(deed[3], planet) <= 1).size()
			var own := int(Bots.grants(governors[planet], game, planet, band, bands[band][Bots.ASK] * Bots.LAND))
			var plain := int(Bots.grants(governors[planet], game, planet, band, PLAIN_ASK))
			for key: String in ["%d,%d" % [row, mini(int(game.word[planet * game.bands + band] * WORDS), WORDS - 1)], "near %d" % mini(near, 5)]:
				var cell: Array = job.cells.get_or_add(key, [0, 0, 0])
				cell[0] += 1
				cell[1] += own
				cell[2] += plain


## A band's life, read from the history: when it first got land (-1 never), what it had done by then, the order of its firsts,
## its fate (an index of FATES) and its money.
static func career(game: Career, band: int) -> Dictionary:
	var life := {"land": -1, "raids": 0, "paid": 0, "homes": 0, "order": PackedStringArray(), "fate": 0, "score": game.score(band),
		"seasons": 0, "struck": 0, "takes": 0.0, "plunders": 0}
	var since := 0
	for deed in game.history:
		if deed[2] != band:
			continue
		var what: String = deed[1]
		if what in ["raid", "home", "paid", "land", "turned", "dismissed"] and what not in life.order:
			life.order.append(what)
		life.struck += int(what == "struck")
		if what == "raid":
			life.takes += deed[4]
			life.plunders += 1
		if life.land < 0:
			life.raids += int(what in ["raid", "beaten"])
			life.paid += int(what == "paid")
			life.homes += int(what == "home")
		match what:
			"land":
				life.land = deed[0] if life.land < 0 else life.land
				since = deed[0]
				life.fate = maxi(life.fate, 1) if life.fate != 3 else 1
			"turned":
				life.fate = 2
				life.seasons += deed[0] - since
			"dismissed":
				life.fate = 3 if life.fate == 1 else life.fate
				life.seasons += deed[0] - since
	if game.land[band] != Career.NOBODY:
		life.seasons += game.season - since
	return life


func _of(careers: Array, key: String) -> Array:
	return careers.map(func(life: Dictionary) -> float: return life[key])


func _landed(careers: Array) -> Array:
	return careers.filter(func(life: Dictionary) -> bool: return life.land >= 0)


func _careers(evolved: Array, drift: Array, unpaid: Array, betrayed: Array, alone: Array) -> void:
	print("\nCAREERS: a game is %d seasons, %d games a run" % [Career.SEASONS, GAMES])
	var early := func(shown: int) -> Array: return evolved.map(func(run: Dictionary) -> Dictionary:
		return {"rivals": run.bands[shown], "governors": run.governors[shown]})
	var source := func(runs: Array, seats: int) -> Array: return runs.map(func(run: Dictionary) -> Dictionary:
		return {"rivals": run.bands[LAST], "governors": run.governors[LAST], "seats": seats})
	var told := {"random": _do(early.call(0)), "middle": _do(early.call(1)), "evolved": _do(source.call(evolved, 4)),
		"drift": _do(source.call(drift, 4)), "unpaid": _do(source.call(unpaid, 4)), "betrayed": _do(source.call(betrayed, 4)), "alone": _do(source.call(alone, 1))}
	print("%-9s %-11s %-11s %-11s %-11s %-11s %-11s %-11s %-11s" % ["", "get land", "season", "raids by", "tributes by", "homes by",
		"on land", "a raid takes", "struck"])
	for kind: String in told:
		var line := "%-9s %-11s" % [kind, _told(told[kind].map(func(job: Dictionary) -> float: return float(_landed(job.careers).size()) / job.careers.size()))]
		for key: String in ["land", "raids", "paid", "homes", "seasons"]:
			line += " %-11s" % _told(told[kind].map(func(job: Dictionary) -> float: return Old.mean(_of(_landed(job.careers), key))), "%.1f")
		line += " %-11s" % _told(told[kind].map(func(job: Dictionary) -> float:
			return Old.mean(_of(job.careers, "takes")) / maxf(Old.mean(_of(job.careers, "plunders")), 1e-9)))
		print(line + " " + _told(told[kind].map(func(job: Dictionary) -> float: return Old.mean(_of(job.careers, "struck")))))
	print("seasons and counts are of the bands that got land, up to their first; seasons on land are in all")
	for kind: String in ["random", "evolved", "unpaid"]:
		_orders(kind, told[kind])
	print("\nWHAT BECOMES OF THEM: share of bands, and money")
	for kind: String in ["random", "evolved", "unpaid", "betrayed", "alone"]:
		for fate in FATES.size():
			var fated: Array = told[kind].map(func(job: Dictionary) -> Array:
				return job.careers.filter(func(life: Dictionary) -> bool: return life.fate == fate))
			var some := fated.filter(func(lives: Array) -> bool: return not lives.is_empty())
			print("  %-9s %-18s %s  money %s" % [kind, FATES[fate],
				_told(range(fated.size()).map(func(i: int) -> float: return float(fated[i].size()) / told[kind][i].careers.size())),
				"-" if some.is_empty() else _told(some.map(func(lives: Array) -> float: return Old.mean(_of(lives, "score"))))])
	var mixed := _do(evolved.map(func(run: Dictionary) -> Dictionary: return {"rivals": run.bands[0], "governors": run.governors[LAST]}))
	_table("evolved bands, evolved governors", told.evolved, 1)
	_table("evolved bands, evolved governors", told.evolved, 2)
	_table("random bands, evolved governors", mixed, 2)
	_table("unpaid world", told.unpaid, 1)
	_table("unpaid world", told.unpaid, 2)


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


func _cell(jobs: Array, key: String, column: int) -> String:
	var sums := [0, 0]
	for job: Dictionary in jobs:
		var cell: Array = job.cells.get(key, [0, 0, 0])
		sums[0] += cell[0]
		sums[1] += cell[column]
	if sums[0] < 200:
		return "-"
	var some := jobs.filter(func(job: Dictionary) -> bool: return job.cells.get(key, [0])[0] >= 50)
	return "%.0f+-%.0f (%d)" % [100.0 * sums[1] / sums[0], Old.deviation(some.map(func(job: Dictionary) -> float:
		return 100.0 * job.cells[key][column] / job.cells[key][0])), sums[0]]


func _table(title: String, jobs: Array, column: int) -> void:
	print("\nWOULD HE BE GIVEN LAND? %s, asking %s; per 100 (pairs seen)" % [title, "his own price" if column == 1 else "%.2f" % PLAIN_ASK])
	print("  %-13s" % "danger \\ word" + "".join(range(WORDS).map(func(word: int) -> String: return " %-17s" % ("%.1f-%.1f" % [word * 0.2, word * 0.2 + 0.2]))))
	for row in DANGERS.size():
		print("  %-13s" % ("%.2f-%.2f" % [0.0 if row == 0 else DANGERS[row - 1], minf(DANGERS[row], 1.0)])
			+ "".join(range(WORDS).map(func(word: int) -> String: return " %-17s" % _cell(jobs, "%d,%d" % [row, word], column))))
	print("  raids by others nearby in %d seasons:  " % RECENT + "  ".join(range(6).map(func(near: int) -> String:
		return "%d%s: %s" % [near, "+" if near == 5 else "", _cell(jobs, "near %d" % near, column)])))


## One band, the mean of its run's evolved bands but asking PLAIN_ASK and never turning, set among that run's bands and
## governors with one thing changed. "Alone" he has no rivals; "bred alone" the governors have never known any.
func _direct(evolved: Array, unpaid: Array, alone: Array) -> void:
	print("\nTHE DIRECT TEST: one fixed band, one thing changed. Asks %.2f. Got land (share of games) / season / money" % PLAIN_ASK)
	var changes: Array[Dictionary] = []
	for take in TAKES:
		changes.append({"name": "takes %.2f" % take, "dial": Bots.TAKE, "value": take})
	for leave: float in [0.0, 0.5, 1.0]:
		changes.append({"name": "leaves when paid %.1f" % leave, "dial": Bots.LEAVE, "value": leave})
	for word: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		changes.append({"name": "word held at %.2f" % word, "word": word})
	print("  %-22s" % "" + "".join(["three rivals", "alone, same governors", "unpaid, three rivals", "unpaid, alone", "alone, bred alone"].map(
		func(name: String) -> String: return " %-29s" % name)))
	for change in changes:
		var line := "  %-22s" % change.name
		for setting: Array in [[evolved, 4], [evolved, 1], [unpaid, 4], [unpaid, 1], [alone, 1]]:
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


## The same band as raider for life (it asks for all of the output, which nobody gives), as faithful settler at two prices and as traitor:
## one of them among three evolved bands, then four alike.
func _ways(evolved: Array, unpaid: Array, betrayed: Array) -> void:
	print("\nRAIDER, SETTLER, TRAITOR: money of the same band (share that got land); a traitor turns after 5 seasons on average")
	var ways := {"raider": [2.0, 0.0], "settler asks .10": [0.2, 0.0], "traitor asks .10": [0.2, 1.0],
		"settler asks .15": [0.3, 0.0], "traitor asks .15": [0.3, 1.0]}
	print("  %-22s" % "" + "".join(ways.keys().map(func(way: String) -> String: return " %-20s" % way)))
	for setting: Array in [["one, evolved", evolved], ["four, evolved", evolved], ["one, unpaid", unpaid], ["four, unpaid", unpaid],
			["one, betrayed", betrayed], ["four, betrayed", betrayed]]:
		var line := "  %-22s" % setting[0]
		for way: Array in ways.values():
			var jobs := _do(setting[1].map(func(run: Dictionary) -> Dictionary:
				var style := _mean_style(run.bands[LAST])
				style[Bots.ASK] = way[0]
				style[Bots.BETRAY] = way[1]
				return {"one": style, "rivals": [style] if setting[0].begins_with("four") else run.bands[LAST], "governors": run.governors[LAST]}))
			line += " %-20s" % ("%s (%.2f)" % [_told(jobs.map(func(job: Dictionary) -> float: return Old.mean(_of(job.careers, "score")))),
				Old.mean(jobs.map(func(job: Dictionary) -> float: return float(_landed(job.careers).size()) / job.careers.size()))])
		print(line)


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


const PLACES: Array[String] = ["Aldby", "Brannoch", "Corrie", "Dunmore", "Elsing", "Farrow"]
const TELLING := {
	"raid": "raids %s and destroys or carries off %d%% of a season's output.",
	"beaten": "is beaten off at %s and loses a quarter of its crew.",
	"refused": "demands tribute of %s and is refused.",
	"paid": "is paid %d%% of a season's output by %s to go away.",
	"land": "is given land on %s, with %d%% of all it makes, to keep others out.",
	"defended": "drives another band off from %s.",
	"turned": "turns on %s, which had given it land.",
	"betrayal": "sacks %s from inside: %d%% of the output is gone.",
	"dismissed": "is told by %s that it is no longer needed, and loses its land.",
	"struck": "is caught near %s by an expedition: half the crew dead, the loot taken back.",
}


## The first game, by seed, in which some band raids, is paid and gets land; told for that band, with nothing left out.
func _chronicle(run: Dictionary) -> void:
	var dice := RandomNumberGenerator.new()
	for from_seed in 500:
		dice.seed = from_seed
		var game := Bots.play(_draw(run.bands[LAST], 4, dice), _draw(run.governors[LAST], Career.PLANETS, dice), from_seed)
		for band in game.bands:
			var life := career(game, band)
			if life.land >= 0 and life.raids > 1 and life.paid > 0:
				print("\nA CAREER (seed %d, band %d; chosen as the first with raids, tribute and land)" % [from_seed, band])
				_tell(game, band)
				return
	print("\nNO CAREER with raids, tribute and land in 500 games")


func _tell(game: Career, band: int) -> void:
	for deed in game.history:
		if deed[2] != band:
			continue
		var what: String = deed[1]
		if what == "home":
			print("  Season %d: goes home with loot worth %d%% of a season's output; crew and fuel cost %d%%." % [
				deed[0] + 1, roundi(100 * deed[4]), roundi(100 * deed[5])])
			continue
		var place := PLACES[deed[3]]
		var words: Array = [place]
		if TELLING[what].contains("%d"):
			words.insert(0 if what == "paid" else 1, roundi(100 * deed[4]))
		print("  Season %d: %s" % [deed[0] + 1, TELLING[what] % words])
	var ending := "holding land on %s" % PLACES[game.land[band]] if game.land[band] != Career.NOBODY else "without land"
	print("  After %d seasons it is %s, and worth %.2f seasons of a planet's output." % [Career.SEASONS, ending, game.score(band)])
