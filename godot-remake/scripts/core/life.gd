extends RefCounted
## One raider's life among evolved rivals in career.gd. He is one band among others, one more in the season he chooses, in a world that has
## run until then: every rule is the same for him as for any. His life ends with his band or after Career.LIFE seasons.
## A `player` is any object with turn(life) while he roams, at_home(life) on his land, at_lodging(life) on another's, takes(life, site),
## answers(life, site, band, choices) and lets(life, asked), see settlers.gd.
## Held by tests/check_life.gd.

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")
const Settlers = preload("res://scripts/core/settlers.gd")

var game: Career
var you: int  ## his band
## The styles others set out with, and of each band so far. In his own place among the bands is himself while he plays.
var pool := []
var bands := []
var all := []  ## the bands of this season

var _player: Object


func _init(from_seed: int, starts: int = 0) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([from_seed, "life"])
	var runs := Bots.evolved()
	for style: Array in runs[dice.randi_range(0, runs.size() - 1)]:
		pool.append(PackedFloat64Array(style))
	game = Career.new(from_seed)
	while game.season < starts:
		Bots.play_season(game, bands, pool)
	you = game.set_out()
	bands.append(null)


## Once this is so there is no more to play.
func over() -> bool:
	return not game.alive(you) or game.age(you) >= Career.LIFE


func play_season(player: Object) -> void:
	_player = player
	all = bands.duplicate()
	all[you] = self
	Bots.play_season(game, all, pool)
	bands.append_array(all.slice(bands.size()))
	_player = null
	all = []  # he is among them himself, and would never be freed


# What career_bots.gd asks of a band.

func act(_game: Career, _band: int, _bands: Array) -> void:
	if game.roams(you):
		_player.turn(self)
	elif game.land[you] != Career.NOBODY:
		_player.at_home(self)
	else:
		_player.at_lodging(self)


func takes(_game: Career, _band: int, site: Array) -> bool:
	return _player.takes(self, site)


func answers(_game: Career, site: Array, band: int, choices: Array) -> Array:
	return _player.answers(self, site, band, choices)


func lets(_game: Career, _band: int, asked: Dictionary) -> bool:
	return _player.lets(self, asked)


# His moves. While he roams a season is go_home, or a visit and then settle, ask to be let in, raid or neither. On his land it is
# settle (elsewhere), raid, leave or neither, on another's settle, leave or neither. With land he may bring people besides.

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


## Whether he lives there now: somebody else may.
func settle(site: Array) -> bool:
	return game.settle(you, site, "settled")


## What a holding would let him keep if he lived there: see Settlers.offer.
func offer(site: Array) -> Array:
	return Settlers.offer(game, you, game.number_of(game.real(site)))


func lodge(site: Array, share: float) -> bool:
	return Settlers.lodge(game, you, game.number_of(game.real(site)), share, all)


func raid(site: Array) -> void:
	Bots.raid(game, you, site, all)


func bring(money: float) -> void:
	game.bring(you, money)


func leave() -> void:
	game.leave(you)


func holding() -> Array:
	return game.places[game.land[you]]
