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

Remove the `PLACEHOLDER:` marker from each line as you replace it. Then set
`"text_status": "canon"` in the same file. The loader reports any line that
still holds a marker after that, so no placeholder can ship as a page.

Write no lines of your own. If Canon has no text for a beat, leave the
placeholder in and the chapter is still playable.
