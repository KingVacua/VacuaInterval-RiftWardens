#!/usr/bin/env python3
"""Keep the Grey Saddle ruins docs aligned with the place that builds.

Usage:
    python3 tools/ruins_doc_sync.py --check
    python3 tools/ruins_doc_sync.py --write

The tool measures the place from the shared Godot terrain grid, the 3D builder
and the server grid. It never reads a value from the docs to decide the truth.
It then checks every matching numeric claim in docs/RUINS.md and any README
section about the ruins. A sentence with no matching measured number is
skipped. Placeholder choices for Jermont (the placeholder name and the slope
limit) are allowlisted and never fail.

--check fails on drift and prints the file, line, sentence, doc value and real
value for every mismatch. If two docs disagree about one measured value, both
claims fail and the real value is named. --write replaces only the measured
number tokens in docs/RUINS.md; it never edits a sentence, name or placeholder.
"""

from __future__ import annotations

import argparse
import itertools
import json
import math
import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MEASURE_SCRIPT = Path("game") / "tools" / "ruins_measure.gd"
MEASURE_MARKER = "RUINS MEASURE JSON "
DOC_PATH = Path("docs") / "RUINS.md"
README_PATH = Path("README.md")
WRITE_PATH = DOC_PATH

WORDS = {
    "one": 1,
    "two": 2,
    "three": 3,
    "four": 4,
    "five": 5,
    "six": 6,
    "seven": 7,
    "eight": 8,
    "nine": 9,
    "ten": 10,
}
NUMBER_WORDS = {value: word for word, value in WORDS.items()}

# Jermont's open choices. A claim for these metrics is never compared or written.
PLACEHOLDER_METRICS = {"slope_limit_degrees"}
PLACEHOLDER_TEXT = "PLACEHOLDER:"


@dataclass(frozen=True)
class Rule:
    pattern: re.Pattern[str]
    groups: dict[str, tuple[str, str]]
    flags: int = 0


@dataclass
class Claim:
    doc: Path
    line: int
    sentence: str
    metric: str
    formatter: str
    token: str
    value: float
    start: int
    end: int

    @property
    def normalized_value(self) -> float:
        scale = 1000.0 if self.formatter == "km" else 1.0
        return self.value * scale


def _rule(
    pattern: str,
    groups: dict[str, tuple[str, str]],
    flags: int = 0,
) -> Rule:
    return Rule(re.compile(pattern, flags), groups, flags)


