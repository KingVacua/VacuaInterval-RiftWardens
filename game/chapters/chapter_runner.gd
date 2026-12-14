extends Control
## Plays one chapter: shows each beat, offers its choices, rolls its checks,
## ends the chapter.
##
## The host holds the chapter state, so both players see the same beat, the same
## roll and the same result. A choice or a roll a client makes goes to the host,
## and the host sends the new state to every player. With no network peer the
## same code runs locally, so one player takes the same path as two.
##
## The role-playing numbers come from game/rpg. Story text never lives here.
## A broken chapter is shown as a message, never as a crash.

signal beat_shown(beat: Dictionary)
signal choice_made(peer_id: int, text: String)
signal chapter_finished(state: Dictionary)

const ChapterLoader := preload("res://chapters/chapter_loader.gd")
const Rules := preload("res://rpg/rules.gd")
const Method := preload("res://rpg/method.gd")
const Skills := preload("res://rpg/skills.gd")

## Empty means "wait for start()"; the chapter list sets that.
@export var chapter_path := "res://chapters/chapter_01.json"

## Where the experience total is saved. A test points this at its own file.
var save_path := "user://rpg_save.json"

## Tests set a die to make a roll repeatable. -1 rolls a real one.
var fixed_die := -1

var chapter: Dictionary = {}
var beats: Dictionary = {}
var errors: Array = []
var roles: Array = []
var items: Dictionary = {}
var traits: Dictionary = {}
var rituals: Dictionary = {}
var hints: Dictionary = {}
var skills: Dictionary = {}
var state := {"beat": "", "log": [], "last": {}, "finished": false}

var _announced := false

@onready var _title: Label = $Margin/Rows/Main/Title
@onready var _notice: Label = $Margin/Rows/Main/Notice
@onready var _text: Label = $Margin/Rows/Main/Text
@onready var _choices: VBoxContainer = $Margin/Rows/Main/Choices
@onready var _status: Label = $Margin/Rows/Main/Status
@onready var _end: Label = $Margin/Rows/Main/End
@onready var _sheet: Control = $Margin/Rows/Sheet
@onready var _offer: Control = $Offer
@onready var _reflection: Control = $Margin/Rows/Main/Reflection


func _ready() -> void:
	if _offer != null:
		_offer.taken.connect(take_offer)
		_offer.passed.connect(pass_offer)
	if not chapter_path.is_empty():
		start(chapter_path)


## Loads a chapter and shows its first beat. Returns false and shows why not.
func start(path: String) -> bool:
	beats = {}
	var loader := ChapterLoader.new()
	chapter = loader.load_file(path)
	errors = loader.errors
	if not chapter.is_empty() and chapter.has("beats"):
		for beat: Dictionary in chapter["beats"]:
			beats[String(beat["id"])] = beat
	if not errors.is_empty() or beats.is_empty():
		_show_errors()
		return false
	state = _new_state()
	for note: String in loader.notes:
		Rules.add_log(state["rpg"], note)
	_announced = false
	_title.text = String(chapter["title"])
	_notice.visible = String(chapter["text_status"]) == "placeholder"
	_notice.text = "PLACEHOLDER TEXT. The story text comes from VacuaInterval-Canon."
	_enter_state(state, String(chapter["start"]))
	_show_beat(String(chapter["start"]))
	return true


## The party for this run: the roles the players picked, else one role.
func _new_state() -> Dictionary:
	roles = Rules.load_roles()
	items = Rules.load_items()
	traits = Method.load_traits()
	rituals = Method.load_rituals()
	hints = Method.load_hints()
	skills = Skills.load_skills()
	var party := Rules.new_party(_party_roles(), roles, Rules.read_save(save_path))
	party["save_path"] = save_path
	return {"beat": "", "log": [], "last": {}, "finished": false, "rpg": party, "check": {}}


