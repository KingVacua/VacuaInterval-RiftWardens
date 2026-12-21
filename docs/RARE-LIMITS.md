# Rare item limits

In Unacceptable Online, rare and mystic items have caps. The caps live in
`game/rpg/rare_limits.json`.

All numbers in `game/rpg/rare_limits.json` are placeholders for Jermont to set.

## What the file holds

Each rare or mystic item has one row:

- `id`: the item id from `game/rpg/items.json`.
- `rank`: `rare` or `mystic`.
- `carry_max`: the most copies one character may hold in their own inventory.
- `world_max`: the most copies that may exist in the world.
- `effect_max`: the highest number any one fight effect for that item may have.
- `notes`: a plain line that starts with `PLACEHOLDER:`.

## Rules

- A character may carry no more copies of a capped item than its `carry_max`.
- A buy, take, withdraw, trade or reward that would add a capped item past its
  carry cap is refused. The line names the item and its cap. Nothing moves and
  the item is never silently dropped.
- Banked items are not held, so they do not count toward `carry_max`.
- The highest single number in the item's fight effect (`bonus`, `damage`,
  `health`, `poise` or `defence`) must not be higher than `effect_max`.
- The server refuses to start the world with one plain line when the file is
  missing, an item id is unknown, a rank is not `rare` or `mystic`, a cap is
  missing or not a positive whole number, or a fight effect is over its cap.
- The number in the file is the only place to change a cap. Change the numbers
  or notes in `game/rpg/rare_limits.json` with no code edits.
