# Controls

You can play Unacceptable Online with a keyboard and mouse, or with a controller.
The game shows the input it last saw on the line `Input: Keyboard and mouse` or
`Input: Controller`, so you always know which one is active.

Press `K` or D-pad right to open or close the **Skills panel**. Press `V` or
right stick up to open or close the **Character sheet panel**. You can rebind
these actions like every other control in **Controls and options**.

The 3D world uses a third-person camera. The controls below drive the 3D player
and camera. Solo play and connected play use the same 3D world; in connected
play the server gives your position and your move actions ask the server to
walk one tile.

## Acting in the town

Walk within two tiles of a town object or the townsperson near the square and
a prompt appears at the bottom of the screen. It names the action and the key.
Press `E` or the middle mouse button on the keyboard, or `A` (Cross) on a
controller. The prompt uses the existing Use / interact action, so rebinding
it changes the prompt. Each action goes to the authoritative server, which
accepts or rejects it and sends one plain answer line: talk to the townsperson,
drink at the well on the square marker, read the sign, or enter a building and
use the door back out. The protocol is now 26.

The townsperson lines below are placeholders in game/world/town_actions.json
for Jermont to replace:

- Morning: Good morning. Market Lane is west along the road.
- Morning: Morning. The mill yard is north of the square.
- Day: Hello. The shore is east along the road.
- Day: Good day. The wilds are south through the gate.
- Evening: Good evening. The lamps are lit around the square.
- Evening: Evening. The market lane is west of the square.
- Night: Late night. The lamps still light the square.
- Night: The town is quiet now. The wilds wait south through the gate.

## Fighting and growing

Walk within two tiles of the straw dummy or the sparring post beside the
square. The prompt shows the strike key and the target health. The three
melee beats reuse the existing bindings, one default each for keyboard and
controller:

- Light strike: quick press Attack (`F` on keyboard, `X` on controller).
- Heavy strike: hold Attack for at least 350 ms. It does more harm and leaves
  you open longer (1.2 seconds instead of 0.4 seconds).
- Sweep: press Pick aimed at the ground (`Space` or left click, `Y` on
  controller). It hits both targets in reach for less harm each and leaves you
  open for 0.8 seconds.

The server owns every hit, miss and harm roll. The accuracy stat starts at
70 and Melee adds 3 accuracy per level above 1; the light, heavy and sweep
beats add 0, -10 and -15 accuracy. Strength starts at 2 with a spread of 1,
and the beats add 0, +3 and -1, so light does 1 to 3 harm, heavy 4 to 6 and
sweep 1 to 2 per target. A miss reads in the combat log as a plain line such
as "You miss the straw dummy". The client never sends a hit; a hit, harm or
roll from a client is refused.

Melee rises on a landed hit and raises accuracy a little (3 per level above
1). Toughness rises when the sparring post swings back in a spar and raises
full health a little (1 per level above 1). Both save on the character. The
post never lowers your health.

Beating a target gives 5 training experience; the next level needs 5 times
the current level, and a level rise prints a plain line such as "Training
level 2.". Once per target per day the first landed hit finds a straw wisp
(dummy) or a splinter (post) in your existing inventory, and the existing
`drop` command drops it. Drinking at the well also fills one waterskin charge
(max 3); using the waterskin restores the same 1 health as the well and uses
one charge. The full tuning list is in docs/PLAY-GUIDE.md under Fighting and
growing and in game/world/training.json. The protocol is now 26.

## What you should see

- A flat ground plane, 60 by 60 metres, centred at the origin.
- A 2 metre tall capsule player body, 0.8 metres wide, standing on the ground.
- A third-person camera behind the player. At the default Camera distance of
  12 metres the camera sits about 7.3 metres above the ground and looks down
  25 degrees at the player. The field of view is 75 degrees.
- Camera distance can be set from 6 to 20 metres. The default is 12 metres.
- In connected play, other online players appear as 3D bodies at their server
  tiles, each with a plain name label above it.
- With no art files in the drop-in folders, the simple
  placeholder body and ground stay in use and the game logs one line starting
  with PLACEHOLDER 3D.

Press `O` or the `Start` button to open Settings or the controls options. Every
action is listed with its keyboard and mouse binding, its controller binding,
and a short description. You can change any binding, reset one action, or reset
all actions. Changes are saved on disk as soon as you make them. The Settings
screen is described in [settings.md](settings.md), and the plain-words player
manual is in [manual.md](manual.md). Press `F1` or the `Share` button to open
the in-game manual.

