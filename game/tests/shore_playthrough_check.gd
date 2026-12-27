# gdlint: disable=max-file-lines, max-returns, max-line-length
extends SceneTree
## Headless check of the shore as a real second area on the server side.
##
## One real WorldRules server runs on a temporary store. One scripted player
## walks from town to the shore through the real exit tiles, cannot walk onto
## the closed shore gate, walks the whole shore, uses the shore standing stone
## landmark once, gets refused while far away and while in a fight, rests on
## the shore rest tile with rest.json, returns to town through the exits,
## leaves for the wood and back, and keeps its shore place, health, journal and
## discovery across reconnect and a server restart.
##
##   godot --headless --path game --script res://tests/shore_playthrough_check.gd
##
## Prints "SHORE PLAYTHROUGH OK" and exits 0, or lists failures and exits 1.

const WorldRules := preload("res://server/world_rules.gd")
const WorldRest := preload("res://server/world_rest.gd")
const WorldInteractives := preload("res://server/world_interactives.gd")
const WorldDiscoveries := preload("res://server/world_discoveries.gd")
const Discoveries := preload("res://progress/discoveries.gd")
const Progress := preload("res://progress/skills.gd")
const RpgMethod := preload("res://rpg/method.gd")
const StoreScript := preload("res://server/store.gd")
const CHAPTER := "res://chapters/chapter_01.json"
const PLAYER := "ann"
const CHARACTER_ID := "char-0000000000000002"
const SHORE := "shore"
const TOWN := "town"
const WOOD := "wood"
const LANDMARK_ID := "PLACEHOLDER shore standing stone"
const LANDMARK_DISCOVERY := "shore standing stone"
const LANDMARK_NAME := "Shore Standing Stone"
const SHORE_REST := Vector2i(17, 10)
const SHORE_GATE_ID := "PLACEHOLDER shore gate"
const SHORE_TOWN_EXIT := Vector2i(12, 13)
const TOWN_SHORE_EXIT := Vector2i(38, 15)
const SHORE_WOOD_EXIT := Vector2i(25, 7)
const WOOD_SHORE_EXIT := Vector2i(0, 8)
const LANDMARK_SPOT := Vector2i(7, 6)
const LANDMARK_WALK := Vector2i(7, 7)
const SHORE_GATE_TILE := Vector2i(20, 12)
const SHORE_CREATURE_TILE := Vector2i(10, 5)
const SHORE_CREATURE_SPOT := Vector2i(10, 6)
const SHORE_FIGHT_LINE := "the fight is open"
const BLOCKED_LINE := "that tile is blocked"

var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var base := "user://shore_playthrough_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(base)
	var store = StoreScript.new(base)
	var rules = WorldRules.new()
	rules.store = store
	if not rules.start(CHAPTER):
		_fail("the world rules did not start: " + str(rules.errors))
		_cleanup(store, base)
		return
	rules.now_time = 1000.0
	rules.join(PLAYER, 1)
	rules.players[PLAYER]["character"] = CHARACTER_ID
	_check_places(rules)
	_check_start_in_town(rules)
	_check_locked_gate_refusal(rules)
	if not _walk_to(rules, TOWN_SHORE_EXIT, "town to shore"):
		_cleanup(store, base)
		return
	_check_shore_arrival(rules)
	_check_shore_walkable(rules)
	_check_landmark_discovery(rules, store)
	_check_in_fight_refusal(rules)
	_check_shore_rest(rules)
	_check_way_back(rules)
	_check_save_reconnect_and_restart(rules, store)
	_cleanup(store, base)
	if failures.is_empty():
		print("SHORE PLAYTHROUGH OK")
		quit(0)
		return
	for line: String in failures:
		printerr("SHORE PLAYTHROUGH FAIL: " + line)
	quit(1)


func _cleanup(store, base: String) -> void:
	if store != null:
		store._remove_tree(ProjectSettings.globalize_path(base))


func _fail(line: String) -> void:
	if not failures.has(line):
		failures.append(line)


func _place_of(rules, name: String) -> Vector2i:
	var p: Dictionary = rules.players.get(name, {})
	return Vector2i(int(p.get("x", -1)), int(p.get("y", -1)))


func _map_of(rules, name: String) -> String:
	return String(rules.players.get(name, {}).get("map", ""))


func _character(rules) -> Dictionary:
	var role := String(rules.players[PLAYER].get("role", ""))
	return RpgMethod.character(rules.party, role)


func _health(rules) -> int:
	return rules._health_of(PLAYER)


