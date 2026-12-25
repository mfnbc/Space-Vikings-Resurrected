extends RefCounted
## People in career.gd who have no land and no ship. Those a full holding cannot feed leave it as a crew of settlers, and each season do what
## promises them most over Outlook.HORIZON seasons: live on the best empty land they know of, be let in by who holds land, or go on and see new
## country. They go overland, Voyages.JUMPS steps a season. Guests keep a share of what they make: they and he who holds the land part equally
## what both gain by it over what each has without the other. Any band without land may ask to be let in too, on the same terms.
## A person who holds land is asked by lets(game, band, asked), see _lets. Held by tests/check_settlers.gd.

const Books = preload("res://scripts/core/books.gd")
const Career = preload("res://scripts/core/career.gd")
const Land = preload("res://scripts/core/land.gd")
const Outlook = preload("res://scripts/core/outlook.gd")

const STEPS := Career.Voyages.JUMPS


## Their season, before the bands act. Those who find raiding better than any land become a band, with a style of `pool`, if their holding can
## pay for the ship.
static func spread(game: Career, bands: Array, pool: Array) -> void:
	for number in due(game):
		game.spare[number] -= game.company
		var group := depart(game, number, game.company, number)
		var rich := Land.most(game.told(group.book, group.planet, number, group.seen), false)
		if savings(game, number) >= Career.OUTFIT \
				and Outlook.raiding(game, group.planet, Career.SLIP, rich) - Career.OUTFIT > choice(game, group).worth:
			go_forth(game, number)
			bands.append(pool[game.dice.randi_range(0, pool.size() - 1)])
		else:
			game.groups.append(group)
			game.write("sent", Land.FOLK, group.planet, group.size, 0.0, number)
	for number: int in game.guests:
		for guest: Dictionary in game.guests[number].duplicate():
			if guest.band == Career.NOBODY:
				_stay_or_go(game, guest, number, bands)
	game.groups = game.groups.filter(func(group: Dictionary) -> bool: return _journey(game, group, bands))


## The holdings with a crew of people they cannot feed.
static func due(game: Career) -> Array:
	return game.spare.keys().filter(func(number: int) -> bool:
		return game.spare[number] >= game.company - 1e-9 and game.places[number][Land.HOLDER] != Land.EMPTY)


## So many people set out from a place, with what its book tells and what can be seen from it.
static func depart(game: Career, from: int, size: float, origin: int) -> Dictionary:
	var site := game.places[from]
	return {"size": size, "mother": from, "origin": origin, "planet": site[Land.PLANET], "at": site[Land.CELL], "seen": game.around(site),
		"book": Books.copy(game.book_at(from)), "asked": {from: true}}


## What a holding has put by.
static func savings(game: Career, number: int) -> float:
	var holder: int = game.places[number][Land.HOLDER]
	return game.hoard[holder] if holder >= 0 else game.purse.get(number, 0.0)


## A crew born at a holding sets out as a band, with a ship like any that sets out from home, for its price. Returns its number.
static func go_forth(game: Career, mother: int) -> int:
	var holder: int = game.places[mother][Land.HOLDER]
	if holder >= 0:
		game.hoard[holder] -= Career.OUTFIT
	else:
		game.purse[mother] -= Career.OUTFIT
	return game.set_out(mother)


## What promises a group most, `left` being the steps it can still go this season: {what: "look", "take" or "ask"; worth; site;
## alone, the worth of the best that needs nobody's leave}.
static func choice(game: Career, group: Dictionary, left: int = STEPS) -> Dictionary:
	var all := game.told(group.book, group.planet, Career.NOBODY, group.seen)
	var best := {"what": "look", "worth": Outlook.made(game, Outlook.promise, group.size, Outlook.HORIZON - 1), "site": []}
	var most := {}  # by the seasons they would have there, the best empty place: the better, the more it is worth
	for site: Array in all:
		if site[Land.HOLDER] == Land.EMPTY:
			var seasons := _seasons(group.at, site, left)
			if seasons > 0 and (seasons not in most or site[Land.LIVING] > most[seasons][Land.LIVING]):
				most[seasons] = site
	for seasons: int in most:
		var worth := Outlook.made(game, most[seasons][Land.LIVING], group.size, seasons)
		if worth > best.worth:
			best = {"what": "take", "worth": worth, "site": most[seasons]}
	best.alone = best.worth
	for site: Array in all:
		if site[Land.HOLDER] != Land.EMPTY and site[Land.NUMBER] not in group.asked and _room(site, group.size):
			var gain := _gain(game, site, group.size, _seasons(group.at, site, left), 0.0)
			if gain > best.alone and (best.alone + gain) / 2.0 > best.worth:
				best = {"what": "ask", "worth": (best.alone + gain) / 2.0, "site": site, "alone": best.alone}
	return best


