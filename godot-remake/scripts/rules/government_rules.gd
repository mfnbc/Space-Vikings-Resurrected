extends RefCounted
## One government shared by an office and the powers behind it. Its holder has the name on the door; force, revenue and
## appointments may lie with somebody else, the ruler in fact, and then the holder is a figurehead. A figurehead
## may assert himself, and the ruler may take the office. All chance comes from the RandomNumberGenerator
## passed in, so a seed gives one history. tests/check_government_rules.gd holds it, tests/government_run.gd shows
## what emerges. Every constant below is a first guess to be tuned by play.
##
## A state is {holder (index into actors), prestige (the standing of the office itself, 0 to 1), actors}. An actor is
## {force, revenue, appointments, claim}: his share of each kind, which sums to 1 over the actors, and how far people
## accept him as holder, 0 to 1.

const KINDS: Array[String] = ["force", "revenue", "appointments"]

## The share of revenue that goes into forcing people when nobody accepts the name on the door.
const COERCION := 0.5
## What keeping a figurehead costs the ruler a round, and is worth to the figurehead.
const UPKEEP := 0.05
## What force counts toward power in peace, and how much more under constant threat.
const FORCE_IN_PEACE := 0.3
const FORCE_IN_WAR := 0.4
## The force the commander gains by a war.
const WAR_GAIN := 0.05
## How far force and the other kinds move toward each other in a round.
const DRIFT := 0.03
## The part of his force that slips to deputies in a round, as nobody commands everything himself.
const LEAK := 0.02
## What the claims of the holder and of the ruler in fact grow by in a round, as people get used to them.
const CLAIM_GROWTH := 0.003
## How much of the acceptance a man lacks the office lends him at full prestige.
const LENT_BY_OFFICE := 0.5
## What the office loses by a forced change of holder, and regains in a round.
const PRESTIGE_LOST := 0.2
const PRESTIGE_REGAINED := 0.003
## Below this prestige a usurper is said to drop the office rather than take the crown. Only a label.
const DROPPED_BELOW := 0.25
## The chance a round that a figurehead, or a ruler in fact, considers a move.
const CONSIDER := 0.1
## The part of the ruler's revenue an asserting figurehead counts on, and of every kind he takes if he wins.
const RECLAIMED := 0.5
## The part of his shares a loser gives up.
const FORFEIT := 0.5
## The claim of a pliant holder put in by the ruler.
const PLIANT_CLAIM := 0.4
## The claim of a holder who was put out by a usurper.
const DEPOSED_CLAIM := 0.2


## Actor 0 holds the office and most of everything; three strongmen split the rest.
static func new_state() -> Dictionary:
	var actors: Array[Dictionary] = [{"force": 0.5, "revenue": 0.7, "appointments": 0.8, "claim": 1.0}]
	for i in 3:
		actors.append({"force": 0.5 / 3.0, "revenue": 0.3 / 3.0, "appointments": 0.2 / 3.0, "claim": 0.2})
	return {"holder": 0, "prestige": 1.0, "actors": actors}


## An actor's weight in the government: force counts for more the greater the threat.
static func power(state: Dictionary, index: int, threat: float) -> float:
	var actor: Dictionary = state.actors[index]
	var force_counts := FORCE_IN_PEACE + FORCE_IN_WAR * threat
	return force_counts * actor.force + (1.0 - force_counts) * (actor.revenue + actor.appointments) / 2.0


## The actor with most power. The holder is given a tie, then the first in the list.
static func ruler(state: Dictionary, threat: float) -> int:
	var best: int = state.holder
	for i: int in state.actors.size():
		if power(state, i, threat) > power(state, best, threat):
			best = i
	return best


static func has_figurehead(state: Dictionary, threat: float) -> bool:
	return ruler(state, threat) != state.holder


## How far people accept a man with this claim once he has the office: it lends a weak man some of what he lacks.
static func name_of(claim: float, prestige: float) -> float:
	return claim + LENT_BY_OFFICE * prestige * (1.0 - claim)


## What is left of revenue after forcing the people who do not accept the name on the door.
static func surplus(accepted: float) -> float:
	return 1.0 - COERCION * (1.0 - accepted)


