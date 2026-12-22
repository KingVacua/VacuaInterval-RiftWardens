"""Guards the Unacceptable Online ring rules and fight clock guard.

The headless guard must check the ring choices, the beats table, the triangle
direction, the tick rate type and the fixed tick accumulator over a long run.
The blocking fight-rules job must stay in the godot workflow with a safe
timeout, run the guard script headless, and fail on any guard failure.
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GUARD = ROOT / "game" / "tests" / "fight_rules_guard_check.gd"
WORKFLOW = ROOT / ".github" / "workflows" / "godot.yml"
DOC = ROOT / "docs" / "FIGHT-RULES-GUARD.md"
README = ROOT / "README.md"
CI_CAUSES = ROOT / "plans" / "knowledge" / "ci-causes.md"
PASS_LINE = "FIGHT RULES GUARD OK: 3 ring choices, 3 beats, positive tick rate, no clock drift"
BREAK_FAIL_LINE = (
    "FIGHT RULES FAIL: game/fight/fight.gd:64: press now beats give_ground, expected press beats hold"
)


def job_block(text: str, name: str) -> str:
    lines = text.splitlines()
    start = None
    for index, line in enumerate(lines):
        if line == f"  {name}:":
            start = index
            break
    assert start is not None, name
    block = []
    for line in lines[start + 1 :]:
        if line.startswith("  ") and not line.startswith("   ") and line.strip():
            break
        block.append(line)
    return "\n".join(block)


class TestFightRulesGuard:
    def test_guard_checks_every_ring_and_clock_invariant(self):
        text = GUARD.read_text(encoding="utf-8")
        for needed in (
            'const EXPECTED_CHOICES := ["press", "hold", "give_ground"]',
            'const EXPECTED_BEATS := {"press": "hold", "hold": "give_ground", "give_ground": "press"}',
            "RING_CHOICES lists ",
            "RING_BEATS is missing ",
            "beats itself",
            "now beats ",
            "ring_winner(",
            "FIGHT_TICK_RATE_HZ must be a positive integer",
            "fight clock drift over ",
            "fight clock drift after ",
            "tick accumulator left ",
            "FIGHT RULES FAIL: ",
            "FIGHT RULES GUARD OK: 3 ring choices, 3 beats, positive tick rate, no clock drift",
            "await process_frame",
            "quit(1)",
        ):
            assert needed in text, needed
        assert "RING_RULE text is" in text
        assert "Odds" in text and "WorldRules" in text

    def test_fight_rules_job_shape_is_guarded(self):
        text = WORKFLOW.read_text(encoding="utf-8")
        assert "  pull_request:" in text
        block = job_block(text, "fight-rules")
        timeout_match = re.search(r"^    timeout-minutes: (\d+)$", block, re.MULTILINE)
        assert timeout_match, "fight-rules job has no timeout-minutes"
        timeout_minutes = int(timeout_match.group(1))
        assert timeout_minutes >= 10
        assert "container: barichello/godot-ci:4.4" in block
        assert "if:" not in block
        assert "continue-on-error: true" not in block
        assert "fight_rules_guard_check.gd" in block
        assert 'if [ "$code" -ne 0 ]' in block
        assert 'grep -q "FIGHT RULES GUARD OK"' in block
        assert 'grep -E "SCRIPT ERROR|Parse Error|^ERROR:"' in block
        assert "play_through_check.gd" not in block
        assert "play_breaks.py" not in block
        assert "world_coverage" not in block
        assert "Fight rules guard (blocking)" in block

    def test_guard_doc_readme_and_ci_causes_match(self):
        doc = DOC.read_text(encoding="utf-8")
        for needed in (
            "Unacceptable Online",
            "press beats hold",
            "hold beats give_ground",
            "give_ground beats press",
            "RING_CHOICES",
            "RING_BEATS",
            "FIGHT_TICK_RATE_HZ",
            "game/tests/fight_rules_guard_check.gd",
            "godot --headless --path game --script res://tests/fight_rules_guard_check.gd",
            "scripts/fight_rules_breaks.py",
            "tests/test_fight_rules_guard.py",
            "tests/test_fight_rules_breaks.py",
            PASS_LINE,
            BREAK_FAIL_LINE,
            "FIGHT RULES BREAK OK [beat_flip]",
            "FIGHT RULES RESTORE OK [beat_flip]",
            "ALL FIGHT RULES BREAKS OK: 1 of 1",
            "beat_flip",
        ):
            assert needed in doc, needed
        readme = README.read_text(encoding="utf-8")
        assert "docs/FIGHT-RULES-GUARD.md" in readme
        causes = CI_CAUSES.read_text(encoding="utf-8")
        assert "## Fight rules guard" in causes
        assert "FR-1" in causes
        assert "RING_BEATS" in causes
        assert "FIGHT_TICK_RATE_HZ" in causes
        assert "fight-rules" in causes
        assert "scripts/fight_rules_breaks.py" in causes
