extends Node
## Measures how the real stars are spaced for ships that jump, on data/stars.json. It is NOT a check and no rule: it prints tables.
## An outing leaves a habitable world and must be at a habitable world again after at most N jumps, each of at most L light-years. Fuel
## is at every star and does not limit it. An island is the worlds that outings join, one after another.
##
##   godot --headless --fixed-fps 60 --path . res://tests/star_run.tscn
##   ... res://tests/star_run.tscn -- WIDE DWARFS
##
## WIDE is a chart of the same kind with a larger LIMIT, to see what the edge of ours hides, and DWARFS the brown dwarfs, the last thing
## tools/make_star_chart.py can write.

const StarChart = preload("res://scripts/core/star_chart.gd")

const OPTIMISM := [0.3, 1.0, 3.0]
const JUMPS := [2, 3, 4, 6, 8]
const LENGTHS := [5.0, 8.0, 12.0, 20.0]
const SWEEP := [5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 14.0, 16.0, 20.0]
const FAR := 1 << 20

var chart := StarChart.new()


func _ready() -> void:
	_shells()
	for optimism: float in OPTIMISM:
		_worlds(optimism)
	for optimism: float in OPTIMISM:
		_outings(optimism, chart.places, chart.inhabitable(optimism))
	for optimism: float in OPTIMISM:
		_islands(optimism)
	for optimism: float in OPTIMISM:
		for pair: Array in [[7.0, 6], [8.0, 4], [9.0, 3], [10.0, 2]]:
			_crossroads(optimism, pair[0], pair[1])
	_missing()
	print("done")
	get_tree().quit()


## Are far stars missing? Then the outer shells, all of the same volume, would hold fewer.
func _shells() -> void:
	print("Systems in four shells of equal volume round the Sun, nearest first (radii in light-years)")
	print("%-13s %5s %5s %5s %5s" % ["shell", "all", "M", "F G K", "D"])
	for shell in 4:
		var from := chart.limit * pow(shell / 4.0, 1.0 / 3.0)
		var to := chart.limit * pow((shell + 1) / 4.0, 1.0 / 3.0)
		var count := {"all": 0, "M": 0, "FGK": 0, "D": 0}
		for i in chart.systems.size():
			if chart.places[i].length() > from and chart.places[i].length() <= to:
				var kind: String = chart.systems[i].class
				count.all += 1
				count["FGK" if kind in ["F", "G", "K"] else kind] = count.get("FGK" if kind in ["F", "G", "K"] else kind, 0) + 1
		print("%5.1f - %5.1f %5d %5d %5d %5d" % [from, to, count.all, count.M, count.FGK, count.D])


func _worlds(optimism: float) -> void:
	var worlds := chart.worlds(optimism)
	var known := worlds.filter(func(world: Dictionary) -> bool: return world.status == StarChart.KNOWN).size()
	var homes := chart.inhabitable(optimism)
	var gaps := PackedFloat64Array()
	for a in homes:
		var gap := INF
		for b in homes:
			gap = minf(gap, chart.places[a].distance_to(chart.places[b])) if a != b else gap
		gaps.append(gap)
	gaps.sort()
	print("\nmultiplier %.1f: %d systems, %d known worlds, %d projected, in %d systems" % [optimism, chart.systems.size(), known,
		worlds.size() - known, homes.size()])
	print("to the nearest other habitable system, light-years: least %.1f, quarter %.1f, median %.1f, three quarters %.1f, most %.1f" % [
		gaps[0], _part(gaps, 0.25), _part(gaps, 0.5), _part(gaps, 0.75), gaps[-1]])


static func _part(sorted_values: PackedFloat64Array, part: float) -> float:
	return sorted_values[roundi(part * (sorted_values.size() - 1))]


## By system, those within a jump.
static func _roads(places: PackedVector3Array, length: float) -> Array[PackedInt32Array]:
	var roads: Array[PackedInt32Array] = []
	for i in places.size():
		roads.append(PackedInt32Array())
		for j in i:
			if places[i].distance_squared_to(places[j]) <= length * length:
				roads[i].append(j)
				roads[j].append(i)
	return roads


