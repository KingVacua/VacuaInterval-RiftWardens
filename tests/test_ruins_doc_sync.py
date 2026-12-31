"""Tests for the ruins doc sync tool and its fixture behavior."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOL = ROOT / "tools" / "ruins_doc_sync.py"
WORKFLOW = ROOT / ".github" / "workflows" / "godot.yml"

MEASURED = {
    "name": "PLACEHOLDER: Grey Saddle Ruins",
    "width_m": 1200.0,
    "depth_m": 900.0,
    "cell_m": 3.0,
    "chunk_m": 120.0,
    "chunks_x": 10,
    "chunks_z": 8,
    "chunk_count": 80,
    "chunk_budget": 80,
    "feature_count": 81,
    "manmade_count": 65,
    "explained_count": 51,
    "explained_percent": 78.4615384615385,
    "unexplained_count": 14,
    "mystery_hooks": 14,
    "natural_count": 10,
    "path_count": 6,
    "natural_or_path_count": 16,
    "terrace_building_count": 24,
    "box_instances": 193,
    "collision_shapes": 189,
    "gorge_count": 2,
    "gorge_depth_grid_m": 59.9697062174479,
    "gorge_depth_stated_m": 60.0,
    "plateau_height_m": 60.0,
    "hill_height_grid_m": 13.8605083889431,
    "hill_height_stated_m": 14.0,
    "hill_top_grid_m": 74.0,
    "hill_top_stated_m": 74.0,
    "flat_top_diameter_grid_m": 84.7999999999995,
    "flat_top_diameter_stated_m": 85.7,
    "ring_wall_circumference_grid_m": 269.891566342449,
    "ring_wall_circumference_stated_m": 270.0,
    "ring_wall_segments": 63,
    "ring_wall_height_m": 4.0,
    "hillside_wall_height_m": 2.0,
    "outer_wall_length_grid_m": 1000.0,
    "outer_wall_length_stated_m": 1000.0,
    "outer_wall_height_m": 4.0,
    "wall_height_m": 4.0,
    "wall_thickness_m": 2.5,
    "outer_gate_width_m": 4.0,
    "pyramid_height_grid_m": 22.0,
    "pyramid_height_stated_m": 22.0,
    "small_pyramid_height_m": 14.0,
    "lower_platform_x_m": 45.0,
    "lower_platform_z_m": 30.0,
    "lower_platform_height_m": 2.0,
    "slope_limit_degrees": 35.0,
}

DOC = """# Grey Saddle ruins

The area is 1200 m east-west by 900 m north-south, with one terrain chunk size
of 120 m (10 x 8 = 80 chunks at most).

The grid is 3 m cells over 1200 x 900 m.

| Figure | Stated value | How the data holds it |
| --- | --- | --- |
| Round hill height | 14 m | `tell_ushayer_hill`: plateau 60 m to hill top 74 m |
| Flat top diameter | 85.7 m | `flat_top_diameter_m`; grid measurement is 84.8 m at the 3 m cell |
| Ring wall circumference | 270 m | `ring_wall`: 63 wall segments around the hill top |
| Gorge depth | 60 m | `west_gorge`, `east_gorge`: plateau 60 m to floor 0 m |
| Main wall height | 4 m | outer, inner and ring walls; thickness 2.5 m |
| Outer wall length | 1 km | `outer_wall`: 1000 m across the plateau with a 4 m gate |
| Pyramid height | 22 m | `main_pyramid`; a 14 m companion stands beside it |
| Hillside wall height | 2 m | `hillside_wall` around the east hill terraces |
| Lower platform | 45 x 30 x 2 m | `lower_shelf_platform` west of the compound |

## Features and reasons

There are 81 features:

- 65 manmade structures. 51 have a plain realistic reason in the data
  (`terrace for farming`, `wall for defence`, `causeway for floods`, `mound`
  or platform, house and water reasons). That is 78.5 percent.
- 14 manmade features are unexplained hooks. They have `kind: "mystery"`.
- 10 natural or water features and 6 beaten paths.

## Server ownership and budget

- One terrain chunk size: `120 m` (`TERRAIN_CHUNK_M`).
- Chunk budget: `10 x 8 = 80` chunks, each with its own ArrayMesh.
- The grid is 3 m cells over 1200 x 900 m.

## Blocking checks

