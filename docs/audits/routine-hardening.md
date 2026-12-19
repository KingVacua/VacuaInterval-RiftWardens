# Daily routine and opening hours hardening audit (piece 5)

Scope: the daily routine and opening hours file (`game/world/routine.json`),
its strict loader (`game/server/world_routine.gd`), the townspeople runtime
(`game/server/world_people.gd`), opening-hour guards in
`game/server/world_rules.gd`, shared state in `game/server/store.gd`, the
client activity colours in `game/world/town_view.gd`, and the contract in
`docs/network-contract.json`. No story, book name or canon was decided.
`game/rpg/items.json` and every workflow file are unchanged.

## Risk table

| ID | Risk | Status | Prevention / fix | Tests |
| --- | --- | --- | --- | --- |
| P5-1 | A bad routine file could half-load or fail with several raw errors, and the routine was hardcoded so hours, places, sleep and states were not data. | Fixed | `WorldRoutine.setup` validates the whole file before use: unknown keys, missing person, missing person id, unknown place, unknown state, backwards or overlapping opening hours, gaps, backwards schedule hours and overlapping sleep all fail. `WorldRules.start` collapses the failure to one plain line `"routine.json (<path>): <first raw error>"` naming the entry, and `_abort_start` clears the world. | `world_check.gd` `_test_p5_bad_routine_data_refuses_start` |
| P5-2 | Shops and workplaces had no opening hours; a player could trade or work outside hours, and a closed place door did not block movement. | Fixed | Places carry HH:MM opening hours. `shop`, `buy` and `sell` refuse at closed hours with `the shop is closed` and change no wallet, item or stock. `work` refuses with `the workplace is closed` and changes nothing. The shop view shows closed in its existing text and lines keys with the same shape. Closed place door tiles join the shared blocked set, so walks refuse with `that tile is blocked` exactly like closed interactive doors. | `world_check.gd` `_test_p5_open_hours_and_closed_places` |
| P5-3 | Walking people ignored walls, closed doors, people and players, could overlap a player, and sent no late notice. Head-on or goal blocks could stall forever. | Fixed | People walk through the same `PathFinder` and blocked set players use. Every step rechecks walkability and dynamic blockers. Blocked routes clear and retry, never stepping onto a blocked tile. One plain world say line `<id> is late to <place>` is sent per late transition; an unobstructed walk arrives on time with no late line. | `world_check.gd` `_test_p5_walking_safe_late_and_doorway` |
| P5-4 | A person's place, state and route were not saved; a restart mid-walk could teleport or drift, and a clock mismatch could replay stale positions. | Fixed | `routine_state.json` stores `total_minutes` plus each person's tile, place, state, target and remaining route. `save_all` writes it, store backup includes it, `clear()` removes it and half-file recovery recovers it. Load restores only at the same server clock and validates every route tile as walkable, contiguous and not a closed door; a mismatched clock follows the schedule from the clock. | `world_check.gd` `_test_p5_save_load_mid_walk_and_backup` |
| P5-5 | Restarting through an active event window mid-routine could repeat announcements, drift event active state or lose the walk. | Fixed | Events, opening hours and routines all read the same injectable server clock; `prime` prevents repeated announcements; same-clock restart restores routine state, active event spans and opening hours; the next clock boundary ends the event window and changes the routine at once. | `world_check.gd` `_test_p5_event_window_restart_mid_routine` |
| P5-6 | Routine changes could have changed the network shape or protocol without need, or leaked a book name. | Checked - pass | The townspeople view keeps exactly `id`, `x`, `y`, `activity`; a person's place is server-only. Protocol stays 19 and the contract records the unchanged fields plus the new routine section. Place ids are neutral `place_*` and names start `PLACEHOLDER:`; person ids are existing neutral placeholders. | `world_check.gd` `_test_p5_contract_and_network_shape` |

## Verified without a code change

- The existing game clock (`game/server/world_env.gd`) already carries day,
  minute and injectable total minutes, is pause-safe and is shared by events
  and world life. Routines and opening hours read it and do not add a second
  clock.
- `PathFinder.find` already accepts a blocked set from P4; the routine walk
  uses it directly through the server's `_blocked_for_person` helper.
- Store backup, `clear()` and half-file recovery already share the state-file
  pattern from P4; `routine_state.json` is added to that same list.
- The existing coverage, load, play-through and fight checks remain green with
  no weakened assertions. The old townspeople tests were updated from the
  hardcoded home/work plan to the routine file's actual schedule and now also
  check routine state/place and unique tiles.

## Design choices for Jermont

- `routine.json` uses the existing neutral person ids `townsperson 1` to
  `townsperson 5` and `training partner`; places use neutral ids `place_a` to
  `place_u` plus `place_shop` and `place_work`. All names are placeholders;
  rename them in data as wanted.
- Opening hours are currently 06:00 to 22:00 for both the shop and the
  workplace so existing morning/day checks stay valid. Shops and
  workplaces close outside those hours, block their door tile and show one
  plain closed line. Confirm the hours, the closed lines and that the shop and
  work place doors are the place tiles at `27, 13` and `26, 13`.
- Sleep places and schedule states (working, resting, eating, closed; walking
  is server-set) are placeholder data. `townsperson 1` and `townsperson 4`
  still work through the night so the existing two-out night count holds;
  training partner works at `16, 14` during the day and is home at `17, 13`
  at the 6:40 start and in the evening.
- A blocked person sends one plain line per transition:
  `"<id> is late to <place_id>"` through the existing world say event path.
  Confirm that wording and that one line per transition is enough.
- Routine state saves `total_minutes` and only restores at the same clock
  minute; a restart at another clock follows the clock schedule instead of
  replaying old positions. Confirm this clock-mismatch rule.
- Protocol stays 19 because no view field or shape changed: a person's place
  stays server-side and the townspeople view is still `id`, `x`, `y`,
  `activity`.
