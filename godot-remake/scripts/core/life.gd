extends RefCounted
## One raider's life among evolved rivals in career.gd. He is one band among others, one more in the season he chooses, in a world that has
## run until then: every rule is the same for him as for any. His life ends with his band or after Career.LIFE seasons.
## A `player` is any object with turn(life), at_home(life), takes(life, site) and answers(life, site, band, choices).
## Held by tests/check_life.gd.

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")

var game: Career
var you: int  ## his band
## The styles others set out with, and of each band so far. In his own place among the bands is himself while he plays.
var pool := []
var bands := []

var _player: Object
var _all := []  # the bands of this season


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
	var all := bands.duplicate()
	all[you] = self
	Bots.play_season(game, all, pool)
	bands.append_array(all.slice(bands.size()))
	_player = null
	_all = []  # he is among them himself, and would never be freed


# What career_bots.gd asks of a band.

func act(_game: Career, _band: int, all: Array) -> void:
	_all = all
	if game.land[you] == Career.NOBODY:
		_player.turn(self)
	else:
		_player.at_home(self)


func takes(_game: Career, _band: int, site: Array) -> bool:
	return _player.takes(self, site)


func answers(_game: Career, site: Array, band: int, choices: Array) -> Array:
	return _player.answers(self, site, band, choices)


# His moves. While he roams a season is go_home, or a visit and then settle, raid or neither. On his land it is settle (elsewhere), raid,
# leave or neither. With land he may bring people besides.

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


func bring(money: float) -> void:
	game.bring(you, money)


func leave() -> void:
	game.leave(you)


func holding() -> Array:
	return game.places[game.land[you]]
