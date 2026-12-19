#!/usr/bin/env python3
"""Draw the deterministic 16 x 16 pixel art sample and its notes.

Plain Python only. No outside images, no randomness and no timestamps, so the
PNG and Markdown bytes are the same on every run. The script presents four
palette options (dawn, day, dusk, night) and names no palette as the choice.
"""

import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PNG_PATH = ROOT / "docs" / "art" / "art-sample.png"
MD_PATH = ROOT / "docs" / "art" / "art-sample.md"

TILE = 16
SCALE = 4
MARGIN = 8
ROW_GAP = 8
SWATCH_HEIGHT = 12

ROLES = [
    "outline",
    "ground",
    "ground_light",
    "ground_dark",
    "road",
    "road_light",
    "grass",
    "grass_light",
    "grass_dark",
    "pavement",
    "pavement_light",
    "pavement_shadow",
    "wall_top",
    "wall_top_light",
    "wall_front",
    "wall_front_dark",
    "wall_mortar",
    "door",
    "door_light",
    "window",
    "window_light",
    "window_dark",
    "roof",
    "roof_light",
    "roof_dark",
    "tree",
    "tree_light",
    "tree_dark",
    "trunk",
    "water",
    "water_light",
    "shadow",
    "shadow_soft",
    "highlight",
    "highlight_mid",
    "highlight_soft",
]

