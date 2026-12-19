"""Break test for the play-through break runner itself.

Runs scripts/play_breaks.py on a tiny temporary game folder with a fake Godot
executable. The fake Godot detects each mutation and prints the matching plain
failure line. Tests prove the runner demands a failure that names the break,
restores the temp copy after each break, and never touches the source files.
"""

import json
import os
import shutil
import stat
import subprocess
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


PLAY_CLI = ROOT / "scripts" / "play_breaks.py"


def _run_cli(args, scratch=None, extra_env=None):
    env = os.environ.copy()
    if scratch is not None:
        env["TMPDIR"] = str(scratch)
    env.update(extra_env or {})
    return subprocess.run(
        [sys.executable, str(PLAY_CLI), *args],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )


def _assert_single_error(result, forbidden=()):
    assert result.returncode != 0
    assert result.stdout == ""
    lines = result.stderr.splitlines()
    assert len(lines) == 1, result.stderr
    assert lines[0].startswith("Error: "), result.stderr
    assert "Traceback" not in result.stderr
    assert "usage:" not in result.stderr.lower()
    for text in forbidden:
        assert text not in result.stdout and text not in result.stderr
    return lines[0]


def _fresh_scratch(tmp_path, name="scratch"):
    scratch = tmp_path / name
    scratch.mkdir()
    return scratch


@pytest.mark.parametrize(
    "args",
    [
        ["--unknown-flag"],
        ["--source"],
        ["--source", ""],
        ["--timeout", "abc"],
        ["--timeout", "0"],
        ["--timeout", "-1"],
        ["--timeout", "3601"],
        ["--list", "--unknown-flag"],
        ["--only", "SECRET_TOKEN_123"],
        ["--only", "/private/SECRET_TOKEN_123"],
    ],
)
def test_cli_bad_args_and_unknown_flags_are_one_plain_error(args):
    result = _run_cli(args)
    _assert_single_error(result, forbidden=("SECRET_TOKEN_123", "/private/", "--unknown"))


def test_cli_missing_source_and_godot_do_not_leak_paths(mini_repo, tmp_path):
    repo, _godot = mini_repo
    missing_source = tmp_path / "secret-token-source"
    scratch = _fresh_scratch(tmp_path, "scratch-source")
    result = _run_cli(["--source", str(missing_source)], scratch)
    _assert_single_error(
        result,
        forbidden=(str(missing_source), "secret-token-source", "secret-token"),
    )
    assert list(scratch.iterdir()) == []

    missing_godot = tmp_path / "secret-token-godot"
    scratch = _fresh_scratch(tmp_path, "scratch-godot")
    result = _run_cli(["--source", str(repo), "--godot", str(missing_godot)], scratch)
    _assert_single_error(
        result,
        forbidden=(str(missing_godot), "secret-token-godot", "secret-token"),
    )
    assert list(scratch.iterdir()) == []


def _mutate_missing_game(repo):
    shutil.rmtree(repo / "game")


def _mutate_missing_shop(repo):
    (repo / "game" / "world" / "shop.json").unlink()


def _mutate_empty_areas(repo):
    (repo / "game" / "world" / "areas.json").write_text("", encoding="utf-8")


def _mutate_corrupt_shop(repo):
    (repo / "game" / "world" / "shop.json").write_text("{bad", encoding="utf-8")


def _mutate_wrong_type_areas(repo):
    (repo / "game" / "world" / "areas.json").write_text("[]", encoding="utf-8")


def _mutate_wrong_type_exits(repo):
    (repo / "game" / "world" / "areas.json").write_text(
        '{"areas": "bad"}', encoding="utf-8"
    )


def _mutate_wrong_type_shop(repo):
    (repo / "game" / "world" / "shop.json").write_text(
        '{"items": []}', encoding="utf-8"
    )


def _mutate_empty_town(repo):
    (repo / "game" / "world" / "maps" / "town.txt").write_text("", encoding="utf-8")


def _mutate_missing_rest(repo):
    (repo / "game" / "world" / "maps" / "town.txt").write_text(
        "# map\n....\n", encoding="utf-8"
    )


def _mutate_binary_town(repo):
    (repo / "game" / "world" / "maps" / "town.txt").write_bytes(b"\xff\xfe\x00")


def _mutate_empty_rules(repo):
    (repo / "game" / "server" / "world_rules.gd").write_text("", encoding="utf-8")


def _mutate_missing_chest_line(repo):
    (repo / "game" / "server" / "world_rules.gd").write_text(
        "# no chest line\n", encoding="utf-8"
    )


