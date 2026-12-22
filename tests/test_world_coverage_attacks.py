"""Tests for the world coverage attack runner.

Runs scripts/world_coverage_attacks.py on a tiny temporary game folder with a
fake Godot executable. The fake Godot passes when the marker file is clean,
refuses with one plain line when the marker names a bad input, and the runner
must accept only the expected pass or one-line refusal. The generated attacks
are also checked for their unique ids and mutation targets.
"""

import stat
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import world_coverage_attacks

FAKE_GODOT = """#!/usr/bin/env python3
import sys
from pathlib import Path


def arg(name):
    if name in sys.argv:
        return sys.argv[sys.argv.index(name) + 1]
    return ""


game = Path(arg("--path"))
marker = (game / "world" / "marker.txt").read_text(encoding="utf-8").strip()
if marker == "bad":
    print("WORLD COVERAGE FAIL: res://world/creatures.json: file is missing")
    sys.exit(1)
if marker == "wrong":
    print("WORLD COVERAGE FAIL: something else")
    sys.exit(1)
if marker == "two":
    print("WORLD COVERAGE FAIL: one")
    print("WORLD COVERAGE FAIL: two")
    sys.exit(1)
if marker == "hang":
    import time
    time.sleep(5)
    sys.exit(0)
print("WORLD COVERAGE OK")
print("WORLD COVERAGE REPEAT OK (20 runs, same result)")
sys.exit(0)
"""


def _write_marker(value: str):
    def mutate(game_dir: Path) -> None:
        (game_dir / "world" / "marker.txt").write_text(value + "\n", encoding="utf-8")

    return mutate


@pytest.fixture
def mini_repo(tmp_path):
    repo = tmp_path / "repo"
    game = repo / "game"
    (game / "world").mkdir(parents=True)
    (game / "tests").mkdir(parents=True)
    (game / "world" / "marker.txt").write_text("ok\n", encoding="utf-8")
    (game / "tests" / "world_coverage_check.gd").write_text("# dummy\n", encoding="utf-8")
    godot = tmp_path / "fake_godot.py"
    godot.write_text(FAKE_GODOT, encoding="utf-8")
    godot.chmod(godot.stat().st_mode | stat.S_IEXEC)
    return repo, str(godot)


def test_attack_runner_accepts_clean_pass_and_one_plain_refusal(mini_repo):
    repo, godot = mini_repo
    attacks = [
        world_coverage_attacks.Attack(
            attack_id="pass_case",
            description="clean pass",
            expect_pass=True,
            expected="WORLD COVERAGE OK / WORLD COVERAGE REPEAT OK (20 runs, same result)",
            mutate=_write_marker("ok"),
        ),
        world_coverage_attacks.Attack(
            attack_id="refuse_case",
            description="bad input",
            expect_pass=False,
            expected="WORLD COVERAGE FAIL: res://world/creatures.json: file is missing",
            mutate=_write_marker("bad"),
        ),
    ]
    lines = []
    results, _ = world_coverage_attacks.run_attacks(
        source_repo=repo,
        godot=godot,
        attacks=attacks,
        timeout=30,
        log=lines.append,
    )
    assert [result.ok for result in results] == [True, True]
    assert results[1].detail == "WORLD COVERAGE FAIL: res://world/creatures.json: file is missing"
    assert any("WORLD COVERAGE ATTACK OK [refuse_case]" in line for line in lines)
    assert (repo / "game" / "world" / "marker.txt").read_text(encoding="utf-8") == "ok\n"


@pytest.mark.parametrize(
    ("marker", "expect_pass", "expected"),
    [
        ("bad", True, "WORLD COVERAGE OK / WORLD COVERAGE REPEAT OK (20 runs, same result)"),
        ("ok", False, "WORLD COVERAGE FAIL: res://world/creatures.json: file is missing"),
        ("wrong", False, "WORLD COVERAGE FAIL: res://world/creatures.json: file is missing"),
        ("two", False, "WORLD COVERAGE FAIL: res://world/creatures.json: file is missing"),
        ("hang", False, "WORLD COVERAGE FAIL: res://world/creatures.json: file is missing"),
    ],
)
def test_attack_runner_rejects_bad_outcomes(mini_repo, marker, expect_pass, expected):
    repo, godot = mini_repo
    attack = world_coverage_attacks.Attack(
        attack_id="case",
        description="case",
        expect_pass=expect_pass,
        expected=expected,
        mutate=_write_marker(marker),
    )
    timeout = 1 if marker == "hang" else 30
    results, _ = world_coverage_attacks.run_attacks(
        source_repo=repo,
        godot=godot,
        attacks=[attack],
        timeout=timeout,
        log=lambda _line: None,
    )
    assert not results[0].ok
    assert results[0].detail


def test_attack_list_has_unique_ids_and_covers_all_required_cases():
    ids = [attack.attack_id for attack in world_coverage_attacks.ATTACKS]
    assert len(ids) == len(set(ids))
    assert ids == [
        "slow_host",
        "longer_gate",
        "missing_data",
        "empty_map",
        "exit_nowhere",
        "unknown_content_id",
        "temp_unwritable",
    ]
    listed = subprocess.run(
        [sys.executable, str(ROOT / "scripts" / "world_coverage_attacks.py"), "--list"],
        capture_output=True,
        text=True,
        check=False,
    )
    assert listed.returncode == 0
    for attack in world_coverage_attacks.ATTACKS:
        assert f"{attack.attack_id}: {attack.description}" in listed.stdout
    bad = subprocess.run(
        [
            sys.executable,
            str(ROOT / "scripts" / "world_coverage_attacks.py"),
            "--only",
            "nope",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    assert bad.returncode == 2
    assert bad.stderr.strip() == "Error: unknown attack id"
    assert "Traceback" not in bad.stderr


def test_real_attack_definitions_name_expected_files():
    by_id = {attack.attack_id: attack for attack in world_coverage_attacks.ATTACKS}
    assert by_id["missing_data"].expected.endswith("res://world/creatures.json: file is missing")
    assert by_id["empty_map"].expected.endswith(
        "res://world/maps/mill_yard.txt: map is empty or too large"
    )
    assert by_id["exit_nowhere"].expected.endswith(
        "res://world/areas.json: area town exit 19,29 leads to no area: nowhere"
    )
    assert by_id["unknown_content_id"].expected.endswith(
        "res://world/areas.json: area wild spawn kind has no entry in "
        "res://world/creatures.json: ghost creature"
    )
    assert by_id["slow_host"].expected.startswith(
        "WORLD COVERAGE FAIL: world_coverage_check.gd: server tick average"
    )
    assert by_id["longer_gate"].expect_pass
    assert by_id["temp_unwritable"].env is not None
    assert all(attack.description for attack in world_coverage_attacks.ATTACKS)
