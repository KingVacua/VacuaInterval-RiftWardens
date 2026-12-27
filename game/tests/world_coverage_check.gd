extends "res://tests/world_coverage_base.gd"
# gdlint: disable=max-file-lines, max-returns, max-line-length

func _initialize() -> void:
    _run.call_deferred()


func _run() -> void:
    await process_frame
    var baseline: Dictionary = {}
    for index: int in REPEAT_RUNS:
        var report := _run_once(index)
        if index == 0:
            if not String(report.get("refused", "")).is_empty():
                printerr("WORLD COVERAGE FAIL: " + String(report["refused"]))
                quit(1)
                return
            baseline = report
            _print_report(report)
            if _report_failed(report):
                _finish(report, false)
                return
        else:
            if not String(report.get("refused", "")).is_empty():
                print(
                    (
                        "WORLD COVERAGE REPEAT FAIL run="
                        + str(index + 1)
                        + " first_differing_field=refused"
                    )
                )
                _print_report(report)
                _finish(report, true)
                return
            var difference := _first_difference(baseline, report, "")
            if not difference.is_empty():
                print(
                    (
                        "WORLD COVERAGE REPEAT FAIL run="
                        + str(index + 1)
                        + " first_differing_field="
                        + difference
                    )
                )
                _print_report(report)
                _finish(report, true)
                return
            if not (report["failures"] as Array).is_empty():
                print(
                    (
                        "WORLD COVERAGE REPEAT FAIL run="
                        + str(index + 1)
                        + " first_differing_field=failures"
                    )
                )
                _print_report(report)
                _finish(report, true)
                return
        if index == REPEAT_RUNS - 1:
            print("WORLD COVERAGE REPEAT OK (" + str(REPEAT_RUNS) + " runs, same result)")
            _finish(report, false)


func _run_once(index: int) -> Dictionary:
    run_index = index
    _reset_run_state()
    started_ms = Time.get_ticks_msec()
    base = _temp_base(index)
    if refused.is_empty():
        _remove(base)
        _load_data()
    if refused.is_empty():
        _prepare_coverage()
        _collect_orphans()
    if refused.is_empty() and failures.is_empty():
        world = _start_server(base + "/store")
    if refused.is_empty() and world != null:
        world.set_process(false)
        world.offload_hashing = false
        world.now_override = FIXED_NOW
        if world.accounts != null:
            world.accounts.now_override = FIXED_NOW
        if _login():
            world.set_process(false)
            world.offload_hashing = false
            world._step_time = 0.0
            world.rules.fixed_fight_seed = -1
            _drive_world()
    var elapsed := Time.get_ticks_msec() - started_ms
    if refused.is_empty():
        _check_budgets(elapsed)
    var report := _build_report(elapsed)
    report["refused"] = refused
    _cleanup()
    return report


func _make_writable_temp(path: String) -> bool:
    if path.is_empty():
        return false
    if DirAccess.make_dir_recursive_absolute(path) != OK:
        return false
    if not DirAccess.dir_exists_absolute(path):
        return false
    var probe := path.path_join(".write_probe")
    var file := FileAccess.open(probe, FileAccess.WRITE)
    if file == null:
        return false
    file.store_string("probe")
    file.close()
    if not FileAccess.file_exists(probe):
        return false
    return DirAccess.remove_absolute(probe) == OK


func _temp_base(index: int) -> String:
    var name := (
        "world_coverage_" + str(OS.get_process_id()) + "_" + str(index + 1)
    )
    var candidates: Array = []
    var override := OS.get_environment(TEMP_ROOT_ENV).strip_edges()
    if not override.is_empty():
        candidates.append(override.path_join(name))
    else:
        candidates.append("/dev/shm".path_join(name))
        candidates.append("user://" + name)
    for raw_candidate: Variant in candidates:
        var candidate := String(raw_candidate)
        if _make_writable_temp(candidate):
            return candidate
    var shown := "temp"
    if not candidates.is_empty():
        shown = String(candidates[candidates.size() - 1])
    _refuse(shown, "temp folder cannot be created or written")
    return ""


