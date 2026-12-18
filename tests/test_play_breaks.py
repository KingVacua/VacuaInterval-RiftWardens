"""Break test for the play-through break runner itself.

Runs scripts/play_breaks.py on a tiny temporary game folder with a fake Godot
executable. The fake Godot detects each mutation and prints the matching plain
failure line. Tests prove the runner demands a failure that names the break,
restores the temp copy after each break, and never touches the source files.
"""

import json
import shutil
import stat
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import play_breaks

FAKE_GODOT = """#!/usr/bin/env python3
import json
import os
import stat
from pathlib import Path
import re
import sys


def arg(name):
    if name in sys.argv:
        return sys.argv[sys.argv.index(name) + 1]
    return ""


game = Path(arg("--path"))
log = os.environ.get("FAKE_GODOT_LOG", "")
mode = os.environ.get("FAKE_GODOT_MODE", "")
if log:
    with open(log, "a", encoding="utf-8") as fh:
        fh.write(str(game) + "\\n")

if mode == "pass":
    print("PLAY THROUGH OK")
    sys.exit(0)
if mode == "wrong":
    print("PLAY THROUGH FAIL: something else failed")
    sys.exit(1)

areas = json.loads((game / "world" / "areas.json").read_text(encoding="utf-8"))
wild = next(area for area in areas["areas"] if area["id"] == "wild")
if not any(exit["to"] == "town" for exit in wild["exits"]):
    print("PLAY THROUGH FAIL: travel check failed: exit town -> wild has no matching return exit in wild")
    sys.exit(1)

rest_text = (game / "world" / "maps" / "town.txt").read_text(encoding="utf-8")
rest_match = re.search(r"^# rest: (\\d+) (\\d+)$", rest_text, flags=re.MULTILINE)
if rest_match and (int(rest_match.group(1)), int(rest_match.group(2))) != (14, 14):
    print("PLAY THROUGH FAIL: rest check failed: town rest tile is 15, 14, not 14, 14")
    sys.exit(1)

shop = json.loads((game / "world" / "shop.json").read_text(encoding="utf-8"))
if shop["items"]["item-might"]["buy"] <= 0:
    print("PLAY THROUGH FAIL: shop check failed: buy price for item-might is 0, must be above zero")
    sys.exit(1)

rules = (game / "server" / "world_rules.gd").read_text(encoding="utf-8")
if '"interactive_taken": [],' in rules:
    print(
        "PLAY THROUGH FAIL: persistence check failed: PLACEHOLDER: Town Chest "
        "(PLACEHOLDER town chest) state after restart for player A is ready, not taken"
    )
    sys.exit(1)

life = (game / "server" / "world_life.gd").read_text(encoding="utf-8")
crowd = re.search(r"^const MAX_CROWD := (\\d+)$", life, flags=re.MULTILINE)
if crowd and int(crowd.group(1)) > 6:
    print("PLAY THROUGH FAIL: crowd limit check failed: town crowd at peak hour is 8, not the limit 9")
    sys.exit(1)

print("PLAY THROUGH OK")
sys.exit(0)
"""


@pytest.fixture
def mini_repo(tmp_path):
    repo = tmp_path / "repo"
    game = repo / "game"
    (game / "world" / "maps").mkdir(parents=True)
    (game / "server").mkdir(parents=True)
    (game / "tests").mkdir(parents=True)
    (game / "world" / "areas.json").write_text(
        json.dumps(
            {
                "areas": [
                    {"id": "town", "exits": [{"x": 19, "y": 29, "to": "wild"}]},
                    {"id": "wild", "exits": [{"x": 11, "y": 0, "to": "town"}]},
                ]
            }
        )
        + "\n",
        encoding="utf-8",
    )
    (game / "world" / "maps" / "town.txt").write_text(
        "# rest: 14 14\n# map\n....\n", encoding="utf-8"
    )
    (game / "world" / "shop.json").write_text(
        json.dumps({"currency_name": "Coin", "items": {"item-might": {"buy": 5, "sell": 2}}})
        + "\n",
        encoding="utf-8",
    )
    (game / "server" / "world_rules.gd").write_text(
        '\t\t"interactive_taken": _interactive_taken_of(p).keys(),\n', encoding="utf-8"
    )
    (game / "server" / "world_life.gd").write_text("const MAX_CROWD := 6\n", encoding="utf-8")
    (game / "tests" / "play_through_check.gd").write_text("# dummy\n", encoding="utf-8")
    godot = tmp_path / "fake_godot.py"
    godot.write_text(FAKE_GODOT, encoding="utf-8")
    godot.chmod(godot.stat().st_mode | stat.S_IXUSR)
    return repo, godot


def _snapshot(repo: Path) -> dict:
    return {
        str(path.relative_to(repo)): path.read_bytes()
        for path in sorted((repo / "game").rglob("*"))
        if path.is_file()
    }


