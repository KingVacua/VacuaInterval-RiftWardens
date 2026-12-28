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
  Pets tab shows each parent line, each trait line with its plain effect line,
  the new trait effect line and any current threat read.
- `game/tests/hybrid_check.gd` and `game/tests/hybrid_play_check.gd`: the
  blocking headless checks for pairing and for trait effects in play.
- `docs/manual.md` and `game/controls/manual_text.gd`: the player manual.
- `.github/workflows/godot.yml`: the blocking Hybrid check step.

The existing `game/world/creatures.json` and `game/world/pets.json` values are
not changed. Created hybrids use the existing `hybrid` intelligence rank from
`pets.json`.

## Pairing rule

- The player must be at the pet house and must own both pets. Both pets must
  be at home at the pet house.
- The server refuses with a plain line when: no two pets are named, the same
  pet is named twice, a pet is not owned, the player is too far from the pet
  house, a pet is not kept at home at the pet house, a pet is a hybrid itself,
  a pet was paired inside `pairing_cooldown_seconds`, the pair made a hybrid
  inside `pair_hybrid_cooldown_seconds`, the bloodline holds its
  `bloodline_limit` hybrids, or the wallet does not hold `cost`.
- Created hybrids cannot be paired. Hybrids are made by craft from two other
  pets.
- The wallet pays `cost` only when the pairing succeeds. A refused pairing
  changes nothing: no pet, no cost and no cooldown record.

## Inheritance rule

- Parents are ordered by pet id, so the same pair gives the same result.
- The name uses `name_pattern` with the two parent species names.
- The first `trait_count` traits from `traits` are inherited. For each trait
  with `higher_is_better: true`, the higher parent value wins. For each trait
  with `higher_is_better: false`, the lower parent value wins. Each inherited
  trait records the parent species and parent pet it came from.
- One new trait is added from `new_traits`, chosen by `weight` times
  `trait_weight`, with ties broken by trait id. Neither parent has this trait.
- Every line in the hybrid record's `lines` list names its parent, or names the
  new trait as coming from neither parent. Parents are listed with pet id,
  pet name, species id and species name.
- `bloodline_limit` is the number of created hybrids one bloodline can hold.
  A bloodline is one owner plus one parent-species pair. The count is read from
  the owner's living hybrid pets in saved pet state.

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

## View and saving

Hybrid pairing records live in the character's saved pet state under
`hybrids` (`paired_at` by pet id and `made_at` by pair key). Created hybrid pets
save in the pet list and load again on reconnect and restart. The view carries
static pairing numbers and hybrid parent, trait, new trait and trait effect
lines. Threat response fields are saved on the pet record and cleared when the
owner is online again. The view carries no raw clock field, so a refused line
leaves the view unchanged.

## Checks

Run:

```
godot --headless --path game --script res://tests/hybrid_check.gd
godot --headless --path game --script res://tests/hybrid_play_check.gd
```

The pairing check proves one valid pair makes exactly one hybrid with the
stated inheritance, every refusal reason fires, no hybrid is made when the
cost is not paid, the same pair inside either cooldown is refused, the maker
tames a created hybrid more easily than anyone else, and a deliberately wrong
expected value fails while the restored check passes. It prints
`HYBRID CHECK OK` with the case and refusal counts.

The play check proves each inherited trait changes real server behaviour
compared with a plain pet and its lower-trait parent in the same setup, each
new trait effect fires, the panel rows match the server values, and a
deliberately wrong expected value fails while the restored check passes. It
prints `HYBRID PLAY CHECK OK` with the case and effect counts.
