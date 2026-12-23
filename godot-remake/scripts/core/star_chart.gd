extends RefCounted
## The real stars near the Sun, read from data/stars.json, and which of them have a world. Data only: no rule of the game.
## What the fields mean, where they come from and how sure they are: data/STARS.md. Held by tests/check_star_chart.gd.
## A world is KNOWN (a confirmed planet of about Earth's size in the habitable zone, which is not to say anybody could live there)
## or PROJECTED (drawn by chance, from how often such planets are found round that class of star). The draw is part of the
## data, so it is the same for everyone, and a higher multiplier adds worlds and takes none away.

const PATH := "res://data/stars.json"
const KNOWN := "known"
const PROJECTED := "projected"

var limit: float
var multiplier: float  ## on all rates: the one number for optimism
var rates: Dictionary  ## by class of star, such planets a star
var systems: Array  ## nearest first, the Sun at 0
var places: PackedVector3Array  ## by system, light-years from the Sun; z is to the north celestial pole


func _init(path: String = PATH) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	limit = data.limit
	multiplier = data.multiplier
	rates = data.rates
	systems = data.systems
	for system: Dictionary in systems:
		places.append(Vector3(system.at[0], system.at[1], system.at[2]))


## The chance that a system has a projected world. None where a planet is known in the zone, of whatever size: that place is taken.
func chance(system: Dictionary, optimism: float = multiplier) -> float:
	return minf(1.0, rates[system.class] * optimism) if system.zone == 0 else 0.0


## All worlds, each {system (its number), name, status}.
func worlds(optimism: float = multiplier) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for i in systems.size():
		var system: Dictionary = systems[i]
		for planet: String in system.get("known", []):
			found.append({"system": i, "name": planet if i == 0 else system.name + " " + planet, "status": KNOWN})
		if system.get("draw", 1.0) < chance(system, optimism):
			found.append({"system": i, "name": system.name, "status": PROJECTED})
	return found


## The systems that have a world, by number, each once.
func inhabitable(optimism: float = multiplier) -> PackedInt32Array:
	var found := PackedInt32Array()
	for world in worlds(optimism):
		if found.is_empty() or found[-1] != world.system:
			found.append(world.system)
	return found