```text
RUINS BUILD size 1200 x 900 m
RUINS BUILD features 81 total, 65 manmade, 51 explained (78.5%), 14 unexplained, 16 natural/path
RUINS BUILD hill 13.9 m, flat top 84.8 m, ring wall 269.9 m, gorges 60.0 m, outer wall 1000.0 m, pyramid 22.0 m
RUINS BUILD chunks 80/80 at 120 m, box instances 193, collision shapes 189
RUINS WALK slope limit 35.0 deg (placeholder)
RUINS WALK OK
```

## Placeholders for Jermont

- The in-game name (`PLACEHOLDER: Grey Saddle Ruins`).
- The 35 degree server slope limit.
"""


def run_tool(
    tmp_path: Path,
    doc_text: str,
    *,
    mode: str = "--check",
    readme_text: str | None = None,
) -> subprocess.CompletedProcess[str]:
    docs_dir = tmp_path / "docs"
    docs_dir.mkdir(exist_ok=True)
    (docs_dir / "RUINS.md").write_text(doc_text, encoding="utf-8")
    if readme_text is not None:
        (tmp_path / "README.md").write_text(readme_text, encoding="utf-8")
    measure_file = tmp_path / "measured.json"
    measure_file.write_text(json.dumps(MEASURED), encoding="utf-8")
    return subprocess.run(
        [
            sys.executable,
            str(TOOL),
            mode,
            "--root",
            str(tmp_path),
            "--measure-json",
            str(measure_file),
        ],
        check=False,
        capture_output=True,
        text=True,
        timeout=30,
    )


def test_correct_doc_passes(tmp_path: Path):
    result = run_tool(tmp_path, DOC)
    assert result.returncode == 0, result.stderr
    assert "RUINS DOC SYNC OK" in result.stdout


def test_wrong_feature_count_fails_with_place_and_values(tmp_path: Path):
    bad = DOC.replace("There are 81 features:", "There are 80 features:")
    result = run_tool(tmp_path, bad)
    assert result.returncode != 0
    assert "docs/RUINS.md:" in result.stderr
    assert "feature_count" in result.stderr
    assert "doc value '80'" in result.stderr
    assert "real value '81'" in result.stderr
    assert "There are 80 features:" in result.stderr


def test_placeholder_name_and_slope_limit_pass(tmp_path: Path):
    doc = DOC.replace(
        "PLACEHOLDER: Grey Saddle Ruins",
        "PLACEHOLDER: Name Jermont Picks Later",
    )
    doc = doc.replace("RUINS WALK slope limit 35.0 deg (placeholder)", "RUINS WALK slope limit 41.0 deg (placeholder)")
    doc = doc.replace("The 35 degree server slope limit.", "The 41 degree server slope limit.")
    result = run_tool(tmp_path, doc)
    assert result.returncode == 0, result.stderr
    assert "RUINS DOC SYNC OK" in result.stdout


def test_write_updates_only_measured_numbers(tmp_path: Path):
    bad = DOC.replace("There are 81 features:", "There are 80 features:")
    bad = bad.replace("box instances 193, collision shapes 189", "box instances 194, collision shapes 190")
    result = run_tool(tmp_path, bad, mode="--write")
    assert result.returncode == 0, result.stderr
    assert "RUINS DOC SYNC WROTE docs/RUINS.md: 3 value(s) updated" in result.stdout
    updated = (tmp_path / "docs" / "RUINS.md").read_text(encoding="utf-8")
    assert "There are 81 features:" in updated
    assert "box instances 193, collision shapes 189" in updated
    assert "PLACEHOLDER: Grey Saddle Ruins" in updated
    assert "The 35 degree server slope limit." in updated
    assert "RUINS BUILD chunks 80/80 at 120 m, box instances 193, collision shapes 189" in updated
    check = run_tool(tmp_path, updated)
    assert check.returncode == 0, check.stderr


def test_two_docs_disagree_and_both_fail(tmp_path: Path):
    readme = "# Repo\n\n## Grey Saddle ruins\n\nThere are 80 features:\n"
    result = run_tool(tmp_path, DOC, readme_text=readme)
    assert result.returncode != 0
    lines = result.stderr.splitlines()
    assert any("docs/RUINS.md:" in line and "doc value '81'" in line for line in lines)
    assert any("README.md:" in line and "doc value '80'" in line for line in lines)
    assert any("real value '81'" in line for line in lines)
    assert "RUINS DOC SYNC FAIL" in result.stderr


def test_tool_is_wired_next_to_ruins_checks():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    assert "tools/ruins_doc_sync.py --check" in workflow
    assert "Ruins doc sync check (blocking)" in workflow
    assert "RUINS DOC SYNC OK" in workflow
