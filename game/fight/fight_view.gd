extends Control
## The real-time fight scene. It shows the picture made by FightDraw from the
## server's state, the clock, the tells, the percents, the log, the pick cards
## and the buttons. A button that cannot work is greyed out with its reason in
## one line.
##
## The scene never rolls, never adds a bonus and never decides a result. It
## sends only a pick id, a move id with its parts, a timed press or a tick.

signal picked(id: String)
signal moved(id: String, parts: Dictionary)
signal ring_chosen(choice: String)
signal pressed
signal ticked
signal closed

const FightDraw := preload("res://fight/fight_draw.gd")
const UiStyle := preload("res://controls/ui_style.gd")

var state: Dictionary = {}
## The lines the server sent with the last action, and its last refusal line.
var server_lines: Array = []
var refusal_line := ""
## Display and graphics settings applied to this fight. Defaults keep old look.
var colorblind_safe := false
var shadows_level := "high"
var effects_level := "high"
var reduce_motion := false
var texture_filter_level := "linear"
var _ui_values: Dictionary = {}
var _timer: Timer

@onready var _picture: TextureRect = $Picture
@onready var _title: Label = $Panel/Margin/Rows/Title
@onready var _status: Label = $Panel/Margin/Rows/Status
@onready var _result: Label = $Panel/Margin/Rows/Result
@onready var _odds: Label = $Panel/Margin/Rows/Odds
@onready var _notice: Label = $Panel/Margin/Rows/Notice
@onready var _log: Label = $Panel/Margin/Rows/Scroll/Log
@onready var _moves: GridContainer = $Panel/Margin/Rows/Moves
@onready var _buttons: GridContainer = $Panel/Margin/Rows/Buttons
@onready var _back: Button = $Panel/Margin/Rows/Back


func _ready() -> void:
	_back.pressed.connect(func() -> void: closed.emit())
	_timer = Timer.new()
	_timer.wait_time = 0.2
	_timer.autostart = false
	_timer.timeout.connect(_on_tick)
	add_child(_timer)


func apply_visual_settings(values: Dictionary) -> void:
	_ui_values = values.duplicate(true)
	colorblind_safe = bool(values.get("colorblind_safe", false))
	shadows_level = String(values.get("shadows", "high"))
	effects_level = String(values.get("effects", "high"))
	reduce_motion = bool(values.get("reduce_motion", false))
	texture_filter_level = String(values.get("texture_filter", "linear"))
	var filter_mode := (
		CanvasItem.TEXTURE_FILTER_NEAREST
		if texture_filter_level == "nearest"
		else CanvasItem.TEXTURE_FILTER_LINEAR
	)
	texture_filter = filter_mode
	if _picture != null:
		_picture.texture_filter = filter_mode
	if is_node_ready() and not state.is_empty():
		show_state(state, server_lines, refusal_line)


func _on_tick() -> void:
	if state.is_empty() or bool(state.get("finished", false)):
		_timer.stop()
		return
	ticked.emit()


## Shows one state from Fight.state_for. The server sends this state.
## `lines` are the server lines from the last action and `refused` is the
## server's last refusal line. Both are shown as sent; the view decides nothing.
func show_state(new_state: Dictionary, lines: Array = [], refused: String = "") -> void:
	state = new_state
	server_lines = []
	for raw: Variant in lines:
		if typeof(raw) == TYPE_STRING:
			server_lines.append(String(raw))
	refusal_line = refused
	if not is_node_ready():
		return
	var draw := FightDraw.new()
	draw.colorblind = colorblind_safe
	draw.shadows_level = shadows_level
	draw.effects_level = effects_level
	draw.reduce_motion = reduce_motion
	_picture.texture_filter = (
		CanvasItem.TEXTURE_FILTER_NEAREST
		if texture_filter_level == "nearest"
		else CanvasItem.TEXTURE_FILTER_LINEAR
	)
	_picture.texture = ImageTexture.create_from_image(draw.render(state))
	_title.text = "PLACEHOLDER: Fight"
	var left: Dictionary = state.get("fighters", {}).get("left", {})
	var right: Dictionary = state.get("fighters", {}).get("right", {})
	_status.text = _status_text(state, left, right)
	_result.text = _result_text(state)
	if _odds != null:
		_odds.text = odds_preview_text(state)
	if _notice != null:
		_notice.text = refusal_line
	_log.text = _log_text(state)
	_back.visible = true
	_back.text = "Leave fight"
	_clear_buttons()
	_add_offer_buttons()
	_add_ring_buttons()
	_add_action_buttons()
	_add_parry_button()
	if not _ui_values.is_empty():
		UiStyle.apply_tree(self, _ui_values)
	if _timer != null:
		if bool(state.get("finished", false)):
			_timer.stop()
		else:
			_timer.start()


