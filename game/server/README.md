# The world server

The server holds one chapter and one party. It rolls every die, adds every
bonus, decides every pass and fail, and keeps health, items, experience, the
weight table, the trait offers, the skills and the journal. A client draws what
the server sends and asks for what the player wants.

**A character is saved as plain files under one data folder, and every read and
write goes through `game/server/store.gd`; a database later replaces that one
file and nothing else.**

## Start it

```sh
godot --headless --path game res://server/world.tscn --port=7777
```

It prints `WORLD READY 7777` when it listens, and `WORLD DATA <folder>` with the
folder it writes. It starts the chapter when the first player joins.

One server process uses one data folder at a time. The server takes
`server.lock` in the data folder and stops with `the data folder is in use`
when another live process holds it. A lock left by a dead process is taken
over. At start the server copies the saved accounts and characters into
`backups/<time>/` and keeps the newest five backup folders.

At connect the client sends a hello with the protocol version (`net.gd`,
`PROTOCOL_VERSION`, now 26). A client with another version gets
`This game is out of date. Update it and try again.` and goes back to the
login page, instead of failing later on a message whose shape changed. A
current client gets a handshake answer with the server world clock and weather,
and every later view carries the same `world` fields. Every view also names the
player's map in `map`, carries the server `townspeople` and the small
`town_life` state on the town map only, and carries the ground piles on the
player's own map under `ground_piles`.

The server speaks WebSocket. Without TLS it prints `WORLD READY 7777` and takes
plain `ws://` connections, which is fine on a trusted local network. To encrypt
passwords and reset tokens on the wire, give a certificate and a key:

```sh
godot --headless --path game res://server/world.tscn --port=7777 \\
  --tls-cert=/etc/rift/fullchain.pem --tls-key=/etc/rift/privkey.pem
```

Or set `RIFT_TLS_CERT` and `RIFT_TLS_KEY` in the environment. The `RIFT_`
prefix on environment variables stays for existing deployments. With both loaded,
the server prints `WORLD TLS on` and serves `wss://`. If TLS is asked for but
the certificate or the key cannot be loaded, the server stops instead of
falling back to a plain listen.

Mail for password resets uses a small HTTP JSON sender (Resend's shape by
default: `POST https://api.resend.com/emails` with a bearer key and
`{from, to, subject, text}`). Set it from the environment, so the key stays out
of tracked files and out of the process list:

```sh
RIFT_MAIL_KEY=... RIFT_MAIL_FROM='Unacceptable Online <no-reply@example.com>' \\
  godot --headless --path game res://server/world.tscn --port=7777
```

`RIFT_MAIL_URL` points the sender at another service with the same shape.
`--mail-url=`, `--mail-key=` and `--mail-from=` also work. With a key and a from
address the server prints `WORLD MAIL on`; the key is never printed. Without
mail the reset token goes to the server log, as below.

A new account can need an invite code. Set it from the environment, so the code
stays out of the process list:

```sh
RIFT_INVITE=... godot --headless --path game res://server/world.tscn --port=7777
```

`--invite=` also works. With a code set the server prints `WORLD INVITE on` and
a new account without the code is refused. The code is never printed. With no
code, anyone can make an account.

The data folder is `--data=path`. By default it is `server_data/` next to the
`game/` folder, never inside `game/`, and it is in `.gitignore`, so the server
never writes into a tracked folder.

```sh
godot --headless --path game res://server/world.tscn --port=7777 --data=/srv/rift
```

## Join it

```sh
godot --path game -- --connect=127.0.0.1:7777
godot --path game -- --connect=wss://game.example.com:7777
```

A bare `host:port` uses `ws://`. A `wss://` address uses TLS and checks the
server certificate against the system store. `--ca=path` trusts one extra
certificate file, for a server with a self-signed certificate.

The client starts on a login page: email, password, then the character list,
then a new character. A `Forgot password?` button opens a separate reset step:
ask for a token by character name, then type the token and the new password
twice. Password fields are cleared after a successful login or reset. A player who drops out logs in again and picks the same
character: the same skills, weights, traits, items, health and journal come
back, on the same beat.

The town map is `game/world/maps/town.txt` and the wild map is `game/world/maps/wild.txt`; both ends load the map the server names in the view `map` field: run the server with `godot --headless --path game res://server/world.tscn --port=7777` and the client with `godot --path game -- --connect=127.0.0.1:7777`, and the player starts in the town. See The wild map and the gate below.

## The world clock and the weather

The server owns one clock and one weather state for the whole world. Every
player sees the same hour, the same weather and the same street lights. A
client never sets the time and never moves it itself.

The clock starts at day 1, 6:40 and moves one game minute per real second. One
game day takes 1440 real seconds, or 24 real minutes. The minute wraps from
1439 to 0 and the day adds 1. The server advances the clock while it runs and
sends the new state when the minute changes.

Weather is `clear`, `cloud` or `rain`. It changes only at the set hours 0, 6,
12 and 18 on the server clock. The server holds the seed and the step sequence;
a client receives only the current state.

The state has these fields, both in the handshake answer and in every view
under `world`:

| Field | Meaning |
| --- | --- |
| `world.day` | day count, starts at 1 |
| `world.minute` | minute of the day, 0 to 1439 |
| `world.clock` | plain text, for example `day 1, 6:40` |
| `world.weather` | `clear`, `cloud` or `rain` |

Protocol 12 adds the online two-player fight rules: the same tell, percents and result at the same tick to both players, plain refusals for a move outside its window, out of reach, out of stamina or not in the fight, clear leave and disconnect lines, and saved health after the fight. Protocol 13 adds the `ground_piles` view field. Protocol 14 adds the wild creatures: the `creatures` view field, the plain creature fight fields, the `fight_creature` command and the wild creature rules. Protocol 15 adds the creature fight reading fields: the clear or vague tell state, the reading skill level, chance and bonus, and the shown hit and block percents in `fight.creature` and `fight.reading`. Protocol 16 adds the server-owned town rest spot: the top-level `resting`, `health` and `health_max` view fields and the `rest` command. Protocol 17 adds the player's own plain `skills` view fields and the `skills` command. Protocol 18 adds the player's own plain `discoveries` view fields and the `discoveries` command. Protocol 19 adds the player's own plain `wallet` and `shop` view fields and the `shop`, `buy` and `sell` commands. Protocol 23 adds the fixed `shopkeeper` view field and counted buy and sell. Protocol 24 adds the shop row `restock_in` wait field and one plain restock wait line per row.

The client draws the map from that state in palette colours only. The map hour
is day from 06:00 to 17:59, dusk from 18:00 to 20:59 and night from 21:00 to
05:59. Dusk and night add a darker tint and turn the lamp pools on. Cloud adds
a light shade and rain adds a darker shade and rain streaks. When a view has no
valid `world` clock, the client does not invent one: it shows
`Waiting for the world clock from the server.` and waits. A client action that
tries to set the time or the weather is refused with `the server owns the time`.

## The townspeople

The server keeps six townspeople: `townsperson 1` to `townsperson 5` and one new
figure, `training partner`, at home tile 17, 13 next to the marked tile. Its work
tile is 16, 14 and its resting tile is 15, 13, so it stays within one tile of the
marked tile at 16, 13. Each one has a home tile, a work tile and a resting tile on
the town map. The set is fixed
and uses plain ids, with no place names or story. The training partner name
`PLACEHOLDER: Training Partner` in `game/fight/trainer.json` is a placeholder
for Jermont to rename.

The daily plan has set hours 6, 9, 17 and 21. Each one changes the place:

| Hours | Activity | Place |
| --- | --- | --- |
| 0:00 to 5:59 | night | townsperson 1 and 4 out at work tile; the rest resting |
| 6:00 to 8:59 | home | home tile |
| 9:00 to 16:59 | working | work tile |
| 17:00 to 20:59 | home | home tile |
| 21:00 to 23:59 | night | townsperson 1 and 4 out at work tile; the rest resting |

At the start hour 6:40 every townsperson is at its home tile. When the clock
passes a set hour, the server finds a path over walkable tiles to the next
place and moves the person along it at 0.25 real seconds per tile, or 4 tiles
per second. The server owns every position and never lets a person stand on a
blocked tile. The client draws the people with palette colours from the server
tiles only and never moves one itself.

The regular view carries a small `townspeople` list, with no full map:

| Field | Meaning |
| --- | --- |
| `townspeople[].id` | plain id, for example `townsperson 1` |
| `townspeople[].x` | tile x on the town map |
| `townspeople[].y` | tile y on the town map |
| `townspeople[].activity` | `walking`, `working`, `resting`, `home` or `out` |

A view with no `townspeople` data draws none, and the client does not invent
one. A client action that tries to move or place a townsperson
(`move_townsperson`, `set_townsperson`, `place_townsperson`, `set_townspeople`)
is refused with `the server moves the townspeople`. At the night boundary 21:00
most townspeople go to their resting tile and two stay out at their work tile.

## The market, the shop, the crowd and the night

The town lives on the server clock with no player needed. The server owns all of
it and sends only small flags and counts in every regular view under
`town_life`.

| Thing | Hours | Place | State |
| --- | --- | --- | --- |
| Market | open 9:00 to 16:59, closed 17:00 to 8:59 | tile 13, 13 | `market_open` true or false |
| Crowd | gathers only while market is open | market tile 13, 13 | `crowd_size` 0 when closed; 1 at 9:00, grows by 1 every 60 game minutes, max 6 |
| Shop | restocks at 9:00 and 17:00 | tile 27, 13 | `shop_stock` starts at 2; restock adds 4 up to 6; loses 1 every 120 game minutes |
| Night street | 21:00 to 5:59 | existing work and resting tiles | `people_out` drops to 2; townsperson 1 and 4 out, the others resting |

The regular view carries these fields, with no list of clutter:

