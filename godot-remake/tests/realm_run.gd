extends Node
## Plays scripts/rules/realm_rules.gd through, for every government in the table against every band policy:
## games per pairing (GAMES, or CALC_GAMES for the calculator) of ROUNDS rounds each, game g seeded with g
## so a run can be replayed. It is not a check -- it prints one aligned line per pairing, to see what the
## numbers do when bots play them. Each round the band chooses its action and the realm its answer, then
## the round is played; a game ends early once the band rules the realm. The band of a pairing starts as
## `band_for` its policy makes it, so it has already landed what that policy commits to before anything is
## granted.
##
##   godot --headless --path . res://tests/realm_run.tscn

const RealmRules = preload("res://scripts/rules/realm_rules.gd")

## Rounds in a game, and games per pairing: the fixed governments play GAMES, the calculator fewer, since
## it simulates futures every round while it is unsettled.
const ROUNDS := 60
const GAMES := 200
const CALC_GAMES := 40

## The governments in the table, by name in GOV_POLICIES; "calculator" is not one of them -- it reads the
## band's landed force and answers by payoff while the band is unsettled, and holds once it holds land.
const TABLE := ["resister", "payer", "granter", "calculator"]


func _ready() -> void:
	print("%-10s %-11s %6s %7s %7s %6s %7s %8s %8s %9s" % [
		"government", "band", "ruled", "settled", "title", "seats", "output", "treasury", "force", "credits",
	])
	for gov_name in TABLE:
		var games := CALC_GAMES if gov_name == "calculator" else GAMES
		for band_name in RealmRules.BAND_POLICIES:
			print("%-10s %-11s%s" % [gov_name, band_name, _line(gov_name, band_name, games)])
	get_tree().quit(0)


## One aligned line of means over `games` games of this pairing.
func _line(gov_name: String, band_name: String, games: int) -> String:
	var gov: Dictionary = RealmRules.GOV_POLICIES[gov_name] if gov_name in RealmRules.GOV_POLICIES else {}
	var band_policy: Dictionary = RealmRules.BAND_POLICIES[band_name]
	var ruled := 0
	var settled := 0
	var title := 0.0
	var seats := 0
	var output := 0.0
	var treasury := 0.0
	var force := 0.0
	var credits := 0.0
	for game_seed in games:
		var world := _game(gov, gov_name == "calculator", band_policy, game_seed)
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
		float(ruled) / games, float(settled) / games, title / games, float(seats) / games,
		output / games, treasury / games, force / games, credits / games,
	]


## One game of ROUNDS rounds between the two policies: each round the band chooses its action and the realm
## its answer, then the round is played. It stops early once the band rules the realm. The realm answers by
## policy, or -- for a calculator government -- by payoff while the band is unsettled and holds after that.
func _game(gov: Dictionary, calculator: bool, band_policy: Dictionary, game_seed: int) -> Dictionary:
	var world := [RealmRules.new_realm(), RealmRules.band_for(band_policy)]
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed
	for i in ROUNDS:
		var action: String = RealmRules.choose_action(band_policy, world[0], world[1])
		var answer: String
		if calculator and not bool(world[1].settled):
			answer = RealmRules.payoff_answer(world[0], world[1])
		elif calculator:
			answer = "HOLD"
		else:
			answer = RealmRules.choose_answer(gov, world[1])
		RealmRules.play_round(world[0], world[1], answer, action, rng)
		if bool(world[0].ruled_by_band):
			break
	return {"realm": world[0], "band": world[1]}
