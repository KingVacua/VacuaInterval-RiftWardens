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

var state: Dictionary = {}
var _timer: Timer

@onready var _picture: TextureRect = $Picture
@onready var _title: Label = $Panel/Margin/Rows/Title
@onready var _status: Label = $Panel/Margin/Rows/Status
@onready var _result: Label = $Panel/Margin/Rows/Result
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


func _on_tick() -> void:
	if state.is_empty() or bool(state.get("finished", false)):
		_timer.stop()
		return
	ticked.emit()


## Shows one state from Fight.state_for. The server sends this state.
func show_state(new_state: Dictionary) -> void:
	state = new_state
	if not is_node_ready():
		return
	var draw := FightDraw.new()
	_picture.texture = ImageTexture.create_from_image(draw.render(state))
	_title.text = "PLACEHOLDER: Fight"
	var left: Dictionary = state.get("fighters", {}).get("left", {})
	var right: Dictionary = state.get("fighters", {}).get("right", {})
	_status.text = _status_text(state, left, right)
	_result.text = _result_text(state)
	_log.text = "\n".join(PackedStringArray(state.get("log", [])))
	_back.visible = true
	_back.text = "Leave fight"
	_clear_buttons()
	_add_offer_buttons()
	_add_ring_buttons()
	_add_action_buttons()
	_add_parry_button()
	if _timer != null:
		if bool(state.get("finished", false)):
			_timer.stop()
		else:
			_timer.start()


func _add_button(text: String, disabled: bool, callback: Callable) -> void:
	var node := Button.new()
	node.text = text
	node.disabled = disabled
	node.custom_minimum_size = Vector2(0, 34)
	node.add_theme_font_size_override("font_size", 11)
	node.alignment = HORIZONTAL_ALIGNMENT_LEFT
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
	node.clip_text = true
	node.pressed.connect(callback)
	_moves.add_child(node)


func _add_offer_buttons() -> void:
	var picks: Dictionary = state.get("picks", {})
	if String(picks.get("stage", "")).is_empty():
		return
	for card: Dictionary in picks.get("offers", []):
		var disabled := bool(card.get("disabled", false))
		var text := (
			"%s [%s]\n%s"
			% [
				String(card.get("category_name", card.get("category", ""))),
				String(card.get("label", "")).trim_prefix("PLACEHOLDER: "),
				String(card.get("percent_line", "")),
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
			+ pick_line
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


func _result_text(state: Dictionary) -> String:
	if not bool(state.get("finished", false)):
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


func _clear_buttons() -> void:
	for grid: GridContainer in [_moves, _buttons]:
		for child: Node in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
