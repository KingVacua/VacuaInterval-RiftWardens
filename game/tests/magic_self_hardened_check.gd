# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless attack and hardening check for the read-only magic_self route.
##
## Every attack goes through the real WorldScene request path: account sign-in,
## session expiry, rate limits, command size limits and the rule dispatch.
## It covers asks for another character by id, name and id-like fields, extra
## fields, the self field set true, missing, expired and ghost sessions, a
## one-tick burst, a huge payload, daily limit edges and rollover, wait edges,
## every spell part at threshold -1, threshold and threshold +1, and that a
## refused call leaves the caller's raw magic state unchanged.
##
##   godot --headless --path game --script res://tests/magic_self_hardened_check.gd
##
## Prints one MAGIC SELF HARDENED CASE line per case and finishes with
## "MAGIC SELF HARDENED OK (<cases> cases, <refusals> refusals)".

const WorldScene := preload("res://server/world.tscn")
const WorldScript := preload("res://server/world.gd")
const RpgMethod := preload("res://rpg/method.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const PLAYER := "Ash"
const OBSERVER := "Birch"
const PART_IDS := ["theory", "form", "word", "feel"]
const DAY_SECONDS := 1440.0

var failures: Array = []
var case_count := 0
var refusal_count := 0
var base := ""
var world = null
var player_peer := 0
var observer_peer := 0
var player_id := ""
var observer_id := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	base = "user://magic_self_hardened_check_" + str(OS.get_process_id())
	world = _new_world(base)
	if world == null:
		_case("real server world setup", false, "world setup failed")
		_finish()
		return
	world.peer_addresses[1] = "10.0.0.1"
	world.peer_addresses[2] = "10.0.0.2"
	world.peer_addresses[4] = "10.0.0.4"
	world.now_override = 1000.0
	player_peer = 1
	observer_peer = 2
	var ash := _sign_in(world, player_peer, "ash@example.com", "correct horse", PLAYER)
	var birch := _sign_in(world, observer_peer, "birch@example.com", "correct horse", OBSERVER)
	if not bool(ash.get("ok", false)) or not bool(birch.get("ok", false)):
		_case("two signed-in characters on the real server", false, str(ash) + " " + str(birch))
		await _cleanup()
		_finish()
		return
	player_id = String(ash.get("id", ""))
	observer_id = String(birch.get("id", ""))
	_case("two signed-in characters on the real server", not player_id.is_empty() and not observer_id.is_empty(), str(ash) + " " + str(birch))
	_test_other_character_payloads()
	_test_refused_call_changes_nothing()
	_test_wait_zero_and_one()
	_test_wait_just_after_cast()
	_test_daily_limit_edges()
	_test_daily_rollover()
	_test_threshold_edges()
	_test_burst_and_large_payload()
	_test_session_refusals()
	await _cleanup()
	_finish()


func _new_world(path: String):
	var out = WorldScene.instantiate()
	out.listen = false
	out.chapter_path = CHAPTER
	out.data_path = path
	root.add_child(out)
	if out.rules == null:
		failures.append("world did not start")
		return null
	return out


func _cleanup() -> void:
	if world != null:
		world.queue_free()
		world = null
	await process_frame
	_remove(base)


func _finish() -> void:
	if failures.is_empty():
		print("MAGIC SELF HARDENED OK (%d cases, %d refusals)" % [case_count, refusal_count])
		quit(0)
		return
	for failure: String in failures:
		printerr("MAGIC SELF HARDENED FAIL: " + failure)
	quit(1)


func _case(name: String, ok: bool, detail := "") -> bool:
	case_count += 1
	if ok:
		print("MAGIC SELF HARDENED CASE " + name + ": PASS")
		return true
	print("MAGIC SELF HARDENED CASE " + name + ": FAIL")
	failures.append(name + ": " + detail)
	printerr("MAGIC SELF HARDENED FAIL: " + name + ": " + detail)
	return false


func _sign_in(server, peer: int, email: String, password: String, name: String) -> Dictionary:
	server._on_peer_connected(peer)
	server.login_links[peer] = func(_result: Dictionary) -> void: pass
	var made: Dictionary = server.request(
		peer, {"action": "create_account", "payload": {"email": email, "password": password}}
	)
	if not bool(made.get("ok", false)):
		return {"ok": false, "line": "account: " + String(made.get("line", ""))}
	var with_character: Dictionary = server.request(
		peer, {"action": "create_character", "payload": {"name": name}}
	)
	if not bool(with_character.get("ok", false)):
		return {"ok": false, "line": "character: " + String(with_character.get("line", ""))}
	var id := ""
	for raw: Variant in with_character.get("characters", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("name", "")) == name:
			id = String((raw as Dictionary).get("id", ""))
	if id.is_empty():
		return {"ok": false, "line": "character id missing"}
	var entered: Dictionary = server.request(
		peer, {"action": "enter", "payload": {"character": id}}
	)
	if not bool(entered.get("ok", false)):
		return {"ok": false, "line": "enter: " + String(entered.get("line", ""))}
	return {"ok": true, "id": id, "peer": peer}


func _rules():
	return world.rules


func _character(server, who: String) -> Dictionary:
	var role := String(server.rules.players[who].get("role", ""))
	return RpgMethod.character(server.rules.party, role)


func _raw_magic(server, who: String) -> String:
	return JSON.stringify(_character(server, who).get("magic", {}))


func _self_view(result: Dictionary) -> Dictionary:
	var magic: Dictionary = (result.get("view", {}) as Dictionary).get("magic", {})
	var raw: Variant = (magic as Dictionary).get("self", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


func _self_spell(view: Dictionary, spell_id: String) -> Dictionary:
	for raw: Variant in view.get("spells", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == spell_id:
			return raw
	return {}


func _self_part(view: Dictionary, spell_id: String, part_id: String) -> Dictionary:
	for raw: Variant in _self_spell(view, spell_id).get("parts", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("id", "")) == part_id:
			return raw
	return {}


func _write_parts(server, who: String, spell_id: String, values: Dictionary) -> void:
	var state: Dictionary = server.rules.magic.ensure_state(_character(server, who))
	var parts: Dictionary = state.get("parts", {})
	parts[spell_id] = values.duplicate(true)
	state["parts"] = parts


func _full_parts(server, spell_id: String) -> Dictionary:
	var out: Dictionary = {}
	var spell: Dictionary = server.rules.magic.spells_by_id[spell_id]
	for part_id: String in PART_IDS:
		out[part_id] = int(server.rules.magic._part_requirement(spell, part_id))
	return out


func _prepare_spell(server, who: String, spell_id: String, values: Dictionary) -> void:
	var state: Dictionary = server.rules.magic.ensure_state(_character(server, who))
	var known: Array = state.get("known", [])
	if not known.has(spell_id):
		known.append(spell_id)
	state["known"] = known
	state["cast_ready_at"] = 0.0
	state["part_ready_at"] = 0.0
	state["day_uses"] = {}
	state["active"] = []
	state["cast_fails"] = {"day": -1, "count": 0}
	var parts: Dictionary = state.get("parts", {})
	parts[spell_id] = values.duplicate(true)
	state["parts"] = parts


func _grant(server, who: String, item_id: String, count: int) -> void:
	var out: Array = []
	for _i in count:
		out.append(item_id)
	server.rules.trade.add_items(who, out)


func _held(server, who: String, item_id: String) -> int:
	var count := 0
	for entry: Variant in server.rules.trade.inventory_of(who):
		if String(entry) == item_id:
			count += 1
	return count


func _fail_seed(server, who: String, spell_id: String) -> int:
	var state: Dictionary = server.rules.magic.ensure_state(_character(server, who))
	var chance: int = server.rules.magic._cast_chance(state)
	for seed_value in 500:
		server.rules.set_magic_seed(seed_value)
		if not server.rules.magic._roll(chance):
			return seed_value
	return -1


func _act_server(server, who: String, action: String, payload: Dictionary) -> Dictionary:
	var p: Dictionary = server.rules.players[who]
	var seq := int(p.get("seq", 0)) + 1
	return server.request(
		int(p.get("peer", 0)), {"action": action, "payload": payload, "seq": seq}
	)


func _self_route(server, who: String) -> Dictionary:
	return _act_server(server, who, "magic_self", {})


func _test_other_character_payloads() -> void:
	world.now_override = 2000.0
	_prepare_spell(world, PLAYER, "bend_lock", {"theory": 11, "form": 22, "word": 33, "feel": 44})
	_prepare_spell(world, OBSERVER, "bend_lock", {"theory": 97, "form": 96, "word": 95, "feel": 94})
	var ash_state: Dictionary = world.rules.magic.ensure_state(_character(world, PLAYER))
	ash_state["cast_ready_at"] = world.now_override + 12.5
	ash_state["cast_fails"] = {"day": world.rules.magic._day_of(world.now_override), "count": 1}
	var own_before := JSON.stringify(_self_view(_self_route(world, PLAYER)))
	var other_before := JSON.stringify(world.rules.view(OBSERVER).get("magic", {}))
	var refusal_line: String = world.rules.magic._line("self_only")
	var asks: Array = [
		["character id", {"character": observer_id}],
		["character name", {"name": OBSERVER}],
		["role", {"role": String(world.rules.players[OBSERVER].get("role", ""))}],
		["id field", {"id": observer_id}],
		["character_id field", {"character_id": observer_id}],
		["self_id field", {"self_id": observer_id}],
		["extra unknown field", {"unknown_extra": true}],
		["self true", {"self": true}],
		["self true for another character", {"self": true, "character": observer_id}],
	]
	var all_ok := true
	for pair: Variant in asks:
		var label := String(pair[0])
		var payload: Dictionary = pair[1]
		var result: Dictionary = _act_server(world, PLAYER, "magic_self", payload)
		var view := _self_view(result)
		var shown := JSON.stringify(view)
		var ok: bool = (
			String(result.get("ignored", "")) == refusal_line
			and not bool(result.get("changed", true))
			and int(_self_part(view, "bend_lock", "theory").get("value", -1)) == 11
			and shown.find("97") < 0
			and shown.find(OBSERVER) < 0
		)
		if ok:
			refusal_count += 1
		else:
			all_ok = false
		_case("another character ask by " + label + " is refused", ok, str(result))
	_case(
		"another character values never appear in the caller self view",
		all_ok
		and JSON.stringify(_self_view(_self_route(world, PLAYER))) == own_before
		and JSON.stringify(world.rules.view(OBSERVER).get("magic", {})) == other_before,
		"own or other self view changed"
	)


func _test_refused_call_changes_nothing() -> void:
	world.now_override = 2500.0
	var state: Dictionary = world.rules.magic.ensure_state(_character(world, PLAYER))
	state["cast_ready_at"] = world.now_override + 12.5
	state["cast_fails"] = {"day": world.rules.magic._day_of(world.now_override), "count": 1}
	_write_parts(world, PLAYER, "bend_lock", {"theory": 11, "form": 22, "word": 33, "feel": 44})
	var raw_before := _raw_magic(world, PLAYER)
	var view_before := JSON.stringify(_self_view(_self_route(world, PLAYER)))
	var refusal_line: String = world.rules.magic._line("self_only")
	var asks: Array = [
		{"character": observer_id},
		{"name": OBSERVER},
		{"self": true},
		{"new_unknown": true},
	]
	var all_refused := true
	for payload: Variant in asks:
		var result: Dictionary = _act_server(world, PLAYER, "magic_self", payload)
		if (
			String(result.get("ignored", "")) == refusal_line
			and not bool(result.get("changed", true))
		):
			refusal_count += 1
		else:
			all_refused = false
	var view_after := JSON.stringify(_self_view(_self_route(world, PLAYER)))
	var raw_after := _raw_magic(world, PLAYER)
	var ok: bool = all_refused and raw_after == raw_before and view_after == view_before
	_case(
		"a refused call leaves stored parts, daily count and wait unchanged",
		ok,
		"raw " + raw_before + " -> " + raw_after + " view " + view_before + " -> " + view_after
	)


func _test_wait_zero_and_one() -> void:
	world.now_override = 3000.0
	var state: Dictionary = world.rules.magic.ensure_state(_character(world, PLAYER))
	state["cast_ready_at"] = world.now_override
	var zero := _self_view(_self_route(world, PLAYER))
	var zero_ok: bool = is_equal_approx(float(zero.get("wait_seconds_left", -1.0)), 0.0)
	_case("wait seconds left is zero when the cast is ready now", zero_ok, str(zero))
	state["cast_ready_at"] = world.now_override + 1.0
	var one := _self_view(_self_route(world, PLAYER))
	var one_ok: bool = is_equal_approx(float(one.get("wait_seconds_left", -1.0)), 1.0)
	_case("wait seconds left is one when one second remains", one_ok, str(one))


func _test_wait_just_after_cast() -> void:
	world.now_override = 5000.0
	_prepare_spell(world, PLAYER, "bend_light", _full_parts(world, "bend_light"))
	var role := String(world.rules.players[PLAYER].get("role", ""))
	world.rules.party["health"][role] = world.rules._full_health(PLAYER)
	_grant(world, PLAYER, "item-wits", 1)
	var items_before := _held(world, PLAYER, "item-wits")
	world.rules.set_magic_seed(_fail_seed(world, PLAYER, "bend_light"))
	var cast: Dictionary = _act_server(world, PLAYER, "magic_cast", {"spell": "bend_light"})
	var wait_seconds := float(world.rules.magic.part_tuning.get("failed_cast_wait_seconds", 0.0))
	var immediate := _self_view(_self_route(world, PLAYER))
	var immediate_wait := float(immediate.get("wait_seconds_left", -1.0))
	world.now_override += 0.1
	var ticked := _self_view(_self_route(world, PLAYER))
	var ticked_wait := float(ticked.get("wait_seconds_left", -1.0))
	var ok: bool = (
		bool(cast.get("cast_failed", false))
		and bool(cast.get("changed", false))
		and _held(world, PLAYER, "item-wits") == items_before - 1
		and is_equal_approx(immediate_wait, wait_seconds)
		and absf(ticked_wait - maxf(0.0, wait_seconds - 0.1)) <= 0.051
		and ticked_wait <= immediate_wait
	)
	_case(
		"wait seconds left just after a cast equals the server wait and counts down",
		ok,
		"cast=" + str(cast) + " immediate=" + str(immediate_wait) + " ticked=" + str(ticked_wait)
	)


func _test_daily_limit_edges() -> void:
	world.now_override = 5500.0
	var limit := int(world.rules.magic.part_tuning.get("failed_cast_daily_limit", 0))
	var role := String(world.rules.players[PLAYER].get("role", ""))
	var limit_line: String = world.rules.magic._line("cast_failed_limit")
	_prepare_spell(world, PLAYER, "bend_light", _full_parts(world, "bend_light"))
	world.rules.party["health"][role] = world.rules._full_health(PLAYER)
	_grant(world, PLAYER, "item-wits", 2)
	var state: Dictionary = world.rules.magic.ensure_state(_character(world, PLAYER))
	var day: int = world.rules.magic._day_of(world.now_override)
	state["cast_fails"] = {"day": day, "count": limit}
	state["cast_ready_at"] = 0.0
	var raw_at_before := _raw_magic(world, PLAYER)
	var cast_at: Dictionary = _act_server(world, PLAYER, "magic_cast", {"spell": "bend_light"})
	var raw_at_after := _raw_magic(world, PLAYER)
	var view_at := _self_view(_self_route(world, PLAYER))
	var at_ok: bool = (
		bool(cast_at.get("refused", false))
		and not bool(cast_at.get("changed", true))
		and String(cast_at.get("ignored", "")) == limit_line
		and raw_at_after == raw_at_before
		and int(view_at.get("daily_casts_used", -1)) == limit
		and int(view_at.get("daily_cast_limit", -1)) == limit
	)
	if at_ok:
		refusal_count += 1
	_case("daily casts at exactly the limit are refused and shown at the limit", at_ok, str(cast_at) + " " + str(view_at))
	state["cast_fails"] = {"day": day, "count": limit + 1}
	state["cast_ready_at"] = 0.0
	var raw_over_before := _raw_magic(world, PLAYER)
	var cast_over: Dictionary = _act_server(world, PLAYER, "magic_cast", {"spell": "bend_light"})
	var raw_over_after := _raw_magic(world, PLAYER)
	var view_over := _self_view(_self_route(world, PLAYER))
	var raw_over_after_view := _raw_magic(world, PLAYER)
	var over_ok: bool = (
		bool(cast_over.get("refused", false))
		and not bool(cast_over.get("changed", true))
		and String(cast_over.get("ignored", "")) == limit_line
		and raw_over_after == raw_over_before
		and raw_over_after_view == raw_over_before
		and int(view_over.get("daily_casts_used", -1)) == limit
		and int(view_over.get("daily_cast_limit", -1)) == limit
	)
	if over_ok:
		refusal_count += 1
	_case("daily casts one above the limit are refused and shown capped at the limit", over_ok, str(cast_over) + " " + str(view_over))


func _test_daily_rollover() -> void:
	var limit := int(world.rules.magic.part_tuning.get("failed_cast_daily_limit", 0))
	var midnight := 4.0 * DAY_SECONDS
	world.now_override = midnight - 1.0
	var state: Dictionary = world.rules.magic.ensure_state(_character(world, PLAYER))
	state["cast_fails"] = {"day": world.rules.magic._day_of(world.now_override), "count": limit}
	state["cast_ready_at"] = world.now_override + 5.0
	var before := _self_view(_self_route(world, PLAYER))
	world.now_override = midnight
	var first := _self_view(_self_route(world, PLAYER))
	var second := _self_view(_self_route(world, PLAYER))
	world.now_override = midnight + 1.0
	var third := _self_view(_self_route(world, PLAYER))
	var count_ok: bool = (
		int(before.get("daily_casts_used", -1)) == limit
		and int(first.get("daily_casts_used", -1)) == 0
		and int(second.get("daily_casts_used", -1)) == 0
		and int(third.get("daily_casts_used", -1)) == 0
	)
	_case("daily count resets once at the game midnight and stays reset", count_ok, str(before) + " " + str(first) + " " + str(second) + " " + str(third))
	var waits := [
		float(before.get("wait_seconds_left", -1.0)),
		float(first.get("wait_seconds_left", -1.0)),
		float(second.get("wait_seconds_left", -1.0)),
		float(third.get("wait_seconds_left", -1.0)),
	]
	var wait_ok: bool = (
		is_equal_approx(float(waits[0]), 5.0)
		and is_equal_approx(float(waits[1]), 4.0)
		and is_equal_approx(float(waits[2]), 4.0)
		and is_equal_approx(float(waits[3]), 3.0)
		and float(waits[1]) <= float(waits[0])
		and float(waits[2]) <= float(waits[1])
		and float(waits[3]) <= float(waits[2])
	)
	_case("wait seconds never goes backwards across the daily rollover", wait_ok, str(waits))
	state["cast_fails"] = {"day": world.rules.magic._day_of(world.now_override), "count": 1}
	var new_day_first := _self_view(_self_route(world, PLAYER))
	var new_day_second := _self_view(_self_route(world, PLAYER))
	var kept_ok: bool = (
		int(new_day_first.get("daily_casts_used", -1)) == 1
		and int(new_day_second.get("daily_casts_used", -1)) == 1
	)
	_case("a new-day count stays one within that day until the next midnight", kept_ok, str(new_day_first) + " " + str(new_day_second))


func _test_threshold_edges() -> void:
	world.now_override = 7000.0
	var edges: Array = [
		[-1, "one below"],
		[0, "exactly at"],
		[1, "one above"],
	]
	var index := 0
	for raw_spell: Variant in world.rules.magic.spell_order:
		var spell_id := String(raw_spell)
		var spell: Dictionary = world.rules.magic.spells_by_id[spell_id]
		var requirement: Dictionary = spell.get("part_requirements", {})
		for part_id: String in PART_IDS:
			var threshold := int(requirement.get(part_id, 0))
			for edge: Variant in edges:
				var offset := int(edge[0])
				var label := String(edge[1])
				world.now_override = 7000.0 + float(index) * 1.1
				index += 1
				var values: Dictionary = {}
				for other_part: String in PART_IDS:
					values[other_part] = int(requirement.get(other_part, 0))
				values[part_id] = threshold + offset
				_write_parts(world, PLAYER, spell_id, values)
				var result := _self_route(world, PLAYER)
				var part := _self_part(_self_view(result), spell_id, part_id)
				var ok: bool = (
					int(part.get("value", -1)) == threshold + offset
					and int(part.get("next_threshold", -2)) == threshold
					and not bool(result.get("changed", true))
					and String(result.get("ignored", "")) == ""
				)
				_case(
					"threshold edge %s for %s %s" % [label, spell_id, part_id],
					ok,
					str(part) + " expected value " + str(threshold + offset) + " next " + str(threshold)
				)


func _test_burst_and_large_payload() -> void:
	world.now_override = 8000.0
	var state: Dictionary = world.rules.magic.ensure_state(_character(world, PLAYER))
	state["cast_ready_at"] = 0.0
	state["cast_fails"] = {"day": -1, "count": 0}
	_write_parts(world, PLAYER, "bend_lock", {"theory": 11, "form": 22, "word": 33, "feel": 44})
	var raw_before := _raw_magic(world, PLAYER)
	var refusal_line: String = world.rules.magic._line("self_only")
	var self_only := 0
	var rate_lines := 0
	var burst_ok := true
	for _i in WorldScript.COMMAND_RATE_LIMIT * 2:
		var result: Dictionary = _act_server(world, PLAYER, "magic_self", {"self": true})
		var ignored := String(result.get("ignored", ""))
		if ignored == refusal_line:
			self_only += 1
		elif ignored == WorldScript.RATE_LIMIT_LINE:
			rate_lines += 1
		else:
			burst_ok = false
	var other_ok: Dictionary = _act_server(world, OBSERVER, "magic_self", {})
	var burst_ok_all: bool = (
		burst_ok
		and self_only == WorldScript.COMMAND_RATE_LIMIT
		and rate_lines == WorldScript.COMMAND_RATE_LIMIT
		and not world.closed_peers.has(player_peer)
		and not bool(other_ok.get("changed", true))
		and String(other_ok.get("ignored", "")) == ""
		and not _self_view(other_ok).is_empty()
		and _raw_magic(world, PLAYER) == raw_before
	)
	if burst_ok_all:
		refusal_count += 1
	_case(
		"a burst of calls in one tick is rate limited and leaves the server responsive",
		burst_ok_all,
		"self_only=" + str(self_only) + " rate=" + str(rate_lines) + " other=" + str(other_ok)
	)
	world.now_override = 8010.0
	var raw_large_before := _raw_magic(world, PLAYER)
	var large: Dictionary = _act_server(
		world, PLAYER, "magic_self", {"character": observer_id, "extra": "x".repeat(20000)}
	)
	var after_large: Dictionary = _self_route(world, PLAYER)
	var large_shown := JSON.stringify(_self_view(large))
	var large_ok: bool = (
		String(large.get("ignored", "")) == WorldScript.LONG_COMMAND_LINE
		and not bool(large.get("changed", true))
		and _raw_magic(world, PLAYER) == raw_large_before
		and String(after_large.get("ignored", "")) == ""
		and not _self_view(after_large).is_empty()
		and large_shown.find("97") < 0
		and large_shown.find(OBSERVER) < 0
	)
	if String(large.get("ignored", "")) == WorldScript.LONG_COMMAND_LINE:
		refusal_count += 1
	_case(
		"a very large payload is refused with the size line and does not slow or change the server",
		large_ok,
		str(large) + " after=" + str(after_large.get("ignored", ""))
	)


func _test_session_refusals() -> void:
	world.now_override = 12000.0
	_write_parts(world, PLAYER, "bend_lock", {"theory": 71, "form": 72, "word": 73, "feel": 74})
	var raw_before := _raw_magic(world, PLAYER)
	world._on_peer_connected(90)
	var no_session: Dictionary = world.request(
		90, {"action": "magic_self", "payload": {"character": player_id}, "seq": 1}
	)
	var no_ok: bool = (
		String(no_session.get("ignored", "")) == "unknown command"
		and not bool(no_session.get("changed", true))
		and (no_session.get("view", {}) as Dictionary).is_empty()
		and JSON.stringify(no_session).find("71") < 0
	)
	if no_ok:
		refusal_count += 1
	_case("no session is refused and returns no magic values", no_ok, str(no_session))
	world._on_peer_connected(91)
	world.sessions[91] = {
		"account": "ghost-account",
		"character": "character-that-does-not-exist",
		"session": "ghost-session",
		"last_seen": world.now_override,
	}
	world._peers[91] = "Ghost"
	var ghost: Dictionary = world.request(
		91, {"action": "magic_self", "payload": {"character": player_id}, "seq": 1}
	)
	var ghost_ok: bool = (
		String(ghost.get("ignored", "")) == "unknown command"
		and not bool(ghost.get("changed", true))
		and (ghost.get("view", {}) as Dictionary).is_empty()
		and JSON.stringify(ghost).find("71") < 0
	)
	if ghost_ok:
		refusal_count += 1
	_case("a session for a character that does not exist is refused and returns no magic values", ghost_ok, str(ghost))
	var cinder := _sign_in(world, 4, "cinder@example.com", "correct horse", "Cinder")
	if not bool(cinder.get("ok", false)):
		_case("expired session setup", false, str(cinder))
	else:
		world.now_override = 12000.0 + WorldScript.SESSION_IDLE_SECONDS + 100.0
		world.sessions[player_peer]["last_seen"] = world.now_override
		world.sessions[observer_peer]["last_seen"] = world.now_override
		world._peer_last_seen[4] = world.now_override
		world._expire_idle_sessions(world.now_override)
		var expired_request: Dictionary = world.request(
			4, {"action": "magic_self", "payload": {"character": player_id}, "seq": 1}
		)
		var expired_ok: bool = (
			not world.sessions.has(4)
			and world.sessions.has(player_peer)
			and world.sessions.has(observer_peer)
			and String(expired_request.get("ignored", "")) == "unknown command"
			and not bool(expired_request.get("changed", true))
			and (expired_request.get("view", {}) as Dictionary).is_empty()
			and JSON.stringify(expired_request).find("71") < 0
		)
		if expired_ok:
			refusal_count += 1
		_case("an expired session is refused and returns no magic values", expired_ok, str(expired_request))
	var raw_after := _raw_magic(world, PLAYER)
	_case("session refusals leave the stored magic state unchanged", raw_after == raw_before, raw_before + " -> " + raw_after)


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for folder: String in dir.get_directories():
		_remove(path.path_join(folder))
	for file: String in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