func _reset_run_state() -> void:
    failures = []
    refused = ""
    world = null
    client = null
    base = ""
    started_ms = 0
    tick_count = 0
    tick_total_ms = 0.0
    tick_max_ms = 0.0
    tick_p95_ms = 0.0
    tick_times = []
    clock_centis = 0
    area_entries = {}
    area_order = []
    maps = {}
    interactives = []
    interactive_by_id = {}
    events_list = []
    creature_kind_ids = []
    shop_item_ids = []
    rest_config = {}
    spawns = []
    exits = []
    totals = {}
    covered = {}
    orphans = {}


func _check_budgets(elapsed: int) -> void:
    var avg := tick_total_ms / float(maxi(tick_count, 1))
    tick_p95_ms = _p95_ms(tick_times)
    if avg > TICK_AVG_BUDGET_MS:
        _refuse(
            "world_coverage_check.gd",
            "server tick average " + "%.3f" % avg + " ms is over the 25 ms budget"
        )
        return
    if tick_p95_ms > TICK_BUDGET_MS:
        _refuse(
            "world_coverage_check.gd",
            "server tick p95 " + "%.3f" % tick_p95_ms + " ms is over the 50 ms budget"
        )
        return
    if tick_max_ms > TICK_SPIKE_CEILING_MS:
        _refuse(
            "world_coverage_check.gd",
            "server tick max " + "%.3f" % tick_max_ms + " ms is over the 150 ms spike ceiling"
        )
        return
    if elapsed >= TOTAL_BUDGET_MS:
        _refuse(
            "world_coverage_check.gd",
            "world coverage took " + str(elapsed) + " ms, over the 60 s budget"
        )


func _p95_ms(times: Array) -> float:
    if times.is_empty():
        return 0.0
    var sorted_times: Array = times.duplicate()
    sorted_times.sort()
    var p95_index := int(ceil(float(sorted_times.size()) * 0.95)) - 1
    p95_index = clampi(p95_index, 0, sorted_times.size() - 1)
    return float(sorted_times[p95_index])


func _build_report(elapsed: int) -> Dictionary:
    var total_covered := 0
    var total_entries := 0
    var unreached: Array = []
    var orphan_lines: Array = []
    var totals_by_file: Dictionary = {}
    var covered_ids: Dictionary = {}
    for file_name: String in CONTENT_FILES:
        var total_ids: Array = totals.get(file_name, []) as Array
        var total: int = total_ids.size()
        var covered_dict: Dictionary = covered.get(file_name, {}) as Dictionary
        var count: int = covered_dict.size()
        total_entries += total
        total_covered += count
        totals_by_file[file_name] = total
        var ids: Array = covered_dict.keys()
        ids.sort()
        covered_ids[file_name] = ids
        for raw_id: Variant in total_ids:
            var id := String(raw_id)
            if covered_dict.has(id):
                continue
            if (orphans.get(file_name, {}) as Dictionary).has(id):
                continue
            unreached.append({"file": file_name, "id": id, "tile": _gap_tile(file_name, id)})
        for raw_id: Variant in orphans.get(file_name, {}):
            orphan_lines.append({"file": file_name, "id": String(raw_id)})
    unreached.sort_custom(
        func(a: Dictionary, b: Dictionary) -> bool:
            if String(a["file"]) != String(b["file"]):
                return String(a["file"]) < String(b["file"])
            return String(a["id"]) < String(b["id"])
    )
    orphan_lines.sort_custom(
        func(a: Dictionary, b: Dictionary) -> bool:
            if String(a["file"]) != String(b["file"]):
                return String(a["file"]) < String(b["file"])
            return String(a["id"]) < String(b["id"])
    )
    var unreached_lines: Array = []
    for entry: Dictionary in unreached:
        unreached_lines.append(
            (
                "UNREACHED "
                + String(entry["file"])
                + " "
                + String(entry["id"])
                + " "
                + String(entry["tile"])
            )
        )
    var orphan_text: Array = []
    for entry: Dictionary in orphan_lines:
        orphan_text.append("ORPHAN " + String(entry["file"]) + " " + String(entry["id"]))
    var sorted_failures: Array = failures.duplicate()
    sorted_failures.sort()
    var avg := tick_total_ms / float(maxi(tick_count, 1))
    return {
        "counts": totals_by_file,
        "covered": covered_ids,
        "unreached": unreached_lines,
        "orphans": orphan_text,
        "failures": sorted_failures,
        "tick_count": tick_count,
        "final": _final_state(),
        "covered_total": total_covered,
        "entry_total": total_entries,
        "timing": {
            "elapsed_ms": elapsed,
            "avg_ms": avg,
            "p95_ms": tick_p95_ms,
            "max_ms": tick_max_ms,
            "tick_total_ms": tick_total_ms,
        },
    }