## Keyboard and mouse defaults

- Move with `W`, `A`, `S`, `D`.
- Change the 3D camera distance with `]` (closer) and `[` (farther), or the
  mouse wheel. The wheel is a fixed extra in the 3D world.
- Use or interact with `E` or the middle mouse button.
- Pick a tile or card with a left click or `Space`.
- Talk with `T`, or press `Enter` to type in the chat line.
- Open your bag with `I`, your character and skills with `C`, the skills panel
  with `K`, the character sheet panel with `V`, and the map with `M`.
- Use the town services: shop `P`, bank `B`, work `G`, rest `R`, join an event `J`.
- Start a fight with the training partner using `F`.
- In the training yard, press `F` for a light strike, hold `F` for a heavy
  strike, and press `Space` aimed at the ground for a sweep.
- In a fight, use moves 1 to 10 with the number keys `1` to `0`, and parry with
  `Space`.
- Confirm with `Enter`, cancel or close with `Escape` or right click, and move
  menu focus with the arrow keys.
- Open or close settings with `O`.
- Open or close the in-game manual with `F1`.

## Controller defaults

- Move with the left stick.
- Change the 3D camera distance with the right stick left (farther) and right
  (closer).
- Confirm and interact with `A` (Cross), and cancel or close with `B`
  (Circle).
- Pick with `Y`; talk with `L3` and chat with `R3`.
- Use the bag on `LB` and the character sheet on `RB`. Open the skills panel
  with D-pad right. Open the character sheet panel with right stick up. Open
  the map with `Back`.
- Use the shop on `LT`, the bank on `RT`, work on `D-pad up`, rest on
  `D-pad down`, and join an event on `D-pad left`.
- Start a fight with the training partner using `X`.
- In the training yard, press `X` for a light strike, hold `X` for a heavy
  strike, and press `Y` aimed at the ground for a sweep.
- In a fight, the ten moves are on `X`, `Y`, `LB`, `RB`, `LT`, `RT`, and the
  four right-stick directions. Parry is on `L3`.
- Use `D-pad` to move menu focus, `A` to confirm, `B` to cancel, and `Start`
  for settings.
- Open or close the in-game manual with the `Share` button.

Some buttons do different jobs on different screens. For example, `X` starts a
fight in town and is fight move 1 in a fight, and `LB` opens your bag in town
and is fight move 3 in a fight. The options panel checks for a clash only when
two actions can be used on the same screen.

## What each button does

### Movement

| Action | Keyboard and mouse | Controller | What it does |
| --- | --- | --- | --- |
| Move up | `W` | Left stick up | Move the character up. |
| Move down | `S` | Left stick down | Move the character down. |
| Move left | `A` | Left stick left | Move the character left. |
| Move right | `D` | Left stick right | Move the character right. |
| Camera zoom in | `]` | Right stick right | Move the third-person camera closer to the player. |
| Camera zoom out | `[` | Right stick left | Move the third-person camera farther from the player. |

### Town

| Action | Keyboard and mouse | Controller | What it does |
| --- | --- | --- | --- |
| Use / interact | `E`, Middle click | `A` | Use the tile under you, open the marked chapter, or use a service spot. |
| Pick / click | `Space`, Left click | `Y` | Click a tile or card to pick it. With a controller, pick the tile under you. Near a training target it makes a sweep. |
| Attack / fight | `F` | `X` | Strike a training target when one is in reach (quick press light, hold heavy); otherwise start a fight with the training partner when you stand next to them. |
| Talk | `T` | `L3` | Open the chat line with say ready to talk to nearby players. |
| Chat | `Enter` | `R3` | Put the cursor in the chat line to type a message or command. |
| Inventory / bag | `I` | `LB` | Open or close your bag and character sheet. |
| Character / skills | `C` | `RB` | Open your character sheet and skills. |
| Map | `M` | `Back` | Show the map name and where you are. |
| Shop | `P` | `LT` | Ask the shop for its stock and your wallet. |
| Bank | `B` | `RT` | Ask the bank for your stored items. |
| Work | `G` | D-pad up | Do a work shift at the work spot. |
| Rest | `R` | D-pad down | Rest at the rest spot to get your health back. |
| Join event | `J` | D-pad left | Take part in the world event active in this place. |
| Skills panel | `K` | D-pad right | Open or close the skills panel. |
| Character sheet | `V` | Right stick up | Open or close the character sheet panel. |

