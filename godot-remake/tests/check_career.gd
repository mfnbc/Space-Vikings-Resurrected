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
	_deaths()
	_protectors()
	_hearsay()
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
	game.force[2] = HOPELESS
	game.settle(1, 3, 0.1)
	game.travel(2, 3)
	_is("another is beaten", not game.raid(2, 3, 0.3))
	_near("nothing is lost", game.output[3], 1.0)
	_near("the protector has kept his word", game.word[3 * 4 + 1], 0.55)
	game.force[0] = 1.0
	game.end()
	_near("crew leaves abroad", game.force[0], 0.95)
	_near("not from land", game.force[1], 1.0)
	_near("nor at home", game.force[3], 1.0)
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
	var ended := 0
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
		if game.history.any(func(deed: Array) -> bool: return deed[1] == "struck"):
			caught += 1
			_is("not at home", i % 3 != 0)
			_near("without loot", game.loot[0], 0.0)
			if game.alive(0):
				_near("half the crew", game.force[0], 0.5)
			else:
				ended += 1
	_near("caught as often as the chance says", caught / 2000.0, 0.6 * exp(-0.606), 0.04)
	_near("and half of them die", float(ended) / caught, 0.5, 0.06)


## Home from abroad with half a crew and 30 light-years of fuel: 0.15 for crew and 47 * 0.002 for fuel. With 0.1 the tank is
## filled first and 0.006 is left for a fiftieth of a crew. With 0.02 the tank gets 10, 25 in all, too little for 15 out and back.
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
	for case: Array in [[30.0, 0.1, 0.52, 62.0, true], [30.0, 0.02, 1.0, 62.0, false], [45.0, 0.0, 0.5, 30.0, true], [44.0, 0.0, 1.0, 62.0, false]]:
		game = Career.new(1)
		game.force[0] = 0.5
		game.fuel[0] = case[0]
		game.loot[0] = case[1]
		game.place[0] = 1
		game.go_home(0)
		_near("he owes nobody", game.hoard[0], 0.0)
		_near("the crew he can pay", game.force[0], case[2])
		_near("the fuel he can pay", game.fuel[0], case[3])
		_is("he can go out again or ends", game.alive(0) == case[4])


## A full crew beaten keeps three quarters and dies one time in four. Band 1 dies on its land on planet 3 in season 0 with 0.7 put
## by and 0.2 aboard: a stranger has its seat in season 3, and knows what home does: planet 4 made 0.4, 0.43 after a season.
func _deaths() -> void:
	var dead := 0
	for i in 4000:
		var game := Career.new(i)
		if game.raid(0, 0, 0.1):
			continue
		dead += int(not game.alive(0))
		if game.alive(0):
			_near("three quarters live", game.force[0], 0.75)
	_near("a beaten full crew dies", dead / 4000.0, 0.25 / 3.0, 0.015)
	var game := Career.new(1)
	game.travel(1, 3)
	game.settle(1, 3, 0.1)
	game.pay(1, 3, 0.2, true)
	game.hoard[1] = 0.7
	game.history.append([0, "raid", 0, 4, 0.6])
	game.output[4] = 0.4
	game.force[1] = HOPELESS
	game._lose(1, Career.STRUCK)
	_is("where he ended and with what", game.history[-1] == [0, "dead", 1, 3, 0.7, 0.2])
	_is("his land is empty", game.holder[3] == Career.NOBODY and game.land[1] == Career.NOBODY)
	_near("he takes nothing out of the game", game.hoard[1] + game.loot[1], 0.0)
	_near("his life was worth what he put by", game.score(1), 0.7)
	var styles := range(4).map(func(_i: int) -> PackedFloat64Array: return PackedFloat64Array([0.1, 1.0, 1.0, 1.0, 0.0, 0.0]))
	for season in 3:
		_is("nobody in his seat in season %d" % season, not game.alive(1))
		var before := game.history.size()
		Bots.act(game, 1, styles, [])
		_is("and nobody acts", game.history.size() == before)
		_is("he is still feared", game.danger[3 * 4 + 1] >= 0.0 and game.word[3 * 4 + 1] > 0.5)
		game.begin()
		game.end()
	game.begin()
	_is("then a stranger", game.alive(1) and game.history[-1] == [3, "new", 1, Career.HOME, 0.0])
	for planet in Career.PLANETS:
		_near("without a name", game.danger[planet * 4 + 1], 0.0)
		_near("good or bad", game.word[planet * 4 + 1], 0.5)
	_near("with a full crew", game.force[1], 1.0)
	_near("a full tank", game.fuel[1], 62.0)
	_near("who knows what home heard", game.heard[1 * 6 + 4].output, 0.43)
	_near("the seat's first life counts", game.score(1), 0.7)


