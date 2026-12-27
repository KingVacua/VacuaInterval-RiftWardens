# AGENTS.md - KingVacua/VacuaInterval-RiftWardens

## What this repo is

Unacceptable Online, the MMORPG tied to the Unacceptable graphic novel. This repository holds the Godot game, its scenes, data tables, server code, tests, art and docs. Call the game "Unacceptable Online" in all user-facing text, docs and messages; keep the repository name `VacuaInterval-RiftWardens`.

## Process rules

- Work on a branch; never commit to `main`.
- Open a pull request; merge only when every job passed (green). Never merge red.
- Never weaken, skip or remove a check, a rule or a gate count.
- Leave deploy workflows, other workflows and branch protection alone unless the task names them.
- In a process-only piece, change no file under `game/` and no test of the game itself.
- Add every CI cause or new rule to `plans/knowledge/ci-causes.md` in the same table format as the existing entries (ID, Cause, Prevention rule, Check). Knowledge entries live there; `docs/audits/` holds the audit notes.
- No bypass, no token in argv, no force-push, no `--no-verify` in CI.

## Local checks before push

- Python tests: `pip install pytest` then `python -m pytest tests -q`
- GDScript syntax: `pip install "gdtoolkit==4.3.4"` then `gdparse game/*.gd`
- Audit: `bash hooks/pre-push-audit.sh --check`
- Godot headless checks: `godot --headless --path game --script res://tests/progression_check.gd` and `godot --headless --path game --script res://tests/chapter_check.gd`; the `godot` workflow runs the full set.

## When a job fails

- Read the failing job log and the matching entry in `plans/knowledge/ci-causes.md`; `docs/audits/` holds the hardening notes.
- Reproduce locally with the commands above, fix the cause, never silence the job, then push and wait for every job to pass.

## Required checks on main

- `audit` (`.github/workflows/audit.yml`).
- `gdscript`, `contracts`, `headless`, `headless-fight-play`, `world-coverage` and `fight-rules` (`.github/workflows/godot.yml`).
- `alert-guard.yml` runs weekly and by hand only; it is read-only and pushes nothing.
