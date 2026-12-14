# The world server

The server holds one chapter and one party. It rolls every die, adds every
bonus, decides every pass and fail, and keeps health, items, experience, the
weight table, the trait offers, the skills and the journal. A client draws what
the server sends and asks for what the player wants.

**This is in memory only: there are no accounts, no passwords and no database
yet. When the server stops, the world is gone.**

## Start it

```sh
godot --headless --path game res://server/world.tscn --port=7777
```

It prints `WORLD READY 7777` when it listens. It starts the chapter when the
first player joins.

## Join it

```sh
godot --path game -- --connect=127.0.0.1:7777 --name=Jermont
```

The name is how a player comes back to the same character. Close the client and
start it again with the same name while the server runs: the same skills,
weights, traits, items, health and journal come back.

## What a client may send

A client sends only these, each with its own sequence number:

| Action | What it asks for |
| --- | --- |
| `hello` | join, or come back with this name |
| `choose` | pick a way on a choice page |
| `roll` | roll the check with this role |
| `advance` | move on from the page |
| `use_item` | use one item |
| `rest` | rest on a rest page |
| `act` | "I act this way" on this page |
| `take_offer` | take the open offer |
| `pass_offer` | let the open offer pass |
| `raise` | spend three points on one stat |

A `roll` message may carry a die. The server never reads it: it rolls its own.
A repeated sequence number changes nothing. A stale one gets the state back. A
choice from a player whose turn it is not changes nothing.

## What the server owns

The die, the skill level bonus, the pass and the fail, health, items,
experience, the weight table, the trait offers, the skills, the journal and the
reflection. The rules live in `game/rpg` and are called, not copied. The one
check rule is `WorldRules.resolve_check`, and the local solo game calls the same
function, so a solo run and a server run cannot drift apart.

## Solo play

With no server, the game runs as it always has: `game/chapters/chapter_runner.gd`
holds the state and calls the same rule functions. Nothing about solo play
needs a server.
