# Grey Saddle ruins (greybox terrain)

`game/world/ruins.json` describes one invented place built from the shapes in
`plans/ruins-research.md`. It is a hybrid, not a copy of any real site, and it
is not hooked into `areas.json` or the network protocol yet. `magic.json` and
protocol 26 are untouched.

## Layout and scale

The area is 1200 m east-west by 900 m north-south, with one terrain chunk size
of 120 m (10 x 8 = 80 chunks at most). The layout is new: a 60 m high central
plateau cut by a flood channel, two side gorges, a round flat-topped hill with
a ring wall, a terraced east hill, and a compound with stepped platforms and
conical pyramids.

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

The shape blend is:

- Dmanisis Gora: the two 60 m side gorges.
- Tell Ushayer: the round flat-topped hill and its ring wall.
- Casarabe: stepped platforms, conical pyramids and causeways.
- Cerro Lescano: terraces, the 24 terrace buildings and the hillside wall.
- Aguada Fenix: the raised plateau and the channel/causeway idea.

No layout matches any one site.

## Features and reasons

There are 81 features:

- 65 manmade structures. 51 have a plain realistic reason in the data
  (`terrace for farming`, `wall for defence`, `causeway for floods`, `mound`
  or platform, house and water reasons). That is 78.5 percent.
- 14 manmade features are unexplained hooks. They have `kind: "mystery"`,
  `mystery: true`, an empty `reason`, and no `name` or `label`. The game must
  never label them.
- 10 natural or water features and 6 beaten paths.

Roads exist only where a road would really go: the south road ramp
(`road_ramp`), the west gorge mouth road (`gorge_road`), the flood causeway
(`causeway`) and the hill ramp (`hill_ramp`). Beaten paths follow where feet
would go: the south lowland to the gorge, the hill gate, the spring, the
cistern, the east terraces and the reservoir approach.

Water exists only in the west gorge river bottom, the spring on the east hill,
the cistern at the compound edge, and the reservoir behind the small dam. The
flood channel between the causeway and the banks is a cut that carries flood
water; its causeway top stays dry.

Swords and simple tools are the only equipment in this world. There are no
cars, guns or modern machines in the data.

## Server ownership and budget

`game/world/ruins_terrain.gd` builds the shared height grid, wall segments,
boxes, cones, water rows and path rows. `game/server/world_ruins.gd` owns every
movement decision: slope limit, collision, water blocking and reachability.
The client only draws the greybox and never decides whether a player can
climb, enter or cross.

- One terrain chunk size: `120 m` (`TERRAIN_CHUNK_M`).
- Chunk budget: `10 x 8 = 80` chunks, each with its own ArrayMesh and
  ConcavePolygonShape3D collision faces from the same vertices.
- Repeated walls, platforms, houses, fields and hooks use one MultiMesh of
  box instances; pyramids use one mesh each.
- `try_step` and `blocked_at_point` use no per-frame allocations. They sample
  at 0.5 m and read the shared height grid and features directly.
- The grid is 3 m cells over 1200 x 900 m.

## Runtime memory proof

The allocation proof is measured at runtime, not from source text. In
`game/tests/ruins_attack_check.gd`, after one-time server setup, the 3 m grid
movement and blocking sweep runs twice. Before and after each run the test
records four Godot runtime figures:

- `OS.get_static_memory_usage()`
- `Performance.get_monitor(Performance.MEMORY_STATIC)`
- `Performance.get_monitor(Performance.OBJECT_COUNT)`
- `Performance.get_monitor(Performance.OBJECT_NODE_COUNT)`

All four before and after figures print on every run, pass or fail. The test
requires object count and node count to stay flat (zero growth) and both static
memory figures to grow by no more than `1024` bytes per sweep.

- Measured on Godot 4.4 headless: the first sweep added `0` bytes to both
  static figures, `0` objects and `0` nodes (objects `1429`, nodes `0`); the
  second sweep also added `0` bytes, `0` objects and `0` nodes.
- Budget reason: the measured growth is `0` bytes; `1024` bytes (1 KiB) is
  rounded up from that as fixed headroom for allocator or script-cache
  variation. It still catches any per-step leak: the 16-step leak fixture added
  `16` objects and `23216` static bytes, well over the budget; one byte per
  step over `108492` steps would also exceed it.
