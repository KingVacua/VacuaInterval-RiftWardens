# World coverage check

Scope: `game/tests/world_coverage_check.gd`, its inherited helpers in
`game/tests/world_coverage_base.gd`, and the blocking world coverage
check in `.github/workflows/godot.yml`. The check drives one real listening
`WorldScene` through one scripted player using normal client commands only:
no teleport, no direct position write, no direct inventory write and no rule
call that moves or changes the player. The harness uses only the existing test
hooks for the server clock (`now_override`, `env.set_time`) and deterministic
creature fights (`rules.fixed_fight_seed`).

The check runs the whole coverage pass **20 times in a row in one process**.
Each pass uses a fresh isolated temporary store. Every pass is compared field
by field and the first differing field fails the run. The success proof line is:

```text
WORLD COVERAGE REPEAT OK (20 runs, same result)
```

## How to run

From the repository root:

```sh
godot --headless --path game --script res://tests/world_coverage_check.gd
```

The script exits 0 only when all 20 passes cover every entry, have no orphan,
no failure, no repeat difference, and stay inside the timing guards. It prints
the `COUNT`, `UNREACHED`, `ORPHAN`, tick, time and `WORLD COVERAGE OK` lines once
for the first pass, then the repeat line. On a difference it prints:

```text
WORLD COVERAGE REPEAT FAIL run=2 first_differing_field=final.health 9 vs 8
```

and exits 1. A failed first pass prints its own failure summary and exits 1.

## What the check covers

The check reads `game/world/areas.json`, `creatures.json`, `events.json`,
`interactives.json`, `shop.json`, `rest.json`, `game/rpg/items.json` and every
map text file, then drives the live world through all content:

| File | Covered / total | What is exercised |
| --- | --- | --- |
| `areas.json` | 6/6 | `town`, `wild`, `market_lane`, `wood`, `shore`, `mill_yard`; all 12 directed exit tiles walked by normal movement, including `mill_yard` |
| `creatures.json` | 2/2 | `wild creature 1`, `wild creature 2`; all 11 fixed spawn tiles fought, both kinds met and beaten, both discovery rows report `seen` and `beaten` |
| `events.json` | 7/7 | work morning, market evening, rest evening, gather day, wild surge, mill gather and mill work, each checked at its active clock window with its effect |
| `interactives.json` | 14/14 | every sign, door, chest, campfire, well, gate, lever and standing stone landmark used from a free reachable tile inside reach, with its state, inventory, light, health or discovery effect checked |
| `rest.json` | 1/1 | rest tile `14,14` used during the rest-evening bonus (+2 tick) and again with no event active (base +1 per tick until full) |
| `shop.json` | 3/3 | `shop` lists all rows and `item-might`, `item-wits`, `item-rest` are bought and checked against the starting wallet |

Total: 33/33 entries covered, 0 `UNREACHED`, 0 `ORPHAN`. The same pass also
checks the work tile, work cooldown cut, bank read/deposit/withdraw, town
chapter mark page open/close, gather ground pile `take`, and the extra wild
surge creature tile. Any missing map, non-walkable exit/spawn/interactive/rest
tile, unwired entry or extra map file is reported as `UNREACHED`/`ORPHAN` and
fails the check.

## Sources of difference removed

