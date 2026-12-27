"""Fail loudly when the 3D world render produced no usable screenshots.

Usage:
    python3 game/tools/check_3d_screenshots.py [screenshot-dir]

The default folder is docs/screenshots/3d. Every fixed shot must exist, be a
real PNG, be at least 640 by 360 pixels, and stay under 500 KB so the pictures
do not push the repository page or a feed over its size budget. On success the
check prints one line that starts with "SHOTS CHECK OK" and exits 0. Any
missing, empty, broken or oversized picture prints one plain error line and
exits 1.
"""

from __future__ import annotations

import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_DIR = ROOT / "docs" / "screenshots" / "3d"
SHOT_NAMES = [
    "3d-world-default.png",
    "3d-world-close.png",
    "3d-world-far.png",
    "3d-world-two-players.png",
    "3d-town-square-low.png",
    "3d-town-street-side.png",
    "3d-town-rooftops-high.png",
    "3d-town-two-players-street.png",
    "3d-town-night.png",
    "3d-town-wall-corner.png",
    "3d-town-prompt-square.png",
    "3d-town-interior.png",
    "3d-town-training-yard.png",
    "3d-town-training-combat-log.png",
    "3d-town-skills-panel.png",
    "3d-settings-controls.png",
    "3d-settings-display.png",
    "3d-manual.png",
    "3d-shore-arrival.png",
    "3d-shore-stone-close.png",
    "3d-shore-rest.png",
    "3d-shore-gate-closed.png",
    "3d-shore-gate-open.png",
    "3d-shore-stone-found.png",
    "3d-shore-back-to-town.png",
    "3d-forge-in-town.png",
    "3d-forge-close.png",
    "3d-forge-view-parts.png",
    "3d-forge-weapon-panel.png",
    "3d-forge-traits.png",
    "3d-forge-enhance.png",
    "3d-forge-harden.png",
    "3d-forge-law-refusal.png",
    "3d-pet-house.png",
    "3d-pet-panel.png",
    "3d-pet-tame.png",
    "3d-pet-capture.png",
    "3d-pet-capture-refusal.png",
    "3d-magic-hidden-mark.png",
    "3d-magic-teacher.png",
    "3d-magic-old-text.png",
    "3d-magic-light.png",
    "3d-magic-panel.png",
]
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
MIN_BYTES = 4096
MAX_BYTES = 500 * 1024
MIN_WIDTH = 640
MIN_HEIGHT = 360


def png_size(data: bytes) -> tuple[int, int] | None:
    """Return the width and height from a PNG IHDR chunk, or None."""
    if len(data) < 24 or data[:8] != PNG_SIGNATURE or data[12:16] != b"IHDR":
        return None
    width, height = struct.unpack(">II", data[16:24])
    return width, height


def check_dir(shot_dir: Path) -> list[str]:
    """Return a list of plain problems for the screenshot folder."""
    problems: list[str] = []
    if not shot_dir.is_dir():
        return [f"screenshot folder is missing: {shot_dir}"]
    for name in SHOT_NAMES:
        path = shot_dir / name
        if not path.is_file():
            problems.append(f"screenshot is missing: {name}")
            continue
        data = path.read_bytes()
        size = len(data)
        if size < MIN_BYTES:
            problems.append(f"screenshot is empty or too small: {name} ({size} bytes)")
            continue
        if size >= MAX_BYTES:
            problems.append(
                f"screenshot is over 500 KB: {name} ({size} bytes)"
            )
            continue
        dims = png_size(data)
        if dims is None:
            problems.append(f"screenshot is not a valid PNG: {name}")
            continue
        width, height = dims
        if width < MIN_WIDTH or height < MIN_HEIGHT:
            problems.append(
                f"screenshot is smaller than {MIN_WIDTH} by {MIN_HEIGHT}: {name} ({width} by {height})"
            )
    return problems


def main(argv: list[str]) -> int:
    shot_dir = Path(argv[1]) if len(argv) > 1 else DEFAULT_DIR
    problems = check_dir(shot_dir)
    if problems:
        for problem in problems:
            print(f"Error: {problem}", file=sys.stderr)
        return 1
    print(f"SHOTS CHECK OK {len(SHOT_NAMES)} screenshots in {shot_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
