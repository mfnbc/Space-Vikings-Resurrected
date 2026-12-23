extends RefCounted
## Measures and prints what evolve_run.gd bred: the dials, what rulers do and who topples them, the check on them by force
## and by greed, and whether any style beats everything. A figure a +- b is the mean and standard deviation over runs.

const Bots = preload("res://scripts/core/small_court_bots.gd")
const Court = preload("res://scripts/core/small_court.gd")
const Run = preload("res://tests/evolve_run.gd")

const NAMES: Array[String] = ["give", "even", "strong", "nerve", "promise", "honest", "turn"]
const SHOWN: Array[int] = [0, 50, 100, 200]
## Games a population is watched for; games a pair of populations, a random style and a finalist play each way.
const WATCHED := 100
const PAIR_GAMES := 150
const SCREEN_GAMES := 24
const FINAL_GAMES := 150
const RANDOMS := 300
const FINALISTS := 6
## Games of the champion against each population, and against the styles that seem to hold against him.
const TITLE_GAMES := 250
## A seat counts as paid from this share of the revenue; the best paid must have this much more than the next.
const PAID := 0.05
const AHEAD := 0.01
const BANDS := 5
## A dial has split when two groups explain this much of its variance (an even spread gives 0.75, a bell 0.64) and the
## smaller has at least this part of the population.
const TWO_GROUPS := 0.85
const LEAST_GROUP := 0.15
## Standard errors that make a difference count.
const SURE := 2.0

var _jobs: Array[Dictionary] = []


func report(runs: Array[Dictionary], lands: Array[float]) -> void:
	var drift := _of(runs, 0.0, "drift")
	print("\nDRIFT (selection by chance, %d runs)" % drift.size())
	_dials(drift, [])
	for land in lands:
		var evolved := _of(runs, land, "evolved")
		print("\n==== LAND %.1f" % land)
		_dials(evolved, drift)
		if not _of(runs, land, "unthreatened").is_empty():
			print("the same with nobody challenging")
			_dials(_of(runs, land, "unthreatened"), [])
		_rulers(runs, land)
		_runaway(evolved.map(func(run: Dictionary) -> Array: return run.snaps[200]), land)


func _of(runs: Array[Dictionary], land: float, kind: String) -> Array:
	return runs.filter(func(run: Dictionary) -> bool: return run.land == land and run.kind == kind)


static func means(people: Array[PackedFloat64Array]) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	for dial in Bots.DIALS:
		result.append(mean(people.map(func(style: PackedFloat64Array) -> float: return style[dial])))
	return result


static func mean(values: Array) -> float:
	return values.reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / maxi(values.size(), 1)


static func deviation(values: Array) -> float:
	var middle := mean(values)
	return sqrt(mean(values.map(func(value: float) -> float: return (value - middle) ** 2)) * values.size() / maxf(values.size() - 1, 1))


func _told(values: Array) -> String:
	return "%.2f+-%.2f" % [mean(values), deviation(values)]


## A row a dial: at each generation shown the runs' mean dial, their deviation and (the spread within a population); then
## how far a run's mean still moves in the last 100 generations and how often it swings by 0.2 and turns; in how many runs
## it has split; and how many standard errors it ends from where drift ends.
func _dials(runs: Array, drift: Array) -> void:
	print("%-8s %-19s %-19s %-19s %-19s %6s %6s %6s %6s" % (["dial"] + SHOWN + ["moves", "turns", "split", "z"]))
	for dial in Bots.DIALS:
		var line := "%-8s" % NAMES[dial]
		for generation in SHOWN:
			var ends := runs.map(func(run: Dictionary) -> float: return run.means[generation][dial])
			line += " %-19s" % ("%s (%.2f)" % [_told(ends), mean(runs.map(func(run: Dictionary) -> float:
				return deviation(_column(run.snaps[generation], dial))))])
		var late := runs.map(func(run: Dictionary) -> Array: return _column(run.means.slice(101), dial))
		line += " %6.2f %6.1f %6s" % [mean(late.map(deviation)), mean(late.map(_turns)),
			"%d/%d" % [runs.filter(func(run: Dictionary) -> bool: return _has_split(_column(run.snaps[200], dial))).size(), runs.size()]]
		if not drift.is_empty():
			var own := _column(runs.map(func(run: Dictionary) -> PackedFloat64Array: return run.means[200]), dial)
			var other := _column(drift.map(func(run: Dictionary) -> PackedFloat64Array: return run.means[200]), dial)
			line += " %6.1f" % ((mean(own) - mean(other)) / sqrt(deviation(own) ** 2 / own.size() + deviation(other) ** 2 / other.size()))
		print(line)


