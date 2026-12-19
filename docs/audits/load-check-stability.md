# Load check stability audit

Scope: the blocking `Load check` step in `.github/workflows/godot.yml` and its
script `game/tests/load_check.gd`. The failure was a single wall-clock tick
outlier on a shared CI runner. The fix keeps the same clients, the same 64-tick
command burst, the same store writes, the same trade/fight/disconnect/baseline
coverage and the same failure checks. No game data, protocol fields or other
workflows changed.

## How to run

Run the guard test and the full Python suite from the repository root:

```sh
python3 -m pytest tests/test_load_check_stability.py -q
python3 -m pytest tests -q
ruff check scripts tests
```

The blocking check itself stays:

```sh
godot --headless --path game --script res://tests/load_check.gd
```

`godot.yml` still requires `LOAD OK`, a zero exit code, and no script or engine
errors in `load.log`.

## Failure and passing numbers

The first `main` run after PR #80 (`50461722240`, commit `dbbfbfc`) failed in
`Load check (blocking)` at 07:50:15Z. The failed log line was:

```text
LOAD TICK ticks=64 commands=64 avg_ms=11.779 p99_ms=88.143 max_ms=88.143 budget_ms=50.0
LOAD TIME total_ms=10901 budget_ms=60000
LOAD FAIL: the server tick went over budget: 88.143 ms
```

All other phases and baselines passed in that run. The same job on rerun
(attempt 2) passed with:

```text
LOAD TICK ticks=64 commands=64 avg_ms=9.637 p99_ms=19.714 max_ms=19.714 budget_ms=50.0
LOAD TIME total_ms=10713 budget_ms=60000
LOAD OK
```

The load step takes 12 to 15 seconds wall clock in CI, including container
startup and import, and the check's own `total_ms` stays around 10 to 13
seconds against the 60 s budget.

## CI timings over several runs

All numbers below come from the `headless` job logs. `p99_ms` was printed by the
old check and, with 64 samples, its index is the last sorted sample, so it
equals `max_ms`.

| Run | Commit | Event/result | avg_ms | max_ms (old p99) | total_ms |
| --- | --- | --- | --- | --- | --- |
| `50461722240` attempt 1 | `dbbfbfc` | main push, failed | 11.779 | 88.143 | 10901 |
| `50461722240` attempt 2 | `dbbfbfc` | main push, passed | 9.637 | 19.714 | 10713 |
| `50457767355` | `5f9e20d` | main push, passed | 7.673 | 12.328 | 10165 |
| `50459978884` | `4a2c7ad` | PR, passed | 12.154 | 34.183 | 11914 |
| `50459970655` | `4a2c7ad` | branch push, passed | 9.470 | 28.765 | 10973 |
| `50459935491` | `0f04657` | branch push, passed | 7.704 | 10.331 | 10107 |
| `50456589646` | `3cf9368` | PR, passed | 11.376 | 16.119 | 12748 |
| `50456586099` | `3cf9368` | branch push, passed | 11.253 | 18.259 | 12703 |
| rehearsal 1 | `cdcf21f` | temp workflow, passed | 7.699 | 10.450 | 10086 |
| rehearsal 2 | `cdcf21f` | temp workflow, passed | 7.745 | 13.052 | 10151 |
| rehearsal 3 | `cdcf21f` | temp workflow, passed | 7.736 | 10.353 | 10129 |
| rehearsal 4 | `cdcf21f` | temp workflow, passed | 7.594 | 10.212 | 10143 |
| rehearsal 5 | `cdcf21f` | temp workflow, passed | 7.625 | 12.258 | 10107 |
| rehearsal 6 | `cdcf21f` | temp workflow, passed | 7.678 | 12.455 | 10168 |
| rehearsal 7 | `cdcf21f` | temp workflow, passed | 7.545 | 12.117 | 10150 |
| rehearsal 8 | `cdcf21f` | temp workflow, passed | 7.612 | 12.192 | 10180 |

The 15 passing CI runs had `avg_ms` from 7.545 to 12.154, `max_ms` from 10.212
to 34.183, and `total_ms` from 10086 to 12748. The one failed run had a normal
average, `11.779`, and normal total, `10901`; only one tick was far above its
neighbours at `88.143`. The earlier local audit in
`docs/audits/load-hardening.md` also recorded local passing `max_ms` up to
`48.3` against the 50 ms budget, so that budget had little headroom before CI
runner variance.

## Possible causes and evidence