PALETTES = {
    "dawn": {
        "outline": "#2b2438",
        "ground": "#8d7f86",
        "ground_light": "#b3a3a0",
        "ground_dark": "#6d606f",
        "road": "#9e8f92",
        "road_light": "#c7b6b2",
        "grass": "#6f8a72",
        "grass_light": "#93aa86",
        "grass_dark": "#536b61",
        "pavement": "#b0a0a3",
        "pavement_light": "#d4c4bd",
        "pavement_shadow": "#85767f",
        "wall_top": "#d7b6a0",
        "wall_top_light": "#f2d4b9",
        "wall_front": "#a97f7a",
        "wall_front_dark": "#7f5d64",
        "wall_mortar": "#c39a8c",
        "door": "#7c5361",
        "door_light": "#b38383",
        "window": "#89a6b8",
        "window_light": "#d3dfe2",
        "window_dark": "#5e768f",
        "roof": "#8d6478",
        "roof_light": "#b88893",
        "roof_dark": "#614756",
        "tree": "#617f77",
        "tree_light": "#91aa92",
        "tree_dark": "#415f5f",
        "trunk": "#72555a",
        "water": "#7290a6",
        "water_light": "#b0c4cf",
        "shadow": "#3d334b",
        "shadow_soft": "#615269",
        "highlight": "#fff0d8",
        "highlight_mid": "#f0d6c0",
        "highlight_soft": "#d9b9ad",
    },
    "day": {
        "outline": "#263238",
        "ground": "#a89474",
        "ground_light": "#c9b792",
        "ground_dark": "#87745b",
        "road": "#8e8a82",
        "road_light": "#bdb8ac",
        "grass": "#5f9a55",
        "grass_light": "#8fc272",
        "grass_dark": "#3f7445",
        "pavement": "#b5b5ad",
        "pavement_light": "#d9d7c9",
        "pavement_shadow": "#8f9190",
        "wall_top": "#e3c090",
        "wall_top_light": "#f7dfb0",
        "wall_front": "#b57e59",
        "wall_front_dark": "#87573f",
        "wall_mortar": "#caa079",
        "door": "#7c5537",
        "door_light": "#b78256",
        "window": "#6e9fb5",
        "window_light": "#cbe8ed",
        "window_dark": "#426b85",
        "roof": "#9c5a4c",
        "roof_light": "#c27d66",
        "roof_dark": "#6d3d37",
        "tree": "#4c874f",
        "tree_light": "#76b56d",
        "tree_dark": "#2f623e",
        "trunk": "#745137",
        "water": "#4f8ea8",
        "water_light": "#a6d5de",
        "shadow": "#3c4235",
        "shadow_soft": "#666952",
        "highlight": "#fff8d9",
        "highlight_mid": "#f2e5bd",
        "highlight_soft": "#d9c99f",
    },
    "dusk": {
        "outline": "#261b36",
        "ground": "#7c6579",
        "ground_light": "#a1838c",
        "ground_dark": "#58495f",
        "road": "#72647a",
        "road_light": "#a08b97",
        "grass": "#5b6d5c",
        "grass_light": "#818b6b",
        "grass_dark": "#3a4b47",
        "pavement": "#8f7a87",
        "pavement_light": "#c09a9c",
        "pavement_shadow": "#655568",
        "wall_top": "#d69073",
        "wall_top_light": "#f4b88e",
        "wall_front": "#9c5f63",
        "wall_front_dark": "#6d3f4e",
        "wall_mortar": "#b97973",
        "door": "#643c4f",
        "door_light": "#9f626e",
        "window": "#c98f72",
        "window_light": "#f3cf9f",
        "window_dark": "#8a5c73",
        "roof": "#6f4d69",
        "roof_light": "#9a6b81",
        "roof_dark": "#49304d",
        "tree": "#455d58",
        "tree_light": "#6c7d68",
        "tree_dark": "#2c4247",
        "trunk": "#5c3f4c",
        "water": "#5c6b8f",
        "water_light": "#a48fa7",
        "shadow": "#2e223f",
        "shadow_soft": "#51405e",
        "highlight": "#ffe0ba",
        "highlight_mid": "#eebc98",
        "highlight_soft": "#c99486",
    },
    "night": {
        "outline": "#101626",
        "ground": "#3e465a",
        "ground_light": "#5b6478",
        "ground_dark": "#2d3448",
        "road": "#3d455b",
        "road_light": "#5c6884",
        "grass": "#2f4b4c",
        "grass_light": "#476a61",
        "grass_dark": "#22383c",
        "pavement": "#4b5368",
        "pavement_light": "#6f7a8d",
        "pavement_shadow": "#333b50",
        "wall_top": "#6c7088",
        "wall_top_light": "#9096ad",
        "wall_front": "#464c68",
        "wall_front_dark": "#30364f",
        "wall_mortar": "#5a607c",
        "door": "#343a55",
        "door_light": "#5a6382",
        "window": "#d6c27c",
        "window_light": "#fff0b8",
        "window_dark": "#8e7c57",
        "roof": "#383e5c",
        "roof_light": "#565d7f",
        "roof_dark": "#242a44",
        "tree": "#294446",
        "tree_light": "#41615a",
        "tree_dark": "#1a3037",
        "trunk": "#373047",
        "water": "#2f4568",
        "water_light": "#5f7fa5",
        "shadow": "#12182b",
        "shadow_soft": "#232a42",
        "highlight": "#e8f0ff",
        "highlight_mid": "#b6c6e8",
        "highlight_soft": "#7e91ba",
    },
}

TILE_DESCRIPTIONS = [
    ("floor_grain", "Floor tile with light grain: small lighter and darker grains on a quiet base."),
    ("wall_top_front", "Wall tile with a lit top face, a darker front face and mortar courses for depth."),
    ("shadow_edge", "Floor tile with a soft cast shadow edge and a pale lit edge beside it."),
    ("soft_highlight", "Pavement tile with a stepped soft highlight and a quiet corner shadow."),
    ("road", "Road tile with flat ruts and small light stones."),
    ("pavement", "Pavement slab with joints, a lit top edge and a shaded seam."),
    ("grass", "Grass tile with short blades in light and dark steps."),
    ("water", "Water tile with broken light wave lines."),
    ("door", "Door tile with a wall top edge, dark frame, panel and small handle highlight."),
    ("window", "Window tile with a wall top face, frame, glass and a diagonal shine."),
    ("roof", "Roof tile with a lit ridge, overlapping shingles and a dark lower edge."),
    ("tree", "Tree tile with layered canopy light and shade, a trunk and a soft ground shadow."),
]