func _skill_score(rules) -> int:
	var role := String(rules.players[PLAYER].get("role", ""))
	var holder: Dictionary = rules.party.get("characters", {}).get(role, {})
	var state := Progress.skills_of(holder, Progress.load_config())
	var total := 0
	for sid: Variant in state:
		total += int(state[sid].get("level", 0)) * 1000 + int(state[sid].get("experience", 0))
	return total


func _grant_lines(store) -> Array:
	var path: String = store.root.path_join(StoreScript.GRANT_NAME)
	if not FileAccess.file_exists(path):
		return []
	var out: Array = []
	for line: String in FileAccess.get_file_as_string(path).split("\n", false):
		if not line.strip_edges().is_empty():
			out.append(line)
	return out


func _grant_new(store, before: int) -> Array:
	var all := _grant_lines(store)
	var out: Array = []
	var index := before
	while index < all.size():
		out.append(all[index])
		index += 1
	return out


func _journal_rows(rules) -> Array:
	return rules.view(PLAYER).get("journal", [])


func _discovery_rows(rules) -> Array:
	var facts: Variant = rules.handle(PLAYER, "discoveries", {}, 0).get("view", {}).get("discoveries", {})
	if typeof(facts) != TYPE_DICTIONARY:
		return []
	var rows: Variant = (facts as Dictionary).get("rows", [])
	if typeof(rows) != TYPE_ARRAY:
		return []
	return rows


func _discovery_row(rules, kind_id: String) -> Dictionary:
	for raw: Variant in _discovery_rows(rules):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		if String(row.get("kind", "")) == kind_id:
			return row
	return {}


func _landmark_entry(rules) -> Dictionary:
	for raw: Variant in rules.interactives.entries:
		var entry: Dictionary = raw
		if String(entry.get("id", "")) == LANDMARK_ID:
			return entry
	return {}


func _walk_to(rules, target: Vector2i, label: String) -> bool:
	var answer: Dictionary = rules.handle(
		PLAYER, "walk", {"to": {"x": target.x, "y": target.y}}, 0
	)
	var refused := String(answer.get("ignored", ""))
	if not refused.is_empty():
		_fail(label + ": walk refused: " + refused)
		return false
	var guard := 0
	while guard < 1000:
		var route: Variant = rules.players[PLAYER].get("path", [])
		if typeof(route) != TYPE_ARRAY or (route as Array).is_empty():
			break
		rules.step()
		guard += 1
	if guard >= 1000:
		_fail(label + ": walk did not finish")
		return false
	return true


func _walk_on_map(rules, map_id: String, target: Vector2i, label: String) -> bool:
	if not _walk_to(rules, target, label):
		return false
	if _map_of(rules, PLAYER) != map_id:
		_fail(label + ": walk ended on " + _map_of(rules, PLAYER) + " not " + map_id)
		return false
	if _place_of(rules, PLAYER) != target:
		_fail(label + ": walk ended at " + str(_place_of(rules, PLAYER)) + " not " + str(target))
		return false
	return true


func _check_places(rules) -> void:
	if WorldRest.rest_tile_for(TOWN) != WorldRest.REST_TILE or WorldRest.REST_TILE != Vector2i(14, 14):
		_fail("the town rest tile changed: " + str(WorldRest.REST_TILE))
	if WorldRest.rest_tile_for(SHORE) != SHORE_REST:
		_fail("the shore rest tile is wrong: " + str(WorldRest.rest_tile_for(SHORE)))
	if WorldRest.rest_tile_for(WOOD).x >= 0 or WorldRest.rest_tile_for("wild").x >= 0:
		_fail("a map without a rest spot returned a rest tile")
	var shore_map = rules.areas.map_of(SHORE)
	if shore_map == null or shore_map.rest != SHORE_REST:
		_fail("the shore map rest header does not match the shore rest tile")
	if not shore_map.walkable(SHORE_REST.x, SHORE_REST.y):
		_fail("the shore rest tile is not walkable")
	var conf: Dictionary = WorldRest.load_config()
	if conf.is_empty() or not WorldRest.is_plain_timer(conf):
		_fail("rest.json is missing or not a plain server timer")
	elif WorldRest.health_per_tick(conf) <= 0 or WorldRest.seconds_per_tick(conf) <= 0.0:
		_fail("rest.json has no positive tick gain or step")
	var landmark := _landmark_entry(rules)
	if landmark.is_empty():
		_fail("the shore standing stone landmark is not in interactives.json")
		return
	if String(landmark.get("kind", "")) != "landmark":
		_fail("the shore standing stone kind is not landmark")
	if String(landmark.get("map", "")) != SHORE:
		_fail("the shore standing stone is not on the shore map")
	if Vector2i(int(landmark.get("x", -1)), int(landmark.get("y", -1))) != LANDMARK_SPOT:
		_fail("the shore standing stone moved from its shore tile")
	var effect: Dictionary = landmark.get("effect", {})
	if String(effect.get("kind", "")) != "discover":
		_fail("the shore standing stone effect is not discover")
	if String(effect.get("discovery", "")) != LANDMARK_DISCOVERY:
		_fail("the shore standing stone discovery id is wrong: " + str(effect.get("discovery", "")))
	if not String(landmark.get("label", "")).begins_with("PLACEHOLDER:"):
		_fail("the shore standing stone label is not a PLACEHOLDER line")
	if not String(landmark.get("description", "")).begins_with("PLACEHOLDER:"):
		_fail("the shore standing stone description is not a PLACEHOLDER line")
	if not LANDMARK_ID.begins_with("PLACEHOLDER "):
		_fail("the shore standing stone id is not a placeholder id")


