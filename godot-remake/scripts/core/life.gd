extends RefCounted
## One raider's life among evolved rivals and governors: career.gd until he has land, then the planet's government is one
## small_court.gd with him in a seat that does not rule. He is one band among others, one more in the season he chooses, in a
## world that has run until then: career.gd's rules and the governors' habits are the same for him as for any. His life ends
## with his band or after Career.LIFE seasons. Only the court is his alone, a rival's land has none.
## The bridge between the two games:
##   Crew: a full crew is a quarter of the court's force, one seat's worth; the three others share the rest alike.
##   Back: his seat's force in quarters is his crew on the planet and when he leaves; above one crew does not count.
##     What his crew loses to raids and expeditions his seat loses, and the men he hires as protector join it.
##     What the court wears away he cannot hire back: money buys no force there.
##   Time: one round of the court a season, after the raids of the season, from the season after he got land.
##   Money: the court splits what the planet made, less the protector's share and tribute paid, times the court's revenue.
##   Land: his share comes off the top as before, whoever rules, for as long as he holds the post of protector.
##   Rule: the ruler answers raiders, else the governor's habits do. He may give the post, and the share, to a rival. A post left
##     empty his crew fills unpaid.
##   Districts: while he lives there the planet is open (districts.gd), the district of each seat being what its holder looks to. Whether a
##     band is worth the post the governor's habits say as ever, but by the harm done to the ruler's own district.
##   Out: a protector the governor sends away, or who turns on the planet, loses his seat with his land.
## A `player` is any object with turn(life), at_court(life, pot, since), leaves(), pays_off(life, band, ask),
## gives_land(life, band, part), and what small_court_bots.gd asks of a person. Held by tests/check_life.gd.

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Court = preload("res://scripts/core/small_court.gd")
const CourtBots = preload("res://scripts/core/small_court_bots.gd")
const Districts = preload("res://scripts/core/districts.gd")
const NewsRules = preload("res://scripts/rules/news_rules.gd")

const LAND := 0.5  ## how much the court's revenue depends on an even split

var game: Career
var you: int  ## his band
## The styles others set out with, of each band so far, and of each planet's governor. His own place among the bands is not used.
var pool := []
var bands := []
var governors := []
## While he lives on a planet: its court, his seat there, the planet. Else null, NOBODY, NOBODY.
var court: Court
var seat := Career.NOBODY
var planet := Career.NOBODY
## Money his planet never made, as its rulers split unevenly.
var wasted := 0.0

var _felt := 0  # how much of the history his seat has felt
var _styles: Array[PackedFloat64Array] = []
var _player: Object


func _init(from_seed: int, starts: int = 0) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([from_seed, "life"])
	var runs := Bots.evolved()
	var run: Dictionary = runs[dice.randi_range(0, runs.size() - 1)]
	for style: Array in run.bands:
		pool.append(PackedFloat64Array(style))
	for i in Career.planets:
		governors.append(PackedFloat64Array(run.governors[dice.randi_range(0, run.governors.size() - 1)]))
	_styles = CourtBots.table(CourtBots.evolved(LAND), dice)
	game = Career.new(from_seed)
	while game.season < starts:
		Bots.play_season(game, bands, governors, pool)
	you = game.set_out()
	bands.append(pool[0])


## Whether a loss or payment brings an expedition.
static func provokes(amount: float) -> bool:
	return NewsRules.response_worth(amount, Career.SPONSOR_LY)


func rules() -> bool:
	return court != null and court.ruler == seat and game.alive(you)


## Once this is so there is no more to play.
func over() -> bool:
	return not game.alive(you) or game.age(you) >= Career.LIFE


func play_season(player: Object) -> void:
	_player = player
	var since := game.history.size()
	var sat := court
	var ruling := governors.duplicate()
	if sat != null:
		ruling[planet] = self
		if game.holder[planet] == Career.NOBODY and game.alive(you):
			_take_post(you, 0.0)
	var all := bands.duplicate()
	all[you] = self
	Bots.play_season(game, all, ruling, pool)
	bands.append_array(all.slice(bands.size()))
	if not game.alive(you):
		_rise()
	elif court != null:
		_feel()
		if court == sat:
			_hold_court(since)
	_player = null


## What Bots asks of a band.
func act(_game: Career, _band: int) -> void:
	if court == null:
		_player.turn(self)
	elif _player.leaves():
		_leave()