| Source | Found in the old check | Fix so the result is the same every run |
| --- | --- | --- |
| Time of day / system clock | `world.now_override` was set only after `_make_client`; accounts used the system clock; saved file, log and backup timestamps used the host time; the temporary path and server port were built from `Time.get_ticks_usec()`. | `world.now_override` and `world.accounts.now_override` are fixed at `1000.0` before login and before any world work. Server time advances by an integer centisecond counter (`clock_centis`), applied once as `1000.0 + float(clock_centis) / 100.0`. System-time strings only go to the disposable temporary store and are never read into the result or snapshot. Port and temp path use the process id and run index, not a clock. |
| Frame timing / awaits | The world was added with `process` enabled, `offload_hashing` was true (`listen`), and account calls awaited `create_timer(0.02)` while the engine ran real frames. Real frame delta reached `world._process` during PBKDF2 hashing, moving people and world timers by an amount that depended on runner load. | `world.set_process(false)` and `client.set_process(false)` happen immediately after the node is added; the first frame await is before any world exists. `offload_hashing` is false and account calls are synchronous, so there is no timer wait and no real frame delta. Every world tick is called by hand with the fixed `STEP_SECONDS = 0.15`. Cleanup frees the server and client synchronously. |
| Random numbers | Win fights used fixed seeds 1 and 6, but `_meet_and_leave` started a creature fight with `fixed_fight_seed = -1`, which called `randi_range(1, 999999999)`. Character ids use a CSPRNG and saved timestamps use system time. | Every creature fight now has a fixed seed: win fights 1/6 as before, meet-and-leave uses `MEET_FIGHT_SEED = 2`, and the hook is reset to `-1` after each fight. Weather uses the existing fixed `WorldEnv.WEATHER_SEED`. Character ids and timestamps are throwaway file/log values outside the result and are never compared. |
| Unordered dictionary / array order | `failures` was not sorted; snapshot fields such as inventory, discoveries and active events depended on dictionary insertion/order. | `covered` ids, `unreached`, `orphans`, `failures`, inventory, active events and discoveries are sorted in the result and output. `CONTENT_FILES` has a fixed order. The first-difference comparison sorts key names before walking them. |
| Filesystem order | Map directory files and recursive temp cleanup used raw `DirAccess` order. | Map file listings and cleanup directory/file listings are sorted. The store's account/character lists are already sorted by the game. Only one account and one character exist in each disposable store. |
| Locale | Time/date text and host formatting differed by machine; no locale-stable rule guarded output. | All result values are strings, booleans or integers; strings are compared exactly and sorted by Godot's codepoint order. Fixed ASCII format strings print timing numbers. No locale-sensitive parse or date format is used in the result. |
| Float equality | `now_override` accumulated `+= 0.1`, `+= 0.15`, `+= 3.1` and was compared against server timing windows. | The harness clock uses integer centiseconds (`COMMAND_CENTIS = 10`, `STEP_CENTIS = 15`, waits 310/200) and assigns one deterministic float value. Coverage assertions use integer health/counts, strings and booleans. The snapshot comparator uses a `1e-6` epsilon for any float and timing fields are excluded from the repeated-result comparison. Server rest/env comparisons already use the `1e-6` epsilon guard. |
| Shared temp path | `user://world_coverage_<ticks_usec>` was timestamp-derived and not cleaned before use; a crashed or concurrent process could collide. | Each run uses `world_coverage_<pid>_<run>` under `/dev/shm` when that writable shared-memory directory exists, otherwise under `user://`, cleaned before and after the run. The path is unique per process/run and never shared. Work stays outside the repository. |
| Work past a time limit | Exit-step selection scanned every map tile and ran a full BFS per candidate: **9,151** `PathFinder.find` calls took **8,748 ms** in one local profile, out of **14,995 ms** total. | `_step_off_exit` now computes one exit-free BFS distance map per step and checks candidates in deterministic distance/y/x order; path results are cached by map/tile pair. One local run dropped from **13–15 s** to **5.1 s**. The 60 s total budget is unchanged. |
| Wall-clock single-tick max | The check failed if one tick exceeded 50 ms. A local run failed this way with `avg_ms=4.752 max_ms=70.855 total_ms=7837`; reruns passed. The failed CI step ran about 13 s, well under the 60 s total budget. | Keep the original 50 ms target as the **p95** guard (at least 95% of ticks at or below 50 ms), add the CI-1 **25 ms average** guard to catch sustained slowdown, and keep the **150 ms single-tick spike ceiling** for one shared-runner pause. The same guards and proof are used by `Load check` in `docs/audits/load-check-stability.md` (`CI-1`). Timing is separate from the repeated-result snapshot; the total 60 s guard is unchanged. |

## Timing guards and proof

| Guard | Value | Purpose |
| --- | --- | --- |
| `TICK_AVG_BUDGET_MS` | 25 ms | Catches a sustained slowdown that raises every tick. |
| `TICK_BUDGET_MS` (p95) | 50 ms | Keeps the original per-tick target for at least 95% of ticks. |
| `TICK_SPIKE_CEILING_MS` (max) | 150 ms | Allows one shared-runner scheduling pause while still failing a large stall. |
| `TOTAL_BUDGET_MS` | 60000 ms | Unchanged per-pass total budget. |

Measured local runs on this piece:

| Run | ticks | avg_ms | p95_ms | max_ms | total_ms | Result |
| --- | --- | --- | --- | --- | --- | --- |
| Old check, clean profile | 598 | 2.610 | not measured | 9.637 | 13045 | pass (old 50 ms max guard) |
| Old check, profiling print overhead | 598 | 3.522 | not measured | 13.248 | 15705 | pass |
| Refactor first run | 598 | 3.050 | not measured | 12.405 | 5496 | 20 repeats pass |
| Outlier observed before guard change | 598 | 4.752 | not recorded | 70.855 | 7837 | old 50 ms max guard failed; 4.752 avg and 70.855 max fit the 25/50/150 guards |
| Earlier final local run | 598 | 2.798 | 5.952 | 14.881 | 5063 | 20 repeats pass, 2m09s wall for all 20 |
| Final verification run | 598 | 3.837 | 7.562 | 27.179 | 6147 | 20 repeats pass, 1m58s wall for all 20 |

