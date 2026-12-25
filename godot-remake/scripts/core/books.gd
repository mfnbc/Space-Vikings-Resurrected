extends RefCounted
## A book is what one party in career.gd goes by: by planet, the newest word it has on each place there, by the place's number; and last, for
## home, on each band whether it roams. A party writes in its book what it sees. When two meet each keeps, of all the other's book tells,
## what is newer than his own. Nothing else changes a book, so it may tell what is no longer so, and nobody sets it right from afar.

## A word on a place: when it was seen, who held it, the most it can yield, and its people. A word on a band: when, and whether it roams.
enum { WHEN, HOLDER, LIVING, PEOPLE }
const ROAMS := 1
const DAY := 1000000  ## words in a season, at most: a later one of the same season is newer too


static func blank(parts: int) -> Array:
	return range(parts).map(func(_at: int) -> Dictionary: return {})


## A part never changes once it is in a book: whoever learns something gets another part. So books may share parts, and a copy costs nothing.
static func copy(book: Array) -> Array:
	return book.duplicate()


static func write(book: Array, at: int, what: int, word: Array) -> void:
	book[at] = book[at].duplicate()
	book[at][what] = word


## One hears all the other knows.
static func read(book: Array, other: Array) -> void:
	for at in book.size():
		if not is_same(book[at], other[at]):
			book[at] = _newest(book[at], other[at])


## Both hear what the other knows, or knew, if that is what he tells. They then have the same parts, where neither has heard more since.
static func meet(one: Array, other: Array, one_tells: Array = one, other_tells: Array = other) -> void:
	for at in one.size():
		var mine: Dictionary = one[at]
		var his: Dictionary = other[at]
		if not is_same(mine, other_tells[at]):
			one[at] = _newest(mine, other_tells[at])
		if is_same(mine, one_tells[at]) and is_same(his, other_tells[at]):
			other[at] = one[at]
		elif not is_same(his, one_tells[at]):
			other[at] = _newest(his, one_tells[at])


static func _newest(mine: Dictionary, his: Dictionary) -> Dictionary:
	var all := mine
	var older := 0  # of his words
	for what: int in his:
		if what not in mine or mine[what][WHEN] < his[what][WHEN]:
			if is_same(all, mine):
				all = mine.duplicate()
			all[what] = his[what]
		elif mine[what][WHEN] > his[what][WHEN]:
			older += 1
	return his if older == 0 and all.size() == his.size() else all
