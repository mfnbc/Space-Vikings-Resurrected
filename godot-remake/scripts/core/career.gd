extends RefCounted
## The smallest game of a raider's career: bands out of a crowded home, Sol, and the planets of the real stars that voyages join
## to it (voyages.gd), too remote for help in time.
## A season: ordinary ships arrive, planets recover, each band makes one visit or goes home, planets bring in what is left.
## Money is in seasons of one planet's full output. Who chooses is in career_bots.gd. Held by tests/check_career.gd.
## A band sets out with a full crew, a full tank, no money and a new name. Nobody lends to it, and it can end. How many set out
## follows from what is known at home (_followers). One set of rules for all, persons too.
## Whoever loses a raid, attacker or protector, loses the same. A protector fills his crew as at home, with his
## own money, but for what a court wore away (life.gd).
## What is known: each place writes what happens there in its own ledger, a line a deed, and no line ever changes. What a place
## knows of the others changes only when a ship arrives, which brings all that was known where it came from. So a place
## knows an unbroken run of each ledger from its first line, and its book need only say how many lines. A ship knows what
## the place it is at knows, until it leaves and when it has arrived.

const BandRules = preload("res://scripts/rules/band_rules.gd")
const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")
const LandRules = preload("res://scripts/rules/land_rules.gd")
const NewsRules = preload("res://scripts/rules/news_rules.gd")
const Voyages = preload("res://scripts/core/voyages.gd")

const SEASONS := 200
const LIFE := 60  ## the seasons over which a band's life is judged, and a person's lasts
const MOST := 100  ## living bands, for the computer's sake only
const NOBODY := -1
const HOME := -1
const SPONSOR_LY := 30.0  ## from a planet to its sponsor, who sends expeditions
const TANK := 62.0  ## the light-years a ship has fuel for; every place sells it, at one price
## A full crew is a force of 1: its price, the parts that leave in a season abroad, die in a lost raid, die in an expedition.
const CREW_PRICE := 0.3
const OUTFIT := CREW_PRICE + TANK * NewsRules.ENERGY_PRICE  ## what a new band's crew and tank are worth
const DESERT := 0.05
const LOSS := 0.25
const STRUCK := 0.5
const GUARD := 0.5  ## a planet's own
const EXPEDITION_LAG := 2  ## seasons a planet's ship to its sponsor takes to come back with an expedition
const LEARN := 0.5  ## how far a loss moves a danger
const RISE := 0.1  ## how far a word kept lifts a word; a word broken is worth nothing at once
const FADE := 0.97  ## what is left of a danger a season later
## A line of a ledger. SPENT is the cost of the refit after "home", and what was lost with a band after "dead", whose AMOUNT is what
## it had put by, which its kin keep: neither comes back into the game. MAKES and GUARD_NAME are the planet's output and the
## name of its protector after the deed, LINE its number in the ledger. A protector is "overrun" when a raid gets past
## him, and the amount of "hired" is what he paid for new crew. A band is "gone" when it leaves home.
enum { SEASON, WHAT, WHO, PLACE, AMOUNT, SPENT, MAKES, GUARD_NAME, LINE }

## A raider's visit is one of these lines, or two if he is paid and raids as well. Whom a planet refuses raids it or does no harm.
const CALLS: Array[String] = ["raid", "beaten", "paid"]

static var voyages := Voyages.new()
static var planets := voyages.names.size() - 1  # how many; a planet's number is its place in voyages.gd

