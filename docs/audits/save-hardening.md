# Persistence and save hardening audit

Scope: every server save and load path under `game/server/store.gd`,
`game/server/accounts.gd`, `game/server/limits.gd`, `game/server/world.gd`,
`game/server/world_rules.gd` and `game/server/world_interactives.gd`, plus the
temp-store pattern the headless checks use. All fixes are in the follow-up pull
request for this piece.

## Risks checked

| Risk | Status | What was checked | Tests |
| --- | --- | --- | --- |
| 1. Atomic writes | Checked - fixed | `write_json` writes a sibling `.tmp`, closes it, then renames it over the main file, with the old valid main copied to `.bak` first. A save stopped before rename keeps the old main and leaves the temp for recovery. Found a gap: `write_json` did not check `FileAccess.get_error()` after the write, so a full disk could rename a partial temp over the main file. Startup cleanup also skipped account and `limits.json` temp files. Fixed with a flush/error check, temp removal on failed write or rename, and startup temp cleanup for accounts and limits with one plain line. | `account_check.gd` `_test_save_hardening_atomic_write`, existing `_test_an_interrupted_save_keeps_the_old_file`, `world_check.gd` `_test_hardening_interactive_state_store` |
| 2. Corrupt or partial files | Checked - fixed | Corrupt character files were already removed at start with one plain line, and reads fell back to `.bak`. Found gaps: account files were not scanned at start, and `read_json` skipped or fell back from a bad main silently with no line naming the file; leftover `limits.json.tmp` was not cleaned. Fixed with startup recovery for accounts, characters, limits and interactive state, and one deduplicated plain line `ignored half save: <filename>` when a bad main or `.bak` is read while the server runs. Server stays up and other accounts keep working. | `account_check.gd` `_test_save_hardening_corrupt_files`, existing `_test_a_half_save_is_ignored_and_last_good_save_loads`, `world_check.gd` `_test_hardening_interactive_state_store` |
| 3. Backup and recovery | Checked - fixed | `write_json` keeps the previous valid main as `.bak`, skips copying a corrupt main over `.bak`, and `read_json` uses `.bak` when the main is missing or bad. `store.backup()` copies saves to `backups/<time>/` and keeps five folders. Found that a corrupt account main with a valid `.bak` fell back silently and stayed in place; fixed by the account startup recovery and plain line. New check confirms a save over a corrupt main keeps the older good `.bak`. | `account_check.gd` `_test_save_hardening_backup_recovery`, existing `_test_a_bad_save_falls_back_to_the_backup`, `_test_the_data_folder_is_locked_and_backed_up`, `world_check.gd` `_test_hardening_interactive_state_store` |
| 4. Concurrency | Checked - pass | The server is single-threaded and saves synchronously; one process holds `server.lock`; every changed command saves through `save_all`, and a save while a trade is open writes both complete characters. Two saves of one character in the same tick run in one order: the main file has the last complete state and `.bak` has the earlier complete state. Mid-fight saves already keep carried state with no partial fight gain. | `account_check.gd` `_test_save_hardening_concurrency`, existing `fight_check.gd` `_test_online_fight_skills_gain_once_and_save` and `_test_pvp_restart_midfight_is_clean`, `account_check.gd` `_test_the_data_folder_is_locked_and_backed_up` |
| 5. Path safety | Checked - pass | Account files use a SHA-256 hash of the cleaned email within `accounts/`; character files use the server-made `char-` plus 16 hex id checked by `valid_character_id`; names are never used in file paths. Root state recovery only accepts a basename. Crafted emails with `..`, slashes and absolute paths stay in the hashed account path; crafted character ids and names load, save and delete nothing outside the save folders. | `account_check.gd` `_test_save_hardening_path_safety`, existing `_test_character_ids_and_tokens_are_checked` |
| 6. Restart behaviour | Checked - pass | Clean restart already restores map, tile, health, wallet, inventory, skill rows, event state, chests, shared door/lever/light and work state in the play-through check. New check stops a server after a failed save before rename: the main file stays at the last complete beat, the next start logs one plain `ignored half save: <file>.tmp` line, removes the temp, and the character loads the last complete save. | `account_check.gd` `_test_save_hardening_restart_after_crash`, `play_through_check.gd`, existing `_test_a_half_save_is_ignored_and_last_good_save_loads` |

## Findings fixed

| ID | Severity | Finding | Fix | Commit or PR |
| --- | --- | --- | --- | --- |
| S-1 | High | `write_json` did not check the write error after `store_string`. A full disk could leave a partial temp file, and the rename could put that file over the main save. Startup recovery did not clean account or `limits.json` temp files. | Flush and check `FileAccess.get_error()` before close; on a failed write or rename remove the temp and return false. Keep the old main intact. Startup now removes account and `limits.json` temp files with one plain line. | This PR |
| S-2 | Medium | Account files had no startup recovery scan. A corrupt account main with no backup gave no plain line, and one with a valid `.bak` fell back silently and stayed in place. A main file that became corrupt while the server ran gave no line on read. | Add `_recover_folder` for accounts and characters, recover `limits.json` with the root state files, and report one deduplicated plain `ignored half save: <filename>` line from `read_json` for a bad main or `.bak`. Corrupt main files are removed at start so `.bak` loads and a later save cannot copy the bad main over it. | This PR |
| S-3 | Medium (tests) | No focused headless checks covered a write error before rename, corrupt account recovery, a corrupt read while running, preserving `.bak` over a corrupt main, same-tick saves and a save with an open trade, crafted login path input, or an unclean stop loading the last complete save. | Added six focused checks in `account_check.gd` for all six risks. | This PR |

## Verified without a code change

- Protocol stays 19. No view field or message shape changed; `game/rpg/items.json`
  and every workflow file are untouched.
- `.bak` rotation already kept the previous valid copy: `write_json` copies only
  a valid main to `.bak`, `read_json` falls back when the main is missing or
  broken, `delete_*` removes the backup with the save, and `backup()` copies the
  saved files into `backups/<time>/` and prunes to five folders.
- Path safety already held: `account_path` hashes the lower-case stripped email,
  `character_path` refuses anything except `char-` with 16 hex digits, and root
  state recovery rejects any name with a folder part.
- Concurrency already held: one locked server process, synchronous writes, and
  one authoritative save order per tick.
- Clean restart fields already held in the play-through check.

## Design choices for Jermont

- Confirm that the plain line `ignored half save: <filename>` is the one line for
  every bad saved file, including account files and `limits.json`, not only
  character files and interactive state.
- Confirm that a corrupt account main is removed at start when recovery sees it.
  A valid `.bak` is loaded; with no valid backup, login gives the normal plain
  refusal and the server keeps serving other accounts.
- Confirm that a save over a corrupt main writes a new valid main and keeps the
  older good `.bak` intact, so the previous valid save is never lost.
- Confirm that a save while a trade or fight is open writes the complete
  character state only; open trade and fight objects remain in memory and are not
  restored after a restart, as the existing fight checks require.
