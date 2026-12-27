"""Guards the blocking Load check timing rule.

The load check runs on shared CI runners where wall-clock time varies with host
load. It must keep the same clients and coverage, keep fixed iteration limits
for waits, and measure server tick work as a ratio against a fixed CPU baseline
measured in the same run. A real sustained slowdown must still fail the check.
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
        assert constant(text, "CALIBRATION_ROUNDS") == 1000
        assert constant(text, "CALIBRATION_REFERENCE_MS") == 10.0
        assert constant(text, "TICK_AVG_RATIO_LIMIT") == 8.0
        assert constant(text, "TICK_P95_RATIO_LIMIT") == 16.0
        assert constant(text, "TICK_MAX_RATIO_LIMIT") == 35.0
        assert constant(text, "TOTAL_BUDGET_MS") == 60000.0
        assert constant(text, "TICK_AVG_RATIO_LIMIT") < constant(text, "TICK_P95_RATIO_LIMIT")
        assert constant(text, "TICK_P95_RATIO_LIMIT") < constant(text, "TICK_MAX_RATIO_LIMIT")

    def test_check_fails_on_average_p95_and_spike_ceiling(self):
        text = source()
        assert "var p95_index :=" in text
        assert "tick_p95_ms = float(times[p95_index])" in text
        assert "var avg_budget_ms := calibration_ms * TICK_AVG_RATIO_LIMIT" in text
        assert "var p95_budget_ms := calibration_ms * TICK_P95_RATIO_LIMIT" in text
        assert "var max_budget_ms := calibration_ms * TICK_MAX_RATIO_LIMIT" in text
        assert "if tick_avg_ms > avg_budget_ms:" in text
        assert "if tick_p95_ms > p95_budget_ms:" in text
        assert "if tick_max_ms > max_budget_ms:" in text
        assert '"LOAD TICK ticks="' in text
        assert '" avg_ms="' in text
        assert '" p95_ms="' in text
        assert '" max_ms="' in text
        assert '" calibration_ms="' in text
        assert '"LOAD SCALE calibration_ms="' in text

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

    def test_waits_use_fixed_steps_not_deadlines(self):
        text = source()
        assert "var deadline :=" not in text
        assert "ACCOUNT_WAIT_STEPS" in text
        assert "WALK_WAIT_STEPS" in text
        assert "REST_WAIT_STEPS" in text
        assert "while client.login_result.is_empty() and wait_steps < ACCOUNT_WAIT_STEPS:" in text
        assert "while wait_steps < WALK_WAIT_STEPS:" in text
        assert "while wait_steps < REST_WAIT_STEPS:" in text

    def test_wall_clock_calls_are_reviewed_same_run_measurements(self):
        text = source()
        for line in text.splitlines():
            if "Time.get_ticks" not in line and "OS.get_ticks" not in line:
                continue
            assert "# P58 allowed: " in line, line
            reason = line.split("# P58 allowed: ", 1)[1].strip()
            assert reason, line
            assert "same-run" in reason or "calibrated" in reason, line
        assert "OS.delay_msec(" not in text
        assert "OS.delay_usec(" not in text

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
            "43.055",
            "69.439",
            "93.549",
            "26.589",
            "55.313",
            "93.112",
            "108.167",
        ):
            assert number in doc, number
