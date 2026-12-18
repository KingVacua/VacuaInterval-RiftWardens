extends RefCounted
## Server-owned talk and the town board.
##
## Speech reaches only online players within TALK_DISTANCE tiles on the same
## map, measured as the sum of the x and y gaps. A line is plain text with
## control characters stripped; it is refused when blank or longer than
## LINE_MAX. The server signs the sender name and never reads one from a client.
##
## The board holds at most BOARD_MAX plain notices at BOARD_TILE, each at most
## BOARD_LINE_MAX characters. The server clears the board at BOARD_CLEAR_HOUR
## each day and keeps it at all other hours. Only the configured owner may add
## or remove a notice; any player may read it.

const TALK_DISTANCE := 4
const LINE_MAX := 140
const BOARD_TILE := Vector2i(18, 14)
const BOARD_MAX := 5
const BOARD_LINE_MAX := 140
const BOARD_CLEAR_HOUR := 6
const OWNER_ONLY_LINE := "only the owner can add or remove a notice"
const NO_BOARD_LINE := "no board here"
const SAY_BLANK_LINE := "a line cannot be blank"
const SAY_LONG_LINE := "a line can have at most 140 characters"
const BOARD_BLANK_LINE := "a notice cannot be blank"
const BOARD_LONG_LINE := "a notice can have at most 140 characters"
const BOARD_FULL_LINE := "the board is full"
const NO_NOTICE_LINE := "no such notice"
const SERVER_OWNS_BOARD := "the server holds the board"

## Plain notice text, in the order the owner added it.
var notices: Array = []
var _minute_index := 0


## Starts the board at the server start minute. It starts empty.
func setup(total_minutes: int) -> void:
	_minute_index = total_minutes
	notices = []


## Moves the board clock forward to a total minute from day 1, 00:00. Returns
## true when the clear hour passed and notices were removed.
func advance(total_minutes: int) -> bool:
	if total_minutes < _minute_index:
		_minute_index = total_minutes
		return false
	var changed := false
	while _minute_index < total_minutes:
		_minute_index += 1
		if _minute_index % 1440 == BOARD_CLEAR_HOUR * 60 and not notices.is_empty():
			notices.clear()
			changed = true
	return changed


## The small board state the server sends when it changes or a player reads it.
func state() -> Dictionary:
	return {
		"tile": {"x": BOARD_TILE.x, "y": BOARD_TILE.y},
		"notices": notices.duplicate(),
	}


## Strips control characters, Unicode line and paragraph separators, bidi and
## zero-width format marks, and box-drawing or block-element characters, then
## trims the edges. The caller checks blank and length after this, so an unsafe
## only line becomes blank and is refused.
func clean_text(raw: String) -> String:
	var kept := ""
	for i in raw.length():
		var code := raw.unicode_at(i)
		if code < 0x20 or (code >= 0x7F and code <= 0x9F):
			continue
		if (
			code == 0x061C
			or (code >= 0x200B and code <= 0x200F)
			or (code >= 0x2028 and code <= 0x202E)
			or (code >= 0x2060 and code <= 0x2069)
			or (code >= 0x2500 and code <= 0x259F)
			or code == 0xFEFF
		):
			continue
		kept += raw[i]
	return kept.strip_edges()
