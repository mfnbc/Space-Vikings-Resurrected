extends Node
## Holds data/stars.json and scripts/core/star_chart.gd: famous stars are where others have measured them, and every world is
## marked known or projected.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_star_chart.tscn

const StarChart = preload("res://scripts/core/star_chart.gd")

const LY := 3.261563777  ## light-years in a parsec
## Right ascension (h, min), declination (degrees, min) and parallax (arcseconds) from another source than the chart's: the RECONS
## list of the hundred nearest systems, 1 January 2012, http://www.recons.org/TOP100.posted.htm, means of measurements from the ground,
## Hipparcos and Hubble, before Gaia.
const FAMOUS := {
	"Alpha Centauri": [14, 39.6, -60, 50, 0.74723],
	"Barnard's Star": [17, 57.8, 4, 42, 0.54551],
	"Wolf 359": [10, 56.5, 7, 1, 0.41910],
	"Lalande 21185": [11, 3.3, 35, 58, 0.39325],
	"Sirius": [6, 45.1, -16, 43, 0.38002],
	"Epsilon Eridani": [3, 32.9, -9, 27, 0.31122],
	"61 Cygni": [21, 6.9, 38, 45, 0.28608],
	"Procyon": [7, 39.3, 5, 13, 0.28517],
	"Tau Ceti": [1, 44.1, -15, 56, 0.27397],
	"Luyten's Star": [7, 27.4, 5, 14, 0.26623],
	"Kapteyn's Star": [5, 11.7, -45, 1, 0.25567],
	"Altair": [19, 50.8, 8, 52, 0.19540],
}

var _checked := 0
var _wrong := 0


func _ready() -> void:
	var chart := StarChart.new()
	_famous(chart)
	_systems(chart)
	_worlds(chart)
	print("checked %d, wrong %d" % [_checked, _wrong])
	get_tree().quit(1 if _wrong > 0 else 0)


func _is(what: String, right: bool) -> void:
	_checked += 1
	if not right:
		_wrong += 1
		print("WRONG: ", what)


func _famous(chart: StarChart) -> void:
	var numbers := {}
	for i in chart.systems.size():
		numbers[chart.systems[i].name] = i
	for star: String in FAMOUS:
		var due: Array = FAMOUS[star]
		_is(star + " is on the chart", numbers.has(star))
		if not numbers.has(star):
			continue
		var place := chart.places[numbers[star]]
		var far := LY / (due[4] as float)
		print("%-16s %6.2f light-years, elsewhere %6.2f" % [star, place.length(), far])
		_is(star + " is as far as elsewhere, to 1.5 %", absf(place.length() / far - 1.0) < 0.015)
		var ra := deg_to_rad((due[0] + due[1] / 60.0) * 15.0)
		var dec := deg_to_rad(due[2] + signf(due[2]) * due[3] / 60.0)
		var aim := Vector3(cos(dec) * cos(ra), cos(dec) * sin(ra), sin(dec))
		_is(star + " is in its place in the sky, to 0.3 degrees", rad_to_deg(place.angle_to(aim)) < 0.3)


func _systems(chart: StarChart) -> void:
	var names := {}
	var nearest := INF
	for i in chart.systems.size():
		var system: Dictionary = chart.systems[i]
		_is("%s is the only one of its name" % system.name, not names.has(system.name))
		names[system.name] = true
		_is("%s is within the limit" % system.name, chart.places[i].length() <= chart.limit + 0.01)
		_is("%s has a class with a rate" % system.name, chart.rates.has(system.class))
		_is("%s has its planets counted" % system.name, system.planets >= system.zone and system.zone >= system.get("known", []).size())
		_is("%s has a draw only if no planet is known in the zone" % system.name, system.has("draw") == (system.zone == 0))
		_is("%s has a fair draw" % system.name, system.get("draw", 0.5) >= 0.0 and system.get("draw", 0.5) < 1.0)
		for other in i:
			nearest = minf(nearest, chart.places[i].distance_to(chart.places[other]))
	print("%d systems, the nearest two %.2f light-years apart" % [chart.systems.size(), nearest])
	_is("the Sun comes first and is at the centre", chart.systems[0].name == "Sol" and chart.places[0] == Vector3.ZERO)
	_is("no star is there twice", nearest > 0.15)


func _worlds(chart: StarChart) -> void:
	var again := StarChart.new()
	var before := []
	for optimism: float in [0.0, 0.3, 1.0, 3.0]:
		var worlds := chart.worlds(optimism)
		_is("the draw is the same again", worlds == again.worlds(optimism))
		_is("a higher multiplier takes no world away", before.all(func(world: Dictionary) -> bool: return world in worlds))
		for world in worlds:
			var system: Dictionary = chart.systems[world.system]
			_is("%s is marked" % world.name, world.status in [StarChart.KNOWN, StarChart.PROJECTED])
			_is("%s is not known and projected at once" % world.name, (world.status == StarChart.KNOWN) == system.has("known"))
		before = worlds
		if optimism == 0.0:
			_is("without optimism only the known are left", worlds.all(func(world: Dictionary) -> bool: return world.status == StarChart.KNOWN))
	_is("Earth is known", chart.worlds()[0] == {"system": 0, "name": "Earth", "status": StarChart.KNOWN})
	# The draw against its own odds: at 1.0, within four standard deviations.
	var due := 0.0
	var spread := 0.0
	for system: Dictionary in chart.systems:
		due += chart.chance(system, 1.0)
		spread += chart.chance(system, 1.0) * (1.0 - chart.chance(system, 1.0))
	var drawn := chart.worlds(1.0).filter(func(world: Dictionary) -> bool: return world.status == StarChart.PROJECTED).size()
	print("projected at a multiplier of 1: %d, by the rates %.1f" % [drawn, due])
	_is("the draw follows the rates", absf(drawn - due) < 4.0 * sqrt(spread))