func _party_roles() -> Array:
	var ids: Array = []
	var net: Variant = get_node_or_null("/root/NetworkManager")
	if net != null and not net.player_roles.is_empty():
		for peer_id: int in net.player_roles:
			var role_id := String(net.player_roles[peer_id])
			if not ids.has(role_id) and not Rules.role_by_id(roles, role_id).is_empty():
				ids.append(role_id)
	if ids.is_empty():
		ids.append("vanguard")
	if ids.size() < 2 and multiplayer.has_multiplayer_peer() and multiplayer.get_peers().size() > 0:
		for role: Dictionary in roles:
			var role_id := String(role.get("id", ""))
			if not ids.has(role_id):
				ids.append(role_id)
				break
	return ids


## One player picks a choice. Only the host writes the state.
func choose(index: int) -> void:
	if _is_client():
		_request_choice.rpc_id(1, index)
		_status.text = "Waiting for the host."
		return
	_apply_choice(_local_id(), index)


## Moves on from a beat. On a check beat the first call rolls the die, and the
## second call follows the pass or the fail route.
func advance() -> void:
	if _is_client():
		return
	var beat := current_beat()
	if beat.is_empty():
		return
	var result: Dictionary = state.get("check", {})
	if beat.has("check") and result.is_empty():
		_resolve_check(Rules.current_role(state["rpg"]))
		return
	var new_state := snapshot()
	var route := String(beat.get("next", ""))
	if not result.is_empty():
		route = String(result["pass_beat"] if bool(result["pass"]) else result["fail_beat"])
	_enter_state(new_state, route)
	_publish(new_state)


## Rolls the check with the stats of a chosen role. In a two-player run the
## player may use the role whose turn it is, or a role that has not rolled yet.
func roll_with(role_id: String) -> void:
	if _is_client():
		return
	if not state.get("check", {}).is_empty():
		return
	_resolve_check(role_id)


func current_beat() -> Dictionary:
	var beat: Dictionary = beats.get(String(state.get("beat", "")), {})
	return beat


func is_finished() -> bool:
	return bool(state.get("finished", false))


func snapshot() -> Dictionary:
	return state.duplicate(true)


func status_text() -> String:
	return _status.text


func error_text() -> String:
	var lines := PackedStringArray(errors)
	return "\n".join(lines)


func party_state() -> Dictionary:
	return state.get("rpg", {}).duplicate(true)


func check_result() -> Dictionary:
	return state.get("check", {}).duplicate(true)


func sheet_text() -> String:
	return _sheet.text_now()


## Uses one item for the party. Shows in the sheet log.
func use_item(item_id: String) -> Dictionary:
	if _is_client():
		return {"ok": false, "line": "Only the host uses an item."}
	var new_state := snapshot()
	var party: Dictionary = new_state["rpg"]
	var answer := Rules.use_item(party, items, item_id, Rules.current_role(party))
	new_state["rpg"] = party
	_publish(new_state)
	return answer


## Spends three points to raise one stat by one, and saves it.
func raise_stat(role_id: String, stat: String) -> Dictionary:
	if _is_client():
		return {"ok": false, "line": "Only the host raises a stat."}
	var new_state := snapshot()
	var party: Dictionary = new_state["rpg"]
	var answer := Rules.raise_stat(party, role_id, stat)
	new_state["rpg"] = party
	_publish(new_state)
	return answer


## Sets the state every player shows. The host is the only writer; a client
## reaches this through _sync.
func apply_state(snapshot: Dictionary) -> void:
	state = snapshot.duplicate(true)
	_show_beat(String(state.get("beat", "")))


@rpc("any_peer", "call_remote", "reliable")
func _request_choice(index: int) -> void:
	if not multiplayer.is_server():
		return
	_apply_choice(multiplayer.get_remote_sender_id(), index)


@rpc("authority", "call_local", "reliable")
func _sync(new_state: Dictionary) -> void:
	apply_state(new_state)


