# Magic knowledge

Magic is the hardest knowledge in the game. No starting character knows any
magic. A spell is learned in four parts, and all four parts must be at their
own level before the spell can be learned or cast. The server owns every part
value, every gain, every gate, every cooldown and every cast roll.

## The four parts

| Part | What it is | How it is earned |
| --- | --- | --- |
| Theory | What the spell does and why it works. | Study at an open way, a teacher, a book at an old text, practice without casting, seeing a real cast, or a failed cast. |
| Form | The gesture and stance of the spell. | Study at an open way, a teacher, a book at an old text, practice without casting, seeing a real cast, or a failed cast. |
| Word | The word or sound the spell needs. | Study at an open way, a teacher, a book at an old text, practice without casting, seeing a real cast, or a failed cast. |
| Feel | What the spell should do to the air and to the caster's own body. | A teacher, or seeing the spell cast correctly by someone else. Nothing else gives feel. |

Every spell sets its own required knowledge value for each part in
`part_requirements` in `game/world/magic.json`. The knowledge value is a number
from 0 to `max_part_value`. Each part has a name, its own ways to be earned,
and its own plain lines in the `part_knowledge` block.

## Slow gain

Each way gives only a small gain. A study lesson at an open way gives
`study_gain`, a teacher gives `teacher_gain`, a book at an old text gives
`book_gain`, practice of a part without casting gives `practice_gain`, seeing a
real cast gives `witness_gain`, and a failed cast gives `failed_cast_gain`.
Every part action also costs time and shares `part_cooldown_seconds`. A full
part takes many actions, so magic is much slower than a physical skill.

The server checks the open way, its kind, the fitting hour, the part's allowed
ways, the cooldown and the cap. The panel sends only the chosen spell, part,
way and source. It never sends a gain or a roll.

## Why feel is rare

The feel part comes only from a teacher at a teacher way or from a real cast of
that spell seen by a nearby player within `witness_range_tiles`. Study, a book
and practice alone do not list feel as a way, so the server refuses them with
a plain line. A failed cast never raises feel. A player cannot grind feel
alone.

## What a refusal means

When a spell is learned or cast with a missing part, the server changes no
state, takes no price and returns a plain line. The line names the missing
part and says where to earn it. Example: `Open Lock` with theory, form and word
but no feel returns a line that names Feel and says to ask a teacher or see a
real cast. With three parts you cast nothing.

A failed cast happens on the server cast roll. It gives a little
`failed_cast_gain` knowledge of one non-feel part, but it costs the spell
price, `failed_cast_health_loss` health and `failed_cast_wait_seconds` wait.
There is a limit of `failed_cast_daily_limit` failed casts per day. At the
limit the server refuses further casts with a plain line until the next day.
That cost and limit stop failing on purpose from being a fast path.

## Network contract

The magic view carries a server-owned `self` object for the viewing player. The
read-only route `magic_self` (alias `magic_self_view`) takes an empty payload
and returns the caller's own four part knowledge values for every spell, the
failed casts used today and the wait time left before the next cast. Each part
row gives `value` and `next_threshold`; `next_threshold` is that spell's
`part_requirements` value from `game/world/magic.json`. Any payload that asks
for another character is refused with the plain line
`You can only read your own magic knowledge.` and returns no other character's
values. A stored daily count above the limit is shown capped at the limit, and
the stored state is not changed by the read.

The magic panel Study tab builds its `Your magic knowledge` block only from the
server `self` object: the four parts for the chosen spell with value and next
threshold, then the daily casts used of the limit and the wait time left in
seconds. When the server sends no `self` object, the panel hides the block and
shows no guessed or predicted number.

The contract note in `docs/network-contract.json` (the `magic` section, protocol
26 fields) lists every self view field with its type and limit.

## Data, checks and tuning

All new numbers live in the `part_knowledge` block and in each spell's
`part_requirements` object in `game/world/magic.json`. Every number and line
is a PLACEHOLDER pick for Jermont to tune. No existing magic tuning value was
changed.

- `game/tests/magic_knowledge_check.gd` covers the four parts, cast and learn
  gates, every earning way, slow gain, the failed-cast cost and limit, the rare
  feel rule, and a self-break that fails then restores.
- `game/tests/magic_knowledge_values_check.gd` sets every new numeric value to
  two probe levels and proves that a real server outcome moves.
- `game/tests/magic_self_check.gd` covers the read-only self route, the refusal
  of a request for another character, a refused cast that keeps the shown
  values, the next thresholds against `magic.json`, and the panel hide rule.
- `game/tests/magic_self_hardened_check.gd` attacks the route through the real
  request path with forged payloads, missing, expired and ghost sessions, a
  one-tick burst, a huge payload, daily limit edges and midnight rollover, wait
  edges, every threshold edge, and a raw stored-state check before and after
  refused calls.
- These checks run as blocking steps in `.github/workflows/godot.yml`.
- The magic panel Study tab shows the four parts, the missing part and its way
  to earn it, plus controls to study or learn a part at the current way and to
  practise a part without casting.