RULES: list[Rule] = [
    # The build check output block.
    _rule(
        r"RUINS BUILD size (?P<width_m>\d+) x (?P<depth_m>\d+) m",
        {"width_m": ("width_m", "int"), "depth_m": ("depth_m", "int")},
    ),
    _rule(
        r"RUINS BUILD features (?P<feature_count>\d+) total, "
        r"(?P<manmade_count>\d+) manmade, "
        r"(?P<explained_count>\d+) explained \((?P<explained_percent>[0-9.]+)%\), "
        r"(?P<unexplained_count>\d+) unexplained, "
        r"(?P<natural_or_path_count>\d+) natural/path",
        {
            "feature_count": ("feature_count", "int"),
            "manmade_count": ("manmade_count", "int"),
            "explained_count": ("explained_count", "int"),
            "explained_percent": ("explained_percent", "one"),
            "unexplained_count": ("unexplained_count", "int"),
            "natural_or_path_count": ("natural_or_path_count", "int"),
        },
    ),
    _rule(
        r"RUINS BUILD hill (?P<hill_height_grid_m>[0-9.]+) m, "
        r"flat top (?P<flat_top_diameter_grid_m>[0-9.]+) m, "
        r"ring wall (?P<ring_wall_circumference_grid_m>[0-9.]+) m, "
        r"gorges (?P<gorge_depth_grid_m>[0-9.]+) m, "
        r"outer wall (?P<outer_wall_length_grid_m>[0-9.]+) m, "
        r"pyramid (?P<pyramid_height_grid_m>[0-9.]+) m",
        {
            "hill_height_grid_m": ("hill_height_grid_m", "one"),
            "flat_top_diameter_grid_m": ("flat_top_diameter_grid_m", "one"),
            "ring_wall_circumference_grid_m": ("ring_wall_circumference_grid_m", "one"),
            "gorge_depth_grid_m": ("gorge_depth_grid_m", "one"),
            "outer_wall_length_grid_m": ("outer_wall_length_grid_m", "one"),
            "pyramid_height_grid_m": ("pyramid_height_grid_m", "one"),
        },
    ),
    _rule(
        r"RUINS BUILD chunks (?P<chunk_count>\d+)/(?P<chunk_budget>\d+) "
        r"at (?P<chunk_m>\d+) m, box instances (?P<box_instances>\d+), "
        r"collision shapes (?P<collision_shapes>\d+)",
        {
            "chunk_count": ("chunk_count", "int"),
            "chunk_budget": ("chunk_budget", "int"),
            "chunk_m": ("chunk_m", "int"),
            "box_instances": ("box_instances", "int"),
            "collision_shapes": ("collision_shapes", "int"),
        },
    ),
    _rule(
        r"(?P<chunk_count>\d+)/(?P<chunk_budget>\d+) chunks at "
        r"(?P<chunk_m>\d+) m, (?P<box_instances>\d+) box instances, "
        r"(?P<collision_shapes>\d+) collision shapes",
        {
            "chunk_count": ("chunk_count", "int"),
            "chunk_budget": ("chunk_budget", "int"),
            "chunk_m": ("chunk_m", "int"),
            "box_instances": ("box_instances", "int"),
            "collision_shapes": ("collision_shapes", "int"),
        },
    ),
    # Prose claims.
    _rule(
        r"The area is (?P<width_m>\d+) m east-west by (?P<depth_m>\d+) m "
        r"north-south, with one terrain chunk size\s+of (?P<chunk_m>\d+) m "
        r"\((?P<chunks_x>\d+) x (?P<chunks_z>\d+) = (?P<chunk_budget>\d+) "
        r"chunks at most\)",
        {
            "width_m": ("width_m", "int"),
            "depth_m": ("depth_m", "int"),
            "chunk_m": ("chunk_m", "int"),
            "chunks_x": ("chunks_x", "int"),
            "chunks_z": ("chunks_z", "int"),
            "chunk_budget": ("chunk_budget", "int"),
        },
    ),
    _rule(
        r"(?P<plateau_height_m>\d+) m high central plateau",
        {"plateau_height_m": ("plateau_height_m", "trim")},
    ),
    _rule(
        r"(?P<gorge_count>two|2) side gorges",
        {"gorge_count": ("gorge_count", "word")},
    ),
    _rule(
        r"(?P<gorge_count>two|2) (?P<gorge_depth_grid_m>\d+) m side gorges",
        {
            "gorge_count": ("gorge_count", "word"),
            "gorge_depth_grid_m": ("gorge_depth_grid_m", "one"),
        },
    ),
    _rule(
        r"(?P<terrace_building_count>\d+) terrace buildings",
        {"terrace_building_count": ("terrace_building_count", "int")},
    ),
    _rule(
        r"There are (?P<feature_count>\d+) features:",
        {"feature_count": ("feature_count", "int")},
    ),
    _rule(
        r"(?P<manmade_count>\d+) manmade structures\.\s+"
        r"(?P<explained_count>\d+) have .*?That is "
        r"(?P<explained_percent>[0-9.]+) percent\.",
        {
            "manmade_count": ("manmade_count", "int"),
            "explained_count": ("explained_count", "int"),
            "explained_percent": ("explained_percent", "one"),
        },
        re.DOTALL,
    ),
    _rule(
        r"(?P<unexplained_count>\d+) manmade features are unexplained hooks\.",
        {"unexplained_count": ("unexplained_count", "int")},
    ),
    _rule(
        r"(?P<natural_count>\d+) natural or water features and "
        r"(?P<path_count>\d+) beaten paths\.",
        {
            "natural_count": ("natural_count", "int"),
            "path_count": ("path_count", "int"),
        },
    ),
    _rule(
        r"The wording and meaning of the (?P<unexplained_count>\d+) "
        r"unexplained hooks\.",
        {"unexplained_count": ("unexplained_count", "int")},
    ),
    # Server ownership and grid claims.
    _rule(
        r"One terrain chunk size: `?(?P<chunk_m>\d+) m`?",
        {"chunk_m": ("chunk_m", "int")},
    ),
    _rule(
        r"Chunk budget: `?(?P<chunks_x>\d+) x (?P<chunks_z>\d+) = "
        r"(?P<chunk_budget>\d+)`? chunks",
        {
            "chunks_x": ("chunks_x", "int"),
            "chunks_z": ("chunks_z", "int"),
            "chunk_budget": ("chunk_budget", "int"),
        },
    ),
    _rule(
        r"The grid is (?P<cell_m>\d+) m cells over (?P<width_m>\d+) x "
        r"(?P<depth_m>\d+) m",
        {
            "cell_m": ("cell_m", "int"),
            "width_m": ("width_m", "int"),
            "depth_m": ("depth_m", "int"),
        },
    ),
    _rule(
        r"the (?P<cell_m>\d+) m grid",
        {"cell_m": ("cell_m", "int")},
    ),
    # The scale table, stated data value and grid measurement in each row.
    _rule(
        r"\|\s*Round hill height\s*\|\s*(?P<hill_height_stated_m>[0-9.]+)\s*m\s*\|"
        r"[^\n]*?plateau\s*(?P<plateau_height_m>[0-9.]+)\s*m to hill top\s*"
        r"(?P<hill_top_stated_m>[0-9.]+)\s*m",
        {
            "hill_height_stated_m": ("hill_height_stated_m", "trim"),
            "plateau_height_m": ("plateau_height_m", "trim"),
            "hill_top_stated_m": ("hill_top_stated_m", "trim"),
        },
    ),
    _rule(
        r"\|\s*Flat top diameter\s*\|\s*(?P<flat_top_diameter_stated_m>[0-9.]+)\s*m\s*\|"
        r"[^\n]*?grid measurement is\s*"
        r"(?P<flat_top_diameter_grid_m>[0-9.]+)\s*m",
        {
            "flat_top_diameter_stated_m": ("flat_top_diameter_stated_m", "trim"),
            "flat_top_diameter_grid_m": ("flat_top_diameter_grid_m", "one"),
        },
    ),
    _rule(
        r"grid measurement is [0-9.]+ m at the (?P<cell_m>\d+) m cell",
        {"cell_m": ("cell_m", "int")},
    ),
    _rule(
        r"\|\s*Ring wall circumference\s*\|\s*"
        r"(?P<ring_wall_circumference_stated_m>[0-9.]+)\s*m\s*\|",
        {"ring_wall_circumference_stated_m": ("ring_wall_circumference_stated_m", "trim")},
    ),
    _rule(
        r"(?P<ring_wall_segments>\d+) wall segments around the hill top",
        {"ring_wall_segments": ("ring_wall_segments", "int")},
    ),
    _rule(
        r"\|\s*Gorge depth\s*\|\s*(?P<gorge_depth_stated_m>[0-9.]+)\s*m\s*\|",
        {"gorge_depth_stated_m": ("gorge_depth_stated_m", "trim")},
    ),
    _rule(
        r"\|\s*Main wall height\s*\|\s*(?P<wall_height_m>[0-9.]+)\s*m\s*\|"
        r"[^\n]*?thickness\s*(?P<wall_thickness_m>[0-9.]+)\s*m",
        {
            "wall_height_m": ("wall_height_m", "trim"),
            "wall_thickness_m": ("wall_thickness_m", "trim"),
        },
    ),
    _rule(
        r"\|\s*Outer wall length\s*\|\s*"
        r"(?P<outer_wall_length_stated_m>[0-9.]+)\s*km\s*\|",
        {"outer_wall_length_stated_m": ("outer_wall_length_stated_m", "km")},
    ),
    _rule(
        r"`outer_wall`: (?P<outer_wall_length_stated_m>[0-9.]+) m across the "
        r"plateau with a (?P<outer_gate_width_m>[0-9.]+) m gate",
        {
            "outer_wall_length_stated_m": ("outer_wall_length_stated_m", "trim"),
            "outer_gate_width_m": ("outer_gate_width_m", "trim"),
        },
    ),
    _rule(
        r"\|\s*Pyramid height\s*\|\s*(?P<pyramid_height_stated_m>[0-9.]+)\s*m\s*\|"
        r"[^\n]*?(?P<small_pyramid_height_m>[0-9.]+)\s*m companion",
        {
            "pyramid_height_stated_m": ("pyramid_height_stated_m", "trim"),
            "small_pyramid_height_m": ("small_pyramid_height_m", "trim"),
        },
    ),
    _rule(
        r"\|\s*Hillside wall height\s*\|\s*"
        r"(?P<hillside_wall_height_m>[0-9.]+)\s*m\s*\|",
        {"hillside_wall_height_m": ("hillside_wall_height_m", "trim")},
    ),
    _rule(
        r"\|\s*Lower platform\s*\|\s*"
        r"(?P<lower_platform_x_m>[0-9.]+) x (?P<lower_platform_z_m>[0-9.]+) x "
        r"(?P<lower_platform_height_m>[0-9.]+)\s*m\s*\|",
        {
            "lower_platform_x_m": ("lower_platform_x_m", "trim"),
            "lower_platform_z_m": ("lower_platform_z_m", "trim"),
            "lower_platform_height_m": ("lower_platform_height_m", "trim"),
        },
    ),
    # Placeholder choices are allowlisted and skipped.
    _rule(
        r"RUINS WALK slope limit (?P<slope_limit_degrees>[0-9.]+) deg \(placeholder\)",
        {"slope_limit_degrees": ("slope_limit_degrees", "one")},
    ),
    _rule(
        r"The (?P<slope_limit_degrees>\d+) degree server slope limit",
        {"slope_limit_degrees": ("slope_limit_degrees", "int")},
    ),
]


