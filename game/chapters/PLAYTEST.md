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
8. Watch the log. At 3 points on one tag it shows one hint line. At 6 points an
   offer opens. At 10 points the offer is a talent.
9. The offer is a scene: one hint line, the cost, and two buttons, take it or
   let it pass. It covers the page until you answer.
10. Let it pass. The journal says so, and the offer comes back the next time
    you act on that tag. The weight stays.
11. At the end of the chapter, the reflection lists the acts that changed you,
    in order, and what each became.
12. With 3 points at the end, a release button drops a talent, a trait or a
    mark. The weight that made it drops by 3. Once per chapter.
13. With two players: an offer is private. Only the player whose character it is
    sees it. The other player sees the same beat and no offer.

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

## Two different characters from one chapter

The method makes the two ways through chapter 1 give two different characters.
The save keeps the character, so delete the save file between runs to start a
fresh one:

```sh
rm "$HOME/.local/share/godot/app_userdata/RiftWardens/rpg_save.json"
```

The folder keeps the old name `RiftWardens` so existing saves still load. If the
file is not there, the game has not saved yet.

1. Play the first way. Strike gains 1 on the opening page, 1 on the choice
   page, 2 for the costly choice, 1 on the fight page and 1 on the last page:
   6 points. At the last page an offer opens. Take it: the sheet shows
   `TRAITS: Quick to Anger`, and the reflection lists the act.
2. Delete the save. Play the second way. Strike gains 3 points, so the log
   shows a hint and no offer. The rest page gives a characteristic, `Kind`, and
   the last page gives a ritual, `Count the Stones`. The sheet shows
   `CHARACTERISTICS: Kind` and no trait.

So one chapter gives a trait on one way and a characteristic plus a ritual on
the other. No menu was used. The acts decided it.

## See a skill rise in one chapter

Skills rise by use, from the same tags the method counts. The sheet shows every
skill with its level and the uses to the next level.

1. Delete the save (see above), then play the first way.
2. Strike is used on the opening page, the choice page, the costly choice, the
   fight page and the last page: 6 uses. Fight hand to hand and shoot both
   reach 4 uses, so both rise to level 2. The log says
   `PLACEHOLDER: Fight Hand to Hand is now level 2.`
3. Open the sheet. `SKILLS` lists `PLACEHOLDER: Fight Hand to Hand: level 2, 4
   to go` and `PLACEHOLDER: Shoot: level 2, 4 to go`. Every other skill is
   level 1.
4. At the end, the reflection adds `SKILLS THAT ROSE:` with both names.
5. The fight page names its skill: `Skill: PLACEHOLDER: Fight Hand to Hand.
   This check needs level 1.` At level 1 the roll adds nothing. A check that
   needs a higher level shows a greyed button with the level it needs, and a
   `Try anyway (-2)` button, so no check is impossible.

## Play with a server

The server holds the chapter, the party and every roll. A client only draws what
the server sends and asks for what you want. With no server, the game plays
alone exactly as before.

Start the server in one terminal:

```sh
godot --headless --path game res://server/world.tscn --port=7777
```

It prints `WORLD READY 7777`. It starts the chapter when the first player joins.

One client, on the same machine:

```sh
godot --path game -- --connect=127.0.0.1:7777
```

Two clients, two windows on one machine:

```sh
godot --path game -- --connect=127.0.0.1:7777
godot --path game -- --connect=127.0.0.1:7777
```

Across two machines: start the server on one, then use its address from the
other. The port must be open on the server machine.

```sh
godot --path game -- --connect=192.168.1.20:7777
```

1. The client opens on a login page. Type an email and a password of at least
   eight characters, then press `Make an account`. The character list opens.
   Type a name and press `Make a character`, then press the name to play. The
   second player makes a second account, or logs in with the same one and makes
   another character.
2. The first character to join is `vanguard`, the second `weaver`. The sheet
   shows both roles.
3. On a page with a tag, press `I act this way` to gain the tag. The log shows
   the hint and any skill rise. Both players see the line in the same page.
4. On a choice page only the player whose turn it is can pick. The other player
   sees the buttons greyed.
5. On a check page the server rolls. Both players see the same die and the same
   result. A die in a client message is ignored.
