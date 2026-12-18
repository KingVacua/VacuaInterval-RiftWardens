# Crowd and load hardening audit

Scope: the live server party, crowd, request, view, trade, fight and disconnect
paths under `game/server/world.gd`, `game/server/world_rules.gd`,
`game/server/world_life.gd`, `game/server/limits.gd` and
`game/server/client.gd`, with one real listening `WorldScene` and scripted
clients driven by `game/tests/load_check.gd`. All fixes are in the follow-up
pull request for this piece.

The check starts one real server on a temporary store with accounts on. It
connects scripted clients through the account and request paths, keeps the
views in a lightweight sink that skips only the headless `ClientScene` UI
redraw, and keeps the real server `request`, `rules`, broadcast, save and
disconnect paths in the measured loop. Protocol 19 and every game data file
are untouched.

## Risks checked

| Risk | Status | What was checked | Tests |
| --- | --- | --- | --- |
| 1. Crowd and seat caps | Checked - design question | At peak market hour `town_life` reaches `WorldLife.MAX_CROWD = 6` with `shop_stock = 2`. The seated player cap is `WorldRules.MAX_PLAYERS = 4` with four roles in `game/rpg/characters.json`, so the check connects `MAX_PLAYERS + 2 = 6` scripted clients: the first four enter normally, the extra two get the existing plain `The party is full. Try again later.` line, and the seated/online count and every client's seen crowd never exceed their caps. `MAX_CROWD` is the NPC town-life crowd cap, not the player seat cap; making six players fit would need two new roles and design work, which is out of scope and data files stay unchanged. | `load_check.gd` `_check_peak_crowd`, `_connect_clients`, `_observe_crowd` |
| 2. Simultaneous mixed actions | Checked - pass | All four players walk to work, bank, rest and chest tiles at the same time, then send same-frame mixed actions: work, shop reads and two buys, valid and blocked walks, bank read/deposit/withdraw, rest to full health, say, who, skills, discoveries, board, press, close, interactive chest use, drop/take, fight challenge/answer, trade offer/accept, unknown commands and two-sided trade. Every player stays responsive, unknown commands keep the sequence and inventory, refusals use plain lines, and each player ends with only their own wallet, health, inventory and tile. | `load_check.gd` `_phase_stations`, `_phase_gather_and_trade`, `_check_own_state` |
| 3. Trade, bank and ground ownership | Checked - pass | A completed two-sided trade moves `item-rest` from Rook to Wren with `trade complete`; both views close the trade and only the two owners change inventory. Rook's bank deposit/withdraw returns the item to the owner and leaves the bank empty. Drop/take leaves the ground pile empty and only Fen's inventory changes. | `load_check.gd` `_phase_stations`, `_phase_gather_and_trade` |
| 4. Fight and trade disconnect cleanup | Checked - pass | Half the seated players drop without warning in the same frame: Rook is in an offer with Wren and Ash is in a fight with Fen. Both clear with the documented lines `the trade stopped: a player left` and `the fight ended: Ash left the fight.`; offers, challenges, fights and pending notices are empty, the remaining pair stay online and keep talking, walking and acting, and both dropped clients receive no later view. | `load_check.gd` `_phase_fight_and_disconnect`, `_check_peer_cleared` |
| 5. Gone peer counters | Checked - fixed | Dropped peers cleared sessions, peers, connections, verified peers, idle times, addresses, closed peers, command rate windows, rate notices and gone markers, but per-connection account try counters stayed in `limits.counts` under `peer:<id>:<bucket>` and the last finished hash job kept its peer id and action. Fixed by dropping one peer's per-connection limit keys on disconnect and clearing the finished job fields; account, address and reset keys stay so a new connection cannot reset those limits. | `load_check.gd` `_check_peer_cleared`, `_check_baseline`; `limits.gd` `forget_peer`, `world.gd` `_drop_peer`, `_finish_hash_job` |
| 6. Server loop time under load | Checked - pass | At peak crowd 6 with all four seated players active and store writes on, 64 real server turns each sent one mixed command in round-robin across the four players (16 per player) and called the real world loop, including view build, broadcast and save work; the budget is 50 ms per tick. Final passing run: `ticks=64 commands=64 avg_ms=13.373 p99_ms=24.936 max_ms=24.936 budget_ms=50.0`. Local passing runs ranged 13.0-18.2 ms average and 24.9-48.3 ms max, always under the 50 ms budget. | `load_check.gd` `_measure_load` |
| 7. Baseline and fresh client | Checked - pass | After everyone leaves, sessions, seated peers, connections, verified peers, idle times, command rate windows, rate notices, gone markers, addresses, closed peers, test links, unsaved last-seen entries, hash jobs and finished job fields are empty; no trade offer, queued trade notice, fight, challenge, ground pile, bank item, online player or path remains, and no queued network packets remain. A fresh client with a new peer logs into the saved Wren seat, starts with no trade/fight/rest/ground/refusal, has Wren's saved inventory `item-rest` and wallet 12, then talks, walks and acts; after it leaves the same baseline is checked again. | `load_check.gd` `_phase_baseline_and_fresh`, `_check_baseline` |
| 8. Runtime and CI wiring | Checked - pass | Final passing run took `total_ms=14584` against the 60 s budget; local runs ranged 14.0-16.9 s, mostly PBKDF2 account setup. The check is stable and fast enough to wire as a blocking `Load check` step in `.github/workflows/godot.yml` with a `LOAD OK` marker and a script/engine error grep. No other workflow was changed. | `.github/workflows/godot.yml` `Load check (blocking)` |

