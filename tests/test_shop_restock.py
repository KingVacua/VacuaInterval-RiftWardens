"""Guards for the P25 shop restock table, refusals and lazy state save.

The restock table lives in game/tables/shop_restock.json. Shop logic reads it
with an injected clock, restocks on read, writes shop_state.json only when the
stock count changes, and keeps the restock wait row fields added at protocol 24.
"""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RESTOCK = ROOT / "game" / "tables" / "shop_restock.json"
SHOP = ROOT / "game" / "world" / "shop.json"
SHOP_CODE = ROOT / "game" / "server" / "world_shop.gd"
RULES_CODE = ROOT / "game" / "server" / "world_rules.gd"
WORLD_CHECK = ROOT / "game" / "tests" / "world_check.gd"
NET_CODE = ROOT / "game" / "server" / "net.gd"
CONTRACT = ROOT / "docs" / "network-contract.json"


def load_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def test_restock_table_is_placeholder_json_with_every_shop_item():
    table = load_json(RESTOCK)
    shop = load_json(SHOP)
    assert isinstance(table.get("note", ""), str)
    assert table["note"].startswith("PLACEHOLDER:")
    assert set(table["items"]) == set(shop["items"])
    max_stock = table["max_stock"]
    assert type(max_stock) is int and max_stock > 0
    for item_id, row in table["items"].items():
        assert isinstance(row, dict), item_id
        units = row["units"]
        seconds = row["seconds"]
        assert type(units) is int and units >= 1, item_id
        assert type(seconds) is int and seconds >= 1, item_id


def test_restock_table_numbers_are_small_and_readable():
    table = load_json(RESTOCK)
    assert 1 <= table["max_stock"] <= 10
    for item_id, row in table["items"].items():
        assert row["units"] <= 4, item_id
        assert row["seconds"] <= 300, item_id
    assert len({(row["units"], row["seconds"]) for row in table["items"].values()}) >= 1


def test_shop_refusal_lines_are_plain_sentences():
    code = SHOP_CODE.read_text(encoding="utf-8")
    assert 'const NO_STOCK_LINE := "shop has none in stock"' in code
    assert 'const NOT_ENOUGH_MONEY_LINE := "not enough money"' in code
    assert 'const NO_ITEM_LINE := "you do not carry that"' in code
    assert 'const ONLY_STOCK_PREFIX := "the shop has only "' in code
    assert "static func only_stock_line(available: int) -> String:" in code
    assert 'return ONLY_STOCK_PREFIX + str(maxi(0, available)) + " of that"' in code


def test_buy_more_than_stock_uses_only_n_line():
    rules = RULES_CODE.read_text(encoding="utf-8")
    assert "if life.shop_stock < count:" in rules
    assert "return _no_change(name, WorldShop.only_stock_line(life.shop_stock))" in rules
    assert "the shop has only 1 of that" in WORLD_CHECK.read_text(encoding="utf-8")


def test_total_coin_and_unheld_sell_refusals_exist_with_tests():
    rules = RULES_CODE.read_text(encoding="utf-8")
    assert "var price := WorldShop.buy_price(shop_config, item_id) * count" in rules
    assert "if shop.wallet_of(name) < price:" in rules
    assert "return _no_change(name, WorldShop.NOT_ENOUGH_MONEY_LINE)" in rules
    assert "if trade.count_item(name, item_id) < count:" in rules
    assert "return _no_change(name, WorldShop.NO_ITEM_LINE)" in rules
    check = WORLD_CHECK.read_text(encoding="utf-8")
    assert '"buy more than the shop has"' in check
    assert '"buy with less coin than the total"' in check
    assert '"sell an item the player does not carry"' in check


def test_restock_uses_injected_clock_and_runs_on_read():
    shop = SHOP_CODE.read_text(encoding="utf-8")
    rules = RULES_CODE.read_text(encoding="utf-8")
    assert "func restock(stock: int, now: float, table: Dictionary, item_list: Array)" in shop
    assert "Time.get_" not in shop
    assert "OS.get_" not in shop
    assert "Timer" not in shop
    assert "var shop_clock: Callable = Callable()" in rules
    assert "func _shop_sync_restock() -> bool:" in rules
    assert "var restocked := _shop_sync_restock()" in rules
    assert "WorldShop.load_restock(restock_config_path)" in rules


def test_state_file_written_only_when_stock_changes():
    rules = RULES_CODE.read_text(encoding="utf-8")
    assert "if current == _saved_shop_stock:" in rules
    assert "return" in rules
    sync = rules[rules.index("func _shop_sync_restock()"):rules.index("func _shop_guard(")]
    assert "if next == before:" in sync
    assert "_save_shop_state()" in sync
    check = WORLD_CHECK.read_text(encoding="utf-8")
    for name in (
        "func _test_shop_restock_on_read_and_clock()",
        "func _test_shop_restock_caps_at_table_max()",
        "func _test_shop_restock_saves_only_on_change()",
        "func _test_shop_restock_buy_save_reload()",
    ):
        assert name in check


def test_protocol_is_26_and_shop_view_has_restock_wait():
    net = NET_CODE.read_text(encoding="utf-8")
    assert re.search(r"const PROTOCOL_VERSION := 26$", net, re.MULTILINE)
    contract = load_json(CONTRACT)
    text = json.dumps(contract)
    assert "protocol 24" in text
    shop = SHOP_CODE.read_text(encoding="utf-8")
    view = shop[shop.index("static func build_view("):shop.index("## The fixed shopkeeper view")]
    for key in (
        '"currency"',
        '"wallet"',
        '"stock"',
        '"max_stock"',
        '"rows"',
        '"lines"',
        '"text"',
        '"restock_in"',
        '"restock_line"',
    ):
        assert key in view, key
    assert "restock_wait(" in view
    assert "restock_config" not in view