| Field | Meaning |
| --- | --- |
| `town_life.market_open` | true from 9:00 to 16:59, false otherwise |
| `town_life.shop_stock` | shop stock count, 0 to 6 |
| `town_life.crowd_size` | crowd count at the market place, 0 when closed, up to 6 |
| `town_life.people_out` | count of townspeople not resting, for example 2 at night |

The client draws the market stall, the shop stock and the crowd from those
fields in palette colours only. A view with no valid `town_life` draws none of
it. The server refuses a client action that tries to open or close the market
with `the server opens and closes the market`, to restock the shop with
`the server restocks the shop`, to set the crowd with `the server sets the
crowd`, or to change who is out with `the server sets who is out`. The same shop
stock is used by the player shop commands `shop`, `buy <item>` and `sell <item>`
in the Shop and wallet section below.

## Talk, nearby names and the town board

The client has a plain command line in town. Type `say <text>` to speak,
`who` to list nearby character names, `board` to read the board, and for the
board owner `board add <text>` or `board remove <number>`.

Nearby speech reaches only online players within 4 tiles on the same map. The
distance is the sum of the x and y tile gaps. Players on different maps do not
hear each other and do not appear in each other's `who` list. The speaker always hears their
own line. The server strips every control character and trims the edges of a
line. A blank line is refused with `a line cannot be blank`, and a line over
140 characters is refused with `a line can have at most 140 characters`. The
server sets the sender name from the session; a client cannot sign a line as
another player or as a townsperson.

The line is sent as a one-shot `events` entry only in the view when it happens,
not on clock ticks. A far player or a player on another map gets no speech event. `who` sends
`nearby` with character names only on your own map, in join order, including
you; it holds no account names, no emails and no positions.

The board sits at tile 18, 14 and holds at most 5 plain notices of up to 140
characters each, with control characters stripped. Any player may read it. The
server clears the board at 6:00 each day and keeps the notices at all other
hours. Only the owner character can add or remove a notice. Set the owner when
the server starts with `--owner=<character name>` or `RIFT_OWNER=<character
name>`. With no owner set, the board is read-only. A non-owner add or remove is
refused with `only the owner can add or remove a notice`. A direct action that
tries to set or clear the board is refused with `the server holds the board`.
The board is town-only: on the wild map reading, adding or removing a notice is
refused with `no board here`, and board changes are not sent to players on the
wild map.
The server sends `board` once when it changes or when a player reads it: it
carries `tile` and `notices` in order, with remove numbers counted from 1.

| Field | Meaning |
| --- | --- |
| `events[]` | one-shot speech events in the view sent when a line happens |
| `events[].type` | `say` |
| `events[].from` | sender character name only, set by the server |
| `events[].text` | clean plain text, up to 140 characters |
| `nearby[]` | character names within 4 tiles on the same map, from `who` only |
| `board.tile` | tile of the board, 18, 14 |
| `board.notices[]` | plain notices in add order, at most 5 |
| `refused` | clear refusal line in the reply to the sender only |

## Trade and own items

Each character owns its own item list on the server, and that list is saved
with the character. Every view carries the player's own `inventory[]` in held
order. The client has a plain command line for trade: `trade <name> <item>
[item]` offers one or more items from your own inventory to a nearby player,
`trade accept` and `trade decline` answer an open offer, and `trade change
<item> [item]` replaces your own side with items from your own inventory. The
server also takes `drop` (or `drop_item`) with `item` and optional `count` to
drop held items on the current tile, and `take` with `item` and optional
`count` to pick up ground piles there; the existing `use_item` uses an item from
your own inventory.

A trade is between two online players within 4 tiles on the same map (sum of
the x and y tile gaps). The offerer must hold every item they name. The server
checks counts and refuses with `you do not have that item` when they do not. A
missing or offline target gives `no such player`, and a target beyond 4 tiles or
on another map gives `that player is too far away`.

The other player sees the open offer with `from`, `to`, `give` and `want`.
Either side may change their own side; a change clears both accepts and marks
the offer changed. Both sides get `one side changed the trade` and must accept
again. An accept or decline without a clear yes or no says `say accept or
decline`. An accept, decline or change with no open offer says `that trade is
not open`.

The offer is open for 30 seconds. When both sides have accepted the same offer,
the server moves the items in one step and sends `trade complete` to both. A
trade moves each listed item one-for-one, so the total count of each item across
both inventories stays the same; it never duplicates or loses an item. Each
accept records the exact inventory and coins that side accepted. If either
side's inventory or coins change after that acceptance, the trade is refused
with `trade refused: your side changed after you accepted` and nothing moves.
Coins are checked against the player's real wallet at the moment of the swap.
A finished offer is applied once; applying the same offer again gives `trade
refused: that offer was already applied`. A second open offer that touches the
same item gives `trade refused: that item is already in another trade`. A
player who dies or is jailed during an offer closes it with `trade refused: a
player died` or `trade refused: a player was jailed`, and nothing moves.
If a player declines, walks out of range, goes offline, drops or uses an item,
or the 30 second limit passes, the offer closes and nothing moves. Both online
sides get a plain line: `trade declined`, `the trade stopped: too far away`,
`the trade stopped: a player left`, `the trade stopped: inventory changed`, or
`that trade expired`. The server holds the inventories and trades; a direct
item or trade set action is refused with `the server holds the items`. Every
completed trade writes one server log line with both names, both sides, the
time and `trade completed`. Every refused trade writes one `trade refused` log
line with both names, both sides, the time and the reason. Neither line holds a
password or a session key. This hardening changes no wire field or shape, so
the protocol stays 22.

| Field | Meaning |
| --- | --- |
| `inventory[]` | the player's own item ids in held order, with repeats as counts |
| `trade.id` | server trade id |
| `trade.from` | offerer character name |
| `trade.to` | other character name |
| `trade.give[]` | item ids the offerer gives |
| `trade.want[]` | item ids the other player gives |
| `trade.from_accepted` | true after the offerer accepts the current offer |
| `trade.to_accepted` | true after the other player accepts the current offer |
| `trade.changed` | true after either side changed the offer; both accepts cleared |
| `trade.remaining` | seconds left before the 30 second limit |
| `trade.open` | true while the offer is open |
| `trade_line` | plain notice sent to both sides when a trade opens, changes, closes or ends |
| `refused` | clear refusal line in the reply to the sender only |

## Bank and safe items

Each character owns a bank list on the server. It is saved with the character
beside `inventory` under `bank`, and it comes back after a reconnect, a relog
and a server restart. The bank spot is at tile 18, 13 (road, two tiles east of
the marked chapter tile 16, 13 and above the board). The tile is `BANK_TILE` in
`game/server/world_bank.gd`; Jermont can move the bank by changing that one
line. The bank can be used within 4 tiles of its tile (the sum of the x and y
gaps), the same reach as trade.

The town command line takes `bank` to list the bank, `bank deposit <item>` and
`bank deposit <item> <count>` to move items from your own inventory into your
bank, and `bank withdraw <item>` and `bank withdraw <item> <count>` to move them
back. A missing count means 1. The list uses the existing view `line` field:
`bank: empty`, or for example `bank: item-might x2, item-rest x1`. A deposit or
withdraw also puts a short plain line in `line`. No new view field was needed
for the bank.

Refusals are plain and go only to the sender: `no bank here` when the character
is more than 4 tiles from the bank, `you do not have that item` when the
inventory lacks the item or enough copies, `the bank does not have that item`
when the bank lacks it, and `not a number` when the count is not a positive
whole number.

Banked items count as not held. They cannot be traded, used, dropped or carried
into a fight, and a fight cannot touch the bank. The total of each item across
inventory plus bank stays the same through every deposit, withdraw and refused
command; only server rules can change it. Another player cannot read or change
your bank, and a direct action that tries to set or clear a bank is refused
with `the server holds the items`. A deposit or withdraw that changes your
inventory closes any open trade with the same `the trade stopped: inventory
changed` line as a drop or use.

| Field | Meaning |
| --- | --- |
| `bank[]` (saved) | the character's bank item ids in saved order, with repeats as counts; not a new view field |
| `line` | plain bank list or short deposit/withdraw line in the view |
| `refused` | one of the four plain bank refusal lines, to the sender only |

## Ground items

Ground piles are server-owned world state on the town and wild maps, and each
pile belongs to one map. Each pile holds one existing item id and a whole
count. A tile holds at most `MAX_PILES_PER_TILE`
(8) piles; this named constant is in `game/server/world_ground.gd`. Two piles
of the same item on the same tile merge into one pile; different items on one
tile stay separate piles. Ground piles last while the server runs, are not tied
to a character and are not saved with any character or across a restart. Any
player on that tile can take them.

The town command line takes `drop <item> [count]` and `take <item> [count]`. A
missing count means 1. `drop` removes the count from the player's held inventory
(never from the bank; banked items stay untouchable) and puts the items on the
player's current tile. `take` picks up from a pile on the player's own tile
(same tile only, not reach) into held inventory, up to the count asked or the
pile count. A held character can carry at most `MAX_HELD_ITEMS` (20) item
copies; the game had no earlier held count limit, so this named limit in
`game/server/world_ground.gd` is the `no room` rule. Banked items are not held
and do not count.

Refusals are plain and go only to the sender: `you do not have that item` when
dropping an item the player does not hold (including a banked item), `not a
number` for a count that is not a positive whole number, `nothing here to take`
when no such item is on the player's tile, `the tile is full` when the tile
already has 8 piles of other items, `no room` when the held count limit leaves
no space for the take, and the existing `you are already in a fight` during an
open fight. A refused drop or take, a disconnect, a logout or a fight changes
no pile, held item or bank. A successful drop or take closes any open trade
with the same `the trade stopped: inventory changed` line as other inventory
changes. Every transfer moves items one-for-one, so held plus bank plus ground
stays exact unless another player takes or leaves something.

