extends RefCounted
## Which worlds of the real stars (star_chart.gd) a ship can sail between, and how far that is. Worked out once and shared.
## A voyage goes from one world to another past any stars, by at most JUMPS jumps of at most LONGEST_JUMP each, along the route of
## least light-years. Every world has a yard that makes the drive good again, so a longer way is several voyages with stops at worlds.
## A place is a world's number here: the planets, nearest to the Sun first, and Sol after them, so that -1 finds it as well.
## Known and projected worlds count alike. A world that no chain of voyages joins to Sol has no place: nobody could ever
## come there. Held by tests/check_career.gd.

const StarChart = preload("res://scripts/core/star_chart.gd")

const LONGEST_JUMP := 8.0  ## light-years
const JUMPS := 4

## By place: its system on the chart, its name, the planets one voyage away, the light-years home and the first stop on that way.
var systems := PackedInt32Array()
var names := PackedStringArray()
var near: Array[PackedInt32Array] = []
var home_ly := PackedFloat64Array()
var homeward := PackedInt32Array()
## By place and place: the voyage's light-years, INF where there is none, and its jumps.
var ly: Array[PackedFloat64Array] = []
var jumps: Array[PackedInt32Array] = []


func _init(chart: StarChart = StarChart.new()) -> void:
	var from := {}
	for world in chart.inhabitable():
		from[world] = routes(chart, world)
	var way := _way_home(from)
	for world: int in from:
		if world != 0 and way.has(world):
			systems.append(world)
	systems.append(0)
	for place in systems.size():
		var here := systems[place]
		names.append(chart.systems[here].name)
		home_ly.append(way[here][0])
		homeward.append(systems.find(way[here][1]) if way[here][1] != 0 else -1)
		near.append(PackedInt32Array())
		ly.append(PackedFloat64Array())
		jumps.append(PackedInt32Array())
		for other in systems.size():
			var route: Array = from[here].get(systems[other], [INF, PackedInt32Array()])
			ly[place].append(route[0])
			jumps[place].append(route[1].size())
			if route[0] < INF and other < systems.size() - 1:
				near[place].append(other)


## The planets a ship can sail to from a place in one voyage and have the fuel left for the way home, however many voyages that is.
func reach(place: int, fuel: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	for planet in near[place]:
		if ly[place][planet] + home_ly[planet] <= fuel:
			found.append(planet)
	return found


## By system that one voyage from `from` can end at: [its light-years, the systems it calls at, the last being the end].
static func routes(chart: StarChart, from: int) -> Dictionary:
	var best := {}
	var ends := {from: [0.0, PackedInt32Array()]}
	for jump in JUMPS:
		var next := {}
		for at: int in ends:
			for to in chart.places.size():
				var leg := chart.places[at].distance_to(chart.places[to])
				if to == from or leg > LONGEST_JUMP or ends[at][0] + leg >= next.get(to, [INF])[0]:
					continue
				next[to] = [ends[at][0] + leg, ends[at][1] + PackedInt32Array([to])]
		for to: int in next:
			if next[to][0] < best.get(to, [INF])[0]:
				best[to] = next[to]
		ends = next
	return best


## By world that voyages join to Sol: [the least light-years there, the first stop on the way].
static func _way_home(from: Dictionary) -> Dictionary:
	var way := {0: [0.0, 0]}
	var better := true
	while better:
		better = false
		for world: int in from:
			for stop: int in from[world]:
				if way.has(stop) and from[world][stop][0] + way[stop][0] < way.get(world, [INF])[0]:
					way[world] = [from[world][stop][0] + way[stop][0], stop]
					better = true
	return way
