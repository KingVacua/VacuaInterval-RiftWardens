# Network layer hardening audit

Scope: the server network path under `game/server/net.gd`,
`game/server/client.gd`, `game/server/world.gd`, `game/server/world_rules.gd`
and `game/server/world_trade.gd`, with a real listening WebSocket server and
raw WebSocket clients driven by `game/tests/net_check.gd`. All fixes are in the
follow-up pull request for this piece.

The transport is Godot `WebSocketMultiplayerPeer` with high-level RPC calls
(`hello`, `submit`, `receive_*`), not a hand-written TCP/JSON length-prefix
framing. Raw malformed-frame tests therefore open a real socket to a listening
server and send masked WebSocket bytes directly. Bad-payload, protocol, limit,
isolation and disconnect tests use the server request and peer callbacks in the
same way the existing headless checks do.

## Risks checked

| Risk | Status | What was checked | Tests |
| --- | --- | --- | --- |
| 1. Malformed frames | Checked - fixed | Sent a bad 64-bit length prefix, a frame with payload longer than the max frame, a header claiming a 1 GB length with no body, a zero-length frame, a partial header, a partial body then disconnect, garbage bytes before a header, and invalid UTF-8 text. The server never crashed; the engine closes bad prefix, oversize payload and invalid UTF-8 frames, and the transport bounds stop a huge claimed length from allocating. Found gaps: the server used engine defaults (65535-byte inbound frame, 4096 queued packets, 3 s handshake), and a dropped connection with no player wrote no plain line and left an entry in `_gone_peers`. Fixed with an 8192-byte inbound frame cap, 64 queued packets, a 5 s handshake timeout, one plain `connection closed` event line for a live connection that closes without a player, and `_gone_peers` kept only while a running hash job still belongs to the dropped peer. Memory stayed flat while a 1 GB length was claimed. | `net_check.gd` `_test_malformed_frames` |
| 2. Bad payloads | Checked - fixed | Sent non-JSON text, list, number, empty body, unknown message type, missing action, wrong action/payload/seq types, NaN sequence, a 20 KB command and a payload nested 2000 levels. Every case was refused with one plain line and the connection stayed usable, except for gaps: NaN/INF sequence numbers passed the shape check, a deeply nested payload reached `JSON.stringify` and printed the engine error `JSON structure is too deep. Bailing.`, and an unknown command advanced the player sequence number. Fixed with a finite-number check, a depth-32/type/approximate-size walk before `JSON.stringify` (refusing as `that command is not valid` or `that command is too large`), and restoring the previous sequence on `unknown command` while keeping the existing refusal text. No script error prints in the check log. | `net_check.gd` `_test_bad_payloads` |
| 3. Protocol version | Checked - fixed | A wrong protocol hello gets the existing `This game is out of date. Update it and try again.` line with `ended = true` and is not seated. Found a gap: a client that skipped hello could still send `ping` or game commands, and a wrong-version client could send a command before a good hello. Fixed by recording verified peers on a valid version hello and refusing unverified messages in the real RPC entry `_on_message` with the existing `that command is not valid` line while still counting them against the command rate and flood limits. A later valid hello on the same peer still works, as existing account checks require. Hello messages now also share the documented rate and flood limits under their own counter. | `net_check.gd` `_test_protocol_version` |
| 4. Limits | Checked - fixed | Sent 25 commands in one window: 20 accepted, extras dropped with one `Too many commands. Slow down.` line and the connection stayed open; a 210-command flood closed with one `Too many commands. Connection closed.` line and the server still answered. A 20 KB command was refused with `that command is too large` before any rule ran. A raw client dripped a partial frame one byte at a time; advancing the clock past `SESSION_IDLE_SECONDS` closed its slot and wrote one plain `connection closed` line while a verified active peer stayed open. Found a gap: only logged-in sessions had an idle timeout; an unauthenticated connection or drip had no timeout. Fixed by tracking per-connection last traffic and closing idle connections only after the documented `SESSION_IDLE_SECONDS` (3600 s), using the same clock. The README limits table now documents the frame, handshake and idle limits. | `net_check.gd` `_test_limits_and_oversize`, `_test_idle_drip_does_not_hold_a_slot`, existing `server_check.gd` rate/flood and `account_check.gd` idle session checks |
| 5. Isolation | Checked - pass | A player sending another fight side, owner or `from` field in a fight pick or trade offer got the existing plain refusals (`you move only your own fighter`) or had the extra fields ignored: the offer stayed from the caller, the other inventory did not change, and one player could not accept the other side. With a real account store, one account trying to enter, rename or delete another account's character id got `That character is not yours.` and the other save was unchanged. No server change was needed. | `net_check.gd` `_test_isolation` |
| 6. Disconnect cleanup | Checked - fixed | Dropped the caller during an online two-player fight and during an open trade. No fight object, trade offer or pending notice stayed; the other player was still online, saw the documented `the fight ended: Rook left the fight.` and `the trade stopped: a player left` lines, and could act and trade afterwards. Sessions, connections, seated peers, saved claims, rate counters and idle maps were cleared. Found a gap: every dropped peer stayed in `_gone_peers` when no hash job owned it, so the map grew with closed sockets. Fixed by tracking a gone peer only while its running hash job must be ignored. | `net_check.gd` `_test_disconnect_cleanup`, existing `fight_check.gd` `_test_pvp_drop_ends_fight_and_frees_both` |

