# Python helper tooling hardening audit

Scope: `scripts/play_breaks.py` and `scripts/rbac.py`, with adversarial tests in
`tests/test_play_breaks.py` and `tests/test_rbac.py`. All fixes are in this pull
request. Protocol 19, all game code and data, JSON content, story text and the
workflow files are untouched.

The audit used a test-first loop: the new adversarial tests were added and run
against the original scripts, where 51 failed, then the smallest fixes were made
until the full suite passed. The helper scripts are non-game tooling, but they
are also used by the pre-push audit and are reachable with local files, so they
were treated as untrusted-input boundaries.

## How to run

Run the focused tests from the repository root:

```sh
python3 -m pytest tests/test_rbac.py tests/test_play_breaks.py -q
```

Run the full Python suite and linter:

```sh
python3 -m pytest tests -q
ruff check scripts tests
```

The `audit` workflow runs `hooks/pre-push-audit.sh --check`, which runs the
same pytest suite and ruff check. No workflow file was changed.

## Caps and errors chosen

| Item | Limit or rule |
| --- | --- |
| `roles.json` read | 64 KiB maximum, regular file, valid UTF-8, validated object schema |
| `play_breaks.py` JSON input file (`areas.json`, `shop.json`) | 1 MiB maximum, valid UTF-8 JSON object with required shape |
| `play_breaks.py` text input (`town.txt`, `world_rules.gd`, `world_life.gd`, `play_through_check.gd`) | 1 MiB each, valid UTF-8 and required content |
| Copied game tree | 5000 files, 8 MiB per file and 64 MiB total maximum; symlinks and special files refused |
| `--timeout` | Whole number from 1 to 3600 seconds |
| Bad arguments or unknown flags | One stderr line starting `Error: `, exit code 2, no usage dump and no traceback |
| Bad input, unsafe path or run failure | One stderr line starting `Error: `, exit code 1, no traceback, no raw path or raw subprocess output |

## Risks checked

| Risk | Status | What was checked | Tests |
| --- | --- | --- | --- |
| 1. Missing, empty, corrupt, wrong-type or very large inputs | Checked - fixed | `rbac.py` refused missing, empty, corrupt, non-UTF-8, wrong-type, dangling-role and oversized role files with one plain `Error:` line and no mutation. `play_breaks.py` refused a missing game folder, missing files, empty or corrupt JSON, wrong-type JSON fields, invalid or missing map/code markers, empty or non-UTF-8 files, and an oversized areas JSON. | `test_rbac.py` `test_cli_bad_roles_file_is_one_plain_error_and_unchanged`, `test_cli_missing_and_huge_roles_files_are_one_plain_error`; `test_play_breaks.py` `test_cli_bad_input_files_are_one_plain_error_and_unchanged` |
| 2. Symlinked or escaping paths | Checked - fixed | Roles paths with `..`, a file symlink or a directory symlink are refused. Play-break source paths with `..` or a symlink root are refused, and any symlink or special file inside the source game tree is refused before copy. The secret target files stayed unchanged. | `test_rbac.py` `test_rbac_refuses_symlink_and_escaping_paths`; `test_play_breaks.py` `test_cli_refuses_symlinked_and_escaping_source_paths` |
| 3. Bad args and unknown flags | Checked - fixed | Both CLIs now return one plain `Error:` line and a nonzero code for missing commands, wrong argument counts, unknown commands, unknown flags, bad timeout values, bad break ids, missing source paths and bad Godot paths. No usage dump or traceback is printed. | `test_rbac.py` `test_cli_bad_args`, `test_rbac_script_starts_cleanly_on_bad_args_and_missing_file`; `test_play_breaks.py` `test_cli_bad_args_and_unknown_flags_are_one_plain_error`, `test_cli_missing_source_and_godot_do_not_leak_paths` |
| 4. Writes only to output or temp, inputs unchanged | Checked - fixed | `rbac.py can` and failed assignments write nothing. `rbac.py assign` changes only `roles.json`, keeps no lock or `.tmp` file in the target folder, uses a lock in the system temp folder and cleans the temp rename file on failure. `play_breaks.py` snapshots a temporary copy, restores it after each break, cleans its temp folder when `--keep` is absent, and leaves the source game tree byte-for-byte unchanged, including on failures. | `test_rbac.py` `test_rbac_read_only_and_failed_commands_write_nothing_and_assign_only_changes_roles`, `test_rbac_failed_write_reports_one_error_and_leaves_target_and_folder_clean`; `test_play_breaks.py` `test_runner_writes_only_temp_cleans_up_and_keeps_source_unchanged`, existing restore and source snapshot tests |
| 5. Deterministic output and key order | Checked - fixed | `rbac.py` preserves top-level, role and member key order on assign; repeating the same assign gives identical bytes. `play_breaks.py --list` is fixed to break order and repeated output is identical; JSON rewrites of `areas.json` and `shop.json` are byte-identical across two copies and preserve existing key order. Error text uses fixed labels and omits random temp paths. | `test_rbac.py` `test_rbac_read_only_and_failed_commands_write_nothing_and_assign_only_changes_roles`; `test_play_breaks.py` `test_cli_list_output_is_deterministic_and_in_fixed_order`, `test_break_json_rewrites_are_deterministic_and_keep_key_order` |
| 6. No secrets, tokens or file paths leak in errors | Checked - fixed | Planted secret tokens and absolute paths in bad input paths, bad Godot paths, bad actor/role values, raw fake-Godot output and non-failure output are not echoed in any output or error. `rbac.py` no longer echoes the actor or unknown role value. `play_breaks.py` no longer echoes the raw Godot output tail, raw failure lines, or exception text; matched break results show the fixed expected check text only. | `test_rbac.py` `test_rbac_errors_do_not_echo_inputs_or_paths`, all single-error tests; `test_play_breaks.py` `test_runner_never_echoes_secrets_or_paths_from_godot_output`, `test_cli_missing_source_and_godot_do_not_leak_paths` |
| 7. A real fault is always reported, never silently passed | Checked - fixed | Malformed role files (including missing `roles`/`members`, wrong `perms`, non-string perms and a member pointing at an unknown role) now fail instead of returning a quiet `False`. In `play_breaks.py`, a break that changes nothing, a play check that stays green with a break, a timeout, a missing failure line, a wrong failure line or a failed restore all mark the run failed and the CLI exits nonzero. | `test_rbac.py` `test_cli_bad_roles_file_is_one_plain_error_and_unchanged`; `test_play_breaks.py` existing green/wrong/no-line tests and `test_runner_reports_a_break_with_no_effect` |
| 8. Tests and CI | Checked - pass | Focused adversarial tests pass, the full Python suite passes (`147 passed`), `ruff check scripts tests` passes and `git diff --check` is clean. No workflow file or game data was changed. | `python3 -m pytest tests -q`, `ruff check scripts tests` |

