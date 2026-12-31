# Awareness, evade and block

This report records what the game already does for Jermont's rule that
evading and blocking come from the character's awareness level, not a button
choice. The rule already exists in the code; no game rule was rebuilt. This
file is the missing report of what exists, which factors are observed, which
are not, and where the decision is made.

## Finding

The awareness rule was added in commit `2fee2dc` ("Make evade and block come
from awareness, never a button") and is on `main`. It is server-owned and
deterministic for a given seed and inputs.

The decision is made in one place:

1. `game/fight/awareness.gd` `Awareness.read` computes the read score from the
   defender, attacker and environment state, clamps the chance, compares one
   chance roll, and returns `slip`, `catch`, `half` or `take`.
2. `game/fight/fight.gd` `Fight.awareness_read` collects the live state and
   draws the chance roll from the seeded `awareness_rng` stream.
3. `game/fight/fight.gd` `Fight._awareness_defend` applies the outcome in
   `_resolve_active` and `_resolve_table_active`: `slip` and `catch` stop the
   blow, `half` halves damage and poise, `take` lands full. It writes a plain
   log line with the result and reasons, and a successful read adds practice
   to `guarding` and `notice`.

The fight still has hidden-intent timing first: the move roll, guard stance
and timed parry press can stop a blow before the awareness read. The parry
press is not called Block or Evade. There is no Block or Evade button,
command, menu line or key binding; the existing check scans controls, input
map, fight buttons, pick cards and ring choices, and the server refuses
`block`, `evade`, `fight_block`, `fight_evade` and the matching move ids with
no state change. The manual says intent is the player's read and the body's
answer is awareness.

## The eleven awareness factors today

| Factor | Live source the code reads | Status today |
| --- | --- | --- |
| 1. Surroundings: open ground, cover, walls | `env.space` (`open_road` +4, `cornered` -8), `env.cover` (each street prop +3, cap +9), `env.walls` (each +3) | Open ground and cover are observed. **PLACEHOLDER: walls are not observed in live fights.** `env["walls"]` is never set by `fight.gd`; it defaults to 0. The wall test only supplies a value by hand. |
| 2. Weather | `env.weather` from the fight setup and weather steps: clear, rain, wind, cold, and later rain_heavy, downpour, wind_gust, gale, sleet | Observed. Clear +4; rain -8; wind -6; cold -5; heavier states lower it more. |
| 3. Light and dark | `env.light`: day, dusk, night, lamp_pool, shadow, glare | Observed. Day +4; dusk -4; night -14; lamp_pool +6; shadow -6; glare -6. |
| 4. Footing | `env.ground.condition`: dry, wet, gravel, mud, slope, stairs | Observed. Dry +4; wet -6; gravel -3; mud -16; slope -5; stairs -6. Base ground (road, pavement, grass) is not part of the awareness read. |
| 5. Balance | Defender's current `balance` against center 4, 2 points per step | Observed. Steady balance raises the read; low balance lowers it. |
| 6. Distance | `band()`: close, near, mid, far | Observed. Close -4; near +4; mid +2; far -6. |
| 7. The moment (timing) | Attacker's current phase: idle, windup, active, recovery | Observed. Wind-up +6; active -10; recovery +3; idle 0. |
| 8. Chance | `awareness_rng` 1 to 100 from the fight seed; outcome margins 80/55/45/-9999 | Observed as the server roll. |
| 9. Combat knowledge | Defender `wits` stat (2 each), best fight skill capped 1 to 5 (5 each), notice tier capped 1 to 5 (5 each) | Observed. |
| 10. The defending skill that fits the attack | `Awareness.defending_skill` maps `fight hand to hand` and `shoot` to `guarding`; `defend_level` capped 1 to 5 (5 each) and `defend_tier` capped 1 to 5 (8 each) | Observed. A successful read adds practice and proof toward `guarding` and `notice`. |
| 11. The attacker's skill in the incoming attack | Attacker's level in the move's skill capped 1 to 5 (-9 each) and `tier_strength` capped 1 to 5 (-5 each) | Observed. The move and action supply the attack skill; table moves use `fight hand to hand`. |

Missing or not observed today: **only the walls part of surroundings**. The
code path and weight exist, but live fights do not supply a wall value. It is
marked `PLACEHOLDER:` above and must not be counted as an active factor until
the fight setup supplies it; the tests must not fake it for live play.

## What is placeholder

Every number, word and log line in `game/fight/awareness.json` is placeholder
data for Jermont to tune. The file note starts with `PLACEHOLDER:` and the
manual says so to the player. The current values are:

- Base score -10; chance floor 5; chance ceiling 150.
- Weights: open ground +4, cornered -8, cover +3 each up to +9, wall +3 each,
  the weather, light, footing and distance tables above, balance center 4 and
  2 per step, timing windup +6 / active -10 / recovery +3, wits +2, best
  combat skill +5 per step, notice tier +5 per step, defend level +5 per step,
  defend tier +8 per step, attacker skill -9 per step and attacker tier -5 per
  step.
- Outcome margins: slip 80, catch 55, half 45, take below 45. Damage and poise
  are 0 for slip and catch, 50 percent with minimum 1 damage for half, and 100
  percent for take.
- Practice raises `guarding` and `notice` with proof event `guard_act`.
- Every reason word and every log line in the `words` and `lines` blocks is
  `PLACEHOLDER:` text.
- The walls weight is a placeholder for an unobserved factor; it is not live
  data yet.

Every literal `PLACEHOLDER:` value in `game/fight/awareness.json` is listed here for Jermont:

```text
note
words.weather.clear
words.weather.rain
words.weather.wind
words.weather.cold
words.weather.rain_heavy
words.weather.downpour
words.weather.wind_gust
words.weather.gale
words.weather.sleet
words.light.day
words.light.dusk
words.light.night
words.light.lamp_pool
words.light.shadow
words.light.glare
words.footing.dry
words.footing.wet
words.footing.gravel
words.footing.mud
words.footing.slope
words.footing.stairs
words.open_ground
words.cornered
words.cover
words.wall
words.balance_high
words.balance_low
words.distance_good
words.distance_bad
words.timing_good
words.timing_bad
words.knowledge
words.defend
words.attacker
lines.slip_you
lines.slip_other
lines.catch_you
lines.catch_other
lines.half_you
lines.half_other
lines.take_you
lines.take_other
lines.reason
lines.no_help
lines.no_hurt
```

No number here is Jermont's final balance number. He sets the final values in
`game/fight/awareness.json`.

## Low attacks and the need for caution

Low attacks already follow the skill tier rule in `game/rpg/skill_tiers.json`
and the player manual: a basic user lands a low move for its base damage, and
Mastery adds the tier damage and accuracy bonus. `session_playthrough_check.gd`
step 7 checks that the same low attack lands harder and at a higher chance at
Mastery, and that a careful Mastery user wins while a basic user and a
careless Mastery user lose to the strong enemy. All those tier numbers are
`PLACEHOLDER:` data too.

The fight still needs hesitation, caution and strategy: the ring triangle
(press beats hold, hold beats give ground, give ground beats press), the hidden
intent tell, the wind-up/active/recovery windows, the timed parry, stamina,
guard, distance and the 10/5/5 move picks. The awareness read adds the body's
answer after that read; it does not remove those choices.

## Checks today

`game/tests/awareness_check.gd` is a blocking step in
`.github/workflows/godot.yml`. It checks the config is placeholder data, every
listed factor moves the read, good footing and clear weather slips a weak blow,
mud and dark take the hit, a strong attacker lowers the read, the log lines
are plain, the fight wiring and skill practice work, no input command names
block or evade, and the server refuses block and evade lines with no state
change.

The check also measures direction over all 100 chance rolls with the same
attack and environment, using lands = half-catch plus take, evade = slip and
block = catch. It prints these measured lines on every run:

```text
AWARENESS DIRECTION: high awareness lands 31/100 (slip 44, catch 25, half 10, take 21); low awareness lands 100/100 (slip 0, catch 0, half 0, take 100)
AWARENESS ATTACKER: weak skill lands 31/100 (evaded 44, blocked 25); strong skill lands 87/100 (evaded 0, blocked 13)
```

It fails if low awareness does not land more often than high awareness, if a
stronger attacker does not land more often, or if the stronger attacker is not
harder to evade. The numbers come from the placeholder values in
`game/fight/awareness.json`; Jermont sets the final values.
