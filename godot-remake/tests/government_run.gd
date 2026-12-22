extends Node
## Plays scripts/rules/government_rules.gd to see what emerges: when the office comes apart from the power, how long
## a figurehead lasts, and when the ruler behind him takes the office. It is NOT a check: it holds no answers,
## asserts nothing, prints three tables and three histories, and quits. Run it to look at the numbers while tuning them.
##
##   godot --headless --fixed-fps 60 --path . res://tests/government_run.tscn

const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

const ROUNDS := 300
const SEEDS := 50
const THREATS: Array[float] = [0.05, 0.2, 0.5]
const SANCTIONS: Array[float] = [0.0, 0.5, 0.8, 1.0]
## What the second table and the chronicle are played at.
const THREAT := 0.5
const SANCTION := 0.0
const CHRONICLE_SEEDS: Array[int] = [1, 2, 3]
const LEADS: Array[float] = [0.0, 0.5, 1.0]
## What the table of commanding holders is played at.
const LED_THREAT := 0.2
## Assertions before this round count as early.
const EARLY := 100
## Claims from here up count as high.
const HIGH_CLAIM := 0.5


func _ready() -> void:
	_by_threat_and_sanction()
	print("")
	_by_leads()
	print("")
	_moments()
	for from in CHRONICLE_SEEDS:
		print("")
		_chronicle(from)
	print("done")
	get_tree().quit()


func _by_threat_and_sanction() -> void:
	print("%d rounds, %d seeds; moves are per 100 rounds; the holder never leads a war" % [ROUNDS, SEEDS])
	_heading()
	for threat in THREATS:
		for sanction in SANCTIONS:
			_row(threat, sanction, 0.0)


func _by_leads() -> void:
	print("by how often the holder leads his wars")
	_heading()
	for leads in LEADS:
		_row(LED_THREAT, SANCTION, leads)


func _heading() -> void:
	print("%-7s %-9s %-6s %-13s %-7s %-11s %-6s %-12s %-6s %-7s %-8s %-10s" % [
		"threat", "sanction", "leads", "figurehead %", "spell", "assertions", "won %", "usurpations", "won %",
		"crowns", "dropped", "mean claim"
	])


func _row(threat: float, sanction: float, leads: float) -> void:
	var tally := _play_all(threat, sanction, leads)
	var rounds := float(ROUNDS * SEEDS)
	var won: Array = tally.usurpations.filter(func(event: Dictionary) -> bool: return event.won)
	var dropped: int = won.filter(
		func(event: Dictionary) -> bool: return GovernmentRules.drops_office(event.prestige)
	).size()
	print("%-7.2f %-9.1f %-6.1f %-13.1f %-7s %-11.2f %-6s %-12.2f %-6s %-7.2f %-8.2f %-10.3f" % [
		threat,
		sanction,
		leads,
		100.0 * tally.figurehead_claims.size() / rounds,
		_mean(tally.spells, "%.1f"),
		tally.assertions.size() * 100.0 / rounds,
		_won(tally.assertions),
		tally.usurpations.size() * 100.0 / rounds,
		_won(tally.usurpations),
		(won.size() - dropped) * 100.0 / rounds,
		dropped * 100.0 / rounds,
		tally.claims / rounds,
	])


## What the office was worth when somebody moved, against what it was worth on the whole.
func _moments() -> void:
	var tally := _play_all(THREAT, SANCTION, 0.0)
	print("moves at threat %.1f, sanction %.1f, over %d seeds" % [THREAT, SANCTION, SEEDS])
	print("%-22s %-8s %-10s %-10s" % ["", "number", "claim", "prestige"])
	print("%-22s %-8d %-10s %-10s" % [
		"figurehead rounds", tally.figurehead_claims.size(), _mean(tally.figurehead_claims), _mean(tally.figurehead_prestiges)
	])
	for what: String in ["usurpations", "assertions"]:
		print("%-22s %-8d %-10s %-10s" % [
			what, tally[what].size(), _mean(_each(tally[what], "claim")), _mean(_each(tally[what], "prestige"))
		])
	print("%-22s %-12s %-6s %-11s %-13s" % ["holders replaced", "usurpations", "won %", "mean claim", "mean prestige"])
	for replaced in 5:
		var tries: Array = tally.usurpations.filter(
			func(event: Dictionary) -> bool: return mini(event.replaced, 4) == replaced
		)
		print("%-22s %-12d %-6s %-11s %-13s" % [
			"4 or more" if replaced == 4 else str(replaced),
			tries.size(),
			_won(tries),
			_mean(_each(tries, "claim")),
			_mean(_each(tries, "prestige")),
		])
	var early: Array = tally.assertions.filter(func(event: Dictionary) -> bool: return event.round < EARLY)
	print("assertions in the first %d rounds: %d of %d" % [EARLY, early.size(), tally.assertions.size()])
	var high := func(claim: float) -> bool: return claim >= HIGH_CLAIM
	print("claim %.1f or more: %d of %d assertions, %d of %d figurehead rounds" % [
		HIGH_CLAIM,
		_each(tally.assertions, "claim").filter(high).size(),
		tally.assertions.size(),
		tally.figurehead_claims.filter(high).size(),
		tally.figurehead_claims.size(),
	])


