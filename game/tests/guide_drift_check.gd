extends SceneTree
## Headless drift check for docs/PLAY-GUIDE.md.
##
## Every command name, file path and map name in the guide must exist in the
## game data and code. Every coordinate in the guide must match the data files.
## Small mutations prove each kind of drift is caught.
##
##   godot --headless --path game --script res://tests/guide_drift_check.gd
##
## Prints "GUIDE OK" and exits 0, or lists failures and exits 1.

const MapLoader := preload("res://world/map.gd")
const WorldRest := preload("res://server/world_rest.gd")
const WorldWork := preload("res://server/world_work.gd")
const WorldLife := preload("res://server/world_life.gd")
const WorldShop := preload("res://server/world_shop.gd")
const WorldInteractives := preload("res://server/world_interactives.gd")

const GUIDE_PATH := "docs/PLAY-GUIDE.md"
const COMMANDS := [
	"say",
	"who",
	"nearby",
	"board",
	"board add",
	"board remove",
	"trade",
	"trade accept",
	"trade decline",
	"trade change",
	"bank",
	"bank deposit",
	"bank withdraw",
	"drop",
	"take",
	"work",
	"rest",
	"skills",
	"discoveries",
	"shop",
	"talk",
	"talk shopkeeper",
	"use",
	"interact",
	"buy",
	"sell",
	"fight",
	"fight accept",
	"fight decline",
	"fight creature",
	"party",
	"party accept",
	"party decline",
	"party leave",
	"party kick",
	"exit",
	"travel",
	"use_exit",
]
const KEY_WORDS := [
	"J", "W", "A", "S", "D", "Escape", "M", "Back", "E", "R", "G", "P", "F", "X", "Space", "Y", "1", "0", "K", "V", "O", "Start", "[", "]"]
