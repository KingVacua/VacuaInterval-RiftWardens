# Taming approaches

This file names the four taming approaches, the intelligence tier rules,
what makes an approach fail and how trust works. All new taming numbers live
in the `taming_approaches` block of `game/world/pets.json`. Every number in
that block is an untuned `PLACEHOLDER` value for Jermont to tune. Existing
taming, capture and loyalty values are not changed.

## The four approaches

| Approach | What it is good for | What makes it fail |
| --- | --- | --- |
| Slow approach | Normal creatures and steady monsters, with patience alone. | Moving too fast spooks the creature. A failed step costs trust. |
| Bait and wait | Hungry monsters and normal creatures that come to food. | The bait can draw the wrong attention. A failed step costs more trust than Slow approach. |
| Track and follow | Cryptids and fabled creatures that keep to cover. | A long chase tires you and a failed step scares the creature badly. |
| Lure with a familiar creature or food | Cryptids, fabled creatures, ancient beasts and created hybrids that want the right lure. | The lure must be right. A failed step costs the most trust. This is the only wild approach for ancient beasts and created hybrids, and they also need high awareness or high taming skill. |

Each approach has its own `difficulty` (a chance penalty), `chance_bonus`,
`risk_trust_loss_multiplier` and `bond_bonus_per_point` in `pets.json`.
Difficulty and risk are separate numbers, and each approach is allowed only
for the tiers it is good at, so the approaches differ by what they can do,
not only by a number.

## Intelligence tier rules

The creature's intelligence tier is read from the `intelligence_ladder` in
`game/world/creatures.json`. The taming tier rules in `pets.json` use the same
six tier ids and are checked against that ladder on load.

| Tier | Allowed approaches | Extra gate |
| --- | --- | --- |
| Normal creature | Slow approach, Bait and wait | None. Patience alone works. |
| Monster | Bait and wait, Slow approach | None. It needs bait and a steady approach. |
| Cryptid | Track and follow, Lure with a familiar creature or food | None. The wrong approach refuses. |
| Fabled creature | Track and follow, Lure with a familiar creature or food | None. The wrong approach refuses. |
| Ancient beast | Lure with a familiar creature or food | High awareness or high taming skill. |
| Created hybrid animal | Lure with a familiar creature or food | High awareness or high taming skill. |

A wrong approach refuses in plain words and changes nothing. The line names
the approach, the tier and the tier reason from `pets.json`, for example:
`Track and follow is wrong for a Normal creature. Normal creatures tame with
patience alone.` A high-tier creature with the strongest approach but low
awareness and low taming skill also refuses in plain words and says that high
awareness or taming skill is needed.

The existing `lure` approach id is kept as a legacy alias for normal creatures
only, and the existing `maker_method` id is kept for the created hybrid maker
path. New taming uses the four approach ids above.

## Trust, bond and skill

- Every successful taming step raises trust by the existing `tame.trust_gain`
  and waits the existing step time.
- A failed step lowers trust by the tier's `tame_trust_loss` multiplied by the
  approach's `risk_trust_loss_multiplier`, and the creature then waits for
  `failure_wait_seconds` (or the normal step time if that is longer). This
  stops a player from brute forcing a tame.
- A wrong approach or a failed high-skill gate refuses and changes nothing, so
  it costs no trust and no wait.
- Time together still raises loyalty and bond at the existing rates.
- Higher bond and higher taming skill raise the taming chance. Pick an owned
  familiar pet kept at home in the Tame tab, or send its id as `pet` or
  `familiar` with `pet_tame`. The familiar adds a bond chance bonus from its
  bond value, the approach's `bond_bonus_per_point`, and the tuning keys
  `bond_chance_divisor` and `max_bond_chance_bonus`. A missing or strayed
  familiar refuses in plain words.
- Taming skill uses the existing Notice skill bonus. Awareness uses the
  existing `guarding` skill level from the character's saved skills.

## Server ownership and checks

The server owns the tier gate, the approach check, the familiar bond bonus,
the trust loss, the wait and every roll. The client only sends the chosen
species, approach and optional familiar pet, and shows the server answer.

- `game/tests/pet_taming_check.gd` covers each approach against all six tiers,
  plain refusal reasons, the high-skill gate, a trust drop with a wait, a bond
  boost, a taming skill boost, unchanged time-together growth, the server view
  fields and a self-break that fails then passes when restored.
- `game/tests/pet_taming_values_check.gd` covers every new numeric value in
  the `taming_approaches` block at two in-memory probe levels and fails if a
  value changes no outcome. It also has its own self-break.
- Both checks run as blocking steps in `.github/workflows/godot.yml`.
