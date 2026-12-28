# Created hybrid animals

This file names the files and rules for pet pairing at the pet house and for
created hybrid animals in Unacceptable Online.

## Files

- `game/world/hybrids.json`: every hybrid name, line, trait, new trait,
  parent species trait value, cooldown, cost, trait weight, trait count,
  bloodline limit and maker taming bonus. Every number is a placeholder number
  for Jermont to tune later. The comment line at the top says so.
- `game/server/world_hybrids.gd`: the server-owned pairing rule, the inherited
  result, the created hybrid record, the view fields and the maker taming rule.
- `game/server/world_rules.gd`: one server entrance (`pet_pair`) and the pets
  view with pairing and hybrid data added.
- `game/server/world_pets.gd`: registers the created hybrid species outside the
  wild species list, keeps created hybrids in saved pet state, and applies the
  maker taming bonus and step reduction when taming a created hybrid.
- `game/rpg/pet_panel.gd`: the Pair Pets tab. It picks two owned pets and sends
  `pet_pair` with `pet_a` and `pet_b`; it only shows the server answer.
- `game/tests/hybrid_check.gd`: the blocking headless check.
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

## View and saving

Hybrid pairing records live in the character's saved pet state under
`hybrids` (`paired_at` by pet id and `made_at` by pair key). Created hybrid pets
save in the pet list and load again on reconnect and restart. The view carries
static pairing numbers and hybrid parent, trait and new trait lines. It carries
no raw clock field, so a refused line leaves the view unchanged.

## Check

Run:

```
godot --headless --path game --script res://tests/hybrid_check.gd
```

The check proves one valid pair makes exactly one hybrid with the stated
inheritance, every refusal reason fires, no hybrid is made when the cost is not
paid, the same pair inside either cooldown is refused, the maker tames a
created hybrid more easily than anyone else, and a deliberately wrong expected
value fails while the restored check passes. It prints `HYBRID CHECK OK` with
the case and refusal counts.
