extends Node
## Runs the toy economy of scripts/rules/sim_rules.gd to see what emerges: every raider policy against
## every planet policy, 200 games of 40 rounds each, game g seeded with g so a row can be replayed.
## This is not a check and holds no answers -- it prints one aligned line per pairing and quits.
##
##   godot --headless --fixed-fps 60 --path . res://tests/sim_run.tscn

const SimRules = preload("res://scripts/rules/sim_rules.gd")

## Games per pairing, rounds per game, and the seed of the first game.
const GAMES := 200
const ROUNDS := 40


func _ready() -> void:
	print("raider policy   planet policy   credits     stake     treasury    damage    survived  granted")
	for raider_name in SimRules.RAIDER_POLICIES:
		for planet_name in SimRules.PLANET_POLICIES:
			_line(raider_name, planet_name)
	get_tree().quit(0)


func _line(raider_name: String, planet_name: String) -> void:
	var credits := 0.0
	var stake := 0.0
	var treasury := 0.0
	var damage := 0.0
	var survived := 0
	var granted := 0
	for g in GAMES:
		var end: Dictionary = _game(g, raider_name, planet_name)
		credits += end.credits
		stake += end.stake
		treasury += end.treasury
		damage += end.damage
		survived += 1 if end.survived else 0
		granted += 1 if end.granted else 0
	print("%-13s  %-13s  %8.1f  %7.3f  %9.1f  %7.3f  %8.3f  %8.3f" % [
		raider_name, planet_name, credits / GAMES, stake / GAMES, treasury / GAMES,
		damage / GAMES, float(survived) / GAMES, float(granted) / GAMES])


## One game: the two policies choose each round's action and answer, the world plays it, and the game
## ends early when the raider's troops are gone.
func _game(game_seed: int, raider_name: String, planet_name: String) -> Dictionary:
	var planet := SimRules.new_planet()
	var raider := SimRules.new_raider()
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed
	var raider_policy: Dictionary = SimRules.RAIDER_POLICIES[raider_name]
	var planet_policy: Dictionary = SimRules.PLANET_POLICIES[planet_name]

	var granted := false
	for i in ROUNDS:
		var action := SimRules.choose_action(raider_policy, raider)
		var answer := ""
		if action == "RAID":
			answer = SimRules.choose_answer(planet_policy, planet)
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
	}
