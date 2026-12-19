extends Node
## Runs the toy economy of scripts/rules/sim_rules.gd to see what emerges: every raider policy against
## every planet policy, 200 games of 40 rounds each, game g seeded with g so a row can be replayed.
## This is not a check and holds no answers -- it prints one aligned line per pairing and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/sim_run.tscn

const SimRules = preload("res://scripts/rules/sim_rules.gd")

## Games per pairing, rounds per game, and the seed of the first game.
const GAMES := 200
## Games per pairing where the planet answers by payoff, which is far dearer to play.
const CALC_GAMES := 50
const ROUNDS := 40


func _ready() -> void:
	print("raider policy   planet policy   credits     stake     treasury    damage    survived  granted")
	for raider_name in SimRules.RAIDER_POLICIES:
		for planet_name in SimRules.PLANET_POLICIES:
			_main_line(raider_name, planet_name)
		_main_line(raider_name, "calculator")

	print("")
	print("calculator planet, by starting cities")
	print("cities  raider policy   resist    tribute   grant     credits     stake     survived")
	for cities in [5, 6, 8, 10, 12]:
		for raider_name in ["raider", "patient"]:
			_calc_line(cities, raider_name)
	get_tree().quit(0)


func _main_line(raider_name: String, planet_name: String) -> void:
	var credits := 0.0
	var stake := 0.0
	var treasury := 0.0
	var damage := 0.0
	var survived := 0
	var granted := 0
	var games := CALC_GAMES if planet_name == "calculator" else GAMES
	for g in games:
		var end: Dictionary = _game(g, raider_name, planet_name, 8)
		credits += end.credits
		stake += end.stake
		treasury += end.treasury
		damage += end.damage
		survived += 1 if end.survived else 0
		granted += 1 if end.granted else 0
	print("%-13s  %-13s  %8.1f  %7.3f  %9.1f  %7.3f  %8.3f  %8.3f" % [
		raider_name, planet_name, credits / games, stake / games, treasury / games,
		damage / games, float(survived) / games, float(granted) / games])


## One row of the second table: how often the calculator planet gave each answer to a raiding raider,
## and what the games ended like.
func _calc_line(cities: int, raider_name: String) -> void:
	var resist := 0
	var tribute := 0
	var grant := 0
	var raids := 0
	var credits := 0.0
	var stake := 0.0
	var survived := 0
	for g in CALC_GAMES:
		var end: Dictionary = _game(g, raider_name, "calculator", cities)
		resist += end.resist
		tribute += end.tribute
		grant += end.grant
		raids += end.raids
		credits += end.credits
		stake += end.stake
		survived += 1 if end.survived else 0
	var r := float(resist) / raids if raids > 0 else 0.0
	var t := float(tribute) / raids if raids > 0 else 0.0
	var gr := float(grant) / raids if raids > 0 else 0.0
	print("%6d  %-13s  %7.3f  %7.3f  %7.3f  %9.1f  %7.3f  %8.3f" % [
		cities, raider_name, r, t, gr, credits / CALC_GAMES, stake / CALC_GAMES, float(survived) / CALC_GAMES])


## One game: the two policies choose each round's action and answer, the world plays it, and the game
## ends early when the raider's troops are gone. When planet_name is "calculator" the planet answers
## by payoff; otherwise it uses the named policy from PLANET_POLICIES.
func _game(game_seed: int, raider_name: String, planet_name: String, cities: int) -> Dictionary:
	var planet := SimRules.new_planet(cities)
	var raider := SimRules.new_raider()
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed
	var raider_policy: Dictionary = SimRules.RAIDER_POLICIES[raider_name]

	var granted := false
	var resist := 0
	var tribute := 0
	var grant := 0
	for i in ROUNDS:
		var action := SimRules.choose_action(raider_policy, raider)
		var answer := ""
		if action == "RAID":
			if planet_name == "calculator":
				answer = SimRules.payoff_answer(planet, raider, raider_policy)
			else:
				var planet_policy: Dictionary = SimRules.PLANET_POLICIES[planet_name]
				answer = SimRules.choose_answer(planet_policy, planet)
			match answer:
				"RESIST": resist += 1
				"TRIBUTE": tribute += 1
				"GRANT": grant += 1
		var events: Dictionary = SimRules.play_round(planet, raider, action, answer, rng)
		granted = granted or events.outcome == "grant"
		if raider.troops <= 0:
			break

	return {
		"credits": raider.credits,
		"stake": planet.stake,
		"treasury": planet.treasury,
		"damage": planet.damage,
		"survived": raider.troops > 0,
		"granted": granted,
		"resist": resist,
		"tribute": tribute,
		"grant": grant,
		"raids": resist + tribute + grant,
	}
