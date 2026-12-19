# World content coverage audit

Scope: every playable map and every runtime content entry under
`game/world/maps/`, `game/world/creatures.json`, `game/world/events.json`,
`game/world/shop.json`, `game/world/areas.json`,
`game/world/interactives.json` and `game/world/rest.json`, driven through one
real listening `WorldScene` by `game/tests/world_coverage_check.gd`. All code
and data changes for this piece are in this pull request.

The check starts one real server on a temporary store with accounts on. One
scripted player is created through the real account and character path,
enters town, and then moves with normal `walk` commands only. Every map is
entered by walking an exit tile from the start tile; no teleport, direct
position write, direct inventory write or rule call moves or changes the
player. The server loop is called by hand so the run stays fast and every
server tick is timed. The existing test hooks for the server clock
(`world.now_override`, `env.set_time`) and deterministic creature fights
(`rules.fixed_fight_seed`) are used; all game data, JSON content, item lists,
story text and protocol 19 are untouched, and no other workflow is changed.

## How to run

Run the check directly from the repository root:

```text
godot --headless --path game --script res://tests/world_coverage_check.gd
```

It prints the `COUNT`, `UNREACHED` and `ORPHAN` lines plus the tick and time
budgets. Exit code 0 means every entry is covered, no entry is an orphan and
all assertions pass. Exit code 1 means at least one gap or failure exists.

In CI, `.github/workflows/godot.yml` runs the same command in the `headless`
job as the blocking step `World coverage (blocking)`, directly after
`Load check (blocking)`. No other workflow runs it.

## Coverage result

Final local passing run:

```text
WORLD COVERAGE TICK ticks=563 avg_ms=1.696 max_ms=6.689 budget_ms=50.0
WORLD COVERAGE TIME total_ms=9459 budget_ms=60000
COUNT areas.json 5/5
COUNT creatures.json 2/2
COUNT events.json 5/5
COUNT interactives.json 13/13
COUNT rest.json 1/1
COUNT shop.json 3/3
WORLD COVERAGE OK
```

| File | Covered / total | Entries exercised |
| --- | --- | --- |
| `areas.json` | 5/5 | `town`, `wild`, `market_lane`, `wood`, `shore`; all 10 directed exit tiles walked by normal movement |
| `creatures.json` | 2/2 | `wild creature 1`, `wild creature 2`; all 11 fixed spawn tiles fought, both kinds met and beaten, both discovery rows `seen` and `beaten` |
| `events.json` | 5/5 | `PLACEHOLDER work morning`, `PLACEHOLDER market evening`, `PLACEHOLDER rest evening`, `PLACEHOLDER gather day`, `PLACEHOLDER wild surge` |
| `interactives.json` | 13/13 | every interactive used from a free reachable tile within reach, with its state or health effect checked |
| `rest.json` | 1/1 | rest tile `14,14` used during the rest evening event (+2 tick) and again with no event active (base +1 per tick until full) |
| `shop.json` | 3/3 | `shop` read lists all rows; `item-might`, `item-wits`, `item-rest` inspected and bought with the starting wallet 12 |

Total: 29/29 entries covered, 0 `UNREACHED` lines and 0 `ORPHAN` lines. The
check exits 0 only when all entries are covered, no entry is an orphan and all
assertions pass; otherwise it prints the same sorted `COUNT`, `UNREACHED` and
`ORPHAN` lines with a plain failure summary and exits 1.

## Risks checked

