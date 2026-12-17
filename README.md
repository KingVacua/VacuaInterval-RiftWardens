# VacuaInterval-RiftWardens

VacuaInterval: Rift Wardens - a multiplayer massive online game (MMO) set in the VacuaInterval universe. Players join a shared persistent world as Rift Wardens, with pre-push audit and role-based member control.

## Genre

Multiplayer massive online game (MMO): a persistent shared world, many concurrent players, roles and party/guild-style groups. Co-op play with one or two players is the current playtest scope while the online layer is built.

## Progress with the book

The game opens content as the graphic novel comes out. One file holds the plan:
`game/progression.json`.

- It lists the issues, in order, each with `released`.
- It lists the chapters. Each chapter has `requires_issue`.
- A chapter with `requires_issue: 0` is always open. That is the prologue.
- A chapter opens when its issue is `released`.

To open a new chapter, set `released` to `true` for that issue. You do not
change code.

`game/progression.gd` is an autoload named `Progression`. It reads the plan
before the first scene runs, and it holds the open chapters. `game/main.gd` is
the main scene: at startup it prints the open chapters, so the log shows the
plan was read. `Progression.chapters_changed` fires when the open list changes.

Story facts stay in the canon. This repo only decides which content opens when.
Content ids in the plan are placeholders until `VacuaInterval-Canon` names the
places.

## Chapters

A chapter is one file in `game/chapters/`, for example `chapter_01.json`. It
holds the beats and their way on, and placeholder text only: every line starts
with `PLACEHOLDER:` until the text comes from `KingVacua/VacuaInterval-Canon`.
The shape is in `game/chapters/README.md`, and `game/chapters/PLAYTEST.md` says
how to start a chapter and which lines to replace.

`chapter_loader.gd` checks a chapter and reports what is wrong, so a broken
chapter says so instead of crashing. `chapter_list.gd` lists the chapters and
keeps one locked until `progression.json` releases its issue.
`chapter_runner.gd` plays it, with one player or two. Pictures of both scenes
are in `game/shots/`, and `sh game/tools/take_shots.sh` re-takes them.

## Checks

```sh
pip install pytest
python -m pytest tests -q          # rule, role and chapter data tests
gdparse game/*.gd                  # syntax, part of the godot workflow
godot --headless --path game --script res://tests/progression_check.gd
godot --headless --path game --script res://tests/chapter_check.gd
```

`tests/test_progression.py` checks the rule with small plans of its own, so
renaming a zone does not break it. `game/tests/progression_check.gd` runs the
same rule inside the engine.
