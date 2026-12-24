extends RefCounted
## Measures and prints what career_run.gd bred. A figure a+-b is the mean and standard deviation over runs.
## A life is judged by its first Career.LIFE seasons, and only lives begun early enough to have them within the game.

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Land = preload("res://scripts/core/land.gd")
const Old = preload("res://tests/evolve_measures.gd")
const Run = preload("res://tests/evolve_run.gd")

const SHOWN: Array[int] = [0, 60, 120]
const LAST := 2
const BAND_NAMES: Array[String] = ["least", "raid", "feud", "winter", "bring"]
const GAMES := 20
## The last season in which a life that can be judged begins.
const JUDGED := Career.SEASONS - Career.LIFE
const DATES: Array[int] = [10, 20, 40, 100, 200]
const COUNTED: Array[String] = ["new", "dead", "raid", "beaten", "paid", "struck", "settled", "given", "shared", "brought", "home"]
const TRIED: Array[String] = ["raid", "beaten"]
## Raids before a band settles, and the wear it is tried with, in parts of Career.WEAR.
const BEFORE: Array[int] = [0, 1, 2, 3, 5, 8, 999]
const WEARS: Array[float] = [0.0, 0.5, 1.0, 2.0]
const FIRST := 5  ## seasons that are the first few
const GOOD := 0.5  ## who settles after so many raids wants land as good to him as empty land that can yield so much
const ALIKE := 120  ## lives for each figure of that table, shared out over the runs

const STRANDED := "cannot pay for the fuel to go out again, and breaks up."
const TELLING := {
	"raid": "raids a holding on %s and carries off %d.",
	"beaten": "is caught raiding a holding on %s and loses a quarter of its crew or more.",
	"paid": "is paid %d by a holding on %s to leave it alone.",
	"settled": "settles empty land on %s that can yield %d a season.",
	"given": "is shown empty land on %s that can yield %d a season, by those it raided, and settles there.",
	"shared": "is given a part of a holding on %s that can yield %d a season.",
	"brought": "spends %d on bringing people to its land on %s.",
	"struck": "is raided in turn at home on %s, and loses %d.",
	"left": "leaves its land on %s.",
	"dead": "is wiped out on %s.",
}

var _numbers: Array[Dictionary] = []
var _runs: Array = []
var _lives: Array[float] = []
var _early: Array[float] = []


## A band that tries `raids` raids and only then takes land, found or offered, the first that is good enough, and lives there by its
## style's dials. Or it `looks` on for as many seasons without raiding, which shows what is due to the country it sees meanwhile.
class Counted:
	extends RefCounted
	var raids := 0
	var looks := false
	var style: PackedFloat64Array

	func _init(of: int, by: PackedFloat64Array, only_looks: bool = false) -> void:
		raids = of
		looks = only_looks
		style = by.duplicate()
		style[Bots.LEAST] = INF
		style[Bots.FEUD] = 0.0

	func settles(game: Career, band: int) -> bool:
		return (game.age(band) if looks else game.deeds[band].filter(func(line: Array) -> bool: return line[Career.WHAT] in TRIED).size()) >= raids

	func act(game: Career, band: int, bands: Array) -> void:
		if game.land[band] == Career.NOBODY:
			if Bots.winters(game, band, style[Bots.WINTER]):
				game.go_home(band)
				return
			game.visit(band, Bots.target(game, band, style))
			var empty := Land.pick(game.known(band), true)
			if takes(game, band, empty):
				game.settle(band, empty, "settled")
			elif not looks and not settles(game, band):
				Bots.raid(game, band, Bots.prey(game, band), bands)
		if game.land[band] != Career.NOBODY:
			game.bring(band, style[Bots.BRING] * game.hoard[band])

	func takes(game: Career, band: int, site: Array) -> bool:
		return not site.is_empty() and game.land[band] == Career.NOBODY and settles(game, band) and good(game, band, site, style[Bots.BRING])

	func answers(_game: Career, _site: Array, _band: int, choices: Array) -> Array:
		return choices[0]

	static func good(game: Career, band: int, site: Array, spend: float) -> bool:
		return Bots.own(game, band, site[Land.LIVING], site[Land.PEOPLE], spend) >= Bots.own(game, band, GOOD, 0.0, spend) - 1e-9


