"""P26 shop restock hardening checks.

These tests pin the restock edge rules, the near-only restock announcement and
server log line, the view clock drift guard, and the docs numbers against
``game/tables/shop_restock.json``. Runtime behavior is exercised by the new
GDScript tests named here and by ``tests/test_shop_restock.py``.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TABLE_PATH = ROOT / "game" / "tables" / "shop_restock.json"
SHOP_CODE = ROOT / "game" / "server" / "world_shop.gd"
RULES_CODE = ROOT / "game" / "server" / "world_rules.gd"
WORLD_CODE = ROOT / "game" / "server" / "world.gd"
STORE_CODE = ROOT / "game" / "server" / "store.gd"
EVENTS_CODE = ROOT / "game" / "server" / "world_events.gd"
WORLD_CHECK = ROOT / "game" / "tests" / "world_check.gd"
ACCOUNT_CHECK = ROOT / "game" / "tests" / "account_check.gd"
GAME_README = ROOT / "game" / "README.md"
SERVER_README = ROOT / "game" / "server" / "README.md"
PLAY_GUIDE = ROOT / "docs" / "PLAY-GUIDE.md"
NETWORK_CONTRACT = ROOT / "docs" / "network-contract.json"

EXPECTED_DEFAULTS = {
    "item-might": {"units": 1, "seconds": 60},
    "item-wits": {"units": 1, "seconds": 90},
    "item-rest": {"units": 1, "seconds": 120},
}
EXPECTED_CAP = 6


def _norm(text: str) -> str:
    return " ".join(text.replace("`", "").split())


def _text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _norm_code(path: Path) -> str:
    return _norm(_text(path))


def _table() -> dict:
    return json.loads(_text(TABLE_PATH))


def _between(text: str, start: str, end: str) -> str:
    first = text.index(start)
    second = text.index(end, first)
    return text[first:second]


def _restock_body() -> str:
    return _between(
        _norm_code(SHOP_CODE),
        "func restock(",
        "static func restock_line(",
    )


def _rules_sync_body() -> str:
    return _between(
        _norm_code(RULES_CODE),
        "func _shop_sync_restock() -> bool:",
        "func _attach_shop_announcements(",
    )


def _attach_body() -> str:
    return _between(
        _norm_code(RULES_CODE),
        "func _attach_shop_announcements(",
        "func _shop_read(",
    )


def _buy_body() -> str:
    return _between(
        _norm_code(RULES_CODE),
        "func _shop_buy(",
        "func _shop_sell(",
    )


def _view_slice() -> str:
    return _between(_norm_code(RULES_CODE), "func view(", 'return { "name": name')


def test_restock_table_defaults_are_unchanged() -> None:
    table = _table()
    assert table.get("max_stock") == EXPECTED_CAP
    items = table.get("items")
    assert isinstance(items, dict)
    assert set(items) == set(EXPECTED_DEFAULTS)
    for item_id, expected in EXPECTED_DEFAULTS.items():
        row = items[item_id]
        assert row.get("units") == expected["units"], item_id
        assert row.get("seconds") == expected["seconds"], item_id


def test_cap_edge_does_not_gain_stock_at_restock_tick() -> None:
    body = _restock_body()
    assert "if current >= cap: break" in body
    assert "var gain := mini(cap - current, int(entry.get(\"units\", 0)))" in body
    assert "if gain <= 0: continue" in body
    check = _norm_code(WORLD_CHECK)
    assert "func _test_shop_restock_edge_cap() -> void:" in check
    assert "restock at the table cap changed stock" in check
    assert "restock at the table cap announced a refill" in check
    assert "restock at the table cap wrote a server log line" in check


def test_different_item_periods_refill_at_their_own_times() -> None:
    body = _restock_body()
    assert "_restock_at[item_id] = last + float(steps * seconds)" in body
    assert "if now < last: continue" in body
    assert "_restock_at[item_id] = now" in body
    assert body.index("if not _restock_at.has(item_id):") < body.index("if now < last: continue")
    check = _norm_code(WORLD_CHECK)
    assert "func _test_shop_restock_edge_periods() -> void:" in check
    assert "the first item did not refill at its own period" in check
    assert "the early item pulled the other item forward" in check
    assert "the second item did not refill at its own period" in check


def test_backwards_clock_jump_gives_no_stock_and_keeps_last_good_time() -> None:
    body = _restock_body()
    back_branch = re.search(r"if now < last:\s+continue", body)
    assert back_branch is not None
    after_back = body[body.index("if now < last: continue") :]
    before_due = after_back.split("due.append(", 1)[0]
    assert "_restock_at[item_id] = now" not in before_due
    assert "_restock_at[item_id] = last + float(steps * seconds)" in before_due
    check = _norm_code(WORLD_CHECK)
    assert "func _test_shop_restock_edge_backwards_clock() -> void:" in check
    assert "a backwards clock jump handed out stock" in check
    assert "a backwards clock jump announced a refill" in check
    assert "retracing the clock after a backwards jump handed out stock early" in check
    assert "the last known good restock time was lost" in check


def test_half_written_restock_state_restart_recovers_without_doubling() -> None:
    store = _norm_code(STORE_CODE)
    assert "const SHOP_STATE_NAME := \"shop_state.json\"" in store
    assert "SHOP_STATE_NAME" in store
    assert "recover_state_file(SHOP_STATE_NAME)" in store
    assert "SHOP_STATE_NAME + \".bak\"" in store
    assert "SHOP_STATE_NAME + \".tmp\"" in store
    rules = _norm_code(RULES_CODE)
    load_body = _between(rules, "func _load_shop_state()", "func _save_shop_state()")
    assert "store.recover_state_file(WorldShop.STATE_NAME)" in load_body
    assert "_saved_shop_stock = life.shop_stock" in rules
    check = _norm_code(WORLD_CHECK)
    assert "func _test_shop_restock_edge_half_state_restart() -> void:" in check
    assert "a half-written shop state did not load the last good backup" in check
    assert "the first shop read after restart doubled or changed stock" in check
    assert "a half-written shop state with no backup loaded the wrong stock" in check


def test_concurrent_buy_and_restock_in_same_tick_never_oversells() -> None:
    buy = _buy_body()
    assert buy.index("_shop_sync_restock()") < buy.index("if life.shop_stock <= 0:")
    assert "life.shop_stock = clampi(life.shop_stock, 0, _shop_max_stock())" in buy
    assert "life.shop_stock -= count" in buy
    body = _restock_body()
    assert "var current := clampi(stock, 0, maxi(cap, 0))" in body
    assert "if current >= cap: break" in body
    check = _norm_code(WORLD_CHECK)
    assert "func _test_shop_restock_edge_buy_restock_tick() -> void:" in check
    assert "a buy in the restock tick left a wrong stock" in check
    assert "the second restock-tick buy oversold stock" in check
    assert "the restock-tick stock left its bounds" in check
    assert "the restock-tick sell went out of bounds" in check
    assert check.count("< 0 or rules.life.shop_stock > cap") >= 2


def test_zero_coin_player_buying_out_of_stock_gets_refusal_and_no_change() -> None:
    buy = _buy_body()
    assert buy.index("if life.shop_stock <= 0:") < buy.index("var price := WorldShop.buy_price")
    assert "return _no_change(name, WorldShop.NO_STOCK_LINE)" in buy
    check = _norm_code(WORLD_CHECK)
    assert "func _test_shop_restock_edge_zero_coin_no_stock() -> void:" in check
    assert "rules.shop.set_wallet(\"ann\", 0)" in check
    assert "rules.life.shop_stock = 0" in check
    assert "a zero-coin buy of an out-of-stock item got a wrong refusal" in check
    assert "a zero-coin out-of-stock buy changed wallet, items or stock" in check
    assert "a zero-coin out-of-stock buy wrote a grant line" in check


def test_restock_announcement_is_near_only_once_and_logged() -> None:
    shop = _norm_code(SHOP_CODE)
    assert 'return "shop restocked " + item_id + " x" + str(maxi(1, units))' in shop
    rules = _norm_code(RULES_CODE)
    sync = _rules_sync_body()
    assert "_shop_events = []" in sync
    assert "_shop_event_logs = []" in sync
    assert "WorldShop.restock_line(item_id, units)" in sync
    assert '{"type": "say", "from": WorldEvents.ANNOUNCE_FROM, "text": line}' in sync
    assert '_shop_event_logs.append(line)' in sync
    assert "_shop_events.append(" in sync
    assert "return _attach_shop_announcements(answer)" in rules
    assert 'action.begins_with("trade_")' not in _attach_body()
    attach = _attach_body()
    assert "for who: String in order:" in attach
    assert "if not bool(players[who].get(\"online\", false)): continue" in attach
    assert "if not _at_shop(who): continue" in attach
    assert "deliver[who] = body" in attach
    assert "answer[\"event_log\"] = logs" in attach
    events = _norm_code(EVENTS_CODE)
    assert 'const ANNOUNCE_FROM := "world"' in events
    assert '"type": "say"' in events
    world = _norm_code(WORLD_CODE)
    assert "var event_log: Variant = answer.get(\"event_log\", [])" in world
    assert "for raw_line: Variant in event_log:" in world
    assert "_note_event(String(raw_line))" in world
    check = _norm_code(WORLD_CHECK)
    assert "func _test_shop_restock_announces_near_only() -> void:" in check
    assert "a nearby shop player did not get the restock announcement" in check
    assert "a far player got the restock announcement" in check
    assert "the restock line is not a world say event" in check
    assert "the restock announcement repeated without a refill" in check
    account = _norm_code(ACCOUNT_CHECK)
    assert "func _test_shop_restock_announce_server_log_and_nearby() -> void:" in account
    assert "the restock line was not written once to the server log" in account
    assert "the restock line is missing from events.log" in account
    assert "the shop player did not get one world restock line" in account
    assert "the far player got the restock line" in account


def test_shop_view_restock_fields_come_from_the_refill_source() -> None:
    view = _view_slice()
    assert "var stock: int = clampi(life.shop_stock, 0, _shop_max_stock())" in view
    assert "WorldShop.build_view(" in view
    assert "_shop_max_stock()," in view
    rules = _norm_code(RULES_CODE)
    max_body = _between(rules, "func _shop_max_stock() -> int:", "func _shop_now() -> float:")
    assert "var cap := WorldShop.restock_max(restock_config)" in max_body
    sync = _rules_sync_body()
    assert "shop.restock( life.shop_stock, _shop_now(), restock_config," in sync
    shop = _norm_code(SHOP_CODE)
    restock = _restock_body()
    assert "var cap := restock_max(table)" in restock
    view_builder = _between(shop, "static func build_view(", "static func shopkeeper_view(")
    assert '"stock": stock,' in view_builder
    assert '"max_stock": max_stock,' in view_builder
    assert '"seconds"' not in view_builder
    assert '"units"' not in view_builder
    check = _norm_code(WORLD_CHECK)
    assert "func _test_shop_restock_view_clock_drift() -> void:" in check
    assert "the shop view max_stock did not come from the restock table" in check
    assert "the refill and shop view cap disagree" in check
    assert "the refill and shop view stock disagree" in check


def test_docs_restock_numbers_match_shop_restock_table() -> None:
    table = _table()
    assert table.get("max_stock") == EXPECTED_CAP
    items = table.get("items", {})
    for path in (GAME_README, SERVER_README, PLAY_GUIDE, NETWORK_CONTRACT):
        text = _norm(_text(path))
        for item_id, row in items.items():
            phrase = f"{item_id} {row['units']} unit / {row['seconds']} s"
            assert phrase in text, f"{path.name} is missing {phrase!r}"
        assert f"cap {EXPECTED_CAP}" in text, f"{path.name} is missing the cap"
    for path in (GAME_README, SERVER_README, PLAY_GUIDE, NETWORK_CONTRACT):
        text = _norm(_text(path))
        assert "shop restocked <item> x<units>" in text, path.name
        assert "backwards clock" in text, path.name
        assert "4 tiles" in text, path.name
    contract = _text(NETWORK_CONTRACT)
    assert re.search(r'"protocol_version"\s*:\s*24', contract)
    assert "these restock wait fields made protocol 24" in _norm(contract)


def test_shop_view_restock_wait_uses_shared_refill_clock() -> None:
    view = _view_slice()
    assert "var shop_now := _shop_now()" in view
    assert "restock_config," in view
    assert "shop.restock_state()" in view
    sync = _rules_sync_body()
    assert "_shop_now()" in sync
    shop = _norm_code(SHOP_CODE)
    assert "func restock_state() -> Dictionary:" in shop
    assert "return _restock_at.duplicate(true)" in shop
    wait = _between(shop, "static func restock_wait(", "## The small shop view")
    assert "var cap := restock_max(table)" in wait
    assert "if cap <= 0 or table.is_empty() or stock >= cap:" in wait
    assert "var row := restock_row(table, item_id)" in wait
    assert "restock_at.has(item_id)" in wait
    assert "Time.get_" not in wait
    assert "OS.get_" not in wait
    assert "Timer" not in wait
    view_builder = _between(shop, "static func build_view(", "static func shopkeeper_view(")
    assert "restock_wait(item_id, table, now, stock, restock_at)" in view_builder
    assert '"restock_in": wait,' in view_builder
    assert '"restock_line": wait_line,' in view_builder
    assert '"back in " + str(wait) + " s."' in view_builder
    assert '"at cap."' in view_builder
    assert '"full."' in view_builder
    assert "lines.append(wait_line)" in view_builder
    check = _norm_code(WORLD_CHECK)
    for name in (
        "func _test_shop_restock_wait_at_cap() -> void:",
        "func _test_shop_restock_wait_below_cap() -> void:",
        "func _test_shop_restock_wait_without_row() -> void:",
    ):
        assert name in check
    assert "an item at the cap showed a restock wait" in check
    assert "an item below the cap did not show the table seconds" in check
    assert "an item with no restock row showed a wait" in check
    guide = _norm(_text(PLAY_GUIDE))
    assert "restock_in" in guide
