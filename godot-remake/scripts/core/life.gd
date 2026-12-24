extends RefCounted
## One raider's life among evolved rivals: career.gd until he has land, then the four who hold the country round about have one
## small_court.gd with him in a seat that does not rule. He is one band among others, one more in the season he chooses, in a
## world that has run until then: career.gd's rules are the same for him as for any. His life ends with his band or after
## Career.LIFE seasons. Only the court is his alone, a rival's land has none.
## The bridge between the two games:
##   Crew: a full crew is a quarter of the court's force, one seat's worth; the three others share the rest alike. Above one crew does
##     not count. What his crew loses his seat loses, and what the court wears away is gone from his crew.
##   Time: one round of the court a season, after the raids of the season, from the season after he got land.
##   Money: the court splits what four holdings like his bring in, his own as the season left it, times the court's revenue.
##   Land: his whichever seat rules. He leaves it when he likes, and then has neither land nor seat.
## A `player` is any object with turn(life), at_home(life), at_court(life, pot, since), takes(life, living), answers(life, site, band,
## choices), and what small_court_bots.gd asks of a person. Held by tests/check_life.gd.

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Court = preload("res://scripts/core/small_court.gd")
const CourtBots = preload("res://scripts/core/small_court_bots.gd")

const LAND := 0.5  ## how much the court's revenue depends on an even split

var game: Career
var you: int  ## his band
## The styles others set out with, and of each band so far. In his own place among the bands is himself.
var pool := []
var bands := []
## While he has land: its court and his seat there. Else null and NOBODY.
var court: Court
var seat := Career.NOBODY
## Money that was never made, as those who rule split unevenly, and what the three others put in less what they took.
var wasted := 0.0
var others := 0.0

var _styles: Array[PackedFloat64Array] = []
var _player: Object


func _init(from_seed: int, starts: int = 0) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([from_seed, "life"])
	var runs := Bots.evolved()
	for style: Array in runs[dice.randi_range(0, runs.size() - 1)]:
		pool.append(PackedFloat64Array(style))
	_styles = CourtBots.table(CourtBots.evolved(LAND), dice)
	game = Career.new(from_seed)
	while game.season < starts:
		Bots.play_season(game, bands, pool)
	you = game.set_out()
	bands.append(null)


func rules() -> bool:
	return court != null and court.ruler == seat and game.alive(you)


## Once this is so there is no more to play.
func over() -> bool:
	return not game.alive(you) or game.age(you) >= Career.LIFE


func play_season(player: Object) -> void:
	_player = player
	var since := game.history.size()
	var held := game.land[you]
	var crew := game.force[you]
	var all := bands.duplicate()
	all[you] = self
	Bots.play_season(game, all, pool)
	bands.append_array(all.slice(bands.size()))
	if not game.alive(you) or game.land[you] == Career.NOBODY:
		court = null
		seat = Career.NOBODY
	elif game.land[you] != held:
		_sit()
	else:
		court.force[seat] *= game.force[you] / crew
		_hold_court(since)
	_player = null


# What career_bots.gd asks of a band.

func act(_game: Career, _band: int, all: Array) -> void:
	_all = all
	if game.land[you] == Career.NOBODY:
		_player.turn(self)
	else:
		_player.at_home(self)


func takes(_game: Career, _band: int, living: float) -> bool:
	return _player.takes(self, living)


func answers(_game: Career, site: Array, band: int, choices: Array) -> Array:
	return _player.answers(self, site, band, choices)


# His moves. While he roams a season is go_home, or a visit and then settle, raid or neither; on his land it is raid, leave or neither.

var _all := []


func reach() -> PackedInt32Array:
	return Bots.reach(game, you)


## Whether he is there now: he can go no farther than any band that means to come home.
func visit(to: int) -> bool:
	if to == Career.HOME or (to not in reach() and to != game.place[you]):
		return false
	game.visit(you, to)
	return true


func go_home() -> void:
	game.go_home(you)


func settle(site: Array) -> void:
	game.settle(you, site, "settled")


func raid(site: Array) -> void:
	Bots.raid(game, you, site, _all)


func leave() -> void:
	game.leave(you)


func holding() -> Array:
	return game.places[game.land[you]]


func _sit() -> void:
	court = Court.new(hash([game.dice.seed, game.season, "court"]), LAND)
	seat = (court.ruler + 1) % Court.SEATS
	var his := game.force[you] / Court.SEATS
	for other in Court.SEATS:
		court.force[other] = his if other == seat else (1.0 - his) / (Court.SEATS - 1)


## The season's money and the court's round. Career.end gave him what his holding brought in: he puts it to that of the three others, of the
## sum the court makes what an uneven split leaves of it, and he is paid as the ruler splits.
func _hold_court(since: int) -> void:
	var living: float = holding()[Career.LIVING]
	var own := living * maxf(1.0 - game.missed[you], 0.0)
	var pot := own + (Court.SEATS - 1) * living
	_player.at_court(self, pot, since)
	var ruler := court.ruler
	CourtBots.play_round(court, _styles, seat, _player)
	var made := pot * court.revenue
	wasted += pot - made
	others += (Court.SEATS - 1) * living - made * (1.0 - court.split[seat])
	game.hoard[you] += made * court.split[seat] - own
	if game.age(you) == Career.LIFE:
		game.worth[you] = game.hoard[you] + game.loot[you]  # the last season's court counts too
	if court.ruler != ruler and seat in [ruler, court.ruler]:
		game.write("rule" if rules() else "fell", you, game.place[you], 0.0, 0.0, Career.NOBODY, game.season - 1)
	elif court.challenger == seat:
		game.write("failed", you, game.place[you], 0.0, 0.0, Career.NOBODY, game.season - 1)
	game.force[you] = minf(1.0, court.force[seat] * Court.SEATS)
