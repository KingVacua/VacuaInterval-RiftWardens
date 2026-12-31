# Unacceptable Online

Unacceptable Online - a multiplayer massive online game (MMO) tied to the Unacceptable graphic novel, with pre-push audit and role-based member control.

The game world is 3D in Godot 4: the main scene opens the title screen, and Play opens `game/world3d/world_3d.tscn` with a ground plane, sun light, third-person camera and 3D player body. 3D models and textures drop into `game/art3d/models/` and `game/art3d/textures/`; see `game/art3d/README.md`.

A player finds the Settings screen on the title screen or with `O` / `Start`, and the in-game manual with `F1` / `Guide` or from Settings. The defaults table and settings are in [docs/settings.md](docs/settings.md), and the manual text is in [docs/manual.md](docs/manual.md).

## Grey Saddle ruins

The standalone greybox ruins are described in [docs/RUINS.md](docs/RUINS.md).
The area is 1200 m east-west by 900 m north-south, with one terrain chunk size
of 120 m (10 x 8 = 80 chunks at most). There are 81 features: 65 manmade
structures. 51 have a plain realistic reason in the data. That is 78.5 percent.
14 manmade features are unexplained hooks. 10 natural or water features and 6
beaten paths. The build has 80/80 chunks at 120 m, 193 box instances, 189
collision shapes.

In a fight, Unacceptable Online shows the percent to land your current choice and the percent to block the opponent's visible tell, with the posture triangle press beats hold, hold beats ground, ground beats press.

In Unacceptable Online, the ring rules and fixed fight clock guard is in [docs/FIGHT-RULES-GUARD.md](docs/FIGHT-RULES-GUARD.md).

Press V or right stick up to open the character sheet panel: stats, experience, skills, carried items, and the item fight carry line from the fight odds code.

In Unacceptable Online, rare and mystic items have placeholder carry, world and fight effect caps in `game/rpg/rare_limits.json`; the server refuses to start with a bad cap file and refuses to add a carried item over its cap.

## Genre

Multiplayer massive online game (MMO): a persistent shared world, many concurrent players, roles and party/guild-style groups. The current prototype runs 2-4 players on a dedicated authoritative server (see `docs/network-contract.json`) and is growing toward a massive online world.

## Progress with the book

The game opens content as each issue of the Unacceptable graphic novel comes out. One file holds the plan:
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
