"""Tests for the fight rules break runner.

Runs scripts/fight_rules_breaks.py on a tiny temporary game folder with a fake
Godot executable. The fake Godot fails when press beats give_ground in the
copied RING_BEATS table and passes with the exact guard pass line after the
file is restored. Tests prove the runner demands the exact failure line,
restores the temp copy, and leaves the source tree unchanged.
"""

import stat
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import fight_rules_breaks

PASS_LINE = "FIGHT RULES GUARD OK: 3 ring choices, 3 beats, positive tick rate, no clock drift"
EXPECTED_TABLE = (
    'const RING_BEATS := {"press": "hold", "hold": "give_ground", "give_ground": "press"}'
)

FAKE_GODOT = """#!/usr/bin/env python3
import sys
from pathlib import Path


def arg(name):
    if name in sys.argv:
        return sys.argv[sys.argv.index(name) + 1]
    return ""


game = Path(arg("--path"))
text = (game / "fight" / "fight.gd").read_text(encoding="utf-8")
line = 1
for index, row in enumerate(text.splitlines(), 1):
    if "const RING_BEATS :=" in row:
        line = index
        break
if '"press": "give_ground"' in text and '"press": "hold"' not in text:
    print(
        f"FIGHT RULES FAIL: game/fight/fight.gd:{line}: "
        "press now beats give_ground, expected press beats hold"
    )
    sys.exit(1)
print(\"FIGHT RULES GUARD OK: 3 ring choices, 3 beats, positive tick rate, no clock drift\")
sys.exit(0)
"""


@pytest.fixture
def mini_repo(tmp_path):
    repo = tmp_path / "repo"
    game = repo / "game"
    (game / "fight").mkdir(parents=True)
    (game / "tests").mkdir(parents=True)
    lines = [""] * 63 + [EXPECTED_TABLE] + ["# end"]
    (game / "fight" / "fight.gd").write_text("\n".join(lines) + "\n", encoding="utf-8")
    (game / "tests" / "fight_rules_guard_check.gd").write_text("# dummy\n", encoding="utf-8")
    godot = tmp_path / "fake_godot.py"
    godot.write_text(FAKE_GODOT, encoding="utf-8")
    godot.chmod(godot.stat().st_mode | stat.S_IEXEC)
    return repo, str(godot)


def test_break_fails_for_right_reason_then_restores_and_passes(mini_repo, tmp_path):
    repo, godot = mini_repo
    original = (repo / "game" / "fight" / "fight.gd").read_bytes()
    lines = []
    results, keep = fight_rules_breaks.run_breaks(
        source_repo=repo,
        godot=godot,
        timeout=30,
        log=lines.append,
    )
    assert keep is None
    assert len(results) == 1
    assert results[0].ok
    assert results[0].break_line == (
        "FIGHT RULES FAIL: game/fight/fight.gd:64: "
        "press now beats give_ground, expected press beats hold"
    )
    assert results[0].restore_line == PASS_LINE
    assert any("FIGHT RULES BREAK OK [beat_flip]" in line for line in lines)
    assert any("FIGHT RULES RESTORE OK [beat_flip]" in line for line in lines)
    assert (repo / "game" / "fight" / "fight.gd").read_bytes() == original


def test_break_cli_lists_and_rejects_bad_ids(mini_repo, tmp_path):
    repo, godot = mini_repo
    listed = subprocess.run(
        [sys.executable, str(ROOT / "scripts" / "fight_rules_breaks.py"), "--list"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert listed.returncode == 0
    assert listed.stdout.strip() == (
        "beat_flip: press now beats give_ground instead of hold in a copy of RING_BEATS"
    )
    bad = subprocess.run(
        [
            sys.executable,
            str(ROOT / "scripts" / "fight_rules_breaks.py"),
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
    real_run = fight_rules_breaks._run_check

    def spy(game_copy, selected_godot, timeout):
        seen.append(game_copy)
        assert game_copy != repo / "game"
        return real_run(game_copy, selected_godot, timeout)

    monkeypatch.setattr(fight_rules_breaks, "_run_check", spy)
    results, _ = fight_rules_breaks.run_breaks(
        source_repo=repo, godot=godot, timeout=30, log=lambda _line: None
    )
    assert results[0].ok
    assert len(seen) == 2
    assert not seen[0].exists()
    assert not any(Path(p).exists() for p in [seen[0].parent])
