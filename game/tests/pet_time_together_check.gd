extends SceneTree
## Headless check for pet time together: the server raises loyalty and bond
## slowly while owner and pet are on the same map and near each other, holds an
## hourly cap per pet, and grants nothing to a strayed, far or captured pet.
## The panel case uses a fake server view to prove the short line and amounts.
## It prints one line per case and finishes with "PET TIME TOGETHER OK".
##
##   godot --headless --path game --script res://tests/pet_time_together_check.gd

const WorldRules := preload("res://server/world_rules.gd")
const RpgMethod := preload("res://rpg/method.gd")
const PetPanelScene := preload("res://rpg/pet_panel.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const PET_ID := "pet-000001"

var failures: Array = []


class FakeHost extends Node:
	var controls = {}
	var view: Dictionary = {}

	func town_visible() -> bool:
		return true

	func game_visible() -> bool:
		return false

	func send(_action: String, _payload: Dictionary) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_case_time_together_raises_both()
	_case_hourly_cap_holds()
	_case_strayed_gains_nothing()
	_case_other_map_gains_nothing()
	_case_captured_gains_nothing()
	await _case_panel_time_line()
	if failures.is_empty():
		print("PET TIME TOGETHER OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("PET TIME TOGETHER FAIL: " + failure)
	quit(1)


func _case_time_together_raises_both() -> void:
	var setup := _setup(failures)
	if setup.is_empty():
		_case("time together raises both", false, "setup failed")
		return
	var rules = setup["rules"]
	var role := String(setup["role"])
	var pet: Dictionary = setup["pet"]
	var cfg: Dictionary = rules.pets._tuning("time_together")
	var step := float(cfg.get("seconds_per_step", 30.0))
	var before_l := int(pet.get("loyalty", 0))
	var before_b := int(pet.get("bond", 0))
	var changed: bool = rules.pets.advance_pets(
		rules.party,
		{role: true},
		step,
		100.0,
		{role: _at_house_place(rules)}
	)
	var after_l := int(pet.get("loyalty", 0))
	var after_b := int(pet.get("bond", 0))
	var view: Dictionary = rules.view("Ash").get("pets", {})
	var rows: Array = view.get("pets", [])
	var line := ""
	if not rows.is_empty():
		line = String((rows[0] as Dictionary).get("time_together_line", ""))
	var ok := (
		changed
		and after_l > before_l
		and after_b > before_b
		and int(pet.get("time_gain_loyalty", 0)) == after_l - before_l
		and int(pet.get("time_gain_bond", 0)) == after_b - before_b
		and line.find("Time together: loyalty up") >= 0
		and line.find(str(after_l - before_l)) >= 0
		and line.find(str(after_b - before_b)) >= 0
	)
	_case(
		"time together raises both",
		ok,
		"changed=%s before=%d/%d after=%d/%d line=%s" % [str(changed), before_l, before_b, after_l, after_b, line]
	)


func _case_hourly_cap_holds() -> void:
	var setup := _setup(failures)
	if setup.is_empty():
		_case("hourly cap holds", false, "setup failed")
		return
	var rules = setup["rules"]
	var role := String(setup["role"])
	var pet: Dictionary = setup["pet"]
	var cfg: Dictionary = rules.pets._tuning("time_together")
	var max_l := int(cfg.get("max_loyalty_per_hour", 4))
	var max_b := int(cfg.get("max_bond_per_hour", 2))
	var before_l := int(pet.get("loyalty", 0))
	var before_b := int(pet.get("bond", 0))
	rules.pets.advance_pets(rules.party, {role: true}, 3600.0, 1000.0, {role: _at_house_place(rules)})
	var capped_l := int(pet.get("loyalty", 0))
	var capped_b := int(pet.get("bond", 0))
	rules.pets.advance_pets(rules.party, {role: true}, 3600.0, 2000.0, {role: _at_house_place(rules)})
	var same_hour_l := int(pet.get("loyalty", 0))
	var same_hour_b := int(pet.get("bond", 0))
	rules.pets.advance_pets(
		rules.party,
		{role: true},
		float(cfg.get("seconds_per_step", 30.0)),
		3700.0,
		{role: _at_house_place(rules)}
	)
	var next_hour_l := int(pet.get("loyalty", 0))
	var next_hour_b := int(pet.get("bond", 0))
	var ok := (
		capped_l == before_l + max_l
		and capped_b == before_b + max_b
		and same_hour_l == capped_l
		and same_hour_b == capped_b
		and next_hour_l > capped_l
		and next_hour_b > capped_b
	)
	_case(
		"hourly cap holds",
		ok,
		"before=%d/%d cap=%d/%d same=%d/%d next=%d/%d" % [
			before_l, before_b, capped_l, capped_b, same_hour_l, same_hour_b, next_hour_l, next_hour_b
		]
	)


func _case_strayed_gains_nothing() -> void:
	var setup := _setup(failures)
	if setup.is_empty():
		_case("strayed pet gains nothing", false, "setup failed")
		return
	var rules = setup["rules"]
	var role := String(setup["role"])
	var pet: Dictionary = setup["pet"]
	pet["state"] = "strayed"
	pet["loyalty"] = 20
	pet["bond"] = 10
	pet["time_acc"] = 0.0
	pet["time_hour"] = -1
	pet["time_hour_loyalty"] = 0
	pet["time_hour_bond"] = 0
	var changed: bool = rules.pets.advance_pets(
		rules.party,
		{role: true},
		3600.0,
		1000.0,
		{role: _at_house_place(rules)}
	)
	var ok := not changed and int(pet.get("loyalty", 0)) == 20 and int(pet.get("bond", 0)) == 10
	_case(
		"strayed pet gains nothing",
		ok,
		"changed=%s loyalty=%d bond=%d" % [str(changed), int(pet.get("loyalty", 0)), int(pet.get("bond", 0))]
	)


func _case_other_map_gains_nothing() -> void:
	var setup := _setup(failures)
	if setup.is_empty():
		_case("pet on another map gains nothing", false, "setup failed")
		return
	var rules = setup["rules"]
	var role := String(setup["role"])
	var pet: Dictionary = setup["pet"]
	var changed: bool = rules.pets.advance_pets(
		rules.party,
		{role: true},
		3600.0,
		1000.0,
		{role: {"map": "town", "x": rules.pets.house_tile.x, "y": rules.pets.house_tile.y}}
	)
	var ok := int(pet.get("loyalty", 0)) == 20 and int(pet.get("bond", 0)) == 10
	_case(
		"pet on another map gains nothing",
		ok,
		"changed=%s loyalty=%d bond=%d" % [str(changed), int(pet.get("loyalty", 0)), int(pet.get("bond", 0))]
	)


func _case_captured_gains_nothing() -> void:
	var setup := _setup(failures)
	if setup.is_empty():
		_case("captured pet gains nothing", false, "setup failed")
		return
	var rules = setup["rules"]
	var role := String(setup["role"])
	var pet: Dictionary = setup["pet"]
	var pet_id := String(pet.get("id", ""))
	var before_l := int(pet.get("loyalty", 0))
	var before_b := int(pet.get("bond", 0))
	pet["state"] = "strayed"
	pet["map"] = rules.pets.house_map
	pet["x"] = rules.pets.stray_tile.x
	pet["y"] = rules.pets.stray_tile.y
	pet["away_seconds"] = 999.0
	rules.players["Ash"]["online"] = false
	rules.players["Birch"]["map"] = rules.pets.house_map
	rules.players["Birch"]["x"] = rules.pets.stray_tile.x
	rules.players["Birch"]["y"] = rules.pets.stray_tile.y
	rules.players["Birch"]["path"] = []
	var birch_char: Dictionary = _character(rules, "Birch")
	var birch_role := String(rules.players["Birch"].get("role", ""))
	rules.set_pet_seed(5)
	var caught: Dictionary = {}
	for attempt in 100:
		caught = rules.pets.catch_stray(
			rules.party,
			birch_char,
			birch_role,
			"Birch",
			rules.pets.house_map,
			rules.pets.stray_tile,
			pet_id,
			"quiet",
			200.0,
			{role: false}
		)
		if bool(caught.get("changed", false)):
			break
	var ash_state: Dictionary = rules.pets.ensure_state(_character(rules, "Ash"))
	var old_list: Array = ash_state.get("list", [])
	rules.players["Ash"]["online"] = true
	rules.pets.advance_pets(
		rules.party,
		{role: true},
		3600.0,
		1000.0,
		{role: _at_house_place(rules)}
	)
	var ok := (
		bool(caught.get("ok", false))
		and bool(caught.get("changed", false))
		and old_list.is_empty()
		and int(pet.get("loyalty", 0)) == before_l
		and int(pet.get("bond", 0)) == before_b
	)
	_case(
		"captured pet gains nothing",
		ok,
		"caught=%s list=%d old=%d/%d now=%d/%d" % [
			str(caught.get("ok", false)),
			old_list.size(),
			before_l,
			before_b,
			int(pet.get("loyalty", 0)),
			int(pet.get("bond", 0)),
		]
	)


func _case_panel_time_line() -> void:
	await process_frame
	var host := FakeHost.new()
	root.add_child(host)
	var panel = PetPanelScene.instantiate()
	host.add_child(panel)
	await process_frame
	panel.setup(null)
	var row := {
		"id": PET_ID,
		"name": "Noble",
		"species": "hearth_hound",
		"intelligence_name": "Normal Creature",
		"owner": "Ash",
		"owner_role": "role_a",
		"mine": true,
		"loyalty": 52,
		"bond": 55,
		"loyalty_word": "loyal",
		"bond_word": "close",
		"loyalty_line": "Loyalty: loyal (52)",
		"bond_line": "Bond: close (55)",
		"state": "home",
		"state_word": "at home in the pet house",
		"away_seconds": 0.0,
		"time_gain_loyalty": 2,
		"time_gain_bond": 1,
		"time_together_line": "PLACEHOLDER: Time together: loyalty up 2, bond up 1.",
		"near_house": true,
	}
	var view := {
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
		"pets": [row],
		"all_pets": [row],
		"strays": [],
		"species": [],
		"strategies": [],
		"capture": {"targets": [], "can_catch": false, "refusal": "No strayed pet is nearby to catch."},
	}
	panel.show_pets(view, "")
	panel.open("pets")
	await process_frame
	var text: String = panel.panel_text()
	var ok := (
		text.find("Trust: loyal") >= 0
		and text.find("Loyalty: loyal (52)") >= 0
		and text.find("Bond: close (55)") >= 0
		and text.find("Time together: loyalty up 2, bond up 1.") >= 0
		and text.find("PLACEHOLDER:") < 0
	)
	_case("panel shows time together line", ok, "text=" + text)
	panel.queue_free()
	host.queue_free()
	await process_frame


func _setup(_fail: Array) -> Dictionary:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		return {}
	rules.join("Ash", 1)
	rules.join("Birch", 2)
	_at_house(rules, "Ash")
	rules.set_pet_seed(17)
	var character: Dictionary = _character(rules, "Ash")
	for attempt in 60:
		_send(rules, "Ash", "pet_capture", {"species": "hearth_hound", "approach": "calm"})
		if not (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
			break
	var state: Dictionary = rules.pets.ensure_state(character)
	var list: Array = state.get("list", [])
	if list.is_empty():
		return {}
	var pet: Dictionary = list[0]
	pet["loyalty"] = 20
	pet["bond"] = 10
	pet["state"] = "home"
	pet["map"] = rules.pets.house_map
	pet["x"] = rules.pets.house_tile.x
	pet["y"] = rules.pets.house_tile.y
	pet["away_seconds"] = 0.0
	pet["away_loss_acc"] = 0.0
	pet["time_acc"] = 0.0
	pet["time_hour"] = -1
	pet["time_hour_loyalty"] = 0
	pet["time_hour_bond"] = 0
	pet["time_gain_loyalty"] = 0
	pet["time_gain_bond"] = 0
	var role := String(rules.players["Ash"].get("role", ""))
	return {"rules": rules, "role": role, "pet": pet}


func _at_house_place(rules) -> Dictionary:
	return {
		"map": rules.pets.house_map,
		"x": rules.pets.house_tile.x,
		"y": rules.pets.house_tile.y,
	}


func _character(rules, who: String) -> Dictionary:
	var role := String(rules.players[who].get("role", ""))
	return RpgMethod.character(rules.party, role)


func _at_house(rules, who: String) -> void:
	rules.players[who]["map"] = rules.pets.house_map
	rules.players[who]["x"] = rules.pets.house_tile.x
	rules.players[who]["y"] = rules.pets.house_tile.y
	rules.players[who]["path"] = []


func _send(rules, who: String, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(rules.players[who].get("seq", 0)) + 1
	return rules.handle(who, action, payload, seq)


func _case(name: String, ok: bool, detail: String) -> void:
	if ok:
		print("PET TIME TOGETHER CASE " + name + ": OK")
		return
	print("PET TIME TOGETHER CASE " + name + ": FAIL " + detail)
	failures.append(name + ": " + detail)