func _apply_choice(peer_id: int, index: int) -> void:
	var beat := current_beat()
	if String(beat.get("kind", "")) != "choice":
		return
	var choices: Array = beat["choices"]
	if index < 0 or index >= choices.size():
		return
	var choice: Dictionary = choices[index]
	var text := String(choice["text"])
	var new_state := snapshot()
	new_state["log"].append({"beat": String(state["beat"]), "choice": index, "text": text})
	new_state["last"] = {"by": peer_id, "text": text}
	if choice.has("item") and typeof(choice["item"]) == TYPE_DICTIONARY:
		_apply_item(new_state["rpg"], choice["item"])
	var party: Dictionary = new_state["rpg"]
	var role := Rules.current_role(party)
	if not role.is_empty():
		var character := Method.character(party, role)
		for tag: String in choice.get("tags", []):
			_note_tag(
				party, character, tag, Method.decision_points(bool(choice.get("costly", false)))
			)
	_enter_state(new_state, String(choice["next"]))
	choice_made.emit(peer_id, text)
	_publish(new_state)


## Rolls one check on the current beat and applies its health cost.
func _resolve_check(role_id: String) -> void:
	var beat := current_beat()
	if beat.is_empty():
		return
	var check: Dictionary = beat.get("check", {})
	if check.is_empty():
		return
	var new_state := snapshot()
	var party: Dictionary = new_state["rpg"]
	var skill_id := String(check.get("skill", ""))
	var skill_bonus := 0
	var penalty := 0
	if not skill_id.is_empty():
		var character := Method.character(party, role_id)
		var level := Skills.level_of(character, skill_id, skills)
		skill_bonus = level - 1
		if level < int(check.get("skill_level", 1)):
			penalty = Skills.PENALTY
	var result := Rules.roll_check(party, role_id, check, fixed_die, skill_bonus, penalty)
	fixed_die = -1
	if result.has("error"):
		_show_errors([String(result["error"])])
		return
	party["check_bonus"] = {}
	party["used_roles"].append(role_id)
	var ids: Array = party["roles"]
	if not ids.is_empty():
		party["turn"] = (int(party["turn"]) + 1) % ids.size()
	Rules.add_log(party, Rules.check_line(result))
	var tag := _first_tag(beat)
	if not tag.is_empty():
		var character := Method.character(party, role_id)
		Method.record_die(character, traits, party.get("pool", []), tag, int(result["die"]))
	var cost: Dictionary = beat.get("health_cost", {})
	var amount := int(cost.get("pass" if bool(result["pass"]) else "fail", 0))
	if amount > 0:
		Rules.damage(party, role_id, amount)
		Rules.add_log(party, role_id + " loses " + str(amount) + " health.")
	new_state["check"] = result
	new_state["rpg"] = party
	_publish(new_state)


## Enters a beat and applies what that beat does: rest, an item, experience.
func _enter_state(new_state: Dictionary, beat_id: String) -> void:
	new_state["beat"] = beat_id
	new_state["check"] = {}
	var beat: Dictionary = beats.get(beat_id, {})
	if beat.is_empty():
		return
	var party: Dictionary = new_state["rpg"]
	if beat.has("rest") and typeof(beat["rest"]) == TYPE_DICTIONARY:
		Rules.rest(party, int(beat["rest"].get("health", 0)))
	if beat.has("item") and typeof(beat["item"]) == TYPE_DICTIONARY:
		_apply_item(party, beat["item"])
	if beat.has("experience"):
		Rules.award(party, int(beat["experience"]))
	_apply_method(new_state, beat)
	new_state["rpg"] = party


func _apply_item(party: Dictionary, data: Dictionary) -> void:
	var give := String(data.get("give", ""))
	var take := String(data.get("take", ""))
	if not give.is_empty():
		Rules.give_item(party, give)
	if not take.is_empty():
		Rules.take_item(party, take)


func _publish(new_state: Dictionary) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.get_peers().size() > 0:
		_sync.rpc(new_state)
		return
	apply_state(new_state)


