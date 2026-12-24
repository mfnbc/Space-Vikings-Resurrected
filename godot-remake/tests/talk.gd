extends Node
## What the terminal games share: questions and answers a line at a time.

const NEWLINE := 10
const WIDE := 80

## Each thing in a line, told the first time it matters.
var _texts := {}
var _explained := {}
var _left := false


## Everything a game says goes through here. Once the person has quit there is nothing more to say.
func _say(text: String) -> void:
	for line in text.split("\n") if not _left else PackedStringArray():
		while line.length() > WIDE:
			var cut := line.rfind(" ", WIDE)
			_put(line.left(cut))
			line = "    " + line.substr(cut + 1)
		_put(line)


func _put(line: String) -> void:
	print(line)


## The next line of input. At "q" or the end of the input the game is left.
func _line(question: String) -> String:
	if _left:
		return ""
	_say(question)
	return _read()


func _read() -> String:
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


## Asks until a whole number in the range comes; Enter is `usual`.
func _ask(question: String, least: int, most: int, usual: int) -> int:
	while not _left:
		var said := _line("%s [Enter: %d]" % [question, usual])
		if said.is_empty() or _left:
			break
		if said.is_valid_int() and said.to_int() >= least and said.to_int() <= most:
			return said.to_int()
		_say("A whole number from %d to %d, please." % [least, most])
	return usual


func _explain(what: String) -> void:
	if not _explained.has(what) and not _left:
		_say("  (%s)" % _texts[what])
	_explained[what] = true
