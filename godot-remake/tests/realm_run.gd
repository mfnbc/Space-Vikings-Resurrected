extends Node
## Plays scripts/rules/realm_rules.gd through, for every government policy against every band policy:
## GAMES games of ROUNDS rounds each, game g seeded with g so a run can be replayed. It is not a check --
## it prints one aligned line per pairing, to see what the numbers do when bots play them. Each round the
## band chooses its action and the realm its answer from their policies, then the round is played; a game
## ends early once the band rules the realm.
##
##   godot --headless --path . res://tests/realm_run.tscn

const RealmRules = preload("res://scripts/rules/realm_rules.gd")

## Games per pairing and rounds in a game.
const GAMES := 200
const ROUNDS := 60


func _ready() -> void:
	print("%-10s %-11s %6s %7s %7s %6s %7s %8s %8s %9s" % [
		"government", "band", "ruled", "settled", "title", "seats", "output", "treasury", "force", "credits",
	])
	for gov_name in RealmRules.GOV_POLICIES:
		var gov: Dictionary = RealmRules.GOV_POLICIES[gov_name]
		for band_name in RealmRules.BAND_POLICIES:
			var band_policy: Dictionary = RealmRules.BAND_POLICIES[band_name]
			print("%-10s %-11s%s" % [gov_name, band_name, _line(gov, band_policy)])
	get_tree().quit(0)


## One aligned line of means over the GAMES games of this pairing.
func _line(gov: Dictionary, band_policy: Dictionary) -> String:
	var ruled := 0
	var settled := 0
	var title := 0.0
	var seats := 0
	var output := 0.0
	var treasury := 0.0
	var force := 0.0
	var credits := 0.0
	for game_seed in GAMES:
		var world := _game(gov, band_policy, game_seed)
		if bool(world.realm.ruled_by_band):
			ruled += 1
		if bool(world.band.settled):
			settled += 1
		title += float(world.realm.title)
		seats += int(world.realm.seats)
		output += float(world.realm.output)
		treasury += float(world.realm.treasury)
		force += float(world.band.force)
		credits += float(world.band.credits)
	return " %6.3f %7.3f %7.3f %6.1f %7.3f %8.3f %8.3f %9.3f" % [
		float(ruled) / GAMES, float(settled) / GAMES, title / GAMES, float(seats) / GAMES,
		output / GAMES, treasury / GAMES, force / GAMES, credits / GAMES,
	]


## One game of ROUNDS rounds between the two policies: each round the band chooses its action and the
## realm its answer, then the round is played. It stops early once the band rules the realm.
func _game(gov: Dictionary, band_policy: Dictionary, game_seed: int) -> Dictionary:
	var world := [RealmRules.new_realm(), RealmRules.new_band()]
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed
	for i in ROUNDS:
		var action: String = RealmRules.choose_action(band_policy, world[0], world[1])
		var answer: String = RealmRules.choose_answer(gov, world[1])
		RealmRules.play_round(world[0], world[1], answer, action, rng)
		if bool(world[0].ruled_by_band):
			break
	return {"realm": world[0], "band": world[1]}
