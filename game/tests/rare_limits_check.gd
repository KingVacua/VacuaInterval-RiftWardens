extends SceneTree
## Headless check of the rare and mystic item limits: a good file loads, the
## world starts, each bad file refuses start with its own plain line, and a
## carry over the cap is refused without loss.
##
##   godot --headless --path game --script res://tests/rare_limits_check.gd
##
## Prints "RARE LIMITS OK" and exits 0, or lists the failures and exits 1.

const RareLimits := preload("res://rpg/rare_limits.gd")
const Rules := preload("res://rpg/rules.gd")
const WorldRules := preload("res://server/world_rules.gd")

const CHAPTER := "res://chapters/chapter_01.json"
const RARE_ITEM := "item-wits"
const MYSTIC_ITEM := "item-rest"

var failures: Array = []
var temp_paths: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var config: Dictionary = RareLimits.load_config()
	var items: Dictionary = Rules.load_items()
	var fight_items: Dictionary = RareLimits.load_fight_items()
	if config.is_empty():
		_fail("game/rpg/rare_limits.json is missing or empty")
	elif items.is_empty() or fight_items.is_empty():
		_fail("the item data or fight item data is missing")
	else:
		_test_good_file(config, items, fight_items)
		_test_good_world_start()
		_test_start_refusals(config)
		_test_carry_cap_refusal()
	_cleanup()
	if failures.is_empty():
		print("RARE LIMITS OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("RARE LIMITS FAIL: " + failure)
	quit(1)


func _test_good_file(config: Dictionary, items: Dictionary, fight_items: Dictionary) -> void:
	var errors: Array = RareLimits.validate(config, items, fight_items)
	if not errors.is_empty():
		_fail("the good rare limits file was refused: " + str(errors))
	if RareLimits.entries(config).size() != 2:
		_fail("the rare limits file does not hold the two rare or mystic items")
	if RareLimits.rank_of(config, RARE_ITEM) != "rare":
		_fail("item-wits is not rank rare in rare_limits.json")
	if RareLimits.rank_of(config, MYSTIC_ITEM) != "mystic":
		_fail("item-rest is not rank mystic in rare_limits.json")
	for raw_id: Variant in [RARE_ITEM, MYSTIC_ITEM]:
		var item_id := String(raw_id)
		var fight_def: Dictionary = fight_items.get(item_id, {})
		var high: int = RareLimits.effect_high(fight_def)
		var cap: int = RareLimits.effect_cap(config, item_id)
		if cap < high:
			_fail(
				(
					"the cap for "
					+ item_id
					+ " is "
					+ str(cap)
					+ ", below the current fight effect "
					+ str(high)
				)
			)
		if RareLimits.carry_cap(config, item_id) < 1:
			_fail("the carry cap for " + item_id + " is not positive")
		if RareLimits.world_cap(config, item_id) < RareLimits.carry_cap(config, item_id):
			_fail("the world cap for " + item_id + " is below its carry cap")
		var row: Dictionary = RareLimits.entry_of(config, item_id)
		var notes := String(row.get("notes", ""))
		if not notes.strip_edges().begins_with("PLACEHOLDER:"):
			_fail("the notes for " + item_id + " are not marked PLACEHOLDER: " + notes)


func _test_good_world_start() -> void:
	var world = WorldRules.new()
	if not world.start(CHAPTER):
		_fail("the world did not start with the good rare limits file: " + str(world.errors))
		return
	if world.rare_limits.is_empty():
		_fail("the started world did not keep the loaded rare limits")
	if world.trade == null or world.trade.rare_limits.is_empty():
		_fail("the started world inventory code did not get the rare limits")


func _test_start_refusals(config: Dictionary) -> void:
	var missing_path := "user://rare_limits_missing_" + str(Time.get_ticks_usec()) + ".json"
	_expect_start_refusal("missing file", missing_path, ["rare limits", "missing or invalid"])

	var unknown_item: Dictionary = config.duplicate(true)
	var rows: Array = unknown_item["items"]
	for raw_row: Variant in rows:
		var row: Dictionary = raw_row
		if String(row.get("id", "")) == RARE_ITEM:
			row["id"] = "item-nope"
	var unknown_item_path := _write_temp("unknown_item", unknown_item)
	_expect_start_refusal("unknown item", unknown_item_path, ["unknown item", "item-nope"])

	var unknown_rank: Dictionary = config.duplicate(true)
	var rank_rows: Array = unknown_rank["items"]
	for raw_row: Variant in rank_rows:
		var row: Dictionary = raw_row
		if String(row.get("id", "")) == RARE_ITEM:
			row["rank"] = "legendary"
	var unknown_rank_path := _write_temp("unknown_rank", unknown_rank)
	_expect_start_refusal(
		"unknown rank", unknown_rank_path, ["item-wits", "unknown rank", "legendary"]
	)

	var over_effect: Dictionary = config.duplicate(true)
	var effect_rows: Array = over_effect["items"]
	for raw_row: Variant in effect_rows:
		var row: Dictionary = raw_row
		if String(row.get("id", "")) == MYSTIC_ITEM:
			row["effect_max"] = 1
	var over_effect_path := _write_temp("over_effect", over_effect)
	_expect_start_refusal(
		"effect over cap", over_effect_path, ["item-rest", "fight effect 2", "cap 1"]
	)


func _expect_start_refusal(label: String, path: String, needles: Array) -> void:
	var world = WorldRules.new()
	world.rare_limits_path = path
	if world.start(CHAPTER):
		_fail(label + " started the world with a bad rare limits file")
		return
	var joined := ""
	for raw_error: Variant in world.errors:
		joined += String(raw_error) + " "
	if joined.strip_edges().is_empty():
		_fail(label + " stopped the world with no plain line")
		return
	for raw_needle: Variant in needles:
		var needle := String(raw_needle)
		if joined.find(needle) < 0:
			_fail(label + " line is missing " + needle + ": " + joined.strip_edges())


func _test_carry_cap_refusal() -> void:
	var world = WorldRules.new()
	if not world.start(CHAPTER):
		_fail("the world did not start for the carry cap check: " + str(world.errors))
		return
	world.join("ann", 1)
	var tile := Vector2i(16, 14)
	world.players["ann"]["x"] = tile.x
	world.players["ann"]["y"] = tile.y
	world.trade.set_inventory("ann", [RARE_ITEM, RARE_ITEM])
	var want: String = RareLimits.carry_line(RARE_ITEM, 2)
	if world.trade.add_items("ann", [RARE_ITEM]) != want:
		_fail(
			(
				"the inventory add did not refuse over the carry cap: "
				+ world.trade.add_items("ann", [RARE_ITEM])
			)
		)
	if world.trade.count_item("ann", RARE_ITEM) != 2:
		_fail("a refused inventory add changed the held count")
	world.ground.add_items(tile, RARE_ITEM, 1)
	var answer: Dictionary = world.handle("ann", "take", {"item": RARE_ITEM, "count": 1}, 0)
	if String(answer.get("ignored", "")) != want:
		_fail(
			(
				"the take over the carry cap gave the wrong line: "
				+ String(answer.get("ignored", ""))
				+ " expected "
				+ want
			)
		)
	if world.trade.count_item("ann", RARE_ITEM) != 2:
		_fail("a refused take changed the held count")
	if world.ground.count_at(tile, RARE_ITEM) != 1:
		_fail("a refused take removed the item from the ground pile")
	world.trade.set_inventory("ann", [RARE_ITEM])
	if world.trade.carry_refusal("ann", [RARE_ITEM, RARE_ITEM]) != want:
		_fail("the carry rule did not count the current held items")


func _write_temp(suffix: String, data: Dictionary) -> String:
	var path := "user://rare_limits_" + suffix + "_" + str(Time.get_ticks_usec()) + ".json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("the check could not write a temporary rare limits file: " + path)
		return path
	file.store_string(JSON.stringify(data))
	file.close()
	temp_paths.append(path)
	return path


func _cleanup() -> void:
	for raw_path: Variant in temp_paths:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(String(raw_path)))


func _fail(line: String) -> void:
	failures.append(line)