func _style(style: PackedFloat64Array) -> String:
	return " ".join(Array(style).map(func(dial: float) -> String: return "%.2f" % dial))


func _column(rows: Array, dial: int) -> Array:
	return rows.map(func(row: PackedFloat64Array) -> float: return row[dial])


func _turns(values: Array) -> float:
	var turns := 0
	var way := 0
	var far: float = values[0]
	for value: float in values:
		if way == 0 or (value - far) * way < 0.0:
			if absf(value - far) >= 0.2:
				turns += int(way != 0)
				way = 1 if value > far else -1
				far = value
		else:
			far = value
	return turns


func _has_split(values: Array) -> bool:
	values.sort()
	var middle := mean(values)
	var whole := 0.0
	for value: float in values:
		whole += (value - middle) ** 2
	var below := 0.0
	for i in values.size() - 1:
		below += values[i]
		var low := (i + 1.0) / values.size()
		var gap := below / (i + 1.0) - middle
		if minf(low, 1.0 - low) >= LEAST_GROUP and values.size() * gap * gap * low / (1.0 - low) > TWO_GROUPS * whole:
			return true
	return false


## What rulers do, by population: the random ones all runs start from, those bred by drift, unthreatened and evolved.
func _rulers(runs: Array[Dictionary], land: float) -> void:
	print("%-13s %-12s %-12s %-12s %-12s %-12s %-12s" % ["", "kept share", "keys paid", "pays nobody", "revenue", "reign", "word kept"])
	for kind: String in ["random", "drift", "unthreatened", "evolved"]:
		var source := _of(runs, 0.0 if kind == "drift" else land, "evolved" if kind == "random" else kind)
		_jobs.assign(source.map(func(run: Dictionary) -> Dictionary: return {"people": run.snaps[0 if kind == "random" else 200], "land": land}))
		if _jobs.is_empty():
			continue
		Run.parallel(_watch, _jobs.size())
		var line := "%-13s" % kind
		for pair: Array in [["share", "rounds"], ["keys", "paying"], ["alone", "rounds"], ["revenue", "rounds"],
				["rounds", "reigns"], ["kept", "due"]]:
			line += " %-12s" % _told(_jobs.map(func(job: Dictionary) -> float: return job[pair[0]] / maxf(job[pair[1]], 1.0)))
		print(line)
		if kind == "evolved":
			for i in source.size():
				var job := _jobs[i]
				print("    run %d: dials %s, kept %.2f, keys %.1f, reign %.1f, challenged %.0f%%" % [i, _style(source[i].means[200]),
					job.share / job.rounds, job.keys / job.paying, job.rounds / job.reigns,
					100.0 * mean(job.bands.map(func(band: Array) -> float: return band[1])) * job.bands.size() / job.rounds])
		# the drifted play the same on every land
		if kind == "evolved" or (kind == "drift" and land == 0.0):
			_topplers()
			_check()


func _watch(index: int) -> void:
	var job := _jobs[index]
	for what: String in ["rounds", "share", "keys", "paying", "alone", "revenue", "reigns", "due", "kept"]:
		job[what] = 0.0
	# for the best paid, other paid and unpaid: seats in all rounds, topplings, and the force they had
	job.seats = [[0, 0, 0.0], [0, 0, 0.0], [0, 0, 0.0]]
	# for each band of force, and in it of share kept: rounds, challenges, falls
	job.bands = range(BANDS * BANDS).map(func(_band: int) -> Array: return [0, 0, 0])
	var dice := RandomNumberGenerator.new()
	dice.seed = index
	for game in WATCHED:
		var court := Court.new(dice.randi(), job.land)
		var styles := _draw(job.people, Court.SEATS, dice)
		job.reigns += 1
		for turn in Court.ROUNDS:
			_watch_round(court, styles, job)


