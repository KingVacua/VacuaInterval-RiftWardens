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