var dice := RandomNumberGenerator.new()
var season := 0
## The living bands in the order they set out. A band's number is its name, and no number is used twice.
var out: PackedInt32Array
## By band: crew, fuel, loot aboard, money safe, the planet it is at or HOME, the planet it holds land on, what it had after LIFE seasons.
var force: PackedFloat64Array
var fuel: PackedFloat64Array
var loot: PackedFloat64Array
var hoard: PackedFloat64Array
var place: PackedInt32Array
var land: PackedInt32Array
var worth: PackedFloat64Array
## The crew a protector may hire: what he lacked when he got land and lost to raids and expeditions since, less whom he hired.
var lost: PackedFloat64Array
## By place, HOME last: its ledger, which all know to begin with a full planet and no protector, and its book, how many lines
## of each ledger it knows.
var ledgers: Array[Array] = []
var books: Array[PackedInt32Array] = []
var calls := PackedInt32Array(Array(_row(planets + 1, 0.0)))  ## by place, how many lines of its ledger are CALLS
## The same lines by band, and all as they were written. The second is for tests and tellers, nobody in the game reads it.
var deeds: Array[Array] = []
var history: Array[Array] = []
## Expeditions by the season they come back to the planet that asked: [band, planet], and once they have come the line they
## went by and whether they met him. Those that have come are kept for tests and tellers.
var hunts := {}
## By planet: what each of its districts makes (land_rules.gd); their sum, the output, kept as it is read often; what its governor
## kept, his protector and that man's share of the output.
var districts: Array[PackedFloat64Array] = []
var output := _row(planets, 1.0)
var kept := _row(planets, 0.0)
var holder := PackedInt32Array(Array(_row(planets, NOBODY)))
var share := _row(planets, 0.0)

var fuel_money := 0.0  ## what all have paid for fuel abroad; no line tells of it

var _heard: PackedInt32Array  # home's book when people last set out
## What each place makes of the names in its book, by name: [danger, the season it is from, word], and to read on from there the
## season he was last paid in and how many of his lines are read, 0 if one between them was missing. Worked out from the lines
## known, and on when there are more; `_read` is the book it was worked out from.
var _minds: Array[Dictionary] = []
var _read: Array[PackedInt32Array] = []


func _init(from_seed: int, of_bands: int = 0) -> void:
	dice.seed = from_seed
	for planet in planets:
		districts.append(LandRules.whole())
	for at in planets + 1:
		ledgers.append([[0, "", NOBODY, at, 0.0, 0.0, 1.0, NOBODY, 0]])
		books.append(PackedInt32Array(Array(_row(planets + 1, 1.0))))
		_minds.append({})
		_read.append(books[at].duplicate())
	_heard = books[HOME].duplicate()
	for band in of_bands:
		set_out()


static func _row(count: int, value: float) -> PackedFloat64Array:
	var row := PackedFloat64Array()
	row.resize(count)
	row.fill(value)
	return row


## The chance of a raid by `crew` where `helper` stands beside the guard.
static func chance(crew: float, helper: float) -> float:
	return crew / (crew + GUARD + helper)


func help(planet: int) -> float:
	return force[holder[planet]] if holder[planet] != NOBODY else 0.0


## Writes a deed into the ledger of the place where it was done, as it left the place.
func write(what: String, who: int, at: int, amount: float = 0.0, spent: float = 0.0, date: int = season) -> void:
	var guard := holder[at] if at != HOME else NOBODY
	var line := [date, what, who, at, amount, spent, output[at] if at != HOME else 1.0, guard, ledgers[at].size()]
	ledgers[at].append(line)
	books[at][at] += 1
	calls[at] += int(what in CALLS)
	deeds[who].append(line)
	history.append(line)


## A ship that knew `book` arrives: the place takes the lines it lacks.
func _bring(book: PackedInt32Array, to: int) -> void:
	for at in book.size():
		books[to][at] = maxi(books[to][at], book[at])


## Between places one voyage apart people visit when both can afford it, home always, and the less the more jumps it takes. All
## these ships set out at the end of the last season, so with them news moves one voyage a season.
func _visits() -> void:
	var before := books.map(func(book: PackedInt32Array) -> PackedInt32Array: return book.duplicate())
	for from in range(HOME, planets):
		for to in voyages.near[from]:
			if to > from and dice.randf() < output[to] * (output[from] if from != HOME else 1.0) / voyages.jumps[from][to]:
				_bring(before[from], to)
				_bring(before[to], from)


## The newest line known at a place about a planet.
func newest(at: int, planet: int) -> Array:
	return ledgers[planet][books[at][planet] - 1]


