# World coverage hardening audit

Scope: `game/tests/world_coverage_check.gd`, its inherited helpers in
`game/tests/world_coverage_base.gd`, the blocking `world-coverage` job in
`.github/workflows/godot.yml`, `tests/test_world_coverage_stability.py`,
`scripts/world_coverage_attacks.py`, `scripts/world_coverage_breaks.py` and
their tests. Every change is in this pull request. No game data, story text,
canon, protocol field, item list, other workflow or timeout was changed.

The goal was to treat the coverage check like a blocking CI gate fed by a slow
or strange runner: bad input must give one plain refusal line that names the
file and the problem, a real missing coverage item must still fail for the
right reason, and the job file must keep its timeout, blocking steps and
pull-request trigger.

## How to run

Run the attack runner, break runner and focused tests from the repository root:

```sh
python3 scripts/world_coverage_attacks.py --godot "$GODOT_BIN"
python3 scripts/world_coverage_breaks.py --godot "$GODOT_BIN"
python3 -m pytest tests/test_world_coverage_stability.py tests/test_world_coverage_attacks.py tests/test_world_coverage_breaks.py -q
```

In CI the `audit` workflow runs the Python tests with fake Godot executables;
the `world-coverage` job runs the real 20-pass check in the Godot container.

## Attack tests and results

Each attack runs the real headless check on a fresh temporary copy of `game/`.
A refusal case must exit nonzero, print exactly one `WORLD COVERAGE FAIL:`
line and no `WORLD COVERAGE OK`; a pass case must exit 0 with `WORLD COVERAGE OK`
and the exact repeat line. Every case has a hard process timeout so a hang is
a failure, and the result is never taken from wall-clock elapsed time.

| Attack | Change in the temporary copy | Result |
| --- | --- | --- |
| Slower host | Add 30 ms of wall-clock delay inside the timed part of every `_tick` | Refused cleanly: `WORLD COVERAGE FAIL: world_coverage_check.gd: server tick average 32.724 ms is over the 25 ms budget` |
| Longer gate | Make every walking step wait one extra tick in `WorldRules.step()` (longer route through gates) | Passed cleanly: `WORLD COVERAGE OK / WORLD COVERAGE REPEAT OK (20 runs, same result)` |
| Missing data file | Delete `game/world/creatures.json` | Refused cleanly: `WORLD COVERAGE FAIL: res://world/creatures.json: file is missing` |
| Empty map | Empty `game/world/maps/mill_yard.txt` | Refused cleanly: `WORLD COVERAGE FAIL: res://world/maps/mill_yard.txt: map is empty or too large` |
| Exit leads nowhere | Change the town exit from `wild` to `nowhere` | Refused cleanly: `WORLD COVERAGE FAIL: res://world/areas.json: area town exit 19,29 leads to no area: nowhere` |
| Unknown content id | Change a wild spawn kind to `ghost creature`, a kind no world file holds | Refused cleanly: `WORLD COVERAGE FAIL: res://world/areas.json: area wild spawn kind has no entry in res://world/creatures.json: ghost creature` |
| Unwritable temp folder | Set `WORLD_COVERAGE_TEMP_ROOT` under a regular file so the temp folder cannot be created | Refused cleanly: `WORLD COVERAGE FAIL: <temp path>/world_coverage_<pid>_1: temp folder cannot be created or written` |

The attack runner also tests the check's refusal path for empty or unreadable
JSON files and unknown creature, item, event and interactive references. No
attack hung, no missing-data case passed, and the only wall-clock use is the
measured timing guard; coverage decisions use fixed tick counts and fixed
centisecond clock steps.

## Break test and result

The break runner copies `game/`, moves the real `PLACEHOLDER gather day` event
window from day 5 to day 4 in the copied `world/events.json`, runs the check,
restores the file, and runs the check again:

```text
WORLD COVERAGE BREAK OK [event_window_closed] gather day event is moved off day 5 so its one real coverage item is missed: WORLD COVERAGE FAIL: gather day event is not active at day 5 10:30
WORLD COVERAGE RESTORE OK [event_window_closed] world/events.json: WORLD COVERAGE OK / WORLD COVERAGE REPEAT OK (20 runs, same result)
ALL WORLD COVERAGE BREAKS OK: 1 of 1
```

