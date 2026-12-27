extends RefCounted
## Headless checks for the forge and weapon panel.
##
## The checks read game/world/weapons.json and the real server view, then
## prove the panel shows the data from those two sources: every design, part,
## material, heat and quench, the plain weapon words, the trait list, enhance
## and harden cost and risk, the plain lack line, and the law refusal on a gun
## item. A server or data rename breaks these checks, not the panel.

const WorldRules := preload("res://server/world_rules.gd")
const WeaponPanelScene := preload("res://rpg/weapon_panel.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const CONFIG_PATH := "res://world/weapons.json"


static func run(root: Node, fail: Callable) -> void:
	var config := _json_file(CONFIG_PATH)
	if config.is_empty():
		fail.call("weapon panel check could not read weapons.json")
		return
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		fail.call("weapon panel rules did not start: " + str(rules.errors))
		return
	rules.join("Ash", 1)
	_at_forge(rules)
	var view: Dictionary = rules.view("Ash")
	var weapons_view: Dictionary = view.get("weapons", {})
	if weapons_view.is_empty():
		fail.call("the weapon panel check got no weapons view")
		return
	var panel = WeaponPanelScene.instantiate()
	root.add_child(panel)
	await root.get_tree().process_frame
	panel.setup(null)
	panel.show_weapons(weapons_view, "")
	_check_forge_tab(panel, weapons_view, config, fail)
	var payload: Dictionary = panel.forge_payload()
	var seq := 0
	rules.weapons.set_seed(1)
	seq += 1
	rules.handle("Ash", "weapon_make", payload, seq)
	var made_view: Dictionary = rules.view("Ash")
	var records: Array = (made_view.get("weapons", {}) as Dictionary).get("weapons", [])
	if records.is_empty():
		fail.call("the weapon panel check could not make a weapon")
		panel.queue_free()
		return
	var record: Dictionary = records[0]
	var weapon_id := String(record.get("id", ""))
	_check_weapons_tab(panel, made_view, config, weapon_id, fail)
	_check_enhance_tab(panel, made_view, config, weapon_id, fail)
	_check_harden_tab(panel, made_view, config, weapon_id, fail)
	_check_view_names(panel, made_view, config, fail)
	_check_gun_rule(panel, rules, config, fail)
	panel.queue_free()
	await root.get_tree().process_frame


static func _plain(raw: String) -> String:
	var text := raw.strip_edges()
	if text.begins_with("PLACEHOLDER:"):
		text = text.substr("PLACEHOLDER:".length()).strip_edges()
	return text


static func _json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return json.data as Dictionary if typeof(json.data) == TYPE_DICTIONARY else {}


static func _at_forge(rules) -> void:
	rules.players["Ash"]["x"] = rules.weapons.forge_tile.x
	rules.players["Ash"]["y"] = rules.weapons.forge_tile.y
	rules.players["Ash"]["path"] = []
	rules.players["Ash"]["map"] = WorldRules.TOWN_MAP


static func _config_name(config: Dictionary, key: String, item_id: String) -> String:
	var raw: Variant = config.get(key, [])
	if typeof(raw) != TYPE_ARRAY:
		return ""
	for entry: Variant in raw:
		if typeof(entry) == TYPE_DICTIONARY and String((entry as Dictionary).get("id", "")) == item_id:
			return _plain(String((entry as Dictionary).get("name", item_id)))
	return ""


static func _option_ids(panel, key: String) -> Array:
	var option: OptionButton = panel.option_for(key)
	var out: Array = []
	if option == null:
		return out
	for index in option.item_count:
		out.append(String(option.get_item_metadata(index)))
	return out


static func _option_texts(panel, key: String) -> Array:
	var option: OptionButton = panel.option_for(key)
	var out: Array = []
	if option == null:
		return out
	for index in option.item_count:
		out.append(option.get_item_text(index))
	return out


static func _list_has(rows: Array, name: String) -> bool:
	for raw: Variant in rows:
		if String(raw).find(name) >= 0:
			return true
	return false


static func _check_forge_tab(panel, weapons_view: Dictionary, config: Dictionary, fail: Callable) -> void:
	panel.set_tab("forge")
	var text: String = panel.panel_text()
	var forge_name := _plain(String((config.get("forge", {}) as Dictionary).get("name", "")))
	if not forge_name.is_empty() and text.find(forge_name) < 0:
		fail.call("the forge panel title does not use the forge name from weapons.json: " + forge_name)
	var skill_line := _plain(String((weapons_view.get("skill", {}) as Dictionary).get("line", "")))
	if not skill_line.is_empty() and text.find(skill_line) < 0:
		fail.call("the forge panel does not show the server skill line: " + skill_line)
	var design_texts: Array = _option_texts(panel, "design")
	for raw: Variant in weapons_view.get("designs", []):
		var row: Dictionary = raw
		var name := _plain(String(row.get("name", "")))
		if not name.is_empty() and not _list_has(design_texts, name):
			fail.call("the forge panel does not list the server design: " + name)
	for slot: String in ["head", "guard", "grip"]:
		var part_texts: Array = _option_texts(panel, slot)
		for raw: Variant in (weapons_view.get("parts", {}) as Dictionary).get(slot, []):
			var row: Dictionary = raw
			var name := _plain(String(row.get("name", "")))
			if not name.is_empty() and not _list_has(part_texts, name):
				fail.call("the forge panel does not list the " + slot + " part: " + name)
	var material_texts: Array = _option_texts(panel, "head_material")
	for raw: Variant in weapons_view.get("materials", []):
		var row: Dictionary = raw
		var name := _plain(String(row.get("name", "")))
		if not name.is_empty() and not _list_has(material_texts, name):
			fail.call("the forge panel does not list the material: " + name)
	for key: String in ["heats", "quenches"]:
		var option_key := "heat" if key == "heats" else "quench"
		var process_texts: Array = _option_texts(panel, option_key)
		for raw: Variant in config.get(key, []):
			var row: Dictionary = raw
			var name := _plain(String(row.get("name", "")))
			if not name.is_empty() and not _list_has(process_texts, name):
				fail.call("the forge panel does not list " + key + " from weapons.json: " + name)
	var gun_rule: Dictionary = weapons_view.get("gun_rule", {})
	var gun_ids: Array = []
	for raw: Variant in gun_rule.get("designs", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var gun_id := String((raw as Dictionary).get("id", ""))
		var gun_name := _plain(String((raw as Dictionary).get("name", "")))
		gun_ids.append(gun_id)
		if not gun_name.is_empty() and text.find(gun_name) >= 0:
			fail.call("a gun design name appears in the forge design list: " + gun_name)
	for raw: Variant in config.get("gun_rule", {}).get("designs", []):
		if typeof(raw) == TYPE_DICTIONARY:
			gun_ids.append(String((raw as Dictionary).get("id", "")))
	for option_id: Variant in _option_ids(panel, "design"):
		if gun_ids.has(String(option_id)):
			fail.call("a gun design id appears in the forge design options: " + String(option_id))
	for option_text: Variant in design_texts:
		for raw: Variant in gun_rule.get("designs", []):
			var gun_name := _plain(String((raw as Dictionary).get("name", "")))
			if not gun_name.is_empty() and String(option_text).find(gun_name) >= 0:
				fail.call("a gun design name appears in the forge options: " + gun_name)
	# Locked design shows a plain line and never sends a make action.
	var locked_id := ""
	for raw: Variant in weapons_view.get("designs", []):
		var row: Dictionary = raw
		if not bool(row.get("available", true)):
			locked_id = String(row.get("id", ""))
			break
	if not locked_id.is_empty():
		if not panel.select_option("design", locked_id):
			fail.call("the forge panel could not select the locked design: " + locked_id)
		var locked_text: String = panel.panel_text()
		if locked_text.find("Not yet discovered") < 0:
			fail.call("a locked design has no plain not discovered line")
		var make_button: Button = panel.action_button("make")
		if make_button == null or not make_button.disabled:
			fail.call("the Make button is still enabled for a locked design")
		if make_button != null:
			make_button.pressed.emit()
		for raw: Variant in panel.sent_actions():
			if String((raw as Dictionary).get("action", "")) == "weapon_make":
				fail.call("the panel sent a make action for a locked design")
	# Pick every available choice and make: the payload is the chosen ids only.
	var design_id := ""
	for raw: Variant in weapons_view.get("designs", []):
		var row: Dictionary = raw
		if bool(row.get("available", false)):
			design_id = String(row.get("id", ""))
			break
	if design_id.is_empty():
		fail.call("the forge panel check found no available design")
		return
	panel.select_option("design", design_id)
	for slot: String in ["head", "guard", "grip"]:
		var parts: Array = (weapons_view.get("parts", {}) as Dictionary).get(slot, [])
		if not parts.is_empty():
			panel.select_option(slot, String((parts[parts.size() - 1] as Dictionary).get("id", "")))
		var mats: Array = weapons_view.get("materials", [])
		var material_id := ""
		for raw: Variant in mats:
			var row: Dictionary = raw
			if int(row.get("count", 0)) > 1:
				material_id = String(row.get("id", ""))
				break
		if material_id.is_empty() and not mats.is_empty():
			material_id = String((mats[0] as Dictionary).get("id", ""))
		panel.select_option(slot + "_material", material_id)
	var heats: Array = config.get("heats", [])
	var quenches: Array = config.get("quenches", [])
	if not heats.is_empty():
		panel.select_option("heat", String((heats[heats.size() - 1] as Dictionary).get("id", "")))
	if not quenches.is_empty():
		panel.select_option("quench", String((quenches[quenches.size() - 1] as Dictionary).get("id", "")))
	var block_line: Label = panel.find_child("ForgeBlockLine", true, false) as Label
	if block_line != null and not block_line.text.is_empty():
		fail.call("the forge panel blocks a complete build: " + block_line.text)
	var make: Button = panel.action_button("make")
	if make == null or make.disabled:
		fail.call("the Make button is disabled with every choice picked")
	else:
		make.pressed.emit()
	var sent: Array = panel.sent_actions()
	if sent.is_empty():
		fail.call("pressing Make sent no server action")
		return
	var last: Dictionary = sent[sent.size() - 1]
	var sent_payload: Dictionary = last.get("payload", {})
	if String(last.get("action", "")) != "weapon_make":
		fail.call("the forge Make button sent the wrong action: " + str(last))
	if String(sent_payload.get("design", "")) != design_id:
		fail.call("the forge Make payload has the wrong design: " + str(sent_payload))
	for slot: String in ["head", "guard", "grip"]:
		if typeof(sent_payload.get("parts", {})) != TYPE_DICTIONARY:
			fail.call("the forge Make payload has no parts: " + str(sent_payload))
			break
		if not (sent_payload.get("parts", {}) as Dictionary).has(slot):
			fail.call("the forge Make payload is missing the " + slot + " part")
		if not (sent_payload.get("materials", {}) as Dictionary).has(slot):
			fail.call("the forge Make payload is missing the " + slot + " material")
	if String(sent_payload.get("heat", "")).is_empty() or String(sent_payload.get("quench", "")).is_empty():
		fail.call("the forge Make payload is missing heat or quench")


static func _check_weapons_tab(
	panel, view: Dictionary, _config: Dictionary, weapon_id: String, fail: Callable
) -> void:
	var weapons_view: Dictionary = view.get("weapons", {})
	panel.show_weapons(weapons_view, "")
	panel.set_tab("weapons")
	var text: String = panel.panel_text()
	var records: Array = weapons_view.get("weapons", [])
	if records.is_empty():
		fail.call("the weapons tab check has no weapon record")
		return
	var record: Dictionary = records[0]
	var design_name := _plain(String(record.get("design_name", "")))
	if not design_name.is_empty() and text.find(design_name) < 0:
		fail.call("the weapon panel does not show the server design name: " + design_name)
	for phrase: String in ["Weight:", "Reach:", "Speed:", "Damage:", "Poise:", "Wear:", "Repair need:", "Traits:"]:
		if text.find(phrase) < 0:
			fail.call("the weapon panel is missing a plain stat line: " + phrase)
	for label: Label in _labels(panel):
		if label.name.begins_with("WeaponStat_"):
			if _has_digit(label.text):
				fail.call("a weapon stat line shows a raw number instead of plain words: " + label.text)
	var traits: Array = weapons_view.get("traits", [])
	if traits.is_empty():
		fail.call("the server weapons view has no trait list")
		return
	var renamed := (weapons_view as Dictionary).duplicate(true)
	var first_trait: Dictionary = (renamed.get("traits", []) as Array)[0]
	first_trait["name"] = "PLACEHOLDER: Renamed Trait"
	panel.show_weapons(renamed, "")
	panel.set_tab("weapons")
	text = panel.panel_text()
	if text.find("Renamed Trait") < 0:
		fail.call("the trait list does not read the server trait name")
	for raw: Variant in renamed.get("traits", []):
		var row: Dictionary = raw
		var name := _plain(String(row.get("name", "")))
		if not name.is_empty() and text.find(name) < 0:
			fail.call("the weapon panel is missing a server trait list row: " + name)
	if text.find("Trait list") < 0:
		fail.call("the weapons tab has no trait list heading")
	if weapon_id.is_empty():
		fail.call("the weapon panel check has no weapon id")


static func _has_digit(text: String) -> bool:
	for i in text.length():
		if text.unicode_at(i) >= 48 and text.unicode_at(i) <= 57:
			return true
	return false


static func _labels(node: Node) -> Array:
	var out: Array = []
	if node is Label:
		out.append(node)
	for child: Node in node.get_children():
		out.append_array(_labels(child))
	return out


static func _check_enhance_tab(
	panel, view: Dictionary, config: Dictionary, weapon_id: String, fail: Callable
) -> void:
	var weapons_view: Dictionary = view.get("weapons", {})
	panel.show_weapons(weapons_view, "")
	panel.select_weapon(weapon_id)
	panel.set_tab("enhance")
	var text: String = panel.panel_text()
	var enhance_cfg: Dictionary = config.get("enhance", {})
	var material_id := String(enhance_cfg.get("material", ""))
	var material_name := ""
	for raw: Variant in weapons_view.get("materials", []):
		var row: Dictionary = raw
		if String(row.get("id", "")) == material_id:
			material_name = _plain(String(row.get("name", "")))
			break
	if material_name.is_empty():
		material_name = _config_name(config, "materials", material_id)
	var cost_label: Label = panel.find_child("CostLine", true, false) as Label
	var risk_label: Label = panel.find_child("RiskLine", true, false) as Label
	if cost_label == null or cost_label.text.find("Cost:") < 0:
		fail.call("the enhance step does not show its cost line")
	elif cost_label.text.find(material_name) < 0:
		fail.call("the enhance cost line does not name its material from data: " + cost_label.text)
	if risk_label == null or risk_label.text.find("Risk:") < 0:
		fail.call("the enhance step does not show its risk line")
	elif risk_label.text.find("%") < 0 or risk_label.text.find("On failure") < 0:
		fail.call("the enhance risk line does not show the chance and failure risk: " + risk_label.text)
	var button: Button = panel.action_button("enhance")
	if button == null or button.disabled:
		fail.call("the Enhance button is disabled when the cost is in stock")
	else:
		button.pressed.emit()
	var sent: Array = panel.sent_actions()
	if sent.is_empty():
		fail.call("the Enhance button sent no server action")
	else:
		var last: Dictionary = sent[sent.size() - 1]
		if String(last.get("action", "")) != "weapon_enhance":
			fail.call("the Enhance button sent the wrong action: " + str(last))
		var payload: Dictionary = last.get("payload", {})
		if String(payload.get("weapon", "")) != weapon_id:
			fail.call("the Enhance payload has the wrong weapon: " + str(payload))
		if String(payload.get("mode", "")) != "stat":
			fail.call("the Enhance payload has no stat mode: " + str(payload))
	# Empty the material stock: a plain lack line and no action.
	var empty := (weapons_view as Dictionary).duplicate(true)
	for raw: Variant in empty.get("materials", []):
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary)["count"] = 0
	panel.show_weapons(empty, "")
	panel.select_weapon(weapon_id)
	panel.set_tab("enhance")
	var lack: Label = panel.find_child("LackLine", true, false) as Label
	if lack == null or lack.text.find("You lack") < 0:
		fail.call("the enhance step has no plain lack line when the cost is missing")
	elif lack.text.find(material_name) < 0:
		fail.call("the enhance lack line does not name the missing material: " + lack.text)
	var blocked: Button = panel.action_button("enhance")
	if blocked == null or not blocked.disabled:
		fail.call("the Enhance button is still enabled when the material is missing")
	text = panel.panel_text()
	if text.find("Cost:") < 0 or text.find("Risk:") < 0:
		fail.call("the enhance cost or risk disappears when the material is missing")


static func _check_harden_tab(
	panel, view: Dictionary, config: Dictionary, weapon_id: String, fail: Callable
) -> void:
	var weapons_view: Dictionary = view.get("weapons", {})
	var record: Dictionary = _record_by_id(weapons_view, weapon_id)
	if record.is_empty():
		fail.call("the harden check has no weapon record")
		return
	panel.show_weapons(weapons_view, "")
	panel.set_harden_weapon(weapon_id)
	panel.set_tab("harden")
	var text: String = panel.panel_text()
	var cost_label: Label = panel.find_child("CostLine", true, false) as Label
	var risk_label: Label = panel.find_child("RiskLine", true, false) as Label
	var skill_name := _plain(String((weapons_view.get("skill", {}) as Dictionary).get("name", "")))
	if cost_label == null or cost_label.text.find("Cost:") < 0:
		fail.call("the harden step does not show its cost line")
	elif not skill_name.is_empty() and cost_label.text.find(skill_name) < 0:
		fail.call("the harden cost line does not use the server skill name: " + cost_label.text)
	if risk_label == null or risk_label.text.find("Risk:") < 0:
		fail.call("the harden step does not show its risk line")
	elif risk_label.text.find("permanent") < 0:
		fail.call("the harden risk line does not say the change is permanent: " + risk_label.text)
	var button: Button = panel.action_button("harden")
	if button == null or button.disabled:
		fail.call("the Harden button is disabled before the step limit")
	else:
		button.pressed.emit()
	var sent: Array = panel.sent_actions()
	if sent.is_empty() or String((sent[sent.size() - 1] as Dictionary).get("action", "")) != "weapon_harden":
		fail.call("the Harden button did not send a weapon_harden action")
	elif String(((sent[sent.size() - 1] as Dictionary).get("payload", {}) as Dictionary).get("weapon", "")) != weapon_id:
		fail.call("the harden payload has the wrong weapon: " + str(sent[sent.size() - 1]))
	# At the data's step limit: plain line and disabled button.
	var max_steps := int((config.get("hardening", {}) as Dictionary).get("max_steps", 0))
	if max_steps <= 0:
		fail.call("weapons.json hardening has no steps")
		return
	var maxed := (weapons_view as Dictionary).duplicate(true)
	var maxed_record: Dictionary = _record_by_id(maxed, weapon_id)
	maxed_record["hardening"] = max_steps
	panel.show_weapons(maxed, "")
	panel.set_harden_weapon(weapon_id)
	panel.set_tab("harden")
	text = panel.panel_text()
	if text.find("cannot be hardened further") < 0:
		fail.call("the harden step has no plain line at the data step limit")
	var full_button: Button = panel.action_button("harden")
	if full_button == null or not full_button.disabled:
		fail.call("the Harden button is still enabled at the data step limit")


static func _record_by_id(weapons_view: Dictionary, weapon_id: String) -> Dictionary:
	for raw: Variant in weapons_view.get("weapons", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == weapon_id:
			return raw as Dictionary
	return {}


static func _check_view_names(
	panel, view: Dictionary, _config: Dictionary, fail: Callable
) -> void:
	var weapons_view: Dictionary = view.get("weapons", {})
	var renamed := (weapons_view as Dictionary).duplicate(true)
	if not (renamed.get("materials", []) as Array).is_empty():
		(renamed["materials"] as Array)[0]["name"] = "PLACEHOLDER: Renamed Metal"
	if not (renamed.get("parts", {}) as Dictionary).is_empty():
		var head_rows: Array = (renamed["parts"] as Dictionary).get("head", [])
		if not head_rows.is_empty():
			(head_rows[0] as Dictionary)["name"] = "PLACEHOLDER: Renamed Head Part"
	panel.show_weapons(renamed, "")
	panel.set_tab("forge")
	var material_texts: Array = _option_texts(panel, "head_material")
	var head_texts: Array = _option_texts(panel, "head")
	if not _list_has(material_texts, "Renamed Metal"):
		fail.call("the forge panel does not read a renamed material from the server view")
	if not _list_has(head_texts, "Renamed Head Part"):
		fail.call("the forge panel does not read a renamed part from the server view")


static func _check_gun_rule(panel, rules, config: Dictionary, fail: Callable) -> void:
	if rules.weapons.gun_design_order.is_empty():
		fail.call("the gun rule check has no gun pattern")
		return
	var gun_id := String(rules.weapons.gun_design_order[0])
	var gun_name := _plain(String((config.get("gun_rule", {}).get("designs", []) as Array)[0].get("name", "")))
	var found_seed := -1
	for seed_value in range(1, 400):
		var scratch := {}
		rules.weapons.set_seed(seed_value)
		var res: Dictionary = rules.weapons.grant_gun(
			scratch, gun_id, "elite", {"kind": "elite", "rank": 2}, 0.0
		)
		if bool(res.get("ok", false)):
			found_seed = seed_value
			break
	if found_seed < 0:
		fail.call("the panel check could not find a seed for a rare gun grant")
		return
	rules.weapons.set_seed(found_seed)
	var granted: Dictionary = rules.grant_gun(
		"Ash", gun_id, "elite", {"kind": "elite", "rank": 2}
	)
	if not bool(granted.get("ok", false)):
		fail.call("the panel check could not grant the gun: " + str(granted))
		return
	var gun_weapon_id := String((granted.get("weapon", {}) as Dictionary).get("id", ""))
	rules.handle(
		"Ash", "weapon_carry", {"weapon": gun_weapon_id, "concealed": false},
		int(rules.players["Ash"].get("seq", 0)) + 1
	)
	var view: Dictionary = rules.view("Ash")
	var weapons_view: Dictionary = view.get("weapons", {})
	var refusal := _plain(
		String((weapons_view.get("gun_rule", {}) as Dictionary).get("open_carry_refusal", ""))
	)
	if refusal.is_empty():
		fail.call("the server gun rule view has no refusal line")
	panel.show_weapons(weapons_view, "")
	panel.set_tab("forge")
	var forge_text: String = panel.panel_text()
	if not gun_name.is_empty() and forge_text.find(gun_name) >= 0:
		fail.call("the gun pattern name appears in the forge tab: " + gun_name)
	for option_id: Variant in _option_ids(panel, "design"):
		if String(option_id) == gun_id:
			fail.call("the gun pattern id appears in the forge design options")
	if not gun_name.is_empty() and _list_has(_option_texts(panel, "design"), gun_name):
		fail.call("the gun pattern name appears in the forge design options")
	panel.set_tab("weapons")
	var text: String = panel.panel_text()
	if not gun_name.is_empty() and text.find(gun_name) < 0:
		fail.call("the gun item does not show its name in the weapon panel: " + gun_name)
	if text.find("Law refusal:") < 0:
		fail.call("the gun item has no plain law refusal line")
	if text.find(refusal) < 0:
		fail.call("the gun item does not show the server law refusal line: " + refusal)
	var gun_record: Dictionary = _record_by_id(weapons_view, gun_weapon_id)
	if gun_record.is_empty():
		fail.call("the gun item is not in the server weapons list")
	panel.set_tab("enhance")
	panel.select_weapon(gun_weapon_id)
	panel.set_tab("enhance")
	if (panel.panel_text() as String).find(refusal) < 0:
		fail.call("the enhance tab for a gun does not show the law refusal")
	var shop_text := FileAccess.get_file_as_string("res://world/shop.json")
	if shop_text.find(gun_id) >= 0 or (not gun_name.is_empty() and shop_text.find(gun_name) >= 0):
		fail.call("a gun pattern appears in the shop data")