## The lines a place knows that are not in the older book `old`.
func _since(old: PackedInt32Array, at: int) -> Array:
	var lines := []
	for from in old.size():
		if books[at][from] > old[from]:
			lines.append_array(ledgers[from].slice(old[from], books[at][from]))
	return lines


## The newest line known at a place about a band that has a line there or is in its minds.
func _last_seen(at: int, who: int) -> Array:
	var i := deeds[who].size() - 1
	while deeds[who][i][LINE] >= books[at][deeds[who][i][PLACE]]:
		i -= 1
	return deeds[who][i]


## What a place makes of all who are named in its book and of whom it does not say that they are dead.
func minds(at: int) -> Dictionary:
	if _read[at] != books[at]:
		var named := {}
		for line: Array in _since(_read[at], at):
			if line[WHAT] != "gone":  # says nothing of danger or word, and an earlier line has named him
				named[line[WHO]] = true
		_read[at] = books[at].duplicate()
		for who: int in named:
			_judge(at, who)
	return _minds[at]


## What the lines known at a place make of a name: the loss to expect of his raid, and how good his word is, 0 to 1. To raid whoever has
## paid you this season is to break it. A band does one season's deeds in one place, so its lines are in order whatever
## ledgers they are from.
func _judge(at: int, who: int) -> void:
	var mind: Array = _minds[at].get(who, [0.0, 0, 0.5, NOBODY, 0])
	if mind[4] == 0:
		mind = [0.0, 0, 0.5, NOBODY, 0]
	var danger: float = mind[0]
	var last: int = mind[1]
	var word: float = mind[2]
	var paid: int = mind[3]
	var many: int = mind[4]
	var whole := true
	var book := books[at]
	var lines := deeds[who]
	if lines[-1][WHAT] == "dead" and lines[-1][LINE] < book[lines[-1][PLACE]]:
		_minds[at].erase(who)
		return
	for i in range(many, lines.size()):
		var line: Array = lines[i]
		if line[LINE] >= book[line[PLACE]]:
			continue
		whole = whole and i == many
		many += 1
		var what: String = line[WHAT]
		var date: int = line[SEASON]
		if what == "raid" or what == "betrayal":
			danger = lerpf(danger * pow(FADE, date - last), line[AMOUNT], LEARN)
			last = date
		if what == "betrayal" or (paid == date and (what == "raid" or what == "beaten")):
			word = 0.0
		elif what == "paid" or what == "defended":
			word += RISE * (1.0 - word)
			paid = date if what == "paid" else paid
	_minds[at][who] = [danger, last, word, paid, many if whole else 0]


## The danger and the word of a name as a place sees them now. A name not in its book, or that it says is dead, is a stranger's.
func opinion(at: int, who: int) -> PackedFloat64Array:
	var mind: Array = minds(at).get(who, [0.0, season, 0.5])
	return [mind[0] * pow(FADE, season - mind[1]), mind[2]]


## A band sets out: a stranger with a full crew, a full tank and no money, who knows what home does. Returns its number.
func set_out() -> int:
	var band := force.size()
	force.append(1.0)
	fuel.append(TANK)
	loot.append(0.0)
	hoard.append(0.0)
	lost.append(0.0)
	worth.append(0.0)
	place.append(HOME)
	land.append(NOBODY)
	deeds.append([])
	out.append(band)
	write("new", band, HOME)
	return band


## What a line promises those who hear it at home: loot is what it is, land is its share of what the planet made for as long as
## anybody here looks ahead. No line tells of a gain that was not made, and none says why a ship is late.
static func _gain(line: Array) -> float:
	if line[WHAT] == "home":
		return line[AMOUNT]
	return line[AMOUNT] * line[MAKES] * GovernanceRules.HORIZON if line[WHAT] == "land" else 0.0


