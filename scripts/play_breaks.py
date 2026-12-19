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
import stat
import subprocess
import sys
import tempfile
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLAY_SCRIPT = "res://tests/play_through_check.gd"
MAX_SOURCE_FILES = 5000
MAX_SOURCE_TOTAL_BYTES = 64 * 1024 * 1024
MAX_SOURCE_FILE_BYTES = 8 * 1024 * 1024
MAX_JSON_BYTES = 1 * 1024 * 1024
MAX_TEXT_BYTES = 1 * 1024 * 1024
MAX_TIMEOUT = 3600
SAVED_CHEST_LINE = '"interactive_taken": _interactive_taken_of(p).keys(),'
REST_HEADER_RE = re.compile(r"^# rest: (\d+) (\d+)$", flags=re.MULTILINE)
CROWD_LINE_RE = re.compile(r"^const MAX_CROWD := (\d+)$", flags=re.MULTILINE)


class ToolError(RuntimeError):
    """A plain, safe error that can be shown to the user."""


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


def _safe_source_path(source_repo: Path | str) -> Path:
    if not str(source_repo).strip():
        raise ToolError("source path is not allowed")
    try:
        raw = Path(source_repo)
    except TypeError:
        raise ToolError("source path is not allowed") from None
    if ".." in raw.parts:
        raise ToolError("source path is not allowed")
    try:
        absolute = Path(os.path.abspath(raw))
        resolved = raw.resolve(strict=False)
    except (OSError, RuntimeError):
        raise ToolError("source path is not allowed") from None
    if resolved != absolute:
        raise ToolError("source path is not allowed")
    return absolute


def _collect_tree(game_dir: Path) -> list[Path]:
    if game_dir.is_symlink():
        raise ToolError("game folder is not allowed")
    if not game_dir.exists() or not game_dir.is_dir():
        raise ToolError("game folder is missing")
    files: list[Path] = []
    total = 0
    stack: list[tuple[Path, Path]] = [(game_dir, Path())]
    while stack:
        directory, rel = stack.pop()
        try:
            with os.scandir(directory) as entries:
                rows = list(entries)
        except OSError:
            raise ToolError("game folder cannot be read") from None
        for entry in rows:
            rel_path = rel / entry.name
            try:
                info = entry.stat(follow_symlinks=False)
            except OSError:
                raise ToolError("game folder cannot be read") from None
            mode = info.st_mode
            if stat.S_ISLNK(mode):
                raise ToolError("game folder contains a symlink")
            if stat.S_ISDIR(mode):
                stack.append((Path(entry.path), rel_path))
            elif stat.S_ISREG(mode):
                files.append(rel_path)
                if len(files) > MAX_SOURCE_FILES:
                    raise ToolError("game folder has too many files")
                total += info.st_size
                if total > MAX_SOURCE_TOTAL_BYTES:
                    raise ToolError("game folder is too large")
                if info.st_size > MAX_SOURCE_FILE_BYTES:
                    raise ToolError("game file is too large")
            else:
                raise ToolError("game folder contains an unsupported file")
    return sorted(files)


def _read_limited(path: Path, limit: int, label: str) -> bytes:
    try:
        info = path.stat()
    except FileNotFoundError:
        raise ToolError(f"{label} is missing") from None
    except OSError:
        raise ToolError(f"{label} cannot be read") from None
    if not stat.S_ISREG(info.st_mode):
        raise ToolError(f"{label} is missing")
    if info.st_size > limit:
        raise ToolError(f"{label} is too large")
    try:
        return path.read_bytes()
    except OSError:
        raise ToolError(f"{label} cannot be read") from None


def _decode_text(raw: bytes, label: str) -> str:
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        raise ToolError(f"{label} is not valid text") from None


def _parse_json(raw: bytes, label: str) -> dict:
    try:
        doc = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError, RecursionError):
        raise ToolError(f"{label} is not valid JSON") from None
    if not isinstance(doc, dict):
        raise ToolError(f"{label} must be an object")
    return doc


def _read_json_file(path: Path, label: str) -> dict:
    return _parse_json(_read_limited(path, MAX_JSON_BYTES, label), label)


def _validate_inputs(game_dir: Path) -> None:
    areas = _read_json_file(game_dir / "world" / "areas.json", "areas config")
    area_rows = areas.get("areas")
    if not isinstance(area_rows, list):
        raise ToolError("areas config must have an areas list")
    found_return = False
    for area in area_rows:
        if not isinstance(area, dict):
            raise ToolError("areas config has a bad area row")
        if "id" in area and not isinstance(area["id"], str):
            raise ToolError("areas config has a bad area id")
        exits = area.get("exits", [])
        if not isinstance(exits, list):
            raise ToolError("areas config has a bad exits list")
        for exit_row in exits:
            if not isinstance(exit_row, dict):
                raise ToolError("areas config has a bad exit row")
            if "to" in exit_row and not isinstance(exit_row["to"], str):
                raise ToolError("areas config has a bad exit target")
            if area.get("id") == "wild" and exit_row.get("to") == "town":
                found_return = True
    if not found_return:
        raise ToolError("areas config has no wild -> town exit")

    shop = _read_json_file(game_dir / "world" / "shop.json", "shop config")
    items = shop.get("items")
    if not isinstance(items, dict) or not items:
        raise ToolError("shop config must have an items object")
    for row in items.values():
        if not isinstance(row, dict):
            raise ToolError("shop config has a bad item row")

    town = _decode_text(
        _read_limited(game_dir / "world" / "maps" / "town.txt", MAX_TEXT_BYTES, "town map"),
        "town map",
    )
    if REST_HEADER_RE.search(town) is None:
        raise ToolError("town map has no rest header")

    rules = _decode_text(
        _read_limited(game_dir / "server" / "world_rules.gd", MAX_TEXT_BYTES, "world rules"),
        "world rules",
    )
    if SAVED_CHEST_LINE not in rules:
        raise ToolError("world rules has no saved chest line")

    life = _decode_text(
        _read_limited(game_dir / "server" / "world_life.gd", MAX_TEXT_BYTES, "world life"),
        "world life",
    )
    if CROWD_LINE_RE.search(life) is None:
        raise ToolError("world life has no crowd limit")

    play_check = _read_limited(
        game_dir / "tests" / "play_through_check.gd", MAX_TEXT_BYTES, "play through check"
    )
    if not play_check.strip():
        raise ToolError("play through check is empty")
    _decode_text(play_check, "play through check")


