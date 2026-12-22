"""Break runner for game/tests/fight_rules_guard_check.gd.

Copies game/ into a temporary folder, flips one beat in the copied RING_BEATS
table in game/fight/fight.gd, runs the headless fight rules guard, and requires
the exact plain failure line for the flipped beat. It then restores the copied
file and requires the guard to pass again. The real repository file is never
touched.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

from play_breaks import ToolError, _collect_tree, _restore_file, _safe_source_path, copy_game, resolve_godot

ROOT = Path(__file__).resolve().parent.parent
GUARD_SCRIPT = "res://tests/fight_rules_guard_check.gd"
PASS_LINE = "FIGHT RULES GUARD OK: 3 ring choices, 3 beats, positive tick rate, no clock drift"
FAIL_PREFIX = "FIGHT RULES FAIL:"
EXPECTED_TABLE = (
    'const RING_BEATS := {"press": "hold", "hold": "give_ground", "give_ground": "press"}'
)
BROKEN_TABLE = (
    'const RING_BEATS := {"press": "give_ground", "hold": "give_ground", "give_ground": "press"}'
)
EXPECTED_REASON = "press now beats give_ground, expected press beats hold"
MAX_TIMEOUT = 3600


class UsageError(Exception):
    """A command-line usage error."""


@dataclass(frozen=True)
class Break:
    break_id: str
    description: str
    rel_path: str
    expected: str
    apply: Callable[[Path], None]


@dataclass
class BreakResult:
    break_id: str
    description: str
    ok: bool
    detail: str
    break_line: str = ""
    restore_line: str = ""
    returncode: int | None = None


def _break_flip_beat(game_dir: Path) -> None:
    """Flip press from beating hold to beating give_ground in one copied table."""
    path = game_dir / "fight" / "fight.gd"
    text = path.read_text(encoding="utf-8")
    if EXPECTED_TABLE not in text:
        raise RuntimeError("fight.gd has no RING_BEATS table to flip")
    path.write_text(text.replace(EXPECTED_TABLE, BROKEN_TABLE, 1), encoding="utf-8")


BREAKS: tuple[Break, ...] = (
    Break(
        break_id="beat_flip",
        description="press now beats give_ground instead of hold in a copy of RING_BEATS",
        rel_path="fight/fight.gd",
        expected=EXPECTED_REASON,
        apply=_break_flip_beat,
    ),
)


def _failure_lines(output: str) -> list[str]:
    return [line.strip() for line in output.splitlines() if line.strip().startswith(FAIL_PREFIX)]


def _run_check(
    game_copy: Path,
    selected_godot: str,
    timeout: int,
) -> tuple[int | None, str, str]:
    try:
        proc = subprocess.run(
            [
                selected_godot,
                "--headless",
                "--path",
                str(game_copy),
                "--script",
                GUARD_SCRIPT,
            ],
            cwd=str(game_copy.parent),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=timeout,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return None, "", f"fight rules guard timed out after {timeout}s"
    except OSError:
        return None, "", "could not run Godot"
    return proc.returncode, proc.stdout or "", ""


def _target(game_copy: Path, rel_path: str) -> Path:
    rel = Path(rel_path)
    if rel.is_absolute() or not rel.parts or ".." in rel.parts:
        raise ToolError("break path is not allowed")
    target = game_copy / rel
    if target.is_symlink():
        raise ToolError("break path is not allowed")
    return target


def _run_one(
    br: Break,
    game_copy: Path,
    selected_godot: str,
    timeout: int,
    say: Callable[[str], None],
) -> BreakResult:
    result = BreakResult(br.break_id, br.description, False, "")
    restore_ok = False
    try:
        target = _target(game_copy, br.rel_path)
        original = target.read_bytes()
    except (OSError, ToolError):
        result.detail = "target file is missing or unreadable"
        say(f"FIGHT RULES BREAK FAILED [{br.break_id}]: {result.detail}")
        return result
    try:
        try:
            br.apply(game_copy)
            changed = target.read_bytes() != original
        except (OSError, ValueError, TypeError, RuntimeError):
            result.detail = f"could not apply break to {br.rel_path}"
            say(f"FIGHT RULES BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        if not changed:
            result.detail = f"break did not change {br.rel_path}"
            say(f"FIGHT RULES BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        code, output, error = _run_check(game_copy, selected_godot, timeout)
        result.returncode = code
        if error:
            result.detail = error
            say(f"FIGHT RULES BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        failures = _failure_lines(output)
        matched = [line for line in failures if br.expected in line and "game/fight/fight.gd:" in line]
        if code == 0 or PASS_LINE in output:
            result.detail = "fight rules guard passed with the break applied"
            say(f"FIGHT RULES BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        if not failures:
            result.detail = "no FIGHT RULES FAIL line in the output"
            say(f"FIGHT RULES BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        if not matched:
            result.detail = f"failure line does not name the break; expected '{br.expected}'"
            say(f"FIGHT RULES BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        if not re.search(r"game/fight/fight\.gd:\d+: ", matched[0]):
            result.detail = "failure line has no file and line number"
            say(f"FIGHT RULES BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        result.break_line = matched[0]
    finally:
        try:
            _restore_file(target, original)
            restore_ok = not target.is_symlink() and target.read_bytes() == original
        except OSError:
            restore_ok = False
        if not restore_ok:
            result.ok = False
            result.detail = f"failed to restore {br.rel_path} in the temp copy"
            say(f"FIGHT RULES RESTORE FAILED [{br.break_id}]")
    if not restore_ok:
        return result
    try:
        code, output, error = _run_check(game_copy, selected_godot, timeout)
        result.returncode = code
        if error:
            result.detail = error
            say(f"FIGHT RULES RESTORE FAILED [{br.break_id}]: {result.detail}")
            return result
        if code != 0 or PASS_LINE not in output:
            result.detail = "fight rules guard did not pass after the table was restored"
            say(f"FIGHT RULES RESTORE FAILED [{br.break_id}]: {result.detail}")
            return result
        result.restore_line = PASS_LINE
        result.ok = True
        result.detail = result.break_line
        say(f"FIGHT RULES BREAK OK [{br.break_id}] {br.description}: {result.break_line}")
        say(f"FIGHT RULES RESTORE OK [{br.break_id}] {br.rel_path}: {result.restore_line}")
        return result
    except Exception:  # noqa: BLE001 - keep the CLI one-line error contract
        result.ok = False
        result.detail = "unexpected failure after restore"
        say(f"FIGHT RULES RESTORE FAILED [{br.break_id}]: {result.detail}")
        return result


def run_breaks(
    source_repo: Path = ROOT,
    godot: str | None = None,
    breaks: tuple[Break, ...] | list[Break] | None = None,
    timeout: int = 300,
    keep: bool = False,
    log: Callable[[str], None] | None = None,
) -> tuple[list[BreakResult], Path | None]:
    chosen = list(breaks) if breaks is not None else list(BREAKS)
    selected_godot = resolve_godot(godot)
    say = log if log is not None else print
    source_root = _safe_source_path(source_repo)
    source_game = source_root / "game"
    _collect_tree(source_game)
    temp_root: Path | None = None
    results: list[BreakResult] = []
    try:
        temp_root = Path(tempfile.mkdtemp(prefix="fight-rules-breaks-"))
        game_copy = copy_game(source_root, temp_root)
        for br in chosen:
            results.append(_run_one(br, game_copy, selected_godot, timeout, say))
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
    parser.add_argument("--only", action="append", default=[], help="run only this break id")
    parser.add_argument("--timeout", type=_positive_timeout, default=300, help="seconds per check")
    parser.add_argument("--keep", action="store_true", help="keep the temp copy and print its path")
    parser.add_argument("--list", action="store_true", help="list the break ids and exit")
    try:
        args = parser.parse_args(argv)
    except UsageError as exc:
        _fail(str(exc))
        return 2
    if args.only:
        known = {br.break_id for br in BREAKS}
        if any(item not in known for item in args.only):
            _fail("unknown break id")
            return 2
        wanted = set(args.only)
        chosen = [br for br in BREAKS if br.break_id in wanted]
    else:
        chosen = list(BREAKS)
    if args.list:
        for br in BREAKS:
            print(f"{br.break_id}: {br.description}")
        return 0
    try:
        results, _ = run_breaks(
            source_repo=Path(args.source),
            godot=args.godot,
            breaks=chosen,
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
        print(f"FIGHT RULES BREAKS FAILED: {len(failed)} of {len(results)}")
        return 1
    print(f"ALL FIGHT RULES BREAKS OK: {len(results)} of {len(results)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
