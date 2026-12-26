extends Node
## The one node both ends share. Its script is the same on the server and on the
## client, so the RPC checksum matches and a call reaches the right method.
##
## At connect the client sends a hello with the protocol version this script
## carries. A server with another version refuses the client with OUTDATED_LINE
## instead of failing later on a message whose shape changed. Bump the version
## when a message changes shape. Version 3 adds the server world clock and the
## weather to the handshake and to every view. Version 4 adds the server
## townspeople to every view. Version 5 adds the server town life state: market,
## shop stock, crowd size and the number of people out. Version 6 adds nearby
## talk events, the nearby name list, the town board and refusal lines. Version
## 7 adds per-character `inventory` and the server-owned two-player `trade`
## state, its plain `trade_line` notices and item drop/use changes. Version 8
## adds the fight `ring` state, the `moment` land/block percents and the short
## body-part tell window. Version 9 adds the town training partner, its public
## reading state, clean fight leave and walk-away, and the training refusal lines.
## Version 10 adds the three fight skills: the `progress` and `progress_line`
## state fields, saved skill levels and experience, and one level-up log line.
## Version 11 adds the last four starting moves: ten moves in the table, each
## move's kind, tell, active ticks, block base and plain line, and the four new
## uses: gain ground, guard while giving ground, punish a held guard and work
## only at short reach. Version 12 adds the online two-player fight rules: the
## same tell, percents and result at the same tick to both players, plain
## refusals for a move outside its window, out of reach, out of stamina or out
## of the fight, clear leave and disconnect lines, and saved health after the
## fight. Version 13 adds server-owned ground piles on town tiles: the
## `ground_piles` view field (tile, item id and count only) and the `drop` and
## `take` commands. Ground piles are world state and are not saved with a
## character. Version 16 adds the server-owned town rest spot: the top-level
## `resting`, `health` and `health_max` view fields and the `rest` command.
## Version 17 adds the player's own plain `skills` view fields and the `skills`
## command. Version 18 adds the player's own plain `discoveries` view fields and
## the `discoveries` command. Version 19 adds the player's own plain `wallet`
## and `shop` view fields and the `shop`, `buy` and `sell` commands. Version 22
## adds coins to the server-owned trade: `coins_give` and `coins_want`, plus the
## per-side `preview` weight and coin percents computed before a confirm. Version
## 23 adds the fixed town `shopkeeper` view field, the `talk` command, buy and
## sell `count`, and saved shop stock. Version 24 adds the shop row
## `restock_in` wait field and one plain restock wait line per row. Version 25
## adds the server-owned 3D town actions: the `town_actions` view field, the
## `town_action_radius` view field, the `town_talk`, `town_drink`,
## `town_read_sign`, `town_enter` and `town_leave` commands, and the interior
## room map with the door back to the street.
##
## The server listens on `hello_received` and `message_received`. The client
## listens on `handshake_received`, `view_received` and `login_received`.
## Nothing here decides a rule.

signal hello_received(peer: int, name, version)
signal message_received(peer: int, action, payload, seq)
signal handshake_received(world: Dictionary)
signal view_received(view: Dictionary)
signal login_received(result: Dictionary)

const PROTOCOL_VERSION := 25
const OUTDATED_LINE := "This game is out of date. Update it and try again."
## Largest inbound WebSocket message from a client, in bytes. A command payload
## is also capped at 4096 JSON bytes in world.gd; this leaves room for the RPC
## envelope and stops a claimed huge frame before it allocates.
const MAX_FRAME_BYTES := 8192
## Most queued inbound frames one connection may hold.
const MAX_QUEUED_PACKETS := 64
## Seconds a new connection has to finish the WebSocket handshake.
const HANDSHAKE_TIMEOUT_SECONDS := 5.0

@rpc("any_peer", "call_remote", "reliable")
func hello(name, version) -> void:
	if not multiplayer.is_server():
		return
	hello_received.emit(multiplayer.get_remote_sender_id(), name, version)


@rpc("any_peer", "call_remote", "reliable")
func submit(action, payload, seq) -> void:
	if not multiplayer.is_server():
		return
	message_received.emit(multiplayer.get_remote_sender_id(), action, payload, seq)


## The first answer to a hello: the server world clock and weather.
@rpc("authority", "call_remote", "reliable")
func receive_handshake(world: Dictionary) -> void:
	handshake_received.emit(world)


@rpc("authority", "call_remote", "reliable")
func receive_view(view: Dictionary) -> void:
	view_received.emit(view)


## The answer to a login, a new account, a new character or a seat request.
@rpc("authority", "call_remote", "reliable")
func receive_login(result: Dictionary) -> void:
	login_received.emit(result)