func _check_start_in_town(rules) -> void:
	if _map_of(rules, PLAYER) != TOWN:
		_fail("the new player did not start in town")
	var before_journal := _journal_rows(rules).size()
	var before_state := JSON.stringify(Discoveries.state_of(_character(rules)))
	var before_grants := _grant_lines(rules.store).size()
	var wrong: Dictionary = rules.handle(PLAYER, "use", {"id": LANDMARK_ID}, 1)
	if String(wrong.get("ignored", "")) != WorldInteractives.WRONG_MAP_LINE:
		_fail("using the shore landmark from town was not refused: " + str(wrong.get("ignored", "")))
	if _journal_rows(rules).size() != before_journal:
		_fail("a wrong-map landmark use wrote a journal row")
	if JSON.stringify(Discoveries.state_of(_character(rules))) != before_state:
		_fail("a wrong-map landmark use recorded a discovery")
	if _grant_lines(rules.store).size() != before_grants:
		_fail("a wrong-map landmark use wrote a grant line")


func _check_locked_gate_refusal(rules) -> void:
	# The shore gate starts closed; walking onto its locked tile is refused
	# plainly and the player stays put with no path left behind.
	var gate_entry: Dictionary = {}
	for raw: Variant in rules.interactives.entries:
		var entry: Dictionary = raw
		if String(entry.get("id", "")) == SHORE_GATE_ID:
			gate_entry = entry
			break
	if gate_entry.is_empty():
		_fail("the shore gate is missing from interactives.json")
		return
	if Vector2i(int(gate_entry.get("x", -1)), int(gate_entry.get("y", -1))) != SHORE_GATE_TILE:
		_fail("the shore gate moved from its shore tile")
	if bool(rules.interactives.is_open(SHORE_GATE_ID)):
		_fail("the shore gate did not start closed for the locked gate check")


func _check_shore_arrival(rules) -> void:
	if _map_of(rules, PLAYER) != SHORE:
		_fail("walking from town did not reach the shore: " + _map_of(rules, PLAYER))
		return
	if _place_of(rules, PLAYER) != SHORE_TOWN_EXIT:
		_fail("shore arrival is not the shore town exit: " + str(_place_of(rules, PLAYER)))
	var line := String(rules.view(PLAYER).get("line", ""))
	var want: String = WorldRules.EXIT_LINE_PREFIX + String(rules.areas.display_name(SHORE))
	if line != want:
		_fail("shore arrival line is wrong: " + line)
	# The arrival tile is the exit back to town, but the player stays there
	# until walking or using the exit, so arriving cannot trap or bounce.
	if _map_of(rules, PLAYER) != SHORE:
		_fail("standing on the shore arrival exit moved the player")
	# Far refusal: the standing stone is 13 tiles away from the arrival tile.
	var before_journal := _journal_rows(rules).size()
	var before_state := JSON.stringify(Discoveries.state_of(_character(rules)))
	var before_grants := _grant_lines(rules.store).size()
	var far: Dictionary = rules.handle(PLAYER, "use", {"id": LANDMARK_ID}, 2)
	if String(far.get("ignored", "")) != WorldInteractives.TOO_FAR_LINE:
		_fail("far landmark use was not refused: " + str(far.get("ignored", "")))
	if _journal_rows(rules).size() != before_journal:
		_fail("a far landmark use wrote a journal row")
	if JSON.stringify(Discoveries.state_of(_character(rules))) != before_state:
		_fail("a far landmark use recorded a discovery")
	if _grant_lines(rules.store).size() != before_grants:
		_fail("a far landmark use wrote a grant line")


