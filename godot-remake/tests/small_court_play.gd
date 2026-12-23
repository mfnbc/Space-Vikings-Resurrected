extends "res://tests/court_talk.gd"
## A person at a terminal plays one seat of scripts/core/small_court.gd against styles bred by evolve_run.gd. Reads a line
## at a time, so it can be driven by a pipe; "q" or the end of the input quits. All figures are in hundredths.
##
##   godot --headless --no-header --path . res://tests/small_court_play.tscn
##   printf '1\n1\n\n10 0 0\n\nq\n' | godot --headless --no-header --path . res://tests/small_court_play.tscn

const LANDS: Array[float] = [0.0, 0.5, 1.0]

var _ruled := [0, 0, 0, 0]


func _ready() -> void:
	print("THE SMALL COURT: four seats, one ruler, %d rounds. The ruler splits all the" % Court.ROUNDS)
	print("money; then one seat may challenge him. Most money at the end wins. q quits.")
	var land := LANDS[_ask("Land: 1 belts, 2 mixed, 3 planet", 1, 3, 1) - 1]
	var from := _ask("Seed, a whole number", 0, 999999999, 1)
	_court = Court.new(from, land)
	_you = _ask("Your seat: 1 A, 2 B, 3 C, 4 D; %s rules first" % _names[_court.ruler], 1, Court.SEATS, _court.ruler + 1) - 1
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([from, "styles"])
	var styles := Bots.table(Bots.evolved(land), dice)
	var round_now := 0
	while not _left and round_now < Court.ROUNDS:
		var before := _court.kept.duplicate()
		var ruler := _court.ruler
		print("\nROUND %d of %d. %s." % [round_now + 1, Court.ROUNDS, "You rule" if ruler == _you else "%s rules" % _names[ruler]])
		_was_asked = false
		Bots.play_round(_court, styles, _you, self)
		if _left:
			_court.kept = before  # a round broken off does not count
		else:
			round_now += 1
			_ruled[ruler] += 1
			_tell(ruler)
	print("\nAFTER %d ROUNDS" % round_now)
	var order := range(Court.SEATS)
	order.sort_custom(func(a: int, b: int) -> bool: return _court.kept[a] > _court.kept[b])
	for seat: int in order:
		print("  %-4s %6.0f money, ruled %d rounds" % [_name(seat), 100.0 * _court.kept[seat], _ruled[seat]])
	get_tree().quit()
