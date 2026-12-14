"""Checks the release plan that ties game chapters to book issues.

The rules here match game/progression.gd. The GDScript file is syntax-checked
by the godot workflow; the plan itself is checked here.
"""
import json
from pathlib import Path

PLAN_PATH = Path(__file__).resolve().parent.parent / "game" / "progression.json"
PLAN = json.loads(PLAN_PATH.read_text(encoding="utf-8"))


def unlocked(plan, released):
    """The content that is open when these issue numbers are out."""
    out = []
    for chapter in plan["chapters"]:
        need = int(chapter["requires_issue"])
        if need == 0 or need in released:
            out.extend(chapter["unlocks"])
    return out


def test_plan_has_issues_and_chapters():
    assert PLAN["issues"], "the plan needs at least one issue"
    assert PLAN["chapters"], "the plan needs at least one chapter"


def test_every_issue_number_is_positive_and_unique():
    numbers = [int(i["number"]) for i in PLAN["issues"]]
    assert all(n > 0 for n in numbers)
    assert len(numbers) == len(set(numbers))


def test_every_issue_has_a_released_flag():
    for issue in PLAN["issues"]:
        assert isinstance(issue["released"], bool), issue


def test_chapter_ids_are_unique_and_named():
    ids = [c["id"] for c in PLAN["chapters"]]
    assert all(ids)
    assert len(ids) == len(set(ids))


def test_every_gate_points_at_a_real_issue():
    numbers = {int(i["number"]) for i in PLAN["issues"]}
    for chapter in PLAN["chapters"]:
        need = int(chapter["requires_issue"])
        assert need == 0 or need in numbers, chapter["id"]


def test_every_chapter_opens_something():
    for chapter in PLAN["chapters"]:
        assert chapter["unlocks"], chapter["id"]


def test_no_piece_of_content_is_given_twice():
    seen = []
    for chapter in PLAN["chapters"]:
        seen.extend(chapter["unlocks"])
    assert len(seen) == len(set(seen))


def test_the_prologue_is_open_before_any_issue():
    open_now = unlocked(PLAN, [])
    assert "intro-mission" in open_now
    assert "zone-01" not in open_now


def test_issue_one_opens_the_first_chapter_only():
    open_now = unlocked(PLAN, [1])
    assert "zone-01" in open_now
    assert "zone-02" not in open_now


def test_content_only_grows_as_issues_come_out():
    numbers = sorted(int(i["number"]) for i in PLAN["issues"])
    seen = unlocked(PLAN, [])
    for count in range(len(numbers) + 1):
        more = unlocked(PLAN, numbers[:count])
        assert set(seen) <= set(more), f"{count} released issues removed content"
        seen = more
    assert len(seen) == sum(len(c["unlocks"]) for c in PLAN["chapters"])
