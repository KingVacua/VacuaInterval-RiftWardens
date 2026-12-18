# Command-layer hardening audit (piece 7)

Scope: every client command path the server accepts: `game/server/world_rules.gd`
and the command helpers under `game/server/world_*.gd` and `game/server/world.gd`
for say, walk/gate, use/exit, bank, work, shop buy/sell, drop/take, rest, trade,
board, challenge, creature fight and fight commands. All fixes are in the
follow-up pull request for this piece.

## Risks checked

| Risk | Status | What was checked | Tests |
| --- | --- | --- | --- |
| 1. Client-supplied identity or amounts | Checked - pass | Commands use the session player name, not payload names. Trade, bank, shop, drop/take, rest, challenge and fight payloads either refuse extra keys or ignore them; they never change another player's wallet, inventory, bank, tile, surface or state. Target trade and challenge offers keep the existing rule that they wake a resting target; they change no wallet, item, bank, tile or health. Negative, zero, malformed and forged amounts are refused. | `world_check.gd` `_test_command_hardening_identity_and_amounts`, existing spoof/authority and shop hardening checks in `world_check.gd`, `server_check.gd` and `fight_check.gd` |
| 2. Refusals change nothing | Checked - fixed | Snapshotted wallet, items, bank, health, skills, party log, piles, chests, interactive world, trades, challenges, stock and the grant log around refused commands. Found two gaps: a refused `use_item` wrote a party log line and returned `changed: true`; a refused `walk` ended an open fight before the tile/path check. Both are fixed. | `world_check.gd` `_test_command_hardening_refusals_change_nothing`, existing refusal and grant-log checks |
| 3. Text safety | Checked - fixed | Checked say, board, character names through `join`/hello, and trade target and item strings for newlines, box drawing, block elements, Unicode separators, bidi or zero-width marks, length limits and spoofed sender names. `clean_text` only removed C0/C1 controls, names were only trimmed and cut, and trade strings were only trimmed. Fixed with plain-text filtering, cleaning before caps, and trade item/target cleaning and caps. Output stays plain and another player's name stays text. | `world_check.gd` `_test_command_hardening_text_and_identity`, existing bad speech, board and account name checks |
| 4. Flood | Checked - pass | Rapid repeated say, trade and work travel the existing command rate limit (`COMMAND_RATE_LIMIT = 20` per `1.0` second, `COMMAND_FLOOD_LIMIT = 200`, connection close). Extra commands get one plain `Too many commands. Slow down.` line; the connection stays open below the flood cap and normal conversation still works after or inside the window. | `server_check.gd` `_test_say_trade_work_flood_is_rate_limited`, existing rate/flood checks |
| 5. Privacy | Checked - pass | Scanned views, chat deliveries, board updates, trade updates, challenge views and fight views with planted account id, email, token, other wallet amount and other bank contents. Other players' values never appear; the viewer's own wallet is the only wallet in that viewer's shop view. | `world_check.gd` `_test_command_hardening_privacy`, existing grant-log privacy and account privacy checks |
| 6. Same-tick races | Checked - pass | Two players taking the same pile in one tick get one winner and one plain `nothing here to take`; two full-pile takes move the pile once. Two offers to each other in one tick open one trade and refuse the other with `a trade is already open`; duplicate accept after completion is refused with `that trade is not open` and items move once. The existing last-item shop race already gives one winner and one refusal. | `world_check.gd` `_test_command_hardening_races` and existing shop last-item hardening check, existing two-player fight/race checks |

## Findings fixed

| ID | Severity | Finding | Fix | Commit or PR |
| --- | --- | --- | --- | --- |
| C-1 | Medium | `WorldTalk.clean_text` removed C0/C1 controls only. Speech, board notices and joined names could keep Unicode line/paragraph separators, bidi or zero-width format marks, and box-drawing or block elements. `join` and hello only trimmed and capped names; trade targets and item strings only trimmed, and overlong trade targets were not refused as names. | Expanded `clean_text` to strip the unsafe Unicode ranges. Names go through cleaning before the `MAX_NAME` cap in `join` and `_on_hello`. Trade targets are cleaned and overlong ones refused; trade item strings are cleaned and capped at 64 characters. | This PR |
| C-2 | Medium | A refused `_use_item` called `Rules.use_item`, which appended a refusal line to `party["log"]`, and the handler returned `changed: true`. A refused `_walk` ended an open fight before checking the tile and path, so a blocked or invalid walk could end a fight and record a finished result. | Restored the saved party log and returned `changed: false` on a refused use. Moved fight ending in `_walk` after the page, tile, walkable and path checks, so only an accepted walk ends a fight. | This PR |
| C-3 | Medium (tests) | No headless test covered a refused `use_item` or refused `walk` against the full grant/state snapshot, plain-text stripping of box drawing and Unicode separators, joined/name cleaning, trade name/item cleaning, say/trade/work flood, privacy sentinels, or same-tick pile/trade races. | Added focused checks in `world_check.gd` and `server_check.gd` for all six risks. | This PR |

## Verified without a code change

- Protocol stays 19. No view field or message shape changed; `game/rpg/items.json`
  and every workflow file are untouched.
- `world.gd` already runs shape, size, sequence, per-connection command rate,
  one-notice-per-window and flood-close checks before any rule runs. Say, trade
  and work all use that path; the new server check confirms one plain rate line
  and normal conversation.
- Views and deliveries already hold only the viewer's own wallet and own
  inventory; the board, chat, trade, challenge and fight payloads hold names,
  item ids and public state only. The existing grant log privacy check and the
  new sentinel test confirm no account id, email, token, other wallet or bank
  contents appear.
- Shop stock, ground piles and trade completion are single-threaded server
  operations that check again before moving anything. The new tests and existing
  last-item/trade tests confirm one winner and a plain refusal for the other.

## Design choices for Jermont

- Confirm the existing rule that an incoming trade offer or fight challenge
  wakes a resting target. Existing checks require it, and it changes no wallet,
  item, bank, tile or health.
- Confirm the plain-text strip set: C0/C1 controls, Unicode line/paragraph
  separators, bidi and zero-width format marks, box-drawing and block-elements
  characters (U+2500 to U+259F), and a 64-character cap for trade item strings.
- Confirm the existing command flood values: 20 commands per 1 second, one
  plain refusal line per window, and connection close at 200 commands in the
  window.