## A strongman's claim if he takes the office: his own, or what an outside authority willing to bless him lends.
static func _blessed_claim(state: Dictionary, s: int, sanction: float) -> float:
	return maxf(state.actors[s].claim, sanction)


## What ruling behind the holder is worth to strongman s.
static func keep_value(state: Dictionary, s: int) -> float:
	return state.actors[s].revenue * surplus(_holder_name(state)) - UPKEEP


## The chance strongman s takes the office: the others join the holder as far as s has no claim of his own or lent.
static func usurp_chance(state: Dictionary, s: int, sanction: float) -> float:
	var own: float = state.actors[s].force
	var against: float = _holder(state).force
	against += (1.0 - _blessed_claim(state, s, sanction)) * _force_of_others(state, s)
	return own / (own + against) if own > 0.0 else 0.0


static func usurp_value(state: Dictionary, s: int, sanction: float) -> float:
	var revenue: float = state.actors[s].revenue + _holder(state).revenue
	var accepted := name_of(_blessed_claim(state, s, sanction), state.prestige)
	return usurp_chance(state, s, sanction) * revenue * surplus(accepted)


## The chance a figurehead wins against the ruler: his name rallies the ruler's rivals.
static func assert_chance(state: Dictionary, threat: float) -> float:
	var ruling := ruler(state, threat)
	var holder := _holder(state)
	var rallied: float = holder.force + _holder_name(state) * _force_of_others(state, ruling)
	return rallied / (rallied + state.actors[ruling].force) if rallied > 0.0 else 0.0


static func assert_value(state: Dictionary, threat: float) -> float:
	var holder := _holder(state)
	var revenue: float = holder.revenue + RECLAIMED * state.actors[ruler(state, threat)].revenue
	return assert_chance(state, threat) * revenue * surplus(_holder_name(state))


## What a figurehead has by staying quiet.
static func accept_value(state: Dictionary) -> float:
	return _holder(state).revenue * surplus(_holder_name(state)) + UPKEEP


## Whether a usurpation at this prestige is told as dropping the office, not as taking the crown.
static func drops_office(prestige: float) -> bool:
	return prestige < DROPPED_BELOW


## Plays one round, changing the state in place, and returns its events in order: {kind: "war", actor} or {kind:
## "assertion" or "usurpation", actor, against, won, claim, prestige (the holder's and the office's before the move)}.
## leads is the chance that the holder commands a war himself.
static func play_round(
	state: Dictionary, threat: float, sanction: float, rng: RandomNumberGenerator, leads: float = 0.0
) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if rng.randf() < threat:
		var commander: int = state.holder if rng.randf() < leads else general(state)
		fight_war(state, commander)
		events.append({"kind": "war", "actor": commander})
	drift(state)
	grow_used(state, threat)
	if rng.randf() < CONSIDER and has_figurehead(state, threat):
		if assert_value(state, threat) > accept_value(state):
			events.append(_assertion(state, threat, rng))
	# Who rules is asked again: an assertion won may have settled it.
	if rng.randf() < CONSIDER and has_figurehead(state, threat):
		var s := ruler(state, threat)
		if usurp_value(state, s, sanction) > keep_value(state, s):
			events.append(_usurpation(state, s, sanction, rng))
	return events


## The general in the field when the holder stays at home: of the others the one with most force, the first of equals.
static func general(state: Dictionary) -> int:
	var strongest := 1 if state.holder == 0 else 0
	for i: int in state.actors.size():
		if i != state.holder and state.actors[i].force > state.actors[strongest].force:
			strongest = i
	return strongest


## The commander gains force by a war, from the others in proportion.
static func fight_war(state: Dictionary, commander: int) -> void:
	var others: float = 1.0 - state.actors[commander].force
	if others <= 0.0:
		return
	var part := minf(WAR_GAIN / others, 1.0)
	for i: int in state.actors.size():
		if i != commander:
			_give(state, i, commander, "force", part)