| Possible cause | Evidence | Verdict |
| --- | --- | --- |
| Shared-runner wall-clock outlier (OS scheduling pause, CPU quota throttle, or a slow filesystem stall inside one timed tick) | Only one sample was `88.143`; the same run averaged `11.779`, total `10901`, and every other phase passed. The same commit on rerun had max `19.714`. Eight rehearsal runs on the same commit had avg `7.545` to `7.745` and max `10.212` to `13.052`. | Root cause. A wall-clock single tick on a shared runner is not a stable measure of server work at a 50 ms hard max. |
| Real store write stall inside the measured tick | `rules.handle` calls `save_all()` whenever a command changes state. In the load burst each changed command saves all four seated characters and the interactive state through atomic temp, backup and rename writes. That I/O is inside the `Time.get_ticks_usec()` window and can stall once on a busy host. | Contributing mechanism, kept in the check. Removing the writes would weaken coverage; the failed run's normal average and normal total show there was no general store slowdown. |
| Misleading `p99` index with 64 samples | `ceil(64 * 0.99) - 1 = 63`, so the old `p99_ms` was the maximum sample. The log showed `p99_ms=88.143 max_ms=88.143`, giving no separation between a typical tick and one outlier. | Contributing factor fixed by measuring `p95_ms`, the average, and the max against separate guard bands. |
| Shared port race at server start | The failed log printed `LOAD SERVER port=22631 listen=1`, then `LOAD CONNECT clients=6 seated=4 refused=2`, and all phases ran. `_start_server` retries six candidate ports and reports a port error before any tick measurement. | Rejected. No port failure appeared. |
| Real-time timeout in account, walk, rest, or total runtime | Failed log showed `LOAD TIME total_ms=10901 budget_ms=60000`; all timeout-based phases completed and no timeout failure line appeared. | Rejected. The only failure was the per-tick max. |
| Teardown or hash-worker race | Failed log showed clean `LOAD BASELINE label=after_everyone_leaves sessions=0 peers=0 connections=0` and `label=after_fresh_client_leaves`, with `jobs=0`; account replies are awaited and hash jobs finish before measurement. Teardown runs after the tick phase. | Rejected. Baselines and fresh login passed. |
| Real server workload regression | Same commit passed on rerun; eight rehearsal runs stayed at max `10.212` to `13.052`; other historical runs had max `10.331` to `34.183`. No game code or data changed between failed and passed runs. | Rejected. A real regression would repeat in the average and p95. |

## Fix

`game/tests/load_check.gd` now keeps the original 50 ms target for typical
ticks and adds two guard bands set from the CI timings above:

| Guard | Value | Proof and purpose |
| --- | --- | --- |
| `TICK_AVG_BUDGET_MS` (average over 64 ticks) | 25 ms | 2.06x the highest observed passing CI average (`12.154`) and 2.12x the failed run's average (`11.779`). Catches a sustained slowdown that raises every tick. |
| `TICK_BUDGET_MS` (p95 over 64 ticks, unchanged value) | 50 ms | The original per-tick budget now applies to the 95th percentile, so at least 61 of 64 ticks must stay at or under the original 50 ms target. |
| `TICK_SPIKE_CEILING_MS` (single-tick max) | 150 ms | 1.70x the observed `88.143` ms outlier and 4.39x the highest passing CI max (`34.183`). Allows one shared-runner pause while still failing a large stall or a real single-tick fault. |

The check fails if any of the three guards is crossed. It still runs the same
64 ticks, 64 commands, six scripted clients (four seated, two refused), peak
crowd 6, real store writes, trade/fight/disconnect checks, both baseline checks
and the fresh-client check. No coverage or leak check was removed.

`tests/test_load_check_stability.py` guards the fix: it locks the guard bands
and all three failure conditions, and checks that the same client list,
coverage markers and audit numbers stay in place. This prevents a future change
from silently returning to a single wall-clock max check at 50 ms or loosening
the bands without proof.

`plans/knowledge/ci-causes.md` records the cause and prevention rule under
`CI-1`.

## Verification

- Local Python guard test and full suite: see the PR checks.
- GDScript syntax, contracts and all headless checks: run by the blocking
  `godot` workflow on the PR and on `main`.
- After merge, the newest `main` run must pass `Load check (blocking)` on the
  first attempt, with no rerun.

## Design choices for Jermont

- Confirm the three guard bands: 25 ms average, 50 ms p95 (the original budget),
  and 150 ms single-tick spike ceiling.
- Confirm that one wall-clock pause under 150 ms is acceptable for this check.
  Sustained slowdowns still fail the average or p95 guard, and any tick over
  150 ms still fails.
- `world_coverage_check.gd` still uses its own 50 ms max budget and was not
  changed in this piece; say if it should get the same guard band later.