def _mutate_missing_crowd_line(repo):
    (repo / "game" / "server" / "world_life.gd").write_text(
        "const OTHER := 1\n", encoding="utf-8"
    )


def _mutate_missing_play_check(repo):
    (repo / "game" / "tests" / "play_through_check.gd").unlink()


def _mutate_huge_areas(repo):
    payload = '{"areas": [], "pad": "' + "x" * 2_000_000 + '"}'
    (repo / "game" / "world" / "areas.json").write_text(payload, encoding="utf-8")


@pytest.mark.parametrize(
    ("mutate", "expected"),
    [
        (_mutate_missing_game, "missing"),
        (_mutate_missing_shop, "missing"),
        (_mutate_empty_areas, "not valid JSON"),
        (_mutate_corrupt_shop, "not valid JSON"),
        (_mutate_wrong_type_areas, "must be an object"),
        (_mutate_wrong_type_exits, "areas list"),
        (_mutate_wrong_type_shop, "items"),
        (_mutate_empty_town, "rest header"),
        (_mutate_missing_rest, "rest header"),
        (_mutate_binary_town, "not valid text"),
        (_mutate_empty_rules, "saved chest line"),
        (_mutate_missing_chest_line, "saved chest line"),
        (_mutate_missing_crowd_line, "crowd limit"),
        (_mutate_missing_play_check, "play through check"),
        (_mutate_huge_areas, "too large"),
    ],
    ids=lambda value: value.__name__ if callable(value) else value,
)
def test_cli_bad_input_files_are_one_plain_error_and_unchanged(
    mini_repo, tmp_path, mutate, expected
):
    repo, godot = mini_repo
    case = tmp_path / "secret-case-repo"
    shutil.copytree(repo, case)
    mutate(case)
    game = case / "game"
    before = _snapshot(case) if game.exists() else {}
    scratch = _fresh_scratch(tmp_path)
    result = _run_cli(
        ["--source", str(case), "--godot", str(godot), "--only", "exit_mismatch"],
        scratch,
    )
    err = _assert_single_error(
        result,
        forbidden=(str(case), str(tmp_path), "secret-case-repo", "secret-token"),
    )
    assert expected in err
    if game.exists():
        assert _snapshot(case) == before
    assert list(scratch.iterdir()) == []


def test_cli_refuses_symlinked_and_escaping_source_paths(mini_repo, tmp_path):
    repo, godot = mini_repo
    linked = tmp_path / "secret-source-link"
    linked.symlink_to(repo, target_is_directory=True)
    scratch = _fresh_scratch(tmp_path, "scratch-link")
    result = _run_cli(["--source", str(linked), "--godot", str(godot)], scratch)
    _assert_single_error(
        result,
        forbidden=(str(linked), str(repo), "secret-source-link", "secret"),
    )
    assert list(scratch.iterdir()) == []

    case = tmp_path / "with-inner-link"
    shutil.copytree(repo, case)
    secret_shop = tmp_path / "secret-shop.json"
    secret_data = json.dumps({"items": {"item-might": {"buy": 5}}}) + "\n"
    secret_shop.write_text(secret_data, encoding="utf-8")
    shop = case / "game" / "world" / "shop.json"
    shop.unlink()
    shop.symlink_to(secret_shop)
    scratch = _fresh_scratch(tmp_path, "scratch-inner")
    result = _run_cli(["--source", str(case), "--godot", str(godot)], scratch)
    _assert_single_error(
        result,
        forbidden=(str(secret_shop), "secret-shop", str(case), "secret"),
    )
    assert secret_shop.read_text(encoding="utf-8") == secret_data
    assert list(scratch.iterdir()) == []

    sub = repo / "sub"
    sub.mkdir()
    escaping = sub / ".."
    scratch = _fresh_scratch(tmp_path, "scratch-dotdot")
    result = _run_cli(["--source", str(escaping), "--godot", str(godot)], scratch)
    _assert_single_error(result, forbidden=(str(escaping), ".."))
    assert list(scratch.iterdir()) == []