## A sure raider gets past the protector of planet 3, a full crew: he keeps three quarters, or dies one time in four and his land is
## empty. What he lacks costs 0.075. With 0.1 put by he pays it all. With nothing he has his tenth of the 0.8 left, 0.08, which is
## enough too; with a share of 0.05 he has 0.04, for 0.04 / 0.3 of a crew, and the rest a season later.
func _protectors() -> void:
	var dead := 0
	for i in 4000:
		var game := Career.new(i)
		game.travel(1, 3)
		game.settle(1, 3, 0.05 if i % 2 == 0 else 0.1)
		game.hoard[1] = 0.0 if i % 2 == 0 else 0.1
		game.force[0] = SURE
		game.travel(0, 3)
		_is("he gets past", game.raid(0, 3, 0.2))
		_near("the raider loses nothing", game.force[0], SURE)
		_near("and has his loot", game.loot[0], 0.1)
		_is("the protector is overrun", game.history.any(func(deed: Array) -> bool: return deed == [0, "overrun", 1, 3, 0.0]))
		_near("his word is as it was", game.word[3 * 4 + 1], 0.5)
		if not game.alive(1):
			dead += 1
			_is("he falls where he stood", game.history[-1] == [0, "dead", 1, 3, 0.0 if i % 2 == 0 else 0.1, 0.0])
			_is("and his land is empty", game.holder[3] == Career.NOBODY and game.land[1] == Career.NOBODY)
			game.end()
			_near("so the governor has it all", game.kept[3], 0.8)
			continue
		_near("three quarters of him are left", game.force[1], 0.75)
		_is("on his land", game.holder[3] == 1)
		game.end()
		if i % 2 == 1:
			_near("a full crew again", game.force[1], 1.0)
			_near("for his own money", game.hoard[1], 0.1 + 0.08 - 0.075)
			_is("and it is told", game.history[-1].slice(0, 4) == [0, "hired", 1, 3])
			_near("with its price", game.history[-1][4], 0.075)
			continue
		_near("as many as he can pay", game.force[1], 0.75 + 0.04 / 0.3)
		_near("and he is left with nothing", game.hoard[1], 0.0)
		var told := game.reports[3].size()
		game.end()
		_near("the rest a season later", game.force[1], 1.0)
		_is("which no traveller tells", game.reports[3].size() == told)
	for i in 8:
		var game := Career.new(i)
		game.travel(1, 3)
		game.lost[1] = 0.7
		game.force[1] = 0.8
		game.settle(1, 3, 0.1)
		game.hoard[1] = 1.0
		game.end()
		_near("whom he lacked when he got land he hires", game.force[1], 1.0)
		_near("for the price of a fifth", game.history[-1][4], 0.06)
		game.force[0] = SURE
		game.raid(0, 3, 0.2)
		if game.alive(1):
			game.end()
			_near("and whom a raid cost him", game.force[1], 1.0)
			_near("for the price of a quarter", game.history[-1][4], 0.075)
	_near("a full crew overrun dies", dead / 4000.0, 0.25, 0.03)
	var game := Career.new(1)
	game.force[0] = SURE
	game.travel(0, 3)
	game.raid(0, 3, 0.2)
	_is("without a protector nobody is overrun", game.history.size() == 1)
	game.travel(2, 4)
	game.force[2] = 0.5
	game.hoard[2] = 1.0
	game.end()
	_near("nobody abroad without land hires", game.force[2], 0.475)


## Planet 0 is raided in season 0: heard of on planet 1 a season later, across the ring and at home three later, the same in the
## first seat as in any. A raid by a full crew on what was heard to make 0.4 promises 2/3 of it, 2/5 beside a guard.
func _hearsay() -> void:
	for band: int in [0, 2]:
		for case: Array in [[1, 1], [3, 3], [Career.HOME, 3], [0, 0]]:
			var game := Career.new(1)
			game.place[band] = case[0]
			game.output[0] = 0.4
			game.history.append([0, "raid", 3, 0, 0.6])
			for season in 5:
				game.look(band)
				_near("band %d at %d in season %d" % [band, case[0], season], game.heard[band * 6].output, 0.4 if season >= case[1] else 1.0)
				game.end()
		var game := Career.new(1)
		game.output[2] = 0.4
		_near("a raid by rumour", game.hopes(band, 2), 2.0 / 3.0)
		game.travel(band, 2)
		_near("he sees where he is", game.hopes(band, 2), 0.4 * 2.0 / 3.0)
		game.settle(3, 2, 0.1)
		game.output[2] = 0.9
		game.travel(band, 3)
		_near("and remembers it", game.hopes(band, 2), 0.4 * 2.0 / 3.0)
		game.travel(band, 2)
		game.force[3] = 0.1
		_near("with a guard, whose crew he guesses", game.hopes(band, 2), 0.9 * 0.4)
		game = Career.new(1)
		game.output.fill(0.1)
		game.heard[band * 6 + 5] = {"season": 0, "output": 0.2, "holder": Career.NOBODY, "upto": 0}
		for planet in 5:
			game.heard[band * 6 + planet] = {"season": 0, "output": 0.1, "holder": Career.NOBODY, "upto": 0}
		game.output[5] = 0.0
		var drawn := range(200).map(func(_i: int) -> int: return Bots.target(game, band))
		_near("he goes by rumour whenever he thinks of it", drawn.count(5) / 200.0, 1.0 / 3.0, 0.12)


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


## All money comes from output at a season's end and from loot, and goes to refits, to new crew, to expeditions and with the dead.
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
				_is("nobody owes", game.hoard[band] >= 0.0 and game.loot[band] >= 0.0)
		for deed in game.history:
			match deed[1]:
				"raid", "betrayal":
					made += 0.5 * deed[4]
				"home":
					made -= deed[5]
				"struck", "hired":
					made -= deed[4]
				"dead":
					made -= deed[4] + deed[5]
		_near("money is whole", _sum(game.kept) + _sum(game.hoard) + _sum(game.loot), made, 1e-7)
		for value in game.danger + game.word:
			_is("minds stay in bounds", value >= 0.0 and value <= 1.0)
		_is("the same seed plays the same", game.history == again.history and game.kept == again.kept and game.hoard == again.hoard)


func _sum(values: PackedFloat64Array) -> float:
	return Array(values).reduce(func(sum: float, value: float) -> float: return sum + value, 0.0)