## Closes the fight view when the server ends the fight (for example when the
## other player disconnects). It stops the tick timer and clears the old
## state so the town view can show the server line without further ticks.
func close_view() -> void:
	if _timer != null:
		_timer.stop()
	state = {}
	server_lines = []
	refusal_line = ""


## Shows one server view message for an online fight. The message holds the
## server fight state, the lines from the last server action and any refusal
## line. The view only draws what the server sent.
func show_server_message(message: Dictionary) -> void:
	var fight: Dictionary = {}
	var raw_fight: Variant = message.get("fight", null)
	if typeof(raw_fight) == TYPE_DICTIONARY:
		fight = raw_fight
	elif message.has("fighters"):
		fight = message
	var lines: Array = []
	var raw_lines: Variant = message.get("fight_lines", null)
	if typeof(raw_lines) == TYPE_ARRAY:
		for entry: Variant in raw_lines:
			if typeof(entry) == TYPE_STRING:
				lines.append(String(entry))
	var result_line := String(message.get("result_line", ""))
	if not result_line.is_empty():
		lines.append(result_line)
	var refused := String(message.get("refused", ""))
	show_state(fight, lines, refused)


func _log_text(state_now: Dictionary) -> String:
	var lines: Array = []
	for raw: Variant in state_now.get("log", []):
		if typeof(raw) == TYPE_STRING:
			lines.append(String(raw))
	for raw: Variant in server_lines:
		var line := String(raw)
		if not line.is_empty() and not lines.has(line):
			lines.append(line)
	return "\n".join(PackedStringArray(lines))


func notice_text() -> String:
	return refusal_line


func _add_button(text: String, disabled: bool, callback: Callable) -> void:
	var node := Button.new()
	node.text = text
	node.disabled = disabled
	node.custom_minimum_size = Vector2(0, 34)
	node.add_theme_font_size_override("font_size", 11)
	node.alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.pressed.connect(callback)
	_buttons.add_child(node)


func _add_move_button(
	text: String, disabled: bool, tip: String, callback: Callable
) -> void:
	var node := Button.new()
	node.text = text
	node.tooltip_text = tip
	node.disabled = disabled
	node.custom_minimum_size = Vector2(0, 26)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.add_theme_font_size_override("font_size", 10)
	node.alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.clip_text = false
	node.pressed.connect(callback)
	_moves.add_child(node)


func _add_offer_buttons() -> void:
	var picks: Dictionary = state.get("picks", {})
	if String(picks.get("stage", "")).is_empty():
		return
	for card: Dictionary in picks.get("offers", []):
		var disabled := bool(card.get("disabled", false))
		var percent_line := String(card.get("percent_line", ""))
		if percent_line.is_empty():
			var pct: Dictionary = card.get("percents", {})
			if not pct.is_empty():
				percent_line = (
					"Hit %d%%, block %d%%, parry %d%%"
					% [
						int(pct.get("hit", 0)),
						int(pct.get("block", 0)),
						int(pct.get("parry", 0)),
					]
				)
		var text := (
			"%s [%s]\n%s"
			% [
				String(card.get("category_name", card.get("category", ""))),
				String(card.get("label", "")).trim_prefix("PLACEHOLDER: "),
				percent_line,
			]
		)
		if disabled:
			text += " - " + String(card.get("reason", ""))
		else:
			text += (
				" | W%d A%d R%d ST%d"
				% [
					int(card.get("windup", 0)),
					int(card.get("active", 0)),
					int(card.get("recovery", 0)),
					int(card.get("stamina", 0)),
				]
			)
		var move_id := String(card.get("id", ""))
		_add_button(text, disabled, func() -> void: picked.emit(move_id))


