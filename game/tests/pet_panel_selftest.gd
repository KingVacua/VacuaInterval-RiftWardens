extends RefCounted
## Headless checks for the pet panel. The checks read the real server pets view
## and prove the panel shows the house name, your pets, loyalty and bond in
## plain words, the tame and capture choices, the separate actions, and the
## plain refusal line when a capture cannot work.

const WorldRules := preload("res://server/world_rules.gd")
const PetPanelScene := preload("res://rpg/pet_panel.tscn")
const RpgMethod := preload("res://rpg/method.gd")
const CHAPTER := "res://chapters/chapter_01.json"


static func run(root: Node, fail: Callable) -> void:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		fail.call("pet panel rules did not start: " + str(rules.errors))
		return
	rules.join("Ash", 1)
	rules.join("Birch", 2)
	_at_house(rules, "Ash")
	rules.set_pet_seed(17)
	var character := _character(rules, "Ash")
	for attempt in 60:
		_send(rules, "Ash", "pet_capture", {"species": "hearth_hound", "approach": "calm"})
		if not (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
			break
	var pets_view: Dictionary = rules.view("Ash").get("pets", {})
	if pets_view.is_empty() or (pets_view.get("pets", []) as Array).is_empty():
		fail.call("the pet panel check got no pets view with a pet")
		return
	var panel = PetPanelScene.instantiate()
	root.add_child(panel)
	await root.get_tree().process_frame
	panel.setup(null)
	panel.show_pets(pets_view, "")
	panel.open("pets")
	await root.get_tree().process_frame
	var house_name := String((pets_view.get("house", {}) as Dictionary).get("name", "")).trim_prefix("PLACEHOLDER:").strip_edges()
	var text: String = panel.panel_text()
	if text.find(house_name) < 0:
		fail.call("the pet panel does not show the pet house name from the view: " + house_name)
	for phrase: String in ["My Pets", "Tame", "Capture", "Catch Stray"]:
		if text.find(phrase) < 0:
			fail.call("the pet panel is missing the tab or label: " + phrase)
	var row: Dictionary = (pets_view.get("pets", []) as Array)[0]
	for key: String in ["loyalty_word", "bond_word", "name"]:
		var want := String(row.get(key, ""))
		if not want.is_empty() and text.find(want) < 0:
			fail.call("the pet panel does not show the pet " + key + ": " + want)
	for key: String in ["loyalty_line", "bond_line"]:
		var want := String(row.get(key, ""))
		if text.find(want) < 0:
			fail.call("the pet panel does not show " + key + ": " + want)
	var stray_line := String(row.get("state_word", ""))
	if not stray_line.is_empty() and text.find(stray_line) < 0:
		fail.call("the pet panel does not show the pet state in plain words")
	# Spending time with the pet sends the server action and carries the pet id.
	panel.clear_sent()
	var time_button: Button = panel.action_button("pet_time")
	if time_button == null:
		fail.call("the pet panel has no spend time button")
	else:
		time_button.pressed.emit()
		await root.get_tree().process_frame
		var sent: Array = panel.sent_actions()
		if sent.is_empty() or String((sent[0] as Dictionary).get("action", "")) != "pet_spend_time":
			fail.call("the spend time button did not send pet_spend_time: " + str(sent))
		elif String((sent[0] as Dictionary).get("payload", {}).get("pet", "")) != String(row.get("id", "")):
			fail.call("the spend time button sent the wrong pet id")
	# Tame tab: choosing the right creature and a wrong approach sends the tame action.
	panel.set_tab("tame")
	panel.select_species("hearth_hound")
	panel.set_approach("track_follow")
	await root.get_tree().process_frame
	var tame_text: String = panel.panel_text()
	for phrase: String in ["Tame a creature", "Hearth Hound", "Approach", "Tame with this approach"]:
		if tame_text.find(phrase) < 0:
			fail.call("the tame tab is missing: " + phrase)
	panel.clear_sent()
	var tame_button: Button = panel.action_button("tame")
	if tame_button == null:
		fail.call("the tame tab has no tame button")
	else:
		tame_button.pressed.emit()
		await root.get_tree().process_frame
		var sent: Array = panel.sent_actions()
		if sent.is_empty() or String((sent[0] as Dictionary).get("action", "")) != "pet_tame":
			fail.call("the tame button did not send pet_tame: " + str(sent))
		else:
			var payload: Dictionary = sent[0].get("payload", {})
			if String(payload.get("species", "")) != "hearth_hound" or String(payload.get("approach", "")) != "track_follow":
				fail.call("the tame button sent the wrong choices: " + str(payload))
	# The server answer comes back as a plain refusal line in the panel.
	var seq := int(rules.players["Ash"].get("seq", 0)) + 1
	var wrong_answer: Dictionary = rules.handle("Ash", "pet_tame", {"species": "hearth_hound", "approach": "track_follow"}, seq)
	var refusal := String(wrong_answer.get("ignored", ""))
	if refusal.is_empty():
		fail.call("taming with the wrong approach gave no plain refusal from the server")
	else:
		panel.show_pets(rules.view("Ash").get("pets", {}), refusal)
		await root.get_tree().process_frame
		if panel.status_line().find(refusal) < 0:
			fail.call("the pet panel did not show the server refusal line: " + refusal)
	# Capture tab: a wild capture sends its own action and approach, not the tame one.
	panel.set_tab("capture")
	panel.select_species("hearth_hound")
	panel.set_approach("calm")
	await root.get_tree().process_frame
	var capture_text: String = panel.panel_text()
	for phrase: String in ["Capture a wild creature", "Capture difficulty", "Capture with this approach"]:
		if capture_text.find(phrase) < 0:
			fail.call("the capture tab is missing: " + phrase)
	panel.clear_sent()
	var capture_button: Button = panel.action_button("capture")
	if capture_button == null:
		fail.call("the capture tab has no capture button")
	else:
		capture_button.pressed.emit()
		await root.get_tree().process_frame
		var sent: Array = panel.sent_actions()
		if sent.is_empty() or String((sent[0] as Dictionary).get("action", "")) != "pet_capture":
			fail.call("the capture button did not send pet_capture: " + str(sent))
		else:
			var payload: Dictionary = sent[0].get("payload", {})
			if String(payload.get("approach", "")) != "calm":
				fail.call("the capture button sent the wrong approach: " + str(payload))
	# Strays tab with no stray shows the plain refusal line.
	panel.set_tab("strays")
	await root.get_tree().process_frame
	var empty_text: String = panel.panel_text()
	var no_stray_line := "No strayed pet is nearby to catch."
	if empty_text.find(no_stray_line) < 0:
		fail.call("the strays tab has no plain refusal line when no stray can be caught: " + empty_text)
	# A strayed pet of another player shows its owner and a plain refusal when
	# the viewer is too far to catch it.
	var ash_pet: Dictionary = (pets_view.get("pets", []) as Array)[0]
	var ash_role := String(rules.players["Ash"].get("role", ""))
	var ash_character := _character(rules, "Ash")
	ash_character["pets"]["list"][0]["state"] = "strayed"
	ash_character["pets"]["list"][0]["x"] = rules.pets.stray_tile.x
	ash_character["pets"]["list"][0]["y"] = rules.pets.stray_tile.y
	rules.players["Ash"]["online"] = false
	rules.players["Birch"]["map"] = "wild"
	rules.players["Birch"]["x"] = rules.pets.house_tile.x
	rules.players["Birch"]["y"] = rules.pets.house_tile.y
	rules.players["Birch"]["path"] = []
	var birch_view: Dictionary = rules.view("Birch").get("pets", {})
	var far_panel: Dictionary = birch_view
	panel.show_pets(far_panel, "")
	panel.set_tab("strays")
	await root.get_tree().process_frame
	var far_text: String = panel.panel_text()
	if far_text.find("Ash") < 0:
		fail.call("the strays tab does not show the stray's owner: " + far_text)
	if far_text.find("too far") < 0:
		fail.call("the strays tab has no plain too-far refusal line: " + far_text)
	# Move Birch close: the refusal clears and Catch Stray sends pet_catch close and quiet.
	rules.players["Birch"]["x"] = rules.pets.stray_tile.x
	rules.players["Birch"]["y"] = rules.pets.stray_tile.y
	panel.show_pets(rules.view("Birch").get("pets", {}), "")
	await root.get_tree().process_frame
	panel.clear_sent()
	var catch_button: Button = panel.action_button("catch")
	if catch_button == null:
		fail.call("the strays tab has no catch button when a stray can be caught")
	else:
		catch_button.pressed.emit()
		await root.get_tree().process_frame
		var sent: Array = panel.sent_actions()
		if sent.is_empty() or String((sent[0] as Dictionary).get("action", "")) != "pet_catch":
			fail.call("the catch button did not send pet_catch: " + str(sent))
		else:
			var payload: Dictionary = sent[0].get("payload", {})
			if String(payload.get("approach", "")) != "quiet" or String(payload.get("pet", "")) != String(ash_pet.get("id", "")):
				fail.call("the catch button did not send close and quiet for the stray: " + str(payload))
	panel.queue_free()
	await root.get_tree().process_frame


static func _character(rules, who: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)


static func _at_house(rules, who: String) -> void:
	rules.players[who]["map"] = rules.pets.house_map
	rules.players[who]["x"] = rules.pets.house_tile.x
	rules.players[who]["y"] = rules.pets.house_tile.y
	rules.players[who]["path"] = []


static func _send(rules, who: String, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(rules.players[who].get("seq", 0)) + 1
	return rules.handle(who, action, payload, seq)