## Findings fixed

| ID | Severity | Finding | Fix | Commit or PR |
| --- | --- | --- | --- | --- |
| L-1 | Medium | A dropped connection left per-connection limit buckets `peer:<id>:<bucket>` in `limits.counts` after sessions and rate maps were cleared, and the last finished hash job kept `_job_peer` and `_job_action`. Repeated connect/disconnect churn could keep gone peer entries in memory and the baseline still held them. | Added `limits.forget_peer(peer)` to erase only that peer's per-connection keys while keeping account/address/reset limits, called it from `world._drop_peer`, and cleared `_job_peer`/`_job_action` when a hash job finishes. Added load check assertions that fail if a dropped peer or the baseline leaves either behind. | This PR |
| L-2 | Medium (tests) | No headless check filled every seat with scripted clients, mixed simultaneous actions and trades, dropped half the party mid-trade/mid-fight, measured the live server tick under crowd load, or checked the full baseline and fresh login. | Added `game/tests/load_check.gd` covering all eight risks and wired a blocking `Load check` step into `.github/workflows/godot.yml`. | This PR |

## Verified without a code change

- The party cap and the plain `The party is full. Try again later.` refusal
  already hold; the extra scripted clients are refused without taking a seat.
- Trade completion, bank ownership, ground drop/take, rest finish, shop stock
  and per-player wallets already kept each player's own state separate.
- Disconnect cleanup already ended a trade with `the trade stopped: a player
  left`, ended a fight with `the fight ended: Ash left the fight.`, kept the
  remaining players online and stopped views to the dropped clients.
- The baseline already cleared sessions, offers, fights, challenges, ground,
  bank, paths, connections, rate maps and queued network packets; the fresh
  saved-character login already restored only that character's state.
- The lightweight view sink only skips the headless `ClientScene` UI redraw; the
  server still builds, broadcasts and stores every view, and the measured tick
  includes all of that server work.
- Protocol stays 19. No view field, RPC signature or message shape changed.
  `game/rpg/items.json`, every data file and every other workflow are untouched.

## Design choices for Jermont

- Confirm the player seat cap wording. `WorldLife.MAX_CROWD = 6` is the NPC
  crowd cap; `WorldRules.MAX_PLAYERS = 4` is the real player cap and there are
  four roles. The check connects the seat cap plus two (6 clients: 4 seated,
  2 refused with the plain full-party line). Say if six player seats are truly
  wanted, since that needs two new roles and data changes in a later piece.
- Confirm that after everyone leaves, the four saved characters keep their
  seats, so a brand-new character gets the plain full-party line until a seat
  frees. The fresh client in this check reconnects as the saved Wren character
  and plays with a clean baseline. Say if a new character should be accepted
  when every seat is offline.
- Confirm the tick budget and measurement style: 50 ms per tick, 64 turns at
  peak crowd with all four seated players active and one mixed command per turn
  in round-robin (16 per player) through the real request, view, broadcast,
  save and world-loop paths. Same-frame command bursts are checked for
  correctness in the stations phase, not counted in the per-tick budget.
- Confirm `limits.forget_peer` only drops `peer:<id>:*` buckets on disconnect
  and keeps account/address/reset try limits across connections and restarts.
- Confirm the blocking CI timeout and step order; the load check adds about
  15 seconds locally and has no new flags or environment variables.
