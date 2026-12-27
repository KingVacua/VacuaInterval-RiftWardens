extends SceneTree
# gdlint: disable=max-file-lines, max-returns, max-line-length
## Headless crowd and load soak check.
##
## One real listening WorldScene runs on a temporary store. Scripted clients
## connect through the same account, request, view and disconnect paths a live
## server uses. They fill every party seat, try extra seats, play mixed actions
## in the same frames, trade, fight and drop half of the players without
## warning. The check then measures the server tick under the busiest crowd,
## checks the baseline after everyone leaves, and lets a fresh client play.
##
##   godot --headless --path game --script res://tests/load_check.gd
##
## Prints plain LOAD lines and "LOAD OK", or lists failures and exits 1.

const WorldScene := preload("res://server/world.tscn")
const ClientScene := preload("res://server/client.tscn")
const WorldRules := preload("res://server/world_rules.gd")
const WorldLife := preload("res://server/world_life.gd")
const WorldWork := preload("res://server/world_work.gd")
const WorldBank := preload("res://server/world_bank.gd")
const WorldRest := preload("res://server/world_rest.gd")
const WorldTrade := preload("res://server/world_trade.gd")
const WorldInteractives := preload("res://server/world_interactives.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const INTERACTIVES_PATH := "res://world/interactives.json"
## Wait loops count fixed steps, not wall-clock time. A slow shared runner
## gives each step more time; it cannot use up the retry count faster.
const ACCOUNT_WAIT_STEPS := 750
const WALK_WAIT_STEPS := 100
const REST_WAIT_STEPS := 100
## Performance guard bands are ratios against a fixed CPU workload measured in
## the same run. A slow runner slows both the baseline and the server tick, so
## the ratio holds; a real server slowdown changes only the tick. The absolute
## values are printed for the log only.
const CALIBRATION_ROUNDS := 1000
const CALIBRATION_REFERENCE_MS := 10.0
const TICK_AVG_RATIO_LIMIT := 8.0
const TICK_P95_RATIO_LIMIT := 16.0
const TICK_MAX_RATIO_LIMIT := 35.0
const TOTAL_BUDGET_MS := 60000
const LOAD_TICKS := 64
const PARTY_FULL_LINE := "The party is full. Try again later."
const SEATED_NAMES := ["Rook", "Wren", "Ash", "Fen"]
const EXTRA_NAMES := ["Gale", "Holt"]
const PASSWORD := "correct horse battery"

var failures: Array = []
var clients: Array = []
var data_by_name: Dictionary = {}
var client_by_peer: Dictionary = {}
var world = null
var base := ""
var chest_id := ""
var chest_tile := Vector2i(-1, -1)
var max_crowd_observed := 0
var tick_max_ms := 0.0
var tick_avg_ms := 0.0
var tick_p95_ms := 0.0
var started_ms := 0
var calibration_ms := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	started_ms = Time.get_ticks_msec()  # P58 allowed: scaled by the same-run CPU baseline, not a fixed wall clock
	base = "user://load_check_" + str(OS.get_process_id())
	calibration_ms = _calibrate_host_ms()
	print("LOAD SCALE calibration_ms=" + "%.3f" % calibration_ms + " rounds=" + str(CALIBRATION_ROUNDS))
	if not _load_chest():
		_finish()
		return
	world = await _start_server(base + "/store")
	if world == null:
		_finish()
		return
	world.now_override = 1000.0
	# Peak market hour puts the town crowd at its cap of 6 and leaves stock for
	# the shop actions below.
	world.rules.env.set_time(
		1, WorldLife.MARKET_OPEN_MINUTE + WorldLife.CROWD_GROW_MINUTES * (WorldLife.MAX_CROWD - 1)
	)
	await create_timer(0.25).timeout
	_check_peak_crowd()
	await _connect_clients()
	if not failures.is_empty():
		await _cleanup()
		_finish()
		return
	await _phase_stations()
	await _phase_gather_and_trade()
	_measure_load()
	await _phase_fight_and_disconnect()
	await _phase_baseline_and_fresh()
	var elapsed := Time.get_ticks_msec() - started_ms  # P58 allowed: total time is scaled by the same-run CPU baseline
	var total_budget_ms := int(TOTAL_BUDGET_MS * maxf(1.0, calibration_ms / CALIBRATION_REFERENCE_MS))
	print("LOAD TIME total_ms=" + str(elapsed) + " budget_ms=" + str(total_budget_ms))
	if elapsed >= total_budget_ms:
		_fail("load check took too long: " + str(elapsed) + " ms")
	await _cleanup()
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("LOAD OK")
		quit(0)
		return
	for line: String in failures:
		printerr("LOAD FAIL: " + line)
	quit(1)


func _fail(line: String) -> void:
	if not failures.has(line):
		failures.append(line)


func _cleanup() -> void:
	for client: Node in clients:
		if is_instance_valid(client):
			client.queue_free()
	clients.clear()
	if world != null and is_instance_valid(world):
		world.queue_free()
	world = null
	await process_frame
	await process_frame
	_remove(base)


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for folder: String in dir.get_directories():
		_remove(path.path_join(folder))
	for file: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _load_chest() -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(INTERACTIVES_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		_fail("the interactive data is missing or not an object")
		return false
	for raw: Variant in (parsed as Dictionary).get("interactives", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		if String(entry.get("map", "")) != WorldRules.TOWN_MAP:
			continue
		if String(entry.get("kind", "")) != "chest":
			continue
		if String(entry.get("effect", {}).get("kind", "")) != "take_once":
			continue
		chest_id = String(entry.get("id", ""))
		chest_tile = Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
		break
	if chest_id.is_empty() or chest_tile.x < 0:
		_fail("a town take_once chest is missing from the interactive data")
		return false
	return true


func _start_server(path: String):
	var last_errors: Array = []
	for attempt: int in 6:
		var port := 20000 + int((OS.get_process_id() * 13 + attempt * 7919) % 20000)
		var candidate = WorldScene.instantiate()
		candidate.listen = true
		candidate.port = port
		candidate.chapter_path = CHAPTER
		candidate.data_path = path
		root.add_child(candidate)
		await process_frame
		if candidate.rules != null and candidate.multiplayer.has_multiplayer_peer():
			print("LOAD SERVER port=" + str(port) + " listen=1")
			return candidate
		if candidate.rules != null:
			for raw_error: Variant in candidate.rules.errors:
				last_errors.append(String(raw_error))
		candidate.queue_free()
		await process_frame
	if last_errors.is_empty():
		_fail("the real server did not start on a free port")
	else:
		_fail("the real server did not start: " + "; ".join(PackedStringArray(last_errors)))
	return null


func _check_peak_crowd() -> void:
	if world.rules == null:
		return
	var life: Dictionary = world.rules.town_life()
	if not bool(life.get("market_open", false)):
		_fail("the market is not open at the peak crowd time")
	var crowd := int(life.get("crowd_size", -1))
	if crowd != WorldLife.MAX_CROWD:
		_fail("the peak crowd is " + str(crowd) + ", not MAX_CROWD " + str(WorldLife.MAX_CROWD))
	max_crowd_observed = maxi(max_crowd_observed, crowd)
	print(
		(
			"LOAD CROWD peak="
			+ str(crowd)
			+ " crowd_cap="
			+ str(WorldLife.MAX_CROWD)
			+ " shop_stock="
			+ str(int(life.get("shop_stock", 0)))
		)
	)


func _make_client(peer: int, _name: String):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	clients.append(client)
	client_by_peer[peer] = client
	world.peer_addresses[peer] = "127.0.0.1"
	client.link = func(message: Dictionary) -> void: world.request(peer, message)
	world.login_links[peer] = func(result: Dictionary) -> void: _scripted_login(peer, result)
	world.handshake_links[peer] = func(_state: Dictionary) -> void: pass
	world._on_peer_connected(peer)
	return client


## Keeps the scripted check off the client's headless UI redraw path while still
## storing the same server view fields the real client keeps.
func _scripted_login(peer: int, result: Dictionary) -> void:
	if not client_by_peer.has(peer):
		return
	var client = client_by_peer[peer]
	client.login_result = result
	var chars: Variant = result.get("characters", null)
	if typeof(chars) == TYPE_ARRAY:
		client.characters = chars
	var view_raw: Variant = result.get("view", null)
	if typeof(view_raw) == TYPE_DICTIONARY and not (view_raw as Dictionary).is_empty():
		_scripted_view(peer, view_raw)


func _scripted_view(peer: int, view: Dictionary) -> void:
	if not client_by_peer.has(peer):
		return
	var client = client_by_peer[peer]
	client.view = view
	client.seq = maxi(client.seq, int(view.get("seq", 0)))
	var refused := String(view.get("refused", ""))
	if not refused.is_empty():
		client.last_refusal = refused
	var own: Variant = view.get("inventory", null)
	if typeof(own) == TYPE_ARRAY:
		client.own_inventory = _string_list(own)
	var trade_line: Variant = view.get("trade_line", null)
	if typeof(trade_line) == TYPE_STRING and not String(trade_line).is_empty():
		client.last_trade_line = String(trade_line)
	var trade_raw: Variant = view.get("trade", null)
	if typeof(trade_raw) == TYPE_DICTIONARY:
		if not bool((trade_raw as Dictionary).get("open", false)):
			client.trade = {}
		else:
			client.trade = (trade_raw as Dictionary).duplicate(true)
	var nearby: Variant = view.get("nearby", null)
	if typeof(nearby) == TYPE_ARRAY:
		client.nearby_names = _string_list(nearby)
	var board: Variant = view.get("board", null)
	if typeof(board) == TYPE_DICTIONARY:
		client.has_board = true


func _account_call(client, action: String, payload: Dictionary) -> Dictionary:
	client.login_result = {}
	client.send(action, payload)
	var wait_steps := 0
	while client.login_result.is_empty() and wait_steps < ACCOUNT_WAIT_STEPS:
		wait_steps += 1
		await create_timer(0.02).timeout
	if client.login_result.is_empty():
		_fail("the server did not answer account action " + action)
		return {}
	return client.login_result


func _id_of(client, name: String) -> String:
	for raw: Variant in client.characters:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		if String(entry.get("name", "")) == name:
			return String(entry.get("id", ""))
	return ""


func _connect_clients() -> void:
	var names: Array = []
	names.append_array(SEATED_NAMES)
	names.append_array(EXTRA_NAMES)
	var cap: int = WorldRules.MAX_PLAYERS
	var seated := 0
	var refused := 0
	for i: int in names.size():
		var name := String(names[i])
		var peer := i + 1
		var email := "load_" + name.to_lower() + "@example.com"
		var client = _make_client(peer, name)
		var entry := {
			"name": name,
			"email": email,
			"peer": peer,
			"client": client,
			"id": "",
			"seated": false,
			"connected": true,
		}
		data_by_name[name] = entry
		world.links[name] = func(view: Dictionary) -> void: _scripted_view(peer, view)
		var made: Dictionary = await _account_call(
			client, "create_account", {"email": email, "password": PASSWORD}
		)
		if not bool(made.get("ok", false)):
			_fail("account was not made for " + name + ": " + String(made.get("line", "")))
			continue
		var created: Dictionary = await _account_call(client, "create_character", {"name": name})
		if not bool(created.get("ok", false)):
			_fail("character was not made for " + name + ": " + String(created.get("line", "")))
			continue
		var id := _id_of(client, name)
		entry["id"] = id
		if id.is_empty():
			_fail("the new character id is missing for " + name)
			continue
		var entered: Dictionary = await _account_call(client, "enter", {"character": id})
		var ok := bool(entered.get("ok", false))
		if i < cap:
			if not ok:
				_fail(
					"a normal seat was refused for " + name + ": " + String(entered.get("line", ""))
				)
			elif client.view.is_empty():
				_fail("the client got no view for " + name)
			else:
				entry["seated"] = true
				seated += 1
		else:
			var line := String(entered.get("line", ""))
			if ok:
				_fail("an extra client was let in over the player cap: " + name)
			elif line != PARTY_FULL_LINE:
				_fail("an extra client did not get the plain full line: " + line)
			else:
				refused += 1
		if world.rules.players.size() > cap:
			_fail("the player count went over the cap: " + str(world.rules.players.size()))
		var online := 0
		for who: String in world.rules.players:
			if bool(world.rules.players[who].get("online", false)):
				online += 1
		if online > cap:
			_fail("the online player count went over the cap: " + str(online))
	if seated != cap:
		_fail("the seated count is " + str(seated) + ", not the player cap " + str(cap))
	if refused != names.size() - cap:
		_fail("the refused count is " + str(refused) + ", not " + str(names.size() - cap))
	print(
		(
			"LOAD CONNECT clients="
			+ str(names.size())
			+ " seated="
			+ str(seated)
			+ " refused="
			+ str(refused)
			+ " player_cap="
			+ str(cap)
			+ " crowd_cap="
			+ str(WorldLife.MAX_CROWD)
		)
	)
	_observe_crowd()
	_check_own_state()


func _tile_of_player(name: String) -> Vector2i:
	if world.rules == null or not world.rules.players.has(name):
		return Vector2i(-1, -1)
	var p: Dictionary = world.rules.players[name]
	return Vector2i(int(p.get("x", -1)), int(p.get("y", -1)))


func _observe_crowd() -> void:
	if world == null or world.rules == null:
		return
	var server_life: Dictionary = world.rules.town_life()
	var server_crowd := int(server_life.get("crowd_size", 0))
	max_crowd_observed = maxi(max_crowd_observed, server_crowd)
	if server_crowd > WorldLife.MAX_CROWD:
		_fail("the server crowd went over MAX_CROWD: " + str(server_crowd))
	for name: String in SEATED_NAMES:
		if not data_by_name.has(name):
			continue
		var entry: Dictionary = data_by_name[name]
		if not bool(entry.get("seated", false)):
			continue
		var client = entry["client"]
		var life_raw: Variant = client.view.get("town_life", {})
		if typeof(life_raw) != TYPE_DICTIONARY:
			continue
		var crowd := int((life_raw as Dictionary).get("crowd_size", 0))
		max_crowd_observed = maxi(max_crowd_observed, crowd)
		if crowd > WorldLife.MAX_CROWD:
			_fail("a client view crowd went over MAX_CROWD: " + str(crowd))


func _send_walks(targets: Dictionary) -> void:
	for name: String in targets:
		if not data_by_name.has(name):
			continue
		var entry: Dictionary = data_by_name[name]
		if not bool(entry.get("seated", false)) or not bool(entry.get("connected", false)):
			continue
		var tile: Vector2i = targets[name]
		var client = entry["client"]
		client.send("walk", {"to": {"x": tile.x, "y": tile.y}})
	for name: String in targets:
		if not data_by_name.has(name):
			continue
		var entry: Dictionary = data_by_name[name]
		if not bool(entry.get("connected", false)):
			continue
		var refused := String(entry["client"].view.get("refused", ""))
		if not refused.is_empty():
			_fail("a valid walk for " + name + " was refused: " + refused)


func _wait_for_walks(targets: Dictionary) -> bool:
	var wait_steps := 0
	var retries: Dictionary = {}
	while wait_steps < WALK_WAIT_STEPS:
		wait_steps += 1
		var all_here := true
		for name: String in targets:
			var tile: Vector2i = targets[name]
			if _tile_of_player(name) != tile:
				all_here = false
				if data_by_name.has(name):
					var entry: Dictionary = data_by_name[name]
					if bool(entry.get("seated", false)) and bool(entry.get("connected", false)):
						var client = entry["client"]
						var route: Array = world.rules.players.get(name, {}).get("path", [])
						if (
							String(client.view.get("line", "")) == "that tile is blocked"
							and route.is_empty()
							and int(retries.get(name, 0)) < 8
						):
							retries[name] = int(retries.get(name, 0)) + 1
							client.send("walk", {"to": {"x": tile.x, "y": tile.y}})
				break
		if all_here:
			_observe_crowd()
			return true
		await create_timer(0.05).timeout
	var parts := PackedStringArray()
	for name: String in targets:
		parts.append(name + "=" + str(_tile_of_player(name)))
	_fail("a walk did not arrive: " + ", ".join(parts))
	return false


func _walk_and_wait(targets: Dictionary) -> bool:
	_send_walks(targets)
	return await _wait_for_walks(targets)


func _check_own_state() -> void:
	for name: String in SEATED_NAMES:
		if not data_by_name.has(name):
			continue
		var entry: Dictionary = data_by_name[name]
		if not bool(entry.get("seated", false)) or not bool(entry.get("connected", false)):
			continue
		var client = entry["client"]
		if bool(world.rules.players.get(name, {}).get("online", false)) == false:
			continue
		var server_view: Dictionary = world.rules.view(name)
		var name_shown := String(client.view.get("name", ""))
		if name_shown != name:
			_fail("client " + name + " shows wrong name: " + name_shown)
		var server_inv: Array = _string_list(server_view.get("inventory", []))
		var view_inv: Array = _string_list(client.view.get("inventory", []))
		var own_inv: Array = _string_list(client.own_inventory)
		if view_inv != server_inv:
			_fail(
				(
					name
					+ " view inventory "
					+ str(view_inv)
					+ " does not match server "
					+ str(server_inv)
				)
			)
		if own_inv != server_inv:
			_fail(
				(
					name
					+ " own inventory "
					+ str(own_inv)
					+ " does not match server "
					+ str(server_inv)
				)
			)
		if int(client.view.get("wallet", -1)) != int(server_view.get("wallet", -2)):
			_fail(name + " wallet does not match the server")
		if int(client.view.get("health", -1)) != int(server_view.get("health", -2)):
			_fail(name + " health does not match the server")
		if String(client.view.get("map", "")) != String(server_view.get("map", "")):
			_fail(name + " map does not match the server")
		if _view_tile(client.view) != _tile_of_player(name):
			_fail(name + " view tile does not match the server")


func _string_list(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) == TYPE_ARRAY:
		for value: Variant in raw:
			out.append(String(value))
	return out


func _view_tile(view: Dictionary) -> Vector2i:
	var raw: Variant = view.get("you", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var you: Dictionary = raw
	return Vector2i(int(you.get("x", -1)), int(you.get("y", -1)))


func _send_unknown(name: String, label: String) -> void:
	var entry: Dictionary = data_by_name[name]
	var before_seq := int(world.rules.players[name].get("seq", 0))
	var before_inv := JSON.stringify(world.rules.trade.inventory_of(name))
	entry["client"].send("load_unknown_" + label, {})
	if int(world.rules.players[name].get("seq", 0)) != before_seq:
		_fail("an unknown command changed the sequence for " + name)
	var refused := String(entry["client"].view.get("refused", ""))
	if refused != "unknown command":
		_fail("an unknown command did not get the plain line for " + name + ": " + refused)
	if JSON.stringify(world.rules.trade.inventory_of(name)) != before_inv:
		_fail("an unknown command changed the inventory for " + name)


func _send_entry(name: String, action: String, payload: Dictionary) -> void:
	var entry: Dictionary = data_by_name[name]
	entry["client"].send(action, payload)


func _phase_stations() -> void:
	var targets := {
		"Rook": WorldWork.WORK_TILE,
		"Wren": WorldBank.BANK_TILE,
		"Ash": WorldRest.REST_TILE,
		"Fen": chest_tile,
	}
	if not await _walk_and_wait(targets):
		return
	# Same frame: work, bank, rest and an interactive use for each player.
	_send_entry("Rook", "work", {})
	_send_entry("Wren", "bank", {})
	_send_entry("Ash", "rest", {})
	_send_entry("Fen", "use", {"id": chest_id})
	if not String(data_by_name["Rook"]["client"].view.get("refused", "")).is_empty():
		_fail("work was refused: " + String(data_by_name["Rook"]["client"].view.get("refused", "")))
	if String(data_by_name["Wren"]["client"].view.get("line", "")) != WorldBank.EMPTY_LINE:
		_fail(
			(
				"bank read gave the wrong line: "
				+ String(data_by_name["Wren"]["client"].view.get("line", ""))
			)
		)
	if not bool(data_by_name["Ash"]["client"].view.get("resting", false)):
		_fail("rest did not start on the rest tile")
	if _count_item(data_by_name["Fen"]["client"], "item-might") != 1:
		_fail("using the town chest did not give Fen one item-might")
	if String(data_by_name["Fen"]["client"].view.get("line", "")).is_empty():
		_fail("using the town chest gave no plain line")
	world.now_override += 4.0
	# Same frame: shop reads and buys, talk, board, press, drop/take, an invalid
	# walk and unknown commands. Ash stays quiet so rest ticks can finish.
	_send_entry("Rook", "shop", {})
	_send_entry("Rook", "buy", {"item": "item-wits"})
	_send_entry("Rook", "buy", {"item": "item-rest"})
	_send_entry("Rook", "walk", {"to": {"x": 6, "y": 6}})
	if String(data_by_name["Rook"]["client"].view.get("refused", "")) != "that tile is blocked":
		_fail(
			(
				"an invalid walk did not get the blocked line: "
				+ String(data_by_name["Rook"]["client"].view.get("refused", ""))
			)
		)
	if _tile_of_player("Rook") != WorldWork.WORK_TILE:
		_fail("an invalid walk moved Rook")
	_send_entry("Wren", "say", {"text": "Wren at the bank"})
	_send_entry("Wren", "who", {})
	_send_entry("Wren", "skills", {})
	_send_entry("Wren", "discoveries", {})
	if String(data_by_name["Wren"]["client"].view.get("refused", "")).is_empty() == false:
		_fail(
			(
				"Wren skills or discoveries was refused: "
				+ String(data_by_name["Wren"]["client"].view.get("refused", ""))
			)
		)
	_send_unknown("Wren", "wren")
	_send_entry("Fen", "board", {})
	_send_entry("Fen", "press", {})
	_send_entry("Fen", "close", {})
	if String(data_by_name["Fen"]["client"].view.get("refused", "")).is_empty() == false:
		_fail(
			(
				"Fen press or close was refused: "
				+ String(data_by_name["Fen"]["client"].view.get("refused", ""))
			)
		)
	_send_entry("Fen", "drop", {"item": "item-might", "count": 1})
	if String(data_by_name["Fen"]["client"].view.get("refused", "")).is_empty() == false:
		_fail(
			"Fen drop was refused: " + String(data_by_name["Fen"]["client"].view.get("refused", ""))
		)
	_send_entry("Fen", "take", {"item": "item-might", "count": 1})
	if String(data_by_name["Fen"]["client"].view.get("refused", "")).is_empty() == false:
		_fail(
			"Fen take was refused: " + String(data_by_name["Fen"]["client"].view.get("refused", ""))
		)
	if not data_by_name["Fen"]["client"].has_board:
		_fail("the board read did not reach Fen's client")
	if _count_item(data_by_name["Fen"]["client"], "item-might") != 1:
		_fail("drop and take did not leave Fen with one item-might")
	if not world.rules.ground.view_list(WorldRules.TOWN_MAP).is_empty():
		_fail("drop and take left a ground pile behind")
	# Wait for the two server rest ticks to finish and restore Ash to full.
	var wait_steps := 0
	while wait_steps < REST_WAIT_STEPS:
		wait_steps += 1
		var ash = data_by_name["Ash"]["client"]
		if (
			not bool(ash.view.get("resting", false))
			and int(ash.view.get("health", 0)) == int(ash.view.get("health_max", -1))
		):
			break
		await create_timer(0.05).timeout
	var ash = data_by_name["Ash"]["client"]
	if bool(ash.view.get("resting", false)):
		_fail("rest did not finish in time")
	if int(ash.view.get("health", 0)) != int(ash.view.get("health_max", -1)):
		_fail("rest did not restore Ash to full health")
	if (
		String(ash.view.get("line", ""))
		!= WorldRest.finish_line(int(ash.view.get("health", 0)), int(ash.view.get("health_max", 0)))
	):
		_fail("rest finish line is wrong: " + String(ash.view.get("line", "")))
	_send_entry("Ash", "who", {})
	_send_entry("Ash", "say", {"text": "Ash rested"})
	_send_unknown("Ash", "ash")
	_send_entry("Rook", "say", {"text": "Rook worked and shopped"})
	_send_entry("Wren", "say", {"text": "Wren banked"})
	_observe_crowd()
	_check_own_state()
	if _sorted_inv("Rook") != ["item-rest", "item-wits"]:
		_fail("Rook inventory is wrong after shop: " + str(_sorted_inv("Rook")))
	if _sorted_inv("Wren") != []:
		_fail("Wren inventory is wrong: " + str(_sorted_inv("Wren")))
	if _sorted_inv("Ash") != []:
		_fail("Ash inventory is wrong: " + str(_sorted_inv("Ash")))
	if _sorted_inv("Fen") != ["item-might"]:
		_fail("Fen inventory is wrong: " + str(_sorted_inv("Fen")))
	if int(world.rules.shop.wallet_of("Rook")) != 5:
		_fail("Rook wallet after two buys is " + str(world.rules.shop.wallet_of("Rook")))
	if int(world.rules.shop.wallet_of("Wren")) != 12:
		_fail("Rook shopping changed Wren wallet")
	if int(world.rules.shop.wallet_of("Ash")) != 12:
		_fail("Rook shopping changed Ash wallet")
	if int(world.rules.shop.wallet_of("Fen")) != 12:
		_fail("Rook shopping changed Fen wallet")
	if int(world.rules.life.shop_stock) != 0:
		_fail("shop stock after two buys is " + str(world.rules.life.shop_stock))


func _count_item(client, item_id: String) -> int:
	var count := 0
	for value: Variant in client.view.get("inventory", []):
		if String(value) == item_id:
			count += 1
	return count


func _sorted_inv(name: String) -> Array:
	var out: Array = _string_list(world.rules.trade.inventory_of(name))
	out.sort()
	return out


func _phase_gather_and_trade() -> void:
	world.now_override += 4.0
	if not await _walk_and_wait(
		{"Rook": Vector2i(19, 13), "Ash": Vector2i(17, 13), "Fen": Vector2i(20, 13)}
	):
		return
	# The bank move changes state and must return everything to the owner.
	_send_entry("Rook", "bank_deposit", {"item": "item-rest", "count": 1})
	if not String(data_by_name["Rook"]["client"].view.get("refused", "")).is_empty():
		_fail(
			(
				"bank deposit was refused: "
				+ String(data_by_name["Rook"]["client"].view.get("refused", ""))
			)
		)
	if world.rules.bank.count_item("Rook", "item-rest") != 1:
		_fail("bank deposit did not put item-rest in Rook's bank")
	if _options_contains(world.rules.trade.inventory_of("Rook"), "item-rest"):
		_fail("bank deposit left item-rest in Rook's inventory")
	_send_entry("Rook", "bank_withdraw", {"item": "item-rest", "count": 1})
	if world.rules.bank.count_item("Rook", "item-rest") != 0:
		_fail("bank withdraw did not take item-rest from Rook's bank")
	if not _options_contains(world.rules.trade.inventory_of("Rook"), "item-rest"):
		_fail("bank withdraw did not return item-rest to Rook")
	# Completed two-sided trade: Rook gives item-rest, Wren accepts nothing.
	_send_entry("Rook", "trade_offer", {"target": "Wren", "items": ["item-rest"]})
	if String(data_by_name["Rook"]["client"].last_trade_line) != WorldTrade.OFFERED_LINE:
		_fail(
			"trade offer line is wrong: " + String(data_by_name["Rook"]["client"].last_trade_line)
		)
	if world.rules.trade.offers.size() != 1:
		_fail("the completed trade did not open")
	_send_entry("Wren", "trade_accept", {"accept": true})
	_send_entry("Rook", "trade_accept", {"accept": true})
	for name: String in ["Rook", "Wren"]:
		var client = data_by_name[name]["client"]
		if String(client.last_trade_line) != WorldTrade.COMPLETE_LINE:
			_fail(
				(
					"the completed trade line for "
					+ name
					+ " is wrong: "
					+ String(client.last_trade_line)
				)
			)
		if not (client.view.get("trade", {}) as Dictionary).is_empty():
			_fail("the completed trade stayed open in " + name + " view")
	if not world.rules.trade.offers.is_empty():
		_fail("the completed trade left an offer")
	if _sorted_inv("Rook") != ["item-wits"]:
		_fail("Rook inventory after completed trade is wrong: " + str(_sorted_inv("Rook")))
	if _sorted_inv("Wren") != ["item-rest"]:
		_fail("Wren inventory after completed trade is wrong: " + str(_sorted_inv("Wren")))
	print("LOAD TRADE completed=1 cleared=1")
	_observe_crowd()
	_check_own_state()


func _options_contains(list: Variant, value: String) -> bool:
	if typeof(list) != TYPE_ARRAY:
		return false
	for entry: Variant in list:
		if String(entry) == value:
			return true
	return false


func _calibrate_host_ms() -> float:
	var started_usec := Time.get_ticks_usec()  # P58 allowed: fixed CPU baseline for same-run scaling, never a fixed bound
	var acc := 0
	var payload := {
		"ok": true,
		"line": "load calibration",
		"seq": 0,
		"items": ["item-wits", "item-rest", "item-might"],
		"players": {
			"Rook": {"x": 10, "y": 10, "wallet": 12},
			"Wren": {"x": 11, "y": 10, "wallet": 12},
		},
	}
	var text := ""
	for i: int in CALIBRATION_ROUNDS:
		payload["seq"] = i
		text = JSON.stringify(payload)
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) == TYPE_DICTIONARY:
			acc += String((parsed as Dictionary).get("line", "")).length()
			acc += int((parsed as Dictionary).get("seq", 0))
	var elapsed_ms := float(Time.get_ticks_usec() - started_usec) / 1000.0  # P58 allowed: same-run CPU baseline, not a fixed bound
	if acc <= 0:
		_fail("the host calibration work did not run")
	return maxf(elapsed_ms, 0.001)


func _measure_load() -> void:
	if world == null or world.rules == null:
		return
	world.set_process(false)
	var times: Array = []
	var commands := 0
	for i: int in LOAD_TICKS:
		world.now_override += 0.1
		var start := Time.get_ticks_usec()  # P58 allowed: ratio against the same-run CPU baseline
		var slot := i % 4
		if slot == 0:
			if (i / 4) % 2 == 0:
				_send_entry("Rook", "bank_deposit", {"item": "item-wits", "count": 1})
			else:
				_send_entry("Rook", "bank_withdraw", {"item": "item-wits", "count": 1})
		elif slot == 1:
			if (i / 4) % 2 == 0:
				_send_entry("Fen", "drop", {"item": "item-might", "count": 1})
			else:
				_send_entry("Fen", "take", {"item": "item-might", "count": 1})
		elif slot == 2:
			_send_entry("Wren", "say", {"text": "load wren " + str(i)})
		else:
			if (i / 4) % 4 == 3:
				_send_entry("Ash", "load_unknown_burst", {})
			else:
				_send_entry("Ash", "say", {"text": "load ash " + str(i)})
		commands += 1
		world._process(1.0 / 60.0)
		var elapsed_ms := float(Time.get_ticks_usec() - start) / 1000.0  # P58 allowed: ratio against the same-run CPU baseline
		times.append(elapsed_ms)
	world.set_process(true)
	var total_tick_ms := 0.0
	for value: Variant in times:
		total_tick_ms += float(value)
	tick_avg_ms = total_tick_ms / float(times.size()) if not times.is_empty() else 0.0
	times.sort()
	tick_max_ms = float(times[times.size() - 1]) if not times.is_empty() else 0.0
	var p95_index := clampi(int(ceil(float(times.size()) * 0.95)) - 1, 0, times.size() - 1)
	tick_p95_ms = float(times[p95_index]) if not times.is_empty() else 0.0
	var avg_budget_ms := calibration_ms * TICK_AVG_RATIO_LIMIT
	var p95_budget_ms := calibration_ms * TICK_P95_RATIO_LIMIT
	var max_budget_ms := calibration_ms * TICK_MAX_RATIO_LIMIT
	print(
		(
			"LOAD TICK ticks="
			+ str(LOAD_TICKS)
			+ " commands="
			+ str(commands)
			+ " avg_ms="
			+ "%.3f" % tick_avg_ms
			+ " p95_ms="
			+ "%.3f" % tick_p95_ms
			+ " max_ms="
			+ "%.3f" % tick_max_ms
			+ " calibration_ms="
			+ "%.3f" % calibration_ms
			+ " avg_budget_ms="
			+ "%.3f" % avg_budget_ms
			+ " budget_ms="
			+ "%.3f" % p95_budget_ms
			+ " spike_ceiling_ms="
			+ "%.3f" % max_budget_ms
		)
	)
	if tick_avg_ms > avg_budget_ms:
		_fail("the server tick average went over budget: " + "%.3f" % tick_avg_ms + " ms")
	if tick_p95_ms > p95_budget_ms:
		_fail("the server tick p95 went over budget: " + "%.3f" % tick_p95_ms + " ms")
	if tick_max_ms > max_budget_ms:
		_fail(
			"the server tick max went over the spike ceiling: " + "%.3f" % tick_max_ms + " ms"
		)
	if _sorted_inv("Rook") != ["item-wits"] or _sorted_inv("Wren") != ["item-rest"]:
		_fail("the load burst changed the traded inventories")
	if _sorted_inv("Fen") != ["item-might"]:
		_fail("the load burst changed Fen inventory")
	if world.rules.bank.count_item("Rook", "item-wits") != 0:
		_fail("the load burst left an item in Rook's bank")
	if not world.rules.ground.view_list(WorldRules.TOWN_MAP).is_empty():
		_fail("the load burst left a ground pile")
	_check_own_state()


func _phase_fight_and_disconnect() -> void:
	# Ash challenges Fen and Fen accepts: one open player fight.
	_send_entry("Ash", "fight_challenge", {"target": "Fen"})
	if not String(data_by_name["Ash"]["client"].view.get("refused", "")).is_empty():
		_fail(
			(
				"fight challenge was refused: "
				+ String(data_by_name["Ash"]["client"].view.get("refused", ""))
			)
		)
	_send_entry("Fen", "fight_answer", {"accept": true})
	if world.rules.fights.size() != 1:
		_fail("the player fight did not start")
	for name: String in ["Ash", "Fen"]:
		if String(world.rules.players[name].get("fight_id", "")).is_empty():
			_fail("the fight id is missing for " + name)
		if (data_by_name[name]["client"].view.get("fight", {}) as Dictionary).is_empty():
			_fail("the fight is missing from the view for " + name)
	# Rook opens a second trade with Wren and Wren waits.
	_send_entry("Rook", "trade_offer", {"target": "Wren", "items": ["item-wits"]})
	if world.rules.trade.offers.size() != 1:
		_fail("the disconnect trade did not open")
	var wren_trade: Dictionary = data_by_name["Wren"]["client"].trade
	if String(wren_trade.get("from", "")) != "Rook":
		_fail("Wren does not see the open trade from Rook")
	# Snapshot the two clients that will be dropped.
	var rook_view_before := JSON.stringify(data_by_name["Rook"]["client"].view)
	# Half the seated players drop without warning in the same frame.
	_abort_peer("Rook")
	var ash_view_before := JSON.stringify(data_by_name["Ash"]["client"].view)
	_abort_peer("Ash")
	# Trade clears with the documented line and keeps Wren's inventory intact.
	if not world.rules.trade.offers.is_empty():
		_fail("a trade disconnect left the offer object")
	if not world.rules._trade_pending.is_empty():
		_fail("a trade disconnect left a pending notice")
	if String(data_by_name["Wren"]["client"].last_trade_line) != WorldTrade.LEFT_LINE:
		_fail(
			(
				"the trade disconnect gave Wren the wrong line: "
				+ String(data_by_name["Wren"]["client"].last_trade_line)
			)
		)
	if not (data_by_name["Wren"]["client"].view.get("trade", {}) as Dictionary).is_empty():
		_fail("a trade disconnect left the trade in Wren's view")
	if not (data_by_name["Wren"]["client"].view.get("line", "") == WorldTrade.LEFT_LINE):
		_fail("the trade disconnect did not leave the plain line in Wren's view")
	# Fight clears for the remaining fighter with the documented line.
	if not world.rules.fights.is_empty():
		_fail("a fight disconnect left the fight object")
	if not world.rules.challenges.is_empty():
		_fail("a fight disconnect left a challenge")
	if not String(world.rules.players["Fen"].get("fight_id", "")).is_empty():
		_fail("a fight disconnect left Fen in the fight")
	if not String(world.rules.players["Ash"].get("fight_id", "")).is_empty():
		_fail("a fight disconnect left the dropped fighter in the fight")
	if not (data_by_name["Fen"]["client"].view.get("fight", {}) as Dictionary).is_empty():
		_fail("a fight disconnect left the fight in Fen's view")
	var fen_line := String(data_by_name["Fen"]["client"].view.get("line", ""))
	if fen_line != WorldRules.FIGHT_LEFT_LINE + "Ash left the fight.":
		_fail("a fight disconnect gave Fen the wrong line: " + fen_line)
	if not bool(world.rules.players["Wren"].get("online", false)):
		_fail("Wren went offline on another player's disconnect")
	if not bool(world.rules.players["Fen"].get("online", false)):
		_fail("Fen went offline on another player's disconnect")
	_check_peer_cleared("Rook", int(data_by_name["Rook"]["peer"]), "trade disconnect")
	_check_peer_cleared("Ash", int(data_by_name["Ash"]["peer"]), "fight disconnect")
	if _sorted_inv("Wren") != ["item-rest"]:
		_fail("a trade disconnect changed Wren inventory: " + str(_sorted_inv("Wren")))
	if _sorted_inv("Rook") != ["item-wits"]:
		_fail("a trade disconnect changed the gone Rook inventory: " + str(_sorted_inv("Rook")))
	if _sorted_inv("Fen") != ["item-might"]:
		_fail("a fight disconnect changed Fen inventory: " + str(_sorted_inv("Fen")))
	# The remaining players keep playing and the dropped clients get no packets.
	_send_entry("Wren", "say", {"text": "Wren keeps playing"})
	_send_entry("Wren", "who", {})
	if not data_by_name["Wren"]["client"].nearby_names.has("Fen"):
		_fail("Wren who after disconnects does not list Fen")
	_send_entry("Fen", "walk", {"to": {"x": 21, "y": 13}})
	if not await _wait_for_walks({"Fen": Vector2i(21, 13)}):
		return
	_send_entry("Fen", "say", {"text": "Fen keeps playing"})
	if String(data_by_name["Fen"]["client"].view.get("refused", "")).is_empty() == false:
		_fail("Fen action after disconnects was refused")
	if String(data_by_name["Wren"]["client"].view.get("refused", "")).is_empty() == false:
		_fail("Wren action after disconnects was refused")
	if JSON.stringify(data_by_name["Rook"]["client"].view) != rook_view_before:
		_fail("a dropped trade client received a view after disconnect")
	if JSON.stringify(data_by_name["Ash"]["client"].view) != ash_view_before:
		_fail("a dropped fight client received a view after disconnect")
	_observe_crowd()
	_check_own_state()
	print("LOAD FIGHT started=1 cleared=1")


func _abort_peer(name: String) -> void:
	_abort_peers_simultaneous([name])


func _abort_peers_simultaneous(names: Array) -> void:
	# A real server has no direct link for a gone socket, so remove all test
	# hooks before any disconnect cleanup broadcast runs.
	var peers: Array = []
	for raw: Variant in names:
		var name := String(raw)
		var entry: Dictionary = data_by_name[name]
		var peer := int(entry["peer"])
		peers.append(peer)
		world.links.erase(name)
		world.login_links.erase(peer)
		world.handshake_links.erase(peer)
		entry["client"].link = Callable()
		entry["connected"] = false
	for peer_value: Variant in peers:
		var peer := int(peer_value)
		if world._connections.has(peer):
			world._on_peer_disconnected(peer)


func _check_peer_cleared(name: String, peer: int, label: String) -> void:
	if world.sessions.has(peer):
		_fail(label + " left a session for " + name)
	if world._peers.has(peer):
		_fail(label + " left a seated peer for " + name)
	if world._connections.has(peer):
		_fail(label + " left a connection slot for " + name)
	if world._gone_peers.has(peer):
		_fail(label + " left a gone peer marker for " + name)
	if world._hello_peers.has(peer):
		_fail(label + " left a verified peer for " + name)
	if world._peer_last_seen.has(peer):
		_fail(label + " left an idle time for " + name)
	if world.peer_addresses.has(peer):
		_fail(label + " left a peer address for " + name)
	if world.closed_peers.has(peer):
		_fail(label + " left a closed peer for " + name)
	for prefix: String in ["peer:", "hello:"]:
		var key := prefix + str(peer)
		if world._command_times.has(key):
			_fail(label + " left rate times for " + name)
		if world._rate_notice_at.has(key) or world._flood_notice_at.has(key):
			_fail(label + " left a rate notice for " + name)
	if _has_limit_peer_key(peer):
		_fail(label + " left a limited-action peer bucket for " + name)
	if not world._name_of_peer(peer).is_empty():
		_fail(label + " still resolves a peer id for " + name)
	if (
		not bool(world.rules.players.has(name))
		or bool(world.rules.players[name].get("online", false))
	):
		_fail(label + " did not leave " + name + " offline")


func _has_limit_peer_key(peer: int) -> bool:
	if world == null or world.limits == null:
		return false
	var prefix := "peer:" + str(peer) + ":"
	for raw_key: Variant in world.limits.counts:
		if String(raw_key).begins_with(prefix):
			return true
	return false


func _phase_baseline_and_fresh() -> void:
	for name: String in SEATED_NAMES + EXTRA_NAMES:
		if data_by_name.has(name) and bool(data_by_name[name].get("connected", false)):
			_abort_peer(name)
	await process_frame
	_check_baseline("after everyone leaves")
	# Fresh client, new peer and client node, logs in to a saved character.
	var fresh_peer := 10
	var fresh = _make_client(fresh_peer, "Wren")
	world.links["Wren"] = func(view: Dictionary) -> void: _scripted_view(fresh_peer, view)
	var fresh_entry := {
		"name": "Wren",
		"email": data_by_name["Wren"]["email"],
		"peer": fresh_peer,
		"client": fresh,
		"id": data_by_name["Wren"]["id"],
		"seated": true,
		"connected": true,
	}
	data_by_name["Wren"]["fresh_client"] = fresh
	var logged: Dictionary = await _account_call(
		fresh, "login", {"email": fresh_entry["email"], "password": PASSWORD}
	)
	if not bool(logged.get("ok", false)):
		_fail("fresh client login failed: " + String(logged.get("line", "")))
		return
	var entered: Dictionary = await _account_call(fresh, "enter", {"character": fresh_entry["id"]})
	if not bool(entered.get("ok", false)):
		_fail("fresh client enter failed: " + String(entered.get("line", "")))
		return
	if fresh.view.is_empty():
		_fail("fresh client received no view")
		return
	if fresh.view.get("refused", "") != "" and not fresh.view.get("refused", "").is_empty():
		_fail("fresh client started with a refusal: " + String(fresh.view.get("refused", "")))
	if not (fresh.view.get("trade", {}) as Dictionary).is_empty():
		_fail("fresh client started with an open trade")
	if not (fresh.view.get("fight", {}) as Dictionary).is_empty():
		_fail("fresh client started with an open fight")
	if bool(fresh.view.get("resting", false)):
		_fail("fresh client started resting")
	if not (fresh.view.get("ground_piles", []) as Array).is_empty():
		_fail("fresh client started with a ground pile")
	if _string_list(fresh.view.get("inventory", [])) != ["item-rest"]:
		_fail("fresh client inventory is wrong: " + str(fresh.view.get("inventory", [])))
	if int(fresh.view.get("wallet", -1)) != 12:
		_fail("fresh client wallet is wrong: " + str(fresh.view.get("wallet", -1)))
	fresh.send("who", {})
	if fresh.view.get("refused", "").is_empty() == false:
		_fail("fresh client who was refused")
	fresh.send("walk", {"to": {"x": 17, "y": 13}})
	if fresh.view.get("refused", "").is_empty() == false:
		_fail("fresh client walk was refused")
	if not await _wait_for_walks({"Wren": Vector2i(17, 13)}):
		return
	fresh.send("say", {"text": "fresh Wren here"})
	if fresh.view.get("refused", "").is_empty() == false:
		_fail("fresh client say was refused")
	_observe_crowd()
	if world.sessions.size() != 1 or not world.sessions.has(fresh_peer):
		_fail("fresh client session count is wrong: " + str(world.sessions.size()))
	print("LOAD FRESH connected=1 clean=1")
	# Drop the fresh client and confirm the same baseline again.
	world.links.erase("Wren")
	world.login_links.erase(fresh_peer)
	world.handshake_links.erase(fresh_peer)
	fresh.link = Callable()
	if world._connections.has(fresh_peer):
		world._on_peer_disconnected(fresh_peer)
	await process_frame
	_check_baseline("after fresh client leaves")


func _check_baseline(label: String) -> void:
	if not world.sessions.is_empty():
		_fail(label + " left sessions: " + str(world.sessions.size()))
	if not world._peers.is_empty():
		_fail(label + " left seated peers: " + str(world._peers.size()))
	if not world._connections.is_empty():
		_fail(label + " left connections: " + str(world._connections.size()))
	if not world._hello_peers.is_empty():
		_fail(label + " left verified peers")
	if not world._peer_last_seen.is_empty():
		_fail(label + " left idle times")
	if not world._command_times.is_empty():
		_fail(label + " left command rate times: " + str(world._command_times.size()))
	if not world._rate_notice_at.is_empty() or not world._flood_notice_at.is_empty():
		_fail(label + " left rate notices")
	if not world._gone_peers.is_empty():
		_fail(label + " left gone peer markers")
	if not world.peer_addresses.is_empty():
		_fail(label + " left peer addresses")
	if not world.closed_peers.is_empty():
		_fail(label + " left closed peers")
	if (
		not world.links.is_empty()
		or not world.login_links.is_empty()
		or not world.handshake_links.is_empty()
	):
		_fail(label + " left test links")
	if not world._seen.is_empty():
		_fail(label + " left unsaved last-seen entries")
	if not world._jobs.is_empty() or world._job_thread != null:
		_fail(label + " left hash jobs")
	if world._job_peer != 0 or not world._job_action.is_empty():
		_fail(label + " left the last hash job peer")
	if world.limits != null:
		for raw_key: Variant in world.limits.counts:
			if String(raw_key).begins_with("peer:"):
				_fail(label + " left a limited-action peer bucket")
				break
	if not world.rules.trade.offers.is_empty():
		_fail(label + " left trade offers")
	if not world.rules._trade_pending.is_empty():
		_fail(label + " left queued trade notices")
	if not world.rules.fights.is_empty():
		_fail(label + " left fights")
	if not world.rules.challenges.is_empty():
		_fail(label + " left challenges")
	if not world.rules.ground.view_list(WorldRules.TOWN_MAP).is_empty():
		_fail(label + " left ground piles")
	for name: String in SEATED_NAMES:
		if (
			not world.rules.bank.list_line(name).is_empty()
			and world.rules.bank.list_line(name) != WorldBank.EMPTY_LINE
		):
			_fail(label + " left a bank item for " + name)
		if bool(world.rules.players.get(name, {}).get("online", false)):
			_fail(label + " left " + name + " online")
		if not String(world.rules.players.get(name, {}).get("fight_id", "")).is_empty():
			_fail(label + " left " + name + " in a fight")
		if not (world.rules.players.get(name, {}).get("path", []) as Array).is_empty():
			_fail(label + " left " + name + " on a path")
	var net_peer = world.multiplayer.multiplayer_peer if world.multiplayer != null else null
	if net_peer != null and net_peer.has_method("get_available_packet_count"):
		if int(net_peer.call("get_available_packet_count")) != 0:
			_fail(label + " left queued network packets")
	print(
		(
			"LOAD BASELINE label="
			+ label.replace(" ", "_")
			+ " sessions="
			+ str(world.sessions.size())
			+ " peers="
			+ str(world._peers.size())
			+ " connections="
			+ str(world._connections.size())
			+ " offers="
			+ str(world.rules.trade.offers.size())
			+ " fights="
			+ str(world.rules.fights.size())
			+ " jobs="
			+ str(world._jobs.size())
			+ " max_crowd="
			+ str(max_crowd_observed)
		)
	)