func _final_state() -> Dictionary:
    var discoveries: Array = []
    var rows: Dictionary = _discovery_rows()
    for raw_kind: Variant in rows:
        var kind := String(raw_kind)
        var row: Dictionary = rows[raw_kind]
        discoveries.append(
            kind + ":" + str(bool(row.get("seen", false))) + ":" + str(bool(row.get("beaten", false)))
        )
    discoveries.sort()
    var inventory: Array = _string_list(_view().get("inventory", []))
    inventory.sort()
    var events: Array = _active_event_ids()
    events.sort()
    var tile := _tile_of_view()
    return {
        "map": _map_of_view(),
        "tile": [tile.x, tile.y],
        "health": _health(),
        "health_max": _health_max(),
        "resting": bool(_view().get("resting", false)),
        "page": bool(_view().get("page", false)),
        "inventory": inventory,
        "active_events": events,
        "discoveries": discoveries,
    }


func _print_report(report: Dictionary) -> void:
    for file_name: String in CONTENT_FILES:
        var count: int = ((report["covered"] as Dictionary).get(file_name, []) as Array).size()
        var total: int = int((report["counts"] as Dictionary).get(file_name, 0))
        print("COUNT " + file_name + " " + str(count) + "/" + str(total))
    for line: Variant in report["unreached"]:
        print(String(line))
    for line: Variant in report["orphans"]:
        print(String(line))
    for line: Variant in report["failures"]:
        printerr("WORLD COVERAGE FAIL: " + String(line))
    var timing: Dictionary = report["timing"]
    print(
        (
            "WORLD COVERAGE TICK ticks="
            + str(int(report["tick_count"]))
            + " avg_ms="
            + "%.3f" % float(timing["avg_ms"])
            + " p95_ms="
            + "%.3f" % float(timing["p95_ms"])
            + " max_ms="
            + "%.3f" % float(timing["max_ms"])
            + " budget_ms="
            + "%.1f" % TICK_BUDGET_MS
        )
    )
    print(
        "WORLD COVERAGE TIME total_ms="
        + str(int(timing["elapsed_ms"]))
        + " budget_ms="
        + str(TOTAL_BUDGET_MS)
    )


func _first_difference(first: Variant, second: Variant, path: String) -> String:
    if path == "timing":
        return ""
    var diff := ""
    if typeof(first) != typeof(second):
        diff = (
            (path if not path.is_empty() else "result")
            + " type "
            + type_string(typeof(first))
            + " vs "
            + type_string(typeof(second))
        )
    elif typeof(first) == TYPE_DICTIONARY:
        var left: Dictionary = first
        var right: Dictionary = second
        var keys: Array = []
        for raw_key: Variant in left:
            keys.append(String(raw_key))
        for raw_key: Variant in right:
            var key_text := String(raw_key)
            if not keys.has(key_text):
                keys.append(key_text)
        keys.sort()
        for raw_key: Variant in keys:
            var key := String(raw_key)
            var child := key if path.is_empty() else path + "." + key
            if not left.has(key):
                diff = child + " missing in first run"
                break
            if not right.has(key):
                diff = child + " missing in second run"
                break
            diff = _first_difference(left[key], right[key], child)
            if not diff.is_empty():
                break
    elif typeof(first) == TYPE_ARRAY:
        var left_list: Array = first
        var right_list: Array = second
        if left_list.size() != right_list.size():
            diff = path + " size " + str(left_list.size()) + " vs " + str(right_list.size())
        else:
            for i: int in left_list.size():
                diff = _first_difference(left_list[i], right_list[i], path + "[" + str(i) + "]")
                if not diff.is_empty():
                    break
    elif typeof(first) == TYPE_FLOAT:
        if absf(float(first) - float(second)) > 0.000001:
            diff = path + " " + str(first) + " vs " + str(second)
    elif first != second:
        diff = path + " " + str(first) + " vs " + str(second)
    return diff