## How many set out by what home has heard since the last did: as many as the gains it tells of would fit out, a fraction being
## a chance. If home knows of nobody abroad one goes all the same: nobody whom its book does not say is dead, at home, or the
## protector of a planet.
func _followers() -> int:
	var gains := 0.0
	for line: Array in _since(_heard, HOME):
		gains += _gain(line)
	_heard = books[HOME].duplicate()
	var many := int(gains / OUTFIT + dice.randf())
	return many if many > 0 else int(not minds(HOME).keys().any(_abroad))


func _abroad(who: int) -> bool:
	var line := _last_seen(HOME, who)
	return line[WHAT] == "gone" or (line[PLACE] != HOME and newest(HOME, line[PLACE])[GUARD_NAME] != who)


func begin() -> void:
	_visits()
	for planet in planets:
		LandRules.regrow(districts[planet])
		_add_up(planet)
	for hunt: Array in hunts.get(season, []):
		_hunt(hunt)
	for i in mini(_followers(), MOST - out.size()):
		set_out()


func _add_up(planet: int) -> void:
	output[planet] = 0.0
	for makes in districts[planet]:
		output[planet] += makes


## An expedition is back at the planet that asked for it. If the planet's book says he is dead or at home, that is all. Else it goes where
## the newest line has him, a ship like any other, and strikes if he is there. It looks once: a band does one season's deeds in one
## place, so no line can be newer than one of last season, and an older one is of the planet itself.
func _hunt(hunt: Array) -> void:
	var band: int = hunt[0]
	var line := _last_seen(hunt[1], band)
	var to: int = line[PLACE]
	hunt.append_array([line, false])
	if line[WHAT] == "dead" or to == HOME:
		return
	_bring(books[hunt[1]], to)
	hunt[3] = alive(band) and place[band] == to
	if hunt[3] and dice.randf() < GovernanceRules.WIN:
		write("struck", band, to, loot[band])
		loot[band] = 0.0
		_lose(band, STRUCK)


func alive(band: int) -> bool:
	return band in out


## A band that lost keeps `part` of its crew, and is wiped out with a chance of what it then lacks of a full one.
func _lose(band: int, part: float) -> void:
	lost[band] += (1.0 - part) * force[band]
	force[band] *= part
	if dice.randf() < 1.0 - force[band]:
		_die(band)


## His land falls empty.
func _die(band: int) -> void:
	if land[band] != NOBODY:
		_empty(land[band])
	write("dead", band, place[band], hoard[band], loot[band])
	hoard[band] = 0.0
	loot[band] = 0.0
	out.remove_at(out.find(band))


## What a raid promises the band by the newest it knows. A guard it cannot see it takes to have a full crew.
func hopes(band: int, planet: int) -> float:
	var known := newest(place[band], planet)
	return known[MAKES] * chance(force[band], 0.0 if known[GUARD_NAME] == NOBODY else 1.0)


## Hires the `missing` part of a full crew, as far as `purse` goes. Returns the cost.
func _hire(band: int, missing: float, purse: float) -> float:
	var hire := minf(missing, maxf(purse, 0.0) / CREW_PRICE)
	force[band] += hire
	return hire * CREW_PRICE


## Fills the tank, as far as `purse` goes. Returns the cost.
func _fill(band: int, purse: float) -> float:
	var cost := minf((TANK - fuel[band]) * NewsRules.ENERGY_PRICE, purse)
	fuel[band] += cost / NewsRules.ENERGY_PRICE
	return cost


## The next voyage of the shortest way home. A stop is all a band does that season. At home loot is put by, then the tank and after it
## the crew are filled as far as his money goes. A band without the fuel to go out and come back breaks up.
func go_home(band: int) -> void:
	travel(band, voyages.homeward[place[band]])
	if place[band] != HOME:
		return
	var purse := hoard[band] + loot[band]
	var refuel := _fill(band, purse)
	var cost := minf(refuel + _hire(band, 1.0 - force[band], purse - refuel), purse)
	write("home", band, HOME, loot[band], cost)
	hoard[band] = purse - cost
	loot[band] = 0.0
	if voyages.reach(HOME, fuel[band]).is_empty():
		_die(band)