## What Bots asks of the governor of the planet he lives on.
func grants(_game: Career, at: int, band: int, part: float) -> bool:
	var guard := game.holder[at]
	if rules():
		if band == you:
			return true
		if guard not in [you, band, Career.NOBODY] or not _player.gives_land(self, band, part):
			return false
		if guard == you:
			game.holder[at] = Career.NOBODY
			game.land[you] = Career.NOBODY
		return true
	var granted := guard in [band, Career.NOBODY] and Bots.grants(governors[at], game, at, band, part, _harm())
	if band == you and not granted:
		_rise()
	return granted


## His planet by district in season `now`, which has begun.
func districts(now: int) -> Districts:
	return Districts.new(game.ledgers[planet], now)


## The harm done to the ruler's district beside the mean one's. Without him the planet is one.
func _harm() -> float:
	return districts(game.season).harm(court.ruler) if court != null and game.alive(you) else 1.0


func pays(_game: Career, at: int, band: int, ask: float) -> bool:
	return _player.pays_off(self, band, ask) if rules() else Bots.pays(governors[at], game, at, band, ask)


# His moves while he roams: one of go, go_home or neither a season, then on a planet what he likes.

func reach() -> PackedInt32Array:
	return Bots.reach(game, you)


## Whether he is there now: he can go no farther than any band that means to come home.
func go(to: int) -> bool:
	if to in reach():
		game.travel(you, to)
	return to == game.place[you]


func go_home() -> void:
	game.go_home(you)


func odds() -> float:
	return Career.chance(game.force[you], game.help(game.place[you]))


## Asks the governor here for `part` of the output for good.
func ask_land(part: float) -> bool:
	var here := game.place[you]
	if game.holder[here] != Career.NOBODY or not Bots.grants(governors[here], game, here, you, part):
		return false
	game.settle(you, here, part)
	_sit()
	return true


## Whether the governor here will pay `amount`. If so, it is for him to call Career.pay, and to go or to raid.
func demand(amount: float) -> bool:
	var here := game.place[you]
	if Bots.pays(governors[here], game, here, you, amount):
		return true
	game.write("refused", you, here, amount)
	return false


## Raids for `amount` of a full season's output, or all there is.
func raid(amount: float) -> bool:
	return game.raid(you, game.place[you], clampf((amount - 1e-9) / game.output[game.place[you]], 0.0, 1.0))


func _take_post(band: int, part: float) -> void:
	game.holder[planet] = band
	game.land[band] = planet
	game.share[planet] = part


func _sit() -> void:
	planet = game.place[you]
	court = Court.new(hash([game.dice.seed, game.season, "court"]), LAND)
	seat = (court.ruler + 1) % Court.SEATS
	var his := game.force[you] / Court.SEATS
	for other in Court.SEATS:
		court.force[other] = his if other == seat else (1.0 - his) / (Court.SEATS - 1)
	_felt = game.history.size()


func _rise() -> void:
	court = null
	seat = Career.NOBODY
	planet = Career.NOBODY


func _crew() -> float:
	return minf(1.0, court.force[seat] * Court.SEATS)


## What the season did to his crew it does to his seat.
func _feel() -> void:
	for deed in game.history.slice(_felt):
		if deed[2] == you and deed[1] in ["struck", "overrun"]:
			court.force[seat] *= Career.STRUCK if deed[1] == "struck" else 1.0 - Career.LOSS
		elif deed[2] == you and deed[1] == "hired":
			court.force[seat] += deed[4] / Career.CREW_PRICE / Court.SEATS
	_felt = game.history.size()


## The season's money and the court's round. Career.end gave the governor all but the protector's share: of that the court
## makes what an uneven split leaves of it, and he is paid as the ruler splits.
func _hold_court(since: int) -> void:
	var pot := game.output[planet] * (1.0 - (game.share[planet] if game.holder[planet] != Career.NOBODY else 0.0))
	for deed in game.history.slice(since):
		pot -= deed[4] if deed[1] == "paid" and deed[3] == planet else 0.0
	pot = maxf(pot, 0.0)
	_player.at_court(self, pot, since)
	var ruler := court.ruler
	CourtBots.play_round(court, _styles, seat, _player)
	var made := pot * court.revenue
	wasted += pot - made
	game.kept[planet] -= pot - made + made * court.split[seat]
	game.hoard[you] += made * court.split[seat]
	if court.ruler != ruler and seat in [ruler, court.ruler]:
		game.write("rule" if rules() else "fell", you, planet, 0.0, 0.0, game.season - 1)
	elif court.challenger == seat:
		game.write("failed", you, planet, 0.0, 0.0, game.season - 1)
	game.force[you] = _crew()


## To give up land is to turn on the planet, as for any band. Who gave the post away has none to betray, and walks out.
func _leave() -> void:
	if game.land[you] != Career.NOBODY:
		game.betray(you)
	else:
		game.write("left", you, planet)
	_rise()