| Risk | Status | What was checked | Tests |
| --- | --- | --- | --- |
| 1. Map reachability | Checked - pass | The player starts on a normal town start tile and reaches all five maps by walking real exit tiles in both directions: `town->wild`, `wild->wood`, `wood->shore`, `shore->wood`, `wood->wild`, `wild->town`, `town->shore`, `shore->town`, `town->market_lane`, `market_lane->town`. Every map text file has a matching area, and every map tile used is walkable. Any unreachable area would print `UNREACHED areas.json <id> <exit tile>` and fail the check. | `world_coverage_check.gd` `_travel`, `_step_off_exit`, `_drive_world` |
| 2. Creatures, spawns and discoveries | Checked - pass | Every fixed spawn in `areas.json` is walked to and fought on its own tile; the player meets and leaves most and wins once against each kind. Both creature kinds are covered, both discovery rows report `seen` and `beaten`, and the extra wild-surge creature tile at `2,2` is exercised too. | `_use_spawn`, `_win_creature_fight`, `_check_discovery` |
| 3. Scheduled events | Checked - pass | Server time is advanced forward in order through each event window: day 1 12:30 work morning, day 1 18:30 market evening, day 1 19:30 rest evening, day 5 10:30 gather day, day 6 12:30 wild surge. Effects are checked directly: two works 2.1 s apart succeed (1.5 s cooldown cut, normal 3 s), `town_life.market_open` stays true at 18:30, rest yields a +2 tick then reaches full, the gather pile at `17,15` gives `item-might` through normal `take`, and the surge adds a fightable creature at `2,2`. | `_clock_to`, `_has_active_event`, `_drive_world` |
| 4. Shop, rest, work and bank | Checked - pass | The player inspects and buys every shop row with the exact starting wallet 12 (5 + 4 + 3), works on the work tile, reads/deposits/withdraws at the bank on its tile, and rests on the rest tile both during and outside the rest event. | `_drive_world`, `_rest_until_full`, `_use_interactive` |
| 5. Interactive tiles | Checked - pass | All 13 entries are used once each: signs return their description, doors/gates/levers change open state, chests add their item once, campfires/well heal only while hurt, and the wood campfire lights. Each entry's map, tile and effect are checked; the player walks to a free reach tile inside the 4-tile reach and avoids closed doors, gates and people. | `_use_interactive`, `_interactive_reach_tile` |
| 6. Gap reporting and orphan rules | Checked - pass | `COUNT <file> <covered>/<total>` is printed for all six content files, then sorted `UNREACHED <file> <id> <tile>` and `ORPHAN <file> <id>` lines, then tick/time and `WORLD COVERAGE OK`. An entry with no valid map tile (area map/exit/spawn tile, creature spawn, interactive tile, event tile reference, rest tile or shop tile) is marked `ORPHAN` instead of `UNREACHED` and fails the run. | `_collect_orphans`, `_gap_tile`, `_finalize` |
| 7. Runtime and tick budget | Checked - pass | Final local run: `ticks=563 avg_ms=1.696 max_ms=6.689 budget_ms=50.0`, `total_ms=9459 budget_ms=60000`. The run uses one real server, one scripted client and manual server ticks only while the player acts. | `_tick`, `_run` |
| 8. CI wiring | Checked - pass | Added as `World coverage (blocking)` in `.github/workflows/godot.yml` next to the load check, first with `continue-on-error: true`, then made blocking after the stable green PR run. The step uses the same script/engine error grep and `WORLD COVERAGE OK` marker as the load check; no other workflow was changed. | `.github/workflows/godot.yml` |

## Findings fixed

| ID | Severity | Finding | Fix | Commit or PR |
| --- | --- | --- | --- | --- |
| W-1 | Medium (tests) | No headless check walked every map from the start tile, exercised every JSON content entry, used every interactive/exit/spawn tile, fired every scheduled event or reported content gaps in the required COUNT/UNREACHED/ORPHAN format. | Added `game/tests/world_coverage_check.gd`, this audit, and the non-blocking then blocking workflow step. | This PR |

No reachability or wiring bug was found in game code, so no game code or data
file was changed. There were no real content gaps in the current placeholder
data: all 5 areas, 2 creatures, 5 events, 13 interactives, 1 rest config and 3
shop entries are covered, and all map exits, fixed spawns and interactive
tiles are walkable and wired.

## Verified without a code change

- All five maps are reachable from the town start tile using only normal walk
  commands and exit tiles; the 10 directed exits all work and arrive on a
  walkable return tile.
- Every interactive entry has a map and walkable tile, and every effect kind
  (`read_text`, `open_close` open/toggle/close, `take_once`, `rest_bonus`,
  `light`) answers with its expected line and state change.
- Every scheduled event is active at its configured window and its effect is
  visible and usable: work cooldown reduction, extra market hours, extra rest
  recovery, the gather ground pile and the extra wild creature.
- The shop lists and sells all configured rows, the bank deposit and withdraw
  keep the item and leave the bank empty, and rest recovers health on the
  plain server timer plus the event bonus only while an event is active.
- Both creature kinds can be met, beaten and recorded as discoveries; the
  discovery rewards raise the view's health maximum, and the check follows the
  live health maximum instead of assuming 10.
- Protocol stays 19 (preloads only existing server/client scripts; no view
  field, RPC, command or message shape changed). `game/rpg/items.json`, every
  JSON data file, story text and all other workflows are untouched.

## Design choices for Jermont

- Confirm the harness test hooks: the check uses only the existing
  `world.now_override`, `world.rules.env.set_time` and
  `world.rules.fixed_fight_seed` hooks for the server clock and deterministic
  fights. Movement, map changes, shop purchases, work, bank, rest, taking the
  event item and all interactive uses go through normal client commands.
- Confirm the fixed fight seeds and fallback strategy (`seed 1` for
  `wild creature 1`, `seed 6` for `wild creature 2`, `table:m2` fallback with
  intent counters when the tell is clear). If creature health, damage, timings
  or tells are tuned later, those two seeds may need a matching update, or say
  if the check should search for a winning seed dynamically instead.
- Confirm the shop budget assumption: the check inspects every row and buys
  all three with the starting wallet 12 exactly (`5 + 4 + 3`). If prices or
  `starting_wallet` change later, either the test needs a way to earn money or
  it should inspect rows without buying every one; say which you want.
- Confirm the event clock order: time moves forward in one pass from day 1
  morning through day 1 evening, day 5 gather day and day 6 wild surge, with
  each event checked at a mid-window time. No backward clock jump is used.
- Confirm the blocking CI timeout and step order: the check adds about 10-11
  seconds locally after the load check and adds no new flags or environment
  variables.
