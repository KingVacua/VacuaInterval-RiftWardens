"""Break test runner for the weapon hardening check.

Copies game/ into a temporary folder, removes one real head option so the head
slot has four options instead of five, runs the headless weapon hardening
check, and requires a non-zero exit with a slot_option_count failure line. It
then restores the copied data and requires the check to pass. The source game
folder is never changed.
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHECK_SCRIPT = "res://tests/weapon_hardening_check.gd"
REL_DATA = Path("world") / "weapon_parts.json"
REL_CHECK = Path("tests") / "weapon_hardening_check.gd"
BREAK_ID = "bad_slot_count"
FAIL_PREFIX = "WEAPON RULE FAIL ["
EXPECTED_FAIL = "exactly 5 options"
OK_PREFIX = "WEAPON CHECK OK ("


class BreakError(RuntimeError):
    """A plain error that can be shown to the user."""


def _run_check(godot: str, game_dir: Path, timeout: int) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(
            [godot, "--headless", "--path", str(game_dir), "--script", CHECK_SCRIPT],
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except FileNotFoundError as exc:
        raise BreakError("Godot executable was not found: " + godot) from exc
    except subprocess.TimeoutExpired as exc:
        raise BreakError("weapon check timed out after " + str(timeout) + " seconds") from exc
    except OSError as exc:
        raise BreakError("could not start Godot: " + str(exc)) from exc


def _first_line(output: str, prefix: str) -> str:
    for line in output.splitlines():
        text = line.strip()
        if text.startswith(prefix):
            return text
    return ""


def run_break(source_repo: Path, godot: str, timeout: int = 180, log=print) -> dict[str, str]:
    source_game = source_repo / "game"
    source_data = source_game / REL_DATA
    if not source_data.is_file():
        raise BreakError("weapon parts data is missing: " + str(source_data))
    if not (source_game / REL_CHECK).is_file():
        raise BreakError("weapon hardening check is missing: " + str(source_game / REL_CHECK))
    original = source_data.read_bytes()
    with tempfile.TemporaryDirectory(prefix="weapon-break-") as temp_root:
        temp_game = Path(temp_root) / "game"
        try:
            shutil.copytree(source_game, temp_game, ignore=shutil.ignore_patterns(".godot"))
        except OSError as exc:
            raise BreakError("could not copy game folder: " + str(exc)) from exc
        temp_data = temp_game / REL_DATA
        try:
            doc = json.loads(temp_data.read_text(encoding="utf-8"))
            options = doc["slots"]["head"]["options"]
            if len(options) != 5:
                raise BreakError("head slot does not start with five options")
            options.pop()
            temp_data.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")
        except (KeyError, TypeError, ValueError, OSError) as exc:
            raise BreakError("could not apply the bad slot count break: " + str(exc)) from exc
        broken = _run_check(godot, temp_game, timeout)
        fail_line = _first_line(broken.stdout + "\n" + broken.stderr, FAIL_PREFIX)
        if EXPECTED_FAIL not in fail_line:
            fail_line = ""
        if broken.returncode == 0 or not fail_line:
            log(broken.stdout)
            log(broken.stderr)
            raise BreakError(
                "the check did not catch the bad slot count (exit "
                + str(broken.returncode)
                + ")"
            )
        if OK_PREFIX in (broken.stdout + broken.stderr):
            raise BreakError("the check printed an OK line while a rule failed")
        log(
            "WEAPON BREAK OK ["
            + BREAK_ID
            + "] godot_exit="
            + str(broken.returncode)
            + " line="
            + fail_line
        )
        try:
            temp_data.write_bytes(original)
        except OSError as exc:
            raise BreakError("could not restore the copied weapon parts data: " + str(exc)) from exc
        restored = _run_check(godot, temp_game, timeout)
        ok_line = _first_line(restored.stdout, OK_PREFIX)
        if restored.returncode != 0 or not ok_line:
            log(restored.stdout)
            log(restored.stderr)
            raise BreakError(
                "the check did not pass after the copied data was restored (exit "
                + str(restored.returncode)
                + ")"
            )
        log("WEAPON RESTORE OK [" + BREAK_ID + "] line=" + ok_line)
        if source_data.read_bytes() != original:
            raise BreakError("the source weapon parts data changed during the break test")
        if temp_data.read_bytes() != original:
            raise BreakError("the copied weapon parts data was not restored")
        return {"break_line": fail_line, "restore_line": ok_line}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run the weapon hardening check break test.")
    parser.add_argument("--source", default=str(ROOT), help="repository root")
    parser.add_argument("--godot", default="godot", help="Godot 4 executable")
    parser.add_argument("--timeout", type=int, default=180, help="seconds per check run")
    args = parser.parse_args(argv)
    if args.timeout < 1 or args.timeout > 3600:
        print("Error: timeout must be between 1 and 3600 seconds", file=sys.stderr)
        return 2
    try:
        run_break(Path(args.source), args.godot, args.timeout)
    except BreakError as exc:
        print("Error: " + str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
