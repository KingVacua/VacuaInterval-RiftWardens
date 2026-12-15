# The game

A side-view fight engine and scene live in `game/fight/`, drawn only from `game/world/palette.json`; the town, the beat, the chapter and the save rules stay as they are.

Start a fight: stand on the marked tile in the town and press F to fight the opponent in the side-view scene (E still opens the chapter). For a two-player fight, start the one server with `godot --headless --path game res://server/world.tscn --port=7777` and two clients with `godot --path game -- --connect=127.0.0.1:7777`; one player challenges the other, the other accepts, and both play the same server fight on their own side.

The fight runs in real time on a clock in tenths of a second. Each fighter picks 10 moves at the start, 5 at the middle and 5 at the end; each move has a wind-up, an active moment and a recovery, and every offered move shows its percent to land, block and parry. The server owns every number. The three pictures in `game/shots/` (`fight-pick.png`, `fight-reads.png`, `fight-night-rain.png`) are made by `godot --headless --path game --script res://fight/save_shots.gd`.