func report(runs: Array[Dictionary]) -> void:
	var by := func(kind: String) -> Array: return runs.filter(func(run: Dictionary) -> bool: return run.kind == kind)
	var evolved: Array = by.call("evolved")
	print("\nDIALS, mean of a run's bands by generation; (spread within a population); z from drift")
	for kind: String in ["drift", "evolved"]:
		_dials(kind, by.call(kind), by.call("drift"))
	print("\nTHE GAME, a figure a game of %d seasons unless it says otherwise" % Career.SEASONS)
	var all := numbers(evolved)
	for key: String in all[0]:
		print("  %-52s %s" % [key, _told(all.map(func(one: Dictionary) -> float: return one[key]))])
	_before(evolved)
	_chronicle(evolved)


static func _told(values: Array, form: String = "%.2f") -> String:
	return (form + "+-" + form) % [Old.mean(values), Old.deviation(values)]


static func mean_style(people: Array) -> PackedFloat64Array:
	return PackedFloat64Array(range(people[0].size()).map(func(dial: int) -> float:
		return Old.mean(people.map(func(style: PackedFloat64Array) -> float: return style[dial]))))


func _dials(kind: String, runs: Array, drift: Array) -> void:
	for dial in BAND_NAMES.size():
		var line := "  %-8s%-7s" % [kind, BAND_NAMES[dial]]
		var ends := func(of: Array, shown: int) -> Array: return of.map(func(run: Dictionary) -> float: return mean_style(run.bands[shown])[dial])
		for shown in SHOWN.size():
			line += "  gen %3d %s (%.2f)" % [SHOWN[shown], _told(ends.call(runs, shown)), Old.mean(runs.map(func(run: Dictionary) -> float:
				return Old.deviation(run.bands[shown].map(func(style: PackedFloat64Array) -> float: return style[dial]))))]
		var own: Array = ends.call(runs, LAST)
		var other: Array = ends.call(drift, LAST)
		line += "  z %5.1f" % ((Old.mean(own) - Old.mean(other)) / sqrt(Old.deviation(own) ** 2 / own.size() + Old.deviation(other) ** 2 / other.size()))
		print(line + ("  by run " + " ".join(own.map(func(value: float) -> String: return "%.2f" % value)) if kind != "drift" else ""))


## What GAMES games of each run's last bands come to, a dictionary a run with the same keys.
func numbers(runs: Array) -> Array[Dictionary]:
	_runs = runs
	_numbers.assign(runs.map(func(_run: Dictionary) -> Dictionary: return {}))
	Run.parallel(_measure, runs.size())
	return _numbers