## By system, the fewest jumps from the nearest of `starts`, FAR if it is more than `most`. `shut` cannot be entered.
static func _jumps(roads: Array[PackedInt32Array], starts: PackedInt32Array, most: int, shut: int = -1) -> PackedInt32Array:
	var jumps := PackedInt32Array()
	jumps.resize(roads.size())
	jumps.fill(FAR)
	for start in starts:
		jumps[start] = 0
	var edge := starts
	var left := roads.size() - starts.size()
	for jump in range(1, most + 1):
		var next := PackedInt32Array()
		for from in edge:
			for to in roads[from]:
				if jumps[to] == FAR and to != shut:
					jumps[to] = jump
					next.append(to)
			if next.size() == left:
				return jumps
		left -= next.size()
		edge = next
	return jumps


## By world, the number of its island: worlds at most `most` jumps apart are of one island.
static func _join(from_home: Array, homes: PackedInt32Array, most: int) -> PackedInt32Array:
	var island := PackedInt32Array()
	island.resize(homes.size())
	island.fill(-1)
	for first in homes.size():
		if island[first] != -1:
			continue
		island[first] = first
		var edge := [first]
		while not edge.is_empty():
			var a: int = edge.pop_back()
			for b in homes.size():
				if island[b] == -1 and from_home[a][homes[b]] <= most:
					island[b] = first
					edge.append(b)
	return island


## The sizes of the islands, largest first.
static func _sizes(island: PackedInt32Array) -> Array:
	var sizes := {}
	for i in island:
		sizes[i] = sizes.get(i, 0) + 1
	var sorted_sizes := sizes.values()
	sorted_sizes.sort()
	sorted_sizes.reverse()
	return sorted_sizes


## Counts are over the worlds of our own chart, wherever `places` and `homes` reach.
func _outings(optimism: float, places: PackedVector3Array, homes: PackedInt32Array) -> void:
	var ours := range(homes.size()).filter(func(a: int) -> bool: return places[homes[a]].length() <= chart.limit)
	print("\nmultiplier %.1f, %d systems, %d of them habitable. Median over the %d of our chart (a tenth see at most, a tenth at least)" % [
		optimism, places.size(), homes.size(), ours.size()])
	print("%4s %2s | %-22s %-18s | %-16s %-14s | %s" % ["L", "N", "one outing: systems", "other worlds", "any number: syst.", "other worlds",
		"islands (largest), worlds cut off alone"])
	for length: float in LENGTHS:
		var roads := _roads(places, length)
		var to_home := _jumps(roads, homes, JUMPS[-1])
		var from_home := []
		for home in homes:
			from_home.append(_jumps(roads, [home], JUMPS[-1]))
		for most: int in JUMPS:
			var island := _join(from_home, homes, most)
			var seen := {}  # by island, the systems seen on outings from its worlds
			var systems := PackedFloat64Array()
			var others := PackedFloat64Array()
			for a in homes.size():
				var jumps: PackedInt32Array = from_home[a]
				var count := 0
				var all: Dictionary = seen.get_or_add(island[a], {})
				for at in places.size():
					if at != homes[a] and jumps[at] + to_home[at] <= most:
						count += 1
						all[at] = true
				all[homes[a]] = true
				if places[homes[a]].length() > chart.limit:
					continue
				systems.append(count)
				others.append(Array(homes).filter(func(home: int) -> bool: return jumps[home] <= most).size() - 1)
			var all_systems := PackedFloat64Array()
			var all_others := PackedFloat64Array()
			for a: int in ours:
				all_systems.append(seen[island[a]].size() - 1)
				all_others.append(island.count(island[a]) - 1)
			var sizes := _sizes(PackedInt32Array(ours.map(func(a: int) -> int: return island[a])))
			print("%4.0f %2d | %-22s %-18s | %-16s  %-14s | %d (%d), %d" % [length, most, _middle(systems), _middle(others), _middle(all_systems),
				_middle(all_others), sizes.size(), sizes[0], sizes.count(1)])


static func _middle(values: PackedFloat64Array) -> String:
	values.sort()
	return "%d (%d, %d)" % [_part(values, 0.5), _part(values, 0.1), _part(values, 0.9)]


func _islands(optimism: float) -> void:
	var homes := chart.inhabitable(optimism)
	print("\nmultiplier %.1f: per cent of the %d habitable systems in the largest island, and the number of islands" % [optimism, homes.size()])
	print("   L " + "".join(JUMPS.map(func(most: int) -> String: return "%12s" % ("N = %d" % most))))
	for length: float in SWEEP:
		var roads := _roads(chart.places, length)
		var from_home := []
		for home in homes:
			from_home.append(_jumps(roads, [home], JUMPS[-1]))
		var line := "%4.0f " % length
		for most: int in JUMPS:
			var sizes := _sizes(_join(from_home, homes, most))
			line += "%12s" % ("%d%% (%d)" % [roundi(100.0 * sizes[0] / homes.size()), sizes.size()])
		print(line)