const STATE_WORDS := ["taken", "ready", "open", "closed", "lit"]

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var repo_root := _repo_root()
	var guide := _read_text(repo_root.path_join(GUIDE_PATH))
	if guide.is_empty():
		_fail("the guide is missing or empty: " + GUIDE_PATH)
		_finish()
		return
	var data := _load_data(repo_root)
	_check_guide_text(guide, data, repo_root, failures)
	_self_tests(guide, data, repo_root)
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("GUIDE OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("GUIDE FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _repo_root() -> String:
	var project := ProjectSettings.globalize_path("res://")
	while project.ends_with("/"):
		project = project.substr(0, project.length() - 1)
	return project.get_base_dir()


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _load_data(repo_root: String) -> Dictionary:
	var data := {
		"areas": {},
		"area_order": [],
		"area_ids": {},
		"area_lookup": {},
		"maps": {},
		"labels": {},
		"placeholder_names": {},
		"event_ids": {},
		"commands": {},
	}
	var client_code := _read_text(repo_root.path_join("game/server/client.gd"))
	for command: String in COMMANDS:
		if _command_in_code(command, client_code):
			data["commands"][command] = true
	var areas_doc: Variant = _read_json(repo_root.path_join("game/world/areas.json"))
	if typeof(areas_doc) == TYPE_DICTIONARY:
		for raw_entry: Variant in (areas_doc as Dictionary).get("areas", []):
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			var area_id := String(entry.get("id", ""))
			if area_id.is_empty():
				continue
			var display := String(entry.get("name", ""))
			var plain := display.trim_prefix("PLACEHOLDER:").strip_edges()
			var area := {
				"id": area_id,
				"name": display,
				"plain": plain,
				"exits": entry.get("exits", []),
			}
			data["areas"][area_id] = area
			data["area_order"].append(area_id)
			data["area_ids"][area_id] = true
			data["area_lookup"][plain.to_lower()] = area_id
			if plain.to_lower().begins_with("the "):
				data["area_lookup"][plain.to_lower().substr(4)] = area_id
			data["placeholder_names"][display] = true
			var map = MapLoader.new()
			if map.load_file(String(entry.get("file", ""))):
				data["maps"][area_id] = map
	var int_doc: Variant = _read_json(repo_root.path_join("game/world/interactives.json"))
	if typeof(int_doc) == TYPE_DICTIONARY:
		for raw_entry: Variant in (int_doc as Dictionary).get("interactives", []):
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			var label := String(entry.get("label", ""))
			if not label.is_empty():
				data["labels"][label] = true
				data["placeholder_names"][label] = true
	var events_doc: Variant = _read_json(repo_root.path_join("game/world/events.json"))
	if typeof(events_doc) == TYPE_DICTIONARY:
		for raw_event: Variant in (events_doc as Dictionary).get("events", []):
			if typeof(raw_event) != TYPE_DICTIONARY:
				continue
			var event: Dictionary = raw_event
			var event_id := String(event.get("id", ""))
			var event_name := String(event.get("name", ""))
			if not event_id.is_empty():
				data["event_ids"][event_id] = true
			if not event_name.is_empty():
				data["placeholder_names"][event_name] = true
	var skills_doc: Variant = _read_json(repo_root.path_join("game/rpg/skills.json"))
	if typeof(skills_doc) == TYPE_DICTIONARY:
		for raw_skill: Variant in (skills_doc as Dictionary).get("skills", []):
			if typeof(raw_skill) != TYPE_DICTIONARY:
				continue
			var skill_name := String((raw_skill as Dictionary).get("name", ""))
			if not skill_name.is_empty():
				data["placeholder_names"][skill_name] = true
	var items_doc: Variant = _read_json(repo_root.path_join("game/rpg/items.json"))
	if typeof(items_doc) == TYPE_DICTIONARY:
		for raw_item: Variant in (items_doc as Dictionary).get("items", []):
			if typeof(raw_item) != TYPE_DICTIONARY:
				continue
			var item_name := String((raw_item as Dictionary).get("name", ""))
			if not item_name.is_empty():
				data["placeholder_names"][item_name] = true
	var shop_doc: Variant = _read_json(repo_root.path_join("game/world/shop.json"))
	if typeof(shop_doc) == TYPE_DICTIONARY:
		var currency := String((shop_doc as Dictionary).get("currency_name", ""))
		if not currency.is_empty():
			data["placeholder_names"][currency] = true
	var training_doc: Variant = _read_json(repo_root.path_join("game/world/training.json"))
	data["training_targets"] = {}
	if typeof(training_doc) == TYPE_DICTIONARY:
		for raw_target: Variant in (training_doc as Dictionary).get("targets", []):
			if typeof(raw_target) == TYPE_DICTIONARY:
				var target: Dictionary = raw_target
				data["training_targets"][String(target.get("id", ""))] = Vector2i(
					int(target.get("x", -1)), int(target.get("y", -1))
				)
	return data


func _command_in_code(command: String, code: String) -> bool:
	for word: String in command.split(" "):
		if code.find("\"" + word + "\"") < 0:
			return false
	return true


func _resolve_area(name: String, data: Dictionary) -> String:
	var key := name.strip_edges().to_lower()
	var lookup: Dictionary = data["area_lookup"]
	if lookup.has(key):
		return String(lookup[key])
	if key.begins_with("the "):
		var short := key.substr(4)
		if lookup.has(short):
			return String(lookup[short])
	if data["area_ids"].has(key):
		return key
	return ""


func _normalize(text: String) -> String:
	var rx := RegEx.new()
	rx.compile("\\s+")
	return rx.sub(text, " ", true).strip_edges()


func _check_guide_text(text: String, data: Dictionary, repo_root: String, out: Array) -> void:
	var normalized := _normalize(text)
	# File paths named anywhere in the guide must exist in the repo.
	var path_rx := RegEx.new()
	path_rx.compile("\\b(?:[A-Za-z0-9_.-]+/)+[A-Za-z0-9_.-]+\\b")
	for match: RegExMatch in path_rx.search_all(text):
		var path := match.get_string()
		var abs_path := repo_root.path_join(path)
		if not FileAccess.file_exists(abs_path) and not DirAccess.dir_exists_absolute(abs_path):
			out.append("guide file path does not exist: " + path)
	# Every area map name in the data must be named in the guide.
	for area_id: String in data["area_order"]:
		var area: Dictionary = data["areas"][area_id]
		if text.find(area_id) < 0:
			out.append("guide is missing map id: " + area_id)
		if text.find(String(area["name"])) < 0:
			out.append("guide is missing map name: " + String(area["name"]))
	# Inline code tokens: commands, keys, map ids, placeholders.
	var code_rx := RegEx.new()
	code_rx.compile("`([^`]+)`")
	for match: RegExMatch in code_rx.search_all(normalized):
		_check_token(match.get_string(1).strip_edges(), data, out)
	_check_coordinates(normalized, data, out)
	# Keep the guide's nearby reach true to the server constants.
	if normalized.find("within four tiles") < 0:
		out.append("guide no longer says the nearby reach is four tiles")
	elif WorldInteractives.INTERACTIVE_DISTANCE != 4:
		out.append("guide says four tiles but INTERACTIVE_DISTANCE is " + str(WorldInteractives.INTERACTIVE_DISTANCE))
	# Keep the 3D setup in the player guide.
	for phrase: String in [
		"3D world",
		"third-person camera",
		"3D player body",
		"Camera distance",
		"rebind",
		"game/art3d/README.md",
		"What you should see",
		"connected play",
		"placeholder body and ground",
		"60 by 60 metres",
		"7.3 metres",
		"75 degrees",
		"See the 3D world",
		"docs/screenshots/3d",
		"3d-world-default.png",
		"3d-world-two-players.png",
		"3d-town-square-low.png",
		"3d-town-street-side.png",
		"3d-town-rooftops-high.png",
		"3d-town-two-players-street.png",
		"3d-town-night.png",
		"3d-town-wall-corner.png",
		"3d-town-prompt-square.png",
		"3d-town-interior.png",
		"3d-town-training-yard.png",
		"3d-town-training-combat-log.png",
		"3d-town-skills-panel.png",
		"3d-settings-controls.png",
		"3d-settings-display.png",
		"3d-manual.png",
		"3d-shore-arrival.png",
		"3d-shore-stone-close.png",
		"3d-shore-rest.png",
		"3d-shore-gate-closed.png",
		"3d-shore-gate-open.png",
		"3d-shore-stone-found.png",
		"3d-shore-back-to-town.png",
		"3d-forge-in-town.png",
		"3d-forge-close.png",
		"3d-forge-view-parts.png",
		"3d-forge-weapon-panel.png",
		"3d-forge-traits.png",
		"3d-forge-enhance.png",
		"3d-forge-harden.png",
		"3d-forge-law-refusal.png",
		"3d-pet-house.png",
		"3d-pet-panel.png",
		"3d-pet-tame.png",
		"3d-pet-capture.png",
		"3d-pet-capture-refusal.png",
		"3d-magic-hidden-mark.png",
		"3d-magic-teacher.png",
		"3d-magic-old-text.png",
		"3d-magic-light.png",
		"3d-magic-panel.png",
		"Pets outside town",
		"Magic",
		"no trainer in town",
		"rank gate",
		"loyalty",
		"bond",
		"stray timer",
		"no cars",
		"Town lighting",
		"night option",
		"forty-three shots",
		"render3d.yml",
		"next render shows them",
		"Acting in the town",
		"Fighting and growing",
		"protocol is now 26",
	]:
		if text.find(phrase) < 0:
			out.append("guide is missing the 3D setup phrase: " + phrase)


func _check_token(token: String, data: Dictionary, out: Array) -> void:
	if token.is_empty():
		return
	if token.begins_with("You are at "):
		return
	if token.begins_with("PLACEHOLDER"):
		_check_placeholder_token(token, data, out)
		return
	if data["area_ids"].has(token):
		return
	if KEY_WORDS.has(token) or STATE_WORDS.has(token):
		return
	var coord_rx := RegEx.new()
	coord_rx.compile("^(\\d+),\\s*(\\d+)$")
	if coord_rx.search(token) != null:
		return
	var path_rx := RegEx.new()
	path_rx.compile("^(?:[A-Za-z0-9_.-]+/)+[A-Za-z0-9_.-]+$")
	if path_rx.search(token) != null:
		return
	var clean_rx := RegEx.new()
	clean_rx.compile("<[^>]*>|\\[[^\\]]*\\]")
	var normalized = clean_rx.sub(token, "", true).strip_edges().to_lower()
	while normalized.find("  ") >= 0:
		normalized = normalized.replace("  ", " ")
	if data["commands"].has(normalized):
		return
	if token.find("<") >= 0 or token.find("[") >= 0:
		out.append("guide command name does not exist: " + token)
		return
	if token == token.to_lower() and token.find(" ") < 0:
		out.append("guide command or map name does not exist: " + token)
		return
	if token.begins_with("fight ") or token.begins_with("board ") or token.begins_with("trade ") or token.begins_with("bank "):
		out.append("guide command name does not exist: " + token)
		return
	out.append("guide control or command name does not exist: " + token)


func _check_placeholder_token(token: String, data: Dictionary, out: Array) -> void:
	if token.begins_with("PLACEHOLDER "):
		var event_id := token.substr("PLACEHOLDER ".length()).strip_edges()
		if not data["event_ids"].has(token) and not data["event_ids"].has(event_id):
			out.append("guide event id does not exist in events.json: " + event_id)
		return
	if not token.begins_with("PLACEHOLDER:"):
		out.append("guide placeholder is malformed: " + token)
		return
	var with_paren := RegEx.new()
	with_paren.compile("^PLACEHOLDER:\\s+(.+?)\\s+\\(([^()]+)\\)$")
	var m := with_paren.search(token)
	if m != null:
		var name := m.get_string(1).strip_edges()
		var inner := m.get_string(2).strip_edges()
		if data["areas"].has(inner):
			var expected := String((data["areas"][inner] as Dictionary).get("plain", ""))
			if name != expected:
				out.append("guide map name does not match areas.json: " + name + " not " + expected)
		elif data["labels"].has("PLACEHOLDER: " + name) or data["labels"].has(name):
			if not STATE_WORDS.has(inner):
				out.append("guide interactive state does not exist: " + inner)
		elif not data["placeholder_names"].has(name) and not data["placeholder_names"].has("PLACEHOLDER: " + name):
			out.append("guide placeholder name does not exist in data: " + token)
		return
	var with_at := RegEx.new()
	with_at.compile("^PLACEHOLDER:\\s+(.+?)\\s+at\\s+(\\d+),\\s*(\\d+)$")
	var at_match := with_at.search(token)
	if at_match != null:
		var area_name := at_match.get_string(1).strip_edges()
		if _resolve_area(area_name, data).is_empty():
			out.append("guide map name does not exist in areas.json: " + area_name)
		return
	var name_only := token.substr("PLACEHOLDER:".length()).strip_edges()
	if not data["placeholder_names"].has("PLACEHOLDER: " + name_only):
		out.append("guide placeholder name does not exist in data: " + token)


func _check_exit_coord(from_name: String, to_name: String, x: int, y: int, data: Dictionary, out: Array) -> void:
	var from_id := _resolve_area(from_name, data)
	var to_id := _resolve_area(to_name, data)
	if from_id.is_empty():
		out.append("guide map name does not exist in areas.json: " + from_name)
		return
	if to_id.is_empty():
		out.append("guide map name does not exist in areas.json: " + to_name)
		return
	var exits: Array = (data["areas"][from_id] as Dictionary).get("exits", [])
	for raw_exit: Variant in exits:
		if typeof(raw_exit) != TYPE_DICTIONARY:
			continue
		var exit: Dictionary = raw_exit
		if String(exit.get("to", "")) == to_id and int(exit.get("x", -1)) == x and int(exit.get("y", -1)) == y:
			return
	out.append(
		"guide coordinate ("
		+ str(x)
		+ ", "
		+ str(y)
		+ ") for "
		+ from_id
		+ " -> "
		+ to_id
		+ " does not match areas.json"
	)


func _check_coordinates(normalized: String, data: Dictionary, out: Array) -> void:
	var covered := 0
	# Numbered route steps: In Town, walk to `19, 29` to enter the Wilds.
	var route_rx := RegEx.new()
	route_rx.compile("In ([A-Za-z][A-Za-z ]*?), walk to `(\\d+), (\\d+)` to (?:enter|return to) ([A-Za-z][A-Za-z ]*)\\.")
	for m: RegExMatch in route_rx.search_all(normalized):
		covered += 1
		_check_exit_coord(m.get_string(1), m.get_string(4), int(m.get_string(2)), int(m.get_string(3)), data, out)
	# Extra exits: From Town, `38, 15` also goes to The Shore, and `11, 0` in the Wilds returns to Town.
	var extra_rx := RegEx.new()
	extra_rx.compile("From ([A-Za-z][A-Za-z ]*?), `(\\d+), (\\d+)` also goes to ([A-Za-z][A-Za-z ]*), and `(\\d+), (\\d+)` in (?:the )?([A-Za-z][A-Za-z ]*?) returns to ([A-Za-z][A-Za-z ]*)\\.")
	for m: RegExMatch in extra_rx.search_all(normalized):
		covered += 2
		_check_exit_coord(m.get_string(1), m.get_string(4), int(m.get_string(2)), int(m.get_string(3)), data, out)
		_check_exit_coord(m.get_string(7), m.get_string(8), int(m.get_string(5)), int(m.get_string(6)), data, out)
	# Return exits: In The Wood, `12, 17` returns to the Wilds.
	var return_rx := RegEx.new()
	return_rx.compile("In ([A-Za-z][A-Za-z ]*?), `(\\d+), (\\d+)` returns to (?:the )?([A-Za-z][A-Za-z ]*)\\.")
	for m: RegExMatch in return_rx.search_all(normalized):
		covered += 1
		_check_exit_coord(m.get_string(1), m.get_string(4), int(m.get_string(2)), int(m.get_string(3)), data, out)
	# Rest spots: every map rest tile from WorldRest.REST_TILES.
	var town_map = data["maps"].get("town", null)
	var rest_rx := RegEx.new()
	rest_rx.compile("rest spot at `(\\d+), (\\d+)`")
	for m: RegExMatch in rest_rx.search_all(normalized):
		covered += 1
		var rx := int(m.get_string(1))
		var ry := int(m.get_string(2))
		var rest_found := false
		for map_id: String in WorldRest.REST_TILES:
			var rest_want: Vector2i = WorldRest.REST_TILES[map_id]
			if rest_want != Vector2i(rx, ry):
				continue
			rest_found = true
			var area_map = data["maps"].get(map_id, null)
			if area_map == null or area_map.rest != rest_want:
				out.append(
					"guide rest coordinate ("
					+ str(rx)
					+ ", "
					+ str(ry)
					+ ") does not match the "
					+ map_id
					+ " rest tile"
				)
		if not rest_found:
			out.append(
				"guide rest coordinate ("
				+ str(rx)
				+ ", "
				+ str(ry)
				+ ") does not match any map rest tile"
			)
	# Town work spot.
	var work_rx := RegEx.new()
	work_rx.compile("work spot, within four tiles of tile `(\\d+), (\\d+)`")
	for m: RegExMatch in work_rx.search_all(normalized):
		covered += 1
		var wx := int(m.get_string(1))
		var wy := int(m.get_string(2))
		if WorldWork.WORK_TILE != Vector2i(wx, wy):
			out.append(
				"guide work coordinate ("
				+ str(wx)
				+ ", "
				+ str(wy)
				+ ") does not match WorldWork.WORK_TILE "
				+ str(WorldWork.WORK_TILE.x)
				+ ", "
				+ str(WorldWork.WORK_TILE.y)
			)
	# Town shop tile.
	var shop_rx := RegEx.new()
	shop_rx.compile("shop tile at `(\\d+), (\\d+)`, within four tiles")
	for m: RegExMatch in shop_rx.search_all(normalized):
		covered += 1
		var sx := int(m.get_string(1))
		var sy := int(m.get_string(2))
		if WorldLife.SHOP_TILE != Vector2i(sx, sy):
			out.append(
				"guide shop coordinate ("
				+ str(sx)
				+ ", "
				+ str(sy)
				+ ") does not match the shop tile "
				+ str(WorldLife.SHOP_TILE.x)
				+ ", "
				+ str(WorldLife.SHOP_TILE.y)
			)
		if WorldShop.SHOP_DISTANCE != 4:
			out.append("guide says four tiles for the shop but SHOP_DISTANCE is " + str(WorldShop.SHOP_DISTANCE))
	# Map panel exit example.
	var panel_rx := RegEx.new()
	panel_rx.compile("PLACEHOLDER: ([A-Za-z][A-Za-z ]*) at (\\d+), (\\d+)")
	for m: RegExMatch in panel_rx.search_all(normalized):
		covered += 1
		_check_exit_coord("town", m.get_string(1), int(m.get_string(2)), int(m.get_string(3)), data, out)
	# Map panel position example.
	var mark_rx := RegEx.new()
	mark_rx.compile("You are at (\\d+), (\\d+)")
	for m: RegExMatch in mark_rx.search_all(normalized):
		covered += 1
		var mx := int(m.get_string(1))
		var my := int(m.get_string(2))
		if town_map == null or town_map.mark != Vector2i(mx, my):
			out.append(
				"guide position example (" + str(mx) + ", " + str(my) + ") does not match the town mark"
			)
	# Training yard targets named in the guide must match training.json.
	var training_targets: Dictionary = data.get("training_targets", {})
	var yard_rx := RegEx.new()
	yard_rx.compile("straw dummy on tile (\\d+), (\\d+) and a sparring post on tile (\\d+), (\\d+)")
	for m: RegExMatch in yard_rx.search_all(normalized):
		covered += 2
		if training_targets.get("straw_dummy", Vector2i(-1, -1)) != Vector2i(int(m.get_string(1)), int(m.get_string(2))):
			out.append("guide straw dummy coordinate does not match training.json")
		if training_targets.get("sparring_post", Vector2i(-1, -1)) != Vector2i(int(m.get_string(3)), int(m.get_string(4))):
			out.append("guide sparring post coordinate does not match training.json")
	var dummy_tune_rx := RegEx.new()
	dummy_tune_rx.compile("straw dummy at (\\d+), (\\d+) with")
	for m: RegExMatch in dummy_tune_rx.search_all(normalized):
		covered += 1
		if training_targets.get("straw_dummy", Vector2i(-1, -1)) != Vector2i(int(m.get_string(1)), int(m.get_string(2))):
			out.append("guide tuning dummy coordinate does not match training.json")
	var post_tune_rx := RegEx.new()
	post_tune_rx.compile("sparring post at (\\d+), (\\d+) with")
	for m: RegExMatch in post_tune_rx.search_all(normalized):
		covered += 1
		if training_targets.get("sparring_post", Vector2i(-1, -1)) != Vector2i(int(m.get_string(1)), int(m.get_string(2))):
			out.append("guide tuning sparring post coordinate does not match training.json")
	# Any coordinate not covered by a known data check is drift.
	var coord_rx := RegEx.new()
	coord_rx.compile("(\\d+), (\\d+)(?![0-9:])")
	var total := coord_rx.search_all(normalized).size()
	if total != covered:
		out.append(
			"guide has a coordinate that no data check covers (found "
			+ str(total)
			+ ", covered "
			+ str(covered)
			+ ")"
		)


func _self_tests(guide: String, data: Dictionary, repo_root: String) -> void:
	var command_bad := guide.replace("`rest`", "`sleep`")
	_expect_self_fail("a bogus command", command_bad, "does not exist", data, repo_root)
	var path_bad := guide.replace("game/world/events.json", "game/world/events-old.json")
	_expect_self_fail("a bogus file path", path_bad, "file path", data, repo_root)
	var map_bad := guide.replace("PLACEHOLDER: The Shore", "PLACEHOLDER: The Swamp")
	_expect_self_fail("a bogus map name", map_bad, "does not exist", data, repo_root)
	var coord_bad := guide.replace("`19, 29`", "`19, 28`")
	_expect_self_fail("a wrong coordinate", coord_bad, "coordinate", data, repo_root)


func _expect_self_fail(label: String, text: String, needle: String, data: Dictionary, repo_root: String) -> void:
	var temp_failures: Array = []
	_check_guide_text(text, data, repo_root, temp_failures)
	for failure: String in temp_failures:
		if failure.find(needle) >= 0:
			return
	_fail("guide drift self test did not catch " + label)
