extends RefCounted
## The headless game: all state in one plain Dictionary and one seeded RandomNumberGenerator, a menu of the
## legal actions from where the ship is parked, and one action applied at a time as an Array of event
## dictionaries for a later film to read. No Node, no screen, no autoload; the rules are called on plain
## values, so the same seed and the same action ids give the same events every time.
##
##   godot --headless --path . res://tests/check_game_core.tscn

const NavigatorRules = preload("res://scripts/rules/navigator_rules.gd")
const ApproachRules = preload("res://scripts/rules/approach_rules.gd")

## Where the ship starts: nearly free to leave, and flat space already.
const START_PLACE := "L2"
## The stardate the game opens on.
const START_STARDATE := 100.0
## How long a stay at a rung lasts, in days.
const HOLD_DAYS := 10.0
## How long the whole campaign runs, in days of stardate.
const MAX_DAYS := 3650.0

## Everything the game knows: {"seed", "parked_at", "energy", "stardate", "turn"}.
var state: Dictionary = {}
## The one source of chance; seeded by setup() so a run replays.
var rng := RandomNumberGenerator.new()


## A new game at `seed_value`: the ship parked at START_PLACE with a full tank.
func setup(seed_value: int) -> void:
	rng.seed = seed_value
	state = {
		"seed": seed_value,
		"parked_at": START_PLACE,
		"energy": ApproachRules.ENERGY_FULL,
		"stardate": START_STARDATE,
		"turn": 0,
	}


## Whether the campaign's time is up.
func is_over() -> bool:
	return state.stardate > START_STARDATE + MAX_DAYS


## The menu now: one entry per affordable move from where the ship is parked, plus a hold, each
## {"id", "kind", "label", "to", "energy", "days", "burn", "share", "exposed", "left"}. Empty when over.
func legal_actions() -> Array:
	if is_over():
		return []
	var rows: Array = []
	for card in NavigatorRules.moves(state.parked_at, state.energy):
		if not card.affordable:
			continue
		rows.append(_action("move:" + String(card.to), "move", card))
	var hold_card := NavigatorRules.hold(state.parked_at, HOLD_DAYS, state.energy)
	if hold_card.affordable:
		rows.append({
			"id": "hold",
			"kind": "hold",
			"label": "HOLD %d DAYS" % int(HOLD_DAYS),
			"to": String(hold_card.to),
			"energy": float(hold_card.energy),
			"days": float(hold_card.days),
			"burn": float(hold_card.burn),
			"share": float(hold_card.share),
			"exposed": bool(hold_card.exposed),
			"left": float(hold_card.left),
		})
	return rows


## One legal action as a menu entry, its fields taken straight from the navigator's card.
func _action(id: String, kind: String, card: Dictionary) -> Dictionary:
	return {
		"id": id,
		"kind": kind,
		"label": String(card.name),
		"to": String(card.to),
		"energy": float(card.energy),
		"days": float(card.days),
		"burn": float(card.burn),
		"share": float(card.share),
		"exposed": bool(card.exposed),
		"left": float(card.left),
	}


## Charges `id` against the state and returns the events it made. An id that is not on the menu now changes
## nothing and answers with one "illegal" event.
func apply(id: String) -> Array:
	var chosen := {}
	for action in legal_actions():
		if action.id == id:
			chosen = action
			break
	if chosen.is_empty():
		return [{"type": "illegal", "id": id}]
	var from: String = state.parked_at
	state.energy = maxf(float(state.energy) - float(chosen.energy), 0.0)
	state.stardate = float(state.stardate) + float(chosen.days) * NavigatorRules.STARDATE_PER_DAY
	state.parked_at = String(chosen.to)
	state.turn = int(state.turn) + 1
	return [{
		"type": String(chosen.kind),
		"from": from,
		"to": String(chosen.to),
		"energy": float(chosen.energy),
		"days": float(chosen.days),
		"burn": float(chosen.burn),
		"share": float(chosen.share),
		"exposed": bool(chosen.exposed),
		"stardate": float(state.stardate),
		"left": float(state.energy),
	}]
