# Chapters

One chapter is one file in this folder: `chapter_01.json`. The game reads the
file and plays it. A file holds the shape of a chapter and placeholder text
only. It never holds story text.

## Shape

```json
{
  "id": "chapter-01",
  "title": "PLACEHOLDER: ...",
  "issue": 1,
  "text_status": "placeholder",
  "start": "beat-01",
  "beats": [
    { "id": "beat-01", "kind": "text", "text": "PLACEHOLDER: ...", "next": "beat-02" }
  ]
}
```

- `id` - the chapter name. `game/progression.json` uses the same id, so the
  plan can gate it.
- `title` - shown at the top of the chapter and in the chapter list.
- `issue` - the graphic-novel issue the chapter belongs to.
- `text_status` - `placeholder` while the text is a placeholder, `canon` once
  the real text is in.
- `start` - the beat that opens the chapter. Optional: when it is missing, the
  first beat in the list is used.
- `beats` - the beats, in order.

Each beat has:

- `id` - unique in the chapter. Other beats point at it.
- `kind` - `text`, `choice`, `combat` or `rest`.
- `text` - the words on screen.
- `next` - the beat after this one. `""` ends the chapter.
- `choices` - `choice` beats only. A list of `{ "text", "next" }`.

A `choice` beat takes its way on from each choice, so its own `next` stays `""`.

## The role-playing fields

A beat carries these fields only when it needs them. All numbers are small.

| Field | On a beat | Shape |
| --- | --- | --- |
| `check` | any beat but `choice` | `{ "stat", "target", "pass", "fail" }` |
| `health_cost` | a beat with a `check` | `{ "pass": 1, "fail": 3 }` |
| `rest` | a `rest` beat | `{ "health": 3 }` |
| `item` | any beat or choice | `{ "give": "item-id" }` or `{ "take": "item-id" }` |
| `experience` | the beat that ends the chapter | `3` |
| `tags` | any beat or choice | `["strike"]` |
| `condition_offer` | any beat | `true`, `false` or a condition name |
| `discovery` | any beat | `{ "id", "grants", "hint" }` |
| `costly` | a choice | `true` or `false` |

- `check.stat` is `might`, `wits` or `nerve`, the same three stats a role has.
- `check.target` is the number the roll must reach: `stat + one six-sided die + an
  item bonus`. Both `pass` and `fail` name a beat, and either may be `""` to end
  the chapter. A check never blocks: both results always continue somewhere.
- A beat with a `check` keeps its own `next` empty. The check names both ways on.
- `health_cost.pass` is smaller than `health_cost.fail`. A fail costs more
  health than a pass.
- `rest.health` is given back once per chapter. A second rest changes nothing.
- `item.give` puts an item in the party bag. `item.take` removes it. A take of an
  item the party does not hold says so and continues.
- `experience` is awarded once, when the beat is reached. Three points raise one
  stat by one, and the player picks the stat.
- `tags` add weight to the hidden table of the role whose turn it is. A tag is
  `sneak`, `talk`, `strike`, `tend`, `study`, `carry`, `wait` or `take`. At 3
  points the log shows a hint, at 6 an offer opens, at 10 the offer is a talent.
- `costly` adds 2 points for a choice, and a free choice adds 1.
- `condition_offer` checks the conditions at that beat: `low_health`,
  `no_items`, `three_items`, `alone`, `first_to_act`, `last_to_act`,
  `after_rest`, `without_rest`. Two points on one condition open an offer, at
  most once per chapter.
- `discovery` grants a characteristic, a bond or a ritual to the first player who
  reaches the beat, and leaves the party pool. `grants` names an id in
  `traits.json` or `rituals.json`. `requires` is optional and names a trait the
  character must hold.

The method itself is in `game/rpg/method.gd`, with the data in `traits.json`
and `rituals.json`. The offer is `game/rpg/offer.tscn`, private to one player's
screen. The reflection is `game/rpg/reflection.tscn`. The rules are in
`trait-method.md` at the top of the repository.

The characters, the items and the rules are in `game/rpg/`:
`characters.json`, `items.json`, `rules.gd` and `sheet.gd`. A role starts at
`2, 3, 3` in some order, so no role is best at everything. There are only three
orders of `2, 3, 3`, so two of the four roles share one order.

The loader checks the new fields too. A check that names an unknown stat or an
unknown beat is reported with the beat and the field, and the game shows the
message instead of crashing.

## The rule

**Story text comes from `KingVacua/VacuaInterval-Canon`, never from this repo.**

A placeholder is not canon. Every string a player reads starts with
`PLACEHOLDER:` until the real text arrives. The loader refuses text that breaks
that rule in either direction:

- with `text_status: "placeholder"`, any text without the marker is an error;
- with `text_status: "canon"`, any text with the marker is an error.

So a later reader can always tell a placeholder from a page.

`chapter_loader.gd` checks a file and lists what is wrong. It never crashes the
game. `chapter_list.gd` lists the files, gates them on the plan and shows the
saved experience total. `chapter_runner.gd` plays one chapter, with the
character sheet from `game/rpg/sheet.tscn` beside the text. `PLAYTEST.md` says
how to start one and what to try.

Check the data and the rules:

```sh
python -m pytest tests -q
godot --headless --path game --script res://tests/chapter_check.gd
godot --headless --path game --script res://tests/rpg_check.gd
godot --headless --path game --script res://tests/method_check.gd
```
