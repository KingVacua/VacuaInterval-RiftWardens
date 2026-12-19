"""Guards the blocking Load check timing rule.

The load check runs on shared CI runners where one wall-clock tick can pause
for scheduling or filesystem work. It must keep the same clients and coverage,
keep the original 50 ms typical-tick budget for p95, add the 25 ms average
guard, and keep the 150 ms single-tick spike ceiling. A real sustained slowdown
must still fail the check.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOAD_CHECK = ROOT / "game" / "tests" / "load_check.gd"
AUDIT = ROOT / "docs" / "audits" / "load-check-stability.md"


def source() -> str:
    return LOAD_CHECK.read_text(encoding="utf-8")


def constant(text: str, name: str) -> float:
    match = re.search(rf"^const {name} := ([0-9.]+)$", text, re.MULTILINE)
    assert match, name
    return float(match.group(1))


class TestLoadCheckStability:
    def test_guard_bands_are_set_with_measured_proof(self):
        text = source()
        assert constant(text, "LOAD_TICKS") == 64
        assert constant(text, "TICK_BUDGET_MS") == 50.0
        assert constant(text, "TICK_AVG_BUDGET_MS") == 25.0
        assert constant(text, "TICK_SPIKE_CEILING_MS") == 150.0
        assert constant(text, "TICK_AVG_BUDGET_MS") < constant(text, "TICK_BUDGET_MS")
        assert constant(text, "TICK_BUDGET_MS") < constant(text, "TICK_SPIKE_CEILING_MS")

    def test_check_fails_on_average_p95_and_spike_ceiling(self):
        text = source()
        assert "var p95_index :=" in text
        assert "tick_p95_ms = float(times[p95_index])" in text
        assert "if tick_avg_ms > TICK_AVG_BUDGET_MS:" in text
        assert "if tick_p95_ms > TICK_BUDGET_MS:" in text
        assert "if tick_max_ms > TICK_SPIKE_CEILING_MS:" in text
        assert '"LOAD TICK ticks="' in text
        assert '" avg_ms="' in text
        assert '" p95_ms="' in text
        assert '" max_ms="' in text

    def test_same_clients_coverage_and_markers_stay(self):
        text = source()
        for needed in (
            'const SEATED_NAMES := ["Rook", "Wren", "Ash", "Fen"]',
            'const EXTRA_NAMES := ["Gale", "Holt"]',
            "const LOAD_TICKS := 64",
            "LOAD TRADE completed=1 cleared=1",
            "LOAD FIGHT started=1 cleared=1",
            "LOAD BASELINE label=",
            "LOAD FRESH connected=1 clean=1",
            "LOAD TIME total_ms=",
            "LOAD FAIL: ",
            "LOAD OK",
        ):
            assert needed in text, needed

    def test_audit_records_failed_and_rehearsal_numbers(self):
        doc = AUDIT.read_text(encoding="utf-8")
        for number in (
            "88.143",
            "11.779",
            "19.714",
            "10.212",
            "13.052",
            "25 ms",
            "50 ms",
            "150 ms",
        ):
            assert number in doc, number