func _watch_round(court: Court, styles: Array[PackedFloat64Array], job: Dictionary) -> void:
	var ruler := court.ruler
	var force := court.force
	Bots.play_round(court, styles)
	var pays := court.split.duplicate()
	var share := pays[ruler]
	force = Court.drifted(force, pays, ruler)
	var strength := force[ruler]
	pays[ruler] = 0.0
	var sorted := pays.duplicate()
	sorted.sort()
	var squares := 0.0
	for seat in Court.SEATS:
		squares += pays[seat] ** 2
		if seat != ruler:
			var place := 2 if pays[seat] < PAID else (0 if pays[seat] == sorted[3] and sorted[3] > sorted[2] + AHEAD else 1)
			job.seats[place][0] += 1
			job.seats[place][1] += int(court.ruler == seat)
			job.seats[place][2] += force[seat]
	job.rounds += 1
	job.share += share
	job.alone += int(share > 1.0 - PAID)
	if share <= 1.0 - PAID:
		job.paying += 1
		job.keys += (1.0 - share) ** 2 / squares
	job.revenue += court.revenue
	job.reigns += int(court.ruler != ruler)
	job.due += absi(court.word)
	job.kept += int(court.word > 0)
	var band: Array = job.bands[mini(int(strength * BANDS), BANDS - 1) * BANDS + mini(int(share * BANDS), BANDS - 1)]
	band[0] += 1
	band[1] += int(court.challenger != Court.NOBODY)
	band[2] += int(court.ruler != ruler)


func _topplers() -> void:
	for place in 3:
		print("    toppled by %-11s %s of the times; falls to such a seat per 100 rounds %s, seats a round %s, its force %s" % [
			["best paid,", "other paid,", "unpaid,"][place],
			_told(_jobs.map(func(job: Dictionary) -> float: return job.seats[place][1] / maxf(job.reigns - WATCHED, 1.0))),
			_told(_jobs.map(func(job: Dictionary) -> float: return 100.0 * job.seats[place][1] / maxf(job.seats[place][0], 1.0))),
			_told(_jobs.map(func(job: Dictionary) -> float: return job.seats[place][0] / job.rounds)),
			_told(_jobs.map(func(job: Dictionary) -> float: return job.seats[place][2] / maxf(job.seats[place][0], 1.0)))])


## The chance a round of being challenged and of falling, all runs together, by force (rows) and share kept (columns).
func _check() -> void:
	print("    the check, rounds: challenged / falls in 100; rows the ruler's force, columns the share he keeps, in fifths")
	for row in BANDS + 1:
		var line := "    %-10s" % ("all" if row == BANDS else "%.1f-%.1f" % [row * 0.2, row * 0.2 + 0.2])
		for column in BANDS + 1:
			var sum := [0, 0, 0]
			for job in _jobs:
				for i in BANDS * BANDS:
					if (row == BANDS or i / BANDS == row) and (column == BANDS or i % BANDS == column):
						for j in 3:
							sum[j] += job.bands[i][j]
			line += " %-19s" % ("-" if sum[0] < 100 else "%d: %.0f / %.1f" % [sum[0], 100.0 * sum[1] / sum[0], 100.0 * sum[2] / sum[0]])
		print(line)


func _draw(people: Array, count: int, dice: RandomNumberGenerator) -> Array[PackedFloat64Array]:
	var styles: Array[PackedFloat64Array] = []
	for i in count:
		styles.append(people[dice.randi_range(0, people.size() - 1)])
	return styles


## One of "alone" among three of "crowd": "ratio" is his money over their mean, "z" the standard errors it is off theirs.
func _face(index: int) -> void:
	var job := _jobs[index]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([index, job.games])
	var his := []
	var gaps := []
	for game in job.games:
		var styles := _draw(job.crowd[game % job.crowd.size()], 3, dice)
		styles.append_array(_draw(job.alone[game % job.alone.size()], 1, dice))
		var kept := Run.play(styles, dice.randi(), job.land).kept
		his.append(kept[3])
		gaps.append(kept[3] - (kept[0] + kept[1] + kept[2]) / 3.0)
	job.ratio = mean(his) / maxf(mean(his) - mean(gaps), 1e-9)
	job.z = mean(gaps) / maxf(deviation(gaps) / sqrt(job.games), 1e-9)


## Plays each [alone, crowd] pair, both lists of populations, and returns the jobs.
func _faced(pairs: Array, games: int, land: float) -> Array[Dictionary]:
	_jobs.assign(pairs.map(func(pair: Array) -> Dictionary: return {"alone": pair[0], "crowd": pair[1], "games": games, "land": land}))
	Run.parallel(_face, _jobs.size())
	return _jobs.duplicate()