func _add_ring_buttons() -> void:
	var ring: Dictionary = state.get("ring", {})
	var choices: Array = ring.get("choices", [])
	if choices.is_empty() or bool(state.get("finished", false)):
		return
	var current := String(ring.get("choice", ""))
	for raw: Variant in choices:
		var choice := String(raw)
		var label := "Ring: " + choice.replace("_", " ").capitalize()
		if choice == current:
			label += " (chosen)"
		_add_button(label, choice == current, func() -> void: ring_chosen.emit(choice))


func _add_action_buttons() -> void:
	for button: Dictionary in state.get("buttons", []):
		var label := String(button.get("label", ""))
		var reason := String(button.get("reason", ""))
		var disabled := bool(button.get("disabled", false))
		var action_id := String(button.get("id", ""))
		var parts: Dictionary = button.get("parts", {})
		if action_id.begins_with("table:"):
			var pct: Dictionary = button.get("percents", {})
			if pct.is_empty():
				pct = state.get("percent", {})
			var short_label := label.trim_prefix("PLACEHOLDER: ")
			var text := (
				"%s H%d B%d"
				% [short_label, int(pct.get("hit", 0)), int(pct.get("block", 0))]
			)
			if disabled and not reason.is_empty():
				text += " - " + reason
			var tip := String(button.get("line", ""))
			if tip.is_empty():
				tip = String(button.get("percent_line", ""))
			_add_move_button(
				text, disabled, tip, func() -> void: _emit_move(action_id, parts)
			)
			continue
		var text := label
		if disabled and not reason.is_empty():
			text += " - " + reason
		if (
			button.has("percent_line") and String(button.get("category", "")) != ""
			or button.has("percent_line")
		):
			text += (
				"\n"
				+ String(button.get("percent_line", ""))
				+ " | "
				+ String(button.get("link_line", ""))
			)
		_add_button(text, disabled, func() -> void: _emit_move(action_id, parts))


func _emit_move(action_id: String, parts: Dictionary) -> void:
	moved.emit(action_id, parts)


func _add_parry_button() -> void:
	var parry: Dictionary = state.get("parry", {})
	if not bool(parry.get("windup", false)) or bool(state.get("finished", false)):
		return
	var clock := int(state.get("clock", 0))
	var open := int(parry.get("open", -1))
	var close := int(parry.get("close", -1))
	var ready := bool(parry.get("ready", false))
	var text := "Parry (press in window %d-%d)" % [open, close]
	var disabled := ready or clock < open or clock > close
	if ready:
		text += " - parry ready"
	elif clock < open:
		text += " - too early"
	elif clock > close:
		text += " - too late"
	_add_button(text, disabled, func() -> void: pressed.emit())


## Uses the numbered fight choice (1 to 10). During a pick it picks that offer.
## Otherwise it starts the matching table move. A disabled choice is ignored.
func trigger_number(number: int) -> bool:
	if number < 1 or state.is_empty() or bool(state.get("finished", false)):
		return false
	var picks: Dictionary = state.get("picks", {})
	if not String(picks.get("stage", "")).is_empty():
		var offers: Array = picks.get("offers", [])
		if number > offers.size():
			return false
		var raw_card: Variant = offers[number - 1]
		if typeof(raw_card) != TYPE_DICTIONARY:
			return false
		var card: Dictionary = raw_card
		if bool(card.get("disabled", false)):
			return false
		var pick_id := String(card.get("id", ""))
		if pick_id.is_empty():
			return false
		picked.emit(pick_id)
		return true
	var wanted := "m" + str(number)
	for raw_button: Variant in state.get("buttons", []):
		if typeof(raw_button) != TYPE_DICTIONARY:
			continue
		var button: Dictionary = raw_button
		var action_id := String(button.get("id", ""))
		if not action_id.begins_with("table:"):
			continue
		var short_id := action_id.trim_prefix("table:")
		if short_id != wanted and short_id.trim_prefix("m") != str(number):
			continue
		if bool(button.get("disabled", false)):
			return false
		var raw_parts: Variant = button.get("parts", {})
		var parts: Dictionary = raw_parts if typeof(raw_parts) == TYPE_DICTIONARY else {}
		moved.emit(action_id, parts)
		return true
	if _moves != null and number <= _moves.get_child_count():
		var child := _moves.get_child(number - 1)
		if child is Button and not (child as Button).disabled:
			(child as Button).pressed.emit()
			return true
	return false