func _show_beat(beat_id: String) -> void:
	_clear_choices()
	_end.text = ""
	var beat: Dictionary = beats.get(beat_id, {})
	if beat.is_empty():
		if beat_id.is_empty():
			_finish()
			return
		_show_errors(['beat "' + beat_id + '" is not in this chapter'])
		return
	state["beat"] = beat_id
	_show_last_choice()
	beat_shown.emit(beat)
	_refresh_sheet()
	if String(beat["kind"]) == "choice":
		_text.text = String(beat["text"])
		var choices: Array = beat["choices"]
		for i in choices.size():
			_add_button(String(choices[i]["text"]), choose.bind(i))
		_add_item_buttons()
		_add_ritual_buttons()
		_refresh_offer()
		return
	var check: Dictionary = beat.get("check", {})
	if not check.is_empty():
		_show_check_beat(beat, check)
		_add_ritual_buttons()
		_refresh_offer()
		return
	_text.text = String(beat["text"])
	var next := String(beat.get("next", ""))
	_add_button("End the chapter" if next.is_empty() else "Continue", advance)
	_add_item_buttons()
	_add_ritual_buttons()
	_refresh_offer()


## Shows the roll, the target and the result, and which beat follows each way.
func _show_check_beat(beat: Dictionary, check: Dictionary) -> void:
	var result: Dictionary = state.get("check", {})
	var target := str(int(check.get("target", 0)))
	if result.is_empty():
		var skill_line := ""
		var skill_id := String(check.get("skill", ""))
		if not skill_id.is_empty():
			skill_line = (
				"\nSkill: "
				+ String(skills.get(skill_id, {}).get("name", skill_id))
				+ ". This check needs level "
				+ str(int(check.get("skill_level", 1)))
				+ "."
			)
		_text.text = (
			String(beat["text"])
			+ "\n\nCheck: "
			+ String(check.get("stat", ""))
			+ " plus one six-sided die, against "
			+ target
			+ "."
			+ skill_line
			+ "\n"
			+ _route_line(check)
		)
		var party: Dictionary = state.get("rpg", {})
		var need := int(check.get("skill_level", 1))
		for role_id: String in Rules.can_roll_with(party):
			var label := (
				"Roll with "
				+ role_id
				+ " ("
				+ String(check["stat"])
				+ " "
				+ str(Rules.stat_of(party, role_id, String(check["stat"])))
				+ ")"
			)
			if skill_id.is_empty():
				_add_button(label, roll_with.bind(role_id))
				continue
			var character := Method.character(party, role_id)
			var level := Skills.level_of(character, skill_id, skills)
			if level >= need:
				_add_button(label, roll_with.bind(role_id))
				continue
			_add_button(label + " - needs level " + str(need), roll_with.bind(role_id), true)
			_add_button("Try anyway (" + role_id + ", -2)", roll_with.bind(role_id))
		_add_item_buttons()
		return
	_text.text = (
		String(beat["text"])
		+ "\n\n"
		+ Rules.check_line(result)
		+ "\n"
		+ (
			"Pass goes to "
			+ _beat_name(String(result["pass_beat"]))
			+ ". Fail goes to "
			+ _beat_name(String(result["fail_beat"]))
			+ "."
		)
	)
	_add_button("Continue", advance)


func _route_line(check: Dictionary) -> String:
	return (
		"Pass goes to "
		+ _beat_name(String(check.get("pass", "")))
		+ ". Fail goes to "
		+ _beat_name(String(check.get("fail", "")))
		+ "."
	)


func _beat_name(beat_id: String) -> String:
	if beat_id.is_empty():
		return "the end of the chapter"
	return beat_id


func _add_item_buttons() -> void:
	var party: Dictionary = state.get("rpg", {})
	if party.is_empty() or not party.get("used_items", []).is_empty():
		return
	for item_id: String in party.get("items", []):
		var item: Dictionary = items.get(item_id, {})
		var label := "Use " + item_id
		var bonus: Dictionary = item.get("bonus", {})
		if not String(bonus.get("stat", "")).is_empty():
			label += " (" + String(bonus["stat"]) + " +" + str(int(bonus.get("amount", 0))) + ")"
		elif int(item.get("health", 0)) > 0:
			label += " (health +" + str(int(item["health"])) + ")"
		_add_button(label, use_item.bind(item_id))


