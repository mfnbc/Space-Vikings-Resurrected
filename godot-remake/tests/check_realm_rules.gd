extends Node
## Holds scripts/rules/realm_rules.gd, the second toy economy: a realm against one settler band, played in
## rounds. The numbers are first guesses to be tuned by play; what is held here is that revenue is output
## times TAX_RATE less ARMY_COST whatever the band does, that an outside threat hurts a settled serving
## band less than a selling one and never takes output below OUTPUT_FLOOR, that tribute moves exactly
## TRIBUTE or is fought when the treasury cannot pay it, that a grant settles the band and stops at the
## caps and -- to a band that already holds land -- raises title and seats without stopping its own action
## from resolving, that service pays PAY and clears arrears or builds them and drops loyalty, that selling brings
## SELL_INCOME and no defence, that a turn won rules the realm and a turn lost confiscates title and
## seats and halves the force, that growth follows title and stops at FORCE_CAP, that a fixed seed
## plays the same rounds twice, that the policies choose by their numbers alone: what each band does
## while unsettled, loyal, in loyalty trouble, over the force ratio or owed arrears, and what each realm
## answers an unsettled band and a settled one, and that force landed within the realm's reach is exposed:
## it counts at 1 - EXPOSURE of itself when all of it is landed, so a landed band wins a raid or a turn
## less often than an aloft one over the same seeds, while each policy commits to a figure between 0 and 1.
## It also holds the reading of that signal: the belief over the three honest types adds to 1 and puts most
## weight on the loyal for a band that landed all of its force and on the ambitious for one that landed
## nothing, that a government told fakers are common splits the loyal weight between them and still adds to
## 1 while one told none reads no "faker" in, and that the answer by payoff is one of the three, the same
## twice over, and leaves realm and band as they were.
##
##   godot --headless --path . res://tests/check_realm_rules.tscn

const RealmRules = preload("res://scripts/rules/realm_rules.gd")

const SEED := 1983

## Seeds a fight is counted over, so a win chance is held as a count and not one draw.
const SEEDS := 200


func _ready() -> void:
	_revenue()
	_threat()
	_tribute()
	_resist()
	_grant()
	_serve()
	_sell()
	_turn()
	_growth()
	_replay()
	_band_policies()
	_gov_policies()
	_commitment()
	_belief()
	_payoff_answer()
	print("realm rules: %d checked, %d wrong" % [_checked, _bad])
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


## The world as it starts.
func _new() -> Array:
	return [RealmRules.new_realm(), RealmRules.new_band()]


## Revenue first, whatever the band does: output times TAX_RATE less ARMY_COST.
func _revenue() -> void:
	var world := _new()
	var realm: Dictionary = world[0]
	var band: Dictionary = world[1]
	var before: float = realm.treasury
	var events: Dictionary = RealmRules.play_round(realm, band, "", "RAID", _rng())
	# Revenue is the round's first move; a raid won later takes LOOT out of the treasury, so that goes back.
	var loot: float = RealmRules.LOOT if events.outcome == "raid_won" else 0.0
	_near("revenue is output times TAX_RATE less ARMY_COST", realm.treasury + loot, before + 1.0 * RealmRules.TAX_RATE - RealmRules.ARMY_COST)
	_is("the outcome names what the band did", events.outcome == "raid_won" or events.outcome == "raid_lost")


