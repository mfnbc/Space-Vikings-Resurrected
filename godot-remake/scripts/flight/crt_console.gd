extends Node
## The console's way of talking to the player: what a program (GROUND FORCES,
## SHORE LEAVE, the command console) says on the CRT display, and the keys it
## asks for. A program is a coroutine that awaits these:
##
##   var choice: int = await console.menu("GROUND FORCES", ["ATTACK PLANET", ...], said)
##   var yes: bool = await console.ask_yes_no(["PAY THEM?"])
##   var how_many: float = await console.ask_number(["HOW MANY TROOPS?"])
##   await console.say(["TROOPS ARE BEING", "RECALLED, SIR!"], 3.0)
##
## While a program is up the display grows upward to show a screenful, and the
## keys belong to it (the flight goes on beneath). Waits are cut short by any
## key; `pace` shortens every wait, for tests.
##
## The keys are a text interface's, as in NetHack and vi: the arrows (and Tab, Home, End) move a
## highlight over a menu and Enter or Space takes it; every item has a letter, shown beside it, that
## takes it at once (the digits do as well); Escape goes one menu back, and from the top menu to the
## flight, whose switches are its HUD (C comes back to the console, at the item it left). The
## letters never include H, J, K or L, which stay free for moving (vi's way).

signal key_pressed(keycode: int)
signal resolved
## What is typed in a number being asked changed (to the number, or 0 for nothing): for a map to follow.
signal typed_changed(value: int)

const COLUMNS := 40
const BlockFont = preload("res://scripts/flight/block_font.gd")

## The flight's display panel (hud_overlay.gd).
var overlay: Control
## Tests shorten every wait by this.
var pace := 1.0

var _mode := "" ## "", "menu", "yesno", "number", "wait", "key"
var _count := 0 ## items in the menu being asked
var _back := 0 ## the menu's item that goes back (Escape takes it), or 0
var _hint: Callable ## says something of the number being typed, on the line at the foot
var _skippable := true
var _answer: Variant = null
var _typed := ""
var _cancellable := false
var _fixed: Array = [] ## the lines above the prompt of a number being asked
var _prompt := ""
var _token := 0
var _time := 0.0
var _letters: Array = [] ## the letter (a keycode) of each item of the menu asked
var _cursor := 0 ## the item the highlight is on (a menu), or 0 for yes and 1 for no
var _rows := 0 ## rows the menu's items run down before the next column
var _first_row := 0 ## the display line the first item is on
var _remembered := {} ## per menu title: the item it was left at


## True while a program has the display (even between its questions).
func active() -> bool:
	return overlay != null and overlay.program_open


func _process(delta: float) -> void:
	_time += delta
	if _mode == "number":
		_show_number()


## Puts up lines on the display and takes the keys until `close`.
func show(lines: Array) -> void:
	overlay.program_open = true
	overlay.program = lines
	overlay.program_cursor = Vector3i(-1, 0, 0)


func close() -> void:
	_mode = ""
	if overlay != null:
		overlay.program_open = false
		overlay.program = []
		overlay.program_cursor = Vector3i(-1, 0, 0)


## A menu, in two columns when it has more than five items: each item has a letter (see `letters`)
## shown beside it, with what the last command said (if anything) under it, and `header` lines (a list
## the choices are about) between the title and the items. Returns the item's number, from 1. The
## highlight starts where the menu was left last time. Escape takes the item `back` (the one that
## goes back or leaves), if there is one.
func menu(title: String, items: Array, said: Array = [], header: Array = [], back := 0) -> int:
	_letters = letters(items)
	var lines: Array = ["-%s-" % title]
	lines.append_array(header)
	_first_row = lines.size()
	_rows = (items.size() + 1) / 2 if items.size() > 5 else items.size()
	for row in _rows:
		var left := "%s) %s" % [char(_letters[row]), items[row]]
		if items.size() > 5 and row + _rows < items.size():
			lines.append(columns(left, "%s) %s" % [char(_letters[row + _rows]), items[row + _rows]]))
		else:
			lines.append(left)
	lines.append_array(flow(said))
	if not said.is_empty():
		AudioManager.play_refuse()
	show(lines)
	_count = items.size()
	_back = back
	_cursor = clampi(int(_remembered.get(title, 0)), 0, items.size() - 1)
	_mode = "menu"
	_place_cursor()
	await resolved
	_remembered[title] = int(_answer) - 1
	return int(_answer)