def test_runner_writes_only_temp_cleans_up_and_keeps_source_unchanged(mini_repo, tmp_path):
    repo, godot = mini_repo
    before = _snapshot(repo)
    scratch = _fresh_scratch(tmp_path)
    result = _run_cli(
        ["--source", str(repo), "--godot", str(godot), "--only", "exit_mismatch"],
        scratch,
    )
    assert result.returncode == 0, result.stdout + result.stderr
    assert "BREAK OK [exit_mismatch]" in result.stdout
    assert "ALL BREAKS OK: 1 of 1" in result.stdout
    assert _snapshot(repo) == before
    assert list(scratch.iterdir()) == []

    scratch = _fresh_scratch(tmp_path, "scratch-keep")
    result = _run_cli(
        [
            "--source",
            str(repo),
            "--godot",
            str(godot),
            "--only",
            "exit_mismatch",
            "--keep",
        ],
        scratch,
    )
    assert result.returncode == 0, result.stdout + result.stderr
    assert "KEPT " in result.stdout
    kept = list(scratch.iterdir())
    assert len(kept) == 1
    shutil.rmtree(kept[0])
    assert _snapshot(repo) == before


def _fake_program(tmp_path, name, body):
    script = tmp_path / name
    script.write_text("#!/usr/bin/env python3\n" + body, encoding="utf-8")
    script.chmod(script.stat().st_mode | stat.S_IXUSR)
    return script


@pytest.mark.parametrize(
    ("body", "needle"),
    [
        (
            "print('SECRET_TOKEN_123 /private/secret/path')\nraise SystemExit(1)\n",
            "no PLAY THROUGH FAIL line",
        ),
        (
            (
                "print('PLAY THROUGH FAIL: something else SECRET_TOKEN_123 "
                "/private/secret/path')\nraise SystemExit(1)\n"
            ),
            "does not name the break",
        ),
        (
            (
                "print('PLAY THROUGH FAIL: travel check failed: exit town -> wild "
                "SECRET_TOKEN_123 /private/secret/path')\nraise SystemExit(1)\n"
            ),
            "BREAK OK [exit_mismatch]",
        ),
    ],
)
def test_runner_never_echoes_secrets_or_paths_from_godot_output(
    mini_repo, tmp_path, body, needle
):
    repo, _godot = mini_repo
    fake = _fake_program(tmp_path, "fake_godot.py", body)
    scratch = _fresh_scratch(tmp_path)
    result = _run_cli(
        ["--source", str(repo), "--godot", str(fake), "--only", "exit_mismatch"],
        scratch,
    )
    combined = result.stdout + result.stderr
    assert needle in combined
    assert "SECRET_TOKEN_123" not in combined
    assert "/private/secret/path" not in combined
    assert "Traceback" not in combined
    assert list(scratch.iterdir()) == []


def test_cli_list_output_is_deterministic_and_in_fixed_order():
    first = _run_cli(["--list"])
    second = _run_cli(["--list"])
    assert first.returncode == 0 and second.returncode == 0
    assert first.stdout == second.stdout
    lines = first.stdout.splitlines()
    assert [line.split(":", 1)[0] for line in lines] == [
        br.break_id for br in play_breaks.BREAKS
    ]


def _key_order(data, path=()):
    orders = []
    if isinstance(data, dict):
        orders.append((path, tuple(data.keys())))
        for key, value in data.items():
            orders.extend(_key_order(value, path + (key,)))
    elif isinstance(data, list):
        seen = set()
        for item in data:
            for entry in _key_order(item, path):
                if entry not in seen:
                    seen.add(entry)
                    orders.append(entry)
    return orders


def test_break_json_rewrites_are_deterministic_and_keep_key_order(mini_repo, tmp_path):
    repo, _godot = mini_repo
    cases = (
        (play_breaks._break_exit_pair, "world/areas.json"),
        (play_breaks._break_shop_price, "world/shop.json"),
    )
    for index, (func, rel) in enumerate(cases):
        first = tmp_path / f"first-{index}"
        second = tmp_path / f"second-{index}"
        first.mkdir()
        second.mkdir()
        shutil.copytree(repo / "game", first / "game")
        shutil.copytree(repo / "game", second / "game")
        before = json.loads((first / "game" / rel).read_text(encoding="utf-8"))
        func(first / "game")
        func(second / "game")
        out_first = (first / "game" / rel).read_bytes()
        out_second = (second / "game" / rel).read_bytes()
        assert out_first == out_second
        after = json.loads(out_first)
        assert _key_order(after) == _key_order(before)


def test_runner_reports_a_break_with_no_effect(mini_repo):
    repo, godot = mini_repo
    br = play_breaks.Break(
        break_id="noop",
        description="does nothing",
        rel_path="world/shop.json",
        expected="anything",
        apply=lambda game_dir: None,
    )
    results, kept = play_breaks.run_breaks(
        source_repo=repo, godot=str(godot), breaks=(br,), keep=False
    )
    assert kept is None
    assert len(results) == 1
    assert not results[0].ok
    assert "did not change" in results[0].detail