## The seasons they would have there of those they look ahead.
static func _seasons(at: Vector3i, site: Array, left: int) -> int:
	return Outlook.HORIZON - ceili(maxi(Career.overland(at, site[Land.CELL]) - left, 0) / float(STEPS))


static func _room(site: Array, size: float) -> bool:
	return site[Land.LIVING] * (1.0 - site[Land.PEOPLE]) >= size


static func _gain(game: Career, site: Array, size: float, seasons: int, money: float) -> float:
	return 0.0 if seasons <= 0 else Outlook.joined(game, site[Land.LIVING], site[Land.PEOPLE], size, seasons, money)[1]


## The part of what they make that people who can have `alone` elsewhere would keep at a holding, or 0 if they and he who holds it do not both
## gain by it.
static func terms(game: Career, number: int, size: float, alone: float) -> float:
	var site := game.places[number]
	if site[Land.HOLDER] == Land.EMPTY or not _room(site, size):
		return 0.0
	var of := Outlook.joined(game, site[Land.LIVING], site[Land.PEOPLE], size, Outlook.HORIZON, _money(game, number))
	return (alone + of[1]) / 2.0 / of[0] if of[1] > alone else 0.0


## What a holder has for people; folk spend nothing on them.
static func _money(game: Career, number: int) -> float:
	var holder: int = game.places[number][Land.HOLDER]
	return game.hoard[holder] if holder >= 0 else 0.0


## Whether he who holds the place will have them; a person is asked. `asked`: {size, share; origin, whose people they are; band; stay, whether
## they are his guests already and would go else}.
static func _lets(game: Career, number: int, bands: Array, asked: Dictionary) -> bool:
	var holder: int = game.places[number][Land.HOLDER]
	return holder < 0 or not bands[holder] is Object or bands[holder].lets(game, holder, asked)


## A season on the way. Returns whether they still are.
static func _journey(game: Career, group: Dictionary, bands: Array) -> bool:
	var left := STEPS
	while true:
		var best := choice(game, group, left)
		var to: Vector3i = _onward(game, group) if best.what == "look" else best.site[Land.CELL]
		var steps := Career.overland(group.at, to)
		if best.what == "look" or steps > left:
			_come_to(game, group, _toward(group.at, to, left if best.what != "look" else STEPS))
			return true
		left -= steps
		if best.what == "take":
			if _found(game, group, best.site):
				return false
			continue
		var number := game.number_of(game.real(best.site))
		group.asked[number] = true
		_hear(game, group, number)
		var share := terms(game, number, group.size, choice(game, group, left).alone)
		if share > 0.0 and _lets(game, number, bands, {"size": group.size, "share": share, "origin": group.origin, "band": Career.NOBODY, "stay": false}):
			let_in(game, number, group.size, share, group.origin)
			return false
	return false


## Guests stay while nothing they know of promises more than their share. If something does he gives them as much, if that leaves him better
## off than without them; else they go, with all their people.
static func _stay_or_go(game: Career, guest: Dictionary, number: int, bands: Array) -> void:
	var site := game.places[number]
	var others := maxf(site[Land.PEOPLE] - guest.yield / site[Land.LIVING], 0.0)
	var of := Outlook.joined(game, site[Land.LIVING], others, guest.yield, Outlook.HORIZON, _money(game, number))
	var worth: float = choice(game, depart(game, number, guest.yield, guest.origin)).worth
	if worth <= guest.share * of[0]:
		return
	var share: float = worth / of[0]
	if worth <= of[1] and _lets(game, number, bands, {"size": guest.yield, "share": share, "origin": guest.origin, "band": Career.NOBODY, "stay": true}):
		guest.share = share
		return
	game.write("went", Land.FOLK, site[Land.PLANET], guest.share, 0.0, number)
	game.groups.append(depart(game, number, guest.yield, guest.origin))
	game.guests[number].erase(guest)
	site[Land.PEOPLE] = others
	game.enter(game.book_at(number), site)


## What a band without land would keep at a holding of the planet it is on: [the share, what that is worth to it a season], or [0, 0].
static func offer(game: Career, band: int, number: int) -> Array:
	var size := game.company * game.force[band]
	var known := game.known(band)
	var alone := Outlook.raiding(game, game.place[band], game.slip(band), Land.most(known, false))
	var empty := Land.most(known, true)
	if empty > 0.0:
		var money := game.hoard[band] + game.loot[band]
		alone = maxf(alone, Outlook.HORIZON * Outlook.promises(game, empty, Land.manned(size, empty), money, 1.0))
	var share := terms(game, number, size, alone)
	return [share, worth_of(game, number, size, share) if share > 0.0 else 0.0]


