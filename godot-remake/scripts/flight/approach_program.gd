extends RefCounted
## The arrival at a star, on the CRT console and the radar: the ship has come out of hyperspace at the
## edge of flat space and chooses how to approach. The radar (vector_radar.gd) has the passes plotted and
## numbered; the console has the same numbers as a menu, each with what it costs in energy, how long it
## gives to act on the planet, and whether it goes through the defender. The pick is paid for, the pass
## is flown as a film on the radar (slow near the planet, as its clock is cubed), and then the planet
## answers what it saw: it invites the ship to stay, pays to be left alone (at an outpost out of the well,
## which costs energy to reach, the ship not landing), or shuts its doors.
## What the passes cost and what the planet does is scripts/rules/approach_rules.gd; this shows it,
## asks, and keeps the time.
##
## Not the original's (it jumped and was there). In its place until the capture and the stay are built:
## when this is done the flight goes on as the original's, at the place the jump put the ship.

const ApproachRules = preload("res://scripts/rules/approach_rules.gd")

# Seconds.
const FILM := 16.0   ## the pass, from the edge in and out again
const ANSWER := 5.0  ## what the planet said
const REFUSAL := 2.5 ## why a pass was not taken

const NAME_WIDTH := 17

var _console: Node
var _radar: Control


## Runs the arrival to its end. `rnd` is RND(1). Returns what was done: {"card": the pass, "reaction",
## "tribute", "drain", "supplies"}.
func run(console: Node, radar: Control, rnd: Callable) -> Dictionary:
	_console = console
	_radar = radar
	var arriving := ApproachRules.arrival(rnd)
	var energy := GameState.ship_energy
	var cards := ApproachRules.cards(arriving, energy)
	var defender := GameState.orbital_defender_tier != 0 and not GameState.gf_planet_surrendered
	_radar.show_approach(cards, arriving.v_inf, defender)
	var pick := -1
	var said: Array = []
	while pick < 0:
		var choice: int = await _console.menu("APPROACH", _items(cards), said, _header(energy))
		if cards[choice - 1].affordable:
			pick = choice - 1
		else:
			said = ["NOT ENOUGH ENERGY FOR THAT."]
	var card: Dictionary = cards[pick]
	GameState.ship_energy = maxf(GameState.ship_energy - card.energy, 0.0)
	await _film(card, arriving.v_inf, pick, defender)
	var done := _answer(card)
	await _console.say(done.lines, ANSWER)
	_radar.end_approach()
	_console.close()
	GameState.last_approach = {"card": card.name, "reaction": done.reaction, "tribute": done.tribute, "drain": done.drain, "supplies": done.supplies}
	return {"card": card, "reaction": done.reaction, "tribute": done.tribute, "drain": done.drain, "supplies": done.supplies}


## The menu's lines above its items: where the ship is and what each column is.
func _header(energy: float) -> Array:
	var lines: Array = ["AT THE EDGE OF FLAT SPACE.  ENERGY %d" % int(energy),
			"   " + "PASS".rpad(NAME_WIDTH) + "BURN".lpad(4) + " " + "ACTION".lpad(6) + " " + "DEF"]
	return lines


func _items(cards: Array) -> Array:
	var items: Array = []
	for card in cards:
		var burn := "0" if card.free else str(maxi(roundi(card.energy), 1))
		var defender := "YES" if card.exposure > 0.0 else "NO"
		var row: String = String(card.name).rpad(NAME_WIDTH) + burn.lpad(4) + " " + ApproachRules.span_text(card.window).lpad(6) + " " + defender.lpad(3)
		items.append(row + ("" if card.affordable else " !"))
	return items


## The pass flown on the radar, the console reading out where the ship is. A key moves it on.
func _film(card: Dictionary, v_inf: float, index: int, defender: bool) -> void:
	var length: float = FILM * _console.pace
	var tree: SceneTree = _console.get_tree()
	var skipped := [false]
	_console.key_pressed.connect(func(_key: int) -> void: skipped[0] = true, CONNECT_ONE_SHOT)
	var elapsed := 0.0
	var half := ApproachRules.time_to_flat(card.rp, v_inf)
	var shell: float = ApproachRules.PLANET.defender + ApproachRules.PLANET.range
	while elapsed < length and not skipped[0]:
		var u := lerpf(-1.0, 1.0, elapsed / length)
		_radar.pick_approach(index, u)
		var state := ApproachRules.state_at(card.rp, v_inf, u)
		var passed := (half + signf(u) * pow(absf(u), 3.0) * half) # time since the arrival, in the units of time
		var lines: Array = ["-APPROACH-", card.name, "",
				"RANGE %.1f RADII" % state.x, "ELAPSED %s" % ApproachRules.span_text(passed)]
		if state.x <= 1.0 + ApproachRules.PLANET.reach and card.window > 0.0:
			lines.append("OVER THE PLANET")
		elif state.x <= shell and defender and card.exposure > 0.0:
			lines.append("IN THE DEFENDER'S SHELL")
		_console.show(lines)
		await tree.process_frame
		elapsed += _console.get_process_delta_time()
	_radar.pick_approach(index, 1.0)


## What the planet does, said, and what it did to the ship's purse and energy. {"lines", "reaction", "tribute"}.
func _answer(card: Dictionary) -> Dictionary:
	var here := GameState.current_planet
	var reaction := ApproachRules.reaction(card.menace, GameState.orbital_defender_tier,
			GameState.planet_population_scale[here], GameState.gf_planet_surrendered)
	var title := "-%s-" % GameState.STAR_NAMES[here]
	var paid := 0.0
	var drain := 0.0
	var supplies := 0.0
	var lines: Array
	match reaction:
		ApproachRules.Reaction.INVITE:
			lines = [title, "THE PLANET HAS HAILED US.", "", "THEY INVITE US TO STAY."]
		ApproachRules.Reaction.TRIBUTE:
			var terms := ApproachRules.tribute_terms(card.menace, GameState.planet_population_scale[here], GameState.ship_energy)
			if terms.reachable:
				GameState.ship_energy = GameState.ship_energy - terms.drain + terms.supplies
				GameState.credits = floorf(GameState.credits + terms.credits)
				paid = terms.credits
				drain = terms.drain
				supplies = terms.supplies
				lines = [title, "THE PLANET OFFERS TRIBUTE.", "WE SLING ROUND AND DOCK AT ITS", "OUTPOST BEYOND THE WELL, NOT", "LANDING: A GESTURE OF GOOD WILL.", "",
						"YOU ACCEPTED THE TRIBUTE.", "+%d CREDITS  +%d ENERGY" % [int(paid), int(supplies)], "-%d ENERGY TO GET THERE." % roundi(drain)]
			else:
				lines = [title, "THE PLANET OFFERS TRIBUTE", "AT ITS OUTPOST BEYOND THE WELL.", "", "WE HAVE NOT THE ENERGY TO", "REACH IT."]
		_:
			lines = [title, "EVERY DOOR AND WINDOW IS SHUT.", "", "THEY HOPE WE GO AWAY."]
	return {"lines": lines, "reaction": reaction, "tribute": paid, "drain": drain, "supplies": supplies}