def resolve_godot(explicit: str | None = None) -> str:
    if explicit:
        candidate = explicit
    else:
        candidate = os.environ.get("GODOT_BIN", "").strip()
        if not candidate:
            for name in ("godot", "godot4"):
                found = shutil.which(name)
                if found:
                    candidate = found
                    break
    if not candidate:
        raise ToolError("no Godot binary found; pass --godot or set GODOT_BIN")
    try:
        info = Path(candidate).stat()
    except OSError:
        raise ToolError("Godot binary is not available") from None
    if not stat.S_ISREG(info.st_mode) or not os.access(candidate, os.X_OK):
        raise ToolError("Godot binary is not executable")
    return candidate


def copy_game(source_repo: Path, dest_root: Path) -> Path:
    source_root = _safe_source_path(source_repo)
    source = source_root / "game"
    files = _collect_tree(source)
    dest = dest_root / "game"
    try:
        dest.mkdir(parents=True, exist_ok=False)
    except OSError:
        raise ToolError("game folder cannot be copied") from None
    for rel in files:
        target = dest / rel
        try:
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source / rel, target)
        except OSError:
            raise ToolError("game folder cannot be copied") from None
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
    if path.is_symlink():
        path.unlink()
    path.write_bytes(original)


def _break_target(game_copy: Path, rel_path: str) -> Path:
    try:
        rel = Path(rel_path)
    except TypeError:
        raise ToolError("break path is not allowed") from None
    if rel.is_absolute() or not rel.parts or ".." in rel.parts:
        raise ToolError("break path is not allowed")
    target = game_copy / rel
    if target.is_symlink():
        raise ToolError("break path is not allowed")
    return target


def _run_one_break(
    br: Break,
    game_copy: Path,
    selected_godot: str,
    timeout: int,
    say: Callable[[str], None],
) -> BreakResult:
    result = BreakResult(br.break_id, br.description, False, "")
    try:
        target = _break_target(game_copy, br.rel_path)
        original = target.read_bytes()
    except (OSError, ToolError):
        result.detail = "target file is missing or unreadable"
        say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
        return result
    try:
        try:
            br.apply(game_copy)
        except Exception:  # noqa: BLE001 - report any bad break clearly
            result.detail = "could not apply break"
            say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        try:
            target_after = _break_target(game_copy, br.rel_path)
            changed = target_after.read_bytes() != original
        except (OSError, ToolError):
            result.detail = "break left the target file missing or unreadable"
            say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        if not changed:
            result.detail = f"break did not change {br.rel_path}"
            say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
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
                cwd=str(game_copy.parent),
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                timeout=timeout,
                check=False,
            )
        except subprocess.TimeoutExpired:
            result.detail = f"play through check timed out after {timeout}s"
            say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        except OSError:
            result.detail = "could not run Godot"
            say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
            return result
        result.returncode = proc.returncode
        output = proc.stdout or ""
        failures = _failure_lines(output)
        matched = [line for line in failures if br.expected in line]
        if proc.returncode == 0 or "PLAY THROUGH OK" in output:
            result.detail = "play through check passed with the break applied"
            say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
        elif not failures:
            result.detail = "no PLAY THROUGH FAIL line in the output"
            say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
        elif not matched:
            result.detail = f"failure line does not name the break; expected '{br.expected}'"
            say(f"BREAK FAILED [{br.break_id}]: {result.detail}")
        else:
            result.ok = True
            result.detail = f"PLAY THROUGH FAIL: {br.expected}"
            say(f"BREAK OK [{br.break_id}] {br.description}: {result.detail}")
        return result
    finally:
        try:
            _restore_file(target, original)
            restored = not target.is_symlink() and target.read_bytes() == original
        except OSError:
            restored = False
        if not restored:
            result.ok = False
            result.detail = f"failed to restore {br.rel_path} in the temp copy"
            say(f"RESTORE FAILED [{br.break_id}]")
        else:
            say(f"RESTORED [{br.break_id}] {br.rel_path}")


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
    _validate_inputs(source_game)
    temp_root: Path | None = None
    results: list[BreakResult] = []
    try:
        temp_root = Path(tempfile.mkdtemp(prefix="play-through-breaks-"))
        game_copy = copy_game(source_root, temp_root)
        for br in chosen:
            results.append(_run_one_break(br, game_copy, selected_godot, timeout, say))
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
    parser.add_argument(
        "--timeout", type=_positive_timeout, default=300, help="seconds per play check"
    )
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
        print(f"BREAKS FAILED: {len(failed)} of {len(results)}")
        return 1
    print(f"ALL BREAKS OK: {len(results)} of {len(results)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
