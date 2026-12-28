extends RefCounted
## Headless checks for the magic panel. The checks read the real server magic
## view and prove the panel shows the hidden ways, no trainer in town, study
## progress, rank proof gates, prices and limits in plain words, and sends
## every action to the server with the chosen way or spell.

const WorldRules := preload("res://server/world_rules.gd")
const MagicPanelScene := preload("res://rpg/magic_panel.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const MARK_TILE := Vector2i(24, 2)


static func run(root: Node, fail: Callable) -> void:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		fail.call("magic panel rules did not start: " + str(rules.errors))
		return
	rules.now_time = 1000.0
	rules.env.set_time(1, 20 * 60)
	rules.join("Ash", 1)
	rules.players["Ash"]["map"] = "shore"
	rules.players["Ash"]["x"] = MARK_TILE.x
	rules.players["Ash"]["y"] = MARK_TILE.y
	var view: Dictionary = rules.view("Ash").get("magic", {})
	if view.is_empty():
		fail.call("the magic panel check got no magic view")
		return
	if view.has("now"):
		fail.call("the magic view exposes the raw server clock")
	var raw_text := String(view.get("text", ""))
	if raw_text.find("PLACEHOLDER:") >= 0:
		fail.call("the magic view text shows a raw PLACEHOLDER prefix: " + raw_text)
	var panel = MagicPanelScene.instantiate()
	root.add_child(panel)
	await root.get_tree().process_frame
	panel.setup(null)
	panel.show_magic(view, "")
	panel.open("ways")
	await root.get_tree().process_frame
	var ways_text: String = panel.panel_text()
	for phrase: String in [
		"Magic",
		"Ways into magic",
		"no trainer in town and no menu",
		"Hidden Mark",
		"The hour fits now",
		"Price for this way in",
		"Ways",
		"Study",
		"Spells",
	]:
		if ways_text.find(phrase) < 0:
			fail.call("the magic ways tab is missing: " + phrase)
	if ways_text.find("PLACEHOLDER:") >= 0:
		fail.call("the magic ways tab shows a raw PLACEHOLDER prefix")
	var way_option: OptionButton = panel.option_for("way")
	if way_option == null or way_option.item_count < 1:
		fail.call("the magic ways tab has no way choice")
	else:
		var way_id := String(way_option.get_item_metadata(way_option.selected))
		if way_id != "hidden_mark":
			fail.call("the magic ways tab did not choose the near hidden mark: " + way_id)
	# Using the hidden way sends the server action with the way id.
	panel.clear_sent()
	var way_button: Button = panel.action_button("way")
	if way_button == null:
		fail.call("the magic ways tab has no way button")
	elif way_button.disabled:
		fail.call("the magic way button is disabled before the way is open")
	else:
		way_button.pressed.emit()
		await root.get_tree().process_frame
		var sent: Array = panel.sent_actions()
		if sent.is_empty() or String((sent[0] as Dictionary).get("action", "")) != "magic_way":
			fail.call("the magic way button did not send magic_way: " + str(sent))
		elif String((sent[0] as Dictionary).get("payload", {}).get("way", "")) != "hidden_mark":
			fail.call("the magic way button sent the wrong way id: " + str(sent))
	# Use the way for real on the server and show its opened state.
	var seq := int(rules.players["Ash"].get("seq", 0)) + 1
	var opened: Dictionary = rules.handle("Ash", "magic_way", {"way": "hidden_mark"}, seq)
	if String(opened.get("ignored", "")) != "":
		fail.call("the panel check could not open the hidden mark: " + str(opened.get("ignored", "")))
		return
	panel.show_magic(rules.view("Ash").get("magic", {}), String(opened.get("line", "")))
	await root.get_tree().process_frame
	var open_text: String = panel.panel_text()
	for phrase: String in ["This way is open", "study here at the fitting hour"]:
		if open_text.find(phrase) < 0:
			fail.call("the magic ways tab misses the opened way line: " + phrase)
	var opened_button: Button = panel.action_button("way")
	if opened_button == null or not opened_button.disabled:
		fail.call("the magic way button is not disabled after the way is open")
	# Study tab shows progress, proof, study time, price, limit and actions.
	panel.set_tab("study")
	await root.get_tree().process_frame
	var study_text: String = panel.panel_text()
	for phrase: String in [
		"Study and rank gates",
		"Practice step",
		"Progress:",
		"Proof:",
		"Study time:",
		"Learning price:",
		"Limit when cast:",
		"Study the lesson",
		"Practice a little",
		"Show you understand",
		"Learn this spell",
		"Four parts of this spell",
		"Theory:",
		"Form:",
		"Word:",
		"Feel:",
		"Study or learn the chosen part here",
		"Practise the chosen part without casting",
	]:
		if study_text.find(phrase) < 0:
			fail.call("the magic study tab is missing: " + phrase)
	var spell_option: OptionButton = panel.option_for("spell")
	if spell_option == null or spell_option.item_count != 4:
		fail.call("the magic study tab does not list four spells")
	panel.clear_sent()
	var practice_button: Button = panel.action_button("practice")
	if practice_button == null:
		fail.call("the magic study tab has no practice button")
	else:
		practice_button.pressed.emit()
		await root.get_tree().process_frame
		var sent: Array = panel.sent_actions()
		if sent.is_empty() or String((sent[0] as Dictionary).get("action", "")) != "magic_practice":
			fail.call("the practice button did not send magic_practice: " + str(sent))
		else:
			var payload: Dictionary = sent[0].get("payload", {})
			if String(payload.get("spell", "")) != "bend_lock" or String(payload.get("way", "")) != "hidden_mark":
				fail.call("the practice button sent the wrong choices: " + str(payload))
	# Spells tab: cast is disabled before the spell is learned.
	panel.set_tab("spells")
	await root.get_tree().process_frame
	var spells_text: String = panel.panel_text()
	for phrase: String in [
		"Known spells",
		"No starting character knows any magic",
		"Price:",
		"Limit:",
		"No spell is bending the world right now",
		"Cast this spell",
	]:
		if spells_text.find(phrase) < 0:
			fail.call("the magic spells tab is missing: " + phrase)
	var cast_button: Button = panel.action_button("cast")
	if cast_button == null or not cast_button.disabled:
		fail.call("the cast button is not disabled before the spell is learned")
	# The server refusal comes back as a plain line in the panel.
	var seq2 := int(rules.players["Ash"].get("seq", 0)) + 1
	var early: Dictionary = rules.handle("Ash", "magic_cast", {"spell": "bend_lock"}, seq2)
	var refusal := String(early.get("ignored", ""))
	if refusal.is_empty():
		fail.call("casting an unlearned spell gave no plain server refusal")
	else:
		panel.show_magic(rules.view("Ash").get("magic", {}), refusal)
		await root.get_tree().process_frame
		if panel.status_line().find(refusal) < 0:
			fail.call("the magic panel did not show the server refusal line: " + refusal)
	# With the spell learned in view, cast sends the chosen spell id.
	var character: Dictionary = rules.party["characters"][String(rules.players["Ash"].get("role", ""))]
	var state: Dictionary = rules.magic.ensure_state(character)
	var known: Array = state.get("known", [])
	if not known.has("bend_lock"):
		known.append("bend_lock")
	state["known"] = known
	state["progress"] = {"bend_lock": 100}
	state["parts"] = {"bend_lock": {"theory": 100, "form": 100, "word": 100, "feel": 100}}
	panel.show_magic(rules.view("Ash").get("magic", {}), "")
	panel.set_tab("spells")
	panel.select_spell("bend_lock")
	await root.get_tree().process_frame
	var learned_button: Button = panel.action_button("cast")
	if learned_button == null or learned_button.disabled:
		fail.call("the cast button stays disabled after the spell is learned")
	else:
		panel.clear_sent()
		learned_button.pressed.emit()
		await root.get_tree().process_frame
		var sent: Array = panel.sent_actions()
		if sent.is_empty() or String((sent[0] as Dictionary).get("action", "")) != "magic_cast":
			fail.call("the cast button did not send magic_cast: " + str(sent))
		elif String((sent[0] as Dictionary).get("payload", {}).get("spell", "")) != "bend_lock":
			fail.call("the cast button sent the wrong spell id: " + str(sent))
	# A fresh player in town sees no near way and the plain hint lines.
	var other = WorldRules.new()
	if other.start(CHAPTER):
		other.now_time = 1000.0
		other.env.set_time(1, 12 * 60)
		other.join("Birch", 2)
		var other_view: Dictionary = other.view("Birch").get("magic", {})
		panel.show_magic(other_view, "")
		panel.set_tab("ways")
		await root.get_tree().process_frame
		var empty_text: String = panel.panel_text()
		for phrase: String in [
			"No hidden way in is close enough to use here",
			"You have not found a way into magic yet",
		]:
			if empty_text.find(phrase) < 0:
				fail.call("the magic panel in town is missing: " + phrase)
	panel.queue_free()
