# Created hybrid animals

This file names the files and rules for pet pairing at the pet house and for
created hybrid animals in Unacceptable Online.

## Files

- `game/world/hybrids.json`: every hybrid name, line, trait, new trait,
  parent species trait value, cooldown, cost, trait weight, trait count,
  bloodline limit, maker taming bonus and trait play effect. Every number in
  the `tuning` and `play` blocks is an untuned placeholder number for Jermont
  to tune later. The comment line at the top and the `play.note` line say so.
- `game/server/world_hybrids.gd`: the server-owned pairing rule, the inherited
  result, the created hybrid record, the view fields, the maker taming rule
  and every server-owned trait effect used in play.
- `game/server/world_rules.gd`: one server entrance (`pet_pair`) and the pets
  view with pairing and hybrid data added.
- `game/server/world_pets.gd`: registers the created hybrid species outside the
  wild species list, keeps created hybrids in saved pet state, applies the
  maker taming bonus and step reduction when taming a created hybrid, and
  applies hybrid trait effects to time together, feeding, a blow, calling back
  and catching a stray.
- `game/rpg/pet_panel.gd`: the Pair Pets tab. It picks two owned pets and sends
  `pet_pair` with `pet_a` and `pet_b`; it only shows the server answer. The My
  Pets tab shows one lineage row with the pet depth, its two parent names and
  the bloodline limit, then each parent line, each trait line with its plain
  effect line, the new trait effect line and any current threat read. No new
  tab is added.
- `game/tests/hybrid_check.gd`, `game/tests/hybrid_play_check.gd` and
  `game/tests/hybrid_play_values_check.gd`: the blocking headless checks for
  pairing, trait effects in play and every value in the play block.
- `docs/manual.md` and `game/controls/manual_text.gd`: the player manual.
- `.github/workflows/godot.yml`: the blocking Hybrid check, Hybrid play check
  and Hybrid play values check steps.

The existing `game/world/creatures.json` and `game/world/pets.json` values are
not changed. Created hybrids use the existing `hybrid` intelligence rank from
`pets.json`.

## Pairing rule

- The player must be at the pet house and must own both pets. Both pets must
  be at home at the pet house. A base pet or a created hybrid can be a parent;
  two created hybrids can also be paired.
- The server refuses with a plain line when: no two pets are named, the same
  pet is named twice, a parent or child is missing or unknown, a pet is not
  owned, the requester's pet owner does not match, the player is too far from
  the pet house, a pet is not kept at home at the pet house (wandering, strayed
  or captured), a parent and its own child are too closely related, a pet is
  already in another pairing, the depth would pass `bloodline_limit`, a pet was
  paired inside `pairing_cooldown_seconds`, the pair made a hybrid inside
  `pair_hybrid_cooldown_seconds`, or the wallet does not hold `cost`.
- Client payload fields for traits, new trait or depth are ignored. The server
  decides the child, traits, rolled new trait and depth.
- A valid pair marks both parents with `paired_with` and records each parent's
  pet id, name, species and depth in the child. The bloodline depth of a base
  pet is 0; a child is one deeper than its deepest parent.
- The wallet pays `cost` only when the pairing succeeds. A refused pairing
  changes nothing: no pet, no cost, no cooldown record and no `paired_with`
  mark.

## Inheritance rule

- Parents are ordered by pet id, so the same pair gives the same result.
- The name uses `name_pattern` with the two parent species names.
- Base pets read trait values from `species_traits`. Created hybrid parents
  read the trait values saved on their own record, so inheritance carries
  across two generations.
- The first `trait_count` traits from `traits` are inherited. For each trait
  with `higher_is_better: true`, the higher parent value wins. For each trait
  with `higher_is_better: false`, the lower parent value wins. Each inherited
  trait records the parent species and parent pet it came from.
- One new trait is added from `new_traits`, chosen by `weight` times
  `trait_weight`, with ties broken by trait id. The roll skips a new trait
  already carried by either parent, so neither parent has the child's new
  trait.
- Every line in the hybrid record's `lines` list names its parent, or names the
  new trait as coming from neither parent. Parents are listed with pet id,
  pet name, species id and species name.

## Bloodline

- Every created hybrid stores its `depth`. A base pet has depth 0. A child has
  depth `max(parent_a_depth, parent_b_depth) + 1`. The record's `parents` list
  also stores each parent's depth at the time of pairing.
- `bloodline_limit` from `game/world/hybrids.json` is the depth cap. A pairing
  whose child depth would be greater than `bloodline_limit` is refused with
  the plain `bloodline_depth_line`, which names both the depth and the limit.
  With the placeholder limit of 2, two one-step hybrids pair into a depth 2
  created hybrid, and any further step is refused.
- The bloodline does not stop a created hybrid from being a parent under the
  other pairing rules: both parents must be owned by the requester, kept at
  home at the pet house, not already in another pairing, not parent and own
  child, and inside the cooldown and cost rules.
- Refusals cover parent and own child, same pet twice, a pet already in
  another pairing, a wandering, strayed or captured pet, a pet owned by
  someone else, depth over the limit, and a missing or unknown parent.