## What a share of what `size` more people make at a holding comes to, a season.
static func worth_of(game: Career, number: int, size: float, share: float) -> float:
	var site := game.places[number]
	return share * Outlook.joined(game, site[Land.LIVING], site[Land.PEOPLE], size, Outlook.HORIZON, 0.0)[0] / Outlook.HORIZON


## What a band that is let in somewhere has to expect there a season.
static func kept(game: Career, band: int) -> float:
	var site := game.places[game.lodging[band]]
	var guest: Dictionary = game.guests[game.lodging[band]].filter(func(one: Dictionary) -> bool: return one.band == band)[0]
	var all := Outlook.promises(game, site[Land.LIVING], site[Land.PEOPLE], 0.0, 0.0)
	return guest.share * all * guest.yield / Land.yields(site)


## A band asks to be let in at a holding on these terms. Returns whether it lives there now.
static func lodge(game: Career, band: int, number: int, share: float, bands: Array) -> bool:
	var size := game.company * game.force[band]
	if share <= 0.0 or not _lets(game, number, bands, {"size": size, "share": share, "origin": Career.NOBODY, "band": band, "stay": false}):
		return false
	let_in(game, number, size, share, Career.NOBODY, band)
	return true


## So many people, those of `band` or folk, come to live at a place, for a share of what they make.
static func let_in(game: Career, number: int, size: float, share: float, origin: int, band: int = Career.NOBODY) -> void:
	var site := game.places[number]
	site[Land.PEOPLE] = minf(site[Land.PEOPLE] + size / site[Land.LIVING], 1.0)
	game.guests.get_or_add(number, []).append({"yield": size, "share": share, "origin": origin, "band": band})
	if band != Career.NOBODY:
		game.lodging[band] = number
		game.come_ashore(band, site)
	game.enter(game.book_at(number), site)
	game.write("let in", maxi(band, Land.FOLK), site[Land.PLANET], share, 0.0, number)


## They come to a cell and see the country round it, as a band does where it lands.
static func _come_to(game: Career, group: Dictionary, at: Vector3i) -> void:
	group.at = at
	for site: Array in game.country(group.planet, at):
		if site[Land.NUMBER] != Career.NOBODY:
			game.enter(group.book, site)
		elif not group.seen.any(func(one: Array) -> bool: return is_same(one, site)):
			group.seen.append(site)


## They come to a place, and if somebody lives there both hear what the other knows.
static func _hear(game: Career, group: Dictionary, number: int) -> void:
	var site := game.places[number]
	group.at = site[Land.CELL]
	game.enter(group.book, site)
	if site[Land.HOLDER] != Land.EMPTY:
		game.enter(game.book_at(number), site)
		Books.meet(group.book, game.book_at(number))


## They come to a place that is empty as far as they know, and live there from now on. If they find somebody there they do not, and know better.
static func _found(game: Career, group: Dictionary, told_of: Array) -> bool:
	var site := game.real(told_of)
	var number := game.number_of(site)
	if site[Land.HOLDER] != Land.EMPTY:
		_hear(game, group, number)
		return false
	site[Land.HOLDER] = Land.FOLK
	site[Land.PEOPLE] = Land.manned(group.size, site[Land.LIVING])
	game.folk_books[number] = group.book
	game.sight(site)
	game.mothers.erase(number)
	if _root(game, group.origin) != number:  # else they are back where they came from
		game.mothers[number] = group.origin
	game.write("founded", Land.FOLK, site[Land.PLANET], site[Land.LIVING], 0.0, number)
	return true


## Where they go to see country they do not know, STEPS steps in any direction; if there is none, in any at all.
static func _onward(game: Career, group: Dictionary) -> Vector3i:
	var known := {}
	for site: Array in game.told(group.book, group.planet, Career.NOBODY, group.seen):
		known[site[Land.CELL]] = true
	var all := Career.BESIDE.map(func(step: Vector3i) -> Vector3i: return group.at + step * STEPS)
	var new := all.filter(func(at: Vector3i) -> bool: return Career.BESIDE.any(func(step: Vector3i) -> bool: return at + step not in known))
	return Array(all if new.is_empty() else new)[game.dice.randi_range(0, (all.size() if new.is_empty() else new.size()) - 1)]


static func _toward(at: Vector3i, to: Vector3i, steps: int) -> Vector3i:
	var first := clampi(to.y - at.y, -steps, steps)
	var second := clampi(to.z - at.z, absi(first) - steps, steps - absi(first))
	return at + Vector3i(0, first, second)


## Whether the people of two places come from one.
static func related(game: Career, one: int, other: int) -> bool:
	return _root(game, one) == _root(game, other)


static func _root(game: Career, number: int) -> int:
	while game.mothers.has(number):
		number = game.mothers[number]
	return number
