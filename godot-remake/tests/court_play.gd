extends Node
## A person at a terminal plays one seat of scripts/core/court_core.gd against three bots of styles he is told at the end.
## Reads a line at a time, so it can be driven by a pipe; "q" or the end of the input quits. He is shown only what his seat
## may know: its view, its menu and what it is told of the events.
##
##   godot --headless --no-header --path . res://tests/court_play.tscn
##   printf '1\n7\nb .05 w .1\n3\nb\n\n2\n\nq\n' | godot --headless --no-header --path . res://tests/court_play.tscn

const CourtBots = preload("res://scripts/core/court_bots.gd")
const CourtCore = preload("res://scripts/core/court_core.gd")
const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

## Each new thing in a line, told the first time it matters.
const EXPLAINED := {
	"orders": "Payments and works go out every round until changed. A deal is for one round.",
	"pay": "Only you and the man you pay know of it. Who is paid well tends to back you.",
	"gets": "You are paid in the hope that you back the payer. Nobody can make you.",
	"works": "Public works slowly raise what the people of the planet yield, for all seats.",
	"deal": "A deal is owed only if he backs you and your strike succeeds.",
	"offers": "A deal offered to you is worth what the man's word is: see his trust.",
	"odds": "Odds of a strike: if nobody backs anybody, then from worst to best backing.",
	"back": "The seat you back has all your force if it strikes or is struck. It is free.",
	"short": "A treasury that is too small pays the same part of everything it ordered.",
	"trust": "A broken word costs 0.25 of trust, and 0.01 comes back a round. All see it.",
	"posts": "The ruler says who holds a post. Who does not loses 5% of all he has a round.",
	"spoils": "Who backs a strike that succeeds shares what it takes, by force.",
}
## Both rules on trial are played here.
const RULES := {"spoils": true, "posts": true}

const NEWLINE := 10

var _core := CourtCore.new()
var _you := 0
## The style of each seat, "you" for the player's.
var _styles: Array[String] = []
var _left := false
var _explained := {}


func _ready() -> void:
	print("THE COURT: four seats, one government, %d rounds." % CourtCore.ROUNDS)
	print("Every round your share of revenue is paid into your treasury. The fullest")
	print("treasury at the end wins. A starts with the office and most of everything.")
	print("Each round you may pay others and make a deal; then you act and back one seat.")
	print("Type an answer and Enter; q quits.")
	_you = _ask("Your seat: 1 A (the holder), 2 B, 3 C, 4 D", 1, CourtCore.SEATS) - 1
	if not _left:
		_start(_ask("Seed, a whole number from 0", 0, 999999999))
	while not _left and not _core.is_over():
		_play_round()
	if not _core.state.is_empty():
		_standings()
	get_tree().quit()


## The bots' styles are drawn from the seed too, but not from the core's own dice.
func _start(from: int) -> void:
	_core.setup(from, CourtCore.THREAT, CourtCore.LAND, RULES)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([from, "styles"])
	for seat in CourtCore.SEATS:
		_styles.append("you" if seat == _you else CourtBots.STYLES[dice.randi() % CourtBots.STYLES.size()])


func _play_round() -> void:
	_show()
	var orders := []
	for seat in CourtCore.SEATS:
		orders.append(_ask_orders() if seat == _you else CourtBots.orders(_styles[seat], _core.view(seat)))
	if _left:
		return
	_core.give_orders(orders)
	_show_secrets()
	var choices := []
	for seat in CourtCore.SEATS:
		choices.append(_ask_choice() if seat == _you else CourtBots.choose(_styles[seat], _core.view(seat), _core.legal_actions(seat)))
	if _left:
		return
	var events := _core.apply_round(choices)
	print("")
	print("What happened in round %d:" % (_core.state.round + int(not _core.state.owed.is_empty())))
	_tell(events)
	if not _core.state.owed.is_empty():
		var kept: Array = _core.state.owed.map(func(owed: Dictionary) -> bool:
			return _ask_promise(owed) if owed.seat == _you else CourtBots.keeps(_core.view(owed.seat)))
		if not _left:
			_tell(_core.settle(kept))


## The next line of input. At "q" or the end of the input the game is left.
func _line(question: String) -> String:
	if _left:
		return ""
	print(question)
	# Byte by byte, as reading a string tells an empty line and the end of the input alike.
	var line := PackedByteArray()
	var next := OS.read_buffer_from_stdin(1)
	var ended := next.is_empty()
	while not next.is_empty() and next[0] != NEWLINE:
		line.append_array(next)
		next = OS.read_buffer_from_stdin(1)
	var said := line.get_string_from_utf8().strip_edges().to_lower()
	_left = ended or said == "q"
	return said