### Party

Party commands are typed in the chat line and add no new key binding.

| Command | What it does |
| --- | --- |
| `party <name>` | Invite a nearby player to your party. You become the leader when you have no party yet. |
| `party accept` | Accept the invite that names you. |
| `party decline` | Decline the invite that names you. |
| `party leave` | Leave your party. Leadership passes to the next member. |
| `party kick <name>` | Remove a named member while you are the leader. |

A party holds up to four players, one invite expires after 30 seconds, and a
player can be in only one party at a time. The server owns the party state and
returns one plain line for each refusal.

### Fight

| Action | Keyboard and mouse | Controller | What it does |
| --- | --- | --- | --- |
| Parry | `Space` | `L3` | Press in the open window to parry the next hit. |
| Fight move 1 | `1` | `X` | Use fight move 1. |
| Fight move 2 | `2` | `Y` | Use fight move 2. |
| Fight move 3 | `3` | `LB` | Use fight move 3. |
| Fight move 4 | `4` | `RB` | Use fight move 4. |
| Fight move 5 | `5` | `LT` | Use fight move 5. |
| Fight move 6 | `6` | `RT` | Use fight move 6. |
| Fight move 7 | `7` | Right stick left | Use fight move 7. |
| Fight move 8 | `8` | Right stick up | Use fight move 8. |
| Fight move 9 | `9` | Right stick down | Use fight move 9. |
| Fight move 10 | `0` | Right stick right | Use fight move 10. |

Read the fight percents as you play. The fight odds preview shows the percent
to land your current choice and the percent to block the opponent's visible
tell, plus the posture triangle: press beats hold, hold beats ground, ground
beats press. The labels are placeholders until Jermont names them. When the
opponent hides their intent, it shows a set and range of every posture the
tell allows, never the hidden choice. It adds no key or button binding.

### Menus

| Action | Keyboard and mouse | Controller | What it does |
| --- | --- | --- | --- |
| Menu up | Up arrow | D-pad up | Move the menu focus up. |
| Menu down | Down arrow | D-pad down | Move the menu focus down. |
| Menu left | Left arrow | D-pad left | Move the menu focus left. |
| Menu right | Right arrow | D-pad right | Move the menu focus right. |
| Confirm | `Enter` | `A` | Press the focused button or pick a card. |
| Cancel / close | `Esc`, Right click | `B` | Close a panel, leave a menu, or stop walking. |
| Open settings | `O` | `Start` | Open or close the settings screen. |
| Open manual | `F1` | `Share` | Open or close the in-game player manual. |

## Change a binding

1. Press `O` or `Start` to open **Controls and options**.
2. Find the action you want to change.
3. Press its **Keyboard** button or **Controller** button.
4. Press the new key, mouse button, or controller button.
5. If another action on the same screen already uses that button, a yellow
   warning says which action uses it. Press **Replace** to give the other
   action your old binding, or **Cancel** to keep everything as it was.
6. Press `Escape` while the panel waits for a new button to stop without a
   change.
7. Press **Reset** on one row to restore that action, or **Reset all to
   defaults** to restore every action.
8. Press **Close**, `Escape`, `B`, or `O` to close the panel.

Bindings are saved in `controls.json` in your game data folder and loaded when
the game starts. Saving writes a temporary file and renames it into place, and
the previous good file is kept in `controls.json.bak`. If the main file is
missing or broken, the game uses the good backup when it exists and reports
`recovered`; otherwise it uses the defaults and does not crash. The file is
capped at 64 KiB, and each saved action list is capped at 4 bindings.
Out-of-range, wrong-type, duplicate or conflicting bindings are dropped and
named in plain load notes (one `load_notes` line each). On a saved conflict, the first action
in the catalog keeps its binding and the later row falls back to its default if
needed, so no action is left unbound. A bad argument to a binding call leaves
the bindings unchanged and reports one plain `last_error` line.

The action list lives in one file, `game/controls/controls.gd`. The options
panel, the input handling, and this manual all come from that list, so they
stay in step.