def format_value(value: object, formatter: str) -> str:
    number = float(value)  # type: ignore[arg-type]
    if formatter == "int":
        return str(round(number))
    if formatter == "one":
        return f"{number:.1f}"
    if formatter == "trim":
        text = f"{number:.2f}".rstrip("0").rstrip(".")
        return text or "0"
    if formatter == "km":
        text = f"{number / 1000.0:.2f}".rstrip("0").rstrip(".")
        return text or "0"
    if formatter == "word":
        count = round(number)
        return NUMBER_WORDS.get(count, str(count))
    raise ValueError(f"unknown formatter: {formatter}")


def parse_number(token: str) -> float:
    lowered = token.lower()
    if lowered in WORDS:
        return float(WORDS[lowered])
    return float(token)


def expected_number(text: str) -> float:
    lowered = text.lower()
    if lowered in WORDS:
        return float(WORDS[lowered])
    return float(text)


def iter_blocks(text: str, ranges: list[tuple[int, int]]) -> list[tuple[int, str]]:
    """Return (absolute start, exact block text) for blocks inside ranges."""
    lines = text.splitlines(keepends=True)
    offsets: list[int] = []
    position = 0
    for line in lines:
        offsets.append(position)
        position += len(line)
    blocks: list[tuple[int, str]] = []
    fence = False
    index = 0
    while index < len(lines):
        line = lines[index]
        stripped = line.strip()
        if not stripped:
            index += 1
            continue
        if stripped.startswith("```"):
            fence = not fence
            index += 1
            continue
        if fence:
            start = offsets[index]
            blocks.append((start, line))
            index += 1
            continue
        if stripped.startswith(("|", "#")):
            start = offsets[index]
            blocks.append((start, line))
            index += 1
            continue
        if stripped.startswith(("- ", "* ")):
            end = index + 1
            while end < len(lines):
                next_line = lines[end]
                next_stripped = next_line.strip()
                if not next_stripped:
                    break
                if next_stripped.startswith(("- ", "* ", "|", "#", "```")):
                    break
                if not next_line.startswith((" ", "\t")):
                    break
                end += 1
            start = offsets[index]
            blocks.append((start, "".join(lines[index:end])))
            index = end
            continue
        end = index + 1
        while end < len(lines):
            next_line = lines[end]
            next_stripped = next_line.strip()
            if not next_stripped:
                break
            if next_stripped.startswith(("- ", "* ", "|", "#", "```")):
                break
            end += 1
        start = offsets[index]
        blocks.append((start, "".join(lines[index:end])))
        index = end
    return [
        (start, block)
        for start, block in blocks
        if any((start >= lo and start < hi) for lo, hi in ranges)
    ]