The server view carries the piles in a new field `ground_piles[]`, one entry
per pile on the player's own map with `x`, `y`, `item` and `count` only (no
owner or character name). Because this view field is truly needed for the
client to see piles, the protocol version became 13; it is 16 with the rest spot fields,
17 with the skills fields, 18 with the discoveries fields and 19 with the shop and wallet fields. The client draws a small
marker for each pile it receives and never invents one. A pile on the town map
and a pile on the wild map are separate even when they use the same tile
coordinates; drop and take only touch the player's own map tile.

| Field | Meaning |
| --- | --- |
| `ground_piles[]` | every ground pile on the player's own map: `x` and `y` tile, item id and count only |
| `line` | plain drop/take line in the view, for example `you drop item-might x2` or `you take item-might x2` |
| `refused` | one of the plain ground refusal lines, to the sender only |

## Work spot

The town has one server-owned work spot at tile 26, 13 (pavement, one tile west
of the shop at 27, 13). The tile is `WORK_TILE` in `game/server/world_work.gd`;
Jermont can move the work spot by changing that one line. A character can work
within 4 tiles of it (the sum of the x and y gaps), the same reach as trade.

At the work spot, the town command line takes `work`. One `work` does one act:
the server picks the existing `repair` skill from `game/rpg/skills.json`, records
one skill use through the same use and cap rules as chapters and fights, and
puts a plain line in the existing view `line` field, for example
`you work for a while: PLACEHOLDER: Repair use +1`. The skill ids and names are
unchanged. Over the hourly or daily cap from `game/server/skill_caps.gd`, the
act still takes its short wait, earns no use, takes nothing away, and shows the
existing line `No skill gain for now. The cap is reached.` Work counts toward the
same rolling cap times as fight acts and chapter acts, and fight acts count
toward the work cap.

One work act takes a short wait before the next one: `WORK_COOLDOWN_SECONDS`
(3.0 seconds on the server clock). Work again before the wait ends is refused
with `you need to wait before working again`; work away from the work spot is
refused with `no work here`. Both refusals add nothing. The work state is saved
with the character under `work` as `{"last": server seconds}`, and the skill use
and cap times are saved as usual, so all of it survives reconnect, relog and
restart. Direct actions that try to set or clear the work state are refused with
`the server rolls and keeps every number`. No new view field was needed for the
work spot. Item ids and item definitions are unchanged.

| Field | Meaning |
| --- | --- |
| `work` (saved) | `{"last": server seconds}` on the character save beside `bank` and `inventory`; not a new view field |
| `line` | plain work line or the existing cap line in the view |
| `refused` | `no work here` or `you need to wait before working again`, to the sender only |

## Rest spot

The town has one server-owned rest spot at tile 14, 14, a free road tile
beside the home start area and two tiles from the market. The town map marks
it with a plain `# rest: 14 14` header read by `game/world/map.gd`; the server
constant is `REST_TILE` in `game/server/world_rest.gd`. Jermont can move the
spot by changing that line and the two `REST_TILE` constants together; a
headless drift test fails if the map header, server constant and client
constant differ.

On that tile the town command line takes `rest`, which starts and stays
resting while the player stands there. Recovery is driven by one small file,
`game/world/rest.json`, with placeholder numbers Jermont can tune:
`health_per_tick` 1, `seconds_per_tick` 1.0 and `plain_server_timer` true.
Each plain server timer tick raises health by `health_per_tick` up to full
health and shows a plain `line` such as `you rest: health +1, now 5 of 10`;
reaching full health ends rest on its own with
`you finish resting: health 10 of 10`. Health changes go through the existing
saved-character party `health` path, and a rest tick saves the seated
characters, so a relog or restart keeps recovered health. Resting and the tick
accumulator are not saved, and the server stays the only owner of health.
Rest grants no skill or experience, never moves the player and never protects
the player from a fight challenge.

Any other command, a move, a trade, a bank action, a work action, a ground
action, a gate move, a fight start, a challenge received, a disconnect or a
stop ends rest at once with no recovery for the interrupted tick. Refusals
are plain and never change health: `no rest here` away from the tile or on
wild, `you are already at full health`, `the fight is open`, `you are
trading`, `you are banking`, `you are working` and `the chapter is open`.
The view carries plain top-level `resting`, `health` and `health_max` fields,
so these fields were added at protocol 16; current protocol is 19 with the shop and wallet fields. The client draws a small palette bed marker on the
rest tile like the bank and work markers and shows `rest spot: type rest`
within one tile; the status line shows `Health: X of Y.` and `Resting.`.
Headless checks cover full recovery by ticks, every listed interrupt with no
interrupted tick gain, every refusal and the wild refusal, relog and restart
health persistence, no skill gain, a challenge while resting, and the tile
drift check.

## Skills view

The server owns a plain `skills` command for the viewing player's own growth. It works in town and wild and prints one short line per chapter skill (`game/rpg/skills.json`) and fight skill (`game/progress/skills.json`): plain name, current level and plain number to the next level, plus saved experience and experience needed for fight skills. Experience is shown as `Experience: X to spend, Y in total.` from the saved party fields. A new character gets `Nothing has risen yet.` and the skills every new character can use. When the shared hourly or daily cap in `game/server/skill_caps.gd` is reached, the existing `No skill gain for now. The cap is reached.` line is added. All values come from the existing skill, progress and cap code through `game/server/world_skills.gd`; no level or experience math is copied. During an open fight round that waits for a move pick the command is refused with `pick your moves first`. It ends rest at once like any other command, with no interrupted tick gain. No `sheet` command was added.

Every view carries one top-level `skills` object for the viewing player only: `nothing_risen`, `cap_reached`, `cap_line`, `experience` (`name`, `to_spend`, `total`, `line`), `rows` (one per skill with `name`, `kind`, `level`, `to_next`, `progress_text`, `line`, and for fight skills `experience` and `experience_needed`), `lines` and `text`. It never includes another player's skills, seeds, raw saved fields or skill use counts. The `skills` command uses this same data for its line, and the client sheet draws the lines from the fields; these fields made protocol 17 and current protocol is 19 with the shop and wallet fields. Headless tests in `game/tests/world_check.gd` and `game/tests/account_check.gd` cover the new-character line, matching saved values after relog and restart, caps and reset, fight pick block, wild use, rest rule, isolation and matching output.

## Discoveries

The server keeps each character's own wild creature discoveries. A character
records a kind once as `seen` when it first starts a real fight with that kind
and once as `beaten` when it first wins against it. The saved character
dictionary keeps them under `discoveries` as `{kind_id: {seen, beaten, reward}}`
beside `progress_skills`, so relog and a server restart keep them and two
characters never share them. A refused fight start, a repeated meet or a
repeated win records nothing and gives no reward.

All reward numbers live in `game/progress/discoveries.json` and nowhere else:
`reward_skill` (an existing fight skill id, placeholder `enduring`),
`first_seen_reward`, `first_win_reward` and `reward_cap` (`0` means no cap). The
rule is in `game/progress/discoveries.gd` and the plain view in
`game/server/world_discoveries.gd`. The reward goes through the existing
`progress/skills.gd` fight skill experience path only, once on the first meet
and once on the first win per kind. Each first event also writes one plain
grant line with reason `creature discovery`.

The `discoveries` command works in town and wild and prints one plain line per
discovered kind (`PLACEHOLDER: Wild Creature 1: met and beaten.`, `met.` or
`beaten.`) and one line for what is still unknown (`Still unknown: ...` or
`Still unknown: none.`). During a fight round that waits for a move pick it is
refused with `pick your moves first`; it follows the rest rule like any other
command. Direct actions that try to set or clear discoveries are refused with
`the server rolls and keeps every number`. Every view carries a top-level
`discoveries` object for the viewing player only (`rows`, `unknown`, `lines`
and `text`); another player's discoveries never appear in it. These fields make
protocol 18. Headless tests in `game/tests/world_check.gd` and
`game/tests/account_check.gd` cover placeholder numbers from the json and tuned
config values, first meet and first win recorded once, a second win adding
nothing, relog and restart persistence, two characters staying separate, view
isolation, the client command and the fight pick refusal.

## Shop and wallet

The town shop stands at the existing shop tile 27, 13 and uses the shop stock
the server already keeps in `game/server/world_life.gd` (`shop_stock`, restocked
at 9:00 and 17:00, drained every 120 game minutes, capped at `SHOP_MAX` 6 and
starting at `START_STOCK` 2). The new data file `game/world/shop.json` holds the
placeholder currency name `PLACEHOLDER: Coin`, the placeholder starting wallet
12 and placeholder buy and sell prices for the existing item ids `item-might`,
`item-wits` and `item-rest`, with a plain `PLACEHOLDER:` note line. Jermont can
tune all of those names and numbers in that one file with no code change; item
ids and item definitions are unchanged.

Each character owns one wallet amount on the server, saved top-level on the
character under `wallet` beside `inventory` and `bank`. It is never inside
`party.characters`, never set by a client and never shown to another player. A
new character or old save with no wallet starts with `starting_wallet`; a
negative or malformed saved wallet loads at 0, so a damaged save never makes
money or a negative wallet. Relog and server restart keep the wallet and held
items. The shop stock is world state like the rest of town life: a relog keeps
the server stock and a server restart resets it to `START_STOCK`. Wallet, stock
and held items stay at or above zero; the server clamps stock views and actions
to 0 through `SHOP_MAX`. If `shop.json` is missing or invalid, the server stops
at start with a plain shop config error. Direct client actions that try to set
a wallet, price or stock are refused with `the server owns the wallet` or `the
server restocks the shop`, and extra payload keys on `shop`, `buy` or `sell`
are refused with `the server rolls and keeps every number`.

