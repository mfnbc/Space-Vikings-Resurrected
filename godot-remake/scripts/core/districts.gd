extends RefCounted
## A planet opened: a district for each seat of its court (small_court.gd), held by whoever has the seat, the first the most open to
## raiders. What each makes and has lost is read from the planet's own ledger by land_rules.gd's rules for where a raid lands and
## how land regrows, so an opened planet is the planet it was, deed for deed, and to fold it is to stop reading.
## Money is in seasons of the whole planet, so the four add up to what the planet makes.
## Who opens a planet, and what follows from it there, is in life.gd. Held by tests/check_districts.gd.

const Career = preload("res://scripts/core/career.gd")
const LandRules = preload("res://scripts/rules/land_rules.gd")

## By seat: what its district makes, all it ever lost, and the last raid that landed there: [season, who, what it lost] or [].
var makes := LandRules.whole()
var lost := Career._row(LandRules.DISTRICTS, 0.0)
var last: Array[Array] = [[], [], [], []]


## The districts of a planet by its ledger, as they are once season `now` has regrown.
func _init(ledger: Array, now: int) -> void:
	var season := 0
	for line: Array in ledger:
		if line[Career.WHAT] not in ["raid", "betrayal"]:
			continue
		_regrow(line[Career.SEASON] - season)
		season = line[Career.SEASON]
		var at := LandRules.landing(makes)
		makes[at] -= line[Career.AMOUNT]
		lost[at] += line[Career.AMOUNT]
		last[at] = [season, line[Career.WHO], line[Career.AMOUNT]]
	_regrow(now - season)


func _regrow(seasons: int) -> void:
	for season in seasons:
		LandRules.regrow(makes)