func _check_shore_walkable(rules) -> void:
	var shore_map = rules.areas.map_of(SHORE)
	if shore_map == null:
		_fail("the shore map is missing")
		return
	var blocked: Dictionary = rules._blocked_tiles(SHORE, PLAYER)
	var start := SHORE_TOWN_EXIT
	var seen: Dictionary = {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_front()
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = here + step
			if seen.has(next):
				continue
			if next.x < 0 or next.y < 0 or next.x >= shore_map.width or next.y >= shore_map.height:
				continue
			if not shore_map.walkable(next.x, next.y):
				continue
			if blocked.has(next):
				continue
			seen[next] = true
			queue.append(next)
	var missed := 0
	for y in shore_map.height:
		for x in shore_map.width:
			var tile := Vector2i(x, y)
			if not shore_map.walkable(x, y) or blocked.has(tile):
				continue
			if not seen.has(tile):
				missed += 1
				_fail("shore tile has no way back to town: " + str(tile))
	if missed > 0:
		_fail("the shore has " + str(missed) + " tiles cut off from town")
	# The closed gate refuses a walk onto its tile with a plain line.
	var gate_walk: Dictionary = rules.handle(
		PLAYER, "walk", {"to": {"x": SHORE_GATE_TILE.x, "y": SHORE_GATE_TILE.y}}, 3
	)
	if String(gate_walk.get("ignored", "")) != BLOCKED_LINE:
		_fail("walking onto the locked gate was not refused: " + str(gate_walk.get("ignored", "")))
	if _place_of(rules, PLAYER) != SHORE_TOWN_EXIT:
		_fail("a refused gate walk moved the player")
	if not (rules.players[PLAYER].get("path", []) as Array).is_empty():
		_fail("a refused gate walk left a path behind")
	# Opening the gate from a reachable tile clears the block and lets the
	# player walk through it.
	if not _walk_on_map(rules, SHORE, Vector2i(18, 12), "to the shore gate"):
		return
	var opened: Dictionary = rules.handle(PLAYER, "use", {"id": SHORE_GATE_ID}, 4)
	if String(opened.get("ignored", "")) != "" or not bool(opened.get("changed", false)):
		_fail("opening the shore gate from reach was refused: " + str(opened.get("ignored", "")))
		return
	if not rules.interactives.is_open(SHORE_GATE_ID):
		_fail("using the shore gate did not open it")
		return
	if not _walk_on_map(rules, SHORE, SHORE_GATE_TILE, "through the open gate"):
		return


func _check_landmark_discovery(rules, store) -> void:
	if not _walk_on_map(rules, SHORE, LANDMARK_WALK, "to the standing stone"):
		return
	var near_has := false
	for raw: Variant in rules.view(PLAYER).get("interactives", []):
		var entry: Dictionary = raw
		if String(entry.get("id", "")) == LANDMARK_ID:
			near_has = String(entry.get("kind", "")) == "landmark"
	if not near_has:
		_fail("the near shore view did not list the standing stone as a landmark")
	var landmark := _landmark_entry(rules)
	var description := String(landmark.get("description", ""))
	var character := _character(rules)
	var before_state := JSON.stringify(Discoveries.state_of(character))
	var before_total := Discoveries.rewarded_total(character)
	var before_journal := _journal_rows(rules).size()
	var before_grants := _grant_lines(store).size()
	var before_score := _skill_score(rules)
	var first: Dictionary = rules.handle(PLAYER, "use", {"id": LANDMARK_ID}, 5)
	if String(first.get("ignored", "")) != "" or not bool(first.get("changed", false)):
		_fail("the first landmark use was refused: " + str(first.get("ignored", "")))
		return
	if String(first.get("view", {}).get("line", "")) != description:
		_fail("the landmark line is not its description: " + String(first.get("view", {}).get("line", "")))
	var state := Discoveries.state_of(character)
	var row: Dictionary = state.get(LANDMARK_DISCOVERY, {})
	if not bool(row.get("seen", false)) or bool(row.get("beaten", true)):
		_fail("the first landmark use did not record seen only: " + str(state))
	var want_reward := Discoveries.first_seen_reward(rules.discoveries_config)
	var cap := Discoveries.reward_cap(rules.discoveries_config)
	if cap > 0:
		want_reward = mini(want_reward, cap)
	if int(row.get("reward", 0)) != want_reward:
		_fail("the discovery reward is not the discoveries.json number: " + str(row))
	if Discoveries.rewarded_total(character) - before_total != want_reward:
		_fail("the discovery paid the wrong total reward: " + str(state))
	if _skill_score(rules) - before_score != want_reward:
		_fail("the discovery reward did not reach the reward skill: " + str(state))
	var journal: Array = _journal_rows(rules)
	if journal.size() != before_journal + 1:
		_fail("the first landmark use did not write exactly one journal row: " + str(journal))
		return
	var jrow: Dictionary = journal[journal.size() - 1]
	if (
		String(jrow.get("act", "")) != description
		or String(jrow.get("became", "")) != LANDMARK_NAME
		or String(jrow.get("kind", "")) != "discovery"
		or String(jrow.get("id", "")) != LANDMARK_DISCOVERY
	):
		_fail("the journal row is wrong: " + str(jrow))
	var new_lines := _grant_new(store, before_grants)
	if new_lines.size() != 1:
		_fail("the first landmark use did not write one grant line: " + str(new_lines))
	else:
		var grant_line := String(new_lines[0])
		if (
			grant_line.find("grant " + PLAYER + ":") < 0
			or grant_line.find("discovery " + LANDMARK_DISCOVERY + " seen") < 0
			or grant_line.find("reason: area discovery") < 0
		):
			_fail("the landmark grant line is wrong: " + grant_line)
	var found_row := _discovery_row(rules, LANDMARK_DISCOVERY)
	if found_row.is_empty():
		_fail("the discoveries view has no found row for the standing stone")
	else:
		var want_line := LANDMARK_NAME + ": " + WorldDiscoveries.AREA_WORD + "."
		if (
			String(found_row.get("line", "")) != want_line
			or String(found_row.get("name", "")) != LANDMARK_NAME
			or not bool(found_row.get("seen", false))
		):
			_fail("the discoveries found row is wrong: " + str(found_row))
	var facts: Dictionary = rules.handle(PLAYER, "discoveries", {}, 0).get("view", {}).get("discoveries", {})
	if String(facts.get("text", "")).find(LANDMARK_NAME + ": " + WorldDiscoveries.AREA_WORD + ".") < 0:
		_fail("the discoveries command text misses the found landmark line: " + String(facts.get("text", "")))
	if String(facts.get("text", "")).find(WorldDiscoveries.UNKNOWN_PREFIX) < 0:
		_fail("the discoveries text lost its unknown creature line: " + String(facts.get("text", "")))
	# A second look repeats the plain line and pays nothing.
	var state_after_first := JSON.stringify(Discoveries.state_of(character))
	var total_after_first := Discoveries.rewarded_total(character)
	var score_after_first := _skill_score(rules)
	var grants_after_first := _grant_lines(store).size()
	var second: Dictionary = rules.handle(PLAYER, "use", {"id": LANDMARK_ID}, 6)
	if String(second.get("ignored", "")) != "":
		_fail("the second landmark look was refused: " + str(second.get("ignored", "")))
	if bool(second.get("changed", true)):
		_fail("the second landmark look reported a change")
	if String(second.get("view", {}).get("line", "")) != description:
		_fail("the second landmark look did not repeat the description")
	if _journal_rows(rules).size() != before_journal + 1:
		_fail("the second landmark look wrote a journal row")
	if JSON.stringify(Discoveries.state_of(character)) != state_after_first:
		_fail("the second landmark look changed the discovery")
	if Discoveries.rewarded_total(character) != total_after_first:
		_fail("the second landmark look paid a reward again")
	if _skill_score(rules) != score_after_first:
		_fail("the second landmark look raised a skill again")
	if _grant_lines(store).size() != grants_after_first:
		_fail("the second landmark look wrote a grant line")


func _check_in_fight_refusal(rules) -> void:
	if not _walk_on_map(rules, SHORE, SHORE_CREATURE_SPOT, "to the shore creature"):
		return
	var started: Dictionary = rules.handle(PLAYER, "fight_creature", {}, 7)
	if String(started.get("ignored", "")) != "":
		_fail("the shore creature fight did not start: " + str(started.get("ignored", "")))
		return
	if String(rules.players[PLAYER].get("fight_id", "")) == "":
		_fail("the shore creature fight has no fight id")
		return
	var character := _character(rules)
	var before_journal := _journal_rows(rules).size()
	var before_state := JSON.stringify(Discoveries.state_of(character))
	var before_score := _skill_score(rules)
	var grants_before := _grant_lines(rules.store).size()
	var refused: Dictionary = rules.handle(PLAYER, "use", {"id": LANDMARK_ID}, 8)
	if String(refused.get("ignored", "")) != SHORE_FIGHT_LINE:
		_fail("using the landmark during a fight was not refused: " + str(refused.get("ignored", "")))
	if _journal_rows(rules).size() != before_journal:
		_fail("a refused in-fight landmark use wrote a journal row")
	if JSON.stringify(Discoveries.state_of(character)) != before_state:
		_fail("a refused in-fight landmark use changed the discovery")
	if _skill_score(rules) != before_score:
		_fail("a refused in-fight landmark use changed a skill")
	if _grant_lines(rules.store).size() != grants_before:
		_fail("a refused in-fight landmark use wrote a grant line")
	var closed: Dictionary = rules.handle(PLAYER, "fight_close", {}, 9)
	if String(closed.get("ignored", "")) != "":
		_fail("closing the shore fight was refused: " + str(closed.get("ignored", "")))
	if not (rules.view(PLAYER).get("fight", {}) as Dictionary).is_empty():
		_fail("the shore fight stayed open after fight_close")


func _check_shore_rest(rules) -> void:
	if _map_of(rules, PLAYER) != SHORE:
		_fail("the rest check is not on the shore")
		return
	var role := String(rules.players[PLAYER].get("role", ""))
	rules.party["health"][role] = 4
	var conf: Dictionary = WorldRest.load_config()
	var step := WorldRest.seconds_per_tick(conf)
	var gain := WorldRest.health_per_tick(conf)
	var full: int = rules._full_health(PLAYER)
	# Off the shore rest tile: plain refusal, no heal, no skill gain.
	var off_before := JSON.stringify(rules.party.get("characters", {}))
	var off: Dictionary = rules.handle(PLAYER, "rest", {}, 10)
	if String(off.get("ignored", "")) != WorldRest.NO_REST_LINE:
		_fail("resting off the shore rest tile was not refused: " + str(off.get("ignored", "")))
	if _health(rules) != 4 or bool(rules.view(PLAYER).get("resting", false)):
		_fail("a refused shore rest changed health or resting")
	if JSON.stringify(rules.party.get("characters", {})) != off_before:
		_fail("a refused shore rest changed the character")
	# Walk to the shore rest tile.
	if not _walk_on_map(rules, SHORE, SHORE_REST, "to the shore rest tile"):
		return
	var before_start := JSON.stringify(rules.party.get("characters", {}))
	var started: Dictionary = rules.handle(PLAYER, "rest", {}, 11)
	if String(started.get("ignored", "")) != "" or not bool(started.get("changed", false)):
		_fail("resting on the shore rest tile was refused: " + str(started.get("ignored", "")))
		return
	var rest_view: Dictionary = rules.view(PLAYER)
	if not bool(rest_view.get("resting", false)) or String(rest_view.get("line", "")) != WorldRest.START_LINE:
		_fail("shore rest did not start with the plain line: " + String(rest_view.get("line", "")))
	if _health(rules) != 4:
		_fail("shore rest healed on start")
	# Half a tick heals nothing; walking away interrupts rest with no gain.
	rules.advance_rest(step * 0.5)
	if _health(rules) != 4:
		_fail("shore rest healed before a full tick")
	var walk_away: Dictionary = rules.handle(
		PLAYER, "walk", {"to": {"x": SHORE_REST.x, "y": SHORE_REST.y + 1}}, 12
	)
	if String(walk_away.get("ignored", "")) != "":
		_fail("walking off the shore rest tile was refused: " + str(walk_away.get("ignored", "")))
	rules.step()
	if bool(rules.view(PLAYER).get("resting", false)) or _health(rules) != 4:
		_fail("walking off the shore rest tile did not interrupt rest")
	if not _walk_on_map(rules, SHORE, SHORE_REST, "back to the shore rest tile"):
		return
	var again: Dictionary = rules.handle(PLAYER, "rest", {}, 13)
	if String(again.get("ignored", "")) != "" or not bool(rules.view(PLAYER).get("resting", false)):
		_fail("the second shore rest start was refused: " + str(again.get("ignored", "")))
		return
	rules.advance_rest(step + 0.001)
	var after_one: int = _health(rules)
	if after_one != mini(full, 4 + gain):
		_fail("one shore rest tick healed the wrong amount: " + str(after_one))
	var guard := 0
	while bool(rules.players[PLAYER].get("resting", false)) and guard < 100:
		guard += 1
		rules.advance_rest(step + 0.001)
	if _health(rules) != full or bool(rules.view(PLAYER).get("resting", false)):
		_fail("shore rest did not reach full health and stop: " + str(_health(rules)) + " of " + str(full))
	var after_view: Dictionary = rules.view(PLAYER)
	if int(after_view.get("health", 0)) != full or int(after_view.get("health_max", 0)) != full:
		_fail("the shore rest view health is wrong")
	var after_you: Dictionary = after_view.get("you", {})
	if (
		String(after_view.get("map", "")) != SHORE
		or int(after_you.get("x", -1)) != SHORE_REST.x
		or int(after_you.get("y", -1)) != SHORE_REST.y
	):
		_fail("shore rest moved the player")
	if JSON.stringify(rules.party.get("characters", {})) != before_start:
		_fail("shore rest changed skills, experience or character progress")
	if _health(rules) != int(rules.party["health"][role]):
		_fail("shore rest did not use the saved character health field")


func _check_way_back(rules) -> void:
	# Clear route back to town: walk onto the shore town exit.
	rules.party["health"][String(rules.players[PLAYER].get("role", ""))] = 5
	if not _walk_to(rules, SHORE_TOWN_EXIT, "shore to town"):
		return
	if _map_of(rules, PLAYER) != TOWN:
		_fail("the shore town exit did not reach town: " + _map_of(rules, PLAYER))
		return
	if _place_of(rules, PLAYER) != TOWN_SHORE_EXIT:
		_fail("town arrival is not the town shore exit: " + str(_place_of(rules, PLAYER)))
	var town_line := String(rules.view(PLAYER).get("line", ""))
	if town_line != WorldRules.EXIT_LINE_PREFIX + String(rules.areas.display_name(TOWN)):
		_fail("town arrival line is wrong: " + town_line)
	# Back to the shore through the same exit.
	var re_enter: Dictionary = rules.handle(PLAYER, "use_exit", {}, 14)
	if String(re_enter.get("ignored", "")) != "":
		_fail("using the town shore exit failed: " + str(re_enter.get("ignored", "")))
		return
	if _map_of(rules, PLAYER) != SHORE or _place_of(rules, PLAYER) != SHORE_TOWN_EXIT:
		_fail("the town shore exit did not return to the shore: " + _map_of(rules, PLAYER) + " " + str(_place_of(rules, PLAYER)))
	# Shore to the wood and back again, then back to town.
	if not _walk_to(rules, SHORE_WOOD_EXIT, "shore to wood"):
		return
	if _map_of(rules, PLAYER) != WOOD:
		_fail("the shore wood exit did not reach the wood: " + _map_of(rules, PLAYER))
		return
	if _place_of(rules, PLAYER) != WOOD_SHORE_EXIT:
		_fail("wood arrival is not the wood shore exit: " + str(_place_of(rules, PLAYER)))
	var back: Dictionary = rules.handle(PLAYER, "use_exit", {}, 15)
	if String(back.get("ignored", "")) != "":
		_fail("using the wood shore exit failed: " + str(back.get("ignored", "")))
		return
	if _map_of(rules, PLAYER) != SHORE or _place_of(rules, PLAYER) != SHORE_WOOD_EXIT:
		_fail("the wood shore exit did not return to the shore: " + _map_of(rules, PLAYER) + " " + str(_place_of(rules, PLAYER)))
	if not _walk_to(rules, SHORE_TOWN_EXIT, "shore back to town"):
		return
	if _map_of(rules, PLAYER) != TOWN or _place_of(rules, PLAYER) != TOWN_SHORE_EXIT:
		_fail("the second shore to town move failed: " + _map_of(rules, PLAYER) + " " + str(_place_of(rules, PLAYER)))
		return
	var again: Dictionary = rules.handle(PLAYER, "use_exit", {}, 16)
	if String(again.get("ignored", "")) != "":
		_fail("re-entering the shore after the return test failed: " + str(again.get("ignored", "")))
		return
	if _map_of(rules, PLAYER) != SHORE:
		_fail("the return test did not come back to the shore")
		return
	# Walk off the arrival exit and make a plain shore save position.
	if not _walk_on_map(rules, SHORE, LANDMARK_WALK, "to the save spot"):
		return


func _check_save_reconnect_and_restart(rules, store) -> void:
	if _map_of(rules, PLAYER) != SHORE or _place_of(rules, PLAYER) != LANDMARK_WALK:
		_fail("the save check is not on the shore save spot")
		return
	var role := String(rules.players[PLAYER].get("role", ""))
	rules.party["health"][role] = 5
	rules.save_all()
	var doc: Dictionary = store.load_character(CHARACTER_ID)
	if doc.is_empty():
		_fail("the saved character is missing from the store")
		return
	if (
		String(doc.get("map", "")) != SHORE
		or int(doc.get("x", -1)) != LANDMARK_WALK.x
		or int(doc.get("y", -1)) != LANDMARK_WALK.y
	):
		_fail("the saved character did not keep the shore map and tile: " + str(doc.get("map", "")) + " " + str(doc.get("x", -1)) + "," + str(doc.get("y", -1)))
	var saved_party: Dictionary = doc.get("party", {})
	var saved_health: Dictionary = saved_party.get("health", {})
	if int(saved_health.get(role, -1)) != 5:
		_fail("the saved character did not keep its health: " + str(saved_health))
	# Reconnect on the same server keeps the shore place and state.
	rules.leave(PLAYER)
	var re_view: Dictionary = rules.resume(doc, 2)
	_check_resumed_view(re_view, "reconnect", role, 5)
	# Server restart with a fresh rules object restores the same shore state.
	var fresh = WorldRules.new()
	fresh.store = store
	if not fresh.start(CHAPTER):
		_fail("the restarted world did not start for the shore save check: " + str(fresh.errors))
		return
	var resumed: Dictionary = fresh.resume(doc, 3)
	_check_resumed_view(resumed, "restart", role, 5)
	# A second look after restart still repeats the line and pays nothing.
	var before_grants := _grant_lines(store).size()
	var again: Dictionary = fresh.handle(PLAYER, "use", {"id": LANDMARK_ID}, 17)
	var description := String(_landmark_entry(fresh).get("description", ""))
	if String(again.get("ignored", "")) != "" or bool(again.get("changed", true)):
		_fail("the landmark after restart did not repeat plainly: " + str(again.get("ignored", "")))
	if String(again.get("view", {}).get("line", "")) != description:
		_fail("the landmark after restart did not return its description")
	if _grant_lines(store).size() != before_grants:
		_fail("the landmark after restart wrote a grant line")


func _check_resumed_view(view: Dictionary, label: String, role: String, health: int) -> void:
	if view.is_empty():
		_fail(label + " returned no view")
		return
	if String(view.get("map", "")) != SHORE:
		_fail(label + " did not restore the shore map: " + String(view.get("map", "")))
	var you: Dictionary = view.get("you", {})
	if int(you.get("x", -1)) != LANDMARK_WALK.x or int(you.get("y", -1)) != LANDMARK_WALK.y:
		_fail(label + " did not restore the shore tile: " + str(you))
	if int(view.get("health", -1)) != health:
		_fail(label + " did not restore saved health: " + str(view.get("health", -1)))
	var found_row := {}
	for raw: Variant in view.get("discoveries", {}).get("rows", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		if String(row.get("kind", "")) == LANDMARK_DISCOVERY:
			found_row = row
	var want_line := LANDMARK_NAME + ": " + WorldDiscoveries.AREA_WORD + "."
	if found_row.is_empty() or String(found_row.get("line", "")) != want_line:
		_fail(label + " lost the found landmark discovery row: " + str(view.get("discoveries", {})))
	var journal: Array = view.get("journal", [])
	var has_journal := false
	for raw: Variant in journal:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		if (
			String(row.get("kind", "")) == "discovery"
			and String(row.get("id", "")) == LANDMARK_DISCOVERY
			and String(row.get("became", "")) == LANDMARK_NAME
		):
			has_journal = true
	if not has_journal:
		_fail(label + " lost the landmark journal row: " + str(journal))
	# The rewarded discovery is part of the restored party character.
	var characters: Dictionary = view.get("party", {}).get("characters", {})
	var holder: Variant = characters.get(role, {})
	if typeof(holder) != TYPE_DICTIONARY:
		_fail(label + " has no restored party character")
		return
	var state := Discoveries.state_of(holder)
	if not bool(state.get(LANDMARK_DISCOVERY, {}).get("seen", false)):
		_fail(label + " lost the recorded shore discovery: " + str(state))
