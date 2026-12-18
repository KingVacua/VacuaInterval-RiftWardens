extends SceneTree
## Headless adversarial check of the server network layer: bad raw WebSocket
## frames, bad message payloads, protocol hello, limits, isolation and
## disconnect cleanup.
##
##   godot --headless --path game --script res://tests/net_check.gd
##
## Prints "NET OK" and exits 0, or lists the failures and exits 1.

const WorldScene := preload("res://server/world.tscn")
const WorldScript := preload("res://server/world.gd")
const ClientScene := preload("res://server/client.tscn")
const NetScript := preload("res://server/net.gd")
const WorldTradeScript := preload("res://server/world_trade.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const CLOSED_LINE := "connection closed"
const MAX_FRAME_EXPECTED := 8192
const ACCOUNT_TRIES := WorldScript.ACCOUNT_TRIES

var failures: Array = []
var base := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	base = "user://net_check_" + str(Time.get_ticks_usec())
	await _test_malformed_frames()
	await _test_bad_payloads()
	_test_protocol_version()
	_test_limits_and_oversize()
	await _test_idle_drip_does_not_hold_a_slot()
	_test_isolation()
	_test_disconnect_cleanup()
	await process_frame
	await process_frame
	_remove(base)
	if failures.is_empty():
		print("NET OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("NET FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _world(listen := false, path := ""):
	var world = WorldScene.instantiate()
	world.listen = listen
	world.chapter_path = CHAPTER
	if path.is_empty():
		world.store_data = false
	else:
		world.data_path = path
	root.add_child(world)
	if world.rules == null:
		_fail("the world did not start")
	return world


func _listening_world():
	var world = null
	for attempt: int in 8:
		world = WorldScene.instantiate()
		world.listen = true
		world.store_data = false
		world.chapter_path = CHAPTER
		world.port = 18000 + ((Time.get_ticks_usec() + attempt * 37) % 1500)
		root.add_child(world)
		await process_frame
		if world.rules != null and world.multiplayer.has_multiplayer_peer():
			return world
		if world != null:
			world.queue_free()
		await process_frame
	_fail("the test server could not listen")
	return world


func _event_count(world, phrase: String) -> int:
	var count := 0
	for line: Variant in world.events:
		if String(line) == phrase:
			count += 1
	return count


func _check_peer_cleared(world, peer: int, label: String) -> void:
	if world.sessions.has(peer):
		_fail(label + " left a session")
	if world._peers.has(peer):
		_fail(label + " left a seated peer")
	if world._connections.has(peer):
		_fail(label + " left a connection slot")
	if world._gone_peers.has(peer):
		_fail(label + " left the gone-peer map")
	var hello: Variant = world.get("_hello_peers")
	if hello is Dictionary and (hello as Dictionary).has(peer):
		_fail(label + " left the verified-peer map")
	var last_seen: Variant = world.get("_peer_last_seen")
	if last_seen is Dictionary and (last_seen as Dictionary).has(peer):
		_fail(label + " left the idle-time map")
	for prefix: String in ["peer:", "hello:"]:
		var key := prefix + str(peer)
		if world._command_times.has(key):
			_fail(label + " left rate times")
		if world._rate_notice_at.has(key) or world._flood_notice_at.has(key):
			_fail(label + " left a rate notice")


func _connect_peer(world, peer: int, name: String) -> Dictionary:
	world._on_peer_connected(peer)
	var replies: Array = []
	world.login_links[peer] = func(result: Dictionary) -> void: replies.append(result)
	var views: Array = []
	if not name.is_empty():
		world.links[name] = func(view: Dictionary) -> void: views.append(view)
	world._on_hello(peer, name, NetScript.PROTOCOL_VERSION)
	return {"replies": replies, "views": views}


func _account_client(world, peer: int):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.request(peer, message)
	world.login_links[peer] = client.receive_login
	return client


func _sign_in(world, peer: int, email: String, name: String) -> Dictionary:
	world._on_peer_connected(peer)
	world._on_hello(peer, "", NetScript.PROTOCOL_VERSION)
	var client = _account_client(world, peer)
	client.send("create_account", {"email": email, "password": "correct horse"})
	if not bool(client.login_result.get("ok", false)):
		_fail("the test account was not made: " + String(client.login_result.get("line", "")))
	client.send("create_character", {"name": name})
	if not bool(client.login_result.get("ok", false)):
		_fail("the test character was not made: " + String(client.login_result.get("line", "")))
	var id := ""
	for entry: Dictionary in client.characters:
		if String(entry.get("name", "")) == name:
			id = String(entry.get("id", ""))
	if id.is_empty():
		_fail("the test character id was not found")
		return {"client": client, "id": ""}
	world.links[name] = client.receive_view
	client.send("enter", {"character": id})
	if not bool(client.login_result.get("ok", false)):
		_fail("the test character did not enter: " + String(client.login_result.get("line", "")))
	return {"client": client, "id": id}


func _ask(world, peer: int, name: String, action: String, payload: Dictionary) -> Dictionary:
	var seq := int(world.rules.players.get(name, {}).get("seq", 0)) + 1
	return world.request(peer, {"action": action, "payload": payload, "seq": seq})


func _tcp_connect(port: int) -> StreamPeerTCP:
	var tcp := StreamPeerTCP.new()
	var err := tcp.connect_to_host("127.0.0.1", port)
	if err != OK:
		return null
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		tcp.poll()
		if tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			return tcp
		if tcp.get_status() == StreamPeerTCP.STATUS_ERROR:
			return null
		await process_frame
	return null


func _ws_open(port: int) -> StreamPeerTCP:
	var tcp: StreamPeerTCP = await _tcp_connect(port)
	if tcp == null:
		return null
	var request := (
		"GET / HTTP/1.1\r\n"
		+ "Host: 127.0.0.1:"
		+ str(port)
		+ "\r\n"
		+ "Upgrade: websocket\r\n"
		+ "Connection: Upgrade\r\n"
		+ "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n"
		+ "Sec-WebSocket-Version: 13\r\n\r\n"
	)
	if tcp.put_data(request.to_utf8_buffer()) != OK:
		tcp.disconnect_from_host()
		return null
	var response := PackedByteArray()
	var end := -1
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		tcp.poll()
		var available := tcp.get_available_bytes()
		if available > 0:
			var part := tcp.get_data(available)
			if int(part[0]) == OK:
				response.append_array(part[1] as PackedByteArray)
			end = _header_end(response)
			if end >= 0:
				break
		await process_frame
	if end < 0:
		tcp.disconnect_from_host()
		return null
	var head := response.slice(0, end + 4).get_string_from_ascii()
	if not head.begins_with("HTTP/1.1 101"):
		tcp.disconnect_from_host()
		return null
	return tcp


func _header_end(data: PackedByteArray) -> int:
	for i: int in range(0, data.size() - 3):
		if data[i] == 13 and data[i + 1] == 10 and data[i + 2] == 13 and data[i + 3] == 10:
			return i
	return -1


func _wait_new_peer(world, before_keys: Array) -> int:
	for i: int in 120:
		await process_frame
		for key: Variant in world._connections.keys():
			if not before_keys.has(key):
				return int(key)
	return 0


func _masked_frame(opcode: int, payload: PackedByteArray, claimed_length := -1) -> PackedByteArray:
	var mask := PackedByteArray([0x11, 0x22, 0x33, 0x44])
	var out := PackedByteArray([0x80 | opcode])
	var size := payload.size() if claimed_length < 0 else claimed_length
	if size < 126:
		out.append(0x80 | size)
	elif size <= 0xFFFF:
		out.append(0x80 | 126)
		out.append((size >> 8) & 0xFF)
		out.append(size & 0xFF)
	else:
		out.append(0x80 | 127)
		for shift: int in range(56, -1, -8):
			out.append((size >> shift) & 0xFF)
	out.append_array(mask)
	for i: int in payload.size():
		out.append(payload[i] ^ mask[i % 4])
	return out


func _test_malformed_frames() -> void:
	var world = await _listening_world()
	if world == null or world.rules == null:
		return
	world.now_override = 1000.0
	var mp: Variant = world.multiplayer.multiplayer_peer
	if not (mp is WebSocketMultiplayerPeer):
		_fail("the test server has no WebSocket peer")
		world.queue_free()
		return
	var ws := mp as WebSocketMultiplayerPeer
	if ws.get_inbound_buffer_size() != MAX_FRAME_EXPECTED:
		_fail("the server inbound frame cap is not " + str(MAX_FRAME_EXPECTED) + ": " + str(ws.get_inbound_buffer_size()))
	if ws.get_max_queued_packets() > 128:
		_fail("the server queued frame cap is too high: " + str(ws.get_max_queued_packets()))
	var memory_before := OS.get_static_memory_usage()
	var memory_peak := memory_before
	var bad_prefix := PackedByteArray([0x82, 0xFF])
	bad_prefix.append_array(PackedByteArray([0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01]))
	bad_prefix.append_array(PackedByteArray([0x11, 0x22, 0x33, 0x44]))
	var over := PackedByteArray()
	over.resize(MAX_FRAME_EXPECTED + 808)
	var cases := [
		{"name": "bad length prefix", "bytes": bad_prefix, "server_closes": true},
		{"name": "length longer than max frame", "bytes": _masked_frame(0x82, over), "server_closes": true},
		{"name": "claimed 1 GB length", "bytes": _masked_frame(0x82, PackedByteArray(), 1000000000), "server_closes": false},
		{"name": "zero length", "bytes": _masked_frame(0x82, PackedByteArray()), "server_closes": false},
		{"name": "partial header", "bytes": PackedByteArray([0x81]), "server_closes": false},
		{"name": "partial body then disconnect", "bytes": _masked_frame(0x82, PackedByteArray([1, 2, 3]), 10), "server_closes": false},
		{"name": "garbage bytes before header", "bytes": PackedByteArray([0x00, 0xFF, 0x67, 0x61, 0x72, 0x62, 0x61, 0x67, 0x65]), "server_closes": false},
		{"name": "invalid UTF-8 text frame", "bytes": _masked_frame(0x81, PackedByteArray([0xFF, 0xFE, 0xFD])), "server_closes": true},
	]
	for case: Dictionary in cases:
		world.events.clear()
		var before_keys: Array = world._connections.keys()
		var tcp: StreamPeerTCP = await _ws_open(world.port)
		if tcp == null:
			_fail(case["name"] + ": raw WebSocket connect failed")
			continue
		var peer := await _wait_new_peer(world, before_keys)
		if peer == 0:
			_fail(case["name"] + ": the connection did not reach the server")
			tcp.disconnect_from_host()
			continue
		if tcp.put_data(case["bytes"]) != OK:
			_fail(case["name"] + ": raw frame write failed")
		for i: int in 25:
			await process_frame
			memory_peak = maxi(memory_peak, OS.get_static_memory_usage())
		if bool(case.get("server_closes", false)) and world._connections.has(peer):
			_fail(case["name"] + ": the server kept a broken connection open")
		tcp.disconnect_from_host()
		tcp = null
		for i: int in 20:
			await process_frame
		if world._connections.has(peer):
			world.now_override += WorldScript.SESSION_IDLE_SECONDS + 1.0
			world.expire_idle_sessions()
			for i: int in 20:
				await process_frame
		if world._connections.has(peer):
			_fail(case["name"] + ": the connection slot stayed open")
		_check_peer_cleared(world, peer, case["name"])
		var closed_lines := _event_count(world, CLOSED_LINE)
		if closed_lines != 1:
			_fail(case["name"] + ": expected one plain connection line, got " + str(closed_lines))
		if world.rules == null or not world.multiplayer.has_multiplayer_peer():
			_fail(case["name"] + ": the server stopped")
		if not ws.get_signal_connection_list("peer_disconnected").is_empty() and ws == null:
			_fail(case["name"] + ": lost the server peer")
	if memory_peak - memory_before > 8 * 1024 * 1024:
		_fail("memory grew for a claimed large frame: " + str(memory_peak - memory_before))
	world.events.clear()
	var alive: Dictionary = world.request(0, {"action": "ping", "payload": {}, "seq": 1})
	if not bool(alive.get("ok", false)):
		_fail("the server did not answer after malformed frames")
	world.queue_free()
	await process_frame


func _deep_value(depth: int) -> Dictionary:
	var value: Variant = {"leaf": 1}
	for i: int in depth:
		value = {"x": value}
	return {"text": value}


func _test_bad_payloads() -> void:
	var world = _world(false)
	world.now_override = 1000.0
	var seen: Array = []
	_connect_peer(world, 1, "A")
	world.links["A"] = func(view: Dictionary) -> void: seen.append(view)
	var before := JSON.stringify(world.rules.view("A"))
	world.events.clear()
	var bad_bodies := [
		{"name": "non-JSON text body", "body": "not json"},
		{"name": "list body", "body": [1, 2, 3]},
		{"name": "number body", "body": 42},
		{"name": "empty body", "body": {}},
		{"name": "unknown message type", "body": {"action": "__unknown__", "payload": {}, "seq": 1}},
		{"name": "missing action", "body": {"payload": {}, "seq": 2}},
		{"name": "wrong action type", "body": {"action": 123, "payload": {}, "seq": 3}},
		{"name": "wrong payload type", "body": {"action": "say", "payload": "wrong", "seq": 4}},
		{"name": "wrong seq type", "body": {"action": "who", "payload": {}, "seq": "5"}},
		{"name": "wrong seq nan", "body": {"action": "who", "payload": {}, "seq": NAN}},
		{"name": "huge single command", "body": {"action": "say", "payload": {"text": "x".repeat(20000)}, "seq": 6}},
		{"name": "deeply nested payload", "body": {"action": "who", "payload": _deep_value(2000), "seq": 7}},
	]
	for case: Dictionary in bad_bodies:
		seen.clear()
		world.request(1, case["body"])
		var lines := 0
		for view: Dictionary in seen:
			if not String(view.get("refused", "")).is_empty():
				lines += 1
		if lines != 1:
			_fail(case["name"] + ": expected one plain refusal line, got " + str(lines))
		if JSON.stringify(world.rules.view("A")) != before:
			_fail(case["name"] + ": a bad body changed the player state")
		if world.closed_peers.has(1) or not world._connections.has(1):
			_fail(case["name"] + ": a bad body closed the usable connection")
	# A deeply nested payload must be refused before JSON.stringify with a
	# plain line, not a partial engine error.
	seen.clear()
	world._on_message(1, "who", _deep_value(64), 8)
	if seen.is_empty() or String((seen[seen.size() - 1] as Dictionary).get("refused", "")) != WorldScript.BAD_COMMAND_LINE:
		_fail("a deeply nested payload was not refused with the plain bad-command line: " + str(seen))
	if world.rules.players["A"].get("seq", 0) != 0:
		_fail("a bad payload advanced the player sequence")
	var usable: Dictionary = world.request(1, {"action": "who", "payload": {}, "seq": 100})
	if String(usable.get("ignored", "")) != "":
		_fail("the connection was not usable after bad payloads: " + str(usable))
	world.queue_free()


func _test_protocol_version() -> void:
	var world = _world(false)
	world.now_override = 1000.0
	world._on_peer_connected(1)
	var replies: Array = []
	world.login_links[1] = func(result: Dictionary) -> void: replies.append(result)
	world._on_hello(1, "Rook", NetScript.PROTOCOL_VERSION - 1)
	if replies.is_empty():
		_fail("an old client got no refusal line")
	else:
		var answer: Dictionary = replies[0]
		if String(answer.get("line", "")) != NetScript.OUTDATED_LINE:
			_fail("an old client got the wrong refusal line: " + str(answer))
		if not bool(answer.get("ended", false)):
			_fail("an old client was not ended")
	if world.rules.players.has("Rook"):
		_fail("an old client was seated")
	# Wrong version still cannot send a game command before a good hello.
	replies.clear()
	world._on_message(1, "ping", {}, 1)
	if replies.is_empty():
		_fail("an old client could send a game command before a good hello")
	elif bool((replies[0] as Dictionary).get("ok", false)):
		_fail("an old client got an ok for a game command")
	# Peer 2 skips hello entirely.
	world._on_peer_connected(2)
	var skipper: Array = []
	world.login_links[2] = func(result: Dictionary) -> void: skipper.append(result)
	world._on_message(2, "ping", {}, 1)
	if skipper.is_empty():
		_fail("a client that skipped hello was not refused")
	elif bool((skipper[0] as Dictionary).get("ok", false)):
		_fail("a client that skipped hello got an ok for ping")
	skipper.clear()
	world._on_message(2, "who", {}, 2)
	if skipper.is_empty():
		_fail("a client that skipped hello could send who")
	world.events.clear()
	# A valid hello makes the peer usable.
	var valid: Array = []
	world.login_links[3] = func(result: Dictionary) -> void: valid.append(result)
	var views: Array = []
	world.links["A"] = func(view: Dictionary) -> void: views.append(view)
	world._on_peer_connected(3)
	world._on_hello(3, "A", NetScript.PROTOCOL_VERSION)
	world._on_message(3, "who", {}, 1)
	if int(world.rules.players.get("A", {}).get("seq", 0)) != 1:
		_fail("a valid hello could not send a game command")
	if world.events.size() > 1:
		_fail("protocol refusals wrote extra events: " + str(world.events))
	var hello_views: Array = []
	world.links["B"] = func(view: Dictionary) -> void: hello_views.append(view)
	var hello_replies: Array = []
	world.login_links[4] = func(result: Dictionary) -> void: hello_replies.append(result)
	world._on_peer_connected(4)
	for i: int in WorldScript.COMMAND_RATE_LIMIT + 5:
		world._on_hello(4, "B", NetScript.PROTOCOL_VERSION)
	var hello_rate := 0
	for view: Dictionary in hello_views:
		if String(view.get("refused", "")) == WorldScript.RATE_LIMIT_LINE:
			hello_rate += 1
	if hello_rate != 1:
		_fail("a hello flood did not get one plain rate line: " + str(hello_rate))
	world._on_message(4, "who", {}, 1)
	if int(world.rules.players.get("B", {}).get("seq", 0)) != 1:
		_fail("a rate-limited hello blocked a later game command")
	world.queue_free()


func _test_limits_and_oversize() -> void:
	var world = _world(false)
	world.now_override = 1000.0
	var seen: Array = []
	_connect_peer(world, 1, "A")
	world.links["A"] = func(view: Dictionary) -> void: seen.append(view)
	seen.clear()
	var limit: int = WorldScript.COMMAND_RATE_LIMIT
	for i: int in limit + 5:
		world._on_message(1, "who", {}, i + 1)
	var rate_lines := 0
	for view: Dictionary in seen:
		if String(view.get("refused", "")) == WorldScript.RATE_LIMIT_LINE:
			rate_lines += 1
	if rate_lines != 1:
		_fail("the rate limit did not send one plain line: " + str(rate_lines))
	if int(world.rules.players["A"].get("seq", 0)) != limit:
		_fail("the rate limit did not drop extra commands: " + str(world.rules.players["A"].get("seq", 0)))
	if world.closed_peers.has(1) or not world._connections.has(1):
		_fail("the rate limit closed the connection")
	world.now_override += 2.0
	seen.clear()
	world._on_message(1, "who", {}, 100)
	if not seen.is_empty() and int(world.rules.players["A"].get("seq", 0)) != 100:
		_fail("the connection did not work after the rate window")
	# A flood closes with one plain line.
	world.now_override += 2.0
	seen.clear()
	for i: int in WorldScript.COMMAND_FLOOD_LIMIT + 10:
		world._on_message(1, "who", {}, 1000 + i)
	if not world.closed_peers.has(1) or world._connections.has(1):
		_fail("a flood did not close the connection")
	var flood_lines := 0
	for view: Dictionary in seen:
		if String(view.get("refused", "")) == WorldScript.FLOOD_CLOSE_LINE:
			flood_lines += 1
	if flood_lines != 1:
		_fail("a flood did not send one plain close line: " + str(flood_lines))
	var alive: Dictionary = world.request(2, {"action": "ping", "payload": {}, "seq": 1})
	if not bool(alive.get("ok", false)):
		_fail("the server did not answer after a flood: " + str(alive))
	# An oversized single command is refused before any rule runs.
	_connect_peer(world, 2, "B")
	var before := JSON.stringify(world.rules.view("B"))
	var seq_before := int(world.rules.players["B"].get("seq", 0))
	var answer: Dictionary = world.request(
		2, {"action": "say", "payload": {"text": "x".repeat(20000)}, "seq": 50}
	)
	if String(answer.get("ignored", "")) != WorldScript.LONG_COMMAND_LINE:
		_fail("an oversized command was not refused with the size line: " + str(answer))
	if int(world.rules.players["B"].get("seq", 0)) != seq_before:
		_fail("an oversized command advanced the sequence")
	if JSON.stringify(world.rules.view("B")) != before:
		_fail("an oversized command changed the player state")
	if world.closed_peers.has(2) or not world._connections.has(2):
		_fail("an oversized command closed the connection")
	world.queue_free()


func _test_idle_drip_does_not_hold_a_slot() -> void:
	var world = await _listening_world()
	if world == null or world.rules == null:
		return
	world.now_override = 1000.0
	world.events.clear()
	var before_keys: Array = world._connections.keys()
	var tcp: StreamPeerTCP = await _ws_open(world.port)
	if tcp == null:
		_fail("the drip test could not connect")
		world.queue_free()
		return
	var peer := await _wait_new_peer(world, before_keys)
	if peer == 0:
		_fail("the drip connection did not reach the server")
		tcp.disconnect_from_host()
		world.queue_free()
		return
	# Drip one byte at a time of a partial frame. The server must not count
	# these as commands or reset the idle clock.
	var partial := _masked_frame(0x82, PackedByteArray([1, 2, 3]), 10)
	for i: int in mini(partial.size(), 12):
		tcp.put_data(PackedByteArray([partial[i]]))
		await process_frame
	if not world._connections.has(peer):
		_fail("the drip connection did not hold a slot")
	world.now_override += WorldScript.SESSION_IDLE_SECONDS + 1.0
	var active_views: Array = []
	world.links["B"] = func(view: Dictionary) -> void: active_views.append(view)
	world.handshake_links[51] = func(_world_state: Dictionary) -> void: pass
	world._on_peer_connected(51)
	world._on_hello(51, "B", NetScript.PROTOCOL_VERSION)
	world.expire_idle_sessions()
	for i: int in 20:
		await process_frame
	if world._connections.has(peer):
		_fail("a dripping connection held its slot after the idle timeout")
	_check_peer_cleared(world, peer, "an idle dropped connection")
	if not world._connections.has(51):
		_fail("the idle check closed an active connection")
	if _event_count(world, CLOSED_LINE) != 1:
		_fail("an idle connection drop gave the wrong number of plain lines: " + str(world.events))
	tcp.disconnect_from_host()
	tcp = null
	world.queue_free()
	await process_frame


func _test_isolation() -> void:
	var world = _world(false)
	world.now_override = 1000.0
	_connect_peer(world, 1, "A")
	_connect_peer(world, 2, "B")
	world.events.clear()
	var challenge: Dictionary = _ask(world, 1, "A", "fight_challenge", {"target": "B"})
	if String(challenge.get("ignored", "")) != "":
		_fail("the isolation fight challenge was refused: " + str(challenge))
	var accept: Dictionary = _ask(world, 2, "B", "fight_answer", {"accept": true})
	if String(accept.get("ignored", "")) != "" or world.rules.fights.is_empty():
		_fail("the isolation fight did not start: " + str(accept))
	else:
		var fight_id := String(world.rules.players["A"].get("fight_id", ""))
		var fight = world.rules.fights.get(fight_id, null)
		var before := JSON.stringify(fight.log) if fight != null else ""
		var other_side: Dictionary = _ask(world, 1, "A", "fight_pick", {"id": "move:m1", "side": "right"})
		if String(other_side.get("ignored", "")) != "you move only your own fighter":
			_fail("another fight side was not refused with the existing line: " + str(other_side))
		var other_owner: Dictionary = _ask(world, 1, "A", "fight_pick", {"id": "move:m1", "owner": "B"})
		if String(other_owner.get("ignored", "")) != "you move only your own fighter":
			_fail("another fighter owner was not refused with the existing line: " + str(other_owner))
		var after := JSON.stringify(fight.log) if fight != null else ""
		if before != after:
			_fail("a spoofed fight pick changed the fight")
		world.request(1, {"action": "fight_close", "payload": {}, "seq": int(world.rules.players["A"].get("seq", 0)) + 1})
		if not world.rules.fights.is_empty():
			_fail("the isolation fight did not close")
	# Trade: putting another player in the payload must not make the offer
	# come from that player or accept for that player.
	world.rules.trade.set_inventory("A", ["item-might"])
	world.rules.trade.set_inventory("B", ["item-wits"])
	var offer: Dictionary = _ask(world, 1, "A", "trade_offer", {"target": "B", "items": ["item-might"], "from": "B"})
	if String(offer.get("ignored", "")) != "":
		_fail("the isolation trade offer was refused: " + str(offer))
	var offer_id: String = world.rules.trade.offer_id_for("A")
	if offer_id.is_empty():
		_fail("the trade offer was not opened from the caller")
	else:
		var state: Dictionary = world.rules.trade.state_for(offer_id, world.now_override)
		if String(state.get("from", "")) != "A":
			_fail("a forged from field changed the trade owner: " + str(state))
		if world.rules.trade.inventory_of("B") != ["item-wits"]:
			_fail("a forged trade offer changed the other player's inventory")
		var early: Dictionary = _ask(world, 1, "A", "trade_accept", {"accept": true, "from": "B"})
		if String(early.get("ignored", "")) != "":
			_fail("the caller could not accept its own side: " + str(early))
		if world.rules.trade.inventory_of("A") != ["item-might"]:
			_fail("one player accepted the trade for both sides")
		var pending: Dictionary = world.rules.trade.state_for(offer_id, world.now_override)
		if bool(pending.get("to_accepted", false)):
			_fail("one player set the other side accepted")
		world.request(2, {"action": "trade_decline", "payload": {}, "seq": int(world.rules.players["B"].get("seq", 0)) + 1})
	world.queue_free()
	# Account ownership: a client cannot enter, rename or delete another
	# account's character by putting its id in the message.
	var owned = _world(false, base + "/isolation")
	owned.now_override = 1000.0
	var rook := _sign_in(owned, 1, "a@example.com", "Rook")
	var wren := _sign_in(owned, 2, "b@example.com", "Wren")
	var wren_id := String(wren.get("id", ""))
	var rook_id := String(rook.get("id", ""))
	var wren_doc_before: Dictionary = owned.store.load_character(wren_id)
	var enter: Dictionary = owned.request(1, {"action": "enter", "payload": {"character": wren_id}, "seq": int(owned.rules.players["Rook"].get("seq", 0)) + 1})
	if String(enter.get("line", "")) != "That character is not yours.":
		_fail("another account's character id was not refused on enter: " + str(enter))
	var renamed: Dictionary = owned.request(1, {"action": "rename_character", "payload": {"character": wren_id, "name": "Taken"}, "seq": int(owned.rules.players["Rook"].get("seq", 0)) + 1})
	if String(renamed.get("line", "")) != "That character is not yours.":
		_fail("another account's character id was not refused on rename: " + str(renamed))
	var deleted: Dictionary = owned.request(1, {"action": "delete_character", "payload": {"character": wren_id}, "seq": int(owned.rules.players["Rook"].get("seq", 0)) + 1})
	if String(deleted.get("line", "")) != "That character is not yours.":
		_fail("another account's character id was not refused on delete: " + str(deleted))
	if owned.store.load_character(wren_id).is_empty():
		_fail("another account deleted the character")
	elif JSON.stringify(owned.store.load_character(wren_id)) != JSON.stringify(wren_doc_before):
		_fail("another account changed the character save")
	if not owned.rules.players.has("Rook") or not owned.rules.players.has("Wren"):
		_fail("isolation requests changed the seated characters")
	owned.queue_free()
	await process_frame


func _test_disconnect_cleanup() -> void:
	# Fight disconnect.
	var fight_world = _world(false, base + "/drop_fight")
	fight_world.now_override = 1000.0
	var rook_f := _sign_in(fight_world, 1, "a@example.com", "Rook")
	var wren_f := _sign_in(fight_world, 2, "b@example.com", "Wren")
	fight_world.rules.fixed_fight_seed = 31415
	var asked: Dictionary = _ask(fight_world, 1, "Rook", "fight_challenge", {"target": "Wren"})
	var accepted: Dictionary = _ask(fight_world, 2, "Wren", "fight_answer", {"accept": true})
	if String(asked.get("ignored", "")) != "" or String(accepted.get("ignored", "")) != "" or fight_world.rules.fights.is_empty():
		_fail("the disconnect fight did not start: " + str(asked) + " / " + str(accepted))
	else:
		fight_world.events.clear()
		fight_world._on_peer_disconnected(1)
		if not fight_world.rules.fights.is_empty():
			_fail("a fight disconnect left the fight object")
		if not String(fight_world.rules.players["Rook"].get("fight_id", "")).is_empty():
			_fail("a fight disconnect left the dropped player in a fight")
		if not String(fight_world.rules.players["Wren"].get("fight_id", "")).is_empty():
			_fail("a fight disconnect left the other player in a fight")
		var wren_view: Dictionary = fight_world.rules.view("Wren")
		if not (wren_view.get("fight", {}) as Dictionary).is_empty():
			_fail("a fight disconnect left the fight in the other view")
		var line := String(wren_view.get("line", ""))
		if not (line.contains("Rook") and line.contains("left the fight")):
			_fail("a fight disconnect gave the wrong line: " + line)
		if String(wren_f["client"].view.get("line", "")) != line:
			_fail("the other client did not see the fight disconnect line")
		if not bool(fight_world.rules.players.get("Wren", {}).get("online", false)):
			_fail("a fight disconnect took the other player offline")
		if bool(fight_world.rules.players.get("Rook", {}).get("online", true)):
			_fail("the dropped fighter stayed online")
		_check_peer_cleared(fight_world, 1, "a fight disconnect")
		if not String(fight_world.store.load_character(String(rook_f["id"])).get("session_id", "")).is_empty():
			_fail("a fight disconnect left the claim on the save")
		var next: Dictionary = _ask(fight_world, 2, "Wren", "say", {"text": "still here"})
		if String(next.get("ignored", "")) != "":
			_fail("the other player could not act after a fight disconnect: " + str(next))
	fight_world.queue_free()
	await process_frame
	# Trade disconnect.
	var trade_world = _world(false, base + "/drop_trade")
	trade_world.now_override = 1000.0
	_sign_in(trade_world, 1, "a@example.com", "Rook")
	var wren_t := _sign_in(trade_world, 2, "b@example.com", "Wren")
	trade_world.rules.trade.set_inventory("Rook", ["item-might"])
	trade_world.rules.trade.set_inventory("Wren", ["item-wits"])
	var offered: Dictionary = _ask(trade_world, 1, "Rook", "trade_offer", {"target": "Wren", "items": ["item-might"]})
	if String(offered.get("ignored", "")) != "" or trade_world.rules.trade.offers.size() != 1:
		_fail("the disconnect trade did not open: " + str(offered))
	else:
		trade_world.events.clear()
		trade_world._on_peer_disconnected(1)
		if not trade_world.rules.trade.offers.is_empty():
			_fail("a trade disconnect left the offer object")
		if not trade_world.rules._trade_pending.is_empty():
			_fail("a trade disconnect left a pending notice")
		if String(wren_t["client"].last_trade_line) != WorldTradeScript.LEFT_LINE:
			_fail("the other player did not see the trade left line: " + String(wren_t["client"].last_trade_line))
		if not (trade_world.rules.view("Wren").get("trade", {}) as Dictionary).is_empty():
			_fail("a trade disconnect left the trade in the other view")
		if not bool(trade_world.rules.players.get("Wren", {}).get("online", false)):
			_fail("a trade disconnect took the other player offline")
		_check_peer_cleared(trade_world, 1, "a trade disconnect")
		if trade_world.rules.trade.inventory_of("Wren") != ["item-wits"]:
			_fail("a trade disconnect changed the other inventory")
		var after: Dictionary = _ask(trade_world, 2, "Wren", "say", {"text": "still here"})
		if String(after.get("ignored", "")) != "":
			_fail("the other player could not act after a trade disconnect: " + str(after))
	trade_world.queue_free()
	await process_frame


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for folder: String in dir.get_directories():
		_remove(path.path_join(folder))
	for file: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