def _blank(role):
    return [[role for _ in range(TILE)] for _ in range(TILE)]


def _set(grid, x, y, role):
    if 0 <= x < TILE and 0 <= y < TILE:
        grid[y][x] = role


def _tile_floor_grain():
    grid = _blank("ground")
    light = [(2, 3), (3, 3), (8, 2), (12, 5), (13, 5), (5, 8), (6, 8), (10, 10), (2, 12), (11, 13)]
    dark = [(7, 14), (14, 1), (1, 9), (9, 6)]
    for x, y in light:
        _set(grid, x, y, "ground_light")
    for x, y in dark:
        _set(grid, x, y, "ground_dark")
    return grid


def _tile_wall_top_front():
    grid = _blank("wall_front")
    for y in range(5):
        for x in range(TILE):
            grid[y][x] = "wall_top"
    for x in range(TILE):
        _set(grid, x, 0, "wall_top_light")
        _set(grid, x, 4, "wall_front_dark")
        _set(grid, x, 9, "wall_mortar")
        _set(grid, x, 13, "wall_front_dark")
    for y in range(5, 16):
        for x in range(TILE):
            if x % 8 == 3 and y < 9:
                _set(grid, x, y, "wall_mortar")
            if x % 8 == 7 and 10 <= y < 13:
                _set(grid, x, y, "wall_mortar")
            if x % 8 == 3 and y >= 14:
                _set(grid, x, y, "wall_mortar")
    for x in range(TILE):
        _set(grid, x, 15, "wall_front_dark")
    return grid


def _tile_shadow_edge():
    grid = _blank("ground")
    for y in range(TILE):
        for x in range(TILE):
            if x >= 13 or y >= 13:
                grid[y][x] = "shadow"
            elif x >= 10 or y >= 10:
                grid[y][x] = "shadow_soft"
    for x in range(8):
        _set(grid, x, 9, "ground_light")
    for y in range(8):
        _set(grid, 9, y, "ground_light")
    _set(grid, 10, 9, "ground_dark")
    _set(grid, 9, 10, "ground_dark")
    return grid


def _tile_soft_highlight():
    grid = _blank("pavement")
    for x in range(TILE):
        for y in range(TILE):
            dx = x - 7
            dy = y - 7
            distance = dx * dx + dy * dy
            if distance <= 4:
                grid[y][x] = "highlight"
            elif distance <= 11:
                grid[y][x] = "highlight_mid"
            elif distance <= 24:
                grid[y][x] = "highlight_soft"
            elif x >= 11 and y >= 11:
                grid[y][x] = "pavement_shadow"
    for x in range(TILE):
        _set(grid, x, 15, "pavement_shadow")
    for y in range(TILE):
        _set(grid, 15, y, "pavement_shadow")
    return grid


