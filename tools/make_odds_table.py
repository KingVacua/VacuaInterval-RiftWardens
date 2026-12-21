"""Regenerate game/tables/odds.json from game/fight/odds.gd.

The values come from the pure odds function through game/tables/odds_reader.gd
inside a headless Godot run. The output is deterministic, with fixed key order
and two-space indentation, so repeated runs write identical bytes.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT / "game" / "tables" / "odds.json"
BEGIN_MARK = "ODDS_TABLE_BEGIN"
END_MARK = "ODDS_TABLE_END"


def _fail(message: str) -> int:
    print(f"Error: {message}", file=sys.stderr)
    return 1


def _find_godot() -> str:
    env = os.environ.get("GODOT_BIN", "").strip()
    if env:
        return env
    found = shutil.which("godot")
    if found:
        return found
    return ""


def _load_doc(godot: str) -> tuple[dict | None, str]:
    try:
        proc = subprocess.run(
            [
                godot,
                "--headless",
                "--path",
                str(ROOT / "game"),
                "--script",
                "res://fight/odds_dump.gd",
            ],
            cwd=ROOT,
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None, "could not run Godot to build the odds table"
    if proc.returncode != 0:
        return None, "Godot failed to build the odds table"
    lines = proc.stdout.splitlines()
    if BEGIN_MARK not in lines or END_MARK not in lines:
        return None, "Godot printed no odds table markers"
    start = lines.index(BEGIN_MARK) + 1
    end = lines.index(END_MARK)
    if end <= start:
        return None, "Godot printed an empty odds table"
    try:
        doc = json.loads("\n".join(lines[start:end]))
    except json.JSONDecodeError:
        return None, "Godot printed an invalid odds table"
    if not isinstance(doc, dict) or not isinstance(doc.get("cells"), dict):
        return None, "Godot printed an odds table without cells"
    return doc, ""


def _validate(doc: dict) -> str:
    cells = doc.get("cells")
    kinds = doc.get("move_kinds")
    postures = doc.get("postures")
    if not isinstance(cells, dict) or not isinstance(kinds, list) or not isinstance(postures, list):
        return "odds table has no rows or columns"
    if set(cells.keys()) != set(kinds):
        return "odds table rows do not match move kinds"
    for kind in kinds:
        row = cells.get(kind)
        if not isinstance(row, dict) or set(row.keys()) != set(postures):
            return f"odds table row is incomplete: {kind}"
        for posture in postures:
            cell = row.get(posture)
            if not isinstance(cell, dict):
                return f"odds table cell is not an object: {kind} {posture}"
            for key in ("land", "block"):
                value = cell.get(key)
                if not isinstance(value, int) or isinstance(value, bool) or not 0 <= value <= 100:
                    return f"odds table {key} is not a percent: {kind} {posture}"
    return ""


def _write_atomic(text: str) -> str:
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    temp_name = ""
    try:
        with tempfile.NamedTemporaryFile(
            "w", encoding="utf-8", newline="\n", dir=OUT_PATH.parent, delete=False
        ) as handle:
            temp_name = handle.name
            handle.write(text)
        os.replace(temp_name, OUT_PATH)
    except OSError:
        if temp_name:
            try:
                os.unlink(temp_name)
            except OSError:
                pass
        return "could not write game/tables/odds.json"
    return ""


def main() -> int:
    if len(sys.argv) != 1:
        return _fail("no arguments are accepted")
    godot = _find_godot()
    if not godot:
        return _fail("Godot binary not found; put godot on PATH or set GODOT_BIN")
    doc, error = _load_doc(godot)
    if doc is None:
        return _fail(error)
    error = _validate(doc)
    if error:
        return _fail(error)
    text = json.dumps(doc, indent=2, ensure_ascii=False) + "\n"
    error = _write_atomic(text)
    if error:
        return _fail(error)
    print("wrote game/tables/odds.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
