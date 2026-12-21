# Fight authority

The server is the only judge of fight timing, stamina and percents. A client
cannot win a hit the server did not allow.

## Fixed server tick

Every live fight runs on one fixed server tick rate of **30 Hz**
(`WorldRules.FIGHT_TICK_RATE_HZ = 30`). Each tick advances the fight clock for
both sides by the same step of 1. Clients send no tick and no numbers.

`world.advance_fights(delta)` adds real time to the server's tick accumulator
and steps `rules.advance_fights(delta)`. The server sends the new tick and
server-owned shown percents to every player in the fight.

## Refused messages

Every refusal returns one plain line and changes no fight state:

| Refusal | Exact line |
| --- | --- |
| Press from a side in wind-up | `cannot press during wind-up` |
| Press from a side in recovery | `cannot press during recovery` |
| Hit attempt during a side's own recovery | `cannot hit during recovery` |
| Move start with less stamina than the move costs | `not enough stamina` |
| Second move start from the same side inside one tick | `one move start per tick` |
| Any message carrying a client percent, phase or stamina number | `the server rolls and keeps every number` |
| Press after its active window closed (late packet) | `press is too late` |
| Press before its window opens (existing wording) | `press is too early` |
| A client-sent clock tick | `the server runs the fight clock` |

Shown percents stay server-owned and inside 5 to 95. The fight view's
`shown_percent()` reads the server's `percent` state and keeps no number of its
own. Two clients on one fight receive the same tick number and the same shown
percents for the same tick.

No data table changed. `game/fight/move_windows.json` and the other tables stay
as they are. No new placeholder number was added; the 30 Hz tick rate is the
existing `tick_rate_hz` value in `docs/network-contract.json`.

`game/tests/fight_authority_check.gd` prints these exact lines on success:

```
FIGHT AUTHORITY: 6 refusals, 0 state changes, ticks equal
FIGHT AUTHORITY OK
```
