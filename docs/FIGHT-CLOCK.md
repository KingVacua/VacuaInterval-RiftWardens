# Fight clock and stamina

Every move runs on a clock in three windows: wind-up, active moment and recovery.
The clock decides the result; the fight view only draws it.

- A move spends stamina from its pool at its start.
- Low stamina lowers the chance to land and the chance to block.
- In wind-up the chance to land is lower and the chance to be blocked is higher.
- In the active moment the chance to land is highest.
- In recovery the character cannot act and is easier to hit.
- Every shown percent stays between 5 and 95.
- One plain line in the result says which factor moved the number: time, stamina or both.

The rule in one line: low stamina lowers the chance to land and the chance to block.

The placeholder numbers live in `game/fight/move_windows.json`: the stamina pool,
the move stamina cost, the stamina low factor, the time factors and the three
window durations for each move. These numbers are placeholders; Jermont sets the
final numbers.

## Live clock

`FightClock.step` takes the last delta and moves the move through idle, wind-up,
active and recovery. Finishing recovery ends the move. The step is pure and
deterministic: the same delta sequence always gives the same state. In a fight,
each side runs the clock every tick.

- A side in wind-up or recovery cannot land a hit.
- A press only counts inside the active parry window. An early press keeps the
  line `press is too early`; a late press keeps the line `press is too late`.
- Stamina is spent once at the start of a move, never per frame.
- The applied percent and the shown percent are the same number at the same
  instant. The view reads the server state and keeps no copy of its own.
- Percents stay inside 5 to 95 and keep naming the factor that moved them: time,
  stamina or both.

`game/tests/fight_clock_check.gd` prints these exact lines on success:

```
FIGHT CLOCK STAMINA: full hit 75% block 32%, low hit 36% block 15%
FIGHT CLOCK TRACE: 190 ticks, finished true
FIGHT CLOCK EARLY: press is too early
FIGHT CLOCK OK
FIGHT CLOCK REAL OK
```