func _report_failed(report: Dictionary) -> bool:
    return (
        not (report["failures"] as Array).is_empty()
        or not (report["unreached"] as Array).is_empty()
        or not (report["orphans"] as Array).is_empty()
    )


func _finish(report: Dictionary, cascade_fail: bool) -> void:
    var failed := cascade_fail or _report_failed(report)
    if not failed:
        print("WORLD COVERAGE OK")
        quit(0)
        return
    print(
        (
            "WORLD COVERAGE FAIL covered="
            + str(int(report["covered_total"]))
            + "/"
            + str(int(report["entry_total"]))
            + " unreached="
            + str((report["unreached"] as Array).size())
            + " orphans="
            + str((report["orphans"] as Array).size())
            + " failures="
            + str((report["failures"] as Array).size())
        )
    )
    quit(1)


func _drive_world() -> void:
    if _map_of_view() != "town":
        _fail("player did not start in town: " + _map_of_view())
        return
    var start_tile := _tile_of_view()
    var known_starts: Array = []
    for raw_role: Variant in WorldRules.START_TILES:
        known_starts.append(raw_role)
    if not known_starts.is_empty() and not known_starts.has(start_tile):
        _fail("start tile is not a known town start tile: " + _tile_text(start_tile))
    # Press the town chapter mark first as the normal character action.
    _walk_to(Vector2i(16, 13))
    var press_answer := _command("press", {})
    if not String(press_answer["refused"]).is_empty() or not bool(_view().get("page", false)):
        _fail("town chapter mark did not open a page: " + String(press_answer["refused"]))
    else:
        var close_answer := _command("close", {})
        if not String(close_answer["refused"]).is_empty():
            _fail("chapter close was refused: " + String(close_answer["refused"]))
    # Day 1 morning: shop restock, work tile, shop inspect and buy all rows, chest, bank, sign, door.
    _clock_to(1, 9 * 60)
    _walk_to(WorldWork.WORK_TILE)
    var worked := _command("work", {})
    if not String(worked["refused"]).is_empty():
        _fail("normal work refused: " + String(worked["refused"]))
    if not String(worked["line"]).begins_with(WorldWork.LINE_PREFIX):
        _fail("normal work gave no work line: " + String(worked["line"]))
    _wait_server_centis(310)
    _walk_to(WorldLife.SHOP_TILE)
    var shop_read := _command("shop", {})
    if not String(shop_read["refused"]).is_empty():
        _fail("shop read refused: " + String(shop_read["refused"]))
    var shop_facts: Variant = _view().get("shop", {})
    var shop_rows: Dictionary = {}
    if typeof(shop_facts) == TYPE_DICTIONARY:
        for raw_row: Variant in (shop_facts as Dictionary).get("rows", []):
            if typeof(raw_row) == TYPE_DICTIONARY:
                var row: Dictionary = raw_row
                shop_rows[String(row.get("item", ""))] = row
    for item_id: String in shop_item_ids:
        if not shop_rows.has(item_id):
            _fail("shop read does not list " + item_id)
        var buy := _command("buy", {"item": item_id})
        if not String(buy["refused"]).is_empty():
            _fail("buy " + item_id + " refused: " + String(buy["refused"]))
            continue
        if _inventory_count(item_id) <= 0:
            _fail("buy " + item_id + " added no item")
            continue
        if not String(buy["line"]).begins_with("you buy " + item_id + " for "):
            _fail("buy " + item_id + " gave the wrong line: " + String(buy["line"]))
            continue
        _cover("shop.json", item_id)
    # Town chest, bank read/deposit/withdraw, town sign and town door.
    _use_interactive("PLACEHOLDER town chest")
    _walk_to(WorldBank.BANK_TILE)
    var bank_read := _command("bank", {})
    if (
        String(bank_read["refused"]).is_empty()
        and String(bank_read["line"]) != WorldBank.EMPTY_LINE
    ):
        _fail("fresh bank did not read empty: " + String(bank_read["line"]))
    var deposit := _command("bank_deposit", {"item": "item-wits", "count": 1})
    if not String(deposit["refused"]).is_empty():
        _fail("bank deposit refused: " + String(deposit["refused"]))
    else:
        var after_deposit := _command("bank", {})
        if not String(after_deposit["line"]).contains("item-wits x1"):
            _fail("bank deposit did not show the item: " + String(after_deposit["line"]))
        var withdraw := _command("bank_withdraw", {"item": "item-wits", "count": 1})
        if not String(withdraw["refused"]).is_empty():
            _fail("bank withdraw refused: " + String(withdraw["refused"]))
        else:
            var after_withdraw := _command("bank", {})
            if String(after_withdraw["line"]) != WorldBank.EMPTY_LINE:
                _fail(
                    "bank withdraw did not leave the bank empty: " + String(after_withdraw["line"])
                )
    _use_interactive("PLACEHOLDER town sign")
    _use_interactive("PLACEHOLDER town door")
    # Town to wild through the real exit walk.
    _travel("town", "wild")
    # Wild: beat kind 1 once from health 8 to start the healing chain. Seed 1
    # with the m2 fallback wins with 2 health left in the foggy tell cases.
    var win1 := _use_spawn("wild", "wild creature 1", 0, 1, "m2")
    if win1:
        _check_discovery("wild creature 1", true)
    # Wild campfire rest bonus (+2), then the remaining wild spawns.
    _use_interactive("PLACEHOLDER wild campfire")
    _use_spawn("wild", "wild creature 1", 1, -1, "m2")
    _use_spawn("wild", "wild creature 1", 2, -1, "m2")
    _use_spawn("wild", "wild creature 2", 0, -1, "m2")
    _use_spawn("wild", "wild creature 2", 1, -1, "m2")
    _use_spawn("wild", "wild creature 2", 2, -1, "m2")
    _travel("wild", "wood")
    # Wood: all spawns, chest, lever, campfire light, then wood to shore.
    _use_spawn("wood", "wild creature 2", 0, -1, "m2")
    _use_interactive("PLACEHOLDER wood campfire")
    _use_interactive("PLACEHOLDER wood lever")
    _use_interactive("PLACEHOLDER wood chest")
    _use_spawn("wood", "wild creature 1", 0, -1, "m2")
    _use_spawn("wood", "wild creature 1", 1, -1, "m2")
    _travel("wood", "shore")
    # Shore: spawns, gate, campfire rest bonus (+1), lever close, shore to wood.
    _use_spawn("shore", "wild creature 2", 0, -1, "m2")
    _use_interactive("PLACEHOLDER shore gate")
    _use_interactive("PLACEHOLDER shore campfire")
    _use_spawn("shore", "wild creature 1", 0, -1, "m2")
    _use_interactive("PLACEHOLDER shore lever")
    _use_interactive("PLACEHOLDER shore standing stone")
    _travel("shore", "wood")
    # Wood to wild and wild to town complete the wood->wild and wild->town exits.
    _travel("wood", "wild")
    _travel("wild", "town")
    # Town to shore, shore to town, town to market, market to town cover
    # the last four directed exits. Market well (+2), gate and sign are used.
    _travel("town", "shore")
    _travel("shore", "town")
    _travel("town", "market_lane")
    _use_interactive("PLACEHOLDER market gate")
    _use_interactive("PLACEHOLDER market well")
    _use_interactive("PLACEHOLDER market sign")
    _travel("market_lane", "town")
    # New place: walk from town to the Mill Yard and back, joining both of its
    # scheduled events once each.
    _travel("town", "mill_yard")
    _clock_to(1, 7 * 60 + 30)
    if not _has_active_event("PLACEHOLDER mill gather"):
        _fail("mill gather event is not active at day 1 07:30")
    else:
        var mill_gather := _command("join_event", {})
        if not String(mill_gather["refused"]).is_empty():
            _fail("mill gather join refused: " + String(mill_gather["refused"]))
        else:
            _cover("events.json", "PLACEHOLDER mill gather")
    _clock_to(1, 10 * 60 + 10)
    if not _has_active_event("PLACEHOLDER mill work"):
        _fail("mill work event is not active at day 1 10:10")
    else:
        var mill_work := _command("join_event", {})
        if not String(mill_work["refused"]).is_empty():
            _fail("mill work join refused: " + String(mill_work["refused"]))
        else:
            _cover("events.json", "PLACEHOLDER mill work")
        var mill_again := _command("join_event", {})
        if String(mill_again["refused"]).find("already") < 0:
            _fail("second mill work join was not refused plainly: " + String(mill_again["refused"]))
    _travel("mill_yard", "town")
    # Day 1 12:30: work morning event. Two work acts 2.1 seconds apart prove
    # the 1.5 s cooldown cut (normal cooldown is 3 s).
    _clock_to(1, 12 * 60 + 30)
    if not _has_active_event("PLACEHOLDER work morning"):
        _fail("work morning event is not active at day 1 12:30")
    else:
        _walk_to(WorldWork.WORK_TILE)
        _wait_server_centis(310)
        var work_one := _command("work", {})
        if not String(work_one["refused"]).is_empty():
            _fail("first event work refused: " + String(work_one["refused"]))
        _wait_server_centis(200)
        var work_two := _command("work", {})
        if not String(work_two["refused"]).is_empty():
            _fail(
                (
                    "second event work refused after 2.1 s (work bonus not applied): "
                    + String(work_two["refused"])
                )
            )
        elif not String(work_two["line"]).begins_with(WorldWork.LINE_PREFIX):
            _fail("second event work gave no work line: " + String(work_two["line"]))
        else:
            _cover("events.json", "PLACEHOLDER work morning")
    # Day 1 18:30: market evening event makes the town market open late.
    _clock_to(1, 18 * 60 + 30)
    if not _has_active_event("PLACEHOLDER market evening"):
        _fail("market evening event is not active at day 1 18:30")
    else:
        var life: Variant = _view().get("town_life", {})
        if (
            typeof(life) != TYPE_DICTIONARY
            or not bool((life as Dictionary).get("market_open", false))
        ):
            _fail("market evening event did not keep town_life.market_open true")
        else:
            _cover("events.json", "PLACEHOLDER market evening")
    # Day 1 19:30: rest evening event. Rest on the rest tile for a +2 tick
    # (rest.json base 1 plus event rest_bonus 1), then finish at full health.
    _clock_to(1, 19 * 60 + 30)
    if not _has_active_event("PLACEHOLDER rest evening"):
        _fail("rest evening event is not active at day 1 19:30")
    else:
        _walk_to(WorldRest.REST_TILE)
        _wait_server_centis(310)
        var rest_before := _health()
        var rest_start := _command("rest", {})
        if not String(rest_start["refused"]).is_empty():
            _fail("event rest refused: " + String(rest_start["refused"]))
        elif String(rest_start["line"]) != WorldRest.START_LINE:
            _fail("event rest gave the wrong start line: " + String(rest_start["line"]))
        else:
            var event_ticks := 0
            var saw_two := false
            for _i: int in 32:
                if not bool(_view().get("resting", false)):
                    break
                var before := _health()
                _tick()
                var after := _health()
                if after > before:
                    event_ticks += 1
                    if after - before == 2:
                        saw_two = true
                if not bool(_view().get("resting", false)):
                    break
            if rest_before <= 0 or _health() <= rest_before:
                _fail("event rest did not raise health")
            elif not saw_two:
                _fail("rest evening event did not add its extra tick health (no +2 tick seen)")
            elif event_ticks <= 0:
                _fail("event rest produced no ticks")
            else:
                _cover("events.json", "PLACEHOLDER rest evening")
                _cover("rest.json", "rest")
    # Day 5 10:30: gather day event pile on town tile 17,15.
    _clock_to(5, 10 * 60 + 30)
    if not _has_active_event("PLACEHOLDER gather day"):
        _fail("gather day event is not active at day 5 10:30")
    else:
        var pile: Dictionary = {}
        for raw: Variant in _view().get("ground_piles", []):
            if typeof(raw) != TYPE_DICTIONARY:
                continue
            var entry: Dictionary = raw
            if int(entry.get("x", -1)) == 17 and int(entry.get("y", -1)) == 15:
                pile = entry
                break
        if pile.is_empty():
            _fail("gather day event made no ground pile at 17,15")
        else:
            var gathered_before := _inventory_count("item-might")
            _walk_to(Vector2i(17, 15))
            var take := _command("take", {"item": "item-might", "count": 1})
            if not String(take["refused"]).is_empty():
                _fail("gather day take refused: " + String(take["refused"]))
            elif _inventory_count("item-might") <= gathered_before:
                _fail("gather day take added no item-might")
            else:
                _cover("events.json", "PLACEHOLDER gather day")
    # Day 6 12:30: wild surge event. Go to wild, check the extra creature at
    # 2,2, meet and leave it, then beat kind 2 once for both discoveries.
    _travel("town", "wild")
    _clock_to(6, 12 * 60 + 30)
    if not _has_active_event("PLACEHOLDER wild surge"):
        _fail("wild surge event is not active at day 6 12:30")
    else:
        var surge_creature: Dictionary = {}
        for raw: Variant in _view().get("creatures", []):
            if typeof(raw) != TYPE_DICTIONARY:
                continue
            var entry: Dictionary = raw
            if int(entry.get("x", -1)) == 2 and int(entry.get("y", -1)) == 2:
                surge_creature = entry
                break
        if surge_creature.is_empty():
            _fail("wild surge event made no creature at 2,2")
        else:
            _walk_to(Vector2i(2, 2))
            if _meet_and_leave("wild creature 1"):
                _cover("events.json", "PLACEHOLDER wild surge")
    # Beat kind 2 at its first fixed wild spawn with seed 6 and the m2 fallback.
    if _use_spawn("wild", "wild creature 2", 0, 6, "m2"):
        _check_discovery("wild creature 2", true)
    else:
        # The earlier meet may have left the spawn alive; report if not beaten.
        _check_discovery("wild creature 2", true)
    _travel("wild", "town")
    # Day 6 15:30: no event is active. Rest normally on the rest tile and
    # check that each tick uses rest.json's base health_per_tick (1).
    _clock_to(6, 15 * 60 + 30)
    if not _active_event_ids().is_empty():
        _fail("an event is still active at day 6 15:30: " + str(_active_event_ids()))
    else:
        _walk_to(WorldRest.REST_TILE)
        var normal_rest := _command("rest", {})
        if not String(normal_rest["refused"]).is_empty():
            _fail("normal rest refused: " + String(normal_rest["refused"]))
        else:
            # Rest from the low health left by the kind 2 win.
            if _rest_until_full(WorldRest.health_per_tick(rest_config), "normal rest"):
                _cover("rest.json", "rest")
    # All ten exits and all spawns must be exercised as tiles too.
    for raw: Variant in exits:
        var exit: Dictionary = raw
        if not bool(exit.get("covered", false)):
            _fail(
                (
                    "exit tile not walked: "
                    + String(exit.get("from", ""))
                    + "->"
                    + String(exit.get("to", ""))
                    + " at "
                    + str(int(exit.get("x", 0)))
                    + ","
                    + str(int(exit.get("y", 0)))
                )
            )
    for raw: Variant in spawns:
        var spawn: Dictionary = raw
        if not bool(spawn.get("covered", false)):
            _fail(
                (
                    "spawn tile not used: "
                    + String(spawn.get("kind", ""))
                    + " at "
                    + _tile_text(Vector2i(int(spawn.get("x", -1)), int(spawn.get("y", -1))))
                )
            )
