# Weapon parts making, enhancing and hardening audit

Scope: `game/world/weapon_parts.json`, `game/server/world_weapon_parts.gd`,
the part weapon paths in `game/server/world_rules.gd`, the existing
`game/tests/weapon_parts_check.gd` and `game/tests/weapon_check.gd`, and the
manual sections in `docs/manual.md` and `game/controls/manual_text.gd`. All
placeholder numbers in `game/world/weapon_parts.json` are unchanged. No other
workflow, game content, `creatures.json` or `pets.json` file was changed.

`game/tests/weapon_check.gd` already runs the older hand-written weapon rules
and prints `WEAPON OK`. It was left untouched. The new blocking check is
`game/tests/weapon_hardening_check.gd`, run by a new `Weapon hardening check
(blocking)` step beside the existing `Weapon parts check (blocking)` step.

## Causes found and fixes

| ID | Risk | Evidence before the fix | Change |
| --- | --- | --- | --- |
| WH-1 | A slot could have 1 to 32 options instead of five, changing the build space and possibly dropping under 5,000 builds without a load error. | Probe `slot_four setup=true errors=0` while a head slot had 4 options. | `_load_slots` now requires `OPTIONS_PER_SLOT` (5) options per slot. The check also refuses 4- and 6-option probes and locks 7^5 = 78,125 builds. |
| WH-2 | Part ids could contain `|` or `=`, so two different part sets could build the same canonical string and get the same weapon id. | Probe with head `a|shaft=b`, shaft `c` and head `a`, shaft `b|shaft=c` gave `collision_same_parts=true same_id=true`, id `pwpn-e45e78f3e13dce48`. | `_id` now refuses pipe and equals signs in ids. The check proves the full 78,125 part space has 78,125 unique ids. |
| WH-3 | Enhance chance bounds could be inverted (`chance_min > chance_max`) and still load; the clamp could then receive bad bounds. | Probe `chance_inverted setup=true errors=0` with `chance_min=99`, `chance_max=1`. | `_load_enhance` rejects `chance_min > chance_max`; `_enhance_chance` clamps both bounds to 0..100 and to the lower bound. The check tests quality 0..100, levels 1..20, low/high clamp probes, and refused bad bounds. |
| WH-4 | Hardening accepted `max_steps` up to 12 despite the four-step rule. | Probe `steps_five setup=true errors=0` with `max_steps=5`. | `_load_hardening` now limits `max_steps` to 1..`MAX_HARDEN_STEPS` (4). The check refuses 0 and 5, runs four steps, then proves a fifth step is refused with no state change. |
| WH-5 | The random source was not explicitly seeded at setup; `seeded` stayed false until a test called `set_seed`, so an enhancement roll depended on an unseeded RNG. | Probe `baseline setup=true seeded=false errors=[]`. | `setup` now calls `rng.randomize()` and marks `seeded` true after a clean load; `enhance_weapon` also seeds before a roll if needed. The check proves fresh setup is seeded, the same seed replays one die, and 30 seeds gave 27 different dice. |
| WH-6 | No rule locked the 78/77 chip and bend threshold, or that a too-hard/too-soft result keeps the weapon usable. | Existing checks only looked at full four-step outcomes, not the boundary at 78. | Added threshold rule: 77 holds with zero chip risk, 78 chips for hardness or bends for flexibility; hard steps raise hardness and lower flexibility while soft steps do the reverse. |
| WH-7 | The old 5,000 build test walked the first 5,000 cartesian builds, so it could pass without exercising every slot option; unique ids were only tested for that slice. | `weapon_parts_check.gd` used sequential cartesian order over 5,000 of 78,125 builds. | The new check keeps a 5,000-build test but samples deterministically with stride 7919 and offset 137, proves all five options are used in every slot, and adds an all-78,125 id uniqueness rule. The old `weapon_parts_check.gd` is unchanged and still runs. |

## Verified without a code change

- **Part option ranges.** `_number` and `_int_in_range` already refused zero or
  negative mass, hardness outside 0..100, flexibility outside 0..100, negative
  length, balance outside 0..1 and bad quality. Pre-fix probes showed
  `mass_zero setup=false errors=1` and `balance_out setup=false errors=1`. The
  new check loops every option and adds refused probes for mass 0, hardness 101,
  fractional hardness, flexibility -1, length -0.5, balance 1.2 and quality -1.
- **Mass, hardness, flexibility and length boundary values.** All parts at the
  smallest valid values (mass 0.001, hardness 0, flexibility 0, length 0,
  balance 0, quality 0) and largest valid values (mass 100, hardness 100,
  flexibility 100, length 500, balance 1, quality 100) load and derive finite,
  whole, bounded stats. Zero mass is protected by `mass_safe` and quality
  scaling is clamped to 0.25..2.0.
- **Balance point and part length.** The data field is a 0-to-1 fraction of the
  part length; every non-treatment part has positive length, and treatment is a
  zero-length coat with neutral 0.5. The balance point cannot sit outside the
  part length.
- **Rounding and float equality.** Stats are whole numbers and are identical
  over repeated `derive_stats`, a second fresh module instance, reversed trait
  order and JSON save/load round trips for 80 strided builds.
