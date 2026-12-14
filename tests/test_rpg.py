"""Checks the role-playing data a person edits, without the engine.

game/tests/rpg_check.gd runs the same rules inside Godot. This file needs no
engine, so a typo in a role, an item or a check fails in a second. The rule is
the same in both places: small plain numbers, and placeholder text only.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHARACTERS = ROOT / "game" / "rpg" / "characters.json"
ITEMS = ROOT / "game" / "rpg" / "items.json"
CHAPTER = ROOT / "game" / "chapters" / "chapter_01.json"
CHAPTER_README = ROOT / "game" / "chapters" / "README.md"
PLAYTEST = ROOT / "game" / "chapters" / "PLAYTEST.md"

MARK = "PLACEHOLDER:"
STATS = {"might", "wits", "nerve"}
TARGET_LOW, TARGET_HIGH = 8, 12


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def characters():
    return load(CHARACTERS)


def roles():
    return characters()["roles"]


def items():
    return {item["id"]: item for item in load(ITEMS)["items"]}


def chapter():
    return load(CHAPTER)


def checked_beats():
    return [beat for beat in chapter()["beats"] if "check" in beat]


class TestRoles:
    def test_there_are_four_roles_with_unique_ids(self):
        ids = [role["id"] for role in roles()]
        assert len(ids) == 4
        assert len(ids) == len(set(ids))

    def test_each_role_has_the_three_stats(self):
        for role in roles():
            assert set(role["stats"]) == STATS, role["id"]

    def test_each_role_starts_at_two_three_three(self):
        for role in roles():
            assert sorted(role["stats"].values()) == [2, 3, 3], role["id"]

    def test_no_role_is_best_at_everything(self):
        for role in roles():
            assert not all(value == 3 for value in role["stats"].values()), role["id"]

    def test_every_role_text_is_a_placeholder(self):
        for role in roles():
            assert role["name"].startswith(MARK), role["id"]
            assert role["description"].startswith(MARK), role["id"]


class TestItems:
    def test_three_or_more_items_with_unique_ids(self):
        ids = [item["id"] for item in load(ITEMS)["items"]]
        assert len(ids) >= 3
        assert len(ids) == len(set(ids))

    def test_each_item_gives_a_bonus_or_health(self):
        for item in items().values():
            bonus = item.get("bonus", {})
            health = int(item.get("health", 0))
            has_bonus = bonus.get("stat") in STATS and int(bonus.get("amount", 0)) > 0
            assert has_bonus or health > 0, item["id"]

    def test_a_bonus_is_one_or_two(self):
        for item in items().values():
            amount = int(item.get("bonus", {}).get("amount", 0))
            assert amount in (0, 1, 2), item["id"]

    def test_health_given_back_is_small(self):
        for item in items().values():
            assert 0 <= int(item.get("health", 0)) <= 3, item["id"]

    def test_every_item_text_is_a_placeholder(self):
        for item in items().values():
            assert item["name"].startswith(MARK), item["id"]
            assert item["description"].startswith(MARK), item["id"]


class TestChecks:
    def test_there_is_a_check_in_the_chapter(self):
        assert checked_beats()

    def test_each_check_names_a_stat_and_a_target(self):
        for beat in checked_beats():
            check = beat["check"]
            assert check["stat"] in STATS, beat["id"]
            assert isinstance(check["target"], int), beat["id"]

    def test_each_target_is_eight_to_twelve(self):
        for beat in checked_beats():
            assert TARGET_LOW <= beat["check"]["target"] <= TARGET_HIGH, beat["id"]

    def test_both_ways_continue(self):
        ids = {beat["id"] for beat in chapter()["beats"]}
        for beat in checked_beats():
            for way in ("pass", "fail"):
                step = beat["check"][way]
                assert step == "" or step in ids, f"{beat['id']} {way} goes to {step}"

    def test_a_checked_beat_takes_its_way_on_from_the_check(self):
        for beat in checked_beats():
            assert beat["next"] == "", beat["id"]

    def test_health_costs_are_small_and_a_pass_costs_less(self):
        for beat in checked_beats():
            cost = beat.get("health_cost", {})
            assert 0 <= cost["pass"] < cost["fail"] <= 3, beat["id"]

    def test_a_rest_gives_health_back(self):
        rests = [beat for beat in chapter()["beats"] if "rest" in beat]
        assert rests
        for beat in rests:
            assert 1 <= beat["rest"]["health"] <= 3, beat["id"]

    def test_a_finished_chapter_gives_three_points(self):
        points = [beat.get("experience", 0) for beat in chapter()["beats"]]
        assert sum(points) == 3

    def test_an_item_field_names_a_real_item(self):
        for beat in chapter()["beats"]:
            for holder in [beat, *beat.get("choices", [])]:
                item = holder.get("item", {})
                for key in ("give", "take"):
                    if key in item:
                        assert item[key] in items(), item[key]


class TestDocs:
    def test_the_chapter_readme_lists_the_new_fields(self):
        text = CHAPTER_README.read_text(encoding="utf-8")
        for field in ("check", "health_cost", "rest", "item", "experience"):
            assert field in text, field
        assert "game/rpg" in text

    def test_the_playtest_says_what_a_player_tries(self):
        text = PLAYTEST.read_text(encoding="utf-8")
        for word in ("check", "rest", "item", "experience", "role"):
            assert word in text.lower(), word
        assert "PLACEHOLDER:" in text
