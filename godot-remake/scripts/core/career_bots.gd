extends RefCounted
## One way of playing career.gd for all bands and one for all governors: a style is a few dials in 0..1, one line of logic
## each, and nothing looks ahead by playing on. Which dials do well is left to evolve (tests/career_run.gd).
## A person may stand in either list where a style would: any object with act(game, band) among the bands, or with
## grants(game, planet, band, part) and pays(game, planet, band, ask) among the governors.

const BandRules = preload("res://scripts/rules/band_rules.gd")
const Career = preload("res://scripts/core/career.gd")
const GovernanceRules = preload("res://scripts/rules/governance_rules.gd")
const LandRules = preload("res://scripts/rules/land_rules.gd")
const NewsRules = preload("res://scripts/rules/news_rules.gd")

## Written by tests/career_run.gd: a list of runs, each {"bands", "governors"}, as each run's are used to each other.
const EVOLVED := "res://data/career_styles.json"

enum {
	TAKE,  ## the part of a planet's output he takes in a raid, if there is as much where he lands
	DEMAND,  ## he demands tribute first where his danger is above this (times FEARED)
	LEAVE,  ## how often he leaves when paid; else he raids as well
	ASK,  ## the share of the output (times LAND) for which he offers to stay as protector
	BETRAY,  ## how often a season he turns on the planet that gave him land (times TURNS)
	WINTER,  ## he goes home when his crew is below this
	BAND_DIALS,
}
enum {
	FEAR,  ## he pays up to this (times 2) of what he expects to lose to a raid
	TRUST,  ## how much a doubtful word counts against a grant: 0 not at all, 1 squared
	LOOK,  ## how much of HORIZON he counts when he weighs lasting harm
	GIVE,  ## the largest share of the output (times LAND) he grants
	GOVERNOR_DIALS,
}

const FEARED := 0.5
const LAND := 0.5
const TURNS := 0.2


static func evolved() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(EVOLVED))


static func random_style(dials: int, dice: RandomNumberGenerator) -> PackedFloat64Array:
	var style := PackedFloat64Array()
	for dial in dials:
		style.append(dice.randf())
	return style


## A whole game. For `bands`, `governors` and `pool` see play_season.
static func play(game: Career, bands: Array, governors: Array, pool: Array) -> Career:
	while game.season < Career.SEASONS:
		play_season(game, bands, governors, pool)
	return game


## `bands` has the style of each band by its number. Those who set out without one have one of `pool`, which is added to it.
static func play_season(game: Career, bands: Array, governors: Array, pool: Array) -> void:
	game.begin()
	while bands.size() < game.force.size():
		bands.append(pool[game.dice.randi_range(0, pool.size() - 1)])
	for planet in Career.planets:
		if game.holder[planet] != Career.NOBODY and not _granted(governors[planet], game, planet, game.holder[planet], game.share[planet]):
			game.dismiss(planet)
	var order := game.out.duplicate()
	var first := game.dice.randi()
	for i in order.size():
		act(game, order[(first + i) % order.size()], bands, governors)
	game.end()


## One band's season: a person's own, or what the style does.
static func act(game: Career, band: int, bands: Array, governors: Array) -> void:
	if not game.alive(band):
		return
	if bands[band] is Object:
		bands[band].act(game, band)
		return
	var style: PackedFloat64Array = bands[band]
	if game.land[band] != Career.NOBODY:
		if game.dice.randf() < style[BETRAY] * TURNS:
			game.betray(band)
		return
	if game.place[band] != Career.HOME and (reach(game, band).is_empty() or game.force[band] < style[WINTER]):
		game.go_home(band)
		return
	var planet := target(game, band)
	game.travel(band, planet)
	var open: bool = game.holder[planet] == Career.NOBODY or governors[planet] is Object
	if open and _granted(governors[planet], game, planet, band, style[ASK] * LAND):
		game.settle(band, planet, style[ASK] * LAND)
		return
	if game.opinion(planet, band)[0] > style[DEMAND] * FEARED:
		var ask := BandRules.LOOT_KEPT * LandRules.haul(game.districts[planet], style[TAKE] * game.output[planet])
		if _paid(governors[planet], game, planet, band, ask):
			game.pay(band, planet, ask)
			if game.dice.randf() < style[LEAVE]:
				return
		else:
			game.write("refused", band, planet, ask)
	game.raid(band, planet, style[TAKE])


static func _granted(governor: Variant, game: Career, planet: int, band: int, part: float) -> bool:
	return governor.grants(game, planet, band, part) if governor is Object else grants(governor, game, planet, band, part)


static func _paid(governor: Variant, game: Career, planet: int, band: int, ask: float) -> bool:
	return governor.pays(game, planet, band, ask) if governor is Object else pays(governor, game, planet, band, ask)


## The fuel a band has when it leaves the place it is at.
static func filled(game: Career, band: int) -> float:
	return minf(Career.TANK, game.fuel[band] + game.loot[band] / NewsRules.ENERGY_PRICE)


## Where a band may go: from there it could come home without another gain, so nobody is ever stranded.
static func reach(game: Career, band: int) -> PackedInt32Array:
	return Career.voyages.reach(game.place[band], filled(game, band))


## Of two planets within reach drawn at random, the one where a raid promises more by what is known where he is.
static func target(game: Career, band: int) -> int:
	var near := reach(game, band)
	var first := game.dice.randi_range(0, near.size() - 1)
	var one := near[first]
	var two := near[(first + game.dice.randi_range(mini(1, near.size() - 1), near.size() - 1)) % near.size()]
	return one if game.hopes(band, one) >= game.hopes(band, two) else two


static func pays(style: PackedFloat64Array, game: Career, planet: int, band: int, ask: float) -> bool:
	return ask <= 2.0 * style[FEAR] * game.opinion(planet, band)[0] * Career.chance(game.force[band], game.help(planet))


## Is the band worth `part` of the output as protector? It would spare the planet its own raids, and turn some of the others'
## away: of all named in the planet's book that it does not say are dead. He takes it that raiders call as often as his own ledger
## says they have, any he fears as likely as another, that harm heals by RECOVERY, and that the bands he cannot see have full crews.
static func grants(style: PackedFloat64Array, game: Career, planet: int, band: int, part: float) -> bool:
	if part > style[GIVE] * LAND:
		return false
	var crew := game.force[band]
	var known := game.opinion(planet, band)
	var harm := known[0] * Career.chance(crew, 0.0)
	var feared := int(known[0] > 0.0)
	var spared := Career.chance(1.0, 0.0) - Career.chance(1.0, crew)
	for who: int in game.minds(planet):
		if who != band:
			var danger := game.opinion(planet, who)[0]
			harm += danger * spared
			feared += int(danger > 0.0)
	var lasting := (1.0 - pow(1.0 - BandRules.RECOVERY, 1.0 + style[LOOK] * (GovernanceRules.HORIZON - 1.0))) / BandRules.RECOVERY
	return pow(known[1], 2.0 * style[TRUST]) * harm * lasting * game.calls[planet] / (maxi(feared, 1) * maxi(game.season, 1)) > part