func _refresh_sheet() -> void:
	if _sheet == null:
		return
	_sheet.visible = true
	_sheet.show_party(state.get("rpg", {}), roles, items, traits, _local_role(), skills)


func _finish() -> void:
	state["beat"] = ""
	state["finished"] = true
	_text.text = ""
	_clear_choices()
	_end.text = "End of chapter."
	_add_raise_buttons()
	_add_release_buttons()
	_refresh_sheet()
	_refresh_reflection()
	_refresh_offer()
	if _announced:
		return
	_announced = true
	chapter_finished.emit(snapshot())


## At the end, three points buy one stat raise, and the player picks the stat.
func _add_raise_buttons() -> void:
	var party: Dictionary = state.get("rpg", {})
	if int(party.get("experience", 0)) < Rules.RAISE_COST:
		return
	for role_id: String in party.get("roles", []):
		for stat: String in Rules.STATS:
			var now := Rules.stat_of(party, role_id, stat)
			_add_button(
				"Raise " + role_id + " " + stat + " (" + str(now) + " to " + str(now + 1) + ")",
				raise_stat.bind(role_id, stat)
			)


func _show_last_choice() -> void:
	var last: Dictionary = state.get("last", {})
	if last.is_empty():
		_status.text = ""
		return
	_status.text = _player_name(int(last["by"])) + " chose: " + String(last["text"])


func _player_name(peer_id: int) -> String:
	if peer_id == _local_id():
		return "You"
	var net: Variant = get_node_or_null("/root/NetworkManager")
	if net != null and net.player_roles.has(peer_id):
		return String(net.player_roles[peer_id]).capitalize()
	return "The other player"


func _add_button(label: String, on_press: Callable, disabled := false) -> void:
	var button := Button.new()
	button.text = label
	button.disabled = disabled
	button.custom_minimum_size = Vector2(640, 44)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(on_press)
	_choices.add_child(button)


func _clear_choices() -> void:
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()


func _show_errors(extra: Array = []) -> void:
	var lines: Array = errors.duplicate()
	lines.append_array(extra)
	var text := ""
	for line: String in lines:
		text += line + "\n"
	_title.text = "This chapter cannot be played"
	_notice.visible = false
	if _sheet != null:
		_sheet.visible = false
	if _offer != null:
		_offer.hide()
	if _reflection != null:
		_reflection.hide()
	_text.text = text.strip_edges()
	_status.text = ""
	_end.text = ""
	_clear_choices()


## The role this screen belongs to. In co-op it is the player's own role, so an
## offer is private to that player's screen.
func _local_role() -> String:
	var net: Variant = get_node_or_null("/root/NetworkManager")
	if net != null and multiplayer.has_multiplayer_peer():
		var peer := multiplayer.get_unique_id()
		if net.player_roles.has(peer):
			return String(net.player_roles[peer])
	return Rules.current_role(state.get("rpg", {}))


## The open offer for this screen, or {} when there is none.
func pending_offer() -> Dictionary:
	var party: Dictionary = state.get("rpg", {})
	var role := _local_role()
	if role.is_empty():
		return {}
	var character: Dictionary = party.get("characters", {}).get(role, {})
	return character.get("pending", {}).duplicate(true)


