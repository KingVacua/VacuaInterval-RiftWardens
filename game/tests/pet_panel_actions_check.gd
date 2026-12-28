extends SceneTree
## Headless check for the pet panel feed and trust-loss actions, driven by a
## fake server answer. It prints one line per case and finishes with
## "PET PANEL ACTIONS OK" on success.
##
##   godot --headless --path game --script res://tests/pet_panel_actions_check.gd

const PetPanelScene := preload("res://rpg/pet_panel.tscn")
const PET_ID := "pet-000001"

var failures: Array = []


class FakeHost extends Node:
	var controls = {}
	var view: Dictionary = {}
	var sent: Array = []

	func town_visible() -> bool:
		return true

	func game_visible() -> bool:
		return false

	func send(action: String, payload: Dictionary) -> void:
		sent.append({"action": action, "payload": payload.duplicate(true)})


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var host := FakeHost.new()
	root.add_child(host)
	var panel = PetPanelScene.instantiate()
	host.add_child(panel)
	await process_frame
	panel.setup(null)
	panel.show_pets(_pet_view(22, 18, "wary", "distant", "home"), "")
	panel.open("pets")
	await process_frame
	var text: String = panel.panel_text()
	_case(
		"readable labels",
		text.find("Name: Noble (Normal Creature)") >= 0
		and text.find("Trust: wary") >= 0
		and text.find("Loyalty: wary (22)") >= 0
		and text.find("Bond: distant (18)") >= 0
		and text.find("Feed this pet") >= 0
		and text.find("Trust loss (discipline)") >= 0,
		"labels: " + text
	)
	# Feed sends pet_feed for the shown pet and shows the server change.
	host.sent.clear()
	var feed_button: Button = panel.action_button("pet_feed")
	if feed_button == null:
		_case("ok feed", false, "no feed button")
	else:
		feed_button.pressed.emit()
		var sent_ok: bool = host.sent.size() == 1 and String((host.sent[0] as Dictionary).get("action", "")) == "pet_feed" and String((host.sent[0] as Dictionary).get("payload", {}).get("pet", "")) == PET_ID
		panel.handle_server_result(
			_feed_result(30, 21, "warming", "familiar"),
			_pet_view(30, 21, "warming", "familiar", "home")
		)
		var line: String = panel.status_line()
		_case(
			"ok feed",
			sent_ok
			and panel.pending_action().is_empty()
			and line.find("Fed Noble") >= 0
			and line.find("trust wary -> warming") >= 0
			and line.find("loyalty 22 -> 30") >= 0
			and line.find("bond distant -> familiar (18 -> 21)") >= 0
			and line.find("You feed your pet") >= 0
			and panel.panel_text().find("Trust: warming") >= 0,
			"sent=" + str(host.sent) + " line=" + line
		)
	# The feed control is disabled while its server call is running.
	host.sent.clear()
	feed_button = panel.action_button("pet_feed")
	if feed_button == null:
		_case("disabled while running", false, "no feed button")
	else:
		feed_button.pressed.emit()
		var running: bool = panel.pending_action() == "pet_feed" and panel.action_button("pet_feed") != null and (panel.action_button("pet_feed") as Button).disabled and panel.action_button("pet_hit") != null and (panel.action_button("pet_hit") as Button).disabled
		panel.handle_server_result(
			_feed_result(38, 24, "warming", "familiar"),
			_pet_view(38, 24, "warming", "familiar", "home")
		)
		var cleared: bool = panel.pending_action().is_empty() and panel.action_button("pet_feed") != null and not (panel.action_button("pet_feed") as Button).disabled
		_case("disabled while running", running and cleared, "running=" + str(running) + " cleared=" + str(cleared))
	# Trust loss needs a confirm tap before it calls the server.
	host.sent.clear()
	var hit_button: Button = panel.action_button("pet_hit")
	if hit_button == null:
		_case("confirm required", false, "no trust-loss button")
	else:
		hit_button.pressed.emit()
		var asked: bool = host.sent.is_empty() and panel.awaiting_confirm() == "pet_hit" and panel.action_button("pet_hit_confirm") != null and panel.panel_text().find("Confirm trust loss") >= 0
		var confirm_button: Button = panel.action_button("pet_hit_confirm")
		if confirm_button != null:
			confirm_button.pressed.emit()
		var sent_hit: bool = host.sent.size() == 1 and String((host.sent[0] as Dictionary).get("action", "")) == "pet_hit" and String((host.sent[0] as Dictionary).get("payload", {}).get("pet", "")) == PET_ID
		panel.handle_server_result(
			_hit_result(28, 18, "warming", "distant"),
			_pet_view(28, 18, "warming", "distant", "home")
		)
		var line: String = panel.status_line()
		_case(
			"confirm required",
			asked
			and sent_hit
			and panel.pending_action().is_empty()
			and line.find("Trust loss on Noble") >= 0
			and line.find("loyalty 38 -> 28") >= 0
			and line.find("bond familiar -> distant (24 -> 18)") >= 0
			and line.find("trusts you less") >= 0,
			"asked=" + str(asked) + " sent=" + str(host.sent) + " line=" + line
		)
	# Failure: pet not home. No call and no value change.
	panel.show_pets(_pet_view(22, 18, "wary", "distant", "strayed"), "")
	host.sent.clear()
	panel.action_button("pet_feed").pressed.emit()
	_case(
		"failure pet not home",
		host.sent.is_empty()
		and panel.status_line().find("Pet not home. Values unchanged.") >= 0
		and panel.panel_text().find("Loyalty: wary (22)") >= 0
		and panel.panel_text().find("Bond: distant (18)") >= 0,
		"line=" + panel.status_line()
	)
	# Failure: pet out wandering. No call and no value change.
	panel.show_pets(_pet_view(22, 18, "wary", "distant", "wandering"), "")
	host.sent.clear()
	panel.action_button("pet_feed").pressed.emit()
	_case(
		"failure pet out wandering",
		host.sent.is_empty()
		and panel.status_line().find("Pet out wandering. Values unchanged.") >= 0
		and panel.panel_text().find("Loyalty: wary (22)") >= 0
		and panel.panel_text().find("Bond: distant (18)") >= 0,
		"line=" + panel.status_line()
	)
	# Failure: pet captured by another player. The server refusal keeps old values.
	panel.show_pets(_pet_view(22, 18, "wary", "distant", "home"), "")
	host.sent.clear()
	panel.action_button("pet_feed").pressed.emit()
	panel.handle_server_result(
		{
			"ok": false,
			"refused": true,
			"changed": false,
			"line": "Your pet was caught by another player and now lives with them.",
			"pet_id": PET_ID,
		},
		_other_owner_view()
	)
	_case(
		"failure pet captured",
		panel.pending_action().is_empty()
		and panel.status_line().find("Pet captured by another player. Values unchanged.") >= 0
		and panel.panel_text().find("Loyalty: wary (22)") >= 0
		and panel.panel_text().find("Bond: distant (18)") >= 0,
		"line=" + panel.status_line()
	)
	# Failure: server error. No value change.
	panel.show_pets(_pet_view(22, 18, "wary", "distant", "home"), "")
	host.sent.clear()
	panel.action_button("pet_feed").pressed.emit()
	panel.handle_server_result({"ok": false, "error": "server error"})
	_case(
		"failure server error",
		panel.pending_action().is_empty()
		and panel.status_line().find("Server error. Values unchanged.") >= 0
		and panel.panel_text().find("Loyalty: wary (22)") >= 0
		and panel.panel_text().find("Bond: distant (18)") >= 0,
		"line=" + panel.status_line()
	)
	panel.queue_free()
	host.queue_free()
	await process_frame
	if failures.is_empty():
		print("PET PANEL ACTIONS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("PET PANEL ACTIONS FAIL: " + failure)
	quit(1)


func _pet_view(loyalty: int, bond: int, loyalty_word: String, bond_word: String, state_name: String) -> Dictionary:
	var row := {
		"id": PET_ID,
		"name": "Noble",
		"species": "hearth_hound",
		"species_name": "Hearth Hound",
		"intelligence_name": "Normal Creature",
		"owner": "Ash",
		"owner_role": "role_a",
		"owner_online": true,
		"mine": true,
		"loyalty": loyalty,
		"bond": bond,
		"loyalty_word": loyalty_word,
		"bond_word": bond_word,
		"loyalty_line": "Loyalty: %s (%d)" % [loyalty_word, loyalty],
		"bond_line": "Bond: %s (%d)" % [bond_word, bond],
		"state": state_name,
		"state_word": "at home in the pet house" if state_name == "home" else state_name,
		"away_seconds": 0.0,
		"time_with": 0.0,
		"near_house": state_name == "home",
		"can_catch": false,
		"catch_refusal": "",
	}
	return {
		"house": {
			"id": "wild_pet_house",
			"name": "Pet House",
			"map": "wild",
			"x": 14,
			"y": 2,
			"radius": 3,
			"door_x": 14,
			"door_y": 3,
			"pen": [{"x": 15, "y": 2}],
			"here": true,
			"at_house": true,
			"gap": 0,
		},
		"skill": "Notice: level 1 (top level)",
		"skill_id": "notice",
		"skill_name": "Notice",
		"pets": [row],
		"all_pets": [row],
		"strays": [],
		"species": [],
		"strategies": [],
		"capture": {"targets": [], "can_catch": false, "refusal": "No strayed pet is nearby to catch."},
		"tune": {"max_loyalty": 100, "max_bond": 100},
		"lines": [],
		"text": "Pet House: here",
		"refusal": "",
	}


func _other_owner_view() -> Dictionary:
	var view := _pet_view(30, 4, "warming", "distant", "home")
	var other: Dictionary = (view["pets"] as Array)[0]
	other["mine"] = false
	other["owner"] = "Birch"
	other["owner_role"] = "role_b"
	view["pets"] = []
	view["all_pets"] = [other]
	return view


func _feed_result(loyalty: int, bond: int, loyalty_word: String, bond_word: String) -> Dictionary:
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": "You feed your pet. Its loyalty grows.",
		"pet_id": PET_ID,
		"loyalty": loyalty,
		"bond": bond,
		"loyalty_word": loyalty_word,
		"bond_word": bond_word,
	}


func _hit_result(loyalty: int, bond: int, loyalty_word: String, bond_word: String) -> Dictionary:
	return {
		"ok": true,
		"refused": false,
		"changed": true,
		"line": "Your pet flinches from the blow and trusts you less.",
		"pet_id": PET_ID,
		"loyalty": loyalty,
		"bond": bond,
		"loyalty_word": loyalty_word,
		"bond_word": bond_word,
	}


func _case(name: String, ok: bool, detail: String) -> void:
	if ok:
		print("PET PANEL CASE " + name + ": OK")
		return
	print("PET PANEL CASE " + name + ": FAIL " + detail)
	failures.append(name + ": " + detail)