Within 4 tiles of the shop tile in town (the sum of the x and y gaps, the same
reach as trade), the town command line takes `shop`, `talk shopkeeper`, `buy <item> [count]` and
`sell <item> [count]`. `shop` prints plain lines for the wallet amount with the currency
name, the shop stock count and each configured item's buy and sell price.
`buy <item> [count]` takes the requested count when the character can pay and
the shop has that much stock, lowers the stock by the count and adds the items
to held items. `sell <item> [count]` takes the requested count of carried
items, pays the sell price for each and raises the stock up to `SHOP_MAX`;
at the cap it still pays and takes the item. The server refuses with plain
lines: `not near the shop`, `not enough money`, `shop has none in stock`, `the shop
has only N of that`, `you do not carry that`, `unknown item`, and the same busy or fight lines other town
commands use (`the chapter is open`, `you are trading`, `you are banking`, `you
are working`, `the fight is open`). A refusal changes no money, item or stock
and writes no grant line. Two players who act on the last stock item in the
same tick cannot both get it: only the first buy succeeds, and the second is
refused with `shop has none in stock`. A buy that asks for more than the shop has
gets `the shop has only N of that`; a buy whose total price is above the wallet
gets `not enough money`; selling an item the player does not carry gets `you do
not carry that`. Selling one player's copy never removes
the carried party item while another player still holds it.

The server loads the config and builds the plain view in
`game/server/world_shop.gd`, and `game/server/world_rules.gd` owns the commands.
The restock table in `game/tables/shop_restock.json` holds, for each item the
shop sells, how many units come back and how many seconds between restocks,
plus the stock cap. It ships with these default values: `item-might` 1 unit /
60 s, `item-wits` 1 unit / 90 s, `item-rest` 1 unit / 120 s, and cap 6. Each
item refills at its own period. A backwards clock jump gives no stock and
keeps the last known good time. At the cap no stock is added and no line is
sent. Restock runs on a shop read or trade, driven by an injected clock
function on `WorldRules.shop_clock`; there is no timer and no wall clock read
in the shop logic. Each item refill writes one short plain line `shop restocked
<item> x<units>` to the server log and sends the same world say line once to
each online player within 4 tiles of the shop tile in town; other players get
no restock announcement. `shop_state.json` is written only when the stock
count actually changes, is included in store backup and half-file recovery,
and a half-written file loads the last good copy without a crash or doubled
stock.
Every view carries a top-level `wallet` amount and a top-level `shop` object
(`currency`, `wallet`, `stock`, `max_stock`, `rows`, `lines` and `text`) for the
viewing player only; another player's wallet and shop command text never appear
in a view. Each shop row also carries `restock_in` (whole seconds until the next
restock of that item, 0 when the item is at the cap or has no restock row) and
`restock_line` (for example `item-might: back in 35 s.`, `item-might: at cap.`
when the stock is full, or `item-might: full.` when nothing can come back), and
both wait lines are also in `lines` and `text`. The wait comes from the same
server clock, table and restock state as the refill, so the view never drifts
from the refill. On town the view also carries the fixed `shopkeeper` object
(id, name, x, y, activity, greeting and text) at tile 27, 12; `talk shopkeeper`
shows the greeting and the list of what the shop sells from `shop.json` and
changes nothing. The shop stock is saved in `shop_state.json` and survives a
restart. These fields make protocol 19, the shopkeeper and counted buy/sell
change made protocol 23, and the restock wait row fields made protocol 24. Each
wallet change writes one plain
grant line with the old and new wallet amount and reason `shop`; buy and sell
item changes use the ordinary inventory grant lines. The client command line
takes `shop`, `talk shopkeeper`, `buy <item> [count]` and `sell <item> [count]`,
and bad arguments are refused with `Use shop.`, `Use talk shopkeeper.` or
`Use buy <item> or sell <item>.`. The client draws a plain shop stall mark on
tile 27, 13 and the fixed server shopkeeper in the same palette
style as the bank, work and rest marks. `SHOP_TILE` in
`game/world/town_view.gd` matches the server shop tile in
`game/server/world_life.gd`, and a headless drift test fails if they differ.
Within 4 tiles of the shop tile on town, with no server line showing, the town
line shows `shop: type shop to buy or sell`; it does not show out of range or
on wild. The client also shows a plain `Wallet: N <currency>. Shop stock: N of
M.` line for the viewing player only, built from the existing `wallet` and
`shop` view fields; it never shows another player's wallet and keeps the
placeholder currency name plain.

Headless tests in
`game/tests/world_check.gd` and `game/tests/account_check.gd` cover placeholder
values from `shop.json`, config validation and start refusal, tuned config
values, buying, selling up to `SHOP_MAX`, refusals leaving money, items and
stock unchanged with no grant line, busy and fight refusals, direct action and
extra payload refusals, wallet and stock bounds, a negative saved wallet loading
at 0, the last-item two-player race, multi-player carried party items, relog and
restart behavior, another player's wallet never appearing in a view or client
line, the shop marker and 4-tile hint in range and out of range, grant log
lines and the client commands.

## Grant log

Each time the server changes a character's skills (chapter skill uses and
levels), skill progress (fight skill level and experience), experience, items
(inventory, bank or chapter items), wallet, health, traits, chapter position or
map and tile position, it appends one plain line to `grants.log` in the server
data folder through `game/server/store.gd`. Each line has the server time, the
character name, what changed with old and new values or amount, and the reason,
for example `2026-12-18 ... grant Mara: health 5 to 7 (+2); reason: rest tick`.
Reasons include `fight win`, `fight loss`, `creature drop`, `rest tick`, `trade`,
`work`, `bank`, `shop`, `drop`, `take`, `item use`, `chapter choice`, `chapter check`,
`chapter advance`, `chapter act`, `chapter raise`, `gate` and `walk`. A new
character or seat writes one `join` line with role, position and health.

The log is append-only and owner-only, rolls over to `grants.log.1` at 256 KiB,
and is never sent to clients; the grant log itself changed no view field or
protocol version (protocol is 19 with the shop and wallet fields). Refusals, no-op
actions, repeated messages, lost connections and a client claiming state write
nothing. Logging never changes a game result. A character's previous state is
compared before and after each accepted action and each server tick, so a
granted change writes exactly one line and a no-op writes none. A first meet
with a wild creature kind writes one plain line with reason `creature
discovery` and so does a first win.

## The town

A player joins the town at a free start tile next to the marked tile. Click the
ground and the client sends `walk` with the tile under the cursor. The server
checks the tile, finds the path and moves the character one tile a step. Every
client in the map gets every position. Press E on the marked tile and the
chapter page opens for that player; `close` goes back to the town. A door says
which door it is.

The client shows the bank tile at 18, 13 with a small strongbox mark, the work
spot tile at 26, 13 with a small workbench mark, the rest spot tile at 14, 14
with a small bed mark and the shop tile at 27, 13 with a small stall mark in
the palette style of the market. The client constants `BANK_TILE`, `WORK_TILE`,
`REST_TILE` and `SHOP_TILE` in `game/world/town_view.gd` match the server
constants and the town map rest header, and a headless test fails if they
drift. Near any spot, when no other town line is showing, the client shows a
short hint (`bank: type bank to see your bank`, `work spot: type work`,
`rest spot: type rest`, or within 4 tiles of the shop `shop: type shop to buy
or sell`) in the existing town line. The hint and markers are client-side only;
they never replace chapter text, fight lines, challenge lines or server lines,
and add no new server message beyond the server's protocol 19 view fields. The
tiles stay walkable.

## The wild map and the gate

The server loads two maps: `town` from `game/world/maps/town.txt` and `wild`
from `game/world/maps/wild.txt`. Both use the same plain tile format and the
same existing tile set; the wild map is 24 by 18 tiles and uses only grass,
ground and water, so no new tile types were added. Its `# gate: 11 0` header
names the top edge dirt gate tile, and the town map's `# gate: 19 29` header
names the free bottom edge grass gate tile. `game/world/map.gd` reads both
headers, and the client draws the gate tile in the palette as a wooden frame
with a dark opening.

Stepping onto the town gate tile (`19, 29`) uses the existing walk step and
moves the player to the wild map on its gate entry tile (`11, 0`), clears the
path and puts `you leave town through the gate` in the view `line`. Stepping
onto the wild gate tile (`11, 0`) moves the player back to the town gate tile
(`19, 29`), clears the path and shows `you come back into town`. A player in a
fight ends the fight by the existing rules before any gate move. A refused or
blocked walk, an open chapter page or a stop before the gate changes no map,
tile or path.

The safe town rules stay in the town only. On the wild map the bank, work and
rest commands are refused with `no bank here`, `no work here` and `no rest
here`, the town board with `no board here`, the market with its existing server-owned refusal and the
shop commands `shop`, `buy` and `sell` with `not near the shop`, the training
partner with `no one here to train with`, and chapter actions with `no chapter
here`. The wild view sends
empty `townspeople` and `town_life`, and a negative town mark; the client
draws bank, work and rest markers and their hints on the town map only. Players on different maps do not appear
in each other's `players_at` or `who`, do not hear each other's `say`, cannot
trade (the existing `that player is too far away`) and cannot challenge each
other to a fight (`too far to fight`). Ground piles belong to one map and the
view carries only the player's own map piles. The saved character keeps its
map under the field `map` beside `x` and `y`, so a reconnect or restart puts
the character back on the same map and tile. The wild creature list adds the `creatures` view field, and protocol is now 19 with the shop and wallet fields. No earlier view
field was needed because the existing `map` field names the player's map.

