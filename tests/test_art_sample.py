"""Byte-stability and content checks for the plain Python art sample."""

import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "tools" / "make_art_sample.py"
PNG = ROOT / "docs" / "art" / "art-sample.png"
MD = ROOT / "docs" / "art" / "art-sample.md"


def _run_script():
    return subprocess.run(
        [sys.executable, str(SCRIPT)],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )


def _png_size(data: bytes):
    assert data.startswith(b"\x89PNG\r\n\x1a\n"), "not a PNG file"
    assert data[12:16] == b"IHDR", "PNG has no IHDR chunk"
    return struct.unpack(">II", data[16:24])


def test_art_sample_is_byte_stable_and_complete():
    assert SCRIPT.is_file(), "tools/make_art_sample.py is missing"
    source = SCRIPT.read_text(encoding="utf-8")
    for forbidden in ("PIL", "Image.open", "import random", "urllib", "requests"):
        assert forbidden not in source, f"art script must be plain Python: {forbidden}"

    if PNG.exists():
        PNG.unlink()
    if MD.exists():
        MD.unlink()

    first = _run_script()
    assert first.returncode == 0, first.stderr + first.stdout
    assert PNG.is_file(), "docs/art/art-sample.png was not written"
    assert MD.is_file(), "docs/art/art-sample.md was not written"
    png_one = PNG.read_bytes()
    md_one = MD.read_bytes()

    second = _run_script()
    assert second.returncode == 0, second.stderr + second.stdout
    assert PNG.read_bytes() == png_one, "PNG bytes changed between runs"
    assert MD.read_bytes() == md_one, "Markdown bytes changed between runs"

    width, height = _png_size(png_one)
    assert width > 0 and height > 0, "PNG has no size"

    text = md_one.decode("utf-8").lower()
    assert "16 x 16" in text or "16x16" in text, "tile size is not recorded"
    for palette_name in ("dawn", "day", "dusk", "night"):
        assert palette_name in text, f"palette missing from sample doc: {palette_name}"
    for tile_name in (
        "floor_grain",
        "wall_top_front",
        "shadow_edge",
        "soft_highlight",
    ):
        assert tile_name in text, f"tile missing from sample doc: {tile_name}"
    assert "winner" not in text, "sample doc must not declare a winning palette"