## One history, a line for every change of ruler and every move; the wars between are only counted.
func _chronicle(from: int) -> void:
	print("chronicle: threat %.1f, sanction %.1f, seed %d" % [THREAT, SANCTION, from])
	var state := GovernmentRules.new_state()
	var rng := RandomNumberGenerator.new()
	rng.seed = from
	var ruling: int = state.holder
	var wars := 0
	for i in ROUNDS:
		for event in GovernmentRules.play_round(state, THREAT, SANCTION, rng):
			if event.kind == "war":
				wars += 1
				continue
			print("round %3d: %s" % [i + 1, _told(event)])
		var now := GovernmentRules.ruler(state, THREAT)
		if now != ruling:
			print("round %3d: %d is now the ruler in fact, %d holds the office (claim %.2f, prestige %.2f), %d wars so far" % [
				i + 1, now, state.holder, state.actors[state.holder].claim, state.prestige, wars
			])
			ruling = now
	print("round %3d: the end; %d holds the office with claim %.2f and force %.2f, prestige %.2f, %d rules, %d wars" % [
		ROUNDS,
		state.holder,
		state.actors[state.holder].claim,
		state.actors[state.holder].force,
		state.prestige,
		ruling,
		wars,
	])


func _told(event: Dictionary) -> String:
	var standing := "(claim %.2f, prestige %.2f)" % [event.claim, event.prestige]
	if event.kind == "assertion":
		var end := "wins back half of what he had" if event.won else "loses and is replaced"
		return "holder %d %s asserts himself against %d and %s" % [event.actor, standing, event.against, end]
	var outcome := "fails and loses half of what he had"
	if event.won:
		outcome = "drops the office" if GovernmentRules.drops_office(event.prestige) else "takes the crown"
	return "%d moves against holder %d %s and %s" % [event.actor, event.against, standing, outcome]


## Plays every seed. Events carry their round, and how many holders were replaced since the office last changed hands
## by usurpation. A spell is a run of rounds that end with a figurehead; one still going at the end counts as it is.
func _play_all(threat: float, sanction: float, leads: float) -> Dictionary:
	var tally := {
		"figurehead_claims": [], "figurehead_prestiges": [], "spells": [], "assertions": [], "usurpations": [], "claims": 0.0
	}
	for from in SEEDS:
		var state := GovernmentRules.new_state()
		var rng := RandomNumberGenerator.new()
		rng.seed = from
		var spell := 0
		var replaced := 0
		for i in ROUNDS:
			for event in GovernmentRules.play_round(state, threat, sanction, rng, leads):
				if event.kind == "war":
					continue
				event.round = i
				event.replaced = replaced
				if event.kind == "assertion":
					tally.assertions.append(event)
					replaced += int(not event.won)
				else:
					tally.usurpations.append(event)
					replaced = 0 if event.won else replaced
			var claim: float = state.actors[state.holder].claim
			tally.claims += claim
			if GovernmentRules.has_figurehead(state, threat):
				tally.figurehead_claims.append(claim)
				tally.figurehead_prestiges.append(state.prestige)
				spell += 1
			elif spell > 0:
				tally.spells.append(spell)
				spell = 0
		if spell > 0:
			tally.spells.append(spell)
	return tally


func _each(events: Array, what: String) -> Array:
	return events.map(func(event: Dictionary) -> float: return event[what])


## The mean of some numbers, "-" if there are none.
func _mean(numbers: Array, shape: String = "%.3f") -> String:
	if numbers.is_empty():
		return "-"
	return shape % (numbers.reduce(func(sum: float, number: float) -> float: return sum + number, 0.0) / numbers.size())


func _won(events: Array) -> String:
	if events.is_empty():
		return "-"
	return "%.0f" % (100.0 * events.filter(func(event: Dictionary) -> bool: return event.won).size() / events.size())
