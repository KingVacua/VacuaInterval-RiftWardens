# Player settings and controls hardening audit

Scope: `game/controls/game_settings.gd`, `game/controls/controls.gd`,
`game/controls/options_panel.gd`, `game/main.gd`, the headless suites
`game/tests/options_check.gd` and `game/tests/controls_check.gd` (their shared
code in `game/controls/options_selftest.gd` and
`game/controls/controls_selftest.gd`), and the player manuals in
`docs/OPTIONS.md` and `docs/CONTROLS.md`. All fixes are in the follow-up pull
request for this piece. Protocol 19, every game data file and every workflow
file are untouched.

The audit uses the real engine. The new adversarial checks were added before
the fixes; the options suite failed to load on the new contracts (missing
`load_notes`, backup and window-bound constants), and the code gaps below were
confirmed before the fixes were made.

## How to run

Run the focused headless suites from the repository root:

```sh
godot --headless --path game --script res://tests/options_check.gd
godot --headless --path game --script res://tests/controls_check.gd
```

`world_check.gd` runs both self-test suites, so the blocking `World check` in CI
covers them as well. The Python guard and full suite:

```sh
python3 -m pytest tests -q
ruff check scripts tests
```

## Caps and error choices

| Item | Limit or rule |
| --- | --- |
| `options.json` and `controls.json` read | 64 KiB maximum (`MAX_SAVE_BYTES = 65536`); empty, wrong-shape or oversized files are rejected |
| Good backup | Previous valid main copied to `<file>.bak` before replace; a missing or corrupt main recovers from `.bak` with status `recovered` |
| Atomic write | Sibling `.tmp`, flush and error check, then rename; a failed write or rename leaves the good main and backup in place |
| `--reset-options` | Removes main, `.bak`, `.tmp` and `.bak.tmp`, so a deleted option set cannot come back through a backup |
| Bad settings on load | Out-of-range, wrong-type or non-finite values are dropped to the safe default and named in `load_notes`; unknown keys are ignored and named; notes are one plain line each, capped at 32 plus one overflow line |
| Range and display limits | `view_zoom` and `interface_scale` stay in 0.75 to 1.5; window size is clamped to 960 x 540 through 1920 x 1080; `fps_cap` is one of 30, 60, 120 or unlimited |
| Controls load | At most 64 entries read per list and at most 4 bindings kept per action/device; duplicates, wrong-type, out-of-range and extra bindings are dropped and named in `load_notes` |
| Binding limits | Key code 1 to 2147483647, mouse button 1 to 9, controller button 0 to 20, controller axis 0 to 5 with a finite non-zero value |
| Conflicting bindings on load | First action in catalog order keeps its binding; a later conflicting binding is dropped, its row falls back to its default if empty, and the drop is named in `load_notes`; no row is left unbound and defaults stay conflict-free |
| Bad arguments | `set_value`, `reset_setting`, `set_binding` and `reset_action` return false or do nothing and set `last_error` to one plain line; a malformed `--reset-options=<value>` prints `Error: --reset-options takes no value.` and exits 2 |

## Risks checked

