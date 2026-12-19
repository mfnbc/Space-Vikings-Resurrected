extends RefCounted
## The table of places the ship can wait at: what it costs to stay and to leave, in energy. Nothing
## here is simulated -- a place is a row of numbers, first guesses to be tuned by play. No screen in
## it; tests/check_places_rules.gd holds its arithmetic to ApproachRules.energy_cost.

const ApproachRules = preload("res://scripts/rules/approach_rules.gd")

## The places, each {"name", "upkeep_dv" (delta-v per day, in v0 units), "leave_dv"}.
const PLACES := {
	"L1": {"name": "L1 SADDLE", "upkeep_dv": 0.004, "leave_dv": 0.05},
	"L2": {"name": "L2 SADDLE", "upkeep_dv": 0.004, "leave_dv": 0.05},
	# A circular orbit holds itself, and the air's drag at low orbit is left out for now.
	"GEOSYNC": {"name": "GEOSYNC", "upkeep_dv": 0.0, "leave_dv": 0.0},
	"LOW": {"name": "LOW ORBIT", "upkeep_dv": 0.0, "leave_dv": 0.0},
	"FLAT": {"name": "FLAT SPACE", "upkeep_dv": 0.0, "leave_dv": 0.0},
}


## The energy for staying `days` at `place`, in a ship holding `energy`. An unknown place costs nothing.
static func upkeep_energy(place: String, days: float, energy: float) -> float:
	if not PLACES.has(place):
		return 0.0
	var row: Dictionary = PLACES[place]
	return ApproachRules.energy_cost(row.upkeep_dv * days, energy)


## The energy to leave `place`, in a ship holding `energy`. An unknown place costs nothing.
static func leave_energy(place: String, energy: float) -> float:
	if not PLACES.has(place):
		return 0.0
	var row: Dictionary = PLACES[place]
	return ApproachRules.energy_cost(row.leave_dv, energy)