## A letter for each item, as a keycode: the first letter of its name if no earlier item has it, else
## the first letter of a later word, else any letter in it, else any left. H, J, K and L are kept
## for moving, so no item has them.
static func letters(items: Array) -> Array:
	var taken := {}
	for reserved in [KEY_H, KEY_J, KEY_K, KEY_L]:
		taken[reserved] = true
	var out: Array = []
	out.resize(items.size())
	out.fill(0)
	for pass_number in 3:
		for i in items.size():
			if out[i] != 0:
				continue
			var candidates: Array = []
			var starts := true
			for ch in str(items[i]).to_upper():
				var code := ch.unicode_at(0)
				if code < 65 or code > 90:
					starts = true
					continue
				if pass_number == 0 and candidates.is_empty() or pass_number == 1 and starts or pass_number == 2:
					candidates.append(code)
				starts = false
			for code in candidates:
				if not taken.has(code):
					out[i] = code
					taken[code] = true
					break
	for i in items.size():
		if out[i] == 0:
			for code in range(65, 91):
				if not taken.has(code):
					out[i] = code
					taken[code] = true
					break
	return out


## Where the highlight is on the display: the item's cell (a column of twenty, or the whole line).
func _place_cursor() -> void:
	if _mode == "menu":
		var two := _count > 5
		var column := _cursor / _rows if two else 0
		overlay.program_cursor = Vector3i(_first_row + _cursor % _rows, column * 20 if two else 0, 20 if two else COLUMNS)
	elif _mode == "yesno":
		overlay.program_cursor = Vector3i(overlay.program.size() - 1, 0 if _cursor == 0 else 20, 20)


func ask_yes_no(lines: Array) -> bool:
	var shown := lines.duplicate()
	shown.append(columns("Y  YES", "N  NO"))
	show(shown)
	_mode = "yesno"
	_cursor = 1 # on NO: a stray Enter does not pay
	_place_cursor()
	await resolved
	return bool(_answer)


## A whole number from the digits typed, Enter to end it; nothing typed is 0.
## Escape is 0, or -1 if the question may be given up (`cancellable`). `hint` (a function of
## the number typed so far, giving a line or "") puts a line at the foot of the display, such as
## the name of the star a number is.
func ask_number(lines: Array, prompt := "", cancellable := false, hint := Callable()) -> float:
	_cancellable = cancellable
	_hint = hint
	_fixed = lines
	_prompt = prompt
	_typed = ""
	_mode = "number"
	_show_number()
	await resolved
	return float(_answer)


## Shows `lines` and waits `seconds` (or for a key, if it may be skipped).
## With 0 seconds it only puts them up.
func say(lines: Array, seconds := 0.0, skippable := true) -> void:
	show(lines)
	if seconds <= 0.0:
		return
	await wait(seconds, skippable)


## A wait that a key may cut short.
func wait(seconds: float, skippable := true) -> void:
	_mode = "wait"
	_skippable = skippable
	_token += 1
	var mine := _token
	get_tree().create_timer(maxf(seconds * pace, 0.001)).timeout.connect(_wait_over.bind(mine))
	await resolved
	_mode = ""


func _wait_over(token: int) -> void:
	if _mode == "wait" and _token == token:
		_finish(null)


## Waits for any key; returns its keycode.
func any_key(lines: Array) -> int:
	show(lines)
	_mode = "key"
	await resolved
	return int(_answer)


## Called by the flight for every key while `active()`. Returns whether it took it.
func handle_key(key: InputEventKey) -> bool:
	if not active() or not key.pressed:
		return active()
	key_pressed.emit(key.keycode)
	if key.echo:
		return true
	AudioManager.play_key()
	match _mode:
		"menu":
			var chosen := _menu_key(key)
			if chosen > 0:
				AudioManager.play_select()
				_finish(chosen)
		"yesno":
			match key.keycode:
				KEY_Y:
					_finish(true)
				KEY_N, KEY_ESCAPE:
					_finish(false)
				KEY_LEFT, KEY_RIGHT, KEY_TAB, KEY_HOME, KEY_END:
					_cursor = {KEY_LEFT: 0, KEY_HOME: 0, KEY_RIGHT: 1, KEY_END: 1}.get(key.keycode, 1 - _cursor)
					_place_cursor()
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
					_finish(_cursor == 0)
		"number":
			var number := _digit(key)
			if number >= 0 and _typed.length() < 6:
				_typed += str(number)
				typed_changed.emit(int(_typed))
			elif key.keycode == KEY_BACKSPACE:
				_typed = _typed.left(maxi(_typed.length() - 1, 0))
				typed_changed.emit(int(_typed))
			elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
				_finish(float(_typed) if _typed != "" else 0.0)
			elif key.keycode == KEY_ESCAPE:
				_finish(-1.0 if _cancellable else 0.0)
		"wait":
			if _skippable:
				_finish(null)
		"key":
			_finish(key.keycode)
	return true