## Some force slips to deputies; then revenue and appointments follow force, and force follows the two of them, each
## from where they stood.
static func drift(state: Dictionary) -> void:
	_delegate(state)
	for actor: Dictionary in state.actors:
		var force: float = actor.force
		actor.force = lerpf(force, (actor.revenue + actor.appointments) / 2.0, DRIFT)
		actor.revenue = lerpf(actor.revenue, force, DRIFT)
		actor.appointments = lerpf(actor.appointments, force, DRIFT)


## People get used to the holder and to the ruler in fact, and the office recovers.
static func grow_used(state: Dictionary, threat: float) -> void:
	var ruling := ruler(state, threat)
	for i: int in state.actors.size():
		if i == state.holder or i == ruling:
			state.actors[i].claim = minf(state.actors[i].claim + CLAIM_GROWTH, 1.0)
	state.prestige = minf(state.prestige + PRESTIGE_REGAINED, 1.0)


## A figurehead who wins takes back part of what the ruler has. One who loses is replaced by a pliant holder, in the
## same seat of the list, with what the ruler leaves him.
static func end_assertion(state: Dictionary, ruling: int, won: bool) -> void:
	for kind in KINDS:
		if won:
			_give(state, ruling, state.holder, kind, RECLAIMED)
		else:
			_give(state, state.holder, ruling, kind, FORFEIT)
	if not won:
		_holder(state).claim = PLIANT_CLAIM
		_lose_prestige(state)


## A usurper who wins takes the office and all the old holder has. One who loses forfeits part of his shares, split
## among the others in proportion to what they have.
static func end_usurpation(state: Dictionary, s: int, sanction: float, won: bool) -> void:
	if not won:
		_forfeit(state, s)
		return
	for kind in KINDS:
		_give(state, state.holder, s, kind, 1.0)
	_holder(state).claim = DEPOSED_CLAIM
	state.actors[s].claim = _blessed_claim(state, s, sanction)
	state.holder = s
	_lose_prestige(state)


static func _assertion(state: Dictionary, threat: float, rng: RandomNumberGenerator) -> Dictionary:
	var ruling := ruler(state, threat)
	var won := rng.randf() < assert_chance(state, threat)
	var event := {
		"kind": "assertion", "actor": state.holder, "against": ruling, "won": won,
		"claim": _holder(state).claim, "prestige": state.prestige,
	}
	end_assertion(state, ruling, won)
	return event


static func _usurpation(state: Dictionary, s: int, sanction: float, rng: RandomNumberGenerator) -> Dictionary:
	var won := rng.randf() < usurp_chance(state, s, sanction)
	var event := {
		"kind": "usurpation", "actor": s, "against": state.holder, "won": won,
		"claim": _holder(state).claim, "prestige": state.prestige,
	}
	end_usurpation(state, s, sanction, won)
	return event


## A part of everybody's force slips to deputies, who may be anybody's men: it is spread equally over the actors.
static func _delegate(state: Dictionary) -> void:
	var slipped := 0.0
	for actor: Dictionary in state.actors:
		slipped += actor.force * LEAK
		actor.force *= 1.0 - LEAK
	for actor: Dictionary in state.actors:
		actor.force += slipped / state.actors.size()


static func _forfeit(state: Dictionary, s: int) -> void:
	for kind in KINDS:
		var own: float = state.actors[s][kind]
		var others := 1.0 - own
		if others <= 0.0:
			continue
		for i: int in state.actors.size():
			state.actors[i][kind] *= (1.0 - FORFEIT) if i == s else 1.0 + own * FORFEIT / others


static func _holder(state: Dictionary) -> Dictionary:
	return state.actors[state.holder]


static func _holder_name(state: Dictionary) -> float:
	return name_of(_holder(state).claim, state.prestige)


static func _lose_prestige(state: Dictionary) -> void:
	state.prestige = maxf(state.prestige - PRESTIGE_LOST, 0.0)


## The force of everybody but the holder and s.
static func _force_of_others(state: Dictionary, s: int) -> float:
	var force := 0.0
	for i: int in state.actors.size():
		if i != s and i != state.holder:
			force += state.actors[i].force
	return force


## Moves a part of one actor's share of a kind to another.
static func _give(state: Dictionary, from: int, to: int, kind: String, part: float) -> void:
	var given: float = state.actors[from][kind] * part
	state.actors[from][kind] -= given
	state.actors[to][kind] += given