## Takes the open offer. `replace_id` names what leaves a full slot.
func take_offer(replace_id := "") -> Dictionary:
	if _is_client():
		return {"ok": false, "line": "Only the host takes an offer."}
	var party: Dictionary = state["rpg"]
	var role := _local_role()
	var character := Method.character(party, role)
	var pending: Dictionary = character.get("pending", {})
	var entry: Dictionary = traits.get(String(pending.get("id", "")), {})
	if entry.is_empty():
		return {"ok": false, "line": "There is no open offer."}
	if not Method.can_pay(party, role, entry.get("cost", {})):
		return {"ok": false, "line": "The cost cannot be paid."}
	var answer := Method.accept(character, traits, entry, replace_id)
	if not bool(answer.get("ok", false)):
		return answer
	Method.pay(party, role, entry.get("cost", {}))
	if not party["pool"].has(String(entry["id"])):
		party["pool"].append(String(entry["id"]))
	Rules.add_log(party, "Taken: " + String(entry.get("name", "")) + ".")
	Rules.write_save(party)
	_publish(snapshot())
	return answer


## Lets the open offer pass. The weight stays, so it returns later.
func pass_offer() -> Dictionary:
	if _is_client():
		return {"ok": false, "line": "Only the host passes an offer."}
	var party: Dictionary = state["rpg"]
	var role := _local_role()
	var character := Method.character(party, role)
	var pending: Dictionary = character.get("pending", {})
	var entry: Dictionary = traits.get(String(pending.get("id", "")), {})
	if entry.is_empty():
		return {"ok": false, "line": "There is no open offer."}
	var answer := Method.refuse(character, entry)
	Rules.add_log(party, "You let it pass.")
	Rules.write_save(party)
	_publish(snapshot())
	return answer


## Uses one known ritual. It always costs health or an item.
func perform_ritual(id: String) -> Dictionary:
	if _is_client():
		return {"ok": false, "line": "Only the host performs a ritual."}
	var party: Dictionary = state["rpg"]
	var role := _local_role()
	var character := Method.character(party, role)
	var ritual: Dictionary = rituals.get(id, {})
	if ritual.is_empty():
		return {"ok": false, "line": "There is no such ritual."}
	var cost: Dictionary = ritual.get("act", {}).get("cost", {})
	if not Method.can_pay(party, role, cost):
		return {"ok": false, "line": "The cost cannot be paid."}
	Method.pay(party, role, cost)
	var answer := Method.perform(character, traits, ritual)
	Rules.add_log(
		party,
		(
			"Ritual: "
			+ String(ritual.get("name", id))
			+ " ("
			+ str(int(answer.get("uses", 0)))
			+ " uses)."
		)
	)
	Rules.write_save(party)
	_publish(snapshot())
	return answer


## Spends three points to let go of a talent, a trait or a mark.
func release_change(id: String) -> Dictionary:
	if _is_client():
		return {"ok": false, "line": "Only the host releases."}
	var party: Dictionary = state["rpg"]
	var role := _local_role()
	var character := Method.character(party, role)
	if int(party.get("experience", 0)) < Method.RELEASE_COST:
		return {"ok": false, "line": "A release costs 3 points."}
	var answer := Method.release(character, traits, id)
	if not bool(answer.get("ok", false)):
		return answer
	party["experience"] = int(party["experience"]) - Method.RELEASE_COST
	Rules.write_save(party)
	Rules.add_log(party, "Released: " + id + ".")
	_publish(snapshot())
	return answer


func _apply_method(new_state: Dictionary, beat: Dictionary) -> void:
	var party: Dictionary = new_state["rpg"]
	var role := Rules.current_role(party)
	if role.is_empty():
		return
	var character := Method.character(party, role)
	if beat.has("discovery") and typeof(beat["discovery"]) == TYPE_DICTIONARY:
		var found := Method.find(
			character, traits, rituals, party.get("discoveries", []), beat["discovery"]
		)
		if bool(found.get("ok", false)):
			var found_id := String(found.get("id", ""))
			var found_name := String(
				traits.get(found_id, {}).get(
					"name", rituals.get(found_id, {}).get("name", found_id)
				)
			)
			Rules.add_log(party, "Found: " + found_name + ".")
	for tag: String in beat.get("tags", []):
		_note_tag(party, character, tag, 1)
	var gate: Variant = beat.get("condition_offer", false)
	if typeof(gate) == TYPE_STRING:
		Method.record_conditions(character, traits, party.get("pool", []), [String(gate)])
	elif bool(gate):
		Method.record_conditions(character, traits, party.get("pool", []), _conditions(party, role))
	new_state["rpg"] = party


