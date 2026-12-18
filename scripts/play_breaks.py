"""Break runner for game/tests/play_through_check.gd.

Copies game/ into a temporary folder, applies five deliberate breaks one at a
time, runs the headless play-through check, and requires a plain failure line
that names the break. The temporary copy is restored after each break. The
real repository data files are never touched.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLAY_SCRIPT = "res://tests/play_through_check.gd"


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
    returncode: int | None = None


def _write_json(path: Path, data: object) -> None:
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


def _break_exit_pair(game_dir: Path) -> None:
    """Remove the wild -> town return exit, so the town -> wild gate is unpaired."""
    path = game_dir / "world" / "areas.json"
    doc = json.loads(path.read_text(encoding="utf-8"))
    removed = False
    for area in doc.get("areas", []):
        if area.get("id") == "wild":
            exits = [entry for entry in area.get("exits", []) if entry.get("to") != "town"]
            removed = len(exits) != len(area.get("exits", []))
            area["exits"] = exits
    if not removed:
        raise RuntimeError("areas.json has no wild -> town exit to break")
    _write_json(path, doc)


def _break_rest_tile(game_dir: Path) -> None:
    """Move the town map rest header by one tile."""
    path = game_dir / "world" / "maps" / "town.txt"
    text = path.read_text(encoding="utf-8")
    match = re.search(r"^# rest: (\d+) (\d+)$", text, flags=re.MULTILINE)
    if match is None:
        raise RuntimeError("town.txt has no # rest header to break")
    x = int(match.group(1)) + 1
    y = int(match.group(2))
    updated = text[: match.start()] + f"# rest: {x} {y}" + text[match.end() :]
    if updated == text:
        raise RuntimeError("town.txt rest header did not change")
    path.write_text(updated, encoding="utf-8")


def _break_shop_price(game_dir: Path) -> None:
    """Set the first shop item, or item-might when present, to buy price zero."""
    path = game_dir / "world" / "shop.json"
    doc = json.loads(path.read_text(encoding="utf-8"))
    items = doc.get("items", {})
    if not isinstance(items, dict) or not items:
        raise RuntimeError("shop.json has no items to break")
    item_id = "item-might" if "item-might" in items else next(iter(items))
    row = items[item_id]
    if not isinstance(row, dict):
        raise TypeError(f"shop.json row for {item_id} is not an object")
    row["buy"] = 0
    _write_json(path, doc)


def _break_chest_restore(game_dir: Path) -> None:
    """Drop saved per-character chest state when the character is written."""
    path = game_dir / "server" / "world_rules.gd"
    text = path.read_text(encoding="utf-8")
    old = '"interactive_taken": _interactive_taken_of(p).keys(),'
    new = '"interactive_taken": [],'
    if old not in text:
        raise RuntimeError("world_rules.gd has no saved chest line to break")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def _break_crowd_limit(game_dir: Path) -> None:
    """Raise the crowd limit above the natural peak-hour crowd."""
    path = game_dir / "server" / "world_life.gd"
    text = path.read_text(encoding="utf-8")
    match = re.search(r"^const MAX_CROWD := (\d+)$", text, flags=re.MULTILINE)
    if match is None:
        raise RuntimeError("world_life.gd has no MAX_CROWD limit to break")
    raised = int(match.group(1)) + 3
    updated = text[: match.start()] + f"const MAX_CROWD := {raised}" + text[match.end() :]
    path.write_text(updated, encoding="utf-8")


BREAKS: tuple[Break, ...] = (
    Break(
        break_id="exit_mismatch",
        description="town wild gate has no matching return exit",
        rel_path="world/areas.json",
        expected="travel check failed: exit town -> wild",
        apply=_break_exit_pair,
    ),
    Break(
        break_id="rest_tile_wrong",
        description="town map rest tile is moved",
        rel_path="world/maps/town.txt",
        expected="rest check failed: town rest tile is",
        apply=_break_rest_tile,
    ),
    Break(
        break_id="shop_zero_price",
        description="shop item buy price is zero",
        rel_path="world/shop.json",
        expected="shop check failed: buy price",
        apply=_break_shop_price,
    ),
    Break(
        break_id="chest_restore_lost",
        description="saved chest state is not restored after restart",
        rel_path="server/world_rules.gd",
        expected="persistence check failed:",
        apply=_break_chest_restore,
    ),
    Break(
        break_id="crowd_limit_raised",
        description="crowd limit is raised past the peak-hour check",
        rel_path="server/world_life.gd",
        expected="crowd limit check failed: town crowd at peak hour",
        apply=_break_crowd_limit,
    ),
)


def resolve_godot(explicit: str | None = None) -> str:
    if explicit:
        return explicit
    env = os.environ.get("GODOT_BIN", "").strip()
    if env:
        return env
    for name in ("godot", "godot4"):
        found = shutil.which(name)
        if found:
            return found
    raise RuntimeError("no Godot binary found; pass --godot or set GODOT_BIN")


def copy_game(source_repo: Path, dest_root: Path) -> Path:
    source = source_repo / "game"
    if not source.is_dir():
        raise RuntimeError(f"no game folder at {source}")
    dest = dest_root / "game"
    shutil.copytree(source, dest)
    return dest


def _failure_lines(output: str) -> list[str]:
    lines = []
    for raw_line in output.splitlines():
        line = raw_line.strip()
        for prefix in ("PLAY THROUGH FAIL:", "GUIDE FAIL:"):
            if line.startswith(prefix):
                lines.append(line[len(prefix) :].strip())
    return lines


def _restore_file(path: Path, original: bytes) -> None:
    path.write_bytes(original)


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
    temp_root = Path(tempfile.mkdtemp(prefix="play-through-breaks-"))
    game_copy = copy_game(source_repo, temp_root)
    results: list[BreakResult] = []
    try:
        for br in chosen:
            target = game_copy / br.rel_path
            original = target.read_bytes()
            result = BreakResult(br.break_id, br.description, False, "")
            try:
                try:
                    br.apply(game_copy)
                except Exception as exc:  # noqa: BLE001 - report any bad break clearly
                    result.detail = f"could not apply break: {exc}"
                    say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
                    results.append(result)
                    continue
                if target.read_bytes() == original:
                    result.detail = f"break did not change {br.rel_path}"
                    say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
                    results.append(result)
                    continue
                try:
                    proc = subprocess.run(
                        [
                            selected_godot,
                            "--headless",
                            "--path",
                            str(game_copy),
                            "--script",
                            PLAY_SCRIPT,
                        ],
                        cwd=str(temp_root),
                        stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT,
                        text=True,
                        timeout=timeout,
                        check=False,
                    )
                except subprocess.TimeoutExpired:
                    result.detail = f"play through check timed out after {timeout}s"
                    say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
                    results.append(result)
                    continue
                result.returncode = proc.returncode
                output = proc.stdout or ""
                failures = _failure_lines(output)
                matched = [line for line in failures if br.expected in line]
                if proc.returncode == 0 or "PLAY THROUGH OK" in output:
                    result.detail = "play through check passed with the break applied"
                    say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
                elif not failures:
                    tail = " | ".join(output.strip().splitlines()[-3:])
                    result.detail = f"no PLAY THROUGH FAIL line in the output: {tail}"
                    say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
                elif not matched:
                    result.detail = (
                        f"failure line does not name the break; expected '{br.expected}', got: "
                        + " | ".join(failures[:3])
                    )
                    say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
                else:
                    result.ok = True
                    result.detail = "PLAY THROUGH FAIL: " + matched[0]
                    say(f"BREAK OK [{br.break_id}] {br.description}: {result.detail}")
                results.append(result)
            finally:
                _restore_file(target, original)
                restored = target.read_bytes() == original
                if not restored:
                    result.ok = False
                    result.detail = f"failed to restore {br.rel_path} in the temp copy"
                    say(f"RESTORE FAILED [{br.break_id}]")
                else:
                    say(f"RESTORED [{br.break_id}] {br.rel_path}")
    finally:
        if keep:
            say(f"KEPT {temp_root}")
        else:
            shutil.rmtree(temp_root, ignore_errors=True)
    return results, (temp_root if keep else None)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=None, help="Godot binary (default: GODOT_BIN or PATH)")
    parser.add_argument("--source", default=str(ROOT), help="repository root to copy")
    parser.add_argument("--only", action="append", default=[], help="run only this break id")
    parser.add_argument("--timeout", type=int, default=300, help="seconds per play check")
    parser.add_argument("--keep", action="store_true", help="keep the temp copy and print its path")
    parser.add_argument("--list", action="store_true", help="list the break ids and exit")
    args = parser.parse_args(argv)
    if args.list:
        for br in BREAKS:
            print(f"{br.break_id}: {br.description}")
        return 0
    chosen = list(BREAKS)
    if args.only:
        wanted = set(args.only)
        chosen = [br for br in BREAKS if br.break_id in wanted]
        missing = wanted - {br.break_id for br in chosen}
        if missing:
            sys.stderr.write("unknown break id(s): " + ", ".join(sorted(missing)) + "\n")
            return 2
    try:
        results, _ = run_breaks(
            source_repo=Path(args.source).resolve(),
            godot=args.godot,
            breaks=chosen,
            timeout=args.timeout,
            keep=args.keep,
        )
    except (OSError, RuntimeError, ValueError) as exc:
        sys.stderr.write(f"play_breaks: {exc}\n")
        return 1
    failed = [result for result in results if not result.ok]
    if failed:
        print(f"BREAKS FAILED: {len(failed)} of {len(results)}")
        return 1
    print(f"ALL BREAKS OK: {len(results)} of {len(results)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