def sentence_for(block: str, start: int, end: int) -> str:
    """Return the sentence in block that contains [start, end)."""
    flat = block.strip()
    if "\n" not in flat:
        return flat
    boundaries = [0]
    for match in re.finditer(r"(?<!\d)\.(?=\s|$)", block):
        boundaries.append(match.end())
    boundaries.append(len(block))
    for left, right in itertools.pairwise(boundaries):
        if left <= start and end <= right:
            return " ".join(block[left:right].split())
    return " ".join(block.split())


def line_of(text: str, offset: int) -> int:
    return text.count("\n", 0, offset) + 1


def ruins_readme_ranges(text: str) -> list[tuple[int, int]]:
    """Return char ranges of README sections whose heading names the ruins."""
    lines = text.splitlines(keepends=True)
    starts: list[int] = []
    position = 0
    for line in lines:
        starts.append(position)
        position += len(line)
    ranges: list[tuple[int, int]] = []
    index = 0
    while index < len(lines):
        match = re.match(r"^(#{1,6})\s+(.*)$", lines[index])
        if match and re.search(r"ruins|grey saddle", match.group(2), re.IGNORECASE):
            level = len(match.group(1))
            end = index + 1
            while end < len(lines):
                next_match = re.match(r"^(#{1,6})\s+", lines[end])
                if next_match and len(next_match.group(1)) <= level:
                    break
                end += 1
            start = starts[index]
            stop = starts[end] if end < len(lines) else len(text)
            ranges.append((start, stop))
            index = end
            continue
        index += 1
    return ranges


