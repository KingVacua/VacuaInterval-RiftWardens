"""Checks the skill data: game/rpg/skills.json.

A skill rises by use, from the same tags the method counts. This file checks the
data the game reads. game/tests/skill_check.gd checks the rules themselves.
"""
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SKILLS = ROOT / "game" / "rpg" / "skills.json"
RULES = ROOT / "game" / "rpg" / "skill_rules.json"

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
FIELDS = {"id", "name", "hint", "tag", "body"}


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

    def test_every_skill_uses_the_shared_rules_file(self):
        rules = json.loads(RULES.read_text(encoding="utf-8"))
        assert rules["level_min"] == 1
        assert rules["level_cap"] == 5
        assert rules["uses_per_level"] == 4
        assert rules["bonus_per_level"] == 1
        steps = rules["level_cap"] - rules["level_min"]
        assert len(rules["growth_curve"]) >= steps
        thresholds = []
        total = 0
        for index in range(steps):
            total += rules["uses_per_level"] + rules["growth_curve"][index]
            thresholds.append(total)
        assert thresholds == CAPS[:steps], thresholds
        for entry in entries():
            assert "cap" not in entry, entry["id"]

    def test_ids_are_unique(self):
        ids = [entry["id"] for entry in entries()]
        assert len(ids) == len(set(ids))
