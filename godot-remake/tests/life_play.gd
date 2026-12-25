extends "res://tests/talk.gd"
## A person at a terminal lives a raider's life (scripts/core/life.gd): out from home to raid, and to land of his own on a
## planet and the people he brings there. Reads a line at a time, so it can be driven by a pipe; "q" or the end of the input quits.
## All money is in hundredths of what the best land brings in a season.
##
##   godot --headless --no-header --path . res://tests/life_play.tscn
##   printf '1\n1\nb\nr 1\nh\nq\n' | godot --headless --no-header --path . res://tests/life_play.tscn

const Books = preload("res://scripts/core/books.gd")
const Career = preload("res://scripts/core/career.gd")
const Land = preload("res://scripts/core/land.gd")
const Life = preload("res://scripts/core/life.gd")
const Measures = preload("res://tests/career_measures.gd")
const Voyages = preload("res://scripts/core/voyages.gd")

## The bands in the order they set out, over and over, with a number from the second time on.
const BANDS: Array[String] = ["Gorm", "Ivar", "Knut", "Egil", "Hrolf", "Toke", "Sigurd", "Ulf", "Asger", "Bjorn", "Halfdan", "Frode",
	"Ragnar", "Skuli", "Orvar", "Hemming", "Palnir", "Styrbjorn"]
const LETTERS := "abcdefgijklmnoprtuvwxyz"  ## of the planets; h, q and s are taken
const RICHEST := 10  ## told of at the end
const SHOWN := 5  ## holdings, and as many empty places, he is told of where he is
const LEARNT := {
	"money": "Money is in hundredths of what the best land brings in a season.",
	"chart": "The chart is your ship's book: what you saw and were told, not what is so
   today. Of each planet it has the best holding, the best empty land, how many
   places it tells of and the seasons since the last news. A voyage is up to %d
   jumps of up to %.0f light-years, and burns 1 fuel a light-year. Abroad your
   loot first fills the tank. A planet is out of reach if you could not come
   home from it on that." % [Voyages.JUMPS, Voyages.LONGEST_JUMP],
	"crew": "A season in space takes %.1f%% of your crew's fitness. A season at home or
   on land of your own gives back %.0f%% of what is missing, but never all.
   At home you pay for fuel, then for new men. Nobody lends: without the fuel
   to go out and come back your band breaks up." % [100.0 * Career.WEAR, 100.0 * Career.MEND],
	"places": "You know the places you have seen and those told of here. There are always
   more: stay or come again to see others. Your book may be wrong by now.",
	"let in": "Instead of land of your own you can ask for a place on another's, if it has
   room. You keep a part of what your crew makes there and he has the rest.",
	"groups": "People whose own land is full look for a place. Let in, they work your land
   and you both have more of it.",
	"raid": "A raid carries off %.0f%% of what a holding makes in a season. A fit crew
   slips through %.0f times in 100. If it does not, you lose a quarter of your
   crew or more and may be wiped out, the more surely the fewer and the less
   fit you are." % [100.0 * Career.TAKE, 100.0 * Career.SLIP],
	"pays": "It pays you each time you come, until it finds something cheaper.",
	"holding": "What land yields follows from the people on it, up to what it can feed. You
   come with your crew, %.0f%% of what the best land feeds. Raids cost you %.0f%% of a
   season." % [100.0 * Career.CREW, 100.0 * Career.HARM],
	"bring": "People come for money: %.0f for each 10 more that your land yields a
   season, their keep until the harvest in it. By themselves they grow by %.1f%%
   a season at most." % [10.0 * Career.PEOPLE_PRICE, 100.0 * Career.GROWTH],
}
var _band := Career.NOBODY  # his
var _places := Career.voyages.names
var _spent := 0.0  # on people this season
var _crew := 1.0  # before his raid
var _told := 0  # deeds told of so far
var _standing := {}  # his answer to groups from now on, by whether they are his own people