def load_documents(root: Path) -> list[tuple[Path, str, list[tuple[int, int]]]]:
    docs: list[tuple[Path, str, list[tuple[int, int]]]] = []
    ruins_path = root / DOC_PATH
    if not ruins_path.is_file():
        raise ValueError(f"docs file is missing: {DOC_PATH}")
    ruins_text = ruins_path.read_text(encoding="utf-8")
    docs.append((DOC_PATH, ruins_text, [(0, len(ruins_text))]))
    readme_path = root / README_PATH
    if readme_path.is_file():
        readme_text = readme_path.read_text(encoding="utf-8")
        ranges = ruins_readme_ranges(readme_text)
        if ranges:
            docs.append((README_PATH, readme_text, ranges))
    return docs


def extract_claims(
    docs: list[tuple[Path, str, list[tuple[int, int]]]],
) -> list[Claim]:
    claims: list[Claim] = []
    seen: set[tuple[Path, int, int]] = set()
    for doc_path, text, ranges in docs:
        for block_start, block in iter_blocks(text, ranges):
            for rule in RULES:
                for match in rule.pattern.finditer(block):
                    for group_name, (metric, formatter) in rule.groups.items():
                        if metric in PLACEHOLDER_METRICS:
                            continue
                        group_start = match.start(group_name)
                        if group_start < 0:
                            continue
                        group_end = match.end(group_name)
                        token = match.group(group_name)
                        start = block_start + group_start
                        end = block_start + group_end
                        sentence = sentence_for(block, group_start, group_end)
                        if PLACEHOLDER_TEXT in sentence:
                            continue
                        key = (doc_path, start, end)
                        if key in seen:
                            continue
                        seen.add(key)
                        claims.append(
                            Claim(
                                doc=doc_path,
                                line=line_of(text, start),
                                sentence=sentence,
                                metric=metric,
                                formatter=formatter,
                                token=token,
                                value=parse_number(token),
                                start=start,
                                end=end,
                            )
                        )
    return claims


def compare_claims(
    claims: list[Claim],
    measured: dict[str, object],
) -> list[str]:
    grouped: dict[str, list[Claim]] = {}
    for claim in claims:
        if claim.metric not in measured:
            raise ValueError(f"measurement is missing {claim.metric}")
        grouped.setdefault(claim.metric, []).append(claim)
    failures: list[str] = []
    for metric, metric_claims in grouped.items():
        expected_texts = [
            format_value(measured[metric], claim.formatter) for claim in metric_claims
        ]
        normalized = {round(claim.normalized_value, 6) for claim in metric_claims}
        conflict = len(normalized) > 1
        for claim, expected_text in zip(metric_claims, expected_texts):
            expected = expected_number(expected_text)
            matches = math.isclose(claim.value, expected, rel_tol=1e-9, abs_tol=1e-9)
            if conflict:
                other = next(
                    item
                    for item in metric_claims
                    if round(item.normalized_value, 6)
                    != round(claim.normalized_value, 6)
                )
                failures.append(
                    f"{claim.doc.as_posix()}:{claim.line}: {metric}: "
                    f"doc value '{claim.token}' conflicts with "
                    f"{other.doc.as_posix()}:{other.line} doc value '{other.token}'; "
                    f"real value '{expected_text}'; sentence: {claim.sentence}"
                )
            elif not matches:
                failures.append(
                    f"{claim.doc.as_posix()}:{claim.line}: {metric}: "
                    f"doc value '{claim.token}', real value '{expected_text}'; "
                    f"sentence: {claim.sentence}"
                )
    return failures


