# VacuaInterval-RiftWardens

VacuaInterval: Rift Wardens - co-op multiplayer game with pre-push audit and role-based member control.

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

## Checks

```sh
pip install pytest
python -m pytest tests -q          # rule and role tests
gdparse game/*.gd                  # syntax, part of the godot workflow
godot --headless --path game --script res://tests/progression_check.gd
```

`tests/test_progression.py` checks the rule with small plans of its own, so
renaming a zone does not break it. `game/tests/progression_check.gd` runs the
same rule inside the engine.