- **Dictionary order.** `canonical_parts`, `_clean_parts` and `_part_rows` walk
  `SLOT_ORDER`; a reversed-order parts dictionary gives the same canonical
  string, id and stats. Trait stat bonuses are whole-number sums, so trait
  order does not change stats.
- **Enhancement failure.** The existing failure path still costs part quality,
  adds one failure history row, keeps the base weapon id and usable stats, and
  allows a retry; a success adds exactly one trait and one history row.
- **Placeholder text and forbidden content.** Every part name, material,
  finish, trait name and description, heat, quench, line and message starts
  with `PLACEHOLDER:`. The note keeps the magic statement and says guns and cars
  are absent; no id names a gun or car; gun and car part ids are refused.
- **Server path.** `WorldRules` make, enhance, harden and view actions still
  pass through the module, show 78,125 builds, keep one weapon id and keep
  every required stat.

## Proof lines

New blocking check, local run with Godot 4.4:

```
WEAPON RULE OK [data_slots] seven ordered slots load: head, shaft, guard, grip, pommel, binding, treatment
WEAPON RULE OK [slot_option_count] every slot has 5 options, 7 slots make 78125 builds, and 4 or 6 options are refused
WEAPON RULE OK [part_fields] every part has all ten fields, placeholder text, clean ids, and missing or separator fields are refused
WEAPON RULE OK [part_ranges] every part number is finite and in range, and zero mass, bad hardness, flexibility, length, balance and quality are refused
WEAPON RULE OK [balance_point_fraction] balance point is a 0-to-1 fraction inside the part length; only treatment is zero length with neutral 0.5
WEAPON RULE OK [derivation_boundaries] all parts at min and max valid mass, hardness, flexibility, length, balance and quality still derive finite whole bounded stats
WEAPON RULE OK [id_stable_order_and_json] same parts give one pwpn- id and one stat line in any dictionary order and across save and load
WEAPON RULE OK [id_swap_changes] each of the 7 slot swaps changes the id and the play stats (7/7)
WEAPON RULE OK [id_unique_5000] 5000 deterministic strided builds use every option in every slot, give 5000 unique ids and 5000 stat lines
WEAPON RULE OK [id_all_space_unique] all 78125 part sets give 78125 unique pwpn- ids, so no two part sets share a weapon
WEAPON RULE OK [rounding_whole_stats] whole-number stats stay identical over repeated derivation, reversed traits, a second module and JSON round trips (80 builds)
WEAPON RULE OK [rng_seeded_replay] the random source is seeded at setup, the same seed replays one die, and 27 dice came from 30 seeds
WEAPON RULE OK [enhance_chance_bounds] enhance chance stays inside 0 to 100 and the data min/max for quality 0 to 100 and levels 1 to 20; bad or inverted bounds are refused
WEAPON RULE OK [enhance_history_failure] a failed enhance costs part quality, adds one failure row, keeps the base weapon usable and can be retried; success adds exactly one trait
WEAPON RULE OK [harden_config_limit] max_steps is 4, 0 and 5 are refused at load, four steps work, and a fifth step is refused with no state change
WEAPON RULE OK [harden_thresholds] chip_at and bend_at are 78; 77 holds with zero risk, and 78 chips for hardness or bends for flexibility
WEAPON RULE OK [harden_tradeoff] four hard steps raise hardness and lower flexibility to chips; four soft steps do the reverse to bends; both keep the id and stay usable
WEAPON RULE OK [placeholder_text] all names, materials, finishes, notes and lines stay PLACEHOLDER text; the note keeps magic and no guns or cars
WEAPON RULE OK [no_guns_cars] no part, trait, heat or quench names a gun or car, and gun or car part ids are refused
WEAPON RULE OK [server_weapon_path] server make, enhance, harden and view paths use the same 78125-build rules and keep one stable weapon id
WEAPON CHECK OK (20 rules, 5000 weapons)
```

Break test on a temporary copy of the real game folder: one head option was
removed, so the head slot had four options. Restore put the real bytes back and
the check passed again. The source `game/world/weapon_parts.json` stayed
byte-identical.

```
WEAPON BREAK OK [bad_slot_count] godot_exit=1 line=WEAPON RULE FAIL [data_load] weapon parts data did not load: weapon parts slot needs exactly 5 options: head
WEAPON RESTORE OK [bad_slot_count] line=WEAPON CHECK OK (20 rules, 5000 weapons)
```

Break runner tests: `python3 -m pytest tests/test_weapon_breaks.py -q` printed
`3 passed`.

Existing checks after the fixes:

```
WEAPON PARTS OK
WEAPON OK
WORLD OK
MANUAL OK
```

## Design choices for Jermont

- The head, shaft, guard, grip, pommel, binding and treatment slots each keep
  exactly five options and 78,125 builds. Changing an option count needs the
  check and loader count updated together.
- Hardening keeps the four-step limit and the 78 hardness/flexibility threshold.
  The two thresholds stay in `game/world/weapon_parts.json` as placeholder
  values; the check locks the current 4 and 78 values so a drift is caught.
- Part ids may not contain `|` or `=`. All current ids are unchanged.
- All placeholder names, materials, finishes, messages and numbers remain for
  Jermont to tune. No placeholder value was renumbered or replaced.
