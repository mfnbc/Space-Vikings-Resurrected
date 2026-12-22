extends Node
## A person at a terminal plays one seat of scripts/core/court_core.gd against three bots of styles he is told at the end.
## Reads a line at a time, so it can be driven by a pipe; "q" or the end of the input quits.
##
##   godot --headless --no-header --path . res://tests/court_play.tscn
##   printf '1\n7\n1\n2\nq\n' | godot --headless --no-header --path . res://tests/court_play.tscn

const CourtCore = preload("res://scripts/core/court_core.gd")
const GovernmentRules = preload("res://scripts/rules/government_rules.gd")

var _core := CourtCore.new()
var _you := 0
## The style of each seat, "you" for the player's.
var _styles: Array[String] = []
var _left := false


func _ready() -> void:
	print("THE COURT: four seats, one government, %d rounds." % CourtCore.ROUNDS)
	print("Every round your share of revenue is paid into your treasury. The fullest")
	print("treasury at the end wins. A starts with the office and most of everything.")
	print("Type a number and Enter; q quits.")
	_you = _ask("Your seat: 1 A (the holder), 2 B, 3 C, 4 D", 1, CourtCore.SEATS) - 1
	if not _left:
		_start(_ask("Seed, a whole number from 0", 0, 999999999))
	var events: Array[Dictionary] = []
	while not _left and not _core.is_over():
		_show(events)
		var menu := _core.legal_actions(_you)
		var picked := _ask("Your choice", 1, menu.size())
		if not _left:
			events = _core.apply_round(_choices(menu[picked - 1].id))
	if not _core.state.is_empty():
		if not _left:
			_tell(events)
		_standings()
	get_tree().quit()


## The bots' styles are drawn from the seed too, but not from the core's own dice.
func _start(from: int) -> void:
	_core.setup(from)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([from, "styles"])
	for seat in CourtCore.SEATS:
		_styles.append("you" if seat == _you else CourtCore.STYLES[dice.randi() % CourtCore.STYLES.size()])


func _choices(yours: String) -> Array[String]:
	var choices: Array[String] = []
	for seat in CourtCore.SEATS:
		choices.append(yours if seat == _you else _core.policy(_styles[seat], seat))
	return choices


## Asks until a whole number in the range comes. At "q" or the end of the input the game is left.
func _ask(question: String, least: int, most: int) -> int:
	while true:
		print("%s [%d-%d, q]" % [question, least, most])
		var line := OS.read_string_from_stdin(1024)
		var said := line.strip_edges().to_lower()
		# An empty line still has its end; only the end of the input is quite empty.
		if line.is_empty() or said == "q":
			_left = true
			return least
		if said.is_valid_int() and said.to_int() >= least and said.to_int() <= most:
			return said.to_int()
		print("That is not one of them.")
	return least


func _show(events: Array[Dictionary]) -> void:
	var government: Dictionary = _core.state.government
	var ruling := GovernmentRules.ruler(government, _core.state.threat)
	_tell(events)
	print("")
	print("ROUND %d of %d   war comes in %.0f%% of rounds" % [_core.state.round + 1, CourtCore.ROUNDS, 100.0 * _core.state.threat])
	print("%-13s %6s %8s %7s %6s %6s %9s" % ["", "force", "revenue", "appts", "power", "claim", "treasury"])
	for seat in CourtCore.SEATS:
		var actor: Dictionary = government.actors[seat]
		print("%-13s %5.0f%% %7.0f%% %6.0f%% %5.0f%% %6.2f %9.2f" % [
			CourtCore.NAMES[seat] + (" (you)" if seat == _you else ""), 100.0 * actor.force, 100.0 * actor.revenue,
			100.0 * actor.appointments, 100.0 * GovernmentRules.power(government, seat, _core.state.threat), actor.claim,
			_core.state.treasury[seat],
		])
	var office := "%s holds the office" % CourtCore.NAMES[government.holder]
	office += " and rules." if ruling == government.holder else ", but %s rules." % CourtCore.NAMES[ruling]
	print("%s Prestige %.2f." % [office, government.prestige])
	print("%.0f%% of revenue is left after forcing those who do not accept the holder." % [
		100.0 * GovernmentRules.surplus(CourtCore.accepted(government))
	])
	var number := 0
	for action in _core.legal_actions(_you):
		number += 1
		print("%2d %-43s cost %.2f%s" % [number, action.label, action.cost, _odds(action)])


func _odds(action: Dictionary) -> String:
	if not action.has("chance"):
		return ""
	return "  %.0f%% to win%s" % [100.0 * action.chance, " it" if action.kind == "lead" else ""]


## The last round in plain words.
func _tell(events: Array[Dictionary]) -> void:
	if events.is_empty():
		return
	print("")
	print("What happened in round %d:" % _core.state.round)
	for event in events:
		print("  " + _words(event))


func _words(event: Dictionary) -> String:
	match event.type:
		"offer":
			return "%s offered to command." % _names(event.seats)
		"war":
			var how := "won and gained force" if event.won else "lost, and lost force"
			if event.fell:
				how = "lost and fell. An heir has the seat"
			return "War came. %s commanded%s, %s." % [
				CourtCore.NAMES[event.seat], "" if event.offered else ", as nobody offered", how
			]
		"court":
			var absent := "" if event.away.is_empty() else ", most from the absent %s" % _names(event.away)
			return "%s courted and won appointments%s." % [_names(event.seats), absent]
		"void":
			return "%s's move on the office came to nothing: the holder's was settled first." % CourtCore.NAMES[event.seat]
		"income":
			return "You were paid %.3f." % event.earned[_you]
		"replace":
			return "%s put a pliant man in the place of %s." % [CourtCore.NAMES[event.seat], CourtCore.NAMES[event.target]]
	var tried: String = {
		"strike": "%s struck at %s", "assert": "%s asserted himself against %s", "usurp": "%s tried to take the office from %s",
	}[event.type]
	var end := "won" if event.won else "failed"
	return "%s and %s (chance %.0f%%)." % [tried % [CourtCore.NAMES[event.seat], CourtCore.NAMES[event.target]], end, 100.0 * event.chance]


func _names(seats: Array[int]) -> String:
	return ", ".join(seats.map(func(seat: int) -> String: return CourtCore.NAMES[seat]))


func _standings() -> void:
	var order: Array = range(CourtCore.SEATS)
	order.sort_custom(func(one: int, other: int) -> bool: return _core.state.treasury[one] > _core.state.treasury[other])
	print("")
	print("%s after round %d of %d:" % ["FINAL STANDINGS" if _core.is_over() else "You leave. STANDINGS", _core.state.round, CourtCore.ROUNDS])
	for seat: int in order:
		var office := "  holds the office" if seat == _core.state.government.holder else ""
		print("  %s  %-9s %7.2f%s" % [CourtCore.NAMES[seat], _styles[seat], _core.state.treasury[seat], office])
