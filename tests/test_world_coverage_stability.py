"""Guards the blocking World coverage determinism and timing rule.

The world coverage check drives a real server on a shared CI runner. It must
run 20 isolated passes in one process, compare the first differing field, keep
the original 50 ms tick target as p95, keep the 25 ms average guard and the
150 ms single-tick spike ceiling, and never return to a single wall-clock max.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHECK = ROOT / "game" / "tests" / "world_coverage_check.gd"
BASE = ROOT / "game" / "tests" / "world_coverage_base.gd"
DOC = ROOT / "docs" / "WORLD-COVERAGE.md"
WORKFLOW = ROOT / ".github" / "workflows" / "godot.yml"
AUDIT = ROOT / "docs" / "audits" / "world-coverage-hardening.md"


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


def source() -> str:
    return CHECK.read_text(encoding="utf-8") + BASE.read_text(encoding="utf-8")


def constant(text: str, name: str) -> float:
    match = re.search(rf"^const {name} := ([0-9.]+)$", text, re.MULTILINE)
    assert match, name
    return float(match.group(1))


class TestWorldCoverageStability:
    def test_repeat_runner_and_first_difference_failure(self):
        text = source()
        assert constant(text, "REPEAT_RUNS") == 20
        assert 'print("WORLD COVERAGE REPEAT OK (" + str(REPEAT_RUNS) + " runs, same result)")' in text
        assert "WORLD COVERAGE REPEAT FAIL run=" in text
        assert "first_differing_field=" in text
        assert "func _first_difference(" in text
        assert "quit(1)" in text

    def test_guard_bands_are_set_with_measured_proof(self):
        text = source()
        assert constant(text, "TICK_BUDGET_MS") == 50.0
        assert constant(text, "TICK_AVG_BUDGET_MS") == 25.0
        assert constant(text, "TICK_SPIKE_CEILING_MS") == 150.0
        assert constant(text, "TOTAL_BUDGET_MS") == 60000
        assert constant(text, "TICK_AVG_BUDGET_MS") < constant(text, "TICK_BUDGET_MS")
        assert constant(text, "TICK_BUDGET_MS") < constant(text, "TICK_SPIKE_CEILING_MS")
        assert "if avg > TICK_AVG_BUDGET_MS:" in text
        assert "if tick_p95_ms > TICK_BUDGET_MS:" in text
        assert "if tick_max_ms > TICK_SPIKE_CEILING_MS:" in text
        assert '"WORLD COVERAGE TICK ticks="' in text
        assert '" p95_ms="' in text
        assert '" max_ms="' in text

    def test_nondeterministic_sources_are_isolated(self):
        text = source()
        for needed in (
            "const FIXED_NOW := 1000.0",
            "const STEP_CENTIS := 15",
            "const COMMAND_CENTIS := 10",
            "const MEET_FIGHT_SEED := 2",
            "world.set_process(false)",
            "client.set_process(false)",
            "world.offload_hashing = false",
            "world.accounts.now_override = FIXED_NOW",
            "PathFinder.find(map, from, to)",
            "func _temp_base(",
            "OS.get_process_id()",
        ):
            assert needed in text, needed
        assert "await create_timer" not in text
        assert "PathFinder.find(map, _tile_of_view()" not in text
        assert "PathFinder.find(map, here, tile)" not in text

    def test_doc_has_coverage_sources_and_repeat_line(self):
        doc = DOC.read_text(encoding="utf-8")
        for needed in (
            "WORLD COVERAGE REPEAT OK (20 runs, same result)",
            "70.855",
            "25 ms",
            "50 ms",
            "150 ms",
            "9,151",
            "Time of day / system clock",
            "Frame timing / awaits",
            "Random numbers",
            "Unordered dictionary / array order",
            "Filesystem order",
            "Locale",
            "Float equality",
            "Shared temp path",
            "Work past a time limit",
            "Wall-clock single-tick max",
        ):
            assert needed in doc, needed

    def test_world_coverage_job_shape_is_guarded(self):
        text = WORKFLOW.read_text(encoding="utf-8")
        assert "  pull_request:" in text
        block = job_block(text, "world-coverage")
        timeout_match = re.search(r"^    timeout-minutes: (\d+)$", block, re.MULTILINE)
        assert timeout_match, "world-coverage job has no timeout-minutes"
        timeout_minutes = int(timeout_match.group(1))
        check_budget_seconds = constant(source(), "TOTAL_BUDGET_MS") / 1000.0
        assert timeout_minutes * 60 > check_budget_seconds
        assert timeout_minutes >= 15
        assert "if:" not in block
        assert "continue-on-error: true" not in block
        assert "play_through_check.gd" not in block
        assert "play_breaks.py" not in block
        assert "world_coverage_check.gd" in block
        assert 'if [ "$code" -ne 0 ]' in block
        assert 'grep -q "WORLD COVERAGE OK"' in block
        assert 'grep -q "WORLD COVERAGE REPEAT OK (20 runs, same result)"' in block

    def test_hardening_audit_and_docs_record_attacks_and_job_shape(self):
        audit = AUDIT.read_text(encoding="utf-8")
        for needed in (
            "WORLD COVERAGE REPEAT OK (20 runs, same result)",
            "WORLD COVERAGE FAIL: res://world/creatures.json: file is missing",
            "WORLD COVERAGE FAIL: res://world/maps/mill_yard.txt: map is empty or too large",
            "WORLD COVERAGE FAIL: res://world/areas.json: area town exit 19,29 leads to no area: nowhere",
            (
                "WORLD COVERAGE FAIL: res://world/areas.json: area wild spawn kind has no entry in "
                "res://world/creatures.json: ghost creature"
            ),
            "temp folder cannot be created or written",
            "WORLD COVERAGE FAIL: gather day event is not active at day 5 10:30",
            "timeout-minutes: 15",
            "CI-2",
        ):
            assert needed in audit, needed
        doc = DOC.read_text(encoding="utf-8")
        for needed in (
            "WORLD_COVERAGE_TEMP_ROOT",
            "MAX_TICKS_PER_RUN",
            "WORLD COVERAGE FAIL: <file>: <problem>",
            "test_world_coverage_job_shape_is_guarded",
            "scripts/world_coverage_attacks.py",
            "scripts/world_coverage_breaks.py",
        ):
            assert needed in doc, needed
