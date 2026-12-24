extends RefCounted
## A place on a planet, for career.gd: a list, by the names below. It is worth at most what its soil and air allow, and yields what the
## people on it make.

## Which planet it is on, the most it can yield in a season, who holds it (a band's number, FOLK or EMPTY), its number once
## a band has dealt with it, the country around it once somebody who lives there has looked, a list of such places, and its people, as a
## part of those it can feed.
enum { PLANET, LIVING, HOLDER, NUMBER, AROUND, PEOPLE }
const FOLK := -1
const EMPTY := -2
const FEEDS := 600.0  ## the people the best land feeds: a large village, which is a guess


## What a place brings in a season as it is now.
static func yields(site: Array) -> float:
	return site[LIVING] * site[PEOPLE]


## Whether anybody can be said to live there: less than one person is nobody.
static func peopled(site: Array) -> bool:
	return yields(site) * FEEDS >= 1.0


## So many people, a crew being `company` of career.gd, as a part of those a place can feed.
static func manned(people: float, living: float) -> float:
	return minf(people / living, 1.0)


## What a place that can yield `living` would leave a band a season, over so many seasons, with `people` on it now, if it spends the part
## `spend` of `purse` and of all it has after on bringing more. People come at `price` and grow
## by `growth`. Career.end does the same to a holding.
static func prospect(living: float, people: float, purse: float, spend: float, price: float, growth: float, seasons: int) -> float:
	var money := purse
	for i in seasons:
		if people >= 1.0:
			return (money - purse + living * (seasons - i)) / seasons
		var brought := minf(spend * money / (price * living), 1.0 - people)
		people += brought
		money += people * living - brought * price * living
		people += growth * people * (1.0 - people)
	return (money - purse) / seasons


## The people of a place a season later.
static func grown(people: float, growth: float) -> float:
	return people + growth * people * (1.0 - people)


## The empty place among `of` that could yield most, or the holding that yields most now, or [] if there is none.
static func pick(of: Array, empty: bool) -> Array:
	var found := []
	var best := -1.0
	for site: Array in of:
		var worth: float = site[LIVING] if empty else yields(site)
		if (site[HOLDER] == EMPTY) == empty and worth > best:
			found = site
			best = worth
	return found


## What that place could yield, or that holding yields now.
static func most(of: Array, empty: bool) -> float:
	var found := pick(of, empty)
	return 0.0 if found.is_empty() else found[LIVING] if empty else yields(found)