- `Performance.OBJECT_NODE_COUNT` reads `0` before and after in this custom
  headless `SceneTree` script: the root is not inside the tree during
  `_initialize`, so adding fixture nodes raises `OBJECT_COUNT` but leaves the
  node monitor at `0`. The test still records and enforces node count flat, and
  a synthetic node-count fixture proves that check rejects `+1` node.
- The source-token guard on the movement and blocking functions stays as a
  second net; the runtime figures are the primary proof.

The attack check also has a self-test fixture that adds one new node for each
of 16 steps. The same memory guard must reject it; a pass prints the rejected
fixture and the `RUINS ATTACK OK` final line.

## Blocking checks

Run from `game` with Godot 4.4 headless:

```bash
godot --headless --path game --script res://tests/ruins_build_check.gd
godot --headless --path game --script res://tests/ruins_walk_check.gd
godot --headless --path game --script res://tests/ruins_reach_check.gd
godot --headless --path game --script res://tests/ruins_attack_check.gd
```

The four steps are blocking in `.github/workflows/godot.yml`.

## Keeping this document true

`tools/ruins_doc_sync.py` measures the place from `game/world/ruins.json`,
the shared `RuinsTerrain` grid, the 3D builder and the server grid, then checks
every matching numeric claim in this file and the Grey Saddle ruins section in
`README.md`. The terrain and builder are read through
`game/tools/ruins_measure.gd`.

Run from the repo root with Godot on PATH or `GODOT_BIN` set:

```bash
python3 tools/ruins_doc_sync.py --check
python3 tools/ruins_doc_sync.py --write
```

`--check` fails on drift and prints the file, line, sentence, doc value and
real value. If two docs disagree, both claims fail and the real value is named.
`--write` updates only the measured number tokens in `docs/RUINS.md`; it never
changes a sentence, a name or placeholder text. The placeholder name and the
35 degree slope limit are allowlisted as Jermont's open choices. A phrase that
states no matching measured number is skipped.

The doc sync check is blocking next to the ruins checks in
`.github/workflows/godot.yml`. The audit workflow has no Godot engine, so this
check does not fit its existing step; the doc sync tests run in the audit test
gate.

What they print on success:

```text
RUINS BUILD size 1200 x 900 m
RUINS BUILD features 81 total, 65 manmade, 51 explained (78.5%), 14 unexplained, 16 natural/path
RUINS BUILD hill 13.9 m, flat top 84.8 m, ring wall 269.9 m, gorges 60.0 m, outer wall 1000.0 m, pyramid 22.0 m
RUINS BUILD chunks 80/80 at 120 m, box instances 193, collision shapes 189
RUINS BUILD OK
RUINS WALK slope limit 35.0 deg (placeholder)
RUINS WALK steep face 50.5 deg rejected (slope above server limit)
RUINS WALK ramp OK, max 3.6 deg; causeway OK, max 0.0 deg
RUINS WALK OK
RUINS REACH gorge floor OK at (55, 600) h 0.0 m
RUINS REACH spring OK at access (955, 350) h 60.5 m
RUINS REACH cistern OK at access (716, 455) h 60.0 m
RUINS REACH reservoir behind dam OK, floor 30.0 m < water 33.0 m < dam top 36.0 m
RUINS REACH OK
```

The build check fails if the hill height, flat top, ring wall length, gorge
depth, wall length or height, pyramid height, lower platform size, explained
ratio, mystery-hook labelling, chunk budget or instancing is outside its
stated figure. The walk check fails if the server lets a player climb the
50.5 degree face or refuses the ramp and causeway. The reach check fails if
the gorge floor, spring access or cistern access is unreachable or blocked,
or if the reservoir water is not between its basin floor and the dam top. The
attack check fails if any grid step disagrees with `try_step`, any water, wall
or front-door check fails, the chunk budget or determinism check fails, the
runtime memory guard fails, the leak fixture is not rejected, or the source
allocation guard finds a token.

## Placeholders for Jermont

Only Jermont decides these; they stay as placeholders until he answers:

- The in-game name (`PLACEHOLDER: Grey Saddle Ruins`).
- The 35 degree server slope limit.
- The exact greybox block sizes, terrace-building count and layout tuning.
- Whether and where this place connects to the playable areas, doors or
  protocol. It is standalone today and changes no existing protocol number.
- The wording and meaning of the 14 unexplained hooks.
