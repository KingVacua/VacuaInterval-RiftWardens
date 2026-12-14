# Playtest chapter 1

## Start it

The chapter ships locked: `game/progression.json` says issue 1 is not released.
That is the real gate, and it is right. To play the chapter before the issue
comes out, use a copy of the plan that has issue 1 released:

```sh
godot --path game res://chapters/chapter_list.tscn -- --plan=res://tests/fixtures/plan_issue_1_open.json
```

The copy is `game/tests/fixtures/plan_issue_1_open.json`. The real plan is not
changed. With no copy, the list shows the chapter locked with the issue name
and no way in:

```sh
godot --path game res://chapters/chapter_list.tscn
```

Two players, two windows on one machine:

```sh
godot --path game res://chapters/chapter_list.tscn -- --plan=res://tests/fixtures/plan_issue_1_open.json --host
godot --path game res://chapters/chapter_list.tscn -- --plan=res://tests/fixtures/plan_issue_1_open.json --join=127.0.0.1
```

The host picks the chapter. Both players then see the same beat.

## What to try in the role-playing layer

1. The character sheet sits on the right: role, stats, health, items and
   experience. Pick the first way at the choice. The party gains an item, and the
   sheet shows it.
2. On the fight page, press the item button first, then roll. The line shows the
   die, the stat, the item bonus and the target, then the pass or the fail.
3. A pass goes to the last page. A fail goes to the rest page and then the last
   page. Neither result blocks the chapter.
4. The rest gives health back once. If you rest again, it says it was already
   used and gives nothing.
5. Use a second item after the first. It says one item per chapter, and the log
   shows the first item.
6. Finish the chapter. The sheet shows 3 points, the chapter list shows the
   total, and the end offers one stat to raise. Raise one, then start the
   chapter again: the stat is one higher and the total is still there.
7. With two players: each player has a different role. Both see the same roll
   and the same result. On a check, the player whose turn it is rolls, and may
   use a role that has not rolled yet, and the log says which role and stat.

## What to look for

1. Every line on screen starts with `PLACEHOLDER:` and the top of the chapter
   says the text is a placeholder.
2. The chapter list keeps chapter 1 locked with no plan copy, and says which
   issue it waits for.
3. The chapter walks every kind of beat in turn: text, a choice, a fight or a
   rest, then the last page.
4. A choice changes the beat that follows. Pick each way once.
5. The chapter ends by itself after the last page, with no button left over.
6. With two players: one player picks, and the other player sees the same choice
   and then the same beat. Neither player can get ahead of the other.
7. Nothing in the game reads an address, a name or any personal data.

## What it looks like

Chapter list, with issue 1 closed. Chapter 1 is dimmed, says what it waits
for, and has no button:

![Chapter list with chapter 1 locked](../shots/chapter-list-locked.png)

Chapter list with the plan copy, where issue 1 is released. The chapter is a
button, and a green line says why:

![Chapter list with chapter 1 open](../shots/chapter-list-open.png)

A text beat. The title, the amber placeholder line, the text, and one button to
move on:

![A text beat](../shots/chapter-runner-text.png)

A choice beat. One button for each way on:

![A choice beat](../shots/chapter-runner-choice.png)

These four are 1280x720. Re-take them with `sh game/tools/take_shots.sh` after
a change to a chapter scene. It needs a virtual display and Godot 4.4; the
script says how.

## The one line to fill in

The chapter is real when the placeholder text is replaced with the text from
`KingVacua/VacuaInterval-Canon`. Copy the words from Canon into these fields in
`game/chapters/chapter_01.json`:

| Where | Field |
| --- | --- |
| the chapter title | `title` |
| the opening page | beat `beat-01`, `text` |
| the page before the choice | beat `beat-02`, `text` |
| the first choice | beat `beat-02`, `choices[0].text` |
| the second choice | beat `beat-02`, `choices[1].text` |
| the fight page | beat `beat-03`, `text` |
| the rest page | beat `beat-04`, `text` |
| the closing page | beat `beat-05`, `text` |

The role-playing text is a placeholder too. Copy the words from Canon into these
fields:

| Where | Field |
| --- | --- |
| role `vanguard`, name | `game/rpg/characters.json`, `roles[0].name` |
| role `vanguard`, description | `game/rpg/characters.json`, `roles[0].description` |
| role `weaver`, name | `game/rpg/characters.json`, `roles[1].name` |
| role `weaver`, description | `game/rpg/characters.json`, `roles[1].description` |
| role `sentinel`, name | `game/rpg/characters.json`, `roles[2].name` |
| role `sentinel`, description | `game/rpg/characters.json`, `roles[2].description` |
| role `cipher`, name | `game/rpg/characters.json`, `roles[3].name` |
| role `cipher`, description | `game/rpg/characters.json`, `roles[3].description` |
| item `item-might`, name | `game/rpg/items.json`, `items[0].name` |
| item `item-might`, description | `game/rpg/items.json`, `items[0].description` |
| item `item-wits`, name | `game/rpg/items.json`, `items[1].name` |
| item `item-wits`, description | `game/rpg/items.json`, `items[1].description` |
| item `item-rest`, name | `game/rpg/items.json`, `items[2].name` |
| item `item-rest`, description | `game/rpg/items.json`, `items[2].description` |

Remove the `PLACEHOLDER:` marker from each line as you replace it. Then set
`"text_status": "canon"` in the same file. The loader reports any line that
still holds a marker after that, so no placeholder can ship as a page.

Write no lines of your own. If Canon has no text for a beat, leave the
placeholder in and the chapter is still playable.