| Risk | Status | What was checked | Tests |
| --- | --- | --- | --- |
| 1. Missing, empty, corrupt or hostile files | Checked - fixed | Options and controls loaders handle a missing file, an empty file, invalid JSON, a wrong top-level shape, wrong field shapes, a huge file over 64 KiB, a wild version number and a huge array of bindings without a crash. Controls now checks file size before reading instead of `get_file_as_string` on an unbounded file. Bad files with a good `.bak` recover; bad files with no backup use all safe defaults. | `options_selftest.gd` `_test_save_reload_reset_and_fallbacks`, `_test_settings_hardening`; `controls_selftest.gd` `_test_missing_old_and_broken_saves_fall_back`, `_test_controls_hardening` |
| 2. Bad values clamped, dropped or named | Checked - fixed | Bad choices, wrong booleans, wrong-type ranges, non-finite numbers, out-of-range values from disk and unknown keys are dropped to safe defaults and named in one plain `load_notes` line. Keys are sanitized before naming so a hostile newline cannot break the plain-line rule. `get_value` also drops tampered in-memory values. | `_test_settings_hardening` named-note and sanitized-key checks; existing partial-file check |
| 3. Out-of-range, wrong-type, duplicate or conflicting bindings | Checked - fixed | Keyboard and controller decoders reject bad kinds, non-whole or out-of-range codes, bad buttons and axes, and non-finite or zero stick values. Duplicate bindings and entries over the cap are dropped and named. Conflicting saved bindings resolve cleanly without leaving a row unbound; a saved swap is not treated as a conflict; a saved row clashing with another row's untouched default is cleaned. | `_test_controls_hardening` malformed, duplicate, swap, saved conflict and default-conflict checks; existing conflict and default checks |
| 4. Save file growth and bounds | Checked - fixed | Saving serializes only the fixed settings catalog or fixed action list, deduplicates and caps bindings, drops unknown actions/devices/keys, validates every value, and refuses to write text over 64 KiB. A padded unknown settings key or an oversized in-memory binding list cannot grow the file. | `_test_settings_hardening` `MAX_SAVE_BYTES` and padded-key checks; `_test_controls_hardening` 200-entry and unknown-action checks |
| 5. Atomic load and save with a good backup | Checked - fixed | Both managers write a sibling `.tmp`, flush, check the write error, copy a valid main to `.bak` atomically, then rename the temp over the main. The first save creates a good backup; a save over a corrupt main keeps the older good backup; a failed save over a good file leaves the main and backup bytes unchanged; a corrupt main loads the backup as `recovered`; reset removes all sidecars. | `_test_settings_hardening` and `_test_controls_hardening` backup, recovery, preserve-backup and blocked-temp checks |
| 6. Safe defaults when absent | Checked - pass | Missing, wrong-shape and partial files start from `defaults()` or `default_bindings()`; every absent setting or binding keeps its default. Existing catalog checks require every setting to have a default and a plain label, and every action to have both a keyboard and a controller default. | Existing `_test_defaults_and_catalog`, `_test_every_action_has_both_defaults`, partial-file checks; `_test_settings_hardening` absent-setting loop |
| 7. Display and view distance limits | Checked - fixed | `view_zoom` and `interface_scale` are bounded to 0.75 to 1.5, window choices stay between 960 x 540 and 1920 x 1080, and `_parse_window_size` clamps positive hostile sizes to that safe range while invalid or zero sizes return zero. Out-of-range and wrong-type display values are refused by `set_value` and dropped and named by `load_from_disk`. `UiStyle` and `town_view.gd` keep their existing clamp ranges. | `_test_settings_hardening` window clamp, view limit, tampered in-memory and bad-argument checks; existing zoom and UI checks |
| 8. Bad arguments and plain lines | Checked - fixed | Bad setting ids, bad choices, wrong types, non-finite numbers, out-of-range values, unknown actions, bad devices and bad bindings return false or do nothing, leave state unchanged, and set `last_error` to one plain line. A good call clears the error. A malformed `--reset-options=<value>` prints one plain line and exits 2. | `_test_settings_hardening` bad-argument loop and CLI helper check; `_test_controls_hardening` bad binding and bad call loops; local `godot --headless --path game -- --reset-options=bad` run (exit 2, one error line) |

## Findings fixed