- A pairing is server-owned. Client supplied `traits`, `new_trait` or `depth`
  fields are ignored; the server builds the child, the traits, the rolled new
  trait and the depth.
- The pet panel shows one lineage row in the existing My Pets tab: the pet
  depth, its two parent names and the bloodline limit. No new tab is added.
- The new `bloodline_depth_line`, `related_line`, `already_paired_line` and
  `lineage_line` entries in `game/world/hybrids.json` are PLACEHOLDER text.
  Existing values, including `bloodline_limit`, are not changed in this work.

## Taming rule

A created hybrid is in the created hybrid animal intelligence rank and uses the
maker's method. It trusts its maker first: when the actor's role matches the
hybrid's maker role, the server adds `maker_tame_chance_bonus` to the tame
chance and lowers the steps needed by `maker_tame_step_reduction`, never below
one step. Anyone else uses the normal created hybrid rank path.

## Trait effects in play

Every trait effect is server-owned. It reads the trait value already stored on
the hybrid by the pairing rule, and it uses the numbers in the `play` block of
`game/world/hybrids.json`. Every number in that block is an untuned placeholder
for Jermont to tune later. Plain pets do not use these effects.

- **Speed** changes time-together timing. The server lowers the seconds per
time-together step by `speed * speed_step_seconds_saved_per_point`, down to
`speed_step_seconds_floor`. With the placeholder numbers, speed 9 counts a step
every 21 seconds instead of 30.
- **Strength** makes a stray hybrid fight back. Another player's chance to
catch it is lowered by `strength * strength_catch_chance_per_point`, down to
`strength_catch_chance_floor`, after the base catch chance is clamped.
- **Upkeep** lowers the loyalty cost of calling the pet back by
`upkeep * upkeep_call_cost_saved_per_point`, never below zero.
- **Appetite** gives more from each feed when it is lower. The missing points
below `appetite_baseline` add `appetite_feed_loyalty_bonus_per_point` loyalty
and one bond for every `appetite_feed_bond_bonus_every_points` points, after the
hybrid rank feed gain is applied.
- **Hardiness** lowers the loyalty and bond lost from a blow by
`hardiness * hardiness_hit_reduction_percent_per_point` percent, capped at
`hardiness_hit_reduction_max_percent`.
- **Focus** is awareness in play. The server calls the shared awareness rule in
`game/fight/awareness.gd` with the hybrid's focus as its awareness. It decides
when the pet notices a threat while its owner is away and whether it ignores,
flees or fights. A threat is noticed at `focus_notice_chance_at` or higher. The
band is low, middle or high at `focus_awareness_middle_at` and
`focus_awareness_high_at`. The low, middle and high actions are `ignore`, `flee`
and `fight`. Notice time is `focus_notice_seconds_base - focus *
focus_notice_seconds_saved_per_point` seconds, never below
`focus_notice_seconds_floor`.
A fleeing hybrid leaves for wandering early. A fighting hybrid stays home
while its owner is away.
- **Maker's ear** (new trait) makes the maker's call back cost 0 loyalty
instead of the base call cost. Any other role pays the normal upkeep cost.
- **Stitched coat** (new trait) adds `stitched_coat_feed_bond_bonus` extra bond
to each feed.
- **Night eyes** (new trait) adds `night_eyes_focus_bonus` to focus for threats
in dusk or dark, so the pet notices earlier and reads the threat better.

The placeholder `trait_count` is 4, so a hybrid made now inherits speed,
strength, upkeep and appetite. Hardiness and focus are also wired into play
and join the inherited list when `trait_count` is raised to 5 or 6. The pet
panel shows every inherited trait and the new trait with the exact effect line
and server numbers, so the player sees the same math the server uses.

## Play value coverage

Every numeric and enum value in the `play` block has a row in
`game/tests/hybrid_play_values_check.gd`. The check reads the keys from the
file, sets one value at a time in an in-memory test copy at its floor and its
ceiling, and runs the real server action twice. A value that does not move the
outcome in the expected direction fails and prints the value name.

