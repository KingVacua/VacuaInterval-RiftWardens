"""Tests for the weapon hardening break runner.

The fake Godot refuses a four-option head slot and passes a five-option head
slot. The runner must require the failure line, a non-zero exit and no OK line,
restore the copied data and leave the source game folder byte-identical.
"""

import json
import stat
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import weapon_breaks

FAKE_GODOT = """#!/usr/bin/env python3
import json
import sys
from pathlib import Path

game = Path(sys.argv[sys.argv.index("--path") + 1])
doc = json.loads((game / "world" / "weapon_parts.json").read_text(encoding="utf-8"))
if len(doc["slots"]["head"]["options"]) != 5:
    print("WEAPON RULE FAIL [slot_option_count] weapon parts slot needs exactly 5 options: head")
    sys.exit(1)
print("WEAPON RULE OK [slot_option_count] every slot has 5 options")
print("WEAPON CHECK OK (20 rules, 5000 weapons)")
sys.exit(0)
"""


@pytest.fixture
def mini_repo(tmp_path):
    repo = tmp_path / "repo"
    game = repo / "game"
    (game / "world").mkdir(parents=True)
    (game / "tests").mkdir(parents=True)
    data = {
        "slots": {
            "head": {"options": [{"id": "h" + str(i)} for i in range(5)]},
        }
    }
    (game / "world" / "weapon_parts.json").write_text(
        json.dumps(data, indent=2) + "\n", encoding="utf-8"
    )
    (game / "tests" / "weapon_hardening_check.gd").write_text("# dummy\n", encoding="utf-8")
    godot = tmp_path / "fake_godot.py"
    godot.write_text(FAKE_GODOT, encoding="utf-8")
    godot.chmod(godot.stat().st_mode | stat.S_IEXEC)
    return repo, str(godot)


def test_break_fails_for_right_reason_then_restores_and_source_is_unchanged(mini_repo):
    repo, godot = mini_repo
    original = (repo / "game" / "world" / "weapon_parts.json").read_bytes()
    lines = []
    result = weapon_breaks.run_break(source_repo=repo, godot=godot, timeout=30, log=lines.append)
    assert result["break_line"].startswith("WEAPON RULE FAIL [")
    assert "exactly 5 options" in result["break_line"]
    assert result["restore_line"].startswith("WEAPON CHECK OK (")
    assert any("WEAPON BREAK OK [bad_slot_count]" in line for line in lines)
    assert any("WEAPON RESTORE OK [bad_slot_count]" in line for line in lines)
    assert (repo / "game" / "world" / "weapon_parts.json").read_bytes() == original


def test_missing_godot_and_missing_check_are_plain_errors(mini_repo, tmp_path):
    repo, _godot = mini_repo
    original = (repo / "game" / "world" / "weapon_parts.json").read_bytes()
    with pytest.raises(weapon_breaks.BreakError) as missing:
        weapon_breaks.run_break(repo, str(tmp_path / "no_godot"), timeout=5)
    assert "Godot executable was not found" in str(missing.value)
    (repo / "game" / "tests" / "weapon_hardening_check.gd").unlink()
    with pytest.raises(weapon_breaks.BreakError) as no_check:
        weapon_breaks.run_break(repo, _godot, timeout=5)
    assert "weapon hardening check is missing" in str(no_check.value)
    assert (repo / "game" / "world" / "weapon_parts.json").read_bytes() == original


def test_cli_reports_success_with_fake_godot(mini_repo):
    repo, godot = mini_repo
    proc = subprocess.run(
        [
            sys.executable,
            str(ROOT / "scripts" / "weapon_breaks.py"),
            "--source",
            str(repo),
            "--godot",
            godot,
            "--timeout",
            "30",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    assert proc.returncode == 0, proc.stderr
    assert "WEAPON BREAK OK [bad_slot_count]" in proc.stdout
    assert "WEAPON RESTORE OK [bad_slot_count]" in proc.stdout