6. Close a client and start it again while the server runs. Log in with the same
   email and password and pick the same character. It comes back on the same
   beat, with the same skills, weights, traits, items, health and journal.
7. Stop the server and start it again. Log in and pick the character: it is on
   the same beat, with the same party turn.
8. A repeated message changes nothing. A message with an old number gets the
   state back.
9. A fifth player is told the party is full and is not put in a seat.
10. The server writes plain files under `server_data/` next to `game/`. Delete
    that folder to start with no accounts.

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

The offer. One hint line, the cost, and the two buttons. It is private to one
player's screen:

![An offer](../shots/offer.png)

The reflection at the end. The acts that changed you, in order, and what each
became:

![The reflection](../shots/reflection.png)

These six are 1280x720. Re-take them with `sh game/tools/take_shots.sh` after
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

The method text is a placeholder too. Every `name` and `hint` in
`game/rpg/traits.json` and `game/rpg/rituals.json` is a line Jermont must write
from Canon. The table lists every one.

| Id | Kind | Field |
| --- | --- | --- |
| `second_wind` | talent | `name` |
| `second_wind` | talent | `hint` |
| `quick_step` | talent | `name` |
| `quick_step` | talent | `hint` |
| `steady_aim` | talent | `name` |
| `steady_aim` | talent | `hint` |
| `patient` | trait | `name` |
| `patient` | trait | `hint` |
| `quick_to_anger` | trait | `name` |
| `quick_to_anger` | trait | `hint` |
| `steady_under_fire` | trait | `name` |
| `steady_under_fire` | trait | `hint` |
| `empty_handed` | trait | `name` |
| `empty_handed` | trait | `hint` |
| `pack_rat` | trait | `name` |
| `pack_rat` | trait | `hint` |
| `flees_first` | trait | `name` |
| `flees_first` | trait | `hint` |
| `wary` | characteristic | `name` |
| `wary` | characteristic | `hint` |
| `kind` | characteristic | `name` |
| `kind` | characteristic | `hint` |
| `blunt` | characteristic | `name` |
| `blunt` | characteristic | `hint` |
| `burned_hand` | mark | `name` |
| `burned_hand` | mark | `hint` |
| `slow_to_act` | mark | `name` |
| `slow_to_act` | mark | `hint` |
| `owes_ferryman` | bond | `name` |
| `owes_ferryman` | bond | `hint` |
| `keeps_the_lamp` | bond | `name` |
| `keeps_the_lamp` | bond | `hint` |
| `count_the_stones` | ritual | `name` |
| `count_the_stones` | ritual | `hint` |
| `name_the_wound` | ritual | `name` |
| `name_the_wound` | ritual | `hint` |

The skill text is a placeholder too. Every `name` and `hint` in
`game/rpg/skills.json` is a line Jermont must write from Canon.

| Id | Field |
| --- | --- |
| `run` | `name` |
| `run` | `hint` |
| `climb` | `name` |
| `climb` | `hint` |
| `carry` | `name` |
| `carry` | `hint` |
| `fight hand to hand` | `name` |
| `fight hand to hand` | `hint` |
| `shoot` | `name` |
| `shoot` | `hint` |
| `drive` | `name` |
| `drive` | `hint` |
| `repair` | `name` |
| `repair` | `hint` |
| `first aid` | `name` |
| `first aid` | `hint` |
| `study` | `name` |
| `study` | `hint` |
| `notice` | `name` |
| `notice` | `hint` |
| `talk` | `name` |
| `talk` | `hint` |
| `trade` | `name` |
| `trade` | `hint` |

The tag hints in `game/rpg/traits.json` are placeholders too: `sneak`, `talk`,
`strike`, `tend`, `study`, `carry`, `wait` and `take`. The two discovery hints
in `game/chapters/chapter_01.json` are placeholders as well: `disc-rest` and
`disc-stones`, field `hint`.

Remove the `PLACEHOLDER:` marker from each line as you replace it. Then set
`"text_status": "canon"` in the same file. The loader reports any line that
still holds a marker after that, so no placeholder can ship as a page.

Write no lines of your own. If Canon has no text for a beat, leave the
placeholder in and the chapter is still playable.