Wild creatures: the wild map has two creature kinds in `game/world/creatures.json`, both placeholders for Jermont to rename and tune. The first kind has id `wild creature 1`, name `PLACEHOLDER: Wild Creature 1`, description `PLACEHOLDER: First wild creature description. Replace this line with the creature text from Canon.`, a mix of press, hold and give-ground intents with clear tells (`it presses forward`, `it holds its ground`, `it gives ground`) and vague tell (`it moves to strike`), drop `item-might` count 1 and numbers health 6, wind-up 4, active 3, recovery 4, damage 1 to 2, colour `cipher`, respawn 45 seconds. The second kind has id `wild creature 2`, name `PLACEHOLDER: Wild Creature 2`, description `PLACEHOLDER: Second wild creature description. Replace this line with the creature text from Canon.`, a tell family that leans on give ground: clear tells `it steps back` and `it slips away` (give ground, beaten by hold) plus `it braces low` (hold, beaten by press), its own vague tell `it watches and shifts`, drop `item-wits` count 1 and numbers health 8, wind-up 5, active 3, recovery 5, damage 2 to 3, colour `weaver`, respawn 60 seconds. Every tell of both kinds still follows press beats hold, hold beats give ground, give ground beats press, and the right answers for the second kind differ from the first. Jermont owns these names and tune numbers and can change them in that one file. The reading rules live in `game/fight/reading.json` and are also placeholders for Jermont: the existing `Guarding` skill governs reading, with clear chance 20% at level 1, +2% per level capped at 100% (always clear from level 41), and reading bonus +0 at level 1, +1 per level capped at +10 (reached at level 11). Spawns are fixed `# creature: <kind id> x y` lines in `game/world/maps/wild.txt` only, one per spawn; a legacy `# creature: x y` line defaults to the first kind. `game/world/map.gd` reads them and reports blocked, out-of-bounds or non-wild-map spawns. No creature is on town or on a gate. The server keeps creatures only in memory: a defeated creature waits for its own respawn delay (45 or 60 seconds by kind) and returns at full health, and a restart puts every spawn back. The view field `creatures` lists the living creatures on the player's own map with plain fields (id, kind, name, colour, x, y, health, health_max and the visible timing and damage numbers) and is empty on town; `kind` and `name` name the kind in plain words. The client draws each wild creature as a simple palette-coloured mark with a small health bar and uses the existing fight display, with no new art texture. The plain command `fight creature` starts a fight on the player's own or an adjacent wild tile and sends `fight_creature`; `start_fight` with target `creature` or a kind id works too. Plain refusals are `no creature here`, `the chapter is open`, `you are trading`, `you are banking`, `you are working`, `you are already in a fight`, `that fight is over`, `the creature is already in a fight`, and `the server rolls and keeps every number` for any client-sent number. Each round the server picks one intent from its small fixed set using its own seeded stream before the player chooses. After the intent is fixed, the server snapshots the player's Guarding level and rolls on a separate reading stream to decide whether the tell is clear or vague; the shown tell is in `fight.tells.right` and `fight.creature.tell`, with `tell_state` clear or vague and `tell_clear`. A vague tell never changes the intent, the rolls or the outcome, and the player picks one of the ten existing moves (`fight_move` with `table:m1` to `table:m10`, or `fight_pick` with the move id). The reading bonus comes from Guarding alone, never from whether the tell was clear or vague, and is included in both the shown and applied hit and block percents; the shown percent is always the same number the locked round applies. Every move shows the percent to land and the percent to block from the shared percent path, and both sides resolve through the shared table active path; press beats hold, hold beats ground, ground beats press. The creature never reads the player's pick. `fight_tick` is a no-op in a creature fight because each pick resolves its whole round. `fight.creature` carries id, name, colour, health, health_max, windup, active, recovery, damage_min, damage_max, round, tell, tell_state, tell_clear, intent (actual only when the tell is clear, unknown when vague, empty when finished), reading_skill, reading_level, reading_chance, reading_bonus, shown_hit, shown_block and awaiting_pick; `fight.reading` carries the same plain reading fields (skill, level, chance, bonus, tell, tell_state, tell_clear, shown_hit, shown_block). These view fields were added at protocol 15; current protocol is 19 with the shop and wallet fields. The client fight display shows the creature, the tell and whether it is clear or vague, the shown land and block percents and the reading fields. A win shows `you win the fight`, commits earned fight-skill experience through the existing Progress and Caps path, marks the creature defeated for respawn, and drops its item on its tile through ground piles if the tile has room. A loss shows `you lose the fight and return to your last safe tile`, ends the fight, restores full health and stands the player on the last safe town tile; held items, banked items and skills are never deleted. Leaving, walking away or stopping ends an unfinished fight with the existing line and the creature stays alive. Creatures never talk, trade or bank, stay on wild, never cross the gate, and players on town never see them. The headless checks cover spawn and respawn, a full win with skill gain and drop, a full loss with safe return and no item or skill loss, town refusal, gate isolation, tells before each pick, the shared math path, reading clear and vague tells by Guarding level, shown percents matching applied percents across seeds, a vague tell never changing the round result, skill gain raising later reading chance, the player never changing the chosen creature intent, and a restart that restores creatures while keeping saved characters.

Fight: stand within one tile of the training partner and press F to fight it in the side-view fight scene (E still opens the chapter). The online two-player fight is owned by the server from start to finish. The server owns the clock, wind-up, active and recovery windows, health, stamina, the ten starting moves in `game/fight/moves.json`, and the percent to land and the percent to block. The client only sends its own pick, move, ring choice, press or tick and draws what the server sends. A move outside its window, out of reach, out of stamina or from a player not in the fight changes nothing and gets a plain refusal line: `no window`, `out of reach`, `not enough stamina` or `that fight is over`. A client-sent percent, result or health is refused with `the server rolls and keeps every number`. The tell (`HEAD`, `BODY` or `LEGS`), the shown percents and the result come from the same server state and go to both players at the same tick; the same inputs replay to the same fight. A two-player fight starts only when both players agree: one sends `fight_challenge`, the other accepts with `fight_answer`, and both must be within fighting reach (four tiles, the same as talk and trade). In town the client command line takes `fight <name>` to challenge a nearby player, and `fight accept` or `fight decline` to answer an open challenge. The client shows the open challenge in the town line. A challenge outside reach is refused with `too far to fight`; a player already in a fight gets `you are already in a fight`; a challenge to a player already in a fight gets `the other fighter is already in a fight`. On accept the server starts the fight and both clients switch to the fight view. On a finished fight the server sends the same plain `result_line` to both players; when either player closes the finished fight (`fight_close` or the Leave fight button), both return to their town tiles together with that result line, the fight state is cleared, and no tile, inventory or chapter place changes. Walking away (`walk` or `stop`), leaving (`fight_close`, `fight_leave`, `leave_fight`, `walk_away`) or any connection loss ends an unfinished two-player fight for both players. A connection loss is a disconnect, a logout, an idle session end or a connection closed by the flood limit. The server clears the fight state for both players, gives the remaining player one clear line (`the fight ended: <name> left the fight.` or `the fight ended: <name> walked away`), and gives no skill gain, cap use or health change from the unfinished fight to either side. Both characters return to the town able to move, talk, trade and start a new fight, and a later challenge to or from either player works. The client closes the fight view on that server line and returns to the town view. When a two-player fight finishes normally, each player's health from the result is written to the character party under `health` and saved with the rest of the character, and the fight-skill gains are saved as before, so the next fight starts from that saved health and no progress is lost. A disconnect, logout, flood close, server stop or crash mid-fight saves the character as it was before the fight: no fight state, partial skill gain, cap use or health change is saved, and after a restart both characters load clean and can play normally. No new protocol message or field is needed for this cleanup. A player who is not next to the training partner is refused with `no one here to train with`; a player already in a fight is refused with `you are already in a fight`; an action on a fight that already ended is refused with `that fight is over`. The fight ends when the player leaves at any time (`fight_close`, `fight_leave`, `leave_fight`, `walk_away`, or the Back/Leave fight button), walks away (`walk` or `stop`), beats the partner, or is beaten. No item is dropped or lost, and both sides return to the town with the same character state. The fight state is not saved; the character is saved. For two players, start one server with `godot --headless --path game res://server/world.tscn --port=7777` and two clients with `godot --path game -- --connect=127.0.0.1:7777`. A player challenges the other by player name or character id (`fight_challenge` with `target`); the other accepts or declines (`fight_answer` with `accept`). Both must be in the same place and within fighting distance (four tiles, the same as talk and trade), or the server says `too far to fight`. When both accept, the server owns both sides of one fight; each client sends only its own pick, parts for its own move, its own ring choice, its own timed press and its own ticks. A player who sends a pick for the other side is refused with `you move only your own fighter`. If a player makes no pick inside his pick window, the server takes his cheapest available category move and writes `no pick, so the fight took the quickest option` in the log.

Fight skills: three skills live in `game/progress/skills.json` with the placeholder names `PLACEHOLDER: Striking`, `PLACEHOLDER: Guarding` and `PLACEHOLDER: Enduring` for Jermont to rename. Each runs from level 1 to 60; the `experience_to_next` list in that one file holds every level's required experience in plain sight, and each step asks for more. A landed strike raises Striking, a blocked hit or a successful guard raises Guarding, and taking a hit that leaves the player standing raises Enduring. Waiting, menu picks, missed strikes, blocked or parried hits that deal no damage, and lethal hits raise nothing. A level up prints one short line in the fight log. The skills are saved with the character under `progress_skills` and load on login. Fight gains stay in the fight copy and are written to the character only when a finished fight is recorded; a player who leaves mid-fight keeps only the skills earned before that fight started. An online two-player fight started from town uses the same rule: each player earns the skills for the actions they take in that fight, both players' gains are saved once with their own character when the result is recorded, and a refused challenge or an unfinished fight grants nothing. Shown percents include the skill bonus: Striking adds to the shown hit percent, Guarding adds to the shown block percent, and Enduring adds to maximum health; each change is listed in the percent breakdown and the HUD skills line.

