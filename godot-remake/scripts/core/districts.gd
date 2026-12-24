extends RefCounted
## A planet opened: a district for each seat of its court (small_court.gd), held by whoever has the seat, the first the most open to
## raiders. Nothing is kept of them: what each makes and has lost is read from the planet's own ledger, so an opened planet is
## the planet it was, deed for deed, and to fold it is to stop reading.
## A raid comes in at the first district and goes on to the next for what the ones before it do not have. Every district regrows by
## Career's one rule. A district's money is in seasons of the whole planet, so the four add up to what the planet makes.
## Who opens a planet, and what follows from it there, is in life.gd. Held by tests/check_districts.gd.

const BandRules = preload("res://scripts/rules/band_rules.gd")
const Career = preload("res://scripts/core/career.gd")
const Court = preload("res://scripts/core/small_court.gd")

const FULL := 1.0 / Court.SEATS  ## what a district makes that nobody has raided

## By seat: what its district makes, all it ever lost, and the last raid that reached it: [season, who, what it lost] or [].
var makes := PackedFloat64Array(Array(Career._row(Court.SEATS, FULL)))
var lost := Career._row(Court.SEATS, 0.0)
var last: Array[Array] = [[], [], [], []]


## The districts of a planet by its ledger, as they are once season `now` has regrown.
func _init(ledger: Array, now: int) -> void:
	var season := 0
	for line: Array in ledger:
		if line[Career.WHAT] not in ["raid", "betrayal"]:
			continue
		_regrow(line[Career.SEASON] - season)
		season = line[Career.SEASON]
		var rest: float = line[Career.AMOUNT]
		for seat in Court.SEATS:
			var part := minf(rest, makes[seat])
			if part > 1e-9:  # less is rounding
				makes[seat] -= part
				lost[seat] += part
				rest -= part
				last[seat] = [season, line[Career.WHO], part]
	_regrow(now - season)


func _regrow(seasons: int) -> void:
	for seat in Court.SEATS:
		makes[seat] = FULL - (FULL - makes[seat]) * pow(1.0 - BandRules.RECOVERY, seasons)


## How a district's losses compare to those of the mean one: 1 where nothing was ever lost.
func harm(seat: int) -> float:
	var all := 0.0
	for one in lost:
		all += one
	return lost[seat] * Court.SEATS / all if all > 0.0 else 1.0
