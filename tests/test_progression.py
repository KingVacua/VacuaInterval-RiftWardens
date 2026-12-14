"""Checks the rules of the release plan, not the names inside it.

The rule is the contract: a chapter with requires_issue 0 is always open, and a
chapter with requires_issue N opens when issue N is released. game/progression.gd
runs the same rule in the game.

These tests build their own small plans, so renaming a zone or a chapter id does
not break them. The real plan is checked only for shape and for the rule.
"""
import json
from pathlib import Path

PLAN_PATH = Path(__file__).resolve().parent.parent / "game" / "progression.json"
PLAN = json.loads(PLAN_PATH.read_text(encoding="utf-8"))


def open_chapters(plan, released):
    """The rule, written once: gate 0 is open, gate N needs issue N out.

    A chapter with no gate key counts as gate 0, the same as a chapter with
    "requires_issue": 0. game/progression.gd reads the key the same way.
    """
    return [
        chapter["id"]
        for chapter in plan["chapters"]
        if int(chapter.get("requires_issue", 0)) == 0
        or int(chapter.get("requires_issue", 0)) in released
    ]


def unlocked(plan, released):
    out = []
    for chapter in plan["chapters"]:
        if chapter["id"] in open_chapters(plan, released):
            out.extend(chapter["unlocks"])
    return out


def sample(gates, flags=None):
    """A plan with one chapter per gate. Ids and content are made up here."""
    flags = flags or {}
    numbers = sorted({g for g in gates if g > 0})
    return {
        "issues": [{"number": n, "released": flags.get(n, False)} for n in numbers],
        "chapters": [
            {"id": "ch" + str(g), "requires_issue": g, "unlocks": ["c" + str(g)]}
            for g in gates
        ],
    }


class TestRule:
    def test_gate_zero_is_open_with_nothing_released(self):
        plan = sample([0, 1, 2])
        assert open_chapters(plan, []) == ["ch0"]

    def test_gate_opens_with_its_own_issue(self):
        plan = sample([0, 1, 2])
        assert open_chapters(plan, [1]) == ["ch0", "ch1"]

    def test_a_later_issue_does_not_open_an_earlier_chapter(self):
        plan = sample([0, 1, 2])
        assert open_chapters(plan, [2]) == ["ch0", "ch2"]

    def test_two_issues_open_two_chapters(self):
        plan = sample([0, 1, 2])
        assert open_chapters(plan, [1, 2]) == ["ch0", "ch1", "ch2"]

    def test_missing_gate_key_counts_as_always_open(self):
        plan = {"issues": [], "chapters": [{"id": "x", "unlocks": ["y"]}]}
        assert open_chapters(plan, []) == ["x"]

    def test_releasing_never_closes_a_chapter(self):
        plan = sample([0, 1, 2, 3])
        # Releasing only ever adds an issue, so each step keeps the last step's
        # releases. Steps that drop an issue are not a state the game can reach.
        order = [[], [1], [1, 2], [1, 2, 3]]
        seen = open_chapters(plan, [])
        for released in order:
            now = open_chapters(plan, released)
            assert set(seen) <= set(now), released
            seen = now

    def test_released_flags_drive_the_open_list(self):
        plan = sample([0, 1, 2], flags={2: True})
        out = open_chapters(plan, [i["number"] for i in plan["issues"] if i["released"]])
        assert out == ["ch0", "ch2"]


class TestRealPlan:
    def test_it_has_issues_and_chapters(self):
        assert PLAN["issues"]
        assert PLAN["chapters"]

    def test_issue_numbers_are_positive_and_unique(self):
        numbers = [int(i["number"]) for i in PLAN["issues"]]
        assert all(n > 0 for n in numbers)
        assert len(numbers) == len(set(numbers))

    def test_every_issue_has_a_released_flag(self):
        for issue in PLAN["issues"]:
            assert isinstance(issue["released"], bool), issue

    def test_chapter_ids_are_unique(self):
        ids = [c["id"] for c in PLAN["chapters"]]
        assert all(ids)
        assert len(ids) == len(set(ids))

    def test_every_gate_points_at_a_real_issue(self):
        numbers = {int(i["number"]) for i in PLAN["issues"]}
        for chapter in PLAN["chapters"]:
            need = int(chapter["requires_issue"])
            assert need == 0 or need in numbers, chapter["id"]

    def test_every_chapter_opens_something(self):
        for chapter in PLAN["chapters"]:
            assert chapter["unlocks"], chapter["id"]

    def test_no_content_is_given_twice(self):
        seen = []
        for chapter in PLAN["chapters"]:
            seen.extend(chapter["unlocks"])
        assert len(seen) == len(set(seen))

    def test_the_first_gate_is_a_prologue_or_issue_one(self):
        first = min(int(c["requires_issue"]) for c in PLAN["chapters"])
        assert first == 0, "the plan needs one chapter open with nothing released"

    def test_every_issue_opens_something_when_released(self):
        for number in sorted(int(i["number"]) for i in PLAN["issues"]):
            chapters = [c for c in PLAN["chapters"] if int(c["requires_issue"]) == number]
            assert chapters, f"issue {number} opens nothing"

    def test_all_issues_released_opens_the_whole_plan(self):
        numbers = [int(i["number"]) for i in PLAN["issues"]]
        assert open_chapters(PLAN, numbers) == [c["id"] for c in PLAN["chapters"]]

    def test_no_issue_released_opens_only_the_prologue(self):
        out = open_chapters(PLAN, [])
        assert out == [c["id"] for c in PLAN["chapters"] if int(c["requires_issue"]) == 0]
