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
## The share of the output the fixed band of the direct test asks for.
const PLAIN_ASK := 0.1
const TAKES: Array[float] = [0.0, 0.1, 0.18, 0.4, 1.0]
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
	for kind: String in ["drift", "evolved", "unpaid"]:
		print("\nDIALS, %s (%d runs); (spread within a population); z from drift" % [kind, by.call(kind).size()])
		_dials(by.call(kind), drift, "bands", BAND_NAMES)
		_dials(by.call(kind), drift, "governors", GOVERNOR_NAMES)
	_careers(evolved, by.call("unpaid"))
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
## at "word" if that is given. Leaves "careers", a dictionary a band and game (only of "one" if there is one).
func _watch(index: int) -> void:
	var job := _jobs[index]
	job.careers = []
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
		for band in (1 if job.has("one") else bands.size()):
			job.careers.append(career(game, band))


## A band's life, read from the history: when it first got land (-1 never), what it had done by then, the order of its firsts,
## its fate (an index of FATES) and its money.
static func career(game: Career, band: int) -> Dictionary:
	var life := {"land": -1, "raids": 0, "paid": 0, "homes": 0, "order": PackedStringArray(), "fate": 0, "score": game.score(band),
		"seasons": 0, "struck": 0, "tributes": 0}
	var since := 0
	for deed in game.history:
		if deed[2] != band:
			continue
		var what: String = deed[1]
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
			return float(_of(job.careers, "fate").count(float(fate))) / job.careers.size())))))
		if told[0] == "evolved":
			settled = jobs
	_orders("evolved", settled)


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
		for way: Array in ways.values():
			var jobs := _do(setting[1].map(func(run: Dictionary) -> Dictionary:
				var style := _mean_style(run.bands[LAST])
				style[Bots.ASK] = way[0] if way[0] > 0.0 else style[Bots.ASK]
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


## A band's life by `telling`, a sentence for each kind of deed.
static func tell(game: Career, band: int, telling: Dictionary, say: Callable) -> void:
	for deed in game.history:
		if deed[2] != band:
			continue
		var what: String = deed[1]
		if what == "home":
			say.call("  Season %d: goes home with loot worth %d%% of a season's output; crew and fuel cost %d%%." % [
				deed[0] + 1, roundi(100 * deed[4]), roundi(100 * deed[5])])
			continue
		say.call("  Season %d: %s" % [deed[0] + 1, sentence(deed, telling)])
	var ending := "holding land on %s" % PLACES[game.land[band]] if game.land[band] != Career.NOBODY else "without land"
	say.call("  After %d seasons it is %s, and worth %.2f seasons of a planet's output." % [game.season, ending, game.score(band)])
