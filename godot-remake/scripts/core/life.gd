extends RefCounted
## One raider's whole life among evolved rivals and governors: career.gd until he has land, then the planet's government is
## one small_court.gd with him in a seat that does not rule. Also what he has heard of planets he is not at.
## The bridge between the two games:
##   Crew: a full crew is a quarter of the court's force, one seat's worth; the three others share the rest alike.
##   Back: his seat's force in quarters is his crew on the planet and when he leaves; above one crew does not count.
##   Time: one round of the court a season, after the raids of the season, from the season after he got land.
##   Money: the court splits what the planet made, less the protector's share and tribute paid, times the court's revenue.
##   Land: his share comes off the top as before, whoever rules, for as long as he holds the post of protector.
##   Rule: the ruler answers raiders. He may give the post, and the share, to a rival. A post left empty his crew fills unpaid.
## A `player` is any object with turn(life), at_court(life, pot, since), leaves(), pays_off(life, band, ask),
## gives_land(life, band, part), and what small_court_bots.gd asks of a person. Held by tests/check_life.gd.

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Court = preload("res://scripts/core/small_court.gd")
const CourtBots = preload("res://scripts/core/small_court_bots.gd")
const NewsRules = preload("res://scripts/rules/news_rules.gd")

const YOU := 0
const RIVALS := 3
const LAND := 0.5  ## how much the court's revenue depends on an even split
const OFFER := 0.05  ## the share a governor offers of his own accord
const HOME_LATE := 3  ## seasons news takes home: as long as to the far side of the ring
const DEEDS: Array[String] = ["raid", "beaten", "paid", "land", "turned", "betrayal", "dismissed", "left", "rule"]

var game: Career
var rivals := []
var governors := []
## While he lives on a planet: its court, his seat there, the planet. Else null, NOBODY, NOBODY.
var court: Court
var seat := Career.NOBODY
var planet := Career.NOBODY
## By planet, the newest he knows: {"season", "planet", "output", "holder", "deed" (as in Career.history, or empty)}.
var heard: Array[Dictionary] = []
## Money his planet never made, as its rulers split unevenly.
var wasted := 0.0

var _reports: Array[Dictionary] = []
var _styles: Array[PackedFloat64Array] = []
var _player: Object


