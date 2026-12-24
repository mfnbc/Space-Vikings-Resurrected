extends "res://tests/talk.gd"
## A person's seat in small_court.gd as text. Used by small_court_play.gd.

const Bots = preload("res://scripts/core/small_court_bots.gd")
const Court = preload("res://scripts/core/small_court.gd")

## The seats' names, the money when the land yields in full, and whether the table tells what each has got.
var _names: Array[String] = ["A", "B", "C", "D"]
var _worth := 100.0
var _purses := true
var _court: Court
var _you := 0
var _split := [0, 0, 0, 0]
var _was_asked := false  # to challenge this round, and so has seen the payments


func _init() -> void:
	_texts = {
		"split": "What you keep is your score. All lose 1/10 of their force to those you pay.",
		"land": "This land yields more next round the more evenly you split this round.",
		"owed": "Pay each what you promised and your trust rises. Pay any less and it halves.",
		"challenge": "Win and you rule. A promise is a share of your first revenue as ruler.",
		"side": "Losers of a fight, backers too, lose 1/4 of their force to the winners.",
		"trust": "Trust is how he kept earlier promises: 100 is always, or never tested.",
	}


func _name(seat: int) -> String:
	return "you" if seat == _you else _names[seat]


func _others(but: int) -> Array:
	return range(Court.SEATS).filter(func(seat: int) -> bool: return seat != but)


func _percents(shares: PackedFloat64Array, seats: Array) -> String:
	return ", ".join(seats.map(func(seat: int) -> String: return "%s %.0f%%" % [_name(seat), 100.0 * shares[seat]]))


func _table() -> void:
	_say("  seat %s force  trust" % ("  money " if _purses else ""))
	for seat in Court.SEATS:
		_say("  %-4s %s%5.0f%% %5.0f%%%s" % [_name(seat), "%7.0f " % (100.0 * _court.kept[seat]) if _purses else "", 100.0 * _court.force[seat],
			100.0 * _court.trust[seat], "  rules" if seat == _court.ruler else ""])


## What `ruler` did with the money, whether he kept a promise that was due, and what a seat that does not rule sees then.
func _tell_payments(ruler: int) -> void:
	_say("  Of %.0f money %s kept %.0f%% and paid %s." % [_worth * _court.revenue, _name(ruler), 100.0 * _court.split[ruler],
		_percents(_court.split, _others(ruler))])
	if _court.word != 0:
		_say("  %s %s what was promised: trust now %.0f%%." % [_name(ruler).capitalize(), "paid" if _court.word > 0 else "did not pay",
			100.0 * _court.trust[ruler]])
		_explain("trust")
	if ruler != _you:
		_table()


## What happened after the payments, which a ruler has yet to see.
func _tell(ruler: int) -> void:
	if ruler == _you:
		_tell_payments(ruler)
	var who := _court.challenger
	if who == Court.NOBODY:
		_say("  Nobody challenged.")
		return
	_say("  %s challenged %s. %s." % [_name(who).capitalize(), _name(ruler), ". ".join(_others(who).filter(func(seat: int) -> bool:
		return seat != ruler).map(func(seat: int) -> String:
			return "%s backed %s" % [_name(seat).capitalize(), ["neither", _name(who), _name(ruler)][_court.backing[seat]]]))])
	_say("  The chance was %.0f%%, and %s %s." % [100.0 * _court.odds, _name(who), "won" if _court.ruler == who else "lost"])


## The chance of `who` against the ruler if `seats` take the side `way` and nobody else joins.
func _chance(who: int, way: int, seats: Array) -> String:
	var sides: PackedInt32Array = [0, 0, 0, 0]
	for seat: int in seats:
		sides[seat] = way
	return "%.0f%%" % (100.0 * Court.chance(_court.force, who, _court.ruler, sides))


## The player as ruler; see play_round. Asks how to split: Enter pays what he owes, else the same as last time.
func shares(court: Court) -> PackedFloat64Array:
	_table()
	var others := _others(_you)
	var owed := Array(court.owed).map(func(share: float) -> int: return roundi(100.0 * share))
	var due: bool = owed.max() > 0
	var usual: Array = owed if due else _split
	_explain("owed" if due else "split")
	if court.land > 0.0:
		_explain("land")
	var question := "Split %.0f money: %% for %s [Enter%s: %s]" % [_worth * (1.0 - court.land + court.land * Court.spread(court.split)),
		" ".join(others.map(_name)), " keeps your promise" if due else "", " ".join(others.map(func(seat: int) -> String: return str(usual[seat])))]
	while not _left:
		var said := _line(question)
		var parts := Array(said.split(" ", false))
		if parts.is_empty() or _left:
			break
		var numbers := parts.map(func(part: String) -> int: return part.to_int() if part.is_valid_int() and part.to_int() >= 0 else 101)
		if numbers.size() == 3 and numbers[0] + numbers[1] + numbers[2] <= 100:
			for i in 3:
				usual[others[i]] = numbers[i]
			break
		_say("Three whole numbers, 100 together at most, such as 20 0 5.")
	var result := PackedFloat64Array(usual.map(func(percent: int) -> float: return percent / 100.0))
	result[_you] = 1.0 - (usual[others[0]] + usual[others[1]] + usual[others[2]]) / 100.0
	return result


## The player when it is his turn to challenge: what he promises each backer, below 0 for no.
func promise(court: Court) -> float:
	_was_asked = true
	_tell_payments(court.ruler)
	_explain("challenge")
	_say("  Your chance: %s alone, %s if both others back you, %s if both back %s." % [_chance(_you, 0, []),
		_chance(_you, 1, _others(_you)), _chance(_you, -1, _others(_you)), _name(court.ruler)])
	return _ask("Challenge %s? Promise each backer 0 to 50%%, or -1 for no" % _name(court.ruler), -1, 50, -1) / 100.0


## The player when `who` challenges somebody else: whom he backs.
func side(court: Court, who: int, promised: float) -> int:
	if not _was_asked:
		_tell_payments(court.ruler)
	_say("  %s challenges %s and promises you %.0f%% (his trust is %.0f%%)." % [_name(who), _name(court.ruler), 100.0 * promised, 100.0 * court.trust[who]])
	_say("  His chance if nobody else joins: %s, with you %s, with you for %s %s." % [_chance(who, 0, []),
		_chance(who, 1, [_you]), _name(court.ruler), _chance(who, -1, [_you])])
	_explain("side")
	return [0, 1, -1][_ask("Back 1 %s, 2 %s, 0 neither" % [_name(who), _name(court.ruler)], 0, 2, 0)]