## Asks until a whole number in the range comes.
func _ask(question: String, least: int, most: int) -> int:
	while not _left:
		var said := _line("%s [%d-%d, q]" % [question, least, most])
		if said.is_valid_int() and said.to_int() >= least and said.to_int() <= most:
			return said.to_int()
		if not _left:
			print("That is not one of them.")
	return least


## The orders of the player: nothing keeps the standing ones.
func _ask_orders() -> Dictionary:
	_explain("orders")
	while not _left:
		var said := _line("Orders, as 'b .05 w .1 deal c b .2' (? for help), Enter keeps [q]")
		if said == "?":
			print("  b .05         pay B 0.05 a round; b 0 stops it")
			print("  w .1          give 0.1 a round to public works")
			print("  deal c b .2   C, back me if I strike B this round: 0.2 if it succeeds")
			print("  out c, in c   take C's post, or give it back, if you rule; it stays so")
			continue
		var order := _read_orders(said)
		if _left or order.wrong == "":
			order.erase("wrong")
			for part: String in order:
				_explain({"pays": "pay"}.get(part, part))
			return order
		print("That will not do: %s." % order.wrong)
	return {}


## What the player typed as orders for the core, with "wrong", what is wrong with it or "".
func _read_orders(said: String) -> Dictionary:
	var words := said.split(" ", false)
	var view := _core.view(_you)
	var order := {"wrong": ""}
	var i := 0
	while i < words.size():
		if words[i] in ["out", "in"]:
			var seat := _seat(words[i + 1]) if i + 1 < words.size() else -1
			if seat < 0 or seat == _you:
				order.wrong = "another seat must follow '%s'" % words[i]
			elif GovernmentRules.ruler(view.government, view.threat) != _you:
				order.wrong = "only the ruler decides who holds a post"
			if order.wrong != "":
				return order
			if not order.has("posts"):
				order.posts = view.posts
			order.posts[seat] = words[i] == "in"
			i += 2
			continue
		var to := _seat(words[i])
		var numbers := 3 if words[i] == "deal" else 1
		var amount := words[i + numbers] if i + numbers < words.size() else ""
		if not amount.is_valid_float() or not is_finite(amount.to_float()) or amount.to_float() < 0.0:
			order.wrong = "an amount from 0 must follow '%s'" % words[i]
		elif words[i] == "w":
			order.works = amount.to_float()
		elif words[i] == "deal":
			order.deal = {"to": _seat(words[i + 1]), "target": _seat(words[i + 2]), "pay": amount.to_float()}
			var seats := [order.deal.to, order.deal.target, _you]
			var most := CourtCore.most_to_offer(view.treasury)
			if seats.min() < 0 or seats.count(seats[0]) > 1 or seats[1] == _you:
				order.wrong = "a deal names two other seats, the helper and then the target"
			elif order.deal.pay <= 0.0 or order.deal.pay > most:
				order.wrong = "a deal must be more than 0 and at most %.3f, what a strike leaves" % (floorf(most * 1000.0) / 1000.0)
		elif to < 0 or to == _you:
			order.wrong = "'%s' is no other seat" % words[i]
		else:
			if not order.has("pays"):
				order.pays = view.pays
			order.pays[to] = amount.to_float()
		if order.wrong != "":
			return order
		i += numbers + 1
	return order


func _seat(word: String) -> int:
	return CourtCore.NAMES.find(word.to_upper())


func _ask_choice() -> Dictionary:
	var menu := _core.legal_actions(_you)
	_explain("odds")
	print("%-44s %4s  %s" % ["", "cost", "to win"])
	for i in menu.size():
		print("%2d %-41s %4.2f  %s" % [i + 1, menu[i].label, menu[i].cost, _odds(menu[i])])
	var picked := _ask("Your action", 1, menu.size())
	_explain("back")
	_show_spoils()
	while not _left:
		var said := _line("Whom do you back? a letter, or Enter for nobody [q]")
		if said == "" or _seat(said) >= 0 and _seat(said) != _you:
			return {"action": menu[picked - 1].id, "backs": _seat(said) if said != "" else CourtCore.NOBODY}
		if not _left:
			print("That is no other seat.")
	return {}