Skill gain caps: the server counts every skill-raising act for one character across all skills together in `game/server/skill_caps.gd`. The hourly cap is `HOURLY_CAP` (120) acts in a rolling hour and the daily cap is `DAILY_CAP` (720) acts in a rolling day; both windows use the server clock (`HOUR_SECONDS` 3600 and `DAY_SECONDS` 86400) and old acts drop out as time passes. The caps are the same for every character, and Jermont can tune the two numbers in that one file. One accepted act that raises at least one skill counts once (a fight action that raises a fight skill, a chapter tag that raises a skill, or a work act at the work spot). Only server-accepted acts count: a refused or out-of-turn act and anything a client claims never count, and a client action that tries to set or clear the cap or a skill is refused with `the server rolls and keeps every number`. When an act is over the cap, the act still happens in the world with no loss, earns no skill use, and the player gets the plain line `No skill gain for now. The cap is reached.` in the server response (the fight log and `fight_lines` in a fight, the view line and log in the chapter, or the view line for work). The accepted times are saved with the character under `skill_cap` as `{"times": [...]}`, so a reconnect, a relog or a restart does not reset them.

Training partner: the new town figure and its rule set live in `game/fight/trainer.json`; the name is a placeholder for Jermont to rename. It uses only the ten moves in `game/fight/moves.json`, with the same wind-up, active and recovery table, the same ring rule and the same percent display. Its poise is fixed at 6. Before 3 player moves it uses `start_move`; after that it chooses the table move whose `beats` is the most used player move in the last 3 exchanges, with ties going to the most recent move in the window. If that answer is out of reach or costs more poise than it has, it begins the first table move in table order that works. It starts its ring at `start_ring`; after 2 ring losses in a row it changes to the ring that beats the player's last ring, and a ring win or tie resets the count. It reads only completed moves and ring outcomes, so nothing is hidden beyond what a player can learn by watching. Its read chance is capped at no more than a player's best read (90%). One fixed difficulty setting has three steps: step 1 slow has reaction 4 ticks and read cap 60%; step 2 steady (the default step) has reaction 2 ticks and read cap 75%; step 3 sharp has reaction 1 tick and read cap 90%. All steps use the same ten moves, wind-up, active and recovery table and fixed poise; only reaction time and read cap change. The live fight state carries `fight.trainer` with the public rule state (step, reaction, read cap, move history, ring losses, planned ring and next move).

Fight choices and numbers: the server keeps one move table in `game/fight/moves.json` with ten entries: the ten starting moves. Every entry has its kind (`press`, `hold` or `give_ground`), the body part it aims at (`aim`), its tell (`HEAD`, `BODY` or `LEGS`), its wind-up, active and recovery ticks, reach, poise cost, base percent to land (`accuracy`), base percent to block (`block`), the move it `beats`, the move that `beaten_by` it, and one plain line for the player that says what it does and what beats it. The kinds keep the triangle press beats hold, hold beats ground, ground beats press: four moves are press, three are hold and three are give_ground, so every kind has at least one move and no kind has more than four. Four moves have a use the first six do not: `m7` gains ground by stepping in up to two steps at the start of its wind-up, `m8` gives ground while guarding by stepping back up to two steps and raising a guard, `m9` punishes a held guard and misses when the defender is not guarding, and `m10` works only at short reach (reach 0) and is refused past close range. The names are marked `PLACEHOLDER` for Jermont to rename. All tuning numbers live in that one file: the top-level `rules` hold the ring bonus and penalty, the match-up bonus and penalty, the `distance_hit` step numbers, the fixed `signal_ticks` tell window, and the default active, damage, poise damage and stamina values. Jermont changes the numbers and placeholder names in `game/fight/moves.json` only.

The ring rule is press beats hold, hold beats give ground, give ground beats press. A fighter sends `fight_ring` with `choice` (or uses the ring buttons) to pick one of the three. The shown hit and block percents come from three things together: the ring choice, the move match-up (one table move beats another as the table says) and the distance between the two fighters. A fighter with no choice gets no bonus; a correct read gets the match-up bonus; a wrong read takes the match-up penalty; a choice made in the active moment is late and gets nothing. The active moment locks the shown hit and block before it ends, and the same values are rolled, so the shown percent always equals the percent used. A guard turns the shown block percent into an actual block roll; a blocked hit deals no damage and raises Guarding. Distance matters too: a move at distance equal to its reach can land, one step past its reach is refused with `out of reach`, a further-reaching move has a longer recovery, and a close move has a higher chance to land.

During the wind-up the client gets one visible signal for the body part only: `HEAD`, `BODY` or `LEGS`. The signal shows for the same fixed number of ticks (`signal_ticks`) at the start of the wind-up for both a fast and a slow move, and the other side sees no other detail of the move during wind-up or active. The state carries `ring`, `moment` (with `hit`, `block`, `signal` and the plain breakdown), `tells` and `percent`, so the client always shows the percent to land and the percent to block before the moment ends.

The street is owned by the server too. After a stagger, a heavy hit or a fighter pushed to the edge, the fight moves to a second spot in the same street with its own ground, light, cover and clutter; the move is in the fight log and the picture. Props have a standing, moved or broken state that changes the environment values the percents read: a bin rolls and blocks the mid band, a lamp breaks and darkens the street, a bench or car gives cover to one side, a fence breaks, a hedge moves and a pond stirs the ground to mud. A prop already down stays down, and a prop from the first spot does not come back in the second spot. A prop action on a prop already down is refused with `that prop is already down`. A crowd gathers, shouts and scatters, lowers hit and read chance while it is there, and leaves when a fighter is knocked into it. Weather takes another step at the clock marks (rain gets heavier, wind changes) and the light goes from day to dusk to night; every change has its own log line and environment line.

Walkable: ground, road, pavement, grass, door. Blocked: wall, wall_top, water,
window, lamp, car, bench, bin, fence, sign, void.

Depth order: row by row, then the ground, then what stands on it, then a player.
So a character behind a lamp post (a smaller row) is drawn before the post, and
a character in front of a fence (a bigger row) is drawn after it.

Light: every lamp gives a warm pool of 3.2 tiles and every window a glow of 1.2
tiles, in palette colours. In server play the hour and weather come from the
server world clock; the pools are on at dusk and at night. In solo play the map
names its hour (`# time: day` or `dusk`) and outside the pools the map sits
darker, and more so at dusk.

## What a client may send

A client sends only these, each with its own sequence number:

| Action | What it asks for |
| --- | --- |
| `login` | log in with an email and a password |
| `create_account` | make an account; the invite code is needed when the server has one (`invite`) |
| `create_character` | make a character on this account; an optional `email` saves the account email on the character |
| `set_email` | save or clear the optional email on one character (`character`, `email`) |
| `request_reset` | ask for a reset token by character name (`name`) and optional email |
| `reset_password` | set a new password with a reset token (`token`, `password`) |
| `change_password` | change the password of the logged-in account (`current`, `password`); ends the account's other sessions |
| `rename_character` | give an offline character a new name (`character`, `name`) |
| `delete_character` | delete an offline character (`character`) |
| `change_account_email` | ask to change the account email after the password check (`password`, `email`); a code goes to the new email, nothing moves yet |
| `confirm_email_change` | confirm the new account email with the code (`token`) |
| `delete_account` | delete the account and its characters after the password check (`password`) |
| `enter` | play this character |
| `logout` | release the character lock, leave the town and go back to the login page |
| `ping` | refresh the claim time of the character in play; the client sends it every 20 seconds |
| `choose` | pick a way on a choice page |
| `roll` | roll the check with this role |
| `advance` | move on from the page |
| `use_item` | use one item |
| `rest` | rest on a rest page |
| `act` | "I act this way" on this page |
| `take_offer` | take the open offer |
| `pass_offer` | let the open offer pass |
| `raise` | spend three points on one stat |
| `walk` | walk to this tile |
| `stop` | stop walking |
| `press` | press the key: a door, or the marked tile |
| `close` | close the chapter page and go back to the town |
| `start_fight` | start a fight next to the training partner (F); a player target starts a challenge, `npc`/`training partner` fights the training partner |
| `fight_challenge` | challenge another player by player name or character id (`target`) |
| `fight_answer` | accept or decline a challenge (`accept`: true or false; aliases `fight_respond`, `fight_accept`, `fight_decline`) |
| `fight_pick` | pick one offered move by id; the pick costs a moment on the clock |
| `fight_move` | begin one move by id, with its parts when it is a chosen move (`table:<id>` for a move table entry) |
| `fight_ring` | choose the ring response: `choice` is `press`, `hold` or `give_ground` |
| `fight_press` | one timed press; it lands only inside the parry window |
| `fight_tick` | one tick of the real-time clock (the server advances it) |
| `fight_action` | old action id form, kept for compatibility |
| `fight_close` | leave a fight at any time or close a finished fight and go back to the town |
| `fight_leave` | leave a fight at any time (aliases `leave_fight`, `walk_away`) |
| `say` | speak a short line to nearby players (`text`) |
| `who` | list character names within speaking distance |
| `board` | read the town board |
| `board_add` | owner only: add a plain notice (`text`) |
| `board_remove` | owner only: remove a notice by 1-based number (`index`) |
| `trade_offer` | offer nearby player `target` one or more `items` from your own inventory |
| `trade_accept` | accept or decline the open trade (`accept`: true or false; alias `trade_answer`) |
| `trade_decline` | decline the open trade |
| `trade_change` | replace your own side of the open trade (`items`) |
| `drop` | drop `count` copies of `item` (default 1) from your own inventory as a pile on your tile (alias `drop_item`) |
| `take` | take up to `count` copies of `item` (default 1) from a pile on your own tile into your held inventory |
| `bank` | read your own bank list when at the bank tile (aliases `bank_read`, `bank_list`) |
| `bank_deposit` | move `count` copies of `item` (default 1) from your inventory into your bank |
| `bank_withdraw` | move `count` copies of `item` (default 1) from your bank into your inventory |
| `work` | one work act at the work spot: raises the existing `repair` skill by one use and counts toward the shared skill caps |
| `shop` | read your own wallet, the shop stock and each item buy and sell price when within 4 tiles of the town shop tile |
| `buy` | buy one `item` from the town shop when you can pay and the shop has stock |
| `sell` | sell one carried `item` to the town shop for the sell price and raise stock up to `SHOP_MAX` |
| `skills` | read your own plain skill levels, progress to the next level, experience and cap line; works in town and wild; refused during a fight pick round |