def test_runner_runs_all_breaks_restores_temp_and_leaves_source_untouched(mini_repo, monkeypatch, tmp_path):
    repo, godot = mini_repo
    before = _snapshot(repo)
    log_path = tmp_path / "fake.log"
    monkeypatch.setenv("FAKE_GODOT_LOG", str(log_path))
    messages = []
    results, kept = play_breaks.run_breaks(
        source_repo=repo,
        godot=str(godot),
        keep=True,
        log=messages.append,
    )
    try:
        assert len(results) == len(play_breaks.BREAKS) == 5
        assert all(result.ok for result in results), [result.detail for result in results]
        assert all(result.returncode == 1 for result in results)
        assert kept is not None and kept.exists()
        assert _snapshot(repo) == before
        for name, content in before.items():
            rel = Path(name).relative_to("game")
            assert (kept / "game" / rel).read_bytes() == content, name
        invocations = log_path.read_text(encoding="utf-8").splitlines()
        assert len(invocations) == 5
        assert all(Path(path).parent == kept for path in invocations)
        assert any("RESTORED [exit_mismatch]" in message for message in messages)
        assert any("BREAK OK [crowd_limit_raised]" in message for message in messages)
    finally:
        if kept is not None:
            shutil.rmtree(kept, ignore_errors=True)


def test_runner_rejects_a_green_play_check_with_a_break_applied(mini_repo, monkeypatch):
    repo, godot = mini_repo
    before = _snapshot(repo)
    monkeypatch.setenv("FAKE_GODOT_MODE", "pass")
    log_path = mini_repo[0].parent / "pass.log"
    monkeypatch.setenv("FAKE_GODOT_LOG", str(log_path))
    results, kept = play_breaks.run_breaks(
        source_repo=repo,
        godot=str(godot),
        breaks=(play_breaks.BREAKS[0],),
        keep=False,
    )
    assert kept is None
    assert len(results) == 1
    assert not results[0].ok
    assert results[0].returncode == 0
    assert "passed with the break applied" in results[0].detail
    assert _snapshot(repo) == before


def test_runner_rejects_a_failure_that_does_not_name_the_break(mini_repo, monkeypatch, tmp_path):
    repo, godot = mini_repo
    before = _snapshot(repo)
    monkeypatch.setenv("FAKE_GODOT_MODE", "wrong")
    monkeypatch.setenv("FAKE_GODOT_LOG", str(tmp_path / "wrong.log"))
    results, kept = play_breaks.run_breaks(
        source_repo=repo,
        godot=str(godot),
        breaks=(play_breaks.BREAKS[1],),
        keep=True,
    )
    try:
        assert kept is not None
        assert len(results) == 1
        assert not results[0].ok
        assert results[0].returncode == 1
        assert "does not name the break" in results[0].detail
        assert _snapshot(repo) == before
        for name, content in before.items():
            rel = Path(name).relative_to("game")
            assert (kept / "game" / rel).read_bytes() == content, name
    finally:
        if kept is not None:
            shutil.rmtree(kept, ignore_errors=True)


def test_runner_restores_temp_copy_when_check_errors_without_a_failure_line(
    mini_repo, monkeypatch, tmp_path
):
    repo, _godot = mini_repo
    before = _snapshot(repo)
    mode_script = tmp_path / "broken_godot.py"
    mode_script.write_text("#!/usr/bin/env python3\nprint('boom')\nraise SystemExit(2)\n", encoding="utf-8")
    mode_script.chmod(mode_script.stat().st_mode | stat.S_IXUSR)
    monkeypatch.setenv("FAKE_GODOT_LOG", str(tmp_path / "broken.log"))
    results, kept = play_breaks.run_breaks(
        source_repo=repo,
        godot=str(mode_script),
        breaks=(play_breaks.BREAKS[2],),
        keep=True,
    )
    try:
        assert kept is not None
        assert len(results) == 1
        assert not results[0].ok
        assert "no PLAY THROUGH FAIL line" in results[0].detail
        assert _snapshot(repo) == before
        for name, content in before.items():
            rel = Path(name).relative_to("game")
            assert (kept / "game" / rel).read_bytes() == content, name
    finally:
        if kept is not None:
            shutil.rmtree(kept, ignore_errors=True)


def test_break_list_and_only_filter(mini_repo, monkeypatch, capsys):
    repo, godot = mini_repo
    monkeypatch.setenv("FAKE_GODOT_LOG", str(repo.parent / "filter.log"))
    rc = play_breaks.main(["--source", str(repo), "--godot", str(godot), "--only", "rest_tile_wrong"])
    out = capsys.readouterr()
    assert rc == 0
    assert "BREAK OK [rest_tile_wrong]" in out.out
    assert "ALL BREAKS OK: 1 of 1" in out.out
    rc = play_breaks.main(["--list"])
    out = capsys.readouterr()
    assert rc == 0
    for br in play_breaks.BREAKS:
        assert br.break_id in out.out
