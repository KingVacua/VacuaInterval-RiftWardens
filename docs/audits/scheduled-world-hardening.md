# Scheduled world, area and interactive hardening audit (piece 4)

Scope: the event schedule (`game/world/events.json`,
`game/server/world_events.gd`), expanded areas and movement
(`game/world/areas.json`, `game/server/world_areas.gd`, `game/world/path.gd`,
`game/server/world_creatures.gd`), and interactive objects
(`game/world/interactives.json`, `game/server/world_interactives.gd`). The
store (`game/server/store.gd`), client view reader (`game/world/town_view.gd`,
`game/server/client.gd`) and contract (`docs/network-contract.json`) were
checked against them. No game content was added and
`game/rpg/items.json` is unchanged. All fixes are in this pull request.

## Findings fixed

| ID | Severity | Finding | Fix |
| --- | --- | --- | --- |
| P4-1 | High | A walk could carry an extra `map` key or a tile `map` key, and string or fractional coordinates were not rejected as one plain refusal. The server step trusted the planned path and could land on a person, another player, a closed door or gate, or an out-of-bounds tile. PathFinder did not skip dynamic blockers. | `walk` refuses any payload except a strict whole `to` tile (`x`, `y`), and extra or fake map keys return the server-owned line. `_blocked_tiles` covers townspeople, online players and closed doors or gates. `PathFinder.find` takes the blocked set and never enters those tiles. `step()` rechecks bounds, walkability and the blocked set before every step and clears the path with one plain line on refusal. Every refusal changes no state. |
| P4-2 | High | One player could send the same chest or lever use twice in one tick. Rest-bonus campfires and wells healed on every use in one window. The gather event pile could be taken on the tick after its window ended. | Existing sequence repeat and stale checks are covered by tests; chest `take_once` stays once per character and another character still gets one use. Gate and lever same-tick uses resolve to one state. A rest bonus from one interactive is allowed once per character per game clock minute using saved `interactive_rest`; a repeat returns the existing `WorldInteractives.ALREADY_USED_LINE` line with no health change. Event effects are checked for the exact window boundary, so a take after the end of a window is refused with the ground nothing line. |
| P4-3 | High | Event gather amounts and defeated event creatures were rebuilt from the clock alone on server restart, so a partially taken pile could refill and a defeated event creature could return in the same occurrence. `event_state.json` was not in store backup, clear or half-file recovery. | Added `WorldEvents.STATE_NAME` / `StoreScript.EVENT_STATE_NAME` `event_state.json`. The server saves event ground `left` amounts and defeated event creature keys, restores them after `start` before event sync, and never re-adds taken amounts. Event creatures carry `occurrence` and `no_respawn`; a defeated event creature stays defeated for that occurrence across restart. Store backup includes the file, `clear()` removes it and its `.bak`/`.tmp`, and half-file recovery recovers it. |
| P4-4 | High | Malformed `events.json`, `areas.json` or `interactives.json` could return several raw error lines and leave a partly loaded world. Unknown event kinds were accepted. Entry errors did not always name the entry. | Each loader validates the full file before use and records the first raw error with entry index or id. `WorldRules.start` collapses a config failure to one plain line `"<file> (<path>): <first raw error>"` and `_abort_start()` clears every loaded world object, event state and player. Added event kind allowlist `["town", "rest", "work", "wild", "gather"]`. Tests cover wrong types, unknown kinds, missing fields, duplicate ids, an exit to a missing map, a spawn outside bounds and an event window ending before it starts. |
| P4-5 | Medium | Another player's interactive state, event bonus or map position could be checked against views and saves. The town view accepted interactive entries without their `map` field, and the client did not read the general event schedule object from the existing `events` view key. | The town view now parses and keeps `interactive[].map`; the client parses `events.active`, `events.next` and `events.announce_before_minutes` from the existing top-level `events` object into `event_schedule`. Tests confirm another player's interactive state, inventory and map position never appear in a different player's view or saved character. Protocol stays 19 (existing view keys and fields only; no network shape change). |
| P4-6 | Medium | No drift check proved that removed or renamed view fields for events, areas or interactives fail a check, or that contract fields and client reads match the server view. | Added a schema drift test that builds the expected field table directly from a real server view, asserts `docs/network-contract.json` lists fields for all of them, then erases and renames each field in a copy and fails if the check misses it. It also checks the client sources read the event schedule fields and the town view reads the interactive map field. |
| P4-7 | Medium (tests) | Existing checks were written before people, players, closed doors and gates blocked movement. Coverage used the exact interactive tile for every use, load/play-through/fight walked onto occupied tiles, and gather-tile assertions named `16,14`, which is the training partner work tile at day 5 10:30. | Coverage picks a free reachable tile inside the 4-tile reach and avoids the bank area for town interactions; load and play-through helpers skip townspeople and interactive tiles and retry a transiently blocked path; the fight check picks a free neighbour. The gather node in `game/world/events.json` moved from `(16,14)` to `(17,15)` so the pile is not under the training partner. No check was weakened. |

