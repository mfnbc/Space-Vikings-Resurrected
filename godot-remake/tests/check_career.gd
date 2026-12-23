extends Node
## Holds scripts/core/career.gd and its bots: deeds worked by hand, and what must be true of every history.
##
##   godot --headless --fixed-fps 60 --path . res://tests/check_career.tscn

const Bots = preload("res://scripts/core/career_bots.gd")
const Career = preload("res://scripts/core/career.gd")

const SEEDS := 60
## A crew no guard can stop, and one that cannot win.
const SURE := 1e15
const HOPELESS := 0.0

var _bad := 0
var _checked := 0


func _ready() -> void:
	_raids()
	_news()
	_expeditions()
	_home()
	_deals()
	_choices()
	_histories()
	print("career: %d checked, %d wrong" % [_checked, _bad])
	get_tree().quit(1 if _bad > 0 else 0)


func _near(what: String, got: float, want: float, tolerance: float = 1e-9) -> void:
	_checked += 1
	if absf(got - want) > tolerance:
		_bad += 1
		print("WRONG %s: got %.9f, want %.9f" % [what, got, want])


func _is(what: String, ok: bool) -> void:
	_checked += 1
	if not ok:
		_bad += 1
		print("WRONG ", what)


func _raids() -> void:
	_near("a full crew against a guard", Career.chance(1.0, 0.0), 2.0 / 3.0)
	_near("and a full crew beside it", Career.chance(1.0, 1.0), 0.4)
	var game := Career.new(1)
	game.force[0] = SURE
	game.travel(0, 2)
	_near("fuel from home", game.fuel[0], 47.0)
	_is("he takes it", game.raid(0, 2, 0.3))
	_near("what is left", game.output[2], 0.7)
	_near("half is carried off", game.loot[0], 0.15)
	game.travel(0, 3)
	_near("fuel for a hop", game.fuel[0], 45.3)
	game.force[0] = HOPELESS
	game.settle(1, 3, 0.1)
	_is("he is beaten", not game.raid(0, 3, 0.3))
	_near("nothing is lost", game.output[3], 1.0)
	_near("the protector has kept his word", game.word[3 * 4 + 1], 0.55)
	game.force[0] = 1.0
	game.end()
	_near("crew leaves abroad", game.force[0], 0.95)
	_near("not from land", game.force[1], 1.0)
	_near("nor at home", game.force[2], 1.0)
	_near("the raided governor", game.kept[2], 0.7)
	_near("the protected one", game.kept[3], 0.9)
	_near("his protector", game.hoard[1], 0.1)
	game.begin()
	_near("a twentieth grows back", game.output[2], 0.715)


## Planet 0 is raided in season 0 for 0.1: its neighbours hear in season 1, planet 3 across the ring in season 3.
func _news() -> void:
	var game := Career.new(1)
	game.force[0] = SURE
	game.raid(0, 0, 0.1)
	_near("the planet knows at once", game.danger[0], 0.05)
	_near("nobody else does", game.danger[4], 0.0)
	for season in 4:
		game.begin()
		for planet: int in [1, 2, 3, 4, 5]:
			var late: int = [0, 1, 2, 3, 2, 1][planet]
			_near("planet %d in season %d" % [planet, season], game.danger[planet * 4], 0.05 * pow(0.97, season - late) if season >= late else 0.0)
		game.end()
	_is("no news is left", game.news.is_empty())
	_near("a raid tells nothing of his word", game.word[4], 0.5)


## Expeditions come for more than 3 jumps of 30 light-years at 0.002 each: 0.18.
func _expeditions() -> void:
	for part: float in [0.17, 0.19]:
		var game := Career.new(1)
		game.force[0] = SURE
		game.raid(0, 0, part)
		_is("an expedition for %.2f" % part, game.news.any(func(item: Array) -> bool: return item[1] == Career.NOBODY) == (part > 0.18))
		game = Career.new(1)
		game.pay(0, 0, part, true)
		_is("and for a payment of %.2f" % part, game.news.any(func(item: Array) -> bool: return item[1] == Career.NOBODY) == (part > 0.18))
	var caught := 0
	for i in 3000:
		var game := Career.new(i)
		game.force[0] = SURE
		game.travel(0, 0)
		game.raid(0, 0, 0.5)
		game.force[0] = 1.0
		if i % 3 == 0:
			game.go_home(0)
		for season in 3:
			game.begin()
			game.season += 1
		var struck := game.force[0] < 1.0
		caught += int(struck)
		if struck:
			_is("not at home", i % 3 != 0)
			_near("half the crew", game.force[0], 0.5)
			_near("and the loot", game.loot[0], 0.0)
	_near("caught as often as the chance says", caught / 2000.0, 0.6 * exp(-0.606), 0.04)


