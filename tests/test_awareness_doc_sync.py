"""Fixture tests for the awareness doc sync tool and observation guard."""

from __future__ import annotations

import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOL = ROOT / "tools" / "awareness_doc_sync.py"

COPY_FILES = (
    "docs/AWARENESS.md",
    "game/fight/awareness.json",
    "game/fight/awareness.gd",
    "game/fight/fight.gd",
    "tools/awareness_doc_sync.py",
)


def _fixture(tmp_path: Path) -> Path:
    for relative in COPY_FILES:
        target = tmp_path / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / relative, target)
    return tmp_path


def _run(root: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(root / "tools" / "awareness_doc_sync.py"), "--check", "--root", str(root)],
        text=True,
        capture_output=True,
        check=False,
    )


def _replace(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    assert old in text, f"{old!r} not found in {path}"
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def test_correct_doc_passes(tmp_path: Path) -> None:
    root = _fixture(tmp_path)
    result = _run(root)
    assert result.returncode == 0, result.stderr
    assert "AWARENESS DOC SYNC OK: 11 factors, 13 observation claims, 46 placeholders" in result.stdout
    workflow = (ROOT / ".github/workflows/godot.yml").read_text(encoding="utf-8")
    assert "Awareness doc sync check (blocking)" in workflow
    assert "python3 tools/awareness_doc_sync.py --check" in workflow
    assert "AWARENESS DOC SYNC OK" in workflow


def test_renamed_factor_fails(tmp_path: Path) -> None:
    root = _fixture(tmp_path)
    _replace(
        root / "docs/AWARENESS.md",
        "| 2. Weather |",
        "| 2. Climate |",
    )
    result = _run(root)
    assert result.returncode != 0
    assert "docs/AWARENESS.md" in result.stderr
    assert "Climate" in result.stderr
    assert "factor 'weather'" in result.stderr


def test_unlisted_placeholder_fails(tmp_path: Path) -> None:
    root = _fixture(tmp_path)
    _replace(
        root / "game/fight/awareness.json",
        '"wits_point": 2,',
        '"wits_point": "PLACEHOLDER: wits per point",',
    )
    result = _run(root)
    assert result.returncode != 0
    assert "game/fight/awareness.json" in result.stderr
    assert "PLACEHOLDER: value in data is not listed" in result.stderr


def test_stale_allowlist_entry_fails(tmp_path: Path) -> None:
    root = _fixture(tmp_path)
    _replace(
        root / "game/fight/fight.gd",
        'var env_state := {',
        'env["walls"] = 2\n\tvar env_state := {',
    )
    result = _run(root)
    assert result.returncode != 0
    assert "tools/awareness_doc_sync.py" in result.stderr
    assert "allowlist entry is stale" in result.stderr
    assert "supplied by game/fight/fight.gd" in result.stderr


def test_factor_supplied_by_nothing_is_caught(tmp_path: Path) -> None:
    root = _fixture(tmp_path)
    _replace(
        root / "game/fight/fight.gd",
        '\t\t"distance": band(),\n',
        "",
    )
    result = _run(root)
    assert result.returncode != 0
    assert "game/fight/awareness.json" in result.stderr
    assert "factor 'distance' exists in data but has no live supplier" in result.stderr