func _runaway(finals: Array, land: float) -> void:
	print("runaway: money of one among three others over theirs; 'beats' is by %.0f standard errors" % SURE)
	var pairs := []
	for alone: Array in finals:
		for crowd: Array in finals:
			if alone != crowd:
				pairs.append([[alone], [crowd]])
	var apart := _faced(pairs, PAIR_GAMES, land)
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var randoms := range(RANDOMS).map(func(_i: int) -> Array: return [Bots.random_style(dice)])
	var into := _faced(randoms.map(func(style: Array) -> Array: return [[style], finals]), SCREEN_GAMES, land)
	var among := _faced(randoms.map(func(style: Array) -> Array: return [finals, [style]]), SCREEN_GAMES, land)
	for told: Array in [["one run's evolved alone among another's", apart],
			["a random style alone among the evolved", into], ["one evolved among three of a random style", among]]:
		print("    %s: %s, beats them %d, loses %d of %d" % [told[0], _told(told[1].map(func(job: Dictionary) -> float: return job.ratio)),
			told[1].filter(func(job: Dictionary) -> bool: return job.z > SURE).size(),
			told[1].filter(func(job: Dictionary) -> bool: return job.z < -SURE).size(), told[1].size()])
	_title(_champion(randoms, into, finals, land), randoms, finals, land)


## The champion: of the random styles that did best alone and the mean dials of each run, played on fresh seeds against
## each evolved population, the one who gains most over them, alone among them and as three around one of them together.
func _champion(randoms: Array, into: Array[Dictionary], finals: Array, land: float) -> Array:
	var order := range(RANDOMS)
	order.sort_custom(func(a: int, b: int) -> bool: return into[a].ratio > into[b].ratio)
	var entrants := order.slice(0, FINALISTS).map(func(i: int) -> Array: return randoms[i])
	entrants.append_array(finals.map(func(people: Array) -> Array: return [means(people)]))
	var pairs := []
	for entrant: Array in entrants:
		for final: Array in finals:
			pairs.append_array([[[entrant], [final]], [[final], [entrant]]])
	var faced := _faced(pairs, FINAL_GAMES, land)
	var gains := range(entrants.size()).map(func(i: int) -> float:
		return mean(range(finals.size() * 2).map(func(j: int) -> float: return log(faced[i * finals.size() * 2 + j].ratio) * (1 - j % 2 * 2))))
	var best := gains.find(gains.max())
	print("    the champion is %s" % ("a random style" if best < FINALISTS else "the mean dials of run %d" % (best - FINALISTS)))
	return entrants[best]


## Does the champion beat everything? He meets every evolved population and every random style, alone among three of them
## and as three around one of them. Whoever is not behind him after a few games plays many more on fresh seeds.
func _title(champion: Array, randoms: Array, finals: Array, land: float) -> void:
	print("      his dials " + _style(champion[0]))
	for common: bool in [false, true]:
		var pairs := func(others: Array) -> Array: return others.map(func(other: Array) -> Array:
			return [[other], [champion]] if common else [[champion], [other]])
		var others := randoms.filter(func(style: Array) -> bool: return style != champion)
		var first := _faced(pairs.call(others), SCREEN_GAMES, land)
		var near := range(others.size()).filter(func(i: int) -> bool: return first[i].ratio >= 1.0 if common else first[i].ratio <= 1.0)
		var again := _faced(pairs.call(near.map(func(i: int) -> Array: return others[i])), TITLE_GAMES, land) if not near.is_empty() else first.slice(0, 0)
		var held := again.filter(func(job: Dictionary) -> bool: return job.z > -SURE if common else job.z < SURE)
		var beaten := again.filter(func(job: Dictionary) -> bool: return job.z > SURE if common else job.z < -SURE)
		var evolved := _faced(pairs.call(finals), TITLE_GAMES, land)
		print("      %s: against each population %s; of %d random styles %d near him, %d hold on many games, %d beat him%s" % [
			"one of them among three of him" if common else "alone among three of them",
			" ".join(evolved.map(func(job: Dictionary) -> String: return "%.2f%s" % [job.ratio, "*" if absf(job.z) > SURE else ""])),
			others.size(), near.size(), held.size(), beaten.size(),
			"" if beaten.is_empty() else ": " + " / ".join(beaten.slice(0, 3).map(func(job: Dictionary) -> String:
				var other: PackedFloat64Array = (job.alone if common else job.crowd)[0][0]
				return _style(other) + " (%.2f)" % job.ratio))])