## Home from abroad with half a crew and 30 light-years of fuel: 0.15 for crew and 47 * 0.002 for fuel.
func _home() -> void:
	var game := Career.new(1)
	game.force[0] = 0.5
	game.fuel[0] = 30.0
	game.loot[0] = 0.4
	game.place[0] = 1
	game.go_home(0)
	_near("what he puts by", game.hoard[0], 0.4 - 0.15 - 0.094)
	_near("nothing aboard", game.loot[0], 0.0)
	_near("a full crew", game.force[0], 1.0)
	_near("a full tank", game.fuel[0], 62.0)


func _deals() -> void:
	var game := Career.new(1)
	game.pay(0, 1, 0.1, true)
	_near("the governor pays", game.kept[1], -0.1)
	_near("the band has it", game.loot[0], 0.1)
	_near("word kept", game.word[4], 0.55)
	game.pay(0, 1, 0.1, false)
	_near("word broken", game.word[4], 0.0)
	for i in 3:
		game.pay(0, 1, 0.0, true)
	_near("three words kept mend little", game.word[4], 1.0 - 0.9 ** 3)
	game.travel(0, 1)
	game.settle(0, 1, 0.2)
	game.betray(0)
	_near("half the output", game.output[1], 0.5)
	_near("half of that carried off", game.loot[0], 0.45)
	_near("word broken again", game.word[4], 0.0)
	_is("he has no land", game.land[0] == Career.NOBODY and game.holder[1] == Career.NOBODY)


## One season ahead harm counts once. Danger 0.15 from him and from one other, both with full crews: his raids cost 0.15 * 2/3,
## the other's fall from 2/3 to 2/5 of 0.15. In all 0.14, a sixth of it each season.
func _choices() -> void:
	var game := Career.new(1)
	game.danger[0] = 0.15
	game.danger[1] = 0.15
	game.word[0] = 0.5
	for case: Array in [[0.0, 0.0, 0.14 / 6.0], [1.0, 0.0, 0.14 / 24.0], [0.0, 1.0, 0.14 / 6.0 * (1.0 - pow(0.95, 20.0)) / 0.05]]:
		var governor: PackedFloat64Array = [0.0, case[0], case[1], 1.0]
		_is("worth %.4f" % case[2], Bots.grants(governor, game, 0, 0, case[2] - 1e-6))
		_is("not more than %.4f" % case[2], not Bots.grants(governor, game, 0, 0, case[2] + 1e-6))
	_is("not above his limit", not Bots.grants([0.0, 0.0, 1.0, 0.2], game, 0, 0, 0.11))
	_is("pays what he fears to lose", Bots.pays([0.5, 0.0, 0.0, 0.0], game, 0, 0, 0.0999))
	_is("and no more", not Bots.pays([0.5, 0.0, 0.0, 0.0], game, 0, 0, 0.1001))
	_is("nobody pays a stranger", not Bots.pays([1.0, 0.0, 0.0, 0.0], game, 0, 2, 0.01))


## All money comes from output at a season's end and from loot, and goes to refits and expeditions.
func _histories() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	for i in SEEDS:
		var bands := range(1 + i % 4).map(func(_b: int) -> PackedFloat64Array: return Bots.random_style(Bots.BAND_DIALS, dice))
		var governors := range(Career.PLANETS).map(func(_g: int) -> PackedFloat64Array: return Bots.random_style(Bots.GOVERNOR_DIALS, dice))
		var game := Career.new(i, bands.size())
		var again := Bots.play(bands, governors, i)
		var made := 0.0
		for season in Career.SEASONS:
			Bots.play_season(game, bands, governors)
			made += _sum(game.output)
			for planet in Career.PLANETS:
				var held := game.holder[planet]
				_is("land and holder agree", held == Career.NOBODY or game.land[held] == planet)
				_is("output is a share", game.output[planet] >= 0.0 and game.output[planet] <= 1.0)
			for band in bands.size():
				_is("nobody runs dry", game.fuel[band] >= 0.0 and game.force[band] > 0.0 and game.force[band] <= 1.0)
		for deed in game.history:
			match deed[1]:
				"raid", "betrayal":
					made += 0.5 * deed[4]
				"home":
					made -= deed[5]
				"struck":
					made -= deed[4]
		_near("money is whole", _sum(game.kept) + _sum(game.hoard) + _sum(game.loot), made, 1e-7)
		for value in game.danger + game.word:
			_is("minds stay in bounds", value >= 0.0 and value <= 1.0)
		_is("the same seed plays the same", game.history == again.history and game.kept == again.kept and game.hoard == again.hoard)


func _sum(values: PackedFloat64Array) -> float:
	return Array(values).reduce(func(sum: float, value: float) -> float: return sum + value, 0.0)