func _measure(index: int) -> void:
	var told := {}
	var add := func(key: String, by: float) -> void: told[key] = told.get(key, 0.0) + by
	for key: String in ["roaming in the mean", "roaming at most", "seasons with nobody roaming"] + DATES.map(
			func(date: int) -> String: return "roaming after %d" % date) + ["with land after 200"] + COUNTED:
		told[key] = 0.0
	var at := Career._row(Career.planets, 0.0)
	var settled := {"settled": [0, 0], "given": [0, 0], "shared": [0, 0]}
	var tried := [0, 0]
	var seasons := [0, 0]
	var given := [0, 0, 0, 0]  # of those given land: raids and seasons before, raids and seasons since
	var ages := []
	var money := {"settled unraided": [], "raided, then land": [], "raided, no land": [], "neither": []}
	for turn in GAMES:
		var game := Career.new(hash([index, turn, "measure"]))
		var bands := []
		var most := 0
		while game.season < Career.SEASONS:
			Bots.play_season(game, bands, _runs[index].bands[LAST])
			var roam := Array(game.out).filter(func(band: int) -> bool: return game.land[band] == Career.NOBODY).size()
			seasons[0] += roam
			seasons[1] += game.out.size() - roam
			most = maxi(most, roam)
			add.call("roaming in the mean", float(roam) / Career.SEASONS)
			add.call("seasons with nobody roaming", float(roam == 0))
			if game.season in DATES:
				add.call("roaming after %d" % game.season, roam)
		add.call("roaming at most", most)
		add.call("with land after 200", game.out.size() - Array(game.out).filter(func(band: int) -> bool: return game.land[band] == Career.NOBODY).size())
		for deed in game.history:
			if deed[1] in COUNTED:
				add.call(deed[1], 1.0)
			if deed[1] in TRIED:
				at[deed[3]] += 1.0
		for band in game.force.size():
			var raids := 0  # before he got land
			var got := false
			var gift := -1
			var last := game.season
			for deed: Array in game.deeds[band]:
				if deed[1] in TRIED:
					raids += int(not got)
					tried[int(got)] += 1
					given[2] += int(gift >= 0)
				elif deed[1] in settled:
					settled[deed[1]][int(raids > 0)] += int(not got)
					if not got and deed[1] != "settled":
						gift = deed[0]
						given[0] += raids
						given[1] += deed[0] - game.deeds[band][0][0] + 1
					got = true
				elif deed[1] == "dead":
					last = deed[0]
					ages.append(deed[0] - game.deeds[band][0][0])
			given[3] += last - gift if gift >= 0 else 0
			if game.deeds[band][0][0] <= JUDGED:
				money[("raided, then land" if raids else "settled unraided") if got else "raided, no land" if raids else "neither"].append(100.0 * game.score(band))
	for key: String in told:
		told[key] /= GAMES
	told["age at death"] = Old.mean(ages)
	var first := 0
	for how: String in settled:
		first += settled[how][0] + settled[how][1]
	for how: String in settled:
		told["of the first land, %s" % how] = float(settled[how][0] + settled[how][1]) / maxi(first, 1)
		told["of those %s, had raided" % how] = float(settled[how][1]) / maxi(settled[how][0] + settled[how][1], 1)
	told["raids tried a season without land"] = float(tried[0]) / maxi(seasons[0], 1)
	told["raids tried a season after getting land"] = float(tried[1]) / maxi(seasons[1], 1)
	told["raids tried a season by those given land, before"] = float(given[0]) / maxi(given[1], 1)
	told["raids tried a season by those given land, since"] = float(given[2]) / maxi(given[3], 1)
	for who: String in money:
		told["money of a life in hundredths: %s" % who] = Old.mean(money[who])
		told["share of lives: %s" % who] = float(money[who].size()) / maxi(money.values().reduce(func(sum: int, list: Array) -> int: return sum + list.size(), 0), 1)
	told.merge(by_distance(at))
	_numbers[index] = told


## How raids lie over the planets by their distance from home: the share on the nearest, and the correlation of the two over all.
static func by_distance(at: PackedFloat64Array) -> Dictionary:
	var far: Array = range(Career.planets).map(func(planet: int) -> float: return Career.voyages.home_ly[planet])
	var sum: float = maxf(Old.mean(Array(at)) * at.size(), 1.0)
	var both := 0.0
	for planet in at.size():
		both += (at[planet] - Old.mean(Array(at))) * (far[planet] - Old.mean(far)) / at.size()
	var spread := 0.0
	var wide := 0.0
	for planet in at.size():
		spread += (at[planet] - Old.mean(Array(at))) ** 2 / at.size()
		wide += (far[planet] - Old.mean(far)) ** 2 / at.size()
	return {"share of raids on Alpha Centauri": at[0] / sum, "raids and distance from home, correlation": both / maxf(sqrt(spread * wide), 1e-9)}


## Money by the raids a band tries before it takes land, one more among the evolved, in a season drawn for each life.
func _before(evolved: Array) -> void:
	print("\nRAIDS BEFORE SETTLING, by the wear of a season in space: money of a life in hundredths of a season of the best land (standard error);")
	print("in brackets what it earned in %d seasons, spent or not. The last line: a band that instead looks on so many seasons without raiding" % FIRST)
	_runs = evolved
	print("  %-9s" % "wear" + "".join(BEFORE.map(func(many: int) -> String: return "%-22s" % ("never" if many == BEFORE[-1] else str(many)))))
	_runs = evolved
	for part in WEARS:
		_row("%.3f" % (part * Career.WEAR), part * Career.WEAR, false)
	_row("looks", Career.WEAR, true)