A `roll` message may carry a die. The server never reads it: it rolls its own.
A message that names a position (`move`, `teleport`, `position`,
`set_position`) is ignored: the server moves the character, never the client.
In a fight the server owns the seed, the tells, the clock, the positions, the
picks, the ring, the tells, the percents and the log for both sides: any other key on `fight_pick`,
`fight_move`, `fight_ring`, `fight_press`, `fight_tick` or `fight_action` (a result, health,
poise, stamina, percent, position, clock, seed, roll or die), the actions
`fight_result`, `fight_health`, `fight_position`, `fight_stamina`,
`fight_percent`, `fight_clock`, `fight_seed` and `fight_roll`, and `roll` are
refused with one line, `the server rolls and keeps every number`.
A player who sends a pick, move or press naming the other side is refused with
`you move only your own fighter`. A declined challenge says `challenge declined`;
a challenge unanswered for 20 seconds expires with `challenge expired`; a
challenge outside fighting distance is refused with `too far to fight`; a
player already in a fight gets `you are already in a fight`, and a challenge
to a player already in a fight gets `the other fighter is already in a fight`.
A finished two-player fight shows the same server `result_line` to both players;
closing it with `fight_close` returns both players to their town tiles with that
result line and clears the fight state.
A repeated sequence number changes nothing. A stale one gets the state back. A
choice from a player whose turn it is not changes nothing. The fight move table
and all of its numbers live in `game/fight/moves.json`. The player's move list shows all ten moves in a compact two-column grid with single-line rows, so ten moves show without a scroll and each row fits a phone; each move's plain line is in its tooltip and in the fight log when the move begins.

## Limits, safe saves and plain events

These limits protect one shared server from a flood, a huge line or a broken
message. They are counted on the server, before any game rule runs. Protocol 9 adds the training partner state, clean fight leave and the training refusal lines. Protocol 10 adds the three fight skills (`game/progress/skills.json`): saved skill levels and experience, the `progress` and `progress_line` fight state fields, and one level-up line in the fight log. Protocol 11 adds the ten starting moves. Protocol 12 adds the online two-player fight rules: the same tell, percents and result at the same tick to both players, plain refusals for a move outside its window, out of reach, out of stamina or not in the fight, clear leave and disconnect lines, and saved health after the fight.


| Limit | Default | What happens |
| --- | --- | --- |
| Commands per connection | 20 in 1.0 second | Extra commands are dropped and one plain line `Too many commands. Slow down.` is sent. The connection stays open. |
| Flood per connection | 200 in 1.0 second | One plain line `Too many commands. Connection closed.` is sent and the connection is closed. |
| Bytes per command | 4096 UTF-8 bytes | The command is refused with `that command is too large`. |
| Bytes per inbound frame | 8192 bytes | A WebSocket frame with more payload bytes is closed before a command runs; a huge claimed length is never allocated. |
| Queued inbound frames | 64 per connection | Extra queued frames are dropped at the transport cap. |
| Handshake time | 5 seconds | A connection that does not finish the WebSocket handshake in time is closed. |
| Idle session or connection | 3600 seconds without traffic | An idle session gets `Your session ended. Log in again.` and releases its character. An idle connection with no session, including a partial frame or a one-byte drip, is closed with the plain `connection closed` line. |
| Open connections | 64, set by `max_connections` or `--max-connections=` | A new connection over the cap gets `The server is full. Try again later.` and is closed. |

A wrong JSON shape, a non-finite sequence number, a payload nested deeper than
32 levels or a non-dictionary body is refused with
`that command is not valid`; an empty body is refused with
`that command is empty`; an unknown command is refused with `unknown command`
and does not advance the player's sequence number. A command needs a valid
version `hello` first; a client that skips it gets `that command is not valid`
and cannot run a game command. A wrong version gets
`This game is out of date. Update it and try again.` and is ended. Hello
messages share the command rate and flood limits.
A refusal goes only to the sender. A bad line never closes the server and never
changes another player's view or inventory. A player who types fast is not
disconnected at the rate limit; only a flood over the flood limit is closed.
When a flood closes a player's connection during an online fight, the server
ends the fight for both players, gives the other player one plain line and saves
no partial gain, as described under Fight.

A character save is written to a temporary file and renamed over the old one,
so a crash mid-save cannot leave a half-written character. The old file is also
kept as `<file>.bak`. On start, a leftover `.tmp` file or a half-written
character `.json` file is ignored with one plain line
`ignored half save: <filename>`, and the character loads the last good `.bak`
save. The broken main file is removed so a later save cannot copy it over the
good backup.

Important events add one plain line to standard output and to the owner-only
`events.log`: `player joined`, `player left`, `connection closed`, `save wrote`,
`save failed`, `line refused` and `trade completed`. Lines hold no account
names, emails or paths to private files; the half-save line names only the file.

## Accounts

An account is an email and a password. The password is never stored: the account
file holds a random 16-byte salt, the round count and a PBKDF2-HMAC-SHA256 hash
of the password, made with Godot's own `HashingContext` at 100000 rounds. A login
compares the two hashes in constant time. A wrong password and an unknown email
give the same line, so a stranger cannot learn which emails have an account.
On a listening server the PBKDF2 rounds of login, account create, password
change, reset and delete run on one worker thread. The server keeps serving
other players while the hash runs and sends the answer when it is done.

A password must be at least 8 characters and must not be one of the easy
passwords strangers try first, nor the account email. Those say
`That password is too easy to guess.`

A new account needs the invite code when the server has one. A missing or wrong
code says `That invite code is not right.` and makes no account.

No log line, error message or test failure line holds a password, a salt or a
password hash. A line names the account or the character and nothing else.
An unknown email and a wrong password give the same line and do the same hash
work: an unknown email still runs the 100000 rounds against a dummy salt, so
the time a login takes does not show which emails have an account.

Password checks and token actions are limited to 10 tries per minute
(`login`, `create_account`, `create_character`, `request_reset`,
`reset_password`, `change_password`, `change_account_email`, `delete_account`).
A try counts the connection, the network address and the account: the email for
a login or a new account, the character name for a reset, and the account id for
a logged-in action. A new connection or a restart does not reset the count. The
address and account counts are kept in `limits.json` in the data folder, and the
file holds only hashes. Over the limit the server says
`Too many tries. Wait a minute and try again.`

A character may save the account email in its `email` field. Saving it is
optional and never blocks play. A reset is asked for by character name, with
the email when the character has one saved. The server makes a single-use token
for 30 minutes and stores only its SHA-256 hash. With no mail sender set up, the
server log gets `reset token for <name>: <token>`. Every line added to the
account log is printed to the server log as it is added, so a real server
process keeps the line. A name that does not exist gets the same reply as a real
request, so nobody can learn which names exist.
When a mail sender is set up (`RIFT_MAIL_KEY` and `RIFT_MAIL_FROM`), the token
goes to the account email in a short message and the server log only says
`reset token for <name>: sent`; the plain token is not printed. If the mail
sender refuses the mail, the log says `mail failed` and still holds no token.
`reset_password` takes the token and a new password, uses the same PBKDF2 path
at 100000 rounds, clears the token, and ends every live session of that
account: the played character, other characters of the account and idle logins.
Each ended client gets `Your session ended. Log in again.` and goes back to the
login page. A bad email says `That email is not a valid address.`; a bad, used or
expired token says `That reset token is not valid.` A token is exactly 64 hex
characters; any other text says that line without a scan.

A reset is asked for by character name because the name is what a player knows.
The name is only a lookup: the token goes to the account email or to the server
log, never to the reply, and a real request and an unknown name get the same
line. A public character name alone cannot reset a password.

The character `email` is saved again on every character save, so it stays on the
save through beats, logout and restarts.

A logged-in account can change its password with `change_password` after typing
the current password. That clears any open reset token, ends every other live
session of the account, and keeps the current session and its character in
play. A wrong current password says `That password is not right.`

Account housekeeping: `change_account_email` checks the password and the new
email, then makes a single-use code for 30 minutes. The code goes to the new
email (or the server log as `email change token for <old>: <token>` when no
mail sender is set up) and the reply says `Check the new email for a code.`
Nothing moves yet. `confirm_email_change` with the code moves the account file
to the new email hash, moves character emails that held the old account email
with it, and logs `account email changed: old -> new`. A bad or expired code
says `That confirmation code is not valid.` A password change or reset clears
an open email change. `rename_character` and
`delete_character` refuse a character that is in play with
`That character is in play. Log out first.`. `delete_account` checks the
password, ends every session of the account and removes the account file and
its character files; the account log names the deleted email once.

One account holds several characters, at most 8. A ninth is refused with
`This account has all its characters. Delete one first.` A character name is
unique across the whole server, ignoring case.