## The outside threat: a settled band that serves adds its force to the defence, so it takes less damage
## than one that sells. Both are run from the same seed, so the threat is the same size in each.
func _threat() -> void:
	var serving := _new()
	var selling := _new()
	for realm in [serving[0], selling[0]]:
		realm.output = 1.0
	var serve_band: Dictionary = serving[1]
	serve_band.settled = true
	var sell_band: Dictionary = selling[1]
	sell_band.settled = true

	var serve_events: Dictionary = RealmRules.play_round(serving[0], serve_band, "", "SERVE", _rng())
	var sell_events: Dictionary = RealmRules.play_round(selling[0], sell_band, "", "SELL", _rng())
	_is("the same seed gives the same threat to both bands", serve_events.threat == sell_events.threat)
	_near(
		"a serving band loses only what its own force does not cover",
		serving[0].output,
		1.0 - RealmRules.DAMAGE_RATE * maxf(0.0, serve_events.threat - (RealmRules.ARMY + serve_band.force))
	)
	_near(
		"a selling band has no defence of its own",
		selling[0].output,
		1.0 - RealmRules.DAMAGE_RATE * maxf(0.0, sell_events.threat - RealmRules.ARMY)
	)

	var torn := _new()
	torn[0].output = RealmRules.OUTPUT_FLOOR + 0.005
	RealmRules.play_round(torn[0], torn[1], "", "SELL", _rng())
	_near("output never falls below OUTPUT_FLOOR", torn[0].output, RealmRules.OUTPUT_FLOOR)


## A tribute moves exactly TRIBUTE out of the treasury and into the band.
func _tribute() -> void:
	var world := _new()
	world[0].treasury = 1.0
	var events: Dictionary = RealmRules.play_round(world[0], world[1], "TRIBUTE", "RAID", _rng())
	_is("a paid tribute says so", events.outcome == "tribute")
	_near("the treasury pays exactly TRIBUTE", world[0].treasury, 1.0 + 1.0 * RealmRules.TAX_RATE - RealmRules.ARMY_COST - RealmRules.TRIBUTE)
	_near("the band takes exactly TRIBUTE", world[1].credits, RealmRules.TRIBUTE)

	var poor := _new()
	poor[0].treasury = -1.0
	var poor_events: Dictionary = RealmRules.play_round(poor[0], poor[1], "TRIBUTE", "RAID", _rng())
	_is("a tribute the treasury cannot pay is fought, not paid", poor_events.outcome == "raid_won" or poor_events.outcome == "raid_lost")


## A refused tribute is a fight: it costs the band force win or lose.
func _resist() -> void:
	var world := _new()
	var events: Dictionary = RealmRules.play_round(world[0], world[1], "RESIST", "RAID", _rng())
	_is("a resisted raid is won or lost", events.outcome == "raid_won" or events.outcome == "raid_lost")
	_near("a fight costs the band LOSS_SHARE of its force", world[1].force, RealmRules.FORCE_START * (1.0 - RealmRules.LOSS_SHARE))

	var won := _new()
	var won_events: Dictionary = RealmRules.play_round(won[0], won[1], "RESIST", "RAID", _rng(4))
	if won_events.outcome == "raid_won":
		_near("a raid won takes LOOT out of the treasury", won[0].treasury, 0.1 + 1.0 * RealmRules.TAX_RATE - RealmRules.ARMY_COST - RealmRules.LOOT)
		_near("a raid won gives the band that LOOT", won[1].credits, RealmRules.LOOT)
		_near("a raid won costs RAID_OUTPUT_DAMAGE of output", won[0].output, 1.0 - RealmRules.RAID_OUTPUT_DAMAGE)


## A grant settles the band and raises title and seats, and stops at the caps.
func _grant() -> void:
	var world := _new()
	var events: Dictionary = RealmRules.play_round(world[0], world[1], "GRANT", "RAID", _rng())
	_is("a grant says so", events.outcome == "grant")
	_is("a grant settles the band", world[1].settled)
	_near("one grant gives GRANT_TITLE of title", world[0].title, RealmRules.GRANT_TITLE)
	_is("one grant gives GRANT_SEATS seats", int(world[0].seats) == RealmRules.GRANT_SEATS)

	var capped := _new()
	for i in ceili(RealmRules.TITLE_CAP / RealmRules.GRANT_TITLE):
		RealmRules.play_round(capped[0], capped[1], "GRANT", "RAID", _rng())
	_near("title stops at TITLE_CAP", capped[0].title, RealmRules.TITLE_CAP)
	_is("seats stop at SEATS_CAP", int(capped[0].seats) == RealmRules.SEATS_CAP)

	# A grant to a band that already holds land raises title and seats AND THEN leaves its action to
	# resolve: serving still pays PAY out of the treasury.
	var again := _new()
	again[1].settled = true
	again[0].treasury = 1.0
	var again_events: Dictionary = RealmRules.play_round(again[0], again[1], "GRANT", "SERVE", _rng())
	_is("a grant to a settled band says what the band did", again_events.outcome == "serve")
	_near("the grant still gives GRANT_TITLE of title", again[0].title, RealmRules.GRANT_TITLE)
	_is("the grant still gives GRANT_SEATS seats", int(again[0].seats) == RealmRules.GRANT_SEATS)
	_near("serving after a grant pays PAY out of the treasury", again[0].treasury, 1.0 + 1.0 * RealmRules.TAX_RATE - RealmRules.ARMY_COST - RealmRules.PAY)
	_near("the band takes exactly PAY after a grant", again[1].credits, RealmRules.PAY)

	var turned := _new()
	turned[1].settled = true
	turned[1].force = 99.0
	var turn_events: Dictionary = RealmRules.play_round(turned[0], turned[1], "GRANT", "TURN", _rng())
	_is("a grant does not stop a turn from resolving", turn_events.outcome == "turn_won")
	_is("the realm is ruled by the band after a granted turn", turned[0].ruled_by_band)