## The stars most used on the way. For every two worlds at most N jumps apart, each star between them gets its share of the shortest
## ways, and those are added up. A star splits if without it the worlds of its island fall apart.
func _crossroads(optimism: float, length: float, most: int) -> void:
	var homes := chart.inhabitable(optimism)
	var roads := _roads(chart.places, length)
	var use := PackedFloat64Array()
	use.resize(chart.places.size())
	var legs := 0
	var from_home := []
	var ways := []
	for home in homes:
		var jumps := _jumps(roads, [home], most)
		var count := PackedFloat64Array()
		count.resize(chart.places.size())
		count[home] = 1.0
		var order := range(chart.places.size()).filter(func(at: int) -> bool: return jumps[at] < FAR)
		order.sort_custom(func(a: int, b: int) -> bool: return jumps[a] < jumps[b])
		for at: int in order:
			for to in roads[at]:
				if jumps[to] == jumps[at] + 1:
					count[to] += count[at]
		from_home.append(jumps)
		ways.append(count)
	for a in homes.size():
		for b in a:
			var whole: int = from_home[a][homes[b]]
			if whole > most:
				continue
			legs += 1
			for at in chart.places.size():
				if from_home[a][at] + from_home[b][at] == whole and at != homes[a] and at != homes[b]:
					use[at] += ways[a][at] * ways[b][at] / ways[a][homes[b]]
	var order := range(use.size())
	order.sort_custom(func(a: int, b: int) -> bool: return use[a] > use[b])
	var islands := _sizes(_join(from_home, homes, most)).size()
	print("\nmultiplier %.1f, L %.0f, N %d: %d islands, %d pairs of worlds in reach. The most used stars:" % [optimism, length, most, islands, legs])
	var names := []
	for at: int in order.slice(0, 10):
		names.append("%s %.0f%%" % [chart.systems[at].name + ("*" if homes.has(at) else ""), 100.0 * use[at] / maxi(legs, 1)])
	print("  ", ", ".join(names), "   (* habitable)")
	var splits := []
	for at: int in order.slice(0, 150):
		if use[at] == 0.0:
			break
		var rest := PackedInt32Array(Array(homes).filter(func(home: int) -> bool: return home != at))
		var jumps := []
		for home in rest:
			jumps.append(_jumps(roads, [home], most, at))
		var sizes := _sizes(_join(jumps, rest, most))
		if sizes.size() > islands:
			splits.append([sizes.slice(1).reduce(func(sum: int, size: int) -> int: return sum + size, 0), chart.systems[at].name])
	print("   without one of these an island splits (%d of the 150 most used): %s" % [splits.size(),
		", ".join(splits.slice(0, 12).map(func(split: Array) -> String: return split[1]))])


## What stars the catalogue lacks could change: the outings again with a tenth of the red dwarfs taken away, and with the brown dwarfs.
func _missing() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var homes := chart.inhabitable()
	var fewer := chart.places.duplicate()
	for i in fewer.size():
		# Taken away: put where nothing reaches it.
		if chart.systems[i].class == "M" and not homes.has(i) and dice.randf() < 0.1:
			fewer[i] = Vector3(1e6 * (i + 1), 0, 0)
	print("\nWITH A TENTH OF THE RED DWARFS TAKEN AWAY")
	_outings(chart.multiplier, fewer, homes)
	var given := OS.get_cmdline_user_args()
	if given.size() < 2:
		return
	var wide := StarChart.new(given[0])
	print("\nTHE SAME WORLDS IN A CHART OF %.0f LIGHT-YEARS" % wide.limit)
	_outings(chart.multiplier, wide.places, wide.inhabitable(chart.multiplier))
	var more := chart.places.duplicate()
	for place: Array in JSON.parse_string(FileAccess.get_file_as_string(given[1])):
		more.append(Vector3(place[0], place[1], place[2]))
	print("\nWITH THE BROWN DWARFS ADDED")
	_outings(chart.multiplier, more, homes)