## Verified without a code change

- Interactives already kept shared world state in `interactive_state.json`
  and per-character chest state in the character save; the new work only adds
  the rest-bonus per-character field and the event world state file.
- Areas, exits, map files and interactive placement already had config caps and
  bounds checks; the P4 changes add entry labels to the errors and single-line
  start failure, not new content.
- `game/world/events.json` effect numbers and event definitions stay tunable
  JSON. No player-facing text was added: the rest-bonus repeat reuses the
  existing `ALREADY_USED_LINE` plain line.
- Protocol 19, all game data except the gather tile, `game/rpg/items.json`,
  and both workflow files remain unchanged.

## Checks observed locally

- First run of the new P4 tests failed against the old code in
  `game/tests/world_check.gd` as intended. After the fixes:
- `/tmp/godotbin/godot --headless --path game --script res://tests/world_check.gd`
  prints `WORLD OK` and exits 0.
- `world_coverage_check.gd` prints `WORLD COVERAGE OK` with 29/29 entries
  covered (`ticks=563 avg_ms=1.696 max_ms=6.689`, `total_ms=9459`).
- `load_check.gd` prints `LOAD OK`; `play_through_check.gd` prints
  `PLAY THROUGH OK`; `fight_check.gd` prints `FIGHT OK`.
- `guide_drift_check.gd` prints `GUIDE OK`.
- All other headless checks (`progression`, `chapter`, `rpg`, `method`,
  `skill`, `server`, `net`, `account`, `art`, `controls`, `options`) print
  their OK markers and exit 0.
- `python3 -m pytest tests -q` passes 155 tests; `ruff check scripts tests`
  passes.
- `docs/audits/world-coverage.md` was updated for the new gather tile and
  reach logic; `plans/knowledge/ci-causes.md` records the P4 causes and
  prevention rules.

## Design choices for Jermont

- The gather node tile moved from `(16,14)` to `(17,15)` because the training
  partner work tile `(16,14)` is occupied at day 5 10:30. Confirm the new tile,
  or pick another free town tile in `game/world/events.json`.
- Rest-bonus campfires and wells now allow one bonus per character per
  interactive per game clock minute, saved as `interactive_rest`. Confirm that
  window and the reuse of the line `already used` for a repeat; tell me if a
  different player-facing line or once-per-event rule is wanted.
- Event gather `left` amounts and defeated event creature keys persist in
  `event_state.json` across restart inside the same occurrence. Confirm that
  an event pile should not refill and an event creature should not respawn
  after a server restart mid-window, and confirm the backup/clear handling for
  that state file.
- Event kind is now limited to `town`, `rest`, `work`, `wild` and `gather`; an
  unknown kind stops server start. Confirm no new event kind is planned before
  this list is extended.
- People, other players and closed doors or gates block movement, and a walk
  routes around them. Confirm that two players may not share a tile and that a
  closed door needs to be opened before walking onto its tile.
- Malformed config startup errors now use the single line
  `"<file> (<path>): <first raw error>"` naming the entry index or id. Confirm
  that this operator-facing wording and only the first error are wanted.