## Service pays PAY and clears arrears while the treasury can, and builds them and drops loyalty when it
## cannot.
func _serve() -> void:
	var world := _new()
	world[1].settled = true
	world[0].treasury = 1.0
	var events: Dictionary = RealmRules.play_round(world[0], world[1], "", "SERVE", _rng())
	_is("serving says so", events.outcome == "serve")
	_near("the realm pays exactly PAY", world[0].treasury, 1.0 + 1.0 * RealmRules.TAX_RATE - RealmRules.ARMY_COST - RealmRules.PAY)
	_near("the band takes exactly PAY", world[1].credits, RealmRules.PAY)
	_near("paid service clears arrears", world[0].arrears, 0.0)
	_near("paid service raises loyalty to the top of its range", world[1].loyalty, 1.0)

	var poor := _new()
	poor[1].settled = true
	poor[0].treasury = -1.0
	poor[0].arrears = 0.5
	RealmRules.play_round(poor[0], poor[1], "", "SERVE", _rng())
	_near("unpaid service builds arrears by PAY", poor[0].arrears, 0.5 + RealmRules.PAY)
	_near("unpaid service drops loyalty", poor[1].loyalty, 1.0 - RealmRules.ARREARS_LOYALTY_LOSS)


## Selling brings SELL_INCOME and no defence: the band keeps its force out of the threat's way.
func _sell() -> void:
	var world := _new()
	world[1].settled = true
	var events: Dictionary = RealmRules.play_round(world[0], world[1], "", "SELL", _rng())
	_is("selling says so", events.outcome == "sell")
	_near("selling brings SELL_INCOME", world[1].credits, RealmRules.SELL_INCOME)
	_near(
		"selling gives the band no defence against the threat",
		world[0].output,
		1.0 - RealmRules.DAMAGE_RATE * maxf(0.0, events.threat - RealmRules.ARMY)
	)


## A turn won rules the realm; a turn lost confiscates title and seats and halves the force.
func _turn() -> void:
	var strong := _new()
	strong[1].settled = true
	strong[1].force = 99.0
	var won_events: Dictionary = RealmRules.play_round(strong[0], strong[1], "", "TURN", _rng())
	_is("a turn against a strong band is won", won_events.outcome == "turn_won")
	_is("a turn won leaves the realm ruled by the band", strong[0].ruled_by_band)

	var weak := _new()
	weak[1].settled = true
	weak[1].force = 0.001
	weak[0].title = RealmRules.TITLE_CAP
	weak[0].seats = RealmRules.SEATS_CAP
	var lost_events: Dictionary = RealmRules.play_round(weak[0], weak[1], "", "TURN", _rng())
	_is("a turn against a weak band is lost", lost_events.outcome == "turn_lost")
	_is("a turn lost leaves the realm alone", not weak[0].ruled_by_band)
	_near("a turn lost confiscates title", weak[0].title, 0.0)
	_is("a turn lost confiscates seats", int(weak[0].seats) == 0)
	_is("a turn lost unsettles the band", not weak[1].settled)
	_near("a turn lost halves the force", weak[1].force, 0.0005)