| ID | Severity | Finding | Fix | Commit or PR |
| --- | --- | --- | --- | --- |
| O-1 | High | Options had an atomic temp-and-rename save but no backup; controls wrote directly over the live file with no temp, no backup and no read size cap. A corrupt main or a stopped write could lose bindings or load an unbounded hostile file. | Added `.tmp` then rename with flush/error checks, a `.bak` backup of the previous valid main, backup recovery with status `recovered`, preservation of a good backup when saving over a corrupt main, and a 64 KiB read cap for both files. Reset removes all sidecars. | This PR |
| O-2 | High | Bad saved values were silently ignored with no name, and one invalid controller or keyboard entry dropped the whole saved row. Duplicate bindings were kept, conflicting saved bindings were accepted, and huge or negative key codes passed the `> 0` check. | Added `load_notes` with one plain line per dropped/recovered item and sanitized key names; decode valid entries individually, deduplicate, cap counts, validate all code ranges, and resolve conflicts deterministically so every row stays bound. | This PR |
| O-3 | Medium | Settings saved the public `values` dictionary without cleaning or a size check, so a padded unknown key or tampered value could grow the save. Controls saved raw in-memory rows for known actions without validation or caps. | Save only the fixed catalog or fixed action list, clean and normalize values, drop unknown keys/actions/devices, deduplicate and cap bindings, and refuse output over 64 KiB. | This PR |
| O-4 | Medium | Bad `set_value` calls returned false with no message; unknown resets were silent; `set_binding` typed its binding as `Dictionary` and could raise a type error on a wrong-type argument; `--reset-options=<value>` was silently ignored. | Added one-line `last_error` on both managers, accepted `Variant` in `set_binding` and validated it, set an error for unknown reset rows, cleared errors on success, and added `GameSettings.cli_error` plus a main-scene one-line exit 2 for malformed reset flags. | This PR |
| O-5 | Medium (tests) | No headless test covered empty/corrupt/huge files with backup recovery, named drop notes, duplicate/conflicting bindings, save growth, blocked-temp atomic failure, safe window clamps, tampered in-memory display values, bad binding types/ranges, or one-line argument errors. | Added adversarial checks to both shared headless suites and a Python guard for the constants, contracts and audit doc. | This PR |

## Verified without a code change

- Every setting already had a safe default and every action already had both a
  keyboard/mouse and controller default; the existing catalog and default
  collision checks stay in place and now also run through the blocking `World
  check`.
- `town_view.gd` already clamps map zoom to 0.75 to 1.5, and `ui_style.gd`
  already bounds text multipliers and interface scale; the new settings guards
  stop hostile values before they reach those helpers.
- The options panel already routes every change through `set_value` or the
  controls manager, and it already checks conflicts before rebinding; its
  existing tab, layout, live-UI and manual drift checks still pass.
- Protocol 19, game data, JSON contracts and all workflow files are untouched.

## Verification observed locally

- `godot --headless --path game --script res://tests/options_check.gd` prints
  `OPTIONS OK` and exits 0.
- `godot --headless --path game --script res://tests/controls_check.gd` prints
  `CONTROLS OK` and exits 0.
- `godot --headless --path game -- --reset-options=bad` exits 2 with the single
  error line `Error: --reset-options takes no value.` on stderr.
- `python3 -m pytest tests -q` and `ruff check scripts tests` pass locally.
- CI runs the same suites through the blocking `World check`; no workflow file
  was changed.

## Design choices for Jermont

- Confirm the 64 KiB cap for `options.json` and `controls.json`, the `.bak`
  backup recovery rule, and the policy that a corrupt main is not copied over a
  good backup.
- Confirm the control binding caps: 4 bindings per action/device, 64 entries
  read per saved list, key code 1 to 2147483647, mouse 1 to 9, controller
  button 0 to 20, axis 0 to 5, and finite non-zero axis values.
- Confirm the conflict rule on load: the first action in catalog order keeps
  its binding, a later conflicting binding is dropped and its row falls back to
  its default if empty, and every drop is named in `load_notes`.
- Confirm the safe display limits: view zoom and interface scale 0.75 to 1.5,
  and window size clamped to 960 x 540 through 1920 x 1080.
- Confirm that bad API arguments report one plain line in `last_error` and that
  `--reset-options=<value>` now exits 2 with one plain line instead of being
  ignored.
- `load_notes` is a plain data list for code and tests; no new on-screen panel
  warning was added. Say if you want the panel to show the notes to players.