The check fails because the real event coverage item is missed, not because of
a syntax or config refusal. After the copied item is restored, the full 20-run
check passes again and prints the repeat line. The real repository data file is
unchanged.

## CI-2 rule and job file shape

The check now follows CI-2 in `plans/knowledge/ci-causes.md`: fixed clock and
tick inputs, deterministic seeds, sorted output, integer centiseconds, PID/run
temp paths and cached pathfinding stay in place; the 50 ms p95, 25 ms average,
150 ms spike ceiling and 60 s total budget are unchanged. The new input
preflight and tick cap add deterministic refusals before any wall-clock timing
guard can decide a result.

The blocking `world-coverage` job was reviewed and left unchanged:

- `timeout-minutes: 15` (900 s) is greater than the check's own 60 s per-pass
  budget and was not raised.
- It runs `res://tests/world_coverage_check.gd` only. It does not run
  `play_through_check.gd`, `scripts/play_breaks.py` or another end-to-end suite
  nested inside itself.
- `godot.yml` triggers on `pull_request`, the job has no `if:` skip, and its
  steps fail on a nonzero exit, missing `WORLD COVERAGE OK`, missing exact
  repeat line or engine script error.
- `tests/test_world_coverage_stability.py` adds
  `test_world_coverage_job_shape_is_guarded`, which locks the job block,
  timeout lower bound, pull-request trigger, blocking checks and absence of
  nested end-to-end tests so a later edit cannot quietly drop the job or
  shorten its timeout.

## Findings fixed

| ID | Risk | Fix |
| --- | --- | --- |
| W20-1 | Missing, empty or malformed data files produced many `UNREACHED`/`ORPHAN` lines plus engine parse errors instead of one plain refusal line. | Preflight reads every world JSON and map before starting the server, checks file size and JSON shape, and prints one `WORLD COVERAGE FAIL: <file>: <problem>` line naming the file and problem. |
| W20-2 | An exit leading to no area started the real server with a partial rule object and produced engine errors in the check. | Areas are validated before start for unknown destinations, blocked exits and missing return exits; server config errors also become one parsed refusal line instead of retrying. |
| W20-3 | Unknown cross-file content ids (creature kinds, item ids, event places/effects, interactive maps) were only noticed after driving the world or as raw orphans. | Preflight validates spawn kinds, shop/event item ids, event places and tiles, interactive maps and tiles, and map files without an area. |
| W20-4 | An unwritable temp folder could fall through to a bad server path or leave cleanup pointing at an empty path. | Each candidate temp folder gets a write probe; failure refuses with one line naming the temp path and problem; empty-path cleanup is a no-op. A test-only `WORLD_COVERAGE_TEMP_ROOT` override lets attack tests point at an unwritable path. |
| W20-5 | A longer path or gate could run up to large loop bounds, and timing failures could print multiple budget lines. | Added a fixed `MAX_TICKS_PER_RUN = 5000` tick cap; the first timing-budget breach is one refusal line naming `world_coverage_check.gd` and the problem. Fixed loop caps remain, so the check cannot hang. |
| W20-6 | No guard locked the new blocking job shape, and no break test proved the check still catches a real coverage gap. | Added the job-shape guard test, the fake-Godot attack/break runner tests, and ran the real Godot attack and break scenarios recorded above. |

## Design choices for Jermont

- Confirm the one-line refusal format `WORLD COVERAGE FAIL: <file>: <problem>`
  for bad input, with the check exiting 1 before printing `COUNT` or timing
  lines. Normal coverage gaps still print the existing sorted `UNREACHED` and
  `ORPHAN` lines plus the failure summary.
- Confirm `MAX_TICKS_PER_RUN = 5000` (normal pass is about 600 ticks) as the
  deterministic anti-hang cap for a longer gate or slow path.
- Confirm `WORLD_COVERAGE_TEMP_ROOT` as an optional test-only override; when it
  is unset, the default `/dev/shm` then `user://` fallback is unchanged.
- Confirm 30 ms per-tick delay as the slower-host attack threshold; a 30 ms
  delay is over the 25 ms average guard, while the longer-gate attack passes.
