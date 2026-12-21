extends RefCounted
## Small reader and builder for game/tables/odds.json.
##
## The table is the coarse reference in docs/PLAY-GUIDE.md. Its cells come
## from game/fight/odds.gd through tools/make_odds_table.py; tests compare the
## stored table with build_cells() so the table cannot drift from the code.

const Odds := preload("res://fight/odds.gd")

const TABLE_PATH := "res://tables/odds.json"
const MOVES_PATH := "res://fight/moves.json"
const MOVE_KINDS := ["press", "hold", "give_ground"]
const POSTURES := ["press", "hold", "give_ground"]
const SOURCE := "game/fight/odds.gd"
const GENERATOR := "tools/make_odds_table.py"


static func load_table(path := TABLE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


static func read_cell(table: Dictionary, move_kind: String, posture: String) -> Dictionary:
	var raw_cells: Variant = table.get("cells", null)
	if typeof(raw_cells) != TYPE_DICTIONARY:
		return {}
	var raw_row: Variant = (raw_cells as Dictionary).get(move_kind, null)
	if typeof(raw_row) != TYPE_DICTIONARY:
		return {}
	var raw_cell: Variant = (raw_row as Dictionary).get(posture, null)
	if typeof(raw_cell) != TYPE_DICTIONARY:
		return {}
	var cell: Dictionary = raw_cell
	if not cell.has("land") or not cell.has("block"):
		return {}
	var land := int(cell.get("land", 0))
	var block := int(cell.get("block", 0))
	if land < 0 or land > 100 or block < 0 or block > 100:
		return {}
	return {"land": land, "block": block}


static func build_cells(moves_doc: Dictionary = {}) -> Dictionary:
	var doc := moves_doc if not moves_doc.is_empty() else _moves_doc()
	var rules := _dict_or_empty(doc.get("rules", {}))
	var entries: Array = []
	var raw_moves: Variant = doc.get("moves", [])
	if typeof(raw_moves) == TYPE_ARRAY:
		entries = raw_moves
	var defs_by_id := {}
	var first_by_kind := {}
	for raw: Variant in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var mid := String(entry.get("id", ""))
		if not mid.is_empty():
			defs_by_id[mid] = entry
		var kind := String(entry.get("kind", ""))
		if not kind.is_empty() and not first_by_kind.has(kind):
			first_by_kind[kind] = entry
	var cells := {}
	for kind: String in MOVE_KINDS:
		var row: Dictionary = {}
		var def: Dictionary = _dict_or_empty(first_by_kind.get(kind, {}))
		if def.is_empty():
			continue
		var info := table_move_info(def)
		for posture: String in POSTURES:
			var pct: Dictionary = Odds.preview(
				info,
				_baseline_attacker(),
				_baseline_opponent(),
				_baseline_state(rules, defs_by_id, kind, posture)
			)
			row[posture] = {
				"land": int(pct.get("land", 0)),
				"block": int(pct.get("block", 0)),
			}
		cells[kind] = row
	return cells


## One baseline odds result with carried items. It uses the same baseline as the
## manual table and calls Odds.preview, never a second formula. Item ids are
## deduplicated the way a fight setup deduplicates carried items.
static func baseline_preview(item_ids: Array, move_kind := "press", posture := "press") -> Dictionary:
	var doc := _moves_doc()
	if doc.is_empty():
		return {}
	var rules := _dict_or_empty(doc.get("rules", {}))
	var defs_by_id := {}
	var first_by_kind := {}
	var raw_moves: Variant = doc.get("moves", [])
	if typeof(raw_moves) == TYPE_ARRAY:
		for raw: Variant in raw_moves:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			var mid := String(entry.get("id", ""))
			if not mid.is_empty():
				defs_by_id[mid] = entry
			var kind := String(entry.get("kind", ""))
			if not kind.is_empty() and not first_by_kind.has(kind):
				first_by_kind[kind] = entry
	var def: Dictionary = _dict_or_empty(first_by_kind.get(move_kind, {}))
	if def.is_empty():
		return {}
	var attacker := _baseline_attacker()
	var held: Array = []
	for raw: Variant in item_ids:
		var item_id := String(raw)
		if item_id.is_empty() or held.has(item_id):
			continue
		held.append(item_id)
	attacker["items"] = held
	var info := table_move_info(def)
	return Odds.preview(
		info,
		attacker,
		_baseline_opponent(),
		_baseline_state(rules, defs_by_id, move_kind, posture)
	)


static func build_doc() -> Dictionary:
	var doc := _moves_doc()
	var rules := _dict_or_empty(doc.get("rules", {}))
	var first_move_ids := {}
	var raw_moves: Variant = doc.get("moves", [])
	if typeof(raw_moves) == TYPE_ARRAY:
		for raw: Variant in raw_moves:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			var kind := String(entry.get("kind", ""))
			if not first_move_ids.has(kind):
				first_move_ids[kind] = String(entry.get("id", ""))
	return {
		"note": (
			"Coarse odds table for the manual. Each cell is percent to land / percent to block"
			+ " for the first move of that kind against that posture. Lines follow moves.json."
			+ " Generate with tools/make_odds_table.py; do not edit values by hand."
		),
		"source": SOURCE,
		"generator": GENERATOR,
		"baseline": (
			"close distance, fresh fighters with no item, skill or progress bonus,"
			+ " no environment change, opponent in a wind-up"
		),
		"move_kinds": MOVE_KINDS.duplicate(),
		"postures": POSTURES.duplicate(),
		"moves": first_move_ids,
		"cells": build_cells(doc),
	}


## Action info for a table move definition, matching the shape fight.gd uses.
static func table_move_info(def: Dictionary, skill_level := 0) -> Dictionary:
	var mid := String(def.get("id", ""))
	var effect := String(def.get("effect", "strike"))
	var accuracy := int(def.get("accuracy", 0))
	var mods := {"hit": accuracy, "block": 0, "parry": 0}
	if effect == "guard":
		mods = {"hit": 0, "block": 10, "parry": 8}
	var reach := int(def.get("reach", 0))
	var aim := String(def.get("aim", "head"))
	return {
		"kind": "guard" if effect == "guard" else "attack",
		"category": "table",
		"move":
		{
			"id": "table:" + mid,
			"table_id": mid,
			"kind": String(def.get("kind", "")),
			"parts":
			{
				"line": "high" if aim == "head" else "low",
				"angle": "straight",
				"distance": "close",
				"ground": "planted",
				"when": "during",
				"weight": "normal",
				"link": "reset",
				"category": "table",
			},
			"effect": effect,
			"reach": reach,
		},
		"effect": effect,
		"skill": "fight hand to hand",
		"skill_level": skill_level,
		"reach": reach,
		"mods": mods,
		"label": String(def.get("name", mid)),
	}


static func _moves_doc() -> Dictionary:
	if not FileAccess.file_exists(MOVES_PATH):
		return {}
	var text := FileAccess.get_file_as_string(MOVES_PATH)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


static func _baseline_attacker() -> Dictionary:
	return {
		"id": "you",
		"stamina": 5,
		"items": [],
		"used_items": [],
		"stance": "normal",
		"guard_defence": 0,
		"read_edge": 0,
		"read_against": "",
		"last_move": {},
		"phase": "idle",
		"phase_start": 0,
		"phase_end": 0,
		"move": {},
		"ring_choice": "",
		"ring_late": false,
		"ring_chosen_clock": -1,
		"move_started": -1,
	}


static func _baseline_opponent() -> Dictionary:
	return {
		"id": "opponent",
		"stamina": 5,
		"items": [],
		"used_items": [],
		"stance": "normal",
		"guard_defence": 0,
		"read_edge": 0,
		"read_against": "",
		"last_move": {},
		"phase": "windup",
		"phase_start": 0,
		"phase_end": 1,
		"move": {},
		"ring_choice": "",
		"ring_late": false,
		"ring_chosen_clock": -1,
		"move_started": -1,
	}


static func _baseline_state(
	rules: Dictionary, defs_by_id: Dictionary, move_kind: String, posture: String
) -> Dictionary:
	return {
		"band": "close",
		"distance": 0,
		"env": {"hit": 0, "block": 0, "parry": 0},
		"env_tags": [],
		"progress_striking": 0,
		"progress_guarding": 0,
		"reading_bonus": 0,
		"creature_mode": false,
		"clock": 0,
		"rules": rules,
		"table_defs": defs_by_id,
		"own_ring": move_kind,
		"posture": posture,
	}


static func _dict_or_empty(raw: Variant) -> Dictionary:
	if typeof(raw) == TYPE_DICTIONARY:
		return raw
	return {}