## What backing each other seat may bring the player, for each it may strike at.
func _show_spoils() -> void:
	if _left:
		return
	_explain("spoils")
	var view := _core.view(_you)
	print("Your expected spoils, in revenue a round from then on, if only you back him:")
	for striker in CourtCore.SEATS:
		if striker == _you:
			continue
		var line := "  back %s:" % CourtCore.NAMES[striker]
		var part := CourtCore.spoils(view.government, striker, [_you])[_you]
		for target in CourtCore.SEATS:
			if target in [_you, striker]:
				continue
			var backs := range(CourtCore.SEATS).map(func(seat: int) -> int: return striker if seat == _you else CourtCore.NOBODY)
			var chance := CourtCore.strike_chance(view.government, striker, target, view.threat, backs)
			var taken: float = CourtCore.STRUCK * view.government.actors[target].revenue * CourtCore.pool(view.government, view.land, view.productivity)
			line += "   %.3f if he strikes %s (%.0f%%)" % [chance * part * taken, CourtCore.NAMES[target], 100.0 * chance]
		print(line)


func _ask_promise(owed: Dictionary) -> bool:
	_explain("trust")
	while not _left:
		var said := _line("%s helped you as agreed. Pay him the %.3f you owe? y or n [q]" % [CourtCore.NAMES[owed.to], owed.pay])
		if said in ["y", "n"]:
			return said == "y"
	return false


func _explain(what: String) -> void:
	if not _left and not _explained.has(what):
		_explained[what] = true
		print("(%s)" % EXPLAINED[what])


func _show() -> void:
	var view := _core.view(_you)
	var government: Dictionary = view.government
	var ruling := GovernmentRules.ruler(government, view.threat)
	print("")
	print("ROUND %d of %d   Your treasury: %.3f" % [view.round + 1, CourtCore.ROUNDS, view.treasury])
	print("%-8s %6s %8s %6s %6s %6s %6s %5s %6s %8s" % ["", "force", "revenue", "appts", "power", "claim", "trust", "post", "works", "you pay"])
	for seat in CourtCore.SEATS:
		var actor: Dictionary = government.actors[seat]
		print("%-8s %5.0f%% %7.0f%% %5.0f%% %5.0f%% %6.2f %6.2f %5s %6.3f %8s" % [
			CourtCore.NAMES[seat] + (" (you)" if seat == _you else ""), 100.0 * actor.force, 100.0 * actor.revenue,
			100.0 * actor.appointments, 100.0 * GovernmentRules.power(government, seat, view.threat), actor.claim, view.trust[seat],
			"yes" if view.posts[seat] else "OUT", view.works[seat], "%.3f" % view.pays[seat] if seat != _you else "",
		])
	var office := "%s holds the office" % CourtCore.NAMES[government.holder]
	office += " and rules." if ruling == government.holder else ", but %s rules." % CourtCore.NAMES[ruling]
	print("%s Prestige %.2f. War comes in %.0f%% of rounds." % [office, government.prestige, 100.0 * view.threat])
	print("Productivity of the planet %.2f, going to %.2f by the works now given." % [
		view.productivity, CourtCore.productivity_for(view.works.reduce(func(sum: float, given: float) -> float: return sum + given, 0.0), view.posts)
	])
	if ruling == _you or view.posts.has(false):
		_explain("posts")
	print("The seats share %.0f%% of full revenue: the rest is lost to that and to unrest." % [
		100.0 * CourtCore.pool(government, view.land, view.productivity)
	])


## What the others pay and offer the player, once all orders are given.
func _show_secrets() -> void:
	var view := _core.view(_you)
	for seat in CourtCore.SEATS:
		if view.gets[seat] > 0.0:
			_explain("gets")
			print("SECRET: %s pays you %.3f a round." % [CourtCore.NAMES[seat], view.gets[seat]])
	for offer: Dictionary in view.offers:
		_explain("offers")
		print("SECRET: %s says: back me if I strike %s, and I pay you %.3f if it succeeds." % [
			CourtCore.NAMES[offer.from], CourtCore.NAMES[offer.target] if offer.target != _you else "you", offer.pay
		])


func _odds(action: Dictionary) -> String:
	match action.kind:
		"strike":
			return "%.0f%% (%.0f%% to %.0f%%)" % [100.0 * action.chance, 100.0 * action.worst, 100.0 * action.best]
		"lead":
			return "%.0f%% if it comes" % [100.0 * action.chance]
	return "%.0f%%" % [100.0 * action.chance] if action.has("chance") else ""