## Findings fixed

| ID | Severity | Finding | Fix | Commit or PR |
| --- | --- | --- | --- | --- |
| T-1 | High | Both helpers printed multi-line usage dumps or tracebacks for bad arguments and unknown flags (`argparse` in `play_breaks.py`, manual `USAGE` dump in `rbac.py`), and bad paths leaked OS error text containing local paths. | Added a safe argument parser and one-line `Error:` handling. Usage errors exit 2; input and run errors exit 1. Raw parser, exception and path text is never printed. | This PR |
| T-2 | High | `rbac.py` accepted missing, empty, corrupt, wrong-type and oversized role files; path traversal and symlinks were accepted; malformed schemas could return `False` silently. | Added safe path validation, 64 KiB cap, regular-file and UTF-8 checks, strict schema validation, and plain errors. Read-only commands write nothing. | This PR |
| T-3 | High | `play_breaks.py` accepted symlinked or `..` source paths and symlinked files inside the copied tree, had no file/JSON size or shape checks before copying, and leaked source or Godot paths through raw errors. | Added preflight tree walk with caps, symlink and special-file refusal, required-file content and JSON schema validation before temp work, safe copy, capped reads and plain errors. | This PR |
| T-4 | Medium | `rbac.py update` left `roles.json.lock` beside the input file and could expose a temp file in the target folder on a failed write. | Moved the lock to the system temp folder keyed by a hash, kept atomic temp replacement in the target folder only transiently, and cleaned temp files in `finally`. | This PR |
| T-5 | Medium | `play_breaks.py` echoed raw Godot output tails and failure lines (including planted paths/tokens) and included raw exception text in break failure details. | Store fixed failure details only; discard raw output after parsing; report matched break with the fixed expected line; never echo exception text. | This PR |
| T-6 | Medium (tests) | No adversarial tests covered malformed or huge inputs, symlink/traversal refusal, bad flags, one-line errors, secret/path leaks, write confinement, deterministic key order, or silent faults in these helpers. | Added adversarial tests in `tests/test_rbac.py` and `tests/test_play_breaks.py`; verified failures before fixes. | This PR |

## Findings verified without a code change

- The underlying break mutations and their restore step already kept the real
  game data untouched in the success path; the safe copy and restore checks now
  enforce that on failure paths too.
- The `rbac.py` atomic replace pattern already kept valid JSON on success; the
  audit now also checks target directory cleanliness, key order and failed-write
  cleanup.
- No game code, JSON data, item lists, story text, protocol fields or workflow
  files changed.

## Design choices for Jermont

- Confirm the chosen caps: 64 KiB for `roles.json`, 1 MiB per play-break JSON or
  text input, 8 MiB per game file, 5000 files and 64 MiB total game tree, and
  1 to 3600 seconds for `--timeout`.
- Confirm the error contract: one stderr line beginning `Error: `, exit code 2
  for bad arguments or unknown break ids, and exit code 1 for bad files, unsafe
  paths and failed runs. Success output and messages stay plain text.
- Confirm that `rbac.py` refuses a member whose role is not in `roles` as a
  corrupt file instead of treating that member as denied.
- Confirm that `play_breaks.py` does not echo raw Godot output in failures, to
  prevent path or token leaks; only the fixed break id, expected plain failure
  text and fixed reason are shown.
- Confirm the temp lock location for `rbac.py` (system temp, per-user folder,
  hashed target name) is acceptable on all supported machines.