## A line of that table, the last for a band that only looks on for as many seasons.
func _row(called: String, wear: float, looks: bool) -> void:
	var line := "  %-9s" % called
	for many in BEFORE.slice(0, -1 if looks else BEFORE.size()):
		one_more(many, {"wear": wear}, looks, ALIKE)
		line += "%-22s" % ("%.0f (%.0f) [%.0f]" % [Old.mean(_lives), Old.deviation(_lives) / sqrt(ALIKE), Old.mean(_early)])
	print(line)


## Leads `count` lives of such a band in games with some `figures` changed. Leaves the money of each in _lives, and what it earned in FIRST
## seasons in _early.
func one_more(many: int, figures: Dictionary, looks: bool, count: int) -> void:
	_lives.assign(Career._row(count, 0.0))
	_early.assign(Career._row(count, 0.0))
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_one.bind(many, figures, looks), count, -1, true))


func _one(index: int, many: int, figures: Dictionary, looks: bool) -> void:
	var pool: Array = _runs[index % _runs.size()].bands[LAST]
	var game := Career.new(hash([index, "before"]))
	for figure: String in figures:
		game.set(figure, figures[figure])
	var bands := []
	var starts := hash([index, "starts"]) % (JUDGED + 1)
	while game.season < starts:
		Bots.play_season(game, bands, pool)
	var band := game.set_out()
	bands.append(Counted.new(many, mean_style(pool), looks))
	while game.alive(band) and game.age(band) < Career.LIFE:
		Bots.play_season(game, bands, pool)
		if game.age(band) <= FIRST:
			_early[index] = earned(game, band)
	_lives[index] = 100.0 * game.score(band)


## What a band has had so far, whether it has kept it or spent it on people.
static func earned(game: Career, band: int) -> float:
	var spent := 0.0
	for deed: Array in game.deeds[band]:
		spent += deed[4] if deed[1] == "brought" else 0.0
	return 100.0 * (game.score(band) + spent)


## The life of the middle one of those who raided and then got land, by the season they got it.
func _chronicle(evolved: Array) -> void:
	var settlers := []
	for from_seed in GAMES:
		var game := _game(evolved, from_seed)
		for band in game.force.size():
			var whats: Array = game.deeds[band].map(func(deed: Array) -> String: return deed[1])
			var got := whats.find_custom(func(what: String) -> bool: return what in Career.LANDED)
			if got > 0 and whats.slice(0, got).has("raid"):
				settlers.append([game.deeds[band][got][0] - game.deeds[band][0][0], from_seed, band])
	if settlers.is_empty():
		return
	settlers.sort()
	var median: Array = settlers[settlers.size() / 2]
	print("\nA CAREER (game %d, band %d): the median by season of land of %d who raided and then had it" % [median[1], median[2], settlers.size()])
	tell(_game(evolved, median[1]), median[2], TELLING, func(text: String) -> void: print(text))


func _game(evolved: Array, from_seed: int) -> Career:
	return Bots.play(Career.new(from_seed), [], evolved[from_seed % evolved.size()].bands[LAST])


static func sentence(deed: Array, telling: Dictionary) -> String:
	var words: Array = [Career.voyages.names[deed[3]]]
	if telling[deed[1]].contains("%d"):
		words.insert(0 if deed[1] in ["paid", "brought"] else 1, roundi(100 * deed[4]))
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
			say.call("  Season %d: goes home with loot of %d; crew and fuel cost %d." % [deed[0] + 1, roundi(100 * deed[4]), roundi(100 * deed[5])])
			continue
		say.call("  Season %d: %s" % [deed[0] + 1, STRANDED if what == "dead" and deed[3] == Career.HOME else sentence(deed, telling)])
		if what == "dead":
			say.call("  It had put by %d, and %d was lost with it." % [roundi(100 * deed[4]), roundi(100 * deed[5])])
			return
	var ending := "holding land on %s" % Career.voyages.names[game.place[band]] if game.land[band] != Career.NOBODY else "without land"
	say.call("  After season %d it is %s, and worth %d." % [game.season, ending, roundi(100 * game.score(band))])
