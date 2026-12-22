"""Attack runner for game/tests/world_coverage_check.gd.

Runs the real headless coverage check on temporary copies of game/ with slow or
strange runner conditions: a slower host, a longer gate, a missing data file,
an empty map, an exit that leads nowhere, a content id that no world file holds
and an unwritable temp folder. Every case must either pass cleanly or print one
plain WORLD COVERAGE FAIL refusal line naming the file and the problem, within
a hard process timeout. The real repository files are never touched.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

from play_breaks import ToolError, _collect_tree, _safe_source_path, copy_game, resolve_godot

ROOT = Path(__file__).resolve().parent.parent
COVERAGE_SCRIPT = "res://tests/world_coverage_check.gd"
REPEAT_LINE = "WORLD COVERAGE REPEAT OK (20 runs, same result)"
OK_LINE = "WORLD COVERAGE OK"
MAX_TIMEOUT = 3600


class UsageError(Exception):
    """A command-line usage error."""


@dataclass(frozen=True)
class Attack:
    attack_id: str
    description: str
    expect_pass: bool
    expected: str
    mutate: Callable[[Path], None]
    env: Callable[[Path], dict[str, str]] | None = None


@dataclass
class AttackResult:
    attack_id: str
    description: str
    ok: bool
    detail: str
    returncode: int | None = None


def _write_json(path: Path, data: object) -> None:
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


def _missing_data(game_dir: Path) -> None:
    (game_dir / "world" / "creatures.json").unlink()


def _empty_map(game_dir: Path) -> None:
    (game_dir / "world" / "maps" / "mill_yard.txt").write_text("", encoding="utf-8")


def _exit_nowhere(game_dir: Path) -> None:
    path = game_dir / "world" / "areas.json"
    doc = json.loads(path.read_text(encoding="utf-8"))
    changed = False
    for area in doc.get("areas", []):
        if not isinstance(area, dict) or area.get("id") != "town":
            continue
        for row in area.get("exits", []):
            if isinstance(row, dict) and row.get("to") == "wild":
                row["to"] = "nowhere"
                changed = True
    if not changed:
        raise RuntimeError("areas.json has no town -> wild exit")
    _write_json(path, doc)


def _unknown_content_id(game_dir: Path) -> None:
    path = game_dir / "world" / "areas.json"
    doc = json.loads(path.read_text(encoding="utf-8"))
    changed = False
    for area in doc.get("areas", []):
        if not isinstance(area, dict) or area.get("id") != "wild":
            continue
        spawns = area.get("creature_spawns", [])
        if isinstance(spawns, list) and spawns and isinstance(spawns[0], dict):
            spawns[0]["kind"] = "ghost creature"
            changed = True
    if not changed:
        raise RuntimeError("areas.json has no wild creature spawn")
    _write_json(path, doc)


def _temp_env(temp_parent: Path) -> dict[str, str]:
    blocker = temp_parent / "not_a_folder"
    blocker.write_text("blocked\n", encoding="utf-8")
    return {"WORLD_COVERAGE_TEMP_ROOT": str(blocker / "child")}


def _slow_host(game_dir: Path) -> None:
    path = game_dir / "tests" / "world_coverage_base.gd"
    text = path.read_text(encoding="utf-8")
    old = "    var before := Time.get_ticks_usec()\n    world._process(STEP_SECONDS)\n"
    new = "    var before := Time.get_ticks_usec()\n    OS.delay_msec(30)\n    world._process(STEP_SECONDS)\n"
    if old not in text:
        raise RuntimeError("world_coverage_base.gd has no timed tick section to delay")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def _longer_gate(game_dir: Path) -> None:
    path = game_dir / "server" / "world_rules.gd"
    text = path.read_text(encoding="utf-8")
    old = (
        '\t\tvar route: Array = p.get("path", [])\n'
        "\t\tif route.is_empty():\n"
        "\t\t\tcontinue\n"
        "\t\tvar next: Vector2i = route.pop_front()\n"
    )
    new = (
        '\t\tvar route: Array = p.get("path", [])\n'
        "\t\tif route.is_empty():\n"
        "\t\t\tcontinue\n"
        '\t\tvar gate_idle := int(p.get("coverage_gate_idle", 0)) + 1\n'
        '\t\tp["coverage_gate_idle"] = gate_idle\n'
        "\t\tif gate_idle % 2 == 1:\n"
        "\t\t\tcontinue\n"
        "\t\tvar next: Vector2i = route.pop_front()\n"
    )
    if old not in text:
        raise RuntimeError("world_rules.gd has no step route pop to delay")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


ATTACKS: tuple[Attack, ...] = (
    Attack(
        attack_id="slow_host",
        description="host is slower: every server tick is delayed by 30 ms",
        expect_pass=False,
        expected="WORLD COVERAGE FAIL: world_coverage_check.gd: server tick average",
        mutate=_slow_host,
    ),
    Attack(
        attack_id="longer_gate",
        description="gate takes longer: every walking step waits one extra tick",
        expect_pass=True,
        expected=f"{OK_LINE} / {REPEAT_LINE}",
        mutate=_longer_gate,
    ),
    Attack(
        attack_id="missing_data",
        description="world/creatures.json is missing",
        expect_pass=False,
        expected="WORLD COVERAGE FAIL: res://world/creatures.json: file is missing",
        mutate=_missing_data,
    ),
    Attack(
        attack_id="empty_map",
        description="world/maps/mill_yard.txt is empty",
        expect_pass=False,
        expected="WORLD COVERAGE FAIL: res://world/maps/mill_yard.txt: map is empty or too large",
        mutate=_empty_map,
    ),
    Attack(
        attack_id="exit_nowhere",
        description="town -> wild exit names an area no world file holds",
        expect_pass=False,
        expected="WORLD COVERAGE FAIL: res://world/areas.json: area town exit 19,29 leads to no area: nowhere",
        mutate=_exit_nowhere,
    ),
    Attack(
        attack_id="unknown_content_id",
        description="wild spawn names a creature kind no world file holds",
        expect_pass=False,
        expected=(
            "WORLD COVERAGE FAIL: res://world/areas.json: area wild spawn kind has no entry in "
            "res://world/creatures.json: ghost creature"
        ),
        mutate=_unknown_content_id,
    ),
    Attack(
        attack_id="temp_unwritable",
        description="temp folder root cannot be created or written",
        expect_pass=False,
        expected="WORLD COVERAGE FAIL: ",
        mutate=lambda _game_dir: None,
        env=_temp_env,
    ),
)


def _refusal_lines(output: str) -> list[str]:
    return [line.strip() for line in output.splitlines() if line.strip().startswith("WORLD COVERAGE FAIL:")]


def _run_one(
    attack: Attack,
    game_copy: Path,
    selected_godot: str,
    timeout: int,
    work_root: Path,
    say: Callable[[str], None],
) -> AttackResult:
    result = AttackResult(attack.attack_id, attack.description, False, "")
    try:
        attack.mutate(game_copy)
        env = os.environ.copy()
        env["GODOT_SILENCE_ROOT_WARNING"] = "1"
        if attack.env is not None:
            env.update(attack.env(work_root))
    except (OSError, ValueError, TypeError, RuntimeError, json.JSONDecodeError):
        result.detail = "could not apply attack"
        say(f"WORLD COVERAGE ATTACK FAILED [{attack.attack_id}]: {result.detail}")
        return result
    try:
        proc = subprocess.run(
            [
                selected_godot,
                "--headless",
                "--path",
                str(game_copy),
                "--script",
                COVERAGE_SCRIPT,
            ],
            cwd=str(game_copy.parent),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=timeout,
            check=False,
            env=env,
        )
    except subprocess.TimeoutExpired:
        result.detail = f"world coverage check hung past the {timeout}s attack timeout"
        say(f"WORLD COVERAGE ATTACK FAILED [{attack.attack_id}]: {result.detail}")
        return result
    except OSError:
        result.detail = "could not run Godot"
        say(f"WORLD COVERAGE ATTACK FAILED [{attack.attack_id}]: {result.detail}")
        return result
    result.returncode = proc.returncode
    output = proc.stdout or ""
    refusals = _refusal_lines(output)
    if "SCRIPT ERROR" in output or "Parse Error" in output:
        result.detail = "check printed an engine script error"
        say(f"WORLD COVERAGE ATTACK FAILED [{attack.attack_id}]: {result.detail}")
        return result
    if attack.expect_pass:
        if proc.returncode != 0 or OK_LINE not in output or REPEAT_LINE not in output:
            result.detail = "check did not pass cleanly under the attack"
            say(f"WORLD COVERAGE ATTACK FAILED [{attack.attack_id}]: {result.detail}")
            return result
        result.ok = True
        result.detail = f"{OK_LINE} / {REPEAT_LINE}"
        say(f"WORLD COVERAGE ATTACK OK [{attack.attack_id}] {attack.description}: {result.detail}")
        return result
    if proc.returncode == 0 or OK_LINE in output:
        result.detail = "check passed on bad input"
        say(f"WORLD COVERAGE ATTACK FAILED [{attack.attack_id}]: {result.detail}")
        return result
    if len(refusals) != 1:
        result.detail = f"expected one refusal line, got {len(refusals)}"
        say(f"WORLD COVERAGE ATTACK FAILED [{attack.attack_id}]: {result.detail}")
        return result
    line = refusals[0]
    if attack.expected not in line:
        result.detail = f"refusal line does not name the file and problem; expected '{attack.expected}'"
        say(f"WORLD COVERAGE ATTACK FAILED [{attack.attack_id}]: {result.detail}")
        return result
    result.ok = True
    result.detail = line
    say(f"WORLD COVERAGE ATTACK OK [{attack.attack_id}] {attack.description}: {line}")
    return result


def run_attacks(
    source_repo: Path = ROOT,
    godot: str | None = None,
    attacks: tuple[Attack, ...] | list[Attack] | None = None,
    timeout: int = 300,
    keep: bool = False,
    log: Callable[[str], None] | None = None,
) -> tuple[list[AttackResult], Path | None]:
    chosen = list(attacks) if attacks is not None else list(ATTACKS)
    selected_godot = resolve_godot(godot)
    say = log if log is not None else print
    source_root = _safe_source_path(source_repo)
    source_game = source_root / "game"
    _collect_tree(source_game)
    temp_root: Path | None = None
    results: list[AttackResult] = []
    try:
        temp_root = Path(tempfile.mkdtemp(prefix="world-coverage-attacks-"))
        for attack in chosen:
            case_root = temp_root / attack.attack_id
            case_root.mkdir(parents=True, exist_ok=False)
            game_copy = copy_game(source_root, case_root)
            results.append(_run_one(attack, game_copy, selected_godot, timeout, case_root, say))
    finally:
        if temp_root is not None:
            if keep:
                say(f"KEPT {temp_root}")
            else:
                shutil.rmtree(temp_root, ignore_errors=True)
    return results, (temp_root if keep else None)


class _SafeParser(argparse.ArgumentParser):
    def error(self, message):
        lowered = message.lower()
        if "timeout" in lowered:
            raise UsageError("timeout must be within 1 to 3600")
        if "unrecognized arguments" in lowered or "unknown" in lowered:
            raise UsageError("unknown option or argument")
        if "expected one argument" in lowered:
            raise UsageError("option needs a value")
        if "required" in lowered:
            raise UsageError("missing required argument")
        raise UsageError("invalid command-line arguments")


def _positive_timeout(value: str) -> int:
    try:
        number = int(value)
    except ValueError:
        raise argparse.ArgumentTypeError("timeout must be a positive integer")
    if number <= 0 or number > MAX_TIMEOUT:
        raise argparse.ArgumentTypeError("timeout is out of range")
    return number


def _fail(message: str) -> None:
    line = " ".join(str(message).splitlines()).strip() or "operation failed"
    sys.stderr.write(f"Error: {line}\n")


def main(argv: list[str] | None = None) -> int:
    parser = _SafeParser(description=__doc__)
    parser.add_argument("--godot", default=None, help="Godot binary (default: GODOT_BIN or PATH)")
    parser.add_argument("--source", default=str(ROOT), help="repository root to copy")
    parser.add_argument("--only", action="append", default=[], help="run only this attack id")
    parser.add_argument("--timeout", type=_positive_timeout, default=300, help="seconds per check")
    parser.add_argument("--keep", action="store_true", help="keep the temp copies and print their root")
    parser.add_argument("--list", action="store_true", help="list the attack ids and exit")
    try:
        args = parser.parse_args(argv)
    except UsageError as exc:
        _fail(str(exc))
        return 2
    if args.only:
        known = {attack.attack_id for attack in ATTACKS}
        if any(item not in known for item in args.only):
            _fail("unknown attack id")
            return 2
        wanted = set(args.only)
        chosen = [attack for attack in ATTACKS if attack.attack_id in wanted]
    else:
        chosen = list(ATTACKS)
    if args.list:
        for attack in ATTACKS:
            print(f"{attack.attack_id}: {attack.description}")
        return 0
    try:
        results, _ = run_attacks(
            source_repo=Path(args.source),
            godot=args.godot,
            attacks=chosen,
            timeout=args.timeout,
            keep=args.keep,
        )
    except ToolError as exc:
        _fail(str(exc))
        return 1
    except (OSError, UnicodeError, ValueError, TypeError, json.JSONDecodeError):
        _fail("file operation failed")
        return 1
    except Exception:  # noqa: BLE001 - never show a traceback to the caller
        _fail("unexpected failure")
        return 1
    failed = [result for result in results if not result.ok]
    if failed:
        print(f"WORLD COVERAGE ATTACKS FAILED: {len(failed)} of {len(results)}")
        return 1
    print(f"ALL WORLD COVERAGE ATTACKS OK: {len(results)} of {len(results)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
