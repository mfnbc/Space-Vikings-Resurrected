extends "res://tests/court_talk.gd"
## A person at a terminal lives a raider's life (scripts/core/life.gd): out from home to raid, land on a planet and a seat at
## its court, perhaps its rule. Reads a line at a time, so it can be driven by a pipe; "q" or the end of the input quits.
## All money is in hundredths of what a planet makes in a full season.
##
##   godot --headless --no-header --path . res://tests/life_play.tscn
##   printf '1\nb\nr 18\nh\nq\n' | godot --headless --no-header --path . res://tests/life_play.tscn

const BandRules = preload("res://scripts/rules/band_rules.gd")
const Career = preload("res://scripts/core/career.gd")
const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")
const Life = preload("res://scripts/core/life.gd")
const Measures = preload("res://tests/career_measures.gd")

## The rival bands in the order they set out from each seat: the first three, then those who take the places of the dead.
const BANDS: Array[String] = ["Gorm", "Ivar", "Knut", "Egil", "Hrolf", "Toke", "Sigurd", "Ulf", "Asger", "Bjorn", "Halfdan", "Frode",
	"Ragnar", "Skuli", "Orvar", "Hemming", "Palnir", "Styrbjorn"]
const PLACES := Measures.PLACES
const LETTERS := "abcdef"
const STEALTHY := 18  ## the most that brings no expedition
const LEARNT := {
	"money": "Money is in hundredths of what a full planet makes in a season.",
	"chart": "The chart is what travellers told where you are, not what is so today.",
	"crew": "Abroad 1/20 of your crew leaves each season. At home you pay for fuel,
   then for crew. Nobody lends: without the fuel to go out and come back your
   band breaks up.",
	"raid": "Half of what a raid takes is lost. Beaten, you lose a quarter of your crew.
   An expedition kills half. Either may then wipe out your band, with a chance
   of what it lacks of a full crew, and your life is over.",
	"heal": "A planet regrows 1/20 of what it lacks each season.",
	"quiet": "Any raid or tribute over 18 brings an expedition. 18 or less does not.",
	"tribute": "A planet pays up to what it fears to lose, so first it must fear you.",
	"share": "Land is a share of all it makes, for keeping others out. A raid that gets
   past you costs you a quarter of your crew, and may wipe you out as a lost raid
   does. Your money hires as many new men at the price at home.",
	"court": "Your crew is your force at court. Those the ruler pays grow, others
   shrink. The governor sends you away once you are not worth your share.
   To turn on the planet next season, sack it and raid again, type turn at any
   question.",
	"rule": "Raiders now deal with you. Tribute you pay comes off what you split.",
	"post": "One band guards a planet. If he gets the post, your land share ends.",
}
const TOLD := {"raid": "raided for %d", "beaten": "beaten off", "paid": "took %d tribute", "land": "given land", "turned": "turned on it",
	"betrayal": "sacked it for %d", "dismissed": "sent away", "dead": "wiped out", "left": "left it", "rule": "took the rule"}
const CHRONICLE := {
	"rule": "takes the rule of %s.",
	"fell": "loses the rule of %s.",
	"failed": "challenges the ruler of %s and is beaten.",
	"left": "walks out of the court of %s and takes to raiding again.",
}

var _held := Career.NOBODY  # who ruled when this season's court met, if it did


