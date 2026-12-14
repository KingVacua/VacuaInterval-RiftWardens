"""Checks the method data: game/rpg/traits.json and game/rpg/rituals.json.

The method is the design in trait-method.md. A character is not built from a
menu: acts, dice, conditions, discoveries, rituals and costly choices add weight,
and the weight decides what is offered. This file checks the data those offers
read. game/tests/method_check.gd checks the rules themselves.
"""
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TRAITS = ROOT / "game" / "rpg" / "traits.json"
RITUALS = ROOT / "game" / "rpg" / "rituals.json"

MARK = "PLACEHOLDER:"
KINDS = {"talent", "trait", "characteristic", "mark", "bond"}
SOURCES = {
    "behaviour",
    "chance",
    "happenstance",
    "discovery",
    "ritual",
    "decision",
}
TAGS = {"sneak", "talk", "strike", "tend", "study", "carry", "wait", "take"}
CONDITIONS = {
    "low_health",
    "no_items",
    "three_items",
    "alone",
    "first_to_act",
    "last_to_act",
    "after_rest",
    "without_rest",
}
FIELDS = {"id", "kind", "name", "hint", "source", "weight", "cost", "conflicts"}


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def entries():
    return load(TRAITS)["traits"]


def rituals():
    return load(RITUALS)["rituals"]


def by_id():
    return {entry["id"]: entry for entry in entries()}


class TestTraits:
    def test_it_has_at_least_twelve_entries_in_five_kinds(self):
        counts = Counter(entry["kind"] for entry in entries())
        assert set(counts) <= KINDS
        assert counts["talent"] >= 3
        assert counts["trait"] >= 4
        assert counts["characteristic"] >= 3
        assert counts["mark"] >= 2
        assert sum(counts.values()) >= 12

    def test_every_entry_has_the_section_nine_fields(self):
        for entry in entries():
            assert FIELDS <= set(entry), entry["id"]
            assert entry["kind"] in KINDS, entry["id"]
            assert entry["source"] in SOURCES, entry["id"]
            assert isinstance(entry["weight"], int) and entry["weight"] >= 0
            assert isinstance(entry["cost"], dict), entry["id"]
            assert isinstance(entry["conflicts"], list), entry["id"]
            if entry["source"] == "discovery":
                continue
            assert entry.get("tag") in TAGS or entry.get("condition") in CONDITIONS, entry["id"]

    def test_every_name_and_hint_is_a_placeholder(self):
        for entry in entries():
            assert entry["name"].startswith(MARK), entry["id"]
            assert entry["hint"].startswith(MARK), entry["id"]

    def test_ids_are_unique(self):
        ids = [entry["id"] for entry in entries()]
        assert len(ids) == len(set(ids))

    def test_conflicts_are_symmetric(self):
        table = by_id()
        for entry in entries():
            for other in entry["conflicts"]:
                assert other in table, entry["id"]
                assert entry["id"] in table[other]["conflicts"], (entry["id"], other)

    def test_every_mark_has_a_paired_talent(self):
        table = by_id()
        for entry in entries():
            if entry["kind"] != "mark":
                continue
            pair = entry.get("pairs_with", "")
            assert pair in table, entry["id"]
            assert table[pair]["kind"] == "talent", entry["id"]

    def test_the_tag_hints_are_placeholders(self):
        hints = load(TRAITS)["hints"]
        for tag in TAGS:
            assert tag in hints, tag
            assert hints[tag].startswith(MARK), tag


class TestRituals:
    def test_every_ritual_has_a_gift_at_three_and_a_mark_at_six(self):
        table = by_id()
        for ritual in rituals():
            assert ritual["gift_at"] == 3, ritual["id"]
            assert ritual["mark_at"] == 6, ritual["id"]
            assert ritual["gift"] in table, ritual["id"]
            assert ritual["mark"] in table, ritual["id"]
            assert table[ritual["mark"]]["kind"] == "mark", ritual["id"]

    def test_every_ritual_costs_something(self):
        for ritual in rituals():
            cost = ritual["act"]["cost"]
            assert cost.get("health", 0) > 0 or cost.get("item"), ritual["id"]

    def test_every_ritual_name_and_hint_is_a_placeholder(self):
        for ritual in rituals():
            assert ritual["name"].startswith(MARK), ritual["id"]
            assert ritual["hint"].startswith(MARK), ritual["id"]