## A settled band grows with its title and stops at FORCE_CAP; an unsettled one does not grow.
func _growth() -> void:
	var world := _new()
	world[1].settled = true
	world[0].title = 0.4
	RealmRules.play_round(world[0], world[1], "", "HOLD", _rng())
	_near("growth is FORCE_GROWTH times the title", world[1].force, RealmRules.FORCE_START + RealmRules.FORCE_GROWTH * 0.4)

	var capped := _new()
	capped[1].settled = true
	capped[1].force = RealmRules.FORCE_CAP - 0.01
	capped[0].title = RealmRules.TITLE_CAP
	RealmRules.play_round(capped[0], capped[1], "", "HOLD", _rng())
	_near("growth stops at FORCE_CAP", capped[1].force, RealmRules.FORCE_CAP)

	var wild := _new()
	wild[0].title = RealmRules.TITLE_CAP
	RealmRules.play_round(wild[0], wild[1], "RESIST", "RAID", _rng())
	_near("an unsettled band does not grow", wild[1].force, RealmRules.FORCE_START * (1.0 - RealmRules.LOSS_SHARE))


## The same seed plays the same rounds twice.
func _replay() -> void:
	var first := _run(7)
	var second := _run(7)
	_is("the same seed gives the same outcome", first.outcome == second.outcome)
	_near("the same seed gives the same treasury", first.realm.treasury, second.realm.treasury)
	_near("the same seed gives the same output", first.realm.output, second.realm.output)
	_near("the same seed gives the same force", first.band.force, second.band.force)


## Six rounds of raiding and granting from one seed, so a run can be replayed.
func _run(seed: int) -> Dictionary:
	var world := _new()
	var rng := _rng(seed)
	var outcome := ""
	for i in 6:
		outcome = RealmRules.play_round(world[0], world[1], "GRANT" if i % 2 == 0 else "RESIST", "RAID", rng).outcome
	return {"realm": world[0], "band": world[1], "outcome": outcome}


## The band's policies read only loyalty, force and whether it holds land.
func _band_policies() -> void:
	var loyal: Dictionary = RealmRules.BAND_POLICIES["loyal"]
	var mercenary: Dictionary = RealmRules.BAND_POLICIES["mercenary"]
	var ambitious: Dictionary = RealmRules.BAND_POLICIES["ambitious"]

	var world := _new()
	var realm: Dictionary = world[0]
	var band: Dictionary = world[1]
	_is("an unsettled band raids whatever the policy", RealmRules.choose_action(loyal, realm, band) == "RAID")
	_is("an unsettled mercenary raids too", RealmRules.choose_action(mercenary, realm, band) == "RAID")
	_is("an unsettled ambitious band raids too", RealmRules.choose_action(ambitious, realm, band) == "RAID")

	band.settled = true
	_is("a loyal band serves while it is loyal", RealmRules.choose_action(loyal, realm, band) == "SERVE")
	realm.arrears = 0.5
	_is("a loyal band serves in arrears too", RealmRules.choose_action(loyal, realm, band) == "SERVE")
	_is("a mercenary sells while the realm owes it", RealmRules.choose_action(mercenary, realm, band) == "SELL")
	realm.arrears = 0.0
	_is("a mercenary serves when nothing is owed", RealmRules.choose_action(mercenary, realm, band) == "SERVE")

	var faithful := _new()
	faithful[1].settled = true
	faithful[1].loyalty = 0.0
	_is("loyalty of exactly 0 does not turn a loyal band", RealmRules.choose_action(loyal, faithful[0], faithful[1]) == "SERVE")

	var sulking := _new()
	sulking[1].settled = true
	sulking[1].loyalty = 0.29
	_is("a mercenary turns below its loyalty figure", RealmRules.choose_action(mercenary, sulking[0], sulking[1]) == "TURN")
	sulking[1].loyalty = 0.3
	_is("a mercenary serves at its loyalty figure", RealmRules.choose_action(mercenary, sulking[0], sulking[1]) == "SERVE")

	var weak := _new()
	weak[1].settled = true
	weak[1].force = RealmRules.ARMY * 1.5
	_is("an ambitious band serves at the ratio", RealmRules.choose_action(ambitious, weak[0], weak[1]) == "SERVE")
	weak[1].force = RealmRules.ARMY * 1.5 + 0.001
	_is("an ambitious band turns over the ratio", RealmRules.choose_action(ambitious, weak[0], weak[1]) == "TURN")