func _ready() -> void:
	_say("A RAIDER'S LIFE: %d seasons. Home is friendly but crowded, and you are bold.
You have a full crew, a full tank and no money. Six far planets lie on a ring, a to f. Three rival bands set out alike. q quits." % Career.SEASONS)
	live(_ask("Seed, a whole number", 0, 999999999, 1))
	get_tree().quit()


## A whole life, or up to where his band ends or he quits, then the standing and his chronicle.
func live(from_seed: int) -> Life:
	_texts.merge(LEARNT)
	_names = ["Orm", "Rolf", "Sten", "Tove"]
	_purses = false
	var life := Life.new(from_seed)
	var game := life.game
	while not _left and game.season < Career.SEASONS and game.alive(Life.YOU):
		_say("\nSEASON %d of %d. %s; crew %.0f%%, fuel %.0f of %.0f, loot %.0f, money %.0f." % [game.season + 1, Career.SEASONS,
			"At home" if game.place[0] == Career.HOME else "%s %s" % ["Ruling" if life.rules() else "On", PLACES[game.place[0]]],
			100.0 * game.force[0], game.fuel[0], Career.TANK, 100.0 * game.loot[0], 100.0 * game.hoard[0]])
		_explain("money")
		var before := game.hoard[0]
		var since := game.history.size()
		_was_asked = false
		_held = Career.NOBODY
		_way_out = "turn" if life.court != null else ""
		life.play_season(self)
		for deed in game.history.slice(since):
			if deed[1] in ["betrayal", "left"] and deed[2] == Life.YOU:
				_say("  Your band %s" % Measures.sentence(deed, Measures.TELLING.merged(CHRONICLE)))
				_warn(deed)
			if deed[2] == Life.YOU and deed[1] == "overrun" and not game.alive(Life.YOU):
				_say("  Your band %s" % Measures.sentence(deed, Measures.TELLING))
			if deed[1] == "dead" and deed[2] == Life.YOU:
				_say("  Your band %s" % (Measures.STRANDED if deed[3] == Career.HOME else Measures.sentence(deed, Measures.TELLING)))
		if not game.alive(Life.YOU):
			_say("  Your life as a raider is over.")
		elif _held != Career.NOBODY:
			_tell(_held)
			_say("  The season brought you %.0f." % (100.0 * (game.hoard[0] - before)))
			if life.rules() and _held != life.seat:
				_say("  You rule %s." % PLACES[life.planet])
				_explain("rule")
	_left = false
	_say("\nAFTER SEASON %d" % game.season)
	var lines := []
	for deed in game.history:
		if deed[1] == "dead":
			lines.append([deed[4], called(game, deed[2], deed[0]), "dead in season %d" % (deed[0] + 1)])
	for band in range(game.bands).filter(game.alive):
		var state := "without land" if game.land[band] == Career.NOBODY else "with land on %s" % PLACES[game.land[band]]
		if band == Life.YOU and life.court != null:
			state = "%s %s" % ["ruler of" if life.rules() else "at the court of", PLACES[life.planet]]
		lines.append([game.hoard[band] + game.loot[band], called(game, band, game.season), state])
	lines.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for line: Array in lines:
		_say("  %-9s %5.0f money, %s" % [line[1], 100.0 * line[0], line[2]])
	_say("\nYOUR BAND'S CHRONICLE")
	Measures.tell(game, Life.YOU, Measures.TELLING.merged(CHRONICLE), _say)
	return life


## The name of the band that had a seat in a season.
static func called(game: Career, band: int, season: int) -> String:
	if band == Life.YOU:
		return "you"
	var before := game.history.filter(func(deed: Array) -> bool: return deed[1] == "new" and deed[2] == band and deed[0] <= season).size()
	return BANDS[(band - 1 + before * Life.RIVALS) % BANDS.size()]


## What he has heard of each planet, and how old it is.
func chart(life: Life) -> String:
	var game := life.game
	var lines := PackedStringArray(["  planet     makes  guarded by  last heard of there               news"])
	for planet in Career.PLANETS:
		var known := game.heard[Life.YOU * Career.PLANETS + planet]
		var deeds := game.history.slice(0, known.upto).filter(func(deed: Array) -> bool: return deed[3] == planet and deed[1] in Career.DEEDS)
		var last := "nothing"
		if not deeds.is_empty():
			var deed: Array = deeds[-1]
			var what: String = TOLD[deed[1]]
			last = "%s %s, season %d" % [called(game, deed[2], deed[0]), what % roundi(100.0 * deed[4]) if what.contains("%d") else what, deed[0] + 1]
		var age: int = game.season - known.season
		lines.append("  %s %-8s   ~%-3d  %-10s  %-32s  %s" % [LETTERS[planet], PLACES[planet], snappedi(100.0 * known.output, 10),
			"-" if known.holder == Career.NOBODY else called(game, known.holder, known.season), last, ["now", "1 season"][age] if age < 2 else "%d seasons" % age])
	return "\n".join(lines)


## Asks for one of `letters`, with a number after it, which those in `counted` need. Returns the letter and the number, or -1.
## Enter is `usual`: everywhere what leaves things as they are.
func _choice(question: String, letters: String, usual: String, counted: String = "") -> Array:
	while not _left:
		var said := _line("%s [Enter: %s]" % [question, usual])
		if _left:
			break
		said = usual if said.is_empty() else said
		var number := said.substr(1).strip_edges()
		if letters.contains(said[0]) and (not counted.contains(said[0]) if number.is_empty() else number.is_valid_int() and number.to_int() >= 0):
			return [said[0], number.to_int() if not number.is_empty() else -1]
		_say("One of %s, please%s." % [", ".join(letters.split("")), "; how much goes after %s" % ", ".join(counted.split("")) if counted else ""])
	return ["", -1]


func _expedition(life: Life, now: int) -> void:
	var deeds := life.game.history.filter(func(deed: Array) -> bool: return deed[2] == Life.YOU)
	if deeds.any(func(deed: Array) -> bool: return deed[0] == now and deed[1] == "struck"):
		_say("  The expedition came and caught you: half the crew dead, the loot taken back.")
	elif deeds.any(func(deed: Array) -> bool:
		return deed[0] == now - Career.EXPEDITION_LAG and deed[1] in ["raid", "paid", "betrayal"] and Life.provokes(deed[4])):
		_say("  The expedition came and did not find you.")


func _warn(deed: Array) -> void:
	if Life.provokes(deed[4]):
		_say("  Over %d: an expedition will look for you in season %d, and unless you are home then catches you %.0f times in 100." % [STEALTHY,
			deed[0] + 1 + Career.EXPEDITION_LAG, 100.0 * GovernanceRules.WIN * GovernanceRules.order_fits_chance(Career.SPONSOR_LY)])


## His season while he roams.
func turn(life: Life) -> void:
	var game := life.game
	_going = false
	if game.history.any(func(deed: Array) -> bool: return deed[0] == game.season and deed[1] == "dismissed" and deed[2] == Life.YOU):
		_say("  The governor of %s no longer needs you. Your land and your seat are gone." % PLACES[game.place[Life.YOU]])
	_expedition(life, game.season)
	_say(chart(life))
	_explain("chart")
	var here := game.place[Life.YOU]
	var home := here == Career.HOME
	if not home:
		_explain("crew")
	var to: String = _choice("Go where? %s%ss stay" % ["a to f, " if life.can_go() else "no fuel to go on; ", "" if home else "h home, "],
		(LETTERS if life.can_go() else "") + ("s" if home else "hs"), "s")[0]
	if _left:
		return
	if to == "h":
		_go_home(life)
	elif to != "s" or not home:
		life.go(here if to == "s" else LETTERS.find(to))
		_arrive(life)


func _go_home(life: Life) -> void:
	var since := life.game.history.size()
	life.go_home()
	var deed: Array = life.game.history[since]
	_say("  Home: %.0f loot put by, less %.0f for crew and fuel." % [100.0 * deed[4], 100.0 * deed[5]])


## What a planet or its ruler thinks of a band, as exactly as its governor knows it.
func _mind(life: Life, planet: int, band: int) -> String:
	var at := planet * life.game.bands + band
	return "a raid by %s to cost %.0f, and trusts %s word %.0f%%" % ["you" if band == Life.YOU else called(life.game, band, life.game.season),
		100.0 * life.game.danger[at], "your" if band == Life.YOU else "his", 100.0 * life.game.word[at]]


## What is so at the planet he has come to, and what he does there.
func _arrive(life: Life) -> void:
	var game := life.game
	var here := game.place[Life.YOU]
	var guard := game.holder[here]
	var makes := roundi(100.0 * game.output[here])
	_say("  %s makes %d now. %s Your chance in a raid: %.0f%%." % [PLACES[here].to_upper(), makes, "No band guards it." if guard == Career.NOBODY
		else "%s guards it, crew %.0f%%." % [called(game, guard, game.season), 100.0 * game.force[guard]], 100.0 * life.odds()])
	_say("  Its governor expects %s." % _mind(life, here, Life.YOU))
	if makes < 95:
		_explain("heal")
	_explain("raid")
	_explain("quiet")
	var letters := "rtn"
	if guard == Career.NOBODY:
		letters += "l"
		_explain("share")
	while not _left:
		var said := _choice("  r raid%s%s, each as r 30; n nothing" % [", t tribute" if letters.contains("t") else "",
			", l land" if letters.contains("l") else ""], letters, "n", "rtl")
		var amount: float = said[1] / 100.0
		match said[0]:
			"r":
				return _raid(life, amount)
			"t":
				letters = letters.replace("t", "")
				if _demand(life, amount):
					return
			"l":
				letters = letters.replace("l", "")
				if _ask_land(life, amount):
					return
			"n":
				return


func _raid(life: Life, amount: float) -> void:
	var since := life.game.history.size()
	if life.raid(amount):
		var deeds := life.game.history.slice(since)
		_say("  You win: it loses %.0f, and you carry off %.0f." % [100.0 * deeds[0][4], 100.0 * BandRules.LOOT_KEPT * deeds[0][4]])
		for deed: Array in deeds.slice(1):
			_say("  %s %s" % [called(life.game, deed[2], deed[0]), Measures.sentence(deed, Measures.TELLING)])
		_warn(deeds[0])
	elif life.game.alive(Life.YOU):
		_say("  You are beaten off and lose a quarter of your crew.")
	else:
		_say("  You are beaten off, and nobody gets away.")


## Whether the season is over with it.
func _demand(life: Life, amount: float) -> bool:
	if not life.demand(amount):
		_say("  He will not pay %.0f." % (100.0 * amount))
		_explain("tribute")
		return false
	var then := _choice("  He pays %.0f to see you go. g go, r raid him all the same (r 30)" % (100.0 * amount), "gr", "g")
	life.game.pay(Life.YOU, life.game.place[Life.YOU], amount, then[0] != "r")
	_warn(life.game.history[-1])
	if then[0] == "r":
		_raid(life, then[1] / 100.0 if then[1] >= 0 else amount)
	return true


func _ask_land(life: Life, part: float) -> bool:
	if not life.ask_land(part):
		_say("  He will not give you %.0f%%." % (100.0 * part))
		return false
	_split = [10, 10, 10, 10]
	_say("  You have land on %s: %.0f%% of all it makes while your crew is wanted there.
  A court of four splits the rest: one of them rules, and you have a seat." % [PLACES[life.planet], 100.0 * part])
	return true


## The season's raids on his planet and its money, before its court meets.
func at_court(life: Life, pot: float, since: int) -> void:
	var game := life.game
	_court = life.court
	_you = life.seat
	_held = _court.ruler
	_worth = 100.0 * pot
	_expedition(life, game.season - 1)
	for deed in game.history.slice(since):
		if deed[3] == life.planet and deed[2] != Life.YOU:
			_say("  %s %s" % [called(game, deed[2], deed[0]), Measures.sentence(deed, Measures.TELLING)])
			if deed[1] == "beaten" and game.holder[life.planet] == Life.YOU:
				_say("  Your crew stood with the guard.")
		elif deed[3] == life.planet and deed[1] == "overrun":
			_say("  Your crew stood with the guard and lost a quarter of its men.")
		elif deed[3] == life.planet and deed[1] == "hired":
			_say("  You take on new crew for %.0f." % (100.0 * deed[4]))
	var guard := game.holder[life.planet]
	_say("  %s made %.0f%s. The court has %.0f to split." % [PLACES[life.planet], 100.0 * game.output[life.planet], "" if guard == Career.NOBODY
		else ", and %.0f went to %s for guarding it" % [100.0 * game.share[life.planet] * game.output[life.planet], called(game, guard, game.season)], 100.0 * pot])
	_explain("court")


func leaves() -> bool:
	return _going and not _left


## A band wants tribute of him as ruler.
func pays_off(life: Life, band: int, ask: float) -> bool:
	var game := life.game
	var odds := Career.chance(game.force[band], game.help(life.planet))
	_say("  %s is here and demands %.0f to go away. Your people expect %s." % [called(game, band, game.season), 100.0 * ask, _mind(life, life.planet, band)])
	return _ask("  He would win a raid %.0f%%. Pay? 1 yes, 0 no" % (100.0 * odds), 0, 1, 0) == 1


## A band wants the post, or has it and may be sent away.
func gives_land(life: Life, band: int, part: float) -> bool:
	var game := life.game
	var has := game.holder[life.planet] == band
	_say("  %s, crew %.0f%%, %s the planet for %.0f%% of all it makes. Your people expect %s." % [called(game, band, game.season),
		100.0 * game.force[band], "guards" if has else "is here and would guard", 100.0 * part, _mind(life, life.planet, band)])
	_explain("post")
	return _ask("  %s the post? 1 yes, 0 no" % ("Leave him" if has else "Give him"), 0, 1, int(has)) == 1
