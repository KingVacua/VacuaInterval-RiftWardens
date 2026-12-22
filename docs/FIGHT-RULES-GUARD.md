# Fight rules guard for Unacceptable Online

The ring rules and the fixed fight clock decide combat in Unacceptable Online.
This guard makes a quiet change to either one fail a blocking check.

## The rule

Every ring choice is listed once in `game/fight/fight.gd` and
`game/fight/odds.gd` as `RING_CHOICES`: `press`, `hold`, `give_ground`.

The beats table `RING_BEATS` is one triangle:

- press beats hold
- hold beats give_ground
- give_ground beats press

No choice beats itself, and no pair points the wrong way. The rule line
`RING_RULE` says: `press beats hold, hold beats give ground, give ground beats press`.

The server runs every live fight on one fixed tick rate,
`WorldRules.FIGHT_TICK_RATE_HZ = 30` in `game/server/world_rules.gd`. The rate
must stay a positive integer. `advance_fights(delta)` adds
`delta * FIGHT_TICK_RATE_HZ` to its tick accumulator and advances one fight
tick for each whole step. The accumulator must not lose or add ticks over a
long run.

The ring values and tick rate are rule inputs. No story text, canon or final
number is changed here. Placeholders stay for Jermont.

## What the guard checks

`game/tests/fight_rules_guard_check.gd` runs headless in Godot 4.4. It fails
when any of these is broken:

- `RING_CHOICES` has each of `press`, `hold`, `give_ground` exactly once, with
  no duplicate, missing, unknown or extra choice, in the documented order.
- `RING_BEATS` has one value for every choice, each value is another choice,
  and every choice beats exactly one other choice.
- The table has no self-beat and no wrong-direction beat. Each edge matches
  press beats hold, hold beats give_ground and give_ground beats press.
- The runtime `Odds.ring_winner` result matches the table for every pair,
  including an empty result on equal choices.
- `RING_RULE` text matches the triangle.
- `FIGHT_TICK_RATE_HZ` is a positive integer (not zero, negative or a float).
- The fixed tick accumulator gives exactly 60,000 ticks and clock steps over
  60,000 fixed 1/rate steps, then stays within one tick of the expected
  180,000 ticks over 6,000 seconds of 60 frames per second with the accumulator
  left inside 0 to 1.

The guard prints one plain failure line for each problem, naming the source
file, the line number and what broke. It exits 1 on any failure and prints the
pass line only when every check passes.

The blocking `fight-rules` job in `.github/workflows/godot.yml` runs this
script in the Godot container on a pull request. It is not skippable, has
`timeout-minutes: 10`, fails on a nonzero exit, and fails when the pass line or
an engine error is wrong. `tests/test_fight_rules_guard.py` locks the job shape
so a later edit cannot drop the job, make it advisory, remove the script or
shorten the timeout. No other workflow is changed.

## How to run it by hand

From the repository root:

```sh
python3 -m pytest tests/test_fight_rules_guard.py tests/test_fight_rules_breaks.py -q
godot --headless --path game --script res://tests/fight_rules_guard_check.gd
python3 scripts/fight_rules_breaks.py --godot "$GODOT_BIN"
python3 -m pytest tests -q
```

`tests/test_fight_rules_guard.py` checks the guard source, the job shape, the
doc, the README line and the CI cause entry. `tests/test_fight_rules_breaks.py`
tests the break runner with a fake Godot. The break runner copies `game/`,
flips one beat in the copied `RING_BEATS` table, runs the real guard, checks
the exact failure line, restores the copied file and checks the pass line.

## Exact pass and fail lines

A passing real guard prints:

```text
FIGHT RULES GUARD OK: 3 ring choices, 3 beats, positive tick rate, no clock drift
```

A flipped beat in `game/fight/fight.gd` line 64 prints:

```text
FIGHT RULES FAIL: game/fight/fight.gd:64: press now beats give_ground, expected press beats hold
```

Other guard failures use the same shape, for example:

```text
FIGHT RULES FAIL: game/fight/odds.gd:14: hold beats itself, expected hold beats give_ground
FIGHT RULES FAIL: game/server/world_rules.gd:91: FIGHT_TICK_RATE_HZ must be a positive integer, got 0
```

The break runner prints these lines for the beat flip:

```text
FIGHT RULES BREAK OK [beat_flip] press now beats give_ground instead of hold in a copy of RING_BEATS: FIGHT RULES FAIL: game/fight/fight.gd:64: press now beats give_ground, expected press beats hold
FIGHT RULES RESTORE OK [beat_flip] fight/fight.gd: FIGHT RULES GUARD OK: 3 ring choices, 3 beats, positive tick rate, no clock drift
ALL FIGHT RULES BREAKS OK: 1 of 1
```
