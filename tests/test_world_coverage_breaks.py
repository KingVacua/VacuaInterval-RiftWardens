"""Tests for the world coverage break runner.

Runs scripts/world_coverage_breaks.py on a tiny temporary game folder with a
fake Godot executable. The fake Godot fails while the gather day event window
is moved off day 5 and passes with the exact repeat line after the file is
restored. Tests prove the runner demands the right failure line, restores the
temp copy, and leaves the source tree unchanged.
"""

import json
import stat
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import world_coverage_breaks

FAKE_GODOT = """#!/usr/bin/env python3
import json
import sys
from pathlib import Path


def arg(name):
    if name in sys.argv:
        return sys.argv[sys.argv.index(name) + 1]
    return ""


game = Path(arg("--path"))
doc = json.loads((game / "world" / "events.json").read_text(encoding="utf-8"))
moved = False
for event in doc.get("events", []):
    if event.get("id") == "PLACEHOLDER gather day":
        for window in event.get("windows", []):
            if window.get("type") == "one_off" and window.get("day") != 5:
                moved = True
if moved:
    print("WORLD COVERAGE FAIL: gather day event is not active at day 5 10:30")
    print("WORLD COVERAGE FAIL covered=0/1 unreached=1 orphans=0 failures=1")
    sys.exit(1)
print("WORLD COVERAGE OK")
print("WORLD COVERAGE REPEAT OK (20 runs, same result)")
sys.exit(0)
"""


@pytest.fixture
def mini_repo(tmp_path):
    repo = tmp_path / "repo"
    game = repo / "game"
    (game / "world").mkdir(parents=True)
    (game / "tests").mkdir(parents=True)
    (game / "world" / "events.json").write_text(
        json.dumps(
            {
                "events": [
                    {
                        "id": "PLACEHOLDER gather day",
                        "windows": [{"type": "one_off", "day": 5, "start": "10:00"}],
                    }
                ]
            },
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    (game / "tests" / "world_coverage_check.gd").write_text("# dummy\n", encoding="utf-8")
    godot = tmp_path / "fake_godot.py"
    godot.write_text(FAKE_GODOT, encoding="utf-8")
    godot.chmod(godot.stat().st_mode | stat.S_IEXEC)
    return repo, str(godot)


def test_break_fails_for_right_reason_then_restores_and_passes(mini_repo, tmp_path):
    repo, godot = mini_repo
    original = (repo / "game" / "world" / "events.json").read_bytes()
    lines = []
    results, keep = world_coverage_breaks.run_breaks(
        source_repo=repo,
        godot=godot,
        timeout=30,
        log=lines.append,
    )
    assert keep is None
    assert len(results) == 1
    assert results[0].ok
    assert results[0].break_line == (
        "WORLD COVERAGE FAIL: gather day event is not active at day 5 10:30"
    )
    assert "WORLD COVERAGE OK / WORLD COVERAGE REPEAT OK (20 runs, same result)" == (
        results[0].restore_line
    )
    assert any("WORLD COVERAGE BREAK OK [event_window_closed]" in line for line in lines)
    assert any("WORLD COVERAGE RESTORE OK [event_window_closed]" in line for line in lines)
    assert (repo / "game" / "world" / "events.json").read_bytes() == original


def test_break_cli_lists_and_rejects_bad_ids(mini_repo, tmp_path):
    repo, godot = mini_repo
    listed = subprocess.run(
        [sys.executable, str(ROOT / "scripts" / "world_coverage_breaks.py"), "--list"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert listed.returncode == 0
    assert listed.stdout.strip() == (
        "event_window_closed: gather day event is moved off day 5 so its one real coverage item is missed"
    )
    bad = subprocess.run(
        [
            sys.executable,
            str(ROOT / "scripts" / "world_coverage_breaks.py"),
            "--source",
            str(repo),
            "--godot",
            godot,
            "--only",
            "nope",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    assert bad.returncode == 2
    assert bad.stderr.strip() == "Error: unknown break id"
    assert "Traceback" not in bad.stderr


def test_break_runner_temp_copy_is_cleaned(mini_repo, tmp_path, monkeypatch):
    repo, godot = mini_repo
    seen = []
    real_run = world_coverage_breaks._run_check

    def spy(game_copy, selected_godot, timeout):
        seen.append(game_copy)
        assert game_copy != repo / "game"
        return real_run(game_copy, selected_godot, timeout)

    monkeypatch.setattr(world_coverage_breaks, "_run_check", spy)
    results, _ = world_coverage_breaks.run_breaks(
        source_repo=repo, godot=godot, timeout=30, log=lambda _line: None
    )
    assert results[0].ok
    assert len(seen) == 2
    assert not seen[0].exists()
    assert not any(Path(p).exists() for p in [seen[0].parent])