## One act on one tag: weight, a hint at 3, an offer at 6 or 10, and one use
## for every skill the tag names. The weight and the skill count are separate:
## weight decides offers, skill use decides levels.
func _note_tag(party: Dictionary, character: Dictionary, tag: String, points: int) -> void:
	Method.add_weight(character, tag, points)
	var line := Method.hint(character, hints, tag)
	if not line.is_empty():
		Rules.add_log(party, line)
	Method.behaviour_offer(character, traits, party.get("pool", []), tag)
	for id: String in Skills.use(character, skills, tag):
		Rules.add_log(
			party,
			(
				String(skills[id].get("name", id))
				+ " is now level "
				+ str(Skills.level_of(character, id, skills))
				+ "."
			)
		)


## The conditions the game can read at this moment.
func _conditions(party: Dictionary, role: String) -> Array:
	var out: Array = []
	if Rules.health_of(party, role) <= 1:
		out.append("low_health")
	var held: Array = party.get("items", [])
	if held.is_empty():
		out.append("no_items")
	if held.size() >= 3:
		out.append("three_items")
	var ids: Array = party.get("roles", [])
	if ids.size() == 1:
		out.append("alone")
	var turn := int(party.get("turn", 0))
	if turn == 0:
		out.append("first_to_act")
	if not ids.is_empty() and turn == ids.size() - 1:
		out.append("last_to_act")
	if bool(party.get("rested", false)):
		out.append("after_rest")
	else:
		out.append("without_rest")
	return out


func _first_tag(beat: Dictionary) -> String:
	var tags: Array = beat.get("tags", [])
	if tags.is_empty():
		return ""
	return String(tags[0])


func _refresh_offer() -> void:
	if _offer == null:
		return
	var pending := pending_offer()
	if pending.is_empty():
		_offer.hide()
		return
	var party: Dictionary = state.get("rpg", {})
	var role := _local_role()
	var character := Method.character(party, role)
	_offer.show_offer(pending, traits, character)


func _refresh_reflection() -> void:
	if _reflection == null:
		return
	var party: Dictionary = state.get("rpg", {})
	var role := _local_role()
	var character: Dictionary = party.get("characters", {}).get(role, {})
	_reflection.show_journal(Method.reflection(character), traits)


## At the end, three points let go of one talent, trait or mark.
func _add_release_buttons() -> void:
	var party: Dictionary = state.get("rpg", {})
	if int(party.get("experience", 0)) < Method.RELEASE_COST:
		return
	var role := _local_role()
	var character: Dictionary = party.get("characters", {}).get(role, {})
	if character.is_empty() or bool(character.get("released", false)):
		return
	for kind: String in ["talent", "trait", "mark"]:
		for id: String in character.get(Method.list_for(kind), []):
			var entry: Dictionary = traits.get(id, {})
			_add_button(
				"Release " + String(entry.get("name", id)) + " (3 points)", release_change.bind(id)
			)


## The rituals this screen knows and can pay for.
func _add_ritual_buttons() -> void:
	var party: Dictionary = state.get("rpg", {})
	var role := _local_role()
	var character: Dictionary = party.get("characters", {}).get(role, {})
	for id: String in character.get("rituals", {}):
		var ritual: Dictionary = rituals.get(id, {})
		if ritual.is_empty():
			continue
		var cost: Dictionary = ritual.get("act", {}).get("cost", {})
		if not Method.can_pay(party, role, cost):
			continue
		_add_button("Perform " + String(ritual.get("name", id)), perform_ritual.bind(id))


func _is_client() -> bool:
	return multiplayer.has_multiplayer_peer() and not multiplayer.is_server()


func _local_id() -> int:
	if multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1
