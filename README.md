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
change code. The game reads the plan with `game/progression.gd`, which returns
the open chapters and the content they unlock.

Story facts stay in the canon. This repo only decides which content opens when.
Content ids in the plan are placeholders until `VacuaInterval-Canon` names the
places.

## Checks

```sh
pip install pytest
python -m pytest tests -q          # plan and role tests
gdparse game/*.gd                  # syntax, part of the godot workflow
```

`tests/test_progression.py` checks the plan: unique ids, every gate points at a
real issue, no content is given twice, and the open content only grows as issues
come out.
