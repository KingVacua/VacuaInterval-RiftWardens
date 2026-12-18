# Interactives hardening audit (piece 4)

Scope: world events (`game/world/events.json`, `game/server/world_events.gd`),
areas, exits and maps (`game/world/areas.json`, `game/server/world_areas.gd`,
`game/world/map.gd`), interactives (`game/world/interactives.json`,
`game/server/world_interactives.gd`), and options
(`game/controls/game_settings.gd`, `game/controls/ui_style.gd`). The store
patterns in `game/server/store.gd` were checked first and followed. All fixes
are in pull request #71.

## Findings fixed

| ID | Severity | Finding | Fix | Commit or PR |
| --- | --- | --- | --- | --- |
| H-1 | High | Events, areas and interactives accepted unknown keys and read whole config files with no size or entry cap. A huge or hostile JSON file could consume memory or carry ignored fields. | Added top/entry/effect allowlists, clear `unknown ... key` errors, 256 KiB file caps, entry and text length caps, and plain-text checks that reject control characters. | PR #71 |
| H-2 | High | Event effect numbers were unbounded or not checked for finiteness: lead time, one-off day, rest health per tick, work cooldown cut, gather count and effect coordinates. | Added bounded whole/number checks, finite checks and coordinate caps; errors name the event and field. | PR #71 |
| H-3 | High | Area ids, map file paths, sizes, exits and spawns were loosely checked; a config could name a file outside `res://world/maps` or use `..`; map files had no size or dimension cap and accepted non-numeric headers through silent `int()` conversion. | Restricted map files to `res://world/maps/*.txt` with no traversal, added safe area ids and destination ids, size/entry/exit/spawn caps, and map file size, dimension, mark/gate/rest and bounds checks. Zero or negative spawn count keys are refused as unknown keys. | PR #71 |
| H-4 | High | Interactives accepted kind/effect mismatches, non-string text, unbounded item counts, rest health and light radius, and loaded snapshots by iterating hostile keys. | Added strict key checks, kind/effect compatibility, string/plain-text checks, caps (count 999, health 1000, radius 64), and snapshot loading over known entries with bool-only state values. | PR #71 |
| H-5 | High | Authority gaps: `use_exit` and its `exit`/`travel` aliases ignored extra payload fields; direct map, event and interactive set/trigger actions fell through as unknown commands instead of explicit server-owned refusals; `use` accepted both `id` and `target`. | `use_exit` now refuses any payload with the server-owned line and moves nothing; added direct action refusal lists for maps, events and interactives; `use` accepts exactly one of `id` or `target`. Extra `use` fields stay refused. | PR #71 |
| H-6 | High | New state file `interactive_state.json` was missing from `Store.clear()`, `Store.backup()`, and half-file recovery; a corrupt main file could overwrite a good `.bak` on the next save; `_parse_json_file` had no size cap; each successful interactive use wrote the state twice (`_use_interactive` plus `save_all`), so `.bak` held the current state instead of the previous one. | Added interactive state to backup/clear/half-file recovery, capped store JSON reads at 1 MiB, only back up a main file that parses as a dictionary, and removed the duplicate state write so one action makes one atomic write. | PR #71 |
| H-7 | Medium | Event gather-node cleanup removed the configured original count at event end, even after a player had taken part of the pile and dropped their own item on the same tile. A large clock jump across inactive days could also keep the old occurrence ground/spawn state and skip refreshing the next occurrence. | Tracked the event-owned amount left after takes, so cleanup removes only the remaining event share; keyed event ground and spawn occurrence state by active window start so a new occurrence resets cleanly. | PR #71 |
| H-8 | Medium | Options loading read an unbounded file; `save_to_disk` wrote in place instead of atomically; `_whole` converted huge floats to int before bounding them. | Added a 64 KiB options load cap falling back to broken/defaults, atomic temp-and-rename save, and bounded whole conversion. | PR #71 |
| H-9 | Medium | `ui_style` converted option values directly with `float()`/`String()`, so a hostile dictionary, string or NaN value could error or distort scaling. | Added type and finite checks with safe defaults and clamps; high contrast only accepts a real bool. | PR #71 |
| H-10 | Low | `game/tests/account_check.gd` line 3729 called the nonexistent `String.isEmpty()`, logging a non-fatal script error. | Changed it to `is_empty()`. | PR #71 |
| H-11 | Medium (tests) | Existing tests did not cover unknown keys, huge config files, out-of-range numbers, map path traversal, direct action refusals, corrupt/atomic/backup/clear state handling, huge options files or hostile UI style values. | Added focused tests in `world_check.gd`, `options_selftest.gd` and `server_check.gd` that assert refusal errors and unchanged state/files. A new server test confirms `use` and `use_exit` spam shares the existing command rate limit and flood constants. | PR #71 |

## Verified without a code change

- Abuse limits: every new action travels the existing `world.gd` command path
  first, so byte limits, `COMMAND_RATE_LIMIT = 20`, `COMMAND_RATE_WINDOW = 1.0`,
  `COMMAND_FLOOD_LIMIT = 200` and one-notice-per-window behavior apply. New
  actions do not write grant lines or party logs except the normal refusal
  lines, and account try limits in `limits.gd` are unchanged. The new server
  test checks use spam is dropped at the limit, logs stay bounded, the
  connection is not closed below the flood limit, and forged `use_exit`
  payload is refused.
- Replay and state: existing tests already cover chest once per character
  across relog/restart, shared door/gate/lever/light state across two
  characters and restart, saved map/position, and event clock rebuilds. New
  tests add double-apply checks on event start/end, player-dropped item
  preservation, corrupt `.bak` fallback, failed-write atomicity, temp cleanup,
  missing state file, and huge state fallback.
- Protocol stays 19; `game/rpg/items.json` and other workflows are unchanged.

## Design choices for Jermont

- Confirm the final placeholder names, numbers and rules: event windows, lead
  time and effect values; area names, sizes, exits and creature layouts;
  interactive labels, descriptions, chest counts, rest health and light radius.
- Confirm or replace the safety ceilings chosen for hardening: 256 KiB config
  files, 1 MiB saved JSON reads, 64 KiB options file, 128x128 map maximum,
  128 events / 64 areas / 512 interactives, and per-effect caps (gather count
  999, rest health 1000, light radius 64, work cooldown cut 3600 seconds).
- Decide whether event gather piles and event world effects should persist
  partial progress across server restart (current design rebuilds them from the
  clock; chest taken state stays per character).
- Decide whether new interactive/exit actions need a dedicated try bucket in
  `game/server/limits.gd` beyond the existing command rate limit.
