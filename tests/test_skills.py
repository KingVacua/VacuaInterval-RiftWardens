"""Checks the skill data: game/rpg/skills.json.

A skill rises by use, from the same tags the method counts. This file checks the
data the game reads. game/tests/skill_check.gd checks the rules themselves.
"""
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SKILLS = ROOT / "game" / "rpg" / "skills.json"

MARK = "PLACEHOLDER:"
IDS = {
    "run",
    "climb",
    "carry",
    "fight hand to hand",
    "shoot",
    "drive",
    "repair",
    "first aid",
    "study",
    "notice",
    "talk",
    "trade",
}
BODIES = {"body", "hands", "head", "voice", "odd"}
TAGS = {"sneak", "talk", "strike", "tend", "study", "carry", "wait", "take"}
CAPS = [4, 10, 20, 35, 60]
FIELDS = {"id", "name", "hint", "tag", "body", "cap"}


def load():
    return json.loads(SKILLS.read_text(encoding="utf-8"))


def entries():
    return load()["skills"]


class TestSkills:
    def test_it_has_the_twelve_skills(self):
        assert len(entries()) == 12
        assert {entry["id"] for entry in entries()} == IDS

    def test_every_entry_has_all_its_fields(self):
        for entry in entries():
            assert FIELDS <= set(entry), entry["id"]

    def test_every_name_and_hint_is_a_placeholder(self):
        for entry in entries():
            assert entry["name"].startswith(MARK), entry["id"]
            assert entry["hint"].startswith(MARK), entry["id"]

    def test_every_body_has_two_or_three_skills(self):
        counts = Counter(entry["body"] for entry in entries())
        assert set(counts) <= BODIES
        for body, count in counts.items():
            assert 2 <= count <= 3, body

    def test_every_tag_is_one_the_method_counts(self):
        for entry in entries():
            assert entry["tag"] in TAGS, entry["id"]

    def test_every_cap_is_the_same_five_levels(self):
        for entry in entries():
            assert entry["cap"] == CAPS, entry["id"]

    def test_ids_are_unique(self):
        ids = [entry["id"] for entry in entries()]
        assert len(ids) == len(set(ids))