## What a key does in a menu: the item it takes (from 1), or 0 if it only moves the highlight or is
## nothing. The arrows, Tab, Home, End and the page keys move; Enter and Space take the highlighted
## item; a letter or a digit takes its own.
func _menu_key(key: InputEventKey) -> int:
	var step := 0
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			return _cursor + 1
		KEY_ESCAPE:
			return _back
		KEY_DOWN, KEY_TAB:
			step = 1
		KEY_UP:
			step = -1
		KEY_RIGHT:
			if _count > 5 and _cursor + _rows < _count:
				step = _rows
		KEY_LEFT:
			if _count > 5 and _cursor - _rows >= 0:
				step = -_rows
		KEY_HOME, KEY_PAGEUP:
			_cursor = 0
			_place_cursor()
		KEY_END, KEY_PAGEDOWN:
			_cursor = _count - 1
			_place_cursor()
		_:
			var number := _digit(key)
			if number >= 1 and number <= _count:
				return number
			var at := _letters.find(key.keycode)
			return at + 1 if at >= 0 else 0
	if step != 0:
		_cursor = posmod(_cursor + step, _count)
		_place_cursor()
	return 0


## A number put into the one being asked, as if typed (a click on a map).
func type_number(value: int) -> void:
	if _mode != "number":
		return
	_typed = str(value)
	typed_changed.emit(value)
	AudioManager.play_select()


func _finish(value: Variant) -> void:
	_answer = value
	_mode = ""
	resolved.emit()


func _digit(key: InputEventKey) -> int:
	if key.unicode >= 48 and key.unicode <= 57:
		return key.unicode - 48
	if key.keycode >= KEY_0 and key.keycode <= KEY_9:
		return key.keycode - KEY_0
	if key.keycode >= KEY_KP_0 and key.keycode <= KEY_KP_9:
		return key.keycode - KEY_KP_0
	return -1


func _show_number() -> void:
	var lines := _fixed.duplicate()
	# the prompt wraps at the forty columns, and what is typed goes on the line it
	# fits, or the next: a long question and four digits would run off the display
	var asked := flow([_prompt.strip_edges()])
	var last: String = asked.pop_back() if not asked.is_empty() else ""
	var typed := (" " if last != "" else "") + _typed
	if last.length() + typed.length() + 1 > COLUMNS:
		asked.append(last)
		last = _typed
	else:
		last += typed
	asked.append(last + ("_" if int(_time * 2.0) % 2 == 0 else " "))
	lines.append_array(asked)
	if _hint.is_valid():
		var note: String = _hint.call(int(_typed) if _typed != "" else 0)
		if note != "":
			lines.append(note)
	show(lines)


## Text the original broke into narrow lines, run together and broken again at the
## forty columns; a blank line is a new paragraph. (The pages the programs get
## from the rules were written for a narrow window.)
static func flow(lines: Array) -> Array:
	var out: Array = []
	var paragraph := ""
	for line in lines:
		if str(line).strip_edges() == "":
			if paragraph != "":
				out.append_array(BlockFont.wrap(paragraph, 1.0, COLUMNS * BlockFont.ADVANCE))
				paragraph = ""
			if not out.is_empty() and out.back() != "":
				out.append("")
		else:
			paragraph = str(line).strip_edges() if paragraph == "" else "%s %s" % [paragraph, str(line).strip_edges()]
	if paragraph != "":
		out.append_array(BlockFont.wrap(paragraph, 1.0, COLUMNS * BlockFont.ADVANCE))
	if not out.is_empty() and out.back() == "":
		out.pop_back()
	return out


## Two columns on the forty: `right` starts at the twenty-first.
static func columns(left: String, right: String, width := 20) -> String:
	return left.rpad(width).left(width) + right
