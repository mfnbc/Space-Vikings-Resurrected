extends "res://tests/court_talk.gd"
## A person at a terminal lives a raider's life (scripts/core/life.gd): out from home to raid, land on a planet and a seat at
## its court, perhaps its rule. Reads a line at a time, so it can be driven by a pipe; "q" or the end of the input quits.
## All money is in hundredths of what a planet makes in a full season.
##
##   godot --headless --no-header --path . res://tests/life_play.tscn
##   printf '1\n1\nb\nr 18\nh\nq\n' | godot --headless --no-header --path . res://tests/life_play.tscn

const BandRules = preload("res://scripts/rules/band_rules.gd")
const Career = preload("res://scripts/core/career.gd")
const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")
const LandRules = preload("res://scripts/rules/land_rules.gd")
const Life = preload("res://scripts/core/life.gd")
const Measures = preload("res://tests/career_measures.gd")
const Voyages = preload("res://scripts/core/voyages.gd")

## The bands in the order they set out, over and over, with a number from the second time on.
const BANDS: Array[String] = ["Gorm", "Ivar", "Knut", "Egil", "Hrolf", "Toke", "Sigurd", "Ulf", "Asger", "Bjorn", "Halfdan", "Frode",
	"Ragnar", "Skuli", "Orvar", "Hemming", "Palnir", "Styrbjorn"]
const LETTERS := "abcdefgijklmnoprtuvwxyz"  ## of the planets; h, q and s are taken
const RICHEST := 10  ## told of at the end
const STEALTHY := 18  ## the most that brings no expedition
const LEARNT := {
	"money": "Money is in hundredths of what a full planet makes in a season.",
	"chart": "The chart is your ship's book: what the ships that came here had read, not
   what is so today, and how old the last entry is. A voyage is up to %d jumps of
   up to %.0f light-years, and burns 1 fuel a light-year. Abroad your loot
   first fills the tank, whether you go or stay. A planet is out of reach if you
   could not come home from it on that." % [Voyages.JUMPS, Voyages.LONGEST_JUMP],
	"crew": "Abroad 1/20 of your crew leaves each season. At home you pay for fuel,
   then for crew. Nobody lends: without the fuel to go out and come back your
   band breaks up.",
	"raid": "A raid lands in one place, where there is most to take, and takes no more
   than there is. Half of it is lost. Beaten, you lose a quarter of your crew.
   An expedition that catches you kills half. Either may then wipe out your
   band, with a chance of what it lacks of a full crew: your life is over.",
	"heal": "A planet regrows 1/20 of what it lacks each season.",
	"quiet": "A planet that loses over 18, to a raid or in tribute, sends to its sponsor.
   Two seasons later an expedition comes back to it, goes where that planet has
   last heard of you, and looks there once. It does not go to your home, nor
   sail if you are known to be there. For 18 or less nobody sends.",
	"tribute": "A planet pays up to what it fears to lose, so first it must fear you.",
	"share": "Land is a share of all it makes, for keeping others out. A raid that gets
   past you costs you a quarter of your crew, and may wipe you out as a lost raid
   does. Your money hires as many new men at the price at home.",
	"court": "Your crew is your force at court. Those the ruler pays grow, others
   shrink. The governor sends you away once you are not worth your share.
   To turn on the planet next season, sack it and raid again, type turn at any
   question.",
	"districts": "Each at court holds a district. Raiders land where there is most to take, and
   of like districts in the first.",
	"rule": "Raiders now deal with you. Tribute you pay comes off what you split.",
	"post": "One band guards a planet. If he gets the post, your land share ends.",
}
const TOLD := {"raid": "raid %d", "beaten": "beaten off", "paid": "tribute %d", "land": "given land", "turned": "turned", "betrayal": "sack %d",
	"dismissed": "sent away", "dead": "wiped out", "left": "left it", "rule": "rules it"}
const CHRONICLE := {
	"rule": "takes the rule of %s.",
	"fell": "loses the rule of %s.",
	"failed": "challenges the ruler of %s and is beaten.",
	"left": "walks out of the court of %s and takes to raiding again.",
}

