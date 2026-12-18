extends RefCounted
## The player's own plain discoveries view and the `discoveries` command text.
##
## Everything here is built from the viewing player's own character and the
## wild creature kinds loaded from game/world/creatures.json. One plain line
## names each discovered kind and what the character has done with it, and one
## line lists every kind still unknown. The caller passes only the viewing
## player's character, so another player's discoveries can never appear.

const Discoveries := preload("res://progress/discoveries.gd")

const MET_WORD := "met"
const BEATEN_WORD := "beaten"
const BOTH_WORDS := "met and beaten"
const UNKNOWN_PREFIX := "Still unknown: "
const UNKNOWN_NONE := "none"


static func build(character: Dictionary, kinds: Array) -> Dictionary:
	var state: Dictionary = Discoveries.state_of(character)
	var rows: Array = []
	var unknown: Array = []
	var lines: Array = []
	for raw_kind: Variant in kinds:
		if typeof(raw_kind) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw_kind
		var kind_id := String(entry.get("id", ""))
		if kind_id.is_empty():
			continue
		var name := String(entry.get("name", kind_id))
		var row_state: Dictionary = state.get(kind_id, {})
		var seen := bool(row_state.get("seen", false))
		var beaten := bool(row_state.get("beaten", false))
		if not seen and not beaten:
			unknown.append(name)
			continue
		var words := MET_WORD
		if seen and beaten:
			words = BOTH_WORDS
		elif beaten:
			words = BEATEN_WORD
		var line := "%s: %s." % [name, words]
		(
			rows
			. append(
				{
					"kind": kind_id,
					"name": name,
					"seen": seen,
					"beaten": beaten,
					"line": line,
				}
			)
		)
		lines.append(line)
	var unknown_text := UNKNOWN_NONE
	if not unknown.is_empty():
		unknown_text = ", ".join(PackedStringArray(unknown))
	lines.append(UNKNOWN_PREFIX + unknown_text + ".")
	return {
		"rows": rows,
		"unknown": unknown,
		"lines": lines,
		"text": "\n".join(PackedStringArray(lines)),
	}