func _init(from_seed: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([from_seed, "life"])
	var runs := Bots.evolved()
	var run: Dictionary = runs[dice.randi_range(0, runs.size() - 1)]
	for i in RIVALS:
		rivals.append(PackedFloat64Array(run.bands[dice.randi_range(0, run.bands.size() - 1)]))
	for i in Career.PLANETS:
		governors.append(PackedFloat64Array(run.governors[dice.randi_range(0, run.governors.size() - 1)]))
	_styles = CourtBots.table(CourtBots.evolved(LAND), dice)
	game = Career.new(from_seed, RIVALS + 1)
	for i in Career.PLANETS:
		heard.append(_report(i, 0))


## Whether a loss or payment brings an expedition.
static func provokes(amount: float) -> bool:
	return NewsRules.response_worth(amount, Career.SPONSOR_LY)


func rules() -> bool:
	return court != null and court.ruler == seat


func play_season(player: Object) -> void:
	_player = player
	var since := game.history.size()
	var now := game.season
	var settled := court != null
	var over := governors.duplicate()
	if settled:
		over[planet] = self
		if game.holder[planet] == Career.NOBODY:
			_take_post(YOU, 0.0)
	Bots.play_season(game, [self] + rivals, over)
	for i in Career.PLANETS:
		if game.history.slice(since).any(func(deed: Array) -> bool: return deed[3] == i):
			_reports.append(_report(i, now))
	if settled:
		_hold_court(since)
	_hear()
	_player = null


## What Bots asks of a band.
func act(_game: Career, _band: int) -> void:
	if court == null:
		if game.place[YOU] != Career.HOME:
			_look()
		_player.turn(self)


## What Bots asks of the governor of the planet he lives on: the ruler answers, the old governor's habits until he rules.
func grants(_game: Career, _planet: int, band: int, part: float) -> bool:
	if band == game.holder[planet]:
		return true
	if not rules() or game.holder[planet] != YOU or not _player.gives_land(self, band, part):
		return false
	game.holder[planet] = Career.NOBODY
	game.land[YOU] = Career.NOBODY
	return true


func pays(_game: Career, _planet: int, band: int, ask: float) -> bool:
	return _player.pays_off(self, band, ask) if rules() else Bots.pays(governors[planet], game, planet, band, ask)


# His moves while he roams: one of go, go_home or neither a season, then on a planet what he likes.

func can_go() -> bool:
	return game.place[YOU] == Career.HOME or game.fuel[YOU] >= Bots.BandRules.HOP_LY + Career.HOME_LY


func go(to: int) -> void:
	if to != game.place[YOU]:
		game.travel(YOU, to)
	_look()


func go_home() -> void:
	game.go_home(YOU)
	_hear()


func odds() -> float:
	return Career.chance(game.force[YOU], game.help(game.place[YOU]))


## Whether the governor here would give him `part` of the output for good.
func would_grant(part: float) -> bool:
	var here := game.place[YOU]
	return game.holder[here] == Career.NOBODY and Bots.grants(governors[here], game, here, YOU, part)


func ask_land(part: float) -> bool:
	if not would_grant(part):
		return false
	game.settle(YOU, game.place[YOU], part)
	_sit()
	return true


## Whether the governor here will pay `amount`. If so, it is for him to call Career.pay.
func demand(amount: float) -> bool:
	var here := game.place[YOU]
	if Bots.pays(governors[here], game, here, YOU, amount):
		return true
	game.history.append([game.season, "refused", YOU, here, amount])
	return false


## Raids for `amount` of a full season's output, or all there is.
func raid(amount: float) -> bool:
	return game.raid(YOU, game.place[YOU], clampf((amount - 1e-9) / game.output[game.place[YOU]], 0.0, 1.0))


func _take_post(band: int, part: float) -> void:
	game.holder[planet] = band
	game.land[band] = planet
	game.share[planet] = part


func _sit() -> void:
	planet = game.place[YOU]
	court = Court.new(hash([game.dice.seed, game.season, "court"]), LAND)
	seat = (court.ruler + 1) % Court.SEATS
	var his := game.force[YOU] / Court.SEATS
	for other in Court.SEATS:
		court.force[other] = his if other == seat else (1.0 - his) / (Court.SEATS - 1)


func _crew() -> float:
	return minf(1.0, court.force[seat] * Court.SEATS)


## The season's money and the court's round. Career.end gave the governor all but the protector's share: of that the court
## makes what an uneven split leaves of it, and he is paid as the ruler splits.
func _hold_court(since: int) -> void:
	var pot := game.output[planet] * (1.0 - (game.share[planet] if game.holder[planet] != Career.NOBODY else 0.0))
	for deed in game.history.slice(since):
		pot -= deed[4] if deed[1] == "paid" and deed[3] == planet else 0.0
		if deed[1] == "struck" and deed[2] == YOU:
			court.force[seat] *= Career.STRUCK
	pot = maxf(pot, 0.0)
	_player.at_court(self, pot, since)
	var ruler := court.ruler
	CourtBots.play_round(court, _styles, seat, _player)
	var made := pot * court.revenue
	wasted += pot - made
	game.kept[planet] -= pot - made + made * court.split[seat]
	game.hoard[YOU] += made * court.split[seat]
	if court.ruler != ruler and seat in [ruler, court.ruler]:
		game.history.append([game.season - 1, "rule" if rules() else "fell", YOU, planet, 0.0])
	elif court.challenger == seat:
		game.history.append([game.season - 1, "failed", YOU, planet, 0.0])
	game.force[YOU] = _crew()
	if _player.leaves():
		_leave()


func _leave() -> void:
	if game.holder[planet] == YOU:
		game.holder[planet] = Career.NOBODY
		game.land[YOU] = Career.NOBODY
	game.history.append([game.season - 1, "left", YOU, planet, 0.0])
	court = null
	seat = Career.NOBODY
	planet = Career.NOBODY


## What is true of a planet now, dated `season`.
func _report(of: int, season: int) -> Dictionary:
	var deeds := game.history.filter(func(deed: Array) -> bool: return deed[3] == of and deed[1] in DEEDS)
	return {"season": season, "planet": of, "output": game.output[of], "holder": game.holder[of], "deed": [] if deeds.is_empty() else deeds[-1]}


func _look() -> void:
	_hear()
	heard[game.place[YOU]] = _report(game.place[YOU], game.season)


## Takes in the news that has reached the place he is at: a season late for each step round the ring, as in Career.tell.
func _hear() -> void:
	var here := game.place[YOU]
	for report in _reports:
		var late := HOME_LATE if here == Career.HOME else Career.apart(here, report.planet)
		if report.season + late <= game.season and report.season >= heard[report.planet].season:
			heard[report.planet] = report
