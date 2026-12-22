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
