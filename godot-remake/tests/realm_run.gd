extends Node
## Plays scripts/rules/realm_rules.gd through, for every government in the table against every band policy:
## games per pairing (GAMES, or CALC_GAMES for the calculator) of ROUNDS rounds each, game g seeded with g
## so a run can be replayed. It is not a check -- it prints one aligned line per pairing, to see what the
## numbers do when bots play them. Each round the band chooses its action and the realm its answer, then
## the round is played; a game ends early once the band rules the realm. The band of a pairing starts as
## `band_for` its policy makes it, so it has already landed what that policy commits to before anything is
## granted. A second table sweeps the calculator's fear of being ruled over FEAR_VALUES. A third plays
## careers -- CAREER_BANDS bands in turn, some fakers -- against a calculator that either ignores or learns
## from the bands that ruled it.
##
##   godot --headless --path . res://tests/realm_run.tscn

const RealmRules = preload("res://scripts/rules/realm_rules.gd")

## Rounds in a game, and games per pairing: the fixed governments play GAMES, the calculator fewer, since
## it simulates futures every round while it is unsettled.
const ROUNDS := 60
const GAMES := 200
const CALC_GAMES := 20

## The governments in the table, by name in GOV_POLICIES; "calculator" is not one of them -- it reads the
## band's landed force and answers by payoff while the band is unsettled, and holds once it holds land.
const TABLE := ["resister", "payer", "granter", "calculator"]

## Fear values for the second table: how much a calculator government fears being ruled.
const FEAR_VALUES := [0.25, 0.5, 1.0, 2.0]

## The third table: careers of bands, some of them fakers. CAREER_BANDS bands in turn against a fresh realm
## each, CAREERS careers per (faker share, learning) pair; FAKER_SHARE_CAP is the most a learning government
## will believe about itself, and CAREER_FEAR is the fear its payoff answers at.
const CAREER_BANDS := 10
const CAREERS := 10
const FAKER_SHARES := [0.0, 0.25, 0.5, 0.75]
const FAKER_SHARE_CAP := 0.9
const CAREER_FEAR := 1.0


func _ready() -> void:
	print("%-10s %-11s %6s %7s %7s %6s %7s %8s %8s %9s" % [
		"government", "band", "ruled", "settled", "title", "seats", "output", "treasury", "force", "credits",
	])
	for gov_name in TABLE:
		var games := CALC_GAMES if gov_name == "calculator" else GAMES
		for band_name in RealmRules.BAND_POLICIES:
			print("%-10s %-11s%s" % [gov_name, band_name, _line(gov_name, band_name, games)])

	print("\ncalculator by fear of being ruled")
	print("%-10s %-11s %6s %7s %7s %6s %7s %8s %8s %9s" % [
		"fear", "band", "ruled", "settled", "title", "seats", "output", "treasury", "force", "credits",
	])
	for fear in FEAR_VALUES:
		for band_name in RealmRules.BAND_POLICIES:
			print("%-10.2f %-11s%s" % [fear, band_name, _line_calculator(band_name, fear)])

	print("\ncareers: fakers among the bands that land")
	print("%5s %-5s %6s %6s %7s %8s" % ["q", "learns", "ruled1-5", "ruled6-10", "settled", "output"])
	for q in FAKER_SHARES:
		for learns in [false, true]:
			print(_career_line(q, learns))
	get_tree().quit(0)


## One aligned line of means over CAREERS careers at a faker share `q`, for a calculator that does or does
## not learn from the bands that ruled it.
func _career_line(q: float, learns: bool) -> String:
	var ruled_early := 0
	var ruled_late := 0
	var settled := 0
	var output := 0.0
	for career_seed in CAREERS:
		var line := _career(q, learns, career_seed)
		ruled_early += int(line.ruled_early)
		ruled_late += int(line.ruled_late)
		settled += int(line.settled)
		output += float(line.output)
	return " %5.2f %-5s %6.3f %6.3f %7.3f %8.3f" % [
		q, learns, float(ruled_early) / (CAREERS * CAREER_BANDS / 2), float(ruled_late) / (CAREERS * CAREER_BANDS / 2),
		float(settled) / (CAREERS * CAREER_BANDS), output / (CAREERS * CAREER_BANDS),
	]


## One career's counts: how many of its bands ruled the realm in each half, how many settled, and the mean
## output it left.
func _career(q: float, learns: bool, career_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = career_seed
	var ruled_early := 0
	var ruled_late := 0
	var settled := 0
	var output := 0.0
	for i in CAREER_BANDS:
		var policy_name := "faker" if rng.randf() < q else "loyal"
		var estimate := 0.0
		if learns:
			estimate = minf(float(ruled_early + ruled_late) / maxf(1.0, float(settled)), FAKER_SHARE_CAP)
		var world := _game({}, CAREER_FEAR, RealmRules.BAND_POLICIES[policy_name], career_seed * CAREER_BANDS + i, estimate)
		if bool(world.realm.ruled_by_band):
			if i < CAREER_BANDS / 2:
				ruled_early += 1
			else:
				ruled_late += 1
		if bool(world.band.settled):
			settled += 1
		output += float(world.realm.output)
	return {"ruled_early": ruled_early, "ruled_late": ruled_late, "settled": settled, "output": output}


## One aligned line of means over `games` games of this pairing, for a fixed or calculator government.
func _line(gov_name: String, band_name: String, games: int) -> String:
	var gov: Dictionary = RealmRules.GOV_POLICIES[gov_name] if gov_name in RealmRules.GOV_POLICIES else {}
	var fear := RealmRules.RULED_PENALTY if gov_name == "calculator" else -1.0
	return _stats_line(gov, fear, band_name, games)


## One aligned line of means over CALC_GAMES games of the calculator against `band_name` at `fear`.
func _line_calculator(band_name: String, fear: float) -> String:
	return _stats_line({}, fear, band_name, CALC_GAMES)


## The shared statistics: runs `games` games and returns one aligned line of means.
func _stats_line(gov: Dictionary, fear: float, band_name: String, games: int) -> String:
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
		var world := _game(gov, fear, band_policy, game_seed)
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
## policy (fear < 0), or -- for a calculator government -- by payoff at `fear` while the band is unsettled
## and holds after that. `faker_share` is how many fakers the calculator believes are about; it reads the
## landed force through it.
func _game(gov: Dictionary, fear: float, band_policy: Dictionary, game_seed: int, faker_share: float = 0.0) -> Dictionary:
	var world := [RealmRules.new_realm(), RealmRules.band_for(band_policy)]
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed
	for i in ROUNDS:
		var action: String = RealmRules.choose_action(band_policy, world[0], world[1])
		var answer: String
		if fear >= 0.0 and not bool(world[1].settled):
			answer = RealmRules.payoff_answer(world[0], world[1], fear, faker_share)
		elif fear >= 0.0:
			answer = "HOLD"
		else:
			answer = RealmRules.choose_answer(gov, world[1])
		RealmRules.play_round(world[0], world[1], answer, action, rng)
		if bool(world[0].ruled_by_band):
			break
	return {"realm": world[0], "band": world[1]}
