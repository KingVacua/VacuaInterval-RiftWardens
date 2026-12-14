"""Checks the chapter files a person edits, without the engine.

game/tests/chapter_check.gd runs the same chapter inside Godot. This file needs
no engine, so a typo in the data fails in a second. The rule is the same in both
places: a chapter is structure, and its text is a placeholder or canon, never
something written here.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHAPTER = ROOT / "game" / "chapters" / "chapter_01.json"
CHAPTER_README = ROOT / "game" / "chapters" / "README.md"
PLAYTEST = ROOT / "game" / "chapters" / "PLAYTEST.md"
PLAN = ROOT / "game" / "progression.json"
OPEN_PLAN = ROOT / "game" / "tests" / "fixtures" / "plan_issue_1_open.json"

SHOTS = ROOT / "game" / "shots"
SHOT_NAMES = [
    "chapter-list-locked.png",
    "chapter-list-open.png",
    "chapter-runner-text.png",
    "chapter-runner-choice.png",
    "offer.png",
    "reflection.png",
]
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
PNG = b"\x89PNG\r\n\x1a\n"

MARK = "PLACEHOLDER:"
KINDS = {"text", "choice", "combat", "rest"}


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def chapter():
    return load(CHAPTER)


def every_text(data):
    """Every string the player reads, in the order it appears."""
    yield data["title"]
    for beat in data["beats"]:
        yield beat["text"]
        for choice in beat.get("choices", []):
            yield choice["text"]


def ways_on(beat):
    yield beat["next"]
    for choice in beat.get("choices", []):
        yield choice["next"]


class TestChapter:
    def test_it_names_an_id_an_issue_and_a_title(self):
        data = chapter()
        assert data["id"] == "chapter-01"
        assert isinstance(data["issue"], int) and data["issue"] > 0

    def test_it_has_beats(self):
        assert chapter()["beats"]

    def test_every_beat_has_a_kind_text_and_a_way_on(self):
        for beat in chapter()["beats"]:
            assert beat["id"], beat
            assert beat["kind"] in KINDS, beat["id"]
            assert beat["text"].strip(), beat["id"]
            assert isinstance(beat["next"], str), beat["id"]

    def test_a_choice_names_its_way_on_itself(self):
        for beat in chapter()["beats"]:
            if beat["kind"] != "choice":
                continue
            assert beat["next"] == "", f"{beat['id']} takes its way on from each choice"
            assert beat.get("choices"), beat["id"]
            for choice in beat["choices"]:
                assert choice["text"].strip(), beat["id"]
                assert isinstance(choice["next"], str), beat["id"]

    def test_beat_ids_are_unique(self):
        ids = [beat["id"] for beat in chapter()["beats"]]
        assert len(ids) == len(set(ids))

    def test_no_way_on_points_nowhere(self):
        data = chapter()
        ids = {beat["id"] for beat in data["beats"]}
        for beat in data["beats"]:
            for step in ways_on(beat):
                assert step == "" or step in ids, f"{beat['id']} goes to {step}"
        assert data["start"] in ids

    def test_the_text_is_marked_by_its_status(self):
        data = chapter()
        assert data["text_status"] in {"placeholder", "canon"}
        marked = data["text_status"] == "placeholder"
        for text in every_text(data):
            assert text.startswith(MARK) == marked, text

    def test_every_kind_of_beat_is_reached(self):
        data = chapter()
        reached = {beat["kind"] for beat in data["beats"]}
        assert reached == KINDS


class TestGate:
    def test_the_real_plan_keeps_issue_one_closed(self):
        plan = load(PLAN)
        issue = next(i for i in plan["issues"] if i["number"] == 1)
        assert issue["released"] is False

    def test_the_open_copy_changes_issue_one_only(self):
        real = load(PLAN)
        copy = load(OPEN_PLAN)
        copy.pop("fixture", None)
        for issue in copy["issues"]:
            if issue["number"] == 1:
                assert issue["released"] is True
                issue["released"] = False
        assert copy == real

    def test_the_chapter_and_the_plan_agree_on_the_gate(self):
        data = chapter()
        plan = load(PLAN)
        numbers = {int(issue["number"]) for issue in plan["issues"]}
        assert data["issue"] in numbers
        gated = next(c for c in plan["chapters"] if c["id"] == data["id"])
        assert int(gated["requires_issue"]) == data["issue"]


class TestPictures:
    """The six pictures PLAYTEST.md shows. A later change must not delete them."""

    def test_the_six_pictures_are_there_and_not_empty(self):
        for name in SHOT_NAMES:
            path = SHOTS / name
            assert path.is_file(), name
            assert path.stat().st_size > 1024, name

    def test_they_are_png_and_stay_small(self):
        for name in SHOT_NAMES:
            data = (SHOTS / name).read_bytes()
            assert data[:8] == PNG, name
            assert len(data) < 300 * 1024, name

    def test_the_playtest_page_shows_them(self):
        text = PLAYTEST.read_text(encoding="utf-8")
        for name in SHOT_NAMES:
            assert "../shots/" + name in text, name

    def test_the_method_fields_are_well_formed(self):
        data = chapter()
        traits = load(ROOT / "game" / "rpg" / "traits.json")
        rituals = load(ROOT / "game" / "rpg" / "rituals.json")
        known = {entry["id"] for entry in traits["traits"]}
        known |= {entry["id"] for entry in rituals["rituals"]}
        for beat in data["beats"]:
            for tag in beat.get("tags", []):
                assert tag in TAGS, tag
            gate = beat.get("condition_offer")
            if isinstance(gate, str):
                assert gate in CONDITIONS, gate
            else:
                assert gate is None or isinstance(gate, bool), gate
            for choice in beat.get("choices", []):
                for tag in choice.get("tags", []):
                    assert tag in TAGS, tag
                assert isinstance(choice.get("costly", False), bool)
            if "discovery" in beat:
                found = beat["discovery"]
                assert found["id"], beat["id"]
                assert found["grants"] in known, found["grants"]
                assert found["hint"].startswith(MARK), beat["id"]


class TestDocs:
    def test_the_chapter_readme_states_the_canon_rule(self):
        text = CHAPTER_README.read_text(encoding="utf-8")
        assert "KingVacua/VacuaInterval-Canon" in text
        assert MARK in text
        assert "never" in text

    def test_the_playtest_guide_says_how_to_start_and_what_to_replace(self):
        text = PLAYTEST.read_text(encoding="utf-8")
        assert "chapter_list.tscn" in text
        assert "--plan=" in text
        for beat in chapter()["beats"]:
            assert beat["id"] in text, beat["id"]