## What the player may know of events, in plain words.
func _tell(events: Array[Dictionary]) -> void:
	for event in CourtCore.told(events, _you):
		for line in _words(event):
			print("  " + line)
		if event.type == "payments" and event.short:
			_explain("short")
		if event.type == "promise" and not event.kept:
			_explain("trust")


func _words(event: Dictionary) -> Array[String]:
	match event.type:
		"offer":
			return ["%s offered to command." % _names(event.seats)]
		"war":
			var how := "won and gained force" if event.won else "lost, and lost force"
			if event.fell:
				how = "lost and fell. An heir has the seat"
			return ["War came. %s commanded%s, %s." % [
				CourtCore.NAMES[event.seat], "" if event.offered else ", as nobody offered", how
			]]
		"court":
			var absent := "" if event.away.is_empty() else ", most from the absent %s" % _names(event.away)
			return ["%s courted and won appointments%s." % [_names(event.seats), absent]]
		"void":
			return ["%s's move on the office came to nothing: the holder's was settled first." % CourtCore.NAMES[event.seat]]
		"posts":
			if event.out.is_empty():
				return ["Everybody has a post again, as %s rules now." % CourtCore.NAMES[event.seat]]
			return ["%s left %s without a post: each lost 5%% of all he had." % [CourtCore.NAMES[event.seat], _names(event.out)]]
		"income":
			return ["You were paid your share of revenue, %.3f." % event.earned[_you]]
		"replace":
			return ["%s put a pliant man in the place of %s." % [CourtCore.NAMES[event.seat], CourtCore.NAMES[event.target]]]
		"promise":
			var pair := [CourtCore.NAMES[event.seat], CourtCore.NAMES[event.to]]
			return ["%s kept his word and paid %s %.3f." % (pair + [event.pay]) if event.kept else "%s broke his word to %s." % pair]
		"payments":
			return _words_on_payments(event)
	var tried: String = {
		"strike": "%s struck at %s", "assert": "%s asserted himself against %s", "usurp": "%s tried to take the office from %s",
	}[event.type]
	var end := "won" if event.won else "failed"
	var line := "%s and %s (chance %.0f%%)." % [tried % [CourtCore.NAMES[event.seat], CourtCore.NAMES[event.target]], end, 100.0 * event.chance]
	return [line] + _words_on_backing(event) if event.type == "strike" else [line]


func _words_on_backing(strike: Dictionary) -> Array[String]:
	var sides: Array[String] = []
	if not strike.backers.is_empty():
		sides.append("%s backed %s" % [_names(strike.backers), CourtCore.NAMES[strike.seat]])
	if not strike.defenders.is_empty():
		sides.append("%s backed %s" % [_names(strike.defenders), CourtCore.NAMES[strike.target]])
	if sides.is_empty():
		return []
	var shared := " They share what it took." if strike.won and not strike.backers.is_empty() and _core.state.rules.spoils else ""
	return ["  %s.%s%s" % [", ".join(sides), " That decided it." if strike.swung else "", shared]]


func _words_on_payments(event: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var gave: Array[String] = []
	for seat in CourtCore.SEATS:
		if event.gave[seat] > 0.0:
			gave.append("%s %.3f" % [CourtCore.NAMES[seat], event.gave[seat]])
		if event.got[seat] > 0.0:
			lines.append("%s paid you %.3f." % [CourtCore.NAMES[seat], event.got[seat]])
	if event.works[_you] > 0.0:
		gave.append("public works %.3f" % event.works[_you])
	if not gave.is_empty():
		lines.append("You paid %s.%s" % [", ".join(gave), " It was all you had." if event.short else ""])
	return lines


func _names(seats: Array) -> String:
	return ", ".join(seats.map(func(seat: int) -> String: return CourtCore.NAMES[seat]))


func _standings() -> void:
	var order: Array = range(CourtCore.SEATS)
	order.sort_custom(func(one: int, other: int) -> bool: return _core.state.treasury[one] > _core.state.treasury[other])
	print("")
	print("%s after round %d of %d:" % ["FINAL STANDINGS" if _core.is_over() else "You leave. STANDINGS", _core.state.round, CourtCore.ROUNDS])
	for seat: int in order:
		var office := "  holds the office" if seat == _core.state.government.holder else ""
		print("  %s  %-9s %7.2f%s" % [CourtCore.NAMES[seat], _styles[seat], _core.state.treasury[seat], office])