def write_measured_values(
    root: Path,
    docs: list[tuple[Path, str, list[tuple[int, int]]]],
    claims: list[Claim],
    measured: dict[str, object],
) -> tuple[int, list[str]]:
    target = root / WRITE_PATH
    source = next(text for path, text, _ in docs if path == WRITE_PATH)
    edits: dict[tuple[int, int], str] = {}
    for claim in claims:
        if claim.doc != WRITE_PATH:
            continue
        expected_text = format_value(measured[claim.metric], claim.formatter)
        expected = expected_number(expected_text)
        if not math.isclose(claim.value, expected, rel_tol=1e-9, abs_tol=1e-9):
            edits[(claim.start, claim.end)] = expected_text
    if not edits:
        return 0, []
    updated = source
    changes: list[str] = []
    for (start, end), replacement in sorted(edits.items(), reverse=True):
        old = updated[start:end]
        updated = updated[:start] + replacement + updated[end:]
        changes.append(f"line {line_of(source, start)}: {old} -> {replacement}")
    target.write_text(updated, encoding="utf-8")
    changes.reverse()
    return len(edits), changes


def find_godot(explicit: str | None) -> str | None:
    if explicit:
        return explicit
    env_bin = os.environ.get("GODOT_BIN")
    if env_bin:
        return env_bin
    return shutil.which("godot") or shutil.which("godot4")


def load_measurement(args: argparse.Namespace) -> dict[str, object]:
    if args.measure_json:
        path = Path(args.measure_json)
        return json.loads(path.read_text(encoding="utf-8"))
    godot = find_godot(args.godot)
    if not godot:
        raise ValueError("godot binary not found (set GODOT_BIN or pass --godot)")
    root = Path(args.root).resolve()
    script = root / MEASURE_SCRIPT
    if not script.is_file():
        raise ValueError(f"measurement script is missing: {MEASURE_SCRIPT}")
    try:
        result = subprocess.run(
            [
                godot,
                "--headless",
                "--path",
                str(root / "game"),
                "--script",
                "res://tools/ruins_measure.gd",
            ],
            check=False,
            capture_output=True,
            text=True,
            timeout=180,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ValueError(f"cannot run the ruins measurement: {exc}") from exc
    for line in result.stdout.splitlines():
        if line.startswith(MEASURE_MARKER):
            return json.loads(line[len(MEASURE_MARKER) :])
    detail = (result.stdout + "\n" + result.stderr).strip().splitlines()
    tail = " | ".join(detail[-3:]) if detail else "no output"
    raise ValueError(f"ruins measurement failed (exit {result.returncode}): {tail}")


def run_check(root: Path, measured: dict[str, object]) -> tuple[list[str], int]:
    docs = load_documents(root)
    claims = extract_claims(docs)
    failures = compare_claims(claims, measured)
    return failures, len(claims)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--check", action="store_true", help="fail on drift")
    action.add_argument(
        "--write",
        action="store_true",
        help="update measured numbers in docs/RUINS.md only",
    )
    parser.add_argument("--root", default=str(ROOT), help=argparse.SUPPRESS)
    parser.add_argument("--measure-json", help=argparse.SUPPRESS)
    parser.add_argument("--godot", help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    root = Path(args.root).resolve()
    try:
        measured = load_measurement(args)
        if args.write:
            docs = load_documents(root)
            claims = extract_claims(docs)
            count, changes = write_measured_values(root, docs, claims, measured)
            if changes:
                print(f"RUINS DOC SYNC WROTE docs/RUINS.md: {count} value(s) updated")
                for change in changes:
                    print(f"  {change}")
            failures, claim_count = run_check(root, measured)
        else:
            failures, claim_count = run_check(root, measured)
    except (ValueError, OSError, json.JSONDecodeError) as exc:
        print(f"RUINS DOC SYNC FAIL: {exc}", file=sys.stderr)
        return 1
    if failures:
        for failure in failures:
            print(failure, file=sys.stderr)
        print(f"RUINS DOC SYNC FAIL: {len(failures)} drift(s)", file=sys.stderr)
        return 1
    print(f"RUINS DOC SYNC OK: {claim_count} claims match measured ruins data")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