func try_parry() -> bool:
	if state.is_empty() or bool(state.get("finished", false)):
		return false
	var parry: Dictionary = state.get("parry", {})
	if not bool(parry.get("windup", false)):
		return false
	pressed.emit()
	return true


func button_texts() -> Array:
	var out: Array = []
	for child: Node in _buttons.get_children():
		var button := child as Button
		if button != null:
			out.append(button.text)
	out.append_array(move_button_texts())
	return out


func move_button_texts() -> Array:
	var out: Array = []
	for child: Node in _moves.get_children():
		var button := child as Button
		if button != null:
			out.append(button.text)
	return out


func log_text() -> String:
	return _log.text


func odds_text() -> String:
	if _odds == null:
		return ""
	return _odds.text


## The hit and block percent pair the view shows. It reads the server state
## and keeps no clock copy and no number of its own.
func shown_percent() -> Dictionary:
	var pct: Variant = state.get("percent", {})
	if typeof(pct) != TYPE_DICTIONARY:
		return {}
	return pct


## Reads the server's odds preview and writes the fight odds lines. The view
## adds no number and no formula: every percent comes from game/fight/odds.gd
## through the server state.
static func odds_preview_text(state_now: Dictionary) -> String:
	var raw: Variant = state_now.get("odds_preview", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return ""
	var preview: Dictionary = raw
	var raw_entries: Variant = preview.get("postures", [])
	if typeof(raw_entries) != TYPE_ARRAY or (raw_entries as Array).is_empty():
		return ""
	var entries: Array = raw_entries
	var choice_name := String(
		preview.get("choice_name", preview.get("choice", ""))
	).trim_prefix("PLACEHOLDER: ")
	var kind_label := String(preview.get("choice_kind", "")).replace("_", " ")
	var label := choice_name
	if not kind_label.is_empty():
		label += " (" + kind_label + ")"
	var tell := String(preview.get("tell", ""))
	var hidden := bool(preview.get("hidden", false))
	var lines: Array = []
	if hidden:
		var raw_range: Variant = preview.get("range", {})
		var range: Dictionary = raw_range if typeof(raw_range) == TYPE_DICTIONARY else {}
		var mark := String(preview.get("mark", "set"))
		var head := (
			"PLACEHOLDER: Odds preview: %s. Opponent intent hidden: %s of allowed postures"
			% [label, mark]
		)
		if not range.is_empty():
			head += (
				" (range land %d-%d%%, block %d-%d%%)"
				% [
					int(range.get("land_min", 0)),
					int(range.get("land_max", 0)),
					int(range.get("block_min", 0)),
					int(range.get("block_max", 0)),
				]
			)
		if not tell.is_empty():
			head += " from tell " + tell
		lines.append(head + ".")
		for raw_entry: Variant in entries:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			var posture := String(
				entry.get("posture_label", entry.get("posture", ""))
			).replace("_", " ")
			lines.append(
				"- %s: land %d%%, block %d%%"
				% [posture, int(entry.get("land", 0)), int(entry.get("block", 0))]
			)
	else:
		for raw_entry: Variant in entries:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			var posture := String(
				entry.get("posture_label", entry.get("posture", ""))
			).replace("_", " ")
			var tell_part := "" if tell.is_empty() else " (tell " + tell + ")"
			lines.append(
				(
					"PLACEHOLDER: Odds preview: %s vs %s%s: land %d%%, block %d%%."
					% [
						label,
						posture,
						tell_part,
						int(entry.get("land", 0)),
						int(entry.get("block", 0)),
					]
				)
			)
	var triangle := String(preview.get("triangle", ""))
	if not triangle.is_empty():
		lines.append("PLACEHOLDER: Posture triangle: " + triangle + ".")
	var factor_line := String(preview.get("factor_line", ""))
	if not factor_line.is_empty():
		lines.append(factor_line)
	return "\n".join(PackedStringArray(lines))


func _status_text(state: Dictionary, left: Dictionary, right: Dictionary) -> String:
	var you: Dictionary = left
	var foe: Dictionary = right
	if String(state.get("you", "left")) == "right":
		you = right
		foe = left
	var picks: Dictionary = state.get("picks", {})
	var pick_line := ""
	if not String(picks.get("stage", "")).is_empty():
		pick_line = (
			"PLACEHOLDER: Pick %d moves (%s), have %d.\n"
			% [
				int(picks.get("need", 0)),
				String(picks.get("stage", "")),
				int(picks.get("have", 0)),
			]
		)
	var you_id := String(state.get("you", "left"))
	var foe_id := "right" if you_id == "left" else "left"
	var tells: Dictionary = (
		state.get("tells", {}) if typeof(state.get("tells", {})) == TYPE_DICTIONARY else {}
	)
	var tell_you := String(tells.get(you_id, ""))
	var tell_foe := String(tells.get(foe_id, ""))
	var tell_line := (
		"Tells: you %s, foe %s.\n"
		% [_tell_display(tell_you), _tell_display(tell_foe)]
	)
	var pct_now: Dictionary = (
		state.get("percent", {}) if typeof(state.get("percent", {})) == TYPE_DICTIONARY else {}
	)
	var percent_line := (
		"Percent: hit %d%%, block %d%%.\n"
		% [int(pct_now.get("hit", 0)), int(pct_now.get("block", 0))]
	).replace("%", "%%")
	var percent_factor_line := String(pct_now.get("factor_line", ""))
	if not percent_factor_line.is_empty():
		percent_line += percent_factor_line + "\n"
	var lines: Array = state.get("env_lines", [])
	var env_text := "\n".join(PackedStringArray(lines))
	var ring: Dictionary = state.get("ring", {})
	var ring_choice := String(ring.get("choice", ""))
	if ring_choice.is_empty():
		ring_choice = "none"
	var ring_line := (
		"PLACEHOLDER: Ring %s. Press beats hold, hold beats give ground, give ground beats press.\n"
		% ring_choice
	)
	var creature: Dictionary = (
		state.get("creature", {}) if typeof(state.get("creature", {})) == TYPE_DICTIONARY else {}
	)
	var creature_line := ""
	if not creature.is_empty():
		creature_line = (
			"Creature: %s. Health %d/%d. Wind-up %d, active %d, recovery %d. Damage %d-%d. Round %d.\n"
			% [
				String(creature.get("name", "")),
				int(creature.get("health", 0)),
				int(creature.get("health_max", 0)),
				int(creature.get("windup", 0)),
				int(creature.get("active", 0)),
				int(creature.get("recovery", 0)),
				int(creature.get("damage_min", 0)),
				int(creature.get("damage_max", 0)),
				int(creature.get("round", 0)),
			]
		)
		var reading: Dictionary = (
			state.get("reading", {}) if typeof(state.get("reading", {})) == TYPE_DICTIONARY else {}
		)
		var tell_state := String(creature.get("tell_state", ""))
		if tell_state.is_empty():
			tell_state = "none"
		creature_line += (
			(
				"Reading: %s level %d, clear chance %d%%. This round tell is %s (%s). Shown hit %d%%, block %d%%. Reading bonus +%d.\n"
				% [
					String(creature.get("reading_skill", reading.get("skill", "guarding"))),
					int(creature.get("reading_level", reading.get("level", 1))),
					int(creature.get("reading_chance", reading.get("chance", 0))),
					String(creature.get("tell", reading.get("tell", ""))),
					tell_state,
					int(creature.get("shown_hit", reading.get("shown_hit", 0))),
					int(creature.get("shown_block", reading.get("shown_block", 0))),
					int(creature.get("reading_bonus", reading.get("bonus", 0))),
				]
			).replace("%", "%%")
		)
	var moment: Dictionary = state.get("moment", {})
	if not moment.is_empty():
		ring_line += (
			"PLACEHOLDER: Moment hit %d%%, block %d%%, tell %s.\n"
			% [
				int(moment.get("hit", 0)),
				int(moment.get("block", 0)),
				String(moment.get("signal", ""))
			]
		)
	ring_line = ring_line.replace("%", "%%")
	var text := (
		(
			"PLACEHOLDER: Clock %.1fs, round %d of %d. Distance %d (%s).\n"
			+ creature_line
			+ pick_line
			+ tell_line
			+ percent_line
			+ ring_line
			+ "%s: health %d/%d, poise %d/%d, stamina %d/%d, balance %d/%d [%s].\n"
			+ "%s: health %d/%d, poise %d/%d, stamina %d/%d, balance %d/%d [%s].\n"
			+ "%s"
		)
		% [
			float(state.get("time", 0.0)),
			int(state.get("round", 1)),
			int(state.get("max_rounds", 20)),
			int(state.get("distance", 0)),
			String(state.get("band", "close")),
			String(you.get("name", "")),
			int(you.get("health", 0)),
			int(you.get("health_max", 10)),
			int(you.get("poise", 0)),
			int(you.get("poise_max", 6)),
			int(you.get("stamina", 0)),
			int(you.get("stamina_max", 10)),
			int(you.get("balance", 0)),
			int(you.get("balance_max", 6)),
			String(you.get("phase", "idle")),
			String(foe.get("name", "")),
			int(foe.get("health", 0)),
			int(foe.get("health_max", 10)),
			int(foe.get("poise", 0)),
			int(foe.get("poise_max", 6)),
			int(foe.get("stamina", 0)),
			int(foe.get("stamina_max", 10)),
			int(foe.get("balance", 0)),
			int(foe.get("balance_max", 6)),
			String(foe.get("phase", "idle")),
			env_text,
		]
	)
	var progress_line := String(state.get("progress_line", ""))
	if not progress_line.is_empty():
		return text + "\n" + progress_line + "\n"
	return text


func _tell_display(tell: String) -> String:
	if tell.is_empty():
		return "none"
	if not colorblind_safe:
		return tell
	return tell + " (" + UiStyle.tell_marker(tell) + " marker)"


func _result_text(state: Dictionary) -> String:
	var server_line := _server_result_line(state)
	if not server_line.is_empty():
		return server_line
	if not bool(state.get("finished", false)):
		if not refusal_line.is_empty():
			return refusal_line
		return ""
	var result: Dictionary = state.get("result", {})
	var winner := String(result.get("winner", ""))
	var line := "PLACEHOLDER: The fight is a draw."
	if not winner.is_empty():
		if winner == String(state.get("you", "left")):
			line = "PLACEHOLDER: You win."
		else:
			line = "PLACEHOLDER: You lose."
	if String(result.get("reason", "")) == "rounds":
		line += " PLACEHOLDER: The fight ends after 20 rounds."
	else:
		line += " PLACEHOLDER: The fight ends at 0 health."
	return line


func _server_result_line(state: Dictionary) -> String:
	var direct := String(state.get("result_line", ""))
	if not direct.is_empty():
		return direct
	var result: Dictionary = state.get("result", {})
	var from_result := String(result.get("line", ""))
	if not from_result.is_empty():
		return from_result
	if not bool(state.get("finished", false)):
		return ""
	for i in range(server_lines.size() - 1, -1, -1):
		var line := String(server_lines[i])
		if not line.is_empty():
			return line
	for key: String in ["last_log", "log"]:
		var raw: Variant = state.get(key, [])
		if typeof(raw) != TYPE_ARRAY:
			continue
		var entries: Array = raw
		for i in range(entries.size() - 1, -1, -1):
			var line := String(entries[i])
			if not line.is_empty():
				return line
	return ""


func _clear_buttons() -> void:
	for grid: GridContainer in [_moves, _buttons]:
		for child: Node in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