def _tile_road():
    grid = _blank("road")
    for x, y in [(2, 4), (3, 4), (4, 4), (9, 3), (10, 3), (5, 11), (6, 11), (7, 11), (12, 12), (13, 12)]:
        _set(grid, x, y, "road_light")
    for y in (7, 15):
        for x in range(TILE):
            if (x // 4) % 2 == 0:
                _set(grid, x, y, "outline")
    return grid


def _tile_pavement():
    grid = _blank("pavement")
    for x in range(TILE):
        _set(grid, x, 0, "pavement_light")
        _set(grid, x, 8, "pavement_shadow")
        _set(grid, x, 15, "pavement_shadow")
    for y in range(TILE):
        _set(grid, 0, y, "pavement_light")
        _set(grid, 8, y, "pavement_shadow")
    return grid


def _tile_grass():
    grid = _blank("grass")
    light = [(2, 3), (2, 2), (5, 7), (5, 6), (9, 4), (9, 3), (12, 10), (12, 9), (4, 12), (7, 13), (13, 6)]
    dark = [(3, 8), (3, 9), (8, 11), (8, 12), (11, 2), (14, 13), (6, 4)]
    for x, y in light:
        _set(grid, x, y, "grass_light")
    for x, y in dark:
        _set(grid, x, y, "grass_dark")
    return grid


def _tile_water():
    grid = _blank("water")
    for y in (3, 8, 13):
        for x in range(TILE):
            if (x + y) % 5 < 3:
                _set(grid, x, y, "water_light")
    return grid


def _tile_door():
    grid = _tile_wall_top_front()
    for y in range(5, 16):
        for x in range(TILE):
            grid[y][x] = "wall_front" if x < 4 or x > 11 else "door"
    for y in range(5, 16):
        _set(grid, 4, y, "outline")
        _set(grid, 11, y, "outline")
        _set(grid, 8, y, "door_light" if y % 4 != 0 else "outline")
    for x in range(4, 12):
        _set(grid, x, 5, "outline")
        _set(grid, x, 15, "wall_front_dark")
    for y in range(9, 12):
        _set(grid, 9, y, "highlight")
    return grid


def _tile_window():
    grid = _tile_wall_top_front()
    for y in range(4, 13):
        for x in range(2, 14):
            if x in (2, 13) or y in (4, 12):
                grid[y][x] = "outline"
            elif x == 4 and y in (6, 7, 8) or y == 6 and x in (4, 5, 6):
                grid[y][x] = "window_light"
            elif x > 10 and y > 8:
                grid[y][x] = "window_dark"
            else:
                grid[y][x] = "window"
    return grid


def _tile_roof():
    grid = _blank("roof")
    for x in range(TILE):
        _set(grid, x, 0, "roof_light")
        _set(grid, x, 15, "roof_dark")
    for y in (4, 8, 12):
        for x in range(TILE):
            _set(grid, x, y, "roof_dark")
    for y in range(TILE):
        for x in range(TILE):
            if y % 4 == 1 and (x + (y // 4) * 3) % 5 == 0:
                _set(grid, x, y, "roof_light")
    return grid


def _tile_tree():
    grid = _blank("grass")
    for y in range(TILE):
        for x in range(TILE):
            dx = x - 8
            dy = y - 7
            distance = dx * dx + dy * dy
            if distance <= 40:
                if dx + dy > 3:
                    grid[y][x] = "tree_dark"
                elif dx + dy < -4:
                    grid[y][x] = "tree_light"
                else:
                    grid[y][x] = "tree"
    for y in range(10, 16):
        _set(grid, 7, y, "trunk")
        _set(grid, 8, y, "outline")
        if y >= 13:
            _set(grid, 7, y, "shadow")
    for x in range(3, 13):
        _set(grid, x, 15, "shadow_soft")
    return grid


TILE_BUILDERS = {
    "floor_grain": _tile_floor_grain,
    "wall_top_front": _tile_wall_top_front,
    "shadow_edge": _tile_shadow_edge,
    "soft_highlight": _tile_soft_highlight,
    "road": _tile_road,
    "pavement": _tile_pavement,
    "grass": _tile_grass,
    "water": _tile_water,
    "door": _tile_door,
    "window": _tile_window,
    "roof": _tile_roof,
    "tree": _tile_tree,
}


def _rgb(hex_color):
    value = hex_color.lstrip("#")
    if len(value) != 6:
        raise ValueError("bad colour: " + hex_color)
    return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16))


def _check_palettes():
    keys = set(ROLES)
    for name, palette in PALETTES.items():
        if set(palette) != keys:
            raise ValueError(f"palette {name} does not define the same roles")
        for value in palette.values():
            _rgb(value)


def _pixel(tile, x, y, palette):
    return _rgb(palette[tile[y][x]])


def _write_png(path, width, height, rows):
    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    raw = bytearray()
    for row in rows:
        raw.append(0)
        for red, green, blue in row:
            raw.extend((red, green, blue))
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def _render_sheet():
    _check_palettes()
    palette_names = ["dawn", "day", "dusk", "night"]
    tiles = [TILE_BUILDERS[name]() for name, _description in TILE_DESCRIPTIONS]
    sheet_width = len(tiles) * TILE * SCALE
    width = MARGIN * 2 + sheet_width
    row_height = TILE * SCALE + SWATCH_HEIGHT + ROW_GAP
    height = MARGIN * 2 + row_height * len(palette_names)
    background = (20, 22, 28)
    rows = [[background for _ in range(width)] for _ in range(height)]
    for palette_index, palette_name in enumerate(palette_names):
        palette = PALETTES[palette_name]
        top = MARGIN + palette_index * row_height
        for tile_index, grid in enumerate(tiles):
            left = MARGIN + tile_index * TILE * SCALE
            for sy in range(TILE):
                for sx in range(TILE):
                    colour = _pixel(grid, sx, sy, palette)
                    for dy in range(SCALE):
                        row = rows[top + sy * SCALE + dy]
                        for dx in range(SCALE):
                            row[left + sx * SCALE + dx] = colour
        swatch_top = top + TILE * SCALE + 2
        for index, role in enumerate(ROLES):
            left = MARGIN + (sheet_width * index) // len(ROLES)
            right = MARGIN + (sheet_width * (index + 1)) // len(ROLES)
            colour = _rgb(palette[role])
            for y in range(swatch_top, swatch_top + SWATCH_HEIGHT - 2):
                for x in range(left, max(left + 1, right)):
                    rows[y][x] = colour
    return width, height, rows


def _write_markdown():
    lines = [
        "# Art sample",
        "",
        "Generated by `tools/make_art_sample.py` with plain Python and no outside images.",
        "The script is deterministic: every run writes the same bytes.",
        "",
        "Tile size: 16 x 16 pixels. Tiles are drawn at 4x nearest scale in the PNG.",
        "",
        "## Tile sheet and palettes",
        "",
        "![Art sample sheet and four palettes](art-sample.png)",
        "",
        "`art-sample.png` shows the same 16 x 16 tile sheet four times, one row per",
        "palette, top to bottom: dawn, day, dusk, night. Each row is followed by a",
        "palette swatch strip in role order. All four palettes are presented as",
        "options for Jermont to choose from; this sample chooses none of them.",
        "",
        "The sheet shows depth rather than flat squares: `wall_top_front` has a lit",
        "top face and a darker front face, `shadow_edge` has a cast shadow edge,",
        "`soft_highlight` has a stepped soft highlight, and `floor_grain` has a",
        "light grain.",
        "",
        "## Tiles",
        "",
        "| # | Tile | Description |",
        "| --- | --- | --- |",
    ]
    for index, (name, description) in enumerate(TILE_DESCRIPTIONS, start=1):
        lines.append(f"| {index} | `{name}` | {description} |")
    lines.extend(["", "## Palettes", ""])
    for palette_name in ("dawn", "day", "dusk", "night"):
        palette = PALETTES[palette_name]
        lines.extend(
            [
                f"### {palette_name}",
                "",
                "| Role | Color |",
                "| --- | --- |",
            ]
        )
        for role in ROLES:
            lines.append(f"| `{role}` | `{palette[role]}` |")
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def main():
    PNG_PATH.parent.mkdir(parents=True, exist_ok=True)
    width, height, rows = _render_sheet()
    _write_png(PNG_PATH, width, height, rows)
    MD_PATH.write_text(_write_markdown(), encoding="utf-8", newline="\n")
    print(f"Wrote {PNG_PATH.relative_to(ROOT)} ({width}x{height}) and {MD_PATH.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