func _ready() -> void:
	_say("A RAIDER'S LIFE: %d seasons at most. Home is friendly but crowded, you are bold.
You have a full crew, a full tank and no money. Home is Sol, and ships can sail
to planets of %d other stars. In season 1 nobody has raided them yet. Others set
out as you do, the more of them the more loot is brought home. q quits." % [Career.LIFE, Career.planets])
	var from_seed := _ask("Seed, a whole number", 0, 999999999, 1)
	live(from_seed, _ask("In which season do you set out, 1 to %d" % Career.SEASONS, 1, Career.SEASONS, 1) - 1)
	get_tree().quit()


## A whole life from season `starts` on, or up to where he quits, then the standing and his chronicle.
func live(from_seed: int, starts: int = 0) -> Life:
	_texts.merge(LEARNT)
	var life := Life.new(from_seed, starts)
	var game := life.game
	var you := life.you
	_band = you
	while not _left and not life.over():
		_say("\nSEASON %d, your %d of %d. %s; crew %.0f%%, fit %.0f%%, fuel %.0f, loot %.0f, money %.0f." % [game.season + 1, game.age(you) + 1, Career.LIFE,
			"At home" if game.place[you] == Career.HOME else "On %s" % _places[game.place[you]],
			100.0 * game.force[you], 100.0 * game.fit[you], game.fuel[you], 100.0 * game.loot[you], 100.0 * game.hoard[you]])
		_explain("money")
		var before := game.hoard[you] + game.loot[you]
		_spent = 0.0
		var since := game.history.size()
		life.play_season(self)
		for deed in game.history.slice(since):
			if deed[2] == life.you and deed[1] in ["left", "went", "dead"]:
				_say("  Your band %s" % (Measures.STRANDED if deed[1] == "dead" and deed[3] == Career.HOME else Measures.sentence(deed, Measures.TELLING)))
		if not game.alive(life.you):
			_say("  Your life as a raider is over.")
		elif not game.roams(you):
			_say("  The season brought you %.0f." % (100.0 * (game.hoard[you] + game.loot[you] - before + _spent)))
	_left = false
	_say("\nAFTER SEASON %d" % game.season)
	var lines := []
	for band in game.force.size():
		if not game.alive(band):
			var last: Array = game.deeds[band][-1]
			lines.append([last[4], called(band), "dead in season %d" % (last[0] + 1)])
			continue
		var state := "without land" if game.roams(band) else "%s on %s" % ["a guest" if game.land[band] == Career.NOBODY else "with land", _places[game.place[band]]]
		lines.append([game.hoard[band] + game.loot[band], called(band), state])
	lines.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in lines.size():
		if i < RICHEST or lines[i][1] == called(you):
			_say("  %3d %-12s %5.0f money, %s" % [i + 1, lines[i][1], 100.0 * lines[i][0], lines[i][2]])
	_say("  %d bands have set out in all, and %d are living." % [lines.size(), game.out.size()])
	_say("\nYOUR BAND'S CHRONICLE")
	Measures.tell(game, life.you, Measures.TELLING, _say)
	return life


## What a person calls a band.
func called(who: int) -> String:
	return "you" if who == _band else BANDS[who % BANDS.size()] + (" %d" % (who / BANDS.size() + 1) if who >= BANDS.size() else "")


## The planets he can go to, how far they are, and what his ship's book says of each, and how old that is.
func chart(life: Life) -> String:
	var game := life.game
	var at := game.place[life.you]
	var lines := PackedStringArray([" planet, light-years, jumps richest empty places  news age"])
	var near := life.reach()
	for planet in Career.planets:
		if planet not in near and planet != at:
			continue
		var told := game.told(game.band_books[life.you], planet, Career.NOBODY, [])
		var news := 0
		for word: Array in game.band_books[life.you][planet].values():
			news = maxi(news, word[Books.WHEN])
		var way := "here" if planet == at else "%2.0f %d" % [Career.voyages.ly[at][planet], Career.voyages.jumps[at][planet]]
		lines.append(" %s %-16s %-5s %7s %5s %6d %9s" % [LETTERS[planet], _places[planet], way, _worth_of(Land.most(told, false)),
			_worth_of(Land.most(told, true)), told.size(), "-" if told.is_empty() else str(game.season - news / Books.DAY)])
	var far := Career.planets - near.size() - int(at != Career.HOME)
	if far > 0:
		lines.append("  Out of reach: %d more planets." % far)
	return "\n".join(lines)


func _worth_of(living: float) -> String:
	return "-" if living <= 0.0 else str(roundi(100.0 * living))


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


## His season while he roams.
func turn(life: Life) -> void:
	var game := life.game
	_say(chart(life))
	_explain("chart")
	var here := game.place[life.you]
	var home := here == Career.HOME
	if not home:
		_explain("crew")
		_say("  A full tank costs %.0f more. On your loot you leave with fuel %.0f." % [
			100.0 * (Career.TANK - game.fuel[life.you]) * Career.NewsRules.ENERGY_PRICE, Life.Bots.filled(game, life.you)])
	var near := "".join(Array(life.reach()).map(func(planet: int) -> String: return LETTERS[planet]))
	var to: String = _choice("Go where? %s%ss stay" % ["a planet, " if near else "no fuel to go on; ", "" if home else "h home, "],
		near + ("s" if home else "hs"), "s")[0]
	if _left:
		return
	if to == "h":
		_go_home(life)
	elif to != "s" or not home:
		life.visit(here if to == "s" else LETTERS.find(to))
		_arrive(life)


func _go_home(life: Life) -> void:
	var since := life.game.history.size()
	life.go_home()
	if life.game.place[life.you] != Career.HOME:
		_say("  On the way home you stop at %s." % _places[life.game.place[life.you]])
		return
	var deed: Array = life.game.history[since]
	_say("  Home: %.0f loot put by, less %.0f for crew and fuel." % [100.0 * deed[4], 100.0 * deed[5]])


## The places he knows where he is, the best first and no more than fit a screen, and what he does there.
func _arrive(life: Life) -> void:
	var sites := _sites(life)
	_say("  %s. Your chance to slip in and out: %.0f%%." % [_places[life.game.place[life.you]].to_upper(), 100.0 * life.game.slip(life.you)])
	_say(places(life, sites))
	_explain("places")
	_explain("raid")
	_explain("holding")
	_act(life, sites)
	_bring(life)


func _act(life: Life, sites: Array) -> void:
	var landed := life.game.land[life.you] != Career.NOBODY
	var lodged := life.game.lodging[life.you] != Career.NOBODY
	var letters := "lxn" if lodged else "rlxn" if landed else "rlan"
	if landed and not _standing.is_empty():
		letters = "g" + letters
	while not _left:
		var said := _choice("  %sl live there%s, each with the number of a place, as l 1;%s%s n nothing" % ["" if lodged else "r raid, ",
			"" if landed or lodged else ", a ask to be let in", " x leave;" if landed or lodged else "",
			" g ask me about groups again;" if letters[0] == "g" else ""], letters, "n", "rla")
		if said[0] in ["n", ""]:
			return
		if said[0] == "x":
			return life.leave()
		if said[0] == "g":
			_standing.clear()
			_say("  You will be asked about every group.")
			continue
		var site: Array = sites[said[1] - 1] if said[1] in range(1, sites.size() + 1) else []
		if site.is_empty() or (site[Land.HOLDER] == Land.EMPTY) != (said[0] == "l"):
			_say("  You can raid or ask where somebody lives, and live where nobody does.")
		elif said[0] == "r":
			return _raid(life, site)
		elif _moves_in(life, site) if said[0] == "a" else _settles(life, site):
			return
		else:
			sites = _sites(life)
			_say(places(life, sites))


func _settles(life: Life, site: Array) -> bool:
	if not life.settle(site):
		_say("  Somebody lives there by now.")
		return false
	_say("  You have land on %s. It yields %s." % [_places[site[Land.PLANET]], _yield_of(life.holding())])
	return true


## He asks to be let in.
func _moves_in(life: Life, site: Array) -> bool:
	_explain("let in")
	var offered := life.offer(site)
	if offered[0] <= 0.0:
		_say("  They have no room, or you would not both gain by it.")
		return false
	if _ask("  They would let you keep %d in 100 of what your crew makes, about %d a season. Move in? 1 yes, 0 no" % [
			roundi(100.0 * offered[0]), roundi(100.0 * offered[1])], 0, 1, 0) == 0:
		return false
	if life.lodge(site, offered[0]):
		_say("  You live there now.")
		return true
	_say("  They will not have you.")
	return false


## A group asks to live on his land, or his guests want more to stay. He may answer for good.
func lets(life: Life, asked: Dictionary) -> bool:
	var own: bool = asked.origin != Career.NOBODY and Life.Settlers.related(life.game, asked.origin, life.game.land[life.you])
	if own in _standing:
		return _standing[own]
	_explain("groups")
	var who := "%d %s" % [roundi(asked.size * Land.FEEDS), "of your own people" if own else "strangers"]
	var said := _ask("  %s of what they make, the rest is yours: %d this season.\n  1 yes, 0 no; for all %s from now on: 2 always, 3 never" % [
		("Your guests, %s, will go unless they keep %d in 100" if asked.stay else "%s ask to live on your land. They would keep %d in 100") % [
		who, roundi(100.0 * asked.share)], roundi(100.0 * asked.size * (1.0 - asked.share)), "your own people" if own else "strangers"], 0, 3, 1)
	if said > 1:
		_standing[own] = said == 2
	return said in [1, 2]


## What he spends on people for his land, if he has any and there is room.
func _bring(life: Life) -> void:
	var game := life.game
	if game.land[life.you] == Career.NOBODY or game.hoard[life.you] < 0.005 or life.holding()[Land.PEOPLE] > 0.999:
		return
	_explain("bring")
	var money := game.hoard[life.you]
	var full := ceili(100.0 * game.price * (life.holding()[Land.LIVING] - Land.yields(life.holding())))
	life.bring(_ask("  Spend how much of your %d on people? %d fill your land" % [roundi(100.0 * money), full], 0, 99999, 0) / 100.0)
	_spent = money - game.hoard[life.you]
	if _spent > 0.0:
		_say("  Your land now yields %s." % _yield_of(life.holding()))


func _yield_of(site: Array) -> String:
	return "%d a season, %d at most" % [roundi(100.0 * Land.yields(site)), roundi(100.0 * site[Land.LIVING])]


## The holdings by what they yield now, then the empty places by what they could.
func _sites(life: Life) -> Array:
	var sites := life.game.known(life.you)
	var held := sites.filter(func(site: Array) -> bool: return site[Land.HOLDER] != Land.EMPTY)
	var empty := sites.filter(func(site: Array) -> bool: return site[Land.HOLDER] == Land.EMPTY)
	held.sort_custom(func(a: Array, b: Array) -> bool: return Land.yields(a) > Land.yields(b))
	empty.sort_custom(func(a: Array, b: Array) -> bool: return a[Land.LIVING] > b[Land.LIVING])
	return held.slice(0, SHOWN) + empty.slice(0, SHOWN)


## A line for each of `sites`: what it is worth and who lives there.
func places(life: Life, sites: Array) -> String:
	var lines := PackedStringArray(["  place  yields  at most  who lives there"])
	for i in sites.size():
		var holder: int = sites[i][Land.HOLDER]
		lines.append("  %5d %7d %8d  %s%s" % [i + 1, roundi(100.0 * Land.yields(sites[i])), roundi(100.0 * sites[i][Land.LIVING]),
			"nobody" if holder == Land.EMPTY
			else "settlers" if holder == Land.FOLK else called(holder), ", pays you" if life.game.payers[life.you].has(sites[i][Land.NUMBER]) else ""])
	return "\n".join(lines)


func _raid(life: Life, site: Array) -> void:
	_crew = life.game.force[life.you]
	_told = life.game.history.size()
	life.raid(site)
	_tell_raid(life)
	if life.game.real(site)[Land.HOLDER] == Land.EMPTY:
		_say("  Nobody lives there any more.")
	if life.game.alive(life.you) and life.game.payers[life.you].has(site[Land.NUMBER]):
		_say("  They will pay you to leave them alone.")
		_explain("pays")


## What has come of his raid since it was last told.
func _tell_raid(life: Life) -> void:
	var game := life.game
	for deed: Array in game.history.slice(_told):
		if deed[2] != life.you:
			continue
		if deed[1] in ["raid", "paid"]:
			_say("  You %s %d." % ["slip through and carry off" if deed[1] == "raid" else "are paid", roundi(100.0 * deed[4])])
		elif deed[1] == "beaten" and game.alive(life.you):
			_say("  You are caught and lose %d of 100 of your crew." % roundi(100.0 * (1.0 - game.force[life.you] / _crew)))
		elif deed[1] == "beaten":
			_say("  You are caught, and nobody gets away.")
		elif deed[1] == "struck":
			_say("  They raid you in turn: your land brings in %d less this season." % roundi(100.0 * deed[4]))
	_told = game.history.size()


## Those he raided offer him land.
func takes(life: Life, site: Array) -> bool:
	_tell_raid(life)
	var landed := life.game.land[life.you] != Career.NOBODY
	return _ask("  They offer you land that yields %s, before your crew.%s Live there? 1 yes, 0 no" % [_yield_of(site),
		" Yours yields %s." % _yield_of(life.holding()) if landed else ""], 0, 1, 0) == 1


## His season on his own land.
func at_home(life: Life) -> void:
	var game := life.game
	for deed: Array in game.history.filter(func(one: Array) -> bool: return one[0] == game.season and one[6] == game.land[life.you]):
		if deed[1] in ["sent", "forth"]:
			_say("  Your land is full. %d of your people set out %s." % [roundi(game.company * Land.FEEDS),
				"to find a place" if deed[1] == "sent" else "in a ship, for %d of your money" % roundi(100.0 * Career.OUTFIT)])
	var sites := _sites(life)
	_say("  Your land on %s yields %s." % [_places[life.game.place[life.you]], _yield_of(life.holding())])
	_say(places(life, sites))
	_act(life, sites)
	if life.game.alive(life.you):
		_bring(life)


## His season on another's land.
func at_lodging(life: Life) -> void:
	var number := life.game.lodging[life.you]
	var site := life.game.places[number]
	var holder: int = site[Land.HOLDER]
	var mine: Dictionary = life.game.guests[number].filter(func(guest: Dictionary) -> bool: return guest.band == life.you)[0]
	_say("  You are a guest of %s on %s and keep %d in 100 of what your people make, about %d a season." % [
		"settlers" if holder == Land.FOLK else called(holder), _places[site[Land.PLANET]], roundi(100.0 * mine.share), roundi(100.0 * mine.share * mine.yield)])
	var sites := _sites(life)
	_say(places(life, sites))
	_act(life, sites)
	if life.game.alive(life.you):
		_bring(life)


## Band `band` has raided him: he does one of `choices`, each with its cost by what he may expect.
func answers(life: Life, site: Array, band: int, choices: Array) -> Array:
	var said := {"ignore": "bear it", "pay": "pay him each time", "strike": "raid him in turn", "find": "show him empty land that can yield %d",
		"share": "give him land that can yield %d of yours"}
	_say("  %s has raided you, %d times by now. What each answer would cost you\n  in %d seasons:" % [
		called(band), Life.Bots.visits(life.game, site, band), Life.Bots.HORIZON])
	for i in choices.size():
		var what: String = said[choices[i][1]]
		if what.contains("%d"):
			what = what % roundi(100.0 * (choices[i][2][Land.LIVING] if choices[i][1] == "find" else choices[i][2]))
		_say("  %d %-40s %5d" % [i + 1, what, roundi(100.0 * choices[i][0])])
	return choices[_ask("  Your answer", 1, choices.size(), 1) - 1]