## Findings fixed

| ID | Severity | Finding | Fix | Commit or PR |
| --- | --- | --- | --- | --- |
| N-1 | High | A client that skipped the version `hello` could send `ping` and game commands, and a wrong-version client was not blocked from later commands. | Track verified peers on a valid version hello and refuse unverified messages at `_on_message` with the existing bad-command line, still counted by the rate and flood guards. | This PR |
| N-2 | High | An unauthenticated connection, partial frame or one-byte drip had no idle timeout and could hold one of the 64 connection slots until it closed. | Track per-connection last traffic and close connections that send nothing for `SESSION_IDLE_SECONDS` (3600 s), with one plain `connection closed` event line and login ended reply, without touching active sessions. | This PR |
| N-3 | Medium | Deeply nested payloads reached `JSON.stringify` and printed the engine error `JSON structure is too deep. Bailing.`; NaN/INF sequence numbers passed the shape check; unknown commands advanced the player sequence. | Bound command depth (32), value types and approximate UTF-8 size before `JSON.stringify`, require finite sequence numbers, and restore the old sequence on `unknown command`. | This PR |
| N-4 | Medium | The server used engine default WebSocket limits (65535-byte inbound frame, 4096 queued packets), and every dropped peer with no job stayed in `_gone_peers`. | Set inbound frame cap 8192, queued packets 64 and handshake timeout 5 s on the server peer; keep `_gone_peers` only for a running hash job and clear per-peer rate, idle and verified marks on drop. | This PR |
| N-5 | Medium (tests) | No headless check sent malformed WebSocket frames to a real listening server, checked a 1 GB claimed length for flat memory, checked bad JSON shapes and deep nesting, checked skipped hello, checked an idle drip slot, checked built-in isolation with two account characters, or checked disconnect cleanup of fight and trade together. | Added `game/tests/net_check.gd` covering all six risks and wired a blocking `Network check` step into `.github/workflows/godot.yml`. | This PR |

## Verified without a code change

- Isolation already held for fight picks, trade offers and account character
  actions; the new check asserts the existing refusal lines and unchanged state.
- Fight and trade disconnect cleanup already cleared fight objects, offers,
  pending trade notices, claims and sessions for both sides.
- Bad JSON shape and oversize command refusals already used plain lines and never
  reached a rule; the new walk adds depth and finite checks without changing the
  existing lines.
- Protocol stays 19: no view field, RPC signature or message shape changed.
  `game/rpg/items.json`, every world data file, and every workflow other than the
  added `Network check` step are untouched.

## Design choices for Jermont

- Confirm the plain event line `connection closed` for a live connection that
  closes with no seated player, including a malformed frame, drip timeout or
  clean close before login. It joins `player joined`, `player left`,
  `line refused`, `save wrote`, `save failed` and `trade completed` in the event
  log and README.
- Confirm the idle timeout for a connection with no session uses the existing
  `SESSION_IDLE_SECONDS` (3600 s). An idle logged-in session still gets
  `Your session ended. Log in again.`; an idle unauthenticated connection gets
  the login reply `connection closed` and the event line of the same text.
- Confirm `hello` shares the existing command rate and flood limits under a
  separate per-peer counter, with the existing rate and flood lines. A wrong
  version still gets `This game is out of date. Update it and try again.` and a
  skipped hello gets `that command is not valid`.
- Confirm the 8192-byte inbound frame cap and 64 queued packets on the server
  peer. A header that claims a huge length with no body is not allocated and is
  bounded by the connection cap and idle timeout; a frame with payload over the
  cap is closed by the engine. The README limits table now lists both values.
- Confirm the depth-32 limit for command payloads and that a non-finite sequence
  number is refused as `that command is not valid`.
