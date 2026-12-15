extends SceneTree
# gdlint: disable=max-file-lines
## Headless check of the fight engine, the scene, the server and the save.
##
##   godot --headless --path game --script res://tests/fight_check.gd
##
## Prints "FIGHT OK" and exits 0, or lists the failures and exits 1.

const Fight := preload("res://fight/fight.gd")
const FightDraw := preload("res://fight/fight_draw.gd")
const Ink := preload("res://art/ink.gd")
const Palette := preload("res://world/palette.gd")
const MapLoader := preload("res://world/map.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const WorldScene := preload("res://server/world.tscn")
const ClientScene := preload("res://server/client.tscn")
const TownScene := preload("res://world/town.tscn")
const CHAPTER := "res://chapters/chapter_01.json"
const TOWN := "res://world/maps/town.txt"
const FIGHT_DIR := "res://fight"
const TMP := "user://fight_check_"

var failures: Array = []
var roles: Array = []
var rpg_skills: Dictionary = {}
var base := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	roles = Rules.load_roles()
	rpg_skills = Skills.load_skills()
	base = TMP + str(Time.get_ticks_usec())
	_test_the_scene_draws_only_from_the_palette()
	_test_the_bands_and_what_works_in_them()
	_test_turn_order_and_rounds()
	_test_the_roll_maths()
	_test_health_poise_and_stagger()
	_test_the_log_order()
	_test_items()
	_test_props_and_the_seed()
	_test_the_npc()
	_test_twenty_rounds_end_on_health()
	_test_the_server_owns_the_fight()
	_test_the_log_is_saved_and_an_old_save_loads()
	_test_two_modes_and_the_pvp_refusal()
	await _test_the_client_and_the_start_keys()
	_remove(base)
	if failures.is_empty():
		print("FIGHT OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("FIGHT FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _party(items := []) -> Dictionary:
	var party := Rules.new_party(["vanguard"], roles, {})
	for item: String in items:
		Rules.give_item(party, item)
	return party


func _fight(seed_in := 7, items := [], role := "vanguard") -> Fight:
	var party := _party(items)
	var f := Fight.new()
	f.start_npc(seed_in, "you", role, party, roles, rpg_skills)
	return f


## Puts the fight back to a clean left turn for one test case.
func _ready_left(f: Fight, distance_value := 0, reset_items := false) -> void:
	f.finished = false
	f.result = {}
	f.round = 1
	f.acted_this_round = 0
	f.distance = distance_value
	f.turn = "left"
	f.log = []
	f.last_lines = []
	for fid: String in ["left", "right"]:
		var who: Dictionary = f.fighters[fid]
		who["health"] = 8
		who["poise"] = 6
		who["stance"] = "normal"
		who["guard_defence"] = 0
		who["defence_bonus"] = 0
		who["next_attack_bonus"] = 0
		who["staggered"] = false
		if reset_items:
			who["used_items"] = []


func _line(f: Fight) -> String:
	if f.log.is_empty():
		return ""
	return String(f.log[f.log.size() - 1])


func _has_hex(line: String) -> bool:
	var i := 0
	while i + 7 <= line.length():
		if line[i] == "#":
			var ok := true
			for j in range(i + 1, i + 7):
				if not "0123456789abcdefABCDEF".contains(line[j]):
					ok = false
					break
			if ok:
				return true
		i += 1
	return false


# --- 1. the scene draws from the palette -------------------------------


func _test_the_scene_draws_only_from_the_palette() -> void:
	var palette = Palette.new()
	if not palette.load_file():
		_fail("the palette does not load: " + str(palette.errors))
		return
	# no colour is written in game/fight/*.gd and no art file lives there
	for file: String in DirAccess.get_files_at(FIGHT_DIR):
		var lower := file.to_lower()
		if lower.ends_with(".png") or lower.ends_with(".jpg") or lower.ends_with(".webp"):
			_fail("an art file is in game/fight: " + file)
		if not file.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string(FIGHT_DIR + "/" + file)
		if text.contains("Color(") or text.contains("Color8("):
			_fail(file + " writes a colour of its own")
		var lines := text.split("\n")
		for i in lines.size():
			var line := String(lines[i])
			if line.strip_edges().begins_with("#"):
				continue
			if _has_hex(line):
				_fail(file + " line " + str(i + 1) + " writes a hex colour")
	var draw := FightDraw.new()
	var states: Array = []
	var roles_seen := {}
	states.append(_fight(24).state_for("you"))
	states.append(_fight(9).state_for("you"))
	states.append(_fight(11).state_for("you"))
	for state: Dictionary in states:
		var image: Image = draw.render(state)
		if not draw.errors.is_empty():
			_fail("the scene did not render: " + str(draw.errors))
		if image == null or image.get_width() != 1280 or image.get_height() != 720:
			_fail("a fight picture is not 1280x720")
			continue
		if not draw.ink.missing.is_empty():
			_fail("the scene asked for colours the palette has not: " + str(draw.ink.missing))
		var used: Array = draw.ink.names()
		if used.size() < 45:
			_fail("the scene used only " + str(used.size()) + " palette names")
		for name: String in used:
			if not palette.has(name):
				_fail("the scene used " + name + ", which the palette has not")
			roles_seen[name] = true
	if not roles_seen.has("vanguard_mid") or not roles_seen.has("sentinel_mid"):
		_fail("the two fighters are not both drawn in their role colour")
	for name: String in [
		"sky_day_hi",
		"sky_dusk_hi",
		"car_body_mid",
		"bin_mid",
		"fence_mid",
		"lamp_glass_mid",
		"outline_dark",
		"outline_light",
		"curb_mid",
	]:
		if not roles_seen.has(name):
			_fail("the scene did not draw " + name)
	# the far ground band, the ground line and the near foreground band
	var start_state: Dictionary = states[0]
	var start_image: Image = draw.render(start_state)
	var far_pixel := start_image.get_pixel(640, FightDraw.FAR_TOP + 30)
	var line_pixel := start_image.get_pixel(640, FightDraw.GROUND_Y + 2)
	var near_pixel := start_image.get_pixel(640, 640)
	if far_pixel == near_pixel:
		_fail("the far ground band and the near foreground band are the same")
	if line_pixel == far_pixel or line_pixel == near_pixel:
		_fail("the ground line does not read as its own line")
	if not (FightDraw.FAR_TOP < FightDraw.GROUND_Y and FightDraw.GROUND_Y < FightDraw.NEAR_TOP):
		_fail("the band heights are out of order")
	# both fighters are placed by the band: farther is smaller and further apart
	var close: Dictionary = FightDraw.placement(0)
	var far: Dictionary = FightDraw.placement(6)
	if int(close["height"]) <= int(far["height"]):
		_fail("a closer fighter is not drawn larger")
	if int(close["left_x"]) <= int(far["left_x"]) or int(close["right_x"]) >= int(far["right_x"]):
		_fail("the fighters are not drawn further apart when far")
	for d in 7:
		var p: Dictionary = FightDraw.placement(d)
		if int(p["left_x"]) >= int(p["right_x"]):
			_fail("the fighters cross at distance " + str(d))
	# a colour the palette lacks is reported, not guessed
	var ink = Ink.new()
	ink.load_palette()
	ink.color("definitely_not_a_colour")
	if not ink.missing.has("definitely_not_a_colour"):
		_fail("a colour the palette lacks was not reported")
	var bad_state: Dictionary = start_state.duplicate(true)
	bad_state["fighters"]["right"]["colour"] = "nosuchcolour"
	draw.render(bad_state)
	if not draw.ink.missing.has("nosuchcolour_mid"):
		_fail("a missing fighter colour did not fail")


# --- 2. distance, bands and what works ----------------------------------


func _test_the_bands_and_what_works_in_them() -> void:
	var edges := {0: "close", 1: "near", 2: "near", 3: "mid", 4: "mid", 5: "far", 6: "far"}
	for d: int in edges:
		if Fight.band_of(d) != String(edges[d]):
			_fail("distance " + str(d) + " is " + Fight.band_of(d) + ", not " + String(edges[d]))
	var f := _fight(7)
	for d in 7:
		f.distance = d
		f.fighters["right"]["stance"] = "normal"
		f.fighters["right"]["guard_defence"] = 0
		f.fighters["right"]["defence_bonus"] = 0
		var want := int(Fight.BAND_DEFENCE[Fight.band_of(d)])
		if f.defence_of("right") != want:
			_fail(
				(
					"band defence at "
					+ str(d)
					+ " is "
					+ str(f.defence_of("right"))
					+ ", not "
					+ str(want)
				)
			)
	# strike needs close or near
	_ready_left(f, 3)
	if bool(f.action_check("left", "strike").get("ok", true)):
		_fail("strike works at mid")
	_ready_left(f, 5)
	if bool(f.action_check("left", "strike").get("ok", true)):
		_fail("strike works at far")
	if String(f.action_check("left", "strike").get("reason", "")) != "needs close or near":
		_fail("strike at far does not say it needs close or near")
	_ready_left(f, 0)
	if not bool(f.action_check("left", "strike").get("ok", false)):
		_fail("strike does not work at close")
	_ready_left(f, 1)
	if not bool(f.action_check("left", "strike").get("ok", false)):
		_fail("strike does not work at near")
	# a skill says its own band
	_ready_left(f, 0)
	if bool(f.action_check("left", "skill:shoot").get("ok", true)):
		_fail("shoot works at close")
	if String(f.action_check("left", "skill:shoot").get("reason", "")) != "needs near, mid or far":
		_fail("shoot at close does not say its band")
	_ready_left(f, 5)
	if not bool(f.action_check("left", "skill:shoot").get("ok", false)):
		_fail("shoot does not work at far")
	# close and back off move one band
	_ready_left(f, 4)
	f.act("left", "close")
	if f.distance != 2:
		_fail("close from mid did not reach near: " + str(f.distance))
	_ready_left(f, 6)
	f.act("left", "close")
	if f.distance != 4:
		_fail("close from far 6 did not reach mid 4: " + str(f.distance))
	_ready_left(f, 0)
	if String(f.action_check("left", "close").get("reason", "")) != "already close":
		_fail("close at close does not say already close")
	_ready_left(f, 0)
	f.act("left", "back_off")
	if f.distance != 2:
		_fail("back off from close did not reach near: " + str(f.distance))
	_ready_left(f, 5)
	if String(f.action_check("left", "back_off").get("reason", "")) != "already far":
		_fail("back off at far does not say already far")
	_ready_left(f, 4)
	f.act("left", "back_off")
	if f.distance != 6:
		_fail("back off from mid did not reach far: " + str(f.distance))
	# the buttons grey out with the reason in one line
	_ready_left(f, 6)
	var buttons: Array = f.state_for("you").get("buttons", [])
	var strike_button := {}
	for button: Dictionary in buttons:
		if String(button.get("id", "")) == "strike":
			strike_button = button
	if strike_button.is_empty():
		_fail("the strike button is missing")
	elif not bool(strike_button.get("disabled", false)):
		_fail("strike at far is not greyed out")
	elif String(strike_button.get("reason", "")) != "needs close or near":
		_fail("the greyed strike button has no reason: " + str(strike_button))
	for button: Dictionary in buttons:
		if String(button.get("payload", {}).get("id", "")) != String(button.get("id", "")):
			_fail("a fight button does not carry its own id")
			break


# --- 3. turns and rounds -------------------------------------------------


func _test_turn_order_and_rounds() -> void:
	var f := _fight(7)
	f.fighters["left"]["notice"] = 2
	f.fighters["left"]["init_bonus"] = 1
	f.fighters["right"]["notice"] = 3
	f.fighters["right"]["init_bonus"] = 0
	f.dice = [5, 2]
	f._roll_initiative()
	if int(f.initiative["left"]) != 2 + 1 + 5 or int(f.initiative["right"]) != 3 + 0 + 2:
		_fail("initiative is not notice + 1d6 + bonus: " + str(f.initiative))
	if f.turn != "left":
		_fail("the higher initiative did not go first")
	# a tie is re-rolled
	f.fighters["left"]["notice"] = 2
	f.fighters["left"]["init_bonus"] = 0
	f.fighters["right"]["notice"] = 2
	f.fighters["right"]["init_bonus"] = 0
	f.dice = [4, 4, 1, 2]
	f._roll_initiative()
	if int(f.initiative["left"]) != 3 or int(f.initiative["right"]) != 4:
		_fail("a tie was not re-rolled: " + str(f.initiative))
	if f.turn != "right":
		_fail("the re-rolled tie did not go to the winner")
	# one action each is one round
	f = _fight(7)
	f.fighters["left"]["notice"] = 2
	f.fighters["right"]["notice"] = 3
	f.dice = [6, 1, 2, 3]
	f.finished = false
	f.round = 1
	f.acted_this_round = 0
	f.turn = "left"
	f.act("left", "brace")
	if f.round != 1:
		_fail("a round ended after one action: " + str(f.round))
	if f.turn != "right":
		_fail("the other fighter did not get the next turn")
	f.act("right", "brace")
	if f.round != 2:
		_fail("one action each did not make one round: " + str(f.round))


# --- 5. the roll maths ---------------------------------------------------


func _strike(f: Fight, die: int, might := 4, distance_value := 0) -> Dictionary:
	_ready_left(f, distance_value)
	f.fighters["left"]["stats"]["might"] = might
	f.fighters["left"]["skills"]["fight hand to hand"] = 1
	f.dice = [die]
	return f.act("left", "strike")


func _test_the_roll_maths() -> void:
	var f := _fight(7)
	# margin 0 and 1 are normal hits: 1 damage, poise 1 + margin
	_strike(f, 5, 4, 0)
	if f.fighters["right"]["health"] != 7 or f.fighters["right"]["poise"] != 5:
		_fail(
			(
				"a margin 0 hit is not 1 damage and 1 poise: "
				+ str(f.fighters["right"]["health"])
				+ ", "
				+ str(f.fighters["right"]["poise"])
			)
		)
	if not _line(f).contains("against 9") or not _line(f).contains("= 9"):
		_fail("the roll line does not show the total against the target: " + _line(f))
	if not _line(f).contains("Hit for 1 damage"):
		_fail("a normal hit is not written as a normal hit: " + _line(f))
	_strike(f, 6, 4, 0)
	if f.fighters["right"]["health"] != 7 or f.fighters["right"]["poise"] != 4:
		_fail(
			(
				"a margin 1 hit is not 1 damage and 2 poise: "
				+ str(f.fighters["right"]["health"])
				+ ", "
				+ str(f.fighters["right"]["poise"])
			)
		)
	# margin 2 or more is a strong hit: one extra damage and 2 extra poise
	_strike(f, 5, 6, 0)
	if f.fighters["right"]["health"] != 6:
		_fail("a strong hit did not do 2 damage: " + str(f.fighters["right"]["health"]))
	if f.fighters["right"]["poise"] != 1:
		_fail("a strong hit did not cost poise 1 + 2 + 2: " + str(f.fighters["right"]["poise"]))
	if not _line(f).contains("Strong hit for 2 damage"):
		_fail("a strong hit is not written as a strong hit: " + _line(f))
	# a natural 1 always misses, even with a total above the target
	_strike(f, 1, 10, 0)
	if f.fighters["right"]["health"] != 8:
		_fail("a natural 1 hit")
	if not _line(f).contains("Miss (natural 1)"):
		_fail("a natural 1 is not written as a natural 1: " + _line(f))
	# a natural 6 always hits, even with a total below the target
	_strike(f, 6, 0, 0)
	if f.fighters["right"]["health"] != 7:
		_fail("a natural 6 missed")
	if not _line(f).contains("Natural 6"):
		_fail("a natural 6 is not written as a natural 6: " + _line(f))
	# margin -3 or worse: the attacker is open and the defender gets +2
	_strike(f, 2, 1, 0)
	if f.fighters["left"]["stance"] != "open":
		_fail("a margin of -3 or worse did not open the attacker")
	if int(f.fighters["right"]["next_attack_bonus"]) != 2:
		_fail("the defender did not get +2 on the next attack")
	if not _line(f).contains("The attacker is open"):
		_fail("the open result is not in the log: " + _line(f))
	# the defender's next attack uses +2 and the open stance gives -2 defence
	f.fighters["right"]["stats"]["might"] = 3
	f.fighters["right"]["skills"]["fight hand to hand"] = 2
	f.dice = [4]
	f.act("right", "strike")
	if not _line(f).contains("+ bonus 2"):
		_fail("the +2 next attack did not land on the roll: " + _line(f))
	if not _line(f).contains("against 7"):
		_fail("the open stance did not lower the defence by 2: " + _line(f))
	if int(f.fighters["right"]["next_attack_bonus"]) != 0:
		_fail("the next attack bonus was not used up")
	# the skill level adds level - 1
	_ready_left(f, 0)
	f.fighters["left"]["stats"]["might"] = 3
	f.fighters["left"]["skills"]["fight hand to hand"] = 3
	f.dice = [4]
	f.act("left", "strike")
	if not _line(f).contains("skill 2") or not _line(f).contains("= 9"):
		_fail("the skill level did not add level - 1: " + _line(f))
	# band defence goes into the target: near 1, far 3 with shoot
	_strike(f, 5, 3, 2)
	if not _line(f).contains("against 10"):
		_fail("near band defence is not 1: " + _line(f))
	_ready_left(f, 6)
	f.fighters["left"]["stats"]["wits"] = 2
	f.fighters["left"]["skills"]["shoot"] = 1
	f.dice = [5]
	f.act("left", "skill:shoot")
	if not _line(f).contains("against 12"):
		_fail("far band defence is not 3: " + _line(f))
	# brace gives +2 defence, and the stance ends on the next action
	_ready_left(f, 0)
	f.act("left", "brace")
	if f.fighters["left"]["stance"] != "brace":
		_fail("brace did not set the brace stance")
	f.fighters["right"]["stats"]["might"] = 3
	f.fighters["right"]["skills"]["fight hand to hand"] = 1
	f.dice = [4]
	f.act("right", "strike")
	if not _line(f).contains("against 11"):
		_fail("brace did not add 2 to defence: " + _line(f))
	# talk: a success opens the defender
	_ready_left(f, 0)
	f.dice = [6]
	f.act("left", "talk")
	if f.fighters["right"]["stance"] != "open":
		_fail("a successful talk did not open the defender")
	if not _line(f).contains("Success"):
		_fail("a successful talk is not written as a success: " + _line(f))
	# first aid mends on a natural 6
	_ready_left(f, 0)
	f.fighters["left"]["health"] = 5
	f.dice = [6]
	f.act("left", "skill:first aid")
	if f.fighters["left"]["health"] != 6:
		_fail("first aid did not mend 1 health")
	if not _line(f).contains("Mends 1 health"):
		_fail("first aid is not in the log: " + _line(f))


# --- 6. health, poise, stagger, the end ----------------------------------


func _test_health_poise_and_stagger() -> void:
	var f := _fight(7)
	if (
		int(f.fighters["left"]["health"]) != Rules.start_health()
		or int(f.fighters["left"]["health"]) != 8
	):
		_fail("health does not start at 8")
	if (
		int(f.fighters["left"]["health_max"]) != Rules.HEALTH_MAX
		or int(f.fighters["left"]["health_max"]) != 10
	):
		_fail("health does not top out at 10")
	if int(f.fighters["left"]["poise"]) != 6:
		_fail("poise does not start at 6")
	# a hit that takes poise to 0 staggers: next action lost, poise back to 3
	_ready_left(f, 0)
	f.fighters["right"]["poise"] = 1
	f.fighters["left"]["stats"]["might"] = 4
	f.fighters["left"]["skills"]["fight hand to hand"] = 1
	f.dice = [5, 4, 2]
	f.act("left", "strike")
	if int(f.fighters["right"]["poise"]) != 3:
		_fail("staggered poise did not refill to 3: " + str(f.fighters["right"]["poise"]))
	var lost := false
	for line: String in f.log:
		if line.contains("staggered") and line.contains("next action is lost"):
			lost = true
	if not lost:
		_fail("the lost action of a staggered fighter is not in the log: " + str(f.log))
	if f.round != 2:
		_fail("the skipped action did not finish the round: " + str(f.round))
	if f.turn != "left":
		_fail("the staggered fighter did not lose the turn")
	# health at 0 ends the fight
	_ready_left(f, 0)
	f.fighters["right"]["health"] = 1
	f.fighters["left"]["stats"]["might"] = 4
	f.fighters["left"]["skills"]["fight hand to hand"] = 1
	f.dice = [5]
	f.act("left", "strike")
	if not f.finished or String(f.result.get("reason", "")) != "health":
		_fail("health at 0 did not end the fight")
	if String(f.result.get("winner", "")) != "left":
		_fail("the wrong winner at 0 health: " + str(f.result))
	if int(f.result.get("health", {}).get("right", -1)) != 0:
		_fail("the result does not show 0 health")
	# the chapter's health is untouched by a fight
	var party := _party()
	var before := Rules.health_of(party, "vanguard")
	var g := Fight.new()
	g.start_npc(7, "you", "vanguard", party, roles, rpg_skills)
	_ready_left(g, 0)
	g.fighters["right"]["health"] = 1
	g.dice = [6]
	g.act("left", "strike")
	if Rules.health_of(party, "vanguard") != before:
		_fail("a fight changed the chapter health")
	# the log line carries who, what, the roll and the result
	if not _line(f).contains("vanguard: strike.") or not _line(f).contains("Roll:"):
		_fail("the action log line is not who, what, the roll and the result: " + _line(f))


# --- 9. the log order ----------------------------------------------------


func _test_the_log_order() -> void:
	var f := _fight(7)
	_ready_left(f, 4)
	f.act("left", "close")
	f.turn = "left"
	f.dice = [5]
	f.act("left", "strike")
	f.turn = "left"
	f.act("left", "brace")
	if f.log.size() != 3:
		_fail("three actions did not write three lines: " + str(f.log))
		return
	if not String(f.log[0]).contains(": close.") or not String(f.log[0]).contains("No roll."):
		_fail("the close line is not first or has no roll line: " + String(f.log[0]))
	if not String(f.log[1]).contains(": strike.") or not String(f.log[1]).contains("Roll:"):
		_fail("the strike line is not second or has no roll: " + String(f.log[1]))
	if not String(f.log[2]).contains(": brace.") or not String(f.log[2]).contains("No roll."):
		_fail("the brace line is not third: " + String(f.log[2]))


# --- 7. items ------------------------------------------------------------


func _test_items() -> void:
	var fight_items: Dictionary = {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/items.json"))
	if typeof(data) == TYPE_DICTIONARY:
		fight_items = data.get("items", {})
	var rpg_items: Dictionary = Rules.load_items()
	for item_id: String in rpg_items:
		if not fight_items.has(item_id):
			_fail("game/fight/items.json has no fight effect for " + item_id)
	for item_id: String in fight_items:
		if not rpg_items.has(item_id):
			_fail("game/fight/items.json names a new item: " + item_id)
	# a thrown item works at any band, including far where a strike cannot
	var f := _fight(7, ["item-might"])
	_ready_left(f, 6)
	f.fighters["left"]["stats"]["might"] = 5
	f.dice = [5]
	var answer: Dictionary = f.act("left", "item:item-might")
	if not bool(answer.get("ok", false)):
		_fail("a thrown item did not work at far: " + str(answer))
	if not _line(f).contains("throw item-might") or not _line(f).contains("+ bonus 2"):
		_fail("the item's own bonus did not land on the roll: " + _line(f))
	# the same item a second time is refused
	f.turn = "left"
	if bool(f.action_check("left", "item:item-might").get("ok", true)):
		_fail("an item can be used twice in one fight")
	var again: Dictionary = f.act("left", "item:item-might")
	if bool(again.get("ok", true)) or String(again.get("line", "")) != "already used this fight":
		_fail("the second use of an item was not refused: " + str(again))
	var buttons: Array = f.state_for("you").get("buttons", [])
	var found := false
	for button: Dictionary in buttons:
		if String(button.get("id", "")) == "item:item-might":
			found = true
			if (
				not bool(button.get("disabled", false))
				or String(button.get("reason", "")) != "already used this fight"
			):
				_fail("a used item button is not greyed with its reason: " + str(button))
	if not found:
		_fail("a used item has no button")
	# item-rest does its own line (health +2) and its fight effect (poise +2)
	var g := _fight(7, ["item-rest"])
	_ready_left(g, 0)
	g.fighters["left"]["health"] = 3
	g.fighters["left"]["poise"] = 1
	var used: Dictionary = g.act("left", "item:item-rest")
	if not bool(used.get("ok", false)):
		_fail("item-rest could not be used: " + str(used))
	if int(g.fighters["left"]["health"]) != 5 or int(g.fighters["left"]["poise"]) != 3:
		_fail(
			(
				"item-rest did not heal 2 and add poise 2: "
				+ str(g.fighters["left"]["health"])
				+ ", "
				+ str(g.fighters["left"]["poise"])
			)
		)
	# item-wits keeps its own wits +1 bonus
	var h := _fight(7, ["item-wits"])
	_ready_left(h, 6)
	h.dice = [6]
	h.act("left", "item:item-wits")
	if not _line(h).contains("+ bonus 1") or not _line(h).contains("wits"):
		_fail("item-wits did not keep its wits bonus: " + _line(h))
	# using an item in a fight does not take it from the chapter party
	var party := _party(["item-might"])
	var k := Fight.new()
	k.start_npc(7, "you", "vanguard", party, roles, rpg_skills)
	_ready_left(k, 6)
	k.dice = [6]
	k.act("left", "item:item-might")
	if not party.get("items", []).has("item-might"):
		_fail("a fight took an item from the chapter party")


# --- 8. props, setup and the seed ----------------------------------------


func _test_props_and_the_seed() -> void:
	var props: Array = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/props.json"))
	if typeof(data) == TYPE_DICTIONARY:
		props = data.get("props", [])
	if props.size() != 7:
		_fail("props.json holds " + str(props.size()) + " props, not 7")
	var keywords := {
		"car": "car",
		"bench": "bench",
		"bin": "bin",
		"lamp": "lamp post",
		"fence": "fence",
		"hedge": "hedge",
		"pond": "pond",
	}
	var f := _fight(7)
	for prop: Dictionary in props:
		var pid := String(prop.get("id", ""))
		if not keywords.has(pid):
			_fail("an unknown prop is in props.json: " + pid)
			continue
		var action_text := String(prop.get("action", "")).to_lower()
		if not action_text.contains(String(keywords[pid])):
			_fail("the prop action does not name the prop: " + action_text)
		f.setup["props"] = [pid]
		f.turn = "left"
		f.distance = 0
		f.finished = false
		var prop_buttons: Array = []
		for button: Dictionary in f.button_defs("left"):
			if String(button.get("id", "")).begins_with("prop:"):
				prop_buttons.append(button)
		if prop_buttons.size() != 1:
			_fail(pid + " does not give exactly one prop action: " + str(prop_buttons.size()))
		elif String(prop_buttons[0].get("id", "")) != "prop:" + pid:
			_fail(pid + " gives another prop's action: " + str(prop_buttons[0]))
		elif not String(prop_buttons[0].get("label", "")).to_lower().contains(
			String(keywords[pid])
		):
			_fail("the prop button label does not name the prop: " + str(prop_buttons[0]))
	# a prop not in the setup has no action and is refused
	f.setup["props"] = ["bench"]
	f.turn = "left"
	f.distance = 0
	f.finished = false
	for button: Dictionary in f.button_defs("left"):
		if String(button.get("id", "")) == "prop:car":
			_fail("a prop action not in the setup is still shown")
	var refused: Dictionary = f.act("left", "prop:car")
	if (
		bool(refused.get("ok", true))
		or String(refused.get("line", "")) != "that prop is not in this setup"
	):
		_fail("a prop action not in the setup was accepted: " + str(refused))
	# every prop stands in the town map
	var places: Dictionary = {}
	var place_data: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://fight/places.json")
	)
	if typeof(place_data) == TYPE_DICTIONARY:
		places = place_data.get("props", {})
	var map = MapLoader.new()
	map.load_file(TOWN)
	var want_tile := {
		"car": "car",
		"bench": "bench",
		"bin": "bin",
		"lamp": "lamp",
		"fence": "fence",
		"hedge": "grass",
		"pond": "water",
	}
	for pid: String in want_tile:
		if not places.has(pid):
			_fail("places.json has no town place for " + pid)
			continue
		var at: Array = places[pid].get("town_at", [])
		if at.size() != 2:
			_fail("the town place for " + pid + " has no two numbers")
			continue
		var tile: String = map.tile_at(int(at[0]), int(at[1]))
		if tile != String(want_tile[pid]):
			_fail(pid + " is not at a real " + String(want_tile[pid]) + " tile in town: " + tile)
	# the same seed makes the same setup and the same first rolls
	var one := _fight(4242)
	var two := _fight(4242)
	if one.setup != two.setup:
		_fail("the same seed made two different setups")
	if one.initiative != two.initiative or one.turn != two.turn:
		_fail("the same seed made two different first rolls")
	_ready_left(one, 0)
	_ready_left(two, 0)
	one.dice = [5]
	two.dice = [5]
	one.act("left", "strike")
	two.act("left", "strike")
	if one.log != two.log:
		_fail("the same seed and the same action made two logs")
	var three := _fight(777)
	var four := _fight(777)
	_ready_left(three, 0)
	_ready_left(four, 0)
	three.turn = "left"
	four.turn = "left"
	three.act("left", "strike")
	four.act("left", "strike")
	if three.log != four.log:
		_fail("the same seed did not make the same roll")
	# across seeds every time and every prop turns up, and two props differ
	var times := {}
	var seen_props := {}
	for seed_value in range(1, 400):
		var f2 := _fight(seed_value)
		times[String(f2.setup.get("time", ""))] = true
		var pair: Array = f2.setup.get("props", [])
		if pair.size() != 2 or pair[0] == pair[1]:
			_fail("seed " + str(seed_value) + " did not give two different props: " + str(pair))
		for pid: String in pair:
			seen_props[pid] = true
	if times.size() < 3:
		_fail("the seed never picks all three times of day: " + str(times.keys()))
	for pid: String in keywords:
		if not seen_props.has(pid):
			_fail("the seed never picks the prop " + pid)


# --- 10. the opponent ----------------------------------------------------


func _test_the_npc() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://fight/npc.json"))
	if typeof(data) != TYPE_DICTIONARY:
		_fail("npc.json did not parse")
		return
	var npc: Dictionary = data
	if not String(npc.get("name", "")).begins_with("PLACEHOLDER:"):
		_fail("the opponent name is not a placeholder: " + String(npc.get("name", "")))
	var palette = Palette.new()
	palette.load_file()
	if not palette.has(String(npc.get("colour", ""))):
		_fail("the opponent role colour is not in the palette: " + String(npc.get("colour", "")))
	if int(npc.get("health", 0)) != 8:
		_fail("the opponent health is not 8")
	if int(npc.get("poise", 0)) != 6:
		_fail("the opponent poise is not 6")
	if (npc.get("skills", []) as Array).size() != 1:
		_fail("the opponent does not have exactly one skill")
	if not Rules.load_items().has(String(npc.get("item", ""))):
		_fail("the opponent item is not one of the game's items: " + String(npc.get("item", "")))
	var f := _fight(7)
	f.turn = "right"
	f.finished = false
	f.setup["props"] = []
	f.fighters["right"]["health"] = 8
	f.fighters["right"]["used_items"] = []
	f.distance = 6
	if f.brain_choice() != "close":
		_fail("the opponent does not close when far: " + f.brain_choice())
	f.distance = 0
	if f.brain_choice() != "strike":
		_fail("the opponent does not strike when close: " + f.brain_choice())
	f.distance = 2
	if f.brain_choice() != "strike":
		_fail("the opponent does not strike when near: " + f.brain_choice())
	f.distance = 0
	f.fighters["right"]["health"] = 5
	if f.brain_choice() != "item:item-might":
		_fail("the opponent does not use its item at health 5: " + f.brain_choice())
	f.fighters["right"]["used_items"] = ["item-might"]
	f.setup["props"] = ["bench"]
	if f.brain_choice() != "prop:bench":
		_fail("the opponent does not use a prop action when hurt: " + f.brain_choice())
	f.fighters["right"]["health"] = 8
	if f.brain_choice() != "strike":
		_fail("the opponent uses a prop action when it is not hurt: " + f.brain_choice())
	f.fighters["right"]["health"] = 3
	f.setup["props"] = []
	if f.brain_choice() != "back_off":
		_fail("the opponent does not back off at health 3: " + f.brain_choice())
	f.fighters["right"]["health"] = 8
	f.turn = "right"
	f.distance = 6
	f.log = []
	f.dice = [4]
	var lines: Array = f.run_brain_turns()
	if lines.is_empty() or not String(f.log[f.log.size() - 1]).contains(": close."):
		_fail("the opponent's brain did not act: " + str(f.log))


# --- 3/6. twenty rounds --------------------------------------------------


func _test_twenty_rounds_end_on_health() -> void:
	var f := _fight(7)
	_ready_left(f, 0)
	f.fighters["left"]["health"] = 6
	f.fighters["right"]["health"] = 4
	f.turn = "left"
	f.acted_this_round = 0
	f.round = 1
	var steps := 0
	while not f.finished and steps < 100:
		f.act(f.turn, "brace")
		steps += 1
	if not f.finished:
		_fail("the fight did not end after 20 rounds: step " + str(steps))
		return
	if String(f.result.get("reason", "")) != "rounds":
		_fail("a 20-round fight did not end on rounds: " + str(f.result))
	if int(f.result.get("rounds", 0)) != 20:
		_fail("the 20-round fight names " + str(f.result.get("rounds", 0)) + " rounds")
	if String(f.result.get("winner", "")) != "left":
		_fail("the fighter with more health did not win on rounds: " + str(f.result))
	if steps != 40:
		_fail("twenty rounds was not forty actions: " + str(steps))


# --- 11. the server owns every number ------------------------------------


func _world(data_path := ""):
	var world = WorldScene.instantiate()
	world.listen = false
	world.chapter_path = CHAPTER
	if data_path.is_empty():
		world.store_data = false
	else:
		world.data_path = data_path
	root.add_child(world)
	if world.rules == null:
		_fail("the world did not start")
	return world


func _client(world, name: String):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.receive(name, message)
	world.links[name] = client.receive_view
	world.rules.join(name, 0)
	world.links[name].call(world.rules.view(name))
	return client


func _to_mark(world, name: String) -> void:
	world.rules.handle(name, "walk", {"to": {"x": 16, "y": 13}}, 0)
	var guard := 0
	while not (world.rules.players[name]["path"] as Array).is_empty() and guard < 50:
		world.rules.step()
		guard += 1


func _fight_snapshot(fight) -> String:
	return (
		JSON
		. stringify(
			{
				"distance": fight.distance,
				"round": fight.round,
				"turn": fight.turn,
				"log": fight.log,
				"fighters": fight.fighters,
			}
		)
	)


func _test_the_server_owns_the_fight() -> void:
	var world = _world()
	var client = _client(world, "A")
	var away: Dictionary = world.receive("A", {"action": "start_fight", "payload": {}, "seq": 1})
	if bool(away.get("changed", false)) or world.rules.view("A").get("fight", {}).size() != 0:
		_fail("a fight started away from the marked tile")
	# E still opens the chapter page
	_to_mark(world, "A")
	world.rules.handle("A", "press", {}, 2)
	if not bool(world.rules.view("A").get("page", false)):
		_fail("pressing E on the marked tile does not open the chapter")
	world.rules.handle("A", "close", {}, 3)
	world.links["A"].call(world.rules.view("A"))
	# F on the marked tile starts the fight and not the chapter page
	world.rules.fixed_fight_seed = 31415
	client.send("start_fight", {})
	if bool(world.rules.view("A").get("page", false)):
		_fail("F on the marked tile opened the chapter page")
	var fight_view: Dictionary = world.rules.view("A").get("fight", {})
	if fight_view.is_empty():
		_fail("F on the marked tile did not start a fight")
		world.queue_free()
		return
	if String(fight_view.get("mode", "")) != "npc":
		_fail("the fight did not start in npc mode")
	if int(fight_view.get("seed", 0)) != 31415:
		_fail("the server did not pick the fixed seed: " + str(fight_view.get("seed", 0)))
	var setup: Dictionary = fight_view.get("setup", {})
	if String(setup.get("time", "")).is_empty() or (setup.get("props", []) as Array).size() != 2:
		_fail("the fight has no time and two props: " + str(setup))
	if not (client.view.get("fight", {}) as Dictionary).size() > 0:
		_fail("the client did not get the fight state")
	# the server keeps health, poise, distance and the log
	var fid := String(world.rules.players["A"]["fight_id"])
	var fight = world.rules.fights[fid]
	if fight.fighters.size() != 2:
		_fail("the server fight does not keep both fighters")
	if fight.turn != "left":
		_fail("the opponent's turn was not played before the player's turn")
	# a client that claims a result, health, position or roll is refused
	var before := _fight_snapshot(fight)
	var seq := 100
	var claims := [
		{"action": "fight_action", "payload": {"id": "strike", "result": "hit"}, "seq": seq},
		{"action": "fight_action", "payload": {"id": "strike", "health": 99}, "seq": seq + 1},
		{"action": "fight_action", "payload": {"id": "strike", "poise": 99}, "seq": seq + 2},
		{"action": "fight_action", "payload": {"id": "strike", "position": 0}, "seq": seq + 3},
		{"action": "fight_action", "payload": {"id": "strike", "distance": 0}, "seq": seq + 4},
		{"action": "fight_action", "payload": {"id": "strike", "roll": 6}, "seq": seq + 5},
		{"action": "fight_action", "payload": {"id": "strike", "die": 6}, "seq": seq + 6},
		{"action": "fight_action", "payload": {"id": "strike", "damage": 99}, "seq": seq + 7},
		{"action": "fight_result", "payload": {"winner": "left"}, "seq": seq + 8},
		{"action": "fight_health", "payload": {"health": 10}, "seq": seq + 9},
		{"action": "fight_position", "payload": {"distance": 0}, "seq": seq + 10},
		{"action": "fight_roll", "payload": {"die": 6}, "seq": seq + 11},
		{"action": "roll", "payload": {"role": "vanguard", "die": 6}, "seq": seq + 12},
	]
	for claim: Dictionary in claims:
		var answer: Dictionary = world.receive("A", claim)
		if String(answer.get("ignored", "")) != Fight.SERVER_OWNS:
			_fail(
				(
					"a claimed number was not refused with one line: "
					+ String(claim.get("action", ""))
					+ " -> "
					+ String(answer.get("ignored", ""))
				)
			)
		if _fight_snapshot(fight) != before:
			_fail("a claimed number changed the fight: " + str(claim.get("payload", {})))
			break
	# a wrong target is refused, and a right one works
	var wrong: Dictionary = world.receive(
		"A", {"action": "fight_action", "payload": {"id": "brace", "target": "nobody"}, "seq": 300}
	)
	if String(wrong.get("ignored", "")) != "no such target":
		_fail("a wrong target was not refused: " + String(wrong.get("ignored", "")))
	# the client sends an action id, and the server sends the state and the new line
	var old_log := (fight.log as Array).size()
	client.send("fight_action", {"id": "brace"})
	var now_view: Dictionary = client.view.get("fight", {})
	if (now_view.get("log", []) as Array).size() <= old_log:
		_fail("the server did not send the new log line to the client")
	var new_lines: Array = now_view.get("last_log", [])
	if new_lines.is_empty() or not String(new_lines[new_lines.size() - 1]).contains("brace"):
		_fail("the new log line does not name the action: " + str(new_lines))
	if not now_view.has("last_log") or (now_view.get("last_log", []) as Array).is_empty():
		_fail("the state does not carry the new log line")
	if (now_view.get("last_log", []) as Array) != new_lines:
		_fail("the new log line in the state is not the action's line")
	# the answer is the same for the state the server holds
	var server_view: Dictionary = world.rules.view("A")
	if JSON.stringify(server_view.get("fight", {})) != JSON.stringify(now_view):
		_fail("the client view and the server view differ")
	# the fight cannot be closed before it is over
	var early: Dictionary = world.receive("A", {"action": "fight_close", "payload": {}, "seq": 400})
	if bool(early.get("changed", true)):
		_fail("an unfinished fight was closed")
	world.queue_free()


# --- 9/11/14. the log is saved; an old save loads ------------------------


func _account_client(world, peer: int):
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	client.link = func(message: Dictionary) -> void: world.request(peer, message)
	world.login_links[peer] = client.receive_login
	return client


func _sign_in(world, peer: int, email: String, password: String, name: String):
	var client = _account_client(world, peer)
	client.send("create_account", {"email": email, "password": password})
	client.send("create_character", {"name": name})
	var id := ""
	for entry: Dictionary in client.characters:
		if String(entry.get("name", "")) == name:
			id = String(entry.get("id", ""))
	if id.is_empty():
		_fail("the test character was not made")
		return client
	client.send("enter", {"character": id})
	return client


func _test_the_log_is_saved_and_an_old_save_loads() -> void:
	var world = _world(base + "/save")
	var client = _sign_in(world, 1, "a@example.com", "correct horse", "Rook")
	var id := String(world.rules.players.get("Rook", {}).get("character", ""))
	if id.is_empty():
		_fail("the test character did not enter")
	world.links["Rook"] = client.receive_view
	client.send("walk", {"to": {"x": 16, "y": 13}})
	var guard := 0
	while not (world.rules.players["Rook"]["path"] as Array).is_empty() and guard < 50:
		world.rules.step()
		guard += 1
	world.rules.fixed_fight_seed = 2718
	client.send("start_fight", {})
	guard = 0
	while guard < 160:
		var fv: Dictionary = client.view.get("fight", {})
		if fv.is_empty() or bool(fv.get("finished", false)):
			break
		var pick := ""
		for want: String in ["strike", "close", "brace"]:
			for button: Dictionary in fv.get("buttons", []):
				if String(button.get("id", "")) == want and not bool(button.get("disabled", false)):
					pick = want
					break
			if not pick.is_empty():
				break
		if pick.is_empty():
			break
		client.send("fight_action", {"id": pick})
		guard += 1
	var final_view: Dictionary = client.view.get("fight", {})
	if not bool(final_view.get("finished", false)):
		_fail("the fight did not finish when played to the end")
		world.queue_free()
		return
	var final_log: Array = final_view.get("log", [])
	if final_log.is_empty():
		_fail("the result screen has no log")
	var result: Dictionary = final_view.get("result", {})
	if String(result.get("reason", "")) == "":
		_fail("the result screen has no result: " + str(result))
	var earlier := ""
	for line: String in final_log:
		if not line.begins_with("vanguard: ") and not line.begins_with("PLACEHOLDER: Foe: "):
			_fail("a log line does not start with who: " + line)
			break
		if not line.contains(". ") or not (line.contains("Roll:") or line.contains("No roll.")):
			_fail("a log line has no roll or no result: " + line)
			break
	if String(final_log[0]) == earlier:
		_fail("the log order was lost")
	# the log and the result are on the result screen and in the save file
	var doc: Dictionary = world.store.read_json(world.store.character_path(id))
	if not doc.has("fight_log") or (doc.get("fight_log", []) as Array).size() != final_log.size():
		_fail("the fight log was not saved with the character")
	if not doc.has("last_fight") or String(doc.get("last_fight", {}).get("winner", "x")) == "x":
		_fail("the last fight result was not saved with the character")
	if client.view.get("fight", {}).is_empty():
		_fail("the result screen closed itself")
	# back to the town closes the result screen
	client.send("fight_close", {})
	if not (client.view.get("fight", {}) as Dictionary).is_empty():
		_fail("the result screen did not close back to the town")
	# an old save without the new fields still loads
	var store = world.store
	world.queue_free()
	await process_frame
	doc = store.read_json(store.character_path(id))
	doc.erase("fight_log")
	doc.erase("last_fight")
	store.write_json(store.character_path(id), doc)
	var again = _world(base + "/save")
	var back = _account_client(again, 2)
	back.send("login", {"email": "a@example.com", "password": "correct horse"})
	back.send("enter", {"character": id})
	again.links["Rook"] = back.receive_view
	if not bool(back.login_result.get("ok", false)):
		_fail("an old save did not load: " + String(back.login_result.get("line", "")))
		again.queue_free()
		return
	if not (again.rules.players["Rook"]["fight_log"] as Array).is_empty():
		_fail("an old save grew a fight log")
	if not (again.rules.players["Rook"]["last_fight"] as Dictionary).is_empty():
		_fail("an old save grew a last fight")
	again.queue_free()


# --- 13. two modes and the pvp refusal -----------------------------------


func _test_two_modes_and_the_pvp_refusal() -> void:
	var party_a := _party()
	var party_b := Rules.new_party(["weaver"], roles, {})
	var f := Fight.new()
	var ok: bool = f.start_pvp(
		42, "A", "vanguard", party_a, "B", "weaver", party_b, roles, rpg_skills
	)
	if not ok or f.mode != "pvp":
		_fail("the engine does not start a pvp fight")
		return
	if f.fighter_of("A") != "left" or f.fighter_of("B") != "right":
		_fail("the pvp fight does not hold both owners")
	f.turn = "right"
	f.finished = false
	f.distance = 0
	var b_view: Dictionary = f.state_for("B")
	if String(b_view.get("you", "")) != "right":
		_fail("the second player is not on the right")
	var a_view: Dictionary = f.state_for("A")
	for button: Dictionary in a_view.get("buttons", []):
		if (
			not bool(button.get("disabled", false))
			or String(button.get("reason", "")) != "not your turn"
		):
			_fail("out of turn buttons are not greyed with the reason: " + str(button))
			break
	var wrong: Dictionary = f.act("left", "brace")
	if bool(wrong.get("ok", true)) or String(wrong.get("line", "")) != "not your turn":
		_fail("the engine let the wrong side act out of turn")
	f.dice = [4]
	var answer: Dictionary = f.act("right", "strike")
	if not bool(answer.get("ok", false)):
		_fail("the second player could not act on their turn: " + str(answer))
	# the server refuses a pvp fight this job with one line
	var world = _world()
	var a = _client(world, "A")
	_client(world, "B")
	_to_mark(world, "A")
	world.rules.fixed_fight_seed = 42
	var refused: Dictionary = world.receive(
		"A", {"action": "start_fight", "payload": {"target": "B"}, "seq": 10}
	)
	if String(refused.get("ignored", "")) != "two players cannot fight yet":
		_fail("a pvp fight was not refused with the exact line: " + str(refused.get("ignored", "")))
	if not (world.rules.view("A").get("fight", {}) as Dictionary).is_empty():
		_fail("a refused pvp fight still started")
	var mode_refused: Dictionary = world.receive(
		"A", {"action": "start_fight", "payload": {"mode": "pvp"}, "seq": 11}
	)
	if String(mode_refused.get("ignored", "")) != "two players cannot fight yet":
		_fail("pvp mode was not refused: " + str(mode_refused.get("ignored", "")))
	a.queue_free()
	world.queue_free()


# --- 12. the client, F and E, and the solo town --------------------------


func _test_the_client_and_the_start_keys() -> void:
	# the F key sends start_fight, the E key still sends press
	var client = ClientScene.instantiate()
	client.address = ""
	root.add_child(client)
	var sent: Array = []
	client.link = func(message: Dictionary) -> void: sent.append(message)
	(
		client
		. receive_view(
			{
				"title": "",
				"text": "",
				"page": false,
				"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
				"journal": [],
				"buttons": [],
			}
		)
	)
	var f_key := InputEventKey.new()
	f_key.keycode = KEY_F
	f_key.pressed = true
	client._unhandled_input(f_key)
	if sent.is_empty() or String(sent[0].get("action", "")) != "start_fight":
		_fail("F in the town does not send start_fight")
	var e_key := InputEventKey.new()
	e_key.keycode = KEY_E
	e_key.pressed = true
	client._unhandled_input(e_key)
	if sent.size() < 2 or String(sent[1].get("action", "")) != "press":
		_fail("E in the town no longer sends press")
	# the fight scene shows the state, the log and greyed buttons with reasons
	var f := _fight(7)
	_ready_left(f, 6)
	var state: Dictionary = f.state_for("you")
	client.receive_view(
		{
			"party": {"roles": [], "stats": {}, "health": {}, "items": [], "characters": {}},
			"journal": [],
			"buttons": [],
			"fight": state
		}
	)
	if not client.fight_visible():
		_fail("the client does not show the fight scene for a fight state")
	var texts: Array = client._fight.button_texts()
	var greyed := false
	for text: String in texts:
		if text.begins_with("Strike - needs close or near"):
			greyed = true
	if not greyed:
		_fail("the client does not show the greyed strike with its reason: " + str(texts))
	client.queue_free()
	# the solo town: F starts a fight on the marked tile, E still opens the chapter
	var town = TownScene.instantiate()
	root.add_child(town)
	await process_frame
	town.you = town.map.mark
	if not town.start_fight():
		_fail("the solo town does not start a fight on the marked tile")
	if town.chapter_open():
		_fail("starting a fight opened the chapter")
	if not town.fight_open():
		_fail("the solo town does not show the fight")
	town.press()
	if town.chapter_open():
		_fail("E opened the chapter while a fight was open")
	town._on_fight_close()
	if town.fight_open():
		_fail("the solo fight did not close")
	town.press()
	if not town.chapter_open():
		_fail("E on the marked tile no longer opens the chapter after a fight")
	town.queue_free()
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