One character plays in one place at a time. On entering a character the server
gives it a claim: a session id, the login time and a last-seen time in the
character save. Every request from the client refreshes last-seen in memory.
The server writes the new last-seen time to the character file at most once
every 15 seconds, and the claim check reads the in-memory time, so a live claim
is never freed because its write is still waiting. While a character is in
play the client sends `ping` every 20 seconds, so a connected player who is
only reading the page keeps the claim. A session that sends nothing for an hour
is ended with `Your session ended. Log in again.` A closed connection returns
the client to the login page and clears every secret field. A second login for a
character already claimed by a live session is refused with
`this character is already in play`. When a claim whose last-seen time is older
than 60 seconds is taken over, the old client gets `Your character is now in
play elsewhere. Log in again.` and goes back to the login page. Logout releases
the claim and goes back to the login page; the `Log out` button sends it. A
disconnect releases the claim too. An old save without the lock fields loads
unchanged as a free character.

## What is saved

Everything the server owns, in one file per character: the role, health, stat
raises, party items, the character's own inventory, bank list (`bank`) and wallet (`wallet`), the work state (`work`), experience, skills with uses, the fight skills with level and experience (`progress_skills`), the skill gain cap times (`skill_cap`), the weight table, talents, traits,
characteristics, marks, bonds, the journal, the reflection history and the
chapter position, with the party turn and the sequence number, the session lock
fields (session id, login time, last-seen), the fight log and the last fight
result, and the player's map under `map` beside the tile `x` and `y`. A saved
character without the map or tile fields loads at the town start tile. In a pvp
fight only the winner keeps the new fight log; the loser gets `last_fight` with
the result and health never below 0. After a finished pvp
fight each player's health from the result is written to the character party
health and saved with the character, and the next fight starts from that saved
health. An old save without the fight or lock fields loads with an empty log,
no last result and a free character.

The try counts live in `limits.json` in the data folder: one list of times for
each hashed address and account, inside the 60-second window.

A save is written to a temporary file and then renamed over the old one, so a
crash in the middle of a write cannot leave a half-written character. On start
a half-written character file is ignored with one `ignored half save: <file>`
line, and the character loads the last good `.bak` file. A save happens at the
end of every beat, on a clean disconnect and when the server stops. Plain events
(join, leave, save wrote, save failed, refused line, trade completed) are also
written to the owner-only `events.log`. Server grant lines are written to the
owner-only `grants.log` as described under Grant log.

The data folder and its `accounts` and `characters` folders are made owner-only
(0700) and every saved file, including `limits.json`, `audit.log`, `events.log`,
`grants.log` and `server.lock`, and every backup copy, is owner-only (0600) on a Unix system, so
another local user cannot read the hashes, the reset token hashes, the try
counts or the character saves. Every save also keeps the old file as
`<file>.bak`; a read whose main file is missing or broken falls back to it, and
a delete removes the backup too. Account events are appended to `audit.log`
with the server time; the file rolls over to `audit.log.1` at 256 KiB and never
holds a password, a hash or a plain token. The server prints its log to standard
output only. Keep that stream
private and rotate it like any other service log; when a mail sender is set up,
no reset token is written to it.

## Choices written down

- A character file holds the whole party, because the party is the unit of play.
- A live party is never overwritten by a saved one: a character that comes back
  while others play takes a free seat in the party that is running.
- A resumed character keeps its sequence number, and the client carries on from
  the number the server holds, so an old message is still a repeat.
- If the saved turn points at a role nobody plays, the turn moves to the next
  role that has a player, so the party can still act.
- The server does not rest or apply a page tag by itself: the player presses
  `Rest` or `I act this way`.
- A character id must be `char-` plus 16 hex digits. Any other id is refused
  before it can name a file, so a message cannot walk out of the data folder.
- An account email change needs the code sent to the new address, so a stolen
  session or a typed mistake cannot move the account by itself.

## What the server owns

The die, the skill level bonus, the pass and the fail, health, items,
experience, the weight table, the trait offers, the skills, the journal, the
reflection, the world clock, the weather, the weather seed and the weather
steps, the townspeople and their places, daily plan, paths, tiles and night
out plan, the training partner figure, its ten-move reading rule, fixed poise
and three difficulty steps, the town life: market open and closed, shop stock
and restock hours, crowd size and who is out, talk and the board: distance,
line cleaning, sender names, the nearby list, board notices and the board
clear hour, the skill gain caps and their rolling windows, each character's own
items and bank list, each character's own wallet, the shop prices, stock and buy
and sell rules, the bank tile at 18, 13 and the 4-tile bank reach, deposits,
withdrawals and bank refusals, drops and uses, trade distance, the 30
second trade limit, accepts, changes and every item move, every wild creature
spawn and respawn, its seed, intent stream, tells, shared move resolution,
win drop and loss return. The rules live in
`game/rpg` and are called, not copied. The one check
rule is `WorldRules.resolve_check`, and the local solo game calls the same
function, so a solo run and a server run cannot drift apart.

## Solo play

With no server, the game runs as it always has: `game/chapters/chapter_runner.gd`
holds the state and calls the same rule functions. Nothing about solo play needs
a server, an account or a login.

## Town actions in the 3D town

`game/server/world_town_actions.gd` owns the playable town actions from
`game/world/town_actions.json`. The two building doors come from the town map
door tiles, the well sits on the town map mark tile (the square marker), the
sign sits on the town map sign tile and the townsperson stands on one walkable
tile near the square. The view carries a top-level `town_actions` array (id,
kind, name, x, y only) and `town_action_radius`; both are empty or zero off
town and the interior room. These fields make protocol 25.

The server checks the map, the reach and the busy state on every action and
answers with one plain line: `town_talk` (alias `talk_townsperson`) picks a
line by person name and time of day period from the data and refuses with
`too far to talk`; `town_drink` (alias `drink`) restores `well_health` through
the existing party health rules, keeps `well_cooldown` real seconds on the
server per character and refuses with `too far to drink`, `the well needs a
moment` or the existing full health line; `town_read_sign` (alias
`read_sign`) answers with the town name and square marker tile and refuses
with `too far to read the sign`; `town_enter` (alias `enter_building`) moves
the player into the interior room map `game/world/interior.txt` with the
street tile beside the used door stored for the door back and refuses with
`too far to enter` or `that is not on this map`; `town_leave` (alias
`leave_building`) returns the player from the interior room to the street
beside the door and refuses with `too far to leave`. The interior map is
registered in the server maps at start, so serving, saving beside `x` and `y`,
walking inside and restoring work the same way as the other maps. The client
prompt shows the interactive key from the existing Use / interact binding.
Headless tests live in `game/tests/world3d_selftest.gd`.

## Fighting and growing in the training yard

`game/server/world_training.gd` owns the training yard from
`game/world/training.json`. The straw dummy and sparring post stand beside the
square with health, a server-recorded reset timer and a damage total. The
server rolls every hit, miss and harm number with its own random generator. A
client sends only `training_strike` with a beat name (`light`, `heavy` or
`sweep`) and an optional target id; any `hit`, `harm`, `damage`, `roll`,
`accuracy` or result field is refused as server-owned with the plain line
`the server owns the training rolls`. Melee rises on a landed hit and raises
accuracy by 3 per level above 1; Toughness rises when the sparring post swings
back and raises full health by 1 per level above 1. A target never lowers the
player's health. Beating a target gives 5 training experience and one plain
level line; the first landed hit on each target each day finds one straw wisp
or splinter in the existing inventory, where `drop` works. A well drink also
fills one waterskin charge (maximum 3, health 1); `use_waterskin`, `waterskin`
or `use_item` on the item uses one charge and restores the same small health
as drinking at the well. The view adds `training`, `combat_log`,
`training_targets` and `training_radius`; these fields make protocol 26.
The tuning numbers live in `game/world/training.json` and `docs/PLAY-GUIDE.md`.

## Weapon forging, enhancement, hardening and the gun rule

`game/server/world_weapons.gd` owns the server side of the weapon system from
`game/world/weapons.json`. Every name, description, tile, design, part,
material, heat, quench, mark, trait, gun path and number lives in that data
file and starts with `PLACEHOLDER:`. A weapon is its own record on the character
under `weapons`, with its own id, parts, materials per part, process, maker
marks, forge quality, hardening steps, roll, enhancements, derived stats and
traits. It saves in the party character and in a top-level `weapons` document
field, so reconnect and server restart keep it.

The forge stands at the data tile in town, within the data reach. A make needs
a discovered design, a part for each slot, a material for each part, a heat, a
quench and enough material stock. The server owns every roll: the make roll
uses the weapon-smithing skill level from the shared skill curve and the total
quality of the three materials. Any client-sent `roll`, stat, record or other
field is refused with `the server owns the forge rolls`. A good roll refunds
the waste reserve; a poor roll keeps it as waste, adds the poor penalty, and
still produces a weapon. The attempt is never destroyed for nothing.

Commands: `weapons` (aliases `weapon_list`, `weapon_show`), `weapon_make`
(aliases `forge_weapon`, `make_weapon`, `weapon_forge`), `weapon_enhance`
(alias `enhance_weapon`), `weapon_harden` (alias `harden_weapon`),
`weapon_carry` (alias `carry_weapon`) and `law_check` (aliases `guard_check`,
`weapon_law_check`). Make, enhance and harden need forge reach. Enhance costs
material and server time, adds one trait or raises one chosen stat on success,
and damages the weapon on failure; a failure never adds a trait or stat and
never beats a success. Hardening raises edge, wear and poise, and lowers speed
and raises repair need, up to the data step limit. The weapon-smithing skill
rises by use on the same rules curve as the other skills, and designs unlock
only from discoveries, never from a shop.

The gun rule lives in the same data file. Guns are never forgeable and never
appear in shop stock, ordinary items or common drops. Only a rare elite, a high
villain or one of the few underground sources may pass a gun to a player,
through the server-only `grant_gun` path with its rarity roll. Carrying a gun
in the open makes both `guard_check` and `law_check` refuse with the data line;
a concealed gun passes the same check. A second player never sees another
player's weapons. Headless checks live in `game/tests/weapon_selftest.gd` and
`game/tests/weapon_check.gd`, and `world_check.gd` runs the same checks.