var _band := Career.NOBODY  # his
var _places := Career.voyages.names
var _held := Career.NOBODY  # who ruled when this season's court met, if it did


func _ready() -> void:
	_say("A RAIDER'S LIFE: %d seasons at most. Home is friendly but crowded, you are bold.
You have a full crew, a full tank and no money. Home is Sol, and ships can sail
to planets of %d other stars. In season 1 nobody has raided them yet. Others set
out as you do, the more of them the more gain is heard of at home. q quits." % [Career.LIFE, Career.planets])
	var from_seed := _ask("Seed, a whole number", 0, 999999999, 1)
	live(from_seed, _ask("In which season do you set out, 1 to %d" % Career.SEASONS, 1, Career.SEASONS, 1) - 1)
	get_tree().quit()


## A whole life from season `starts` on, or up to where he quits, then the standing and his chronicle.
func live(from_seed: int, starts: int = 0) -> Life:
	_texts.merge(LEARNT)
	_names = ["Orm", "Rolf", "Sten", "Tove"]
	_purses = false
	var life := Life.new(from_seed, starts)
	var game := life.game
	var you := life.you
	_band = you
	while not _left and not life.over():
		_say("\nSEASON %d, your %d of %d. %s; crew %.0f%%, fuel %.0f, loot %.0f, money %.0f." % [game.season + 1, game.age(you) + 1, Career.LIFE,
			"At home" if game.place[you] == Career.HOME else "%s %s" % ["Ruling" if life.rules() else "On", _places[game.place[you]]],
			100.0 * game.force[you], game.fuel[you], 100.0 * game.loot[you], 100.0 * game.hoard[you]])
		_explain("money")
		var before := game.hoard[you]
		var since := game.history.size()
		_was_asked = false
		_held = Career.NOBODY
		_way_out = "turn" if life.court != null else ""
		life.play_season(self)
		for deed in game.history.slice(since):
			if deed[1] in ["betrayal", "left"] and deed[2] == life.you:
				_say("  Your band %s" % Measures.sentence(deed, Measures.TELLING.merged(CHRONICLE)))
				_warn(deed)
			if deed[2] == life.you and deed[1] == "overrun" and not game.alive(life.you):
				_say("  Your band %s" % Measures.sentence(deed, Measures.TELLING))
			if deed[1] == "dead" and deed[2] == life.you:
				_say("  Your band %s" % (Measures.STRANDED if deed[3] == Career.HOME else Measures.sentence(deed, Measures.TELLING)))
		if not game.alive(life.you):
			_say("  Your life as a raider is over.")
		elif _held != Career.NOBODY:
			_tell(_held)
			_say("  The season brought you %.0f." % (100.0 * (game.hoard[you] - before)))
			if life.rules() and _held != life.seat:
				_say("  You rule %s." % _places[life.planet])
				_explain("rule")
	_left = false
	_say("\nAFTER SEASON %d" % game.season)
	var lines := []
	for band in game.force.size():
		if not game.alive(band):
			var last: Array = game.deeds[band][-1]
			lines.append([last[4], called(band), "dead in season %d" % (last[0] + 1)])
			continue
		var state := "without land" if game.land[band] == Career.NOBODY else "with land on %s" % _places[game.land[band]]
		if band == life.you and life.court != null:
			state = "%s %s" % ["ruler of" if life.rules() else "at the court of", _places[life.planet]]
		lines.append([game.hoard[band] + game.loot[band], called(band), state])
	lines.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in lines.size():
		if i < RICHEST or lines[i][1] == called(you):
			_say("  %3d %-12s %5.0f money, %s" % [i + 1, lines[i][1], 100.0 * lines[i][0], lines[i][2]])
	_say("  %d bands have set out in all, and %d are living." % [lines.size(), game.out.size()])
	_say("\nYOUR BAND'S CHRONICLE")
	Measures.tell(game, life.you, Measures.TELLING.merged(CHRONICLE), _say)
	return life


## What a person calls a band.
func called(who: int) -> String:
	return "you" if who == _band else BANDS[who % BANDS.size()] + (" %d" % (who / BANDS.size() + 1) if who >= BANDS.size() else "")


## The planets he can go to, how far they are, and what his ship's book says of each, which is what is known where he is, and how
## old that is.
func chart(life: Life) -> String:
	var game := life.game
	var at := game.place[life.you]
	var lines := PackedStringArray([" planet, light-years, jumps makes guarded by   news age, last heard and season"])
	var near := life.reach()
	for planet in Career.planets:
		if planet not in near and planet != at:
			continue
		var known := game.newest(at, planet)
		var told := game.ledgers[planet].slice(0, game.books[at][planet]).filter(func(deed: Array) -> bool: return deed[1] in TOLD)
		var last := "nothing"
		if not told.is_empty():
			var deed: Array = told[-1]
			var what: String = TOLD[deed[1]]
			last = "%s %s, %d" % [called(deed[2]), what % roundi(100.0 * deed[4]) if what.contains("%d") else what, deed[0] + 1]
		var age: int = game.season - known[Career.SEASON]
		var way := "here" if planet == at else "%2.0f %d" % [Career.voyages.ly[at][planet], Career.voyages.jumps[at][planet]]
		lines.append(" %s %-16s %-4s  ~%-3d %-12s %3d  %s" % [LETTERS[planet], _places[planet], way, snappedi(100.0 * known[Career.MAKES], 10),
			"-" if known[Career.GUARD_NAME] == Career.NOBODY else called(known[Career.GUARD_NAME]), age, last])
	var far := Career.planets - near.size() - int(at != Career.HOME)
	if far > 0:
		lines.append("  Out of reach: %d more planets." % far)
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
	var deeds := life.game.history.filter(func(deed: Array) -> bool: return deed[2] == life.you)
	if deeds.any(func(deed: Array) -> bool: return deed[0] == now and deed[1] == "struck"):
		_say("  An expedition found you: half the crew dead, the loot taken back.")
	elif life.game.hunts.get(now, []).any(func(hunt: Array) -> bool: return hunt[0] == life.you and hunt[3]):
		_say("  An expedition found you, and you got away unhurt.")


func _warn(deed: Array) -> void:
	if Life.provokes(deed[4]):
		_say("  Over %d: %s sends for an expedition. It is back there as season %d begins, and goes where that planet has last heard of you." % [
			STEALTHY, _places[deed[3]], deed[0] + 1 + Career.EXPEDITION_LAG])
		_say("  If you are there, it catches you %.0f times in 100." % (
			100.0 * GovernanceRules.WIN))


## His season while he roams.
func turn(life: Life) -> void:
	var game := life.game
	_going = false
	if game.history.any(func(deed: Array) -> bool: return deed[0] == game.season and deed[1] == "dismissed" and deed[2] == life.you):
		_say("  The governor of %s no longer needs you. Your land and your seat are gone." % _places[game.place[life.you]])
	_expedition(life, game.season)
	_say(chart(life))
	_explain("chart")
	var here := game.place[life.you]
	var home := here == Career.HOME
	if not home:
		_explain("crew")
		_say("  A full tank costs %.0f more. On your loot you leave with fuel %.0f." % [
			100.0 * (Career.TANK - game.fuel[life.you]) * Life.NewsRules.ENERGY_PRICE, Life.Bots.filled(game, life.you)])
	var near := "".join(Array(life.reach()).map(func(planet: int) -> String: return LETTERS[planet]))
	var to: String = _choice("Go where? %s%ss stay" % ["a planet, " if near else "no fuel to go on; ", "" if home else "h home, "],
		near + ("s" if home else "hs"), "s")[0]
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
	if life.game.place[life.you] != Career.HOME:
		_say("  On the way home you stop at %s." % _places[life.game.place[life.you]])
		return
	var deed: Array = life.game.history[since]
	_say("  Home: %.0f loot put by, less %.0f for crew and fuel." % [100.0 * deed[4], 100.0 * deed[5]])


## What a planet or its ruler thinks of a band, as exactly as its governor knows it.
func _mind(life: Life, planet: int, band: int) -> String:
	var held := life.game.opinion(planet, band)
	return "a raid by %s to cost %.0f, and trusts %s word %.0f%%" % [called(band),
		100.0 * held[0], "your" if band == life.you else "his", 100.0 * held[1]]


## What is so at the planet he has come to, and what he does there.
func _arrive(life: Life) -> void:
	var game := life.game
	var here := game.place[life.you]
	var guard := game.holder[here]
	var makes := roundi(100.0 * game.output[here])
	_say("  %s makes %d now, %.0f at most in one place. %s Your chance in a raid: %.0f%%." % [_places[here].to_upper(), makes,
		100.0 * LandRules.haul(game.districts[here], 1.0), "No band guards it." if guard == Career.NOBODY
		else "%s guards it, crew %.0f%%." % [called(guard), 100.0 * game.force[guard]], 100.0 * life.odds()])
	_say("  Its governor expects %s." % _mind(life, here, life.you))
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
			_say("  %s %s" % [called(deed[2]), Measures.sentence(deed, Measures.TELLING)])
		_warn(deeds[0])
	elif life.game.alive(life.you):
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
	life.game.pay(life.you, life.game.place[life.you], amount)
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
  A court of four splits the rest: one of them rules, and you have a seat." % [_places[life.planet], 100.0 * part])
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
		if deed[3] == life.planet and deed[2] != life.you:
			_say("  %s %s" % [called(deed[2]), Measures.sentence(deed, Measures.TELLING)])
			if deed[1] == "beaten" and game.holder[life.planet] == life.you:
				_say("  Your crew stood with the guard.")
		elif deed[3] == life.planet and deed[1] == "overrun":
			_say("  Your crew stood with the guard and lost a quarter of its men.")
		elif deed[3] == life.planet and deed[1] == "hired":
			_say("  You take on new crew for %.0f." % (100.0 * deed[4]))
	var guard := game.holder[life.planet]
	_say("  %s made %.0f%s. The court has %.0f to split." % [_places[life.planet], 100.0 * game.output[life.planet], "" if guard == Career.NOBODY
		else ", and %.0f went to %s for guarding it" % [100.0 * game.share[life.planet] * game.output[life.planet], called(guard)], 100.0 * pot])
	_say(land(life))
	_explain("districts")
	_explain("court")


## His planet by district, the first the most open to raiders: who holds it, what it makes, what it has ever lost and to whom last.
func land(life: Life) -> String:
	var districts := life.districts(life.game.season - 1)
	var lines := PackedStringArray(["  district of  makes  lost in all  last raid"])
	for of in Court.SEATS:
		var raid := districts.last[of]
		lines.append("  %-11s %6.0f %12.0f  %s" % [_name(of), 100.0 * districts.makes[of], 100.0 * districts.lost[of],
			"none" if raid.is_empty() else "%s took %.0f in season %d" % [called(raid[1]), 100.0 * raid[2], raid[0] + 1]])
	return "\n".join(lines)


func leaves() -> bool:
	return _going and not _left


## A band wants tribute of him as ruler.
func pays_off(life: Life, band: int, ask: float) -> bool:
	var game := life.game
	var odds := Career.chance(game.force[band], game.help(life.planet))
	_say("  %s is here and demands %.0f to go away. Your people expect %s." % [called(band), 100.0 * ask, _mind(life, life.planet, band)])
	return _ask("  He would win a raid %.0f%%. Pay? 1 yes, 0 no" % (100.0 * odds), 0, 1, 0) == 1


## A band wants the post, or has it and may be sent away.
func gives_land(life: Life, band: int, part: float) -> bool:
	var game := life.game
	var has := game.holder[life.planet] == band
	_say("  %s, crew %.0f%%, %s the planet for %.0f%% of all it makes. Your people expect %s." % [called(band),
		100.0 * game.force[band], "guards" if has else "is here and would guard", 100.0 * part, _mind(life, life.planet, band)])
	_explain("post")
	return _ask("  %s the post? 1 yes, 0 no" % ("Leave him" if has else "Give him"), 0, 1, int(has)) == 1