| Play value | Floor -> ceiling used by the check | What it changes |
| --- | --- | --- |
| `speed_step_seconds_saved_per_point` | 0 -> 3 | Seconds saved per step for each speed point; more saves more time. |
| `speed_step_seconds_floor` | 5 -> 25 | Lowest seconds per step; a higher floor slows steps. |
| `strength_catch_chance_per_point` | 0 -> 5 | Catch chance removed per strength point; more lowers the chance. |
| `strength_catch_chance_floor` | 0 -> 25 | Lowest catch chance; a higher floor raises a very low chance. |
| `upkeep_call_cost_saved_per_point` | 0 -> 3 | Call-back loyalty saved per upkeep point; more lowers the cost. |
| `appetite_baseline` | 0 -> 10 | Appetite value where feed bonuses start; a higher baseline gives more feed gain. |
| `appetite_feed_loyalty_bonus_per_point` | 0 -> 2 | Feed loyalty added per point below the baseline. |
| `appetite_feed_bond_bonus_every_points` | 1 -> 6 | Points below the baseline for one bonus bond; a higher step gives fewer bonus bond. |
| `hardiness_hit_reduction_percent_per_point` | 0 -> 10 | Hit loss reduction per hardiness point; more lowers the loss. |
| `hardiness_hit_reduction_max_percent` | 0 -> 50 | Cap on hit loss reduction; a higher cap lowers the loss when the cap binds. |
| `focus_notice_chance_at` | 0 -> 100 | Awareness chance needed to answer a threat; a higher gate changes the high action from fight to ignore. |
| `focus_awareness_middle_at` | 20 -> 42 | Chance for the middle band; a higher gate lowers a middle threat to low. |
| `focus_awareness_high_at` | 40 -> 60 | Chance for the high band; a higher gate lowers a high threat to middle. |
| `focus_notice_seconds_base` | 0 -> 100 | Base notice seconds; more makes notice later. |
| `focus_notice_seconds_saved_per_point` | 0 -> 5 | Notice seconds saved per focus point; more makes notice earlier. |
| `focus_notice_seconds_floor` | 0 -> 50 | Lowest notice seconds; a higher floor makes notice later. |
| `focus_low_action` | `ignore` -> `flee` | Action in the low band; flee leaves home, ignore stays. |
| `focus_middle_action` | `ignore` -> `flee` | Action in the middle band; flee leaves home, ignore stays. |
| `focus_high_action` | `flee` -> `fight` | Action in the high band; fight holds home, flee leaves. |
| `stitched_coat_feed_bond_bonus` | 0 -> 3 | Extra bond from each feed for a stitched coat hybrid. |
| `night_eyes_focus_bonus` | 0 -> 5 | Extra focus in dusk or dark for a night eyes hybrid; more makes notice earlier. |

The check prints one coverage line per value, for example:

```
HYBRID PLAY VALUES COVER speed_step_seconds_saved_per_point 0.0 -> 3.0 : loyalty_gain=0 bond_gain=0 -> loyalty_gain=2 bond_gain=2 : PASS
```

How to read a failure:

- `COVER <value> ... : FAIL` or `CASE play value <value> changes play: FAIL`
  names the value and shows the floor outcome, ceiling outcome and expected
direction. Tune or wire that value on the server play path; the repo data is
never changed by the check.
- `CASE self-break ... : FAIL` means the check could not catch a forced no-op.
- `CASE hybrid playthrough ... : FAIL` means an inherited focus trait or the
  maker's ear new trait no longer swings the end-to-end pet outcome, or the
  control run with the trait removed did not restore it.

The self-break case forces `stitched_coat_feed_bond_bonus` to its no-op floor in
the test copy and proves the value check fails and names the value. It then
restores the value and proves the check passes again. No number in
`game/world/hybrids.json` is changed.

## View and saving

Hybrid pairing records live in the character's saved pet state under
`hybrids` (`paired_at` by pet id and `made_at` by pair key). Parents that took
part in a pairing keep a `paired_with` pet id on their pet record. Created
hybrid pets save their depth, parents with parent depths, traits, new trait and
maker in the pet list and load again on reconnect and restart. The view
carries static pairing numbers, the `hybrids_can_be_paired` flag, and hybrid
parent, lineage, trait, new trait and trait effect lines. Threat response
fields are saved on the pet record and cleared when the owner is online again.
The view carries no raw clock field, so a refused line leaves the view
unchanged.

## Checks

Run:

```
godot --headless --path game --script res://tests/hybrid_check.gd
godot --headless --path game --script res://tests/hybrid_play_check.gd
godot --headless --path game --script res://tests/hybrid_play_values_check.gd
```

The pairing check proves one valid pair makes exactly one hybrid with the
stated inheritance, every refusal reason fires, no hybrid is made when the
cost is not paid, the same pair inside either cooldown is refused, the maker
tames a created hybrid more easily than anyone else, and a deliberately wrong
expected value fails while the restored check passes. Its `hybrid_bloodline`
case set proves created hybrids can be parents, depth grows from parent depth,
two generation inheritance follows the stated rule, client traits and depth
are ignored, every bloodline refusal fires, the panel shows one lineage row,
and a self-break that removes the depth cap fails then restores. It prints
`HYBRID BLOODLINE OK` and `HYBRID CHECK OK` with case and refusal counts. The
Hybrid check workflow step requires both lines and fails on any
`hybrid_bloodline` case failure.

The play check proves each inherited trait changes real server behaviour
compared with a plain pet and its lower-trait parent in the same setup, each
new trait effect fires, the panel rows match the server values, and a
deliberately wrong expected value fails while the restored check passes. It
prints `HYBRID PLAY CHECK OK` with the case and effect counts.

The play values check proves every numeric and enum value in the `play` block
is read by server code on a real play path, moves the outcome between its floor
and ceiling, names any value that changes nothing, catches a forced no-op
self-break, and proves a paired hybrid's inherited focus and maker's ear new
trait swing an end-to-end pet outcome and restore when the trait is removed. It
prints `HYBRID PLAY VALUES OK` with the value and case counts.