## The realm's policies read only whether the band holds land.
func _gov_policies() -> void:
	var resister: Dictionary = RealmRules.GOV_POLICIES["resister"]
	var payer: Dictionary = RealmRules.GOV_POLICIES["payer"]
	var granter: Dictionary = RealmRules.GOV_POLICIES["granter"]
	var generous: Dictionary = RealmRules.GOV_POLICIES["generous"]

	var world := _new()
	var band: Dictionary = world[1]
	_is("the resister resists an unsettled band", RealmRules.choose_answer(resister, band) == "RESIST")
	_is("the payer pays tribute to an unsettled band", RealmRules.choose_answer(payer, band) == "TRIBUTE")
	_is("the granter grants an unsettled band", RealmRules.choose_answer(granter, band) == "GRANT")
	_is("the generous realm grants an unsettled band", RealmRules.choose_answer(generous, band) == "GRANT")

	band.settled = true
	_is("the resister holds against a settled band", RealmRules.choose_answer(resister, band) == "HOLD")
	_is("the payer holds against a settled band", RealmRules.choose_answer(payer, band) == "HOLD")
	_is("the granter holds against a settled band", RealmRules.choose_answer(granter, band) == "HOLD")
	_is("the generous realm grants a settled band again", RealmRules.choose_answer(generous, band) == "GRANT")


## The commitment: force landed within the realm's reach is exposed, so it counts for less in the two win
## chances and nothing else; each policy says how much of its force it lands before it is granted anything.
func _commitment() -> void:
	var aloft := RealmRules.new_band(0.0)
	var half := RealmRules.new_band(0.5)
	var landed := RealmRules.new_band(1.0)
	_near("a band that has not landed brings its whole force", RealmRules.effective_force(aloft), RealmRules.FORCE_START)
	_near("half a band landed counts at 1 - EXPOSURE/2 of it", RealmRules.effective_force(half), RealmRules.FORCE_START * (1.0 - RealmRules.EXPOSURE * 0.5))
	_near("a band wholly landed counts at 1 - EXPOSURE of it", RealmRules.effective_force(landed), RealmRules.FORCE_START * (1.0 - RealmRules.EXPOSURE))

	_is("a landed band wins a raid less often than an aloft one", _raid_wins(0.5) < _raid_wins(0.0))
	_is("a landed band turns less often than an aloft one", _turn_wins(0.5) < _turn_wins(0.0))

	var loyal: Dictionary = RealmRules.band_for(RealmRules.BAND_POLICIES["loyal"])
	var ambitious: Dictionary = RealmRules.band_for(RealmRules.BAND_POLICIES["ambitious"])
	_near("the loyal policy lands all of its force", float(loyal.landed), 1.0)
	_near("the ambitious policy lands none of its force", float(ambitious.landed), 0.0)
	for name in RealmRules.BAND_POLICIES:
		var commit := float(RealmRules.BAND_POLICIES[name].commit)
		_is("the %s policy commits between 0 and 1" % name, commit >= 0.0 and commit <= 1.0)


## How many of SEEDS raids a band with `landed` of its force landed wins, each from its own seed.
func _raid_wins(landed: float) -> int:
	var wins := 0
	for seed in SEEDS:
		var world := _new()
		world[1].landed = landed
		if RealmRules.play_round(world[0], world[1], "RESIST", "RAID", _rng(seed)).outcome == "raid_won":
			wins += 1
	return wins


