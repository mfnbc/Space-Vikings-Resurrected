extends Node
## Holds scripts/rules/sim_rules.gd, the toy economy of one planet and one raider played in rounds. The
## numbers are first guesses to be tuned by play; what is held here is that income comes from cities
## less damage and a bad year, that prospecting leaves the world alone but for the round's income,
## that a tribute moves exactly TRIBUTE_ASK, or is refused and fought when the treasury cannot pay it,
## that a grant raises the stake and stops at GRANT_CAP, that a dividend moves wealth out of the
## treasury rather than making it, that a full stake relieves all wear, that a fixed seed
## plays the same rounds twice, and that the planet decides by payoff: one of the three answers, the
## same answer every time for the same world, and resistance against a raider it can outlast.
##
##   godot --headless --path godot-remake res://tests/check_sim_rules.tscn

const SimRules = preload("res://scripts/rules/sim_rules.gd")

const SEED := 1983


func _ready() -> void:
	_income()
	_prospect()
	_tribute()
	_grant()
	_dividend()
	_resist()
	_wear()
	_replay()
	_policies()
	_payoff()
	print("sim rules: %d checked, %d wrong" % [_checked, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


var _bad := 0
var _checked := 0


func _near(what: String, got: float, want: float, tolerance: float = 1e-6) -> void:
	_checked += 1
	if absf(got - want) > tolerance:
		_bad += 1
		print("WRONG %s: got %.6f, want %.6f" % [what, got, want])


func _is(what: String, ok: bool) -> void:
	_checked += 1
	if not ok:
		_bad += 1
		print("WRONG %s" % what)


func _rng(seed: int = SEED) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return rng


func _income() -> void:
	var planet := SimRules.new_planet()
	_near("a healthy planet makes cities times CITY_INCOME", SimRules.income(planet, false), 8.0 * SimRules.CITY_INCOME)

	planet.damage = 0.5
	_near("damage halves what the cities make", SimRules.income(planet, false), 4.0 * SimRules.CITY_INCOME)
	_near("a bad year halves it again", SimRules.income(planet, true), 2.0 * SimRules.CITY_INCOME)


func _prospect() -> void:
	var planet := SimRules.new_planet()
	var raider := SimRules.new_raider()

	var events: Dictionary = SimRules.play_round(planet, raider, "PROSPECT", "", _rng())
	_is("prospecting is not a raid", events.outcome == "prospect")
	_near("the treasury gains the round's income less upkeep", planet.treasury, 100.0 + events.income - SimRules.UPKEEP)
	_is("cities are untouched by prospecting", planet.cities == 8)
	_near("damage is untouched by prospecting", planet.damage, 0.0)
	_near("no land is granted by prospecting", planet.stake, 0.0)
	_near("the raider has no dividend with no stake", raider.credits, 0.0)
	_near("one round of wear", raider.wear, SimRules.WEAR_PER_ROUND)


func _tribute() -> void:
	# Seed 4 draws no bad year, so the round's income is the full 80 and the numbers below are exact.
	var planet := SimRules.new_planet()
	var raider := SimRules.new_raider()
	var events: Dictionary = SimRules.play_round(planet, raider, "RAID", "TRIBUTE", _rng(4))
	_is("a paid tribute says so", events.outcome == "tribute")
	_is("the round is a good one", not events.bad_year)
	_near("the round's income is the whole 80", events.income, 8.0 * SimRules.CITY_INCOME)
	_near("the treasury pays exactly TRIBUTE_ASK out of the year's income", planet.treasury, 100.0 + events.income - SimRules.UPKEEP - SimRules.TRIBUTE_ASK)
	_near("the raider takes exactly TRIBUTE_ASK", raider.credits, SimRules.TRIBUTE_ASK)
	_is("a paid tribute costs no troops", raider.troops == 1000)

	var poor := SimRules.new_planet()
	poor.treasury = 0.0
	var poor_raider := SimRules.new_raider()
	events = SimRules.play_round(poor, poor_raider, "RAID", "TRIBUTE", _rng(4))
	_is("a refused tribute is fought, not paid", events.outcome == "raid_won" or events.outcome == "raid_lost")
	_near("a refused tribute costs RAID_LOSS troops", float(poor_raider.troops), 1000.0 - SimRules.RAID_LOSS)


func _grant() -> void:
	var planet := SimRules.new_planet()
	var raider := SimRules.new_raider()
	for i in ceili(SimRules.GRANT_CAP / SimRules.GRANT_STEP):
		SimRules.play_round(planet, raider, "RAID", "GRANT", _rng())
	_near("the stake stops at GRANT_CAP", planet.stake, SimRules.GRANT_CAP)
	_is("a grant costs no troops", raider.troops == 1000)

	var one := SimRules.new_planet()
	SimRules.play_round(one, SimRules.new_raider(), "RAID", "GRANT", _rng())
	_near("one grant gives GRANT_STEP of land", one.stake, SimRules.GRANT_STEP)


## A dividend is paid out of the planet: what the raider gains, the treasury loses. The round's own
## income and upkeep are left to one side, so only the transfer is measured.
func _dividend() -> void:
	var planet := SimRules.new_planet()
	planet.stake = 0.5
	var raider := SimRules.new_raider()
	var events: Dictionary = SimRules.play_round(planet, raider, "PROSPECT", "", _rng())
	var transfer: float = planet.treasury + raider.credits - (100.0 + events.income - SimRules.UPKEEP)
	_near("a dividend moves the same amount out of the treasury as into the raider", transfer, 0.0)


## A resisted raid costs the raider RAID_LOSS troops, win or lose.
func _resist() -> void:
	var planet := SimRules.new_planet()
	var raider := SimRules.new_raider()
	var events: Dictionary = SimRules.play_round(planet, raider, "RAID", "RESIST", _rng(4))
	_is("a resisted raid is won or lost", events.outcome == "raid_won" or events.outcome == "raid_lost")
	_near("a resisted raid costs exactly RAID_LOSS troops", float(raider.troops), 1000.0 - SimRules.RAID_LOSS)


func _wear() -> void:
	var planet := SimRules.new_planet()
	planet.stake = SimRules.GRANT_CAP
	var raider := SimRules.new_raider()
	SimRules.play_round(planet, raider, "PROSPECT", "", _rng())
	_near("a full stake relieves all wear", raider.wear, 0.0)

	var worn := SimRules.new_raider()
	worn.wear = SimRules.WEAR_LIMIT - 0.5
	SimRules.play_round(SimRules.new_planet(), worn, "PROSPECT", "", _rng())
	_is("wear at the limit costs troops", worn.troops == 1000 - SimRules.WEAR_TROOP_LOSS)


func _replay() -> void:
	var first := _run(7)
	var second := _run(7)
	_near("the same seed gives the same treasury", first.planet.treasury, second.planet.treasury)
	_near("the same seed gives the same credits", first.raider.credits, second.raider.credits)
	_is("the same seed gives the same outcome", first.outcome == second.outcome)


## Six rounds of raiding and granting from one seed, so a run can be replayed.
func _run(seed: int) -> Dictionary:
	var planet := SimRules.new_planet()
	var raider := SimRules.new_raider()
	var rng := _rng(seed)
	var outcome := ""
	for i in 6:
		outcome = SimRules.play_round(planet, raider, "RAID", "GRANT" if i % 2 == 0 else "RESIST", rng).outcome
	return {"planet": planet, "raider": raider, "outcome": outcome}


func _policies() -> void:
	# The raider's policies read only its wear.
	var fresh := SimRules.new_raider()
	var worn := SimRules.new_raider()
	worn.wear = 6.0
	var prospector: Dictionary = SimRules.RAIDER_POLICIES["prospector"]
	var raider_policy: Dictionary = SimRules.RAIDER_POLICIES["raider"]
	var patient: Dictionary = SimRules.RAIDER_POLICIES["patient"]
	var got_prospect: String = SimRules.choose_action(prospector, fresh)
	_is("the prospector never raids at wear 0", got_prospect == "PROSPECT")
	var got_worn: String = SimRules.choose_action(prospector, worn)
	_is("the prospector never raids at wear 6 either", got_worn == "PROSPECT")
	var got_action: String = SimRules.choose_action(raider_policy, fresh)
	_is("the raider raids at wear 0", got_action == "RAID")
	_is("the raider still raids at wear 6, since 99 is out of reach", SimRules.choose_action(raider_policy, worn) == "RAID")
	_is("the patient raids at wear 0", SimRules.choose_action(patient, fresh) == "RAID")
	_is("the patient prospects at wear 6", SimRules.choose_action(patient, worn) == "PROSPECT")

	# The planet's policies read only the treasury.
	var rich := SimRules.new_planet()
	var poor := SimRules.new_planet()
	poor.treasury = 10.0
	var broke := SimRules.new_planet()
	broke.treasury = -50.0
	var resister: Dictionary = SimRules.PLANET_POLICIES["resister"]
	var payer: Dictionary = SimRules.PLANET_POLICIES["payer"]
	var granter: Dictionary = SimRules.PLANET_POLICIES["granter"]
	_is("the resister resists a rich treasury", SimRules.choose_answer(resister, rich) == "RESIST")
	_is("the resister resists a poor treasury", SimRules.choose_answer(resister, poor) == "RESIST")
	_is("the resister resists a broke treasury", SimRules.choose_answer(resister, broke) == "RESIST")
	_is("the payer pays while it can afford the ask", SimRules.choose_answer(payer, rich) == "TRIBUTE")
	_is("the payer resists when it cannot", SimRules.choose_answer(payer, poor) == "RESIST")
	_is("the payer resists a broke treasury rather than granting", SimRules.choose_answer(payer, broke) == "RESIST")
	_is("the granter pays while the treasury is at least the ask", SimRules.choose_answer(granter, rich) == "TRIBUTE")
	_is("the granter grants below the ask", SimRules.choose_answer(granter, poor) == "GRANT")
	_is("the granter grants a broke treasury", SimRules.choose_answer(granter, broke) == "GRANT")


## The planet decides by payoff: it answers with one of the three, leaves the world as it found it, and
## gives the same answer twice for the same world. Against a raider with 50 troops -- two raids' worth
## of losses inside the horizon -- resisting costs less than paying or granting land away.
func _payoff() -> void:
	var planet := SimRules.new_planet()
	var raider := SimRules.new_raider()
	var before_planet: Dictionary = planet.duplicate()
	var before_raider: Dictionary = raider.duplicate()
	var raider_policy: Dictionary = SimRules.RAIDER_POLICIES["raider"]

	var answer: String = SimRules.payoff_answer(planet, raider, raider_policy)
	_is("the payoff answer is one of the three", ["RESIST", "TRIBUTE", "GRANT"].has(answer))
	_is("payoff leaves the planet unchanged", planet == before_planet)
	_is("payoff leaves the raider unchanged", raider == before_raider)

	var again: String = SimRules.payoff_answer(planet, raider, raider_policy)
	_is("the same world gives the same answer twice", again == answer)

	var weak := SimRules.new_raider()
	weak.troops = 50
	var weak_answer: String = SimRules.payoff_answer(SimRules.new_planet(), weak, raider_policy)

	# A raider with 50 troops is out of troops after one resisted raid, so resisting costs the planet
	# only that raid's loot and leaves its land and cities whole; tribute and grant keep it alive to be
	# raided again. The brief holds this answer, so it is held here too.
	_is("a planet that can outlast a weak raider resists", weak_answer == "RESIST")

	var five := SimRules.new_planet(5)
	_near("new_planet takes the number of cities", float(five.cities), 5.0)