The failed CI `World coverage (blocking)` steps were about 13 s each (for
example main step 11:45:47–11:46:00Z and P18 PR attempt 1 step
12:51:24–12:51:37Z), and the rerun passed. The CI failure log tail was not
publicly readable; the local guard-band rejection above reproduces the
single-outlier pattern and fixes it without removing coverage work.

## CI wiring and time cap

The check now performs 20 passes in one process, about 2 minutes locally.
The `headless` job used to run close to its 15-minute cap, so putting 20 passes
inside it would exceed the cap. No timeout was raised. Instead,
`.github/workflows/godot.yml` has a dedicated blocking `world-coverage` job
that checks out, imports the project, runs the same script, and requires:

- exit code 0,
- `WORLD COVERAGE OK`,
- `WORLD COVERAGE REPEAT OK (20 runs, same result)`,
- no `SCRIPT ERROR`, `Parse Error` or `^ERROR:` line.

The long `Fight check` and `Play through check` steps now run in parallel in
`headless-fight-play`, so both it and `headless` keep room under their
15-minute caps. The script itself is unchanged by wiring and can still be run
directly.

## Prevention rule for CI notes

A blocking check on shared CI must not let one wall-clock maximum decide a
deterministic coverage result: isolate and fix nondeterministic inputs (real
frames, unseeded RNG, unsorted files/dicts, wall-clock temp paths and float
time), keep the intended per-tick target as p95 with an average guard and a
measured spike ceiling (`CI-1`), and prove repeatability by running the whole
check 20 times in one process and failing on the first differing field.

## Hardening for slow or strange runners (P20)

The check now follows CI-2 before it starts the server. Every world JSON file,
item definition, map text file and cross-file content id is validated in
preflight. A missing or empty file, an empty map, an exit that leads to no
area, a blocked exit with no return, a creature kind or item id that no world
file holds, or an interactive whose map no area holds stops the run with one
plain refusal line that names the file and the problem:

```text
WORLD COVERAGE FAIL: <file>: <problem>
```

Examples from the real attack runs:

```text
WORLD COVERAGE FAIL: res://world/creatures.json: file is missing
WORLD COVERAGE FAIL: res://world/maps/mill_yard.txt: map is empty or too large
WORLD COVERAGE FAIL: res://world/areas.json: area town exit 19,29 leads to no area: nowhere
WORLD COVERAGE FAIL: res://world/areas.json: area wild spawn kind has no entry in res://world/creatures.json: ghost creature
```

An unwritable temp folder is refused with one line naming the temp path and
`temp folder cannot be created or written`. The check tries `/dev/shm` then
`user://` as before; the optional test-only `WORLD_COVERAGE_TEMP_ROOT`
environment variable points attack tests at an unwritable path. Empty-path
cleanup is a no-op.

The check keeps fixed loop caps and adds a deterministic
`MAX_TICKS_PER_RUN = 5000` tick cap, so a longer gate or slow path cannot hang;
normal passes use about 600 ticks. A slower host that pushes the measured tick
average over 25 ms, p95 over 50 ms, max over 150 ms or total over 60 s gives
one refusal line naming `world_coverage_check.gd` and the problem. Coverage
results never depend on wall-clock time; only those measured timing guards do.

Repeatable tests for these cases live in `scripts/world_coverage_attacks.py`.
A break test in `scripts/world_coverage_breaks.py` moves the real
`PLACEHOLDER gather day` event window off day 5 in a temporary copy, requires
`WORLD COVERAGE FAIL: gather day event is not active at day 5 10:30`, restores
the copied file, and requires the full 20-run pass again:

```text
WORLD COVERAGE BREAK OK [event_window_closed] gather day event is moved off day 5 so its one real coverage item is missed: WORLD COVERAGE FAIL: gather day event is not active at day 5 10:30
WORLD COVERAGE RESTORE OK [event_window_closed] world/events.json: WORLD COVERAGE OK / WORLD COVERAGE REPEAT OK (20 runs, same result)
```

The full attack and job review is in
`docs/audits/world-coverage-hardening.md`. The blocking `world-coverage` job
keeps `timeout-minutes: 15` (more than the 60 s check budget), runs only
`world_coverage_check.gd` (no nested end-to-end tests), and has no
pull-request skip. `tests/test_world_coverage_stability.py` adds
`test_world_coverage_job_shape_is_guarded` to lock the job, its timeout lower
bound, the pull-request trigger and the blocking checks so a later edit cannot
quietly drop the job or shorten its timeout.