## How many of SEEDS turns a settled band with `landed` of its force landed wins, each from its own seed.
func _turn_wins(landed: float) -> int:
	var wins := 0
	for seed in SEEDS:
		var world := _new()
		world[1].settled = true
		world[1].landed = landed
		if RealmRules.play_round(world[0], world[1], "", "TURN", _rng(seed)).outcome == "turn_won":
			wins += 1
	return wins


## The signal: how much force the band landed reads as a belief over the three honest types, which is what
## the payoff weighs. A band that landed all of its force is taken for loyal; one that landed nothing is
## taken for ambitious; either way the weights add to 1 and name only the types the government knows.
func _belief() -> void:
	var landed := RealmRules.new_band(1.0)
	var aloft := RealmRules.new_band(0.0)
	for band in [landed, aloft]:
		var beliefs: Dictionary = RealmRules.belief(band)
		var total := 0.0
		for type in beliefs:
			total += float(beliefs[type])
		_near("the belief over the types adds to 1", total, 1.0)
		_is("the belief names only the three honest types", beliefs.size() == 3 and not beliefs.has("faker"))

	var landed_beliefs: Dictionary = RealmRules.belief(landed)
	_is("a band that landed all of its force is taken for loyal", float(landed_beliefs["loyal"]) > float(landed_beliefs["ambitious"]))
	var aloft_beliefs: Dictionary = RealmRules.belief(aloft)
	_is("a band that landed nothing is taken for ambitious", float(aloft_beliefs["ambitious"]) > float(aloft_beliefs["loyal"]))

	# Fakers are common: the government takes a share of the loyal weight for them, so it reads the same
	# landing as less surely loyal. The two shares come out in the ratio asked for -- half and half at 0.5,
	# since the loyal likelihood is the biggest of the three at this level.
	var faker_share := 0.5
	var wary_beliefs: Dictionary = RealmRules.belief(landed, faker_share)
	_near("half the fakers leaves the loyal weight halved", float(wary_beliefs["loyal"]), float(landed_beliefs["loyal"]) * (1.0 - faker_share))
	_near("the rest of the loyal weight is read as faker", float(wary_beliefs["faker"]), float(landed_beliefs["loyal"]) * faker_share)
	var wary_total := 0.0
	for type in wary_beliefs:
		wary_total += float(wary_beliefs[type])
	_near("the belief with fakers still adds to 1", wary_total, 1.0)
	_is("a government that knows no fakers reads none into it", not RealmRules.belief(landed).has("faker"))


## The answer by payoff: one of the three answers, the same twice over, and neither the realm nor the band
## the wiser or the poorer for having asked.
func _payoff_answer() -> void:
	var world := _new()
	world[1].landed = 0.5
	var before_realm: Dictionary = world[0].duplicate(true)
	var before_band: Dictionary = world[1].duplicate(true)

	var answer: String = RealmRules.payoff_answer(world[0], world[1])
	_is("the payoff answers with one of the three", answer == "RESIST" or answer == "TRIBUTE" or answer == "GRANT")
	_is("the same band gets the same answer twice", answer == RealmRules.payoff_answer(world[0], world[1]))
	_near("asking the payoff leaves the realm as it was", float(world[0].treasury), float(before_realm.treasury))
	_near("asking the payoff leaves the output as it was", float(world[0].output), float(before_realm.output))
	_is("asking the payoff leaves the band's force as it was", float(world[1].force) == float(before_band.force))
	_is("asking the payoff leaves the band's landed figure as it was", float(world[1].landed) == float(before_band.landed))

	# The fear dial: at 0.0 the government never fears being ruled, so it grants to all; at 1000.0 it
	# fears it so much it never does.
	var fresh := RealmRules.new_band(1.0)
	var no_fear_answer: String = RealmRules.payoff_answer(RealmRules.new_realm(), fresh, 0.0)
	_is("with fear 0.0 a fresh landed band is granted", no_fear_answer == "GRANT")

	var ambitious := RealmRules.band_for(RealmRules.BAND_POLICIES["ambitious"])
	var high_fear_answer: String = RealmRules.payoff_answer(RealmRules.new_realm(), ambitious, 1000.0)
	_is("with fear 1000.0 an ambitious band is not granted", high_fear_answer != "GRANT")