## A voyage, or another season where he is. Before it he fills the tank as far as his loot goes; at home he has none, and filled it
## when he came.
func travel(band: int, to: int) -> void:
	var cost := _fill(band, loot[band])
	loot[band] -= cost
	fuel_money += cost
	fuel[band] -= voyages.ly[place[band]][to]
	if place[band] == HOME:
		write("gone", band, HOME)
	_bring(books[place[band]], to)
	place[band] = to


## The band tries to take `part` of the output, or all there is where it lands. Whoever loses, it or the protector, loses crew.
## Returns whether it could.
func raid(band: int, planet: int, part: float) -> bool:
	if dice.randf() < chance(force[band], help(planet)):
		_plunder(band, planet, part, "raid")
		var guard := holder[planet]
		if guard != NOBODY:
			write("overrun", guard, planet)
			_lose(guard, 1.0 - LOSS)
		return true
	write("beaten", band, planet)
	if holder[planet] != NOBODY:
		write("defended", holder[planet], planet)
	_lose(band, 1.0 - LOSS)
	return false


func _plunder(band: int, planet: int, part: float, what: String) -> void:
	var loss := LandRules.haul(districts[planet], part * output[planet])
	districts[planet][LandRules.landing(districts[planet])] -= loss
	_add_up(planet)
	loot[band] += BandRules.LOOT_KEPT * loss
	write(what, band, planet, loss)
	_provoke(band, planet, loss)


## The planet sends to its sponsor for an expedition, if what it lost is worth one.
func _provoke(band: int, planet: int, amount: float) -> void:
	if NewsRules.response_worth(amount, SPONSOR_LY):
		hunts.get_or_add(season + EXPEDITION_LAG, []).append([band, planet])


## The governor pays the band to go away.
func pay(band: int, planet: int, amount: float) -> void:
	kept[planet] -= amount
	loot[band] += amount
	write("paid", band, planet, amount)
	_provoke(band, planet, amount)


func settle(band: int, planet: int, part: float) -> void:
	holder[planet] = band
	share[planet] = part
	land[band] = planet
	lost[band] = 1.0 - force[band]
	write("land", band, planet, part)


func dismiss(planet: int, what: String = "dismissed") -> void:
	var who := holder[planet]
	_empty(planet)
	write(what, who, planet)


func _empty(planet: int) -> void:
	land[holder[planet]] = NOBODY
	holder[planet] = NOBODY


## A protector who turns takes all there is in one place, as any raider who meets no guard.
func betray(band: int) -> void:
	dismiss(land[band], "turned")
	_plunder(band, place[band], 1.0, "betrayal")


func end() -> void:
	for planet in planets:
		var part := share[planet] * output[planet] if holder[planet] != NOBODY else 0.0
		kept[planet] += output[planet] - part
		if part > 0.0:
			hoard[holder[planet]] += part
	for band in out:
		if place[band] != HOME and land[band] == NOBODY:
			force[band] *= 1.0 - DESERT
	for band in out:
		lost[band] = clampf(1.0 - force[band], 0.0, lost[band])  # who has a full crew misses nobody
		if land[band] != NOBODY and lost[band] > 1e-9 and hoard[band] > 0.0:
			var cost := minf(_hire(band, lost[band], hoard[band]), hoard[band])
			hoard[band] -= cost
			lost[band] -= cost / CREW_PRICE
			write("hired", band, land[band], cost)
	season += 1
	for band in out:
		if age(band) == LIFE:
			worth[band] = hoard[band] + loot[band]


## Seasons since a band set out.
func age(band: int) -> int:
	return season - deeds[band][0][SEASON]


## What a life of at most LIFE seasons was worth: what the band had then, or has, or had put by when it ended before.
func score(band: int) -> float:
	var last: Array = deeds[band][-1]
	if last[WHAT] == "dead" and last[SEASON] - deeds[band][0][SEASON] < LIFE:
		return last[AMOUNT]
	return worth[band] if age(band) >= LIFE else hoard[band] + loot[band]
