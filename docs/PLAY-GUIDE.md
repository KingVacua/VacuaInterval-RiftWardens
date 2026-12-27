# Player guide

This short guide tells you how to play **Unacceptable Online** in the living world.
All names, places, prices and schedules here are current placeholders. Jermont
will replace them with the final names later.

## The 3D world

Unacceptable Online is a 3D game in Godot 4. Both solo play and connected play
open the same 3D world from `game/world3d/world_3d.tscn`: a ground plane, a sun
light, a sky background, a third-person camera and a 3D player body. The camera
follows behind your character. When you join the shared server, you spawn on
the 3D ground at the tile the server gives, and other online players appear as
3D bodies at their server tiles.

## What you should see

- A flat ground plane, 60 by 60 metres, centred at the origin.
- A 2 metre tall capsule player body, 0.8 metres wide, standing on the ground.
- A third-person camera behind the player. At the default Camera distance of
  12 metres the camera sits about 7.3 metres above the ground and looks down
  25 degrees at the player. The field of view is 75 degrees.
- A sun light with shadows and a blue sky background.
- In connected play, other online players appear as 3D bodies on the same
  ground, with a plain name label above each body.
- If the 3D art folders are empty or missing, the simple
  placeholder body and ground stay in use and the game logs one line that
  starts with PLACEHOLDER 3D.

- Move your character with `W`, `A`, `S` and `D` on the keyboard, or with the
  left stick on a controller. The character turns to face the way it moves.
- Change the camera distance with `]` (closer) and `[` (farther), with the
  mouse wheel, or with the right stick left and right on a controller.
- You can also set **Camera distance** under Graphics in **Controls and
  options** (`O` or `Start`), from 6 to 20 metres. The default is 12 metres.
- Every action has a keyboard and mouse default and a controller default. You
  can rebind any action in **Controls and options**. The full button list is
  in `docs/CONTROLS.md`.
- Put 3D models in game/art3d/models/ and textures in game/art3d/textures/.
  The drop-in rules are in `game/art3d/README.md`.

## See the 3D world

The 3D world shows the town from the same map data as the 2D town view: roads,
pavements, grass, water, box buildings with roofs, doors and windows, fences,
lamp posts, trees, the car, bench, bin, sign and a square marker at the map mark
tile. The shore map is built the same way from its own map data and server
data: sand and rock beside the water, the standing stone, the gate and lever,
the rest spot and the exit arches on the routes to town and to the wood. The
layout is generated from the map, so the 2D map and the 3D world never
disagree. A model file named after a kind in game/art3d/models/ replaces the
plain shape for that kind; the game logs one placeholder line per kind that
has no model.

Pictures of the real 3D world are in docs/screenshots/3d/. The caption file
docs/screenshots/3d/README.md gives the camera numbers for each shot and says
what the numbers mean. The forty-three shots are:

- 3d-world-default.png: the default third-person view of one player at 12
  metres, with the town street, low sun and a long shadow.
- 3d-world-close.png: a low-angle close view at 6 metres, with the player
  body, facing mark and name label.
- 3d-world-far.png: a high-angle far view at 20 metres that shows the town
  blocks and the long diagonal shadow.
- 3d-world-two-players.png: two player bodies, Ash and Fen, in connected play,
  with the plain name labels shown above both bodies.
- 3d-town-square-low.png: the square from a low angle at 8 metres, looking at
  the building fronts, the square marker and the lamp posts.
- 3d-town-street-side.png: a street from the side at 12 metres, with the road,
  pavement, building fronts, car and props.
- 3d-town-rooftops-high.png: the rooftops from high at 20 metres, showing both
  roof blocks, the cross road, the fenced trees and the pond.
- 3d-town-two-players-street.png: two player bodies, Ash and Fen, on the town
  street in connected play with buildings behind them.
- 3d-town-night.png: the night look at the square, with dark blue ambient
  light, warm lamp pools, lit windows and long shadows.
- 3d-town-wall-corner.png: a close view of a wall corner at 5.5 metres, so the
  box wall shape and the blocked tile read.
- 3d-town-prompt-square.png: connected play at the square, with the action
  prompt line on screen and the townsperson standing nearby.
- 3d-town-interior.png: the simple interior room inside a town building, with
  the door back to the street and its prompt.
- 3d-town-training-yard.png: the training yard beside the square, with the
  straw dummy and sparring post, their name and health labels, and the strike
  prompt.
- 3d-town-training-combat-log.png: the combat log after a heavy strike on the
  straw dummy and a light miss, with the target health on screen.
- 3d-town-skills-panel.png: the real skills panel showing the Melee and
  Toughness levels after practice in the yard.
- 3d-settings-controls.png: the 3D world behind the Settings screen with its
  Controls tab and one row per action showing the key and gamepad button.
- 3d-settings-display.png: the Settings screen with its Display tab: UI scale,
  window mode, vertical sync and render distance.
- 3d-manual.png: the scrollable in-game player manual in plain words.
- 3d-shore-arrival.png: the shore from the arrival path, with sand beside
  water, rock outcrops and the standing stone in view.
- 3d-shore-stone-close.png: the shore standing stone up close, a tall
  weathered monolith with a soft rune and the examine prompt.
- 3d-shore-rest.png: the shore rest spot at its map rest tile, with a clear
  bed mark beside the shore campfire.
- 3d-shore-gate-closed.png: the shore gate closed, with its bars across the
  opening and the use prompt.
- 3d-shore-gate-open.png: the shore gate after the server opened it, with the
  bars swung aside and the opening clear.
- 3d-shore-stone-found.png: the standing stone after the server discovery,
  with the rune glowing bright and the examine prompt still shown.
- 3d-shore-back-to-town.png: the view back toward town from the shore path,
  with the town exit arch and its plain label.
- 3d-forge-in-town.png: the forge station on the town street from a few tiles
  west, with the stone hearth and fire, the dark anvil and the quench barrel.
- 3d-forge-close.png: the forge station up close from the forge tile, with the
  fire, anvil, quench barrel and the use prompt on screen.
- 3d-forge-view-parts.png: the forge view open with a design, head, guard,
  grip, a material for each part, heat and quench chosen, and the make button.
- 3d-forge-weapon-panel.png: a finished weapon in the weapon panel, with
  weight, reach, speed, damage, poise, wear, repair need and traits in plain
  words.
- 3d-forge-traits.png: the trait list in the weapon panel, read from the
  server trait rows, with one plain line per trait.
- 3d-forge-enhance.png: the enhance step with its material cost and failure
  risk shown before the enhance button.
- 3d-forge-harden.png: the harden step with its step number, cost and
  trade-off risk shown before the harden button.
- 3d-forge-law-refusal.png: a gun item in the weapon panel with the guard and
  law refusal in plain words from the server gun rule.
- 3d-pet-house.png: the pet house outside town on the wild map, with its
  cabin, door, fenced pen, two visible pets as palette shapes and the visit
  prompt.
- 3d-pet-panel.png: the pet panel on My Pets, with the pet house, the pet's
  name and intelligence rank, loyalty and bond in plain words, state and stray
  timer.
- 3d-pet-tame.png: the pet panel on the Tame tab, with the chosen creature,
  intelligence rank, tame difficulty, steps needed and tame progress.
- 3d-pet-capture.png: the pet panel on the Capture tab, with a wild creature,
  its capture difficulty and the right capture approach.
- 3d-pet-capture-refusal.png: the pet panel on the Catch Stray tab, with
  another player's strayed pet and the plain refusal line that the viewer is
  too far to catch it.

- 3d-magic-hidden-mark.png: the hidden mark at the far shore edge from a close
  6 metre third-person camera at dusk, with the examine prompt.
- 3d-magic-teacher.png: the wood teacher at the far wood edge from a 12 metre
  third-person camera, with the visit prompt.
- 3d-magic-old-text.png: the old text on its stone lectern at the far wild
  edge from a 20 metre third-person camera at dusk, with the read prompt.
- 3d-magic-light.png: the light spell cast on the shore from a 9 metre
  third-person camera, with the warm orb and its light at the player's tile.
- 3d-magic-panel.png: the magic panel open on the Study tab at the hidden mark
  from an 8 metre third-person camera, with the small practice step and rank
  proof gate from the real server view.

The night option is the Town lighting setting in Options under Graphics: Day is
the warm, bright default, Dusk adds orange low light, and Night adds the dark
blue ambient look with warm lamp pools and long shadows. The numbers in each
caption are the camera distance in metres, the camera pitch in degrees down,
the yaw in degrees around the player, the look height in metres and the camera
height above the ground. Every shot uses a fixed seed, 75 degrees field of view
and 1280 by 720.

The render3d.yml workflow renders these shots on every push to main inside a
virtual display, with no editor and no screen needed, and saves them as the
workflow artifact 3d-world-screenshots. Put your own models in
game/art3d/models/ and textures in game/art3d/textures/; the next render shows them in the pictures.

## Pets outside town

Pets live in a pet house outside town on the wild map, with a pen and a door.
Walk within three tiles of the pet house and the prompt names it. Press Use /
interact to open the pet panel, built in the same style as the forge panel.

The panel has four tabs: My Pets, Tame, Capture and Catch Stray. My Pets shows
each pet, its intelligence rank, loyalty and bond in plain words, its state and
its stray timer. Time spent with a pet raises both loyalty and bond, faster for
low intelligence creatures and slower for high intelligence ones. The server
skill Notice rises by use.

The pet house data, species, six intelligence ranks (normal creatures,
monsters, cryptids, fabled creatures, ancient beasts and created hybrid
animals), strategies and tuning live in game/world/pets.json. Higher
intelligence means harder taming, longer loyalty to build and richer
behaviour.

- Taming needs the right approach for that creature. A tame takes several
  timed steps and trust can fall on a failed step.
- Capturing a wild creature needs it worn down or calm, with the approach its
  intelligence rank calls for.
- A pet that strays too far can be caught and captured by another player.
  Catching a stray needs you to be close and quiet, the stray to be far from
  home, and its owner away. Success changes the pet's owner and tells the old
  owner in the journal.
- A pet that cannot be captured answers with a plain refusal line in the
  panel, such as too far from the stray or the owner is here and calls the pet
  back.

The server owns every pet roll, timer and record. Pet state saves with the
character and comes back on reconnect. There are no cars anywhere in this world.

## Magic

Magic is the hardest knowledge in the game. No starting character knows any
magic. There is no trainer in town and no menu: ways in are few and hidden. A
discovery in a hard-to-reach place (the hidden mark at the far edge of the
shore), a teacher who agrees to take a student (the wood teacher, for a
favour) and an old text (at the far edge of the wilds, for an item) are the
three ways in.

Walk within one tile of a hidden way and a prompt names it. Press Use /
interact to open the magic panel, built in the same style as the forge and pet
panels. The panel has three tabs:

- Ways shows the hidden way at hand and any way already opened. A way needs its
  fitting hour and its price before it opens as a place of learning.
- Study shows the next spell, the small practice step and progress, the rank
  proof gate, the earlier spell and casts needed, study time, the learning
  price and the spell limit. Study, Practice, Show you understand and Learn
  each go to the server as their own action.
- Spells shows every rank with its known state, effect, price and limit, the
  active spell and the cast button.

Learning costs time, study and a price. A lesson makes a server roll; success
raises progress, and a failed lesson burns effort, costs health and can take
the price. Every small practice raises progress by a small percentage, like a
skill piece. Each rank gate needs proof you understand, shown in play: the
first spell is rare, the second comes much later, and an earlier spell cast in
play can be needed for the next proof.

A spell bends a world rule for a moment with a real price and a real limit:

- The lock spell opens the nearest closed door, gate or lever in range for a
  moment, then it closes again when the moment ends.
- The light spell puts a warm light at your tile for a moment, then it fades.
- The wound spell closes a wound for a real health price, once per day.
- The sound spell rings at a place in range for a moment, then it fades.

Every way, roll, cost, cooldown, limit and effect is owned by the server. All
magic names, lines, costs, hours and numbers are placeholder data in
`game/world/magic.json` for Jermont to rename and tune. The headless check
`game/tests/magic_playthrough_check.gd` walks one player through all three
ways, all four ranks and every spell with its price and limit, and prints the
magic playthrough OK line. The 3D magic shots use the normal third-person
camera at different distances from 6 to 20 metres; the player changes the
camera distance in play with `]` and `[`, the mouse wheel, the right stick or
Camera distance in Settings.

## Acting in the town

In connected play the server sends the town actions for the map you are on: a
door on each building, the well on the square marker, the town sign and one
townsperson near the square. Walk within two tiles of one of them and a prompt
appears at the bottom of the screen. It names the action and the key, for
example "E: Talk to Townsperson 1". With a controller the prompt shows the
controller button instead, such as "A: Talk to Townsperson 1". The prompt uses
the existing Use / interact action, so rebinding it in Controls and options
changes the key shown in the prompt.

Press the key to send the action to the server. Every action goes through the
authoritative server: the server checks your map and reach, accepts or rejects
the action, and answers with one plain line that the game shows. The server
refuses an action out of reach with a plain line such as "too far to talk".
The protocol is now 26.

- Talk to the townsperson. The server picks one line from the data by the
  person name and the time of day (morning, day, evening or night). The lines
  are plain greetings and directions to the town's places only.
- Drink at the well on the square marker. It restores a little health through
  the existing health rules. The server keeps a short cooldown, so a second
  drink too soon is refused with "the well needs a moment".
- Read the sign. The server answers with the town name and the tile of the
  square marker.
- Enter a building through its door. The server moves you into a simple
  interior room. Press Use / interact near the door in the room to go back out
  to the street beside the door you used.

The town action data is in game/world/town_actions.json and the interior room
map is game/world/interior.txt. The headless checks cover the prompt in range
and out of range, the server accept and reject for each action, the well
cooldown, the interior room load and the door back to the street.

## Fighting and growing

The training yard sits beside the square. It has two practice targets: a straw
dummy on tile 10, 12 and a sparring post on tile 12, 12. Each has health on
the server, records the damage it takes and resets after 20 seconds. A target
never hurts the player. Walk within two tiles of a target and the prompt names
the strike key and the target health.

Three melee beats map to presses with the existing input bindings:

- Quick press Attack (`F` on keyboard, `X` on controller) is a light strike.
- Hold Attack for at least 350 ms is a heavy strike. It does more harm and
  leaves you open for 1.2 seconds instead of 0.4 seconds.
- Press Pick aimed at the ground (`Space` or left click, `Y` on controller)
  is a sweep. It rolls once and hits both targets in reach for less harm each,
  and leaves you open for 0.8 seconds.

Hit, miss and harm come from server numbers. The accuracy stat is 70 by
default, raised by 3 for each Melee level above 1 and kept between 5 and 95.
The light beat adds 0 accuracy, heavy adds -10 and sweep adds -15. Strength is
2 by default, with a random spread of 1 up or down, so light does 1 to 3
harm, heavy does 4 to 6 and sweep does 1 to 2 per target. A miss shows in the
combat log as a plain line such as "You miss the straw dummy". The client
sends only the beat name and target; any hit, harm, roll or damage the client
sends is refused with "the server owns the training rolls".

Two skills rise by use, with no classes. Melee rises by one level on every
landed hit and raises accuracy by 3 per level above 1. Toughness rises by one
level when the sparring post swings back in a spar, and raises full health by
1 per level above 1. Both start at level 1, cap at level 20, and save on the
character with the rest of the party. The sparring post never lowers your
health when it swings back.

Beating a target gives 5 training experience. The need for the next level is
5 times the current level (5 at level 1 and 10 at level 2, and so on), and level
gain prints a plain line such as "Training level 2.". Once per target per
day, the first landed hit finds one item: a straw wisp from the dummy or a
splinter from the post. Each item has a name, a count and a plain description
and sits in the existing inventory; the existing `drop` command drops it.

Drinking at the well restores a little health and also fills the waterskin by
one charge, up to 3 charges. Using the waterskin restores the same 1 health as
drinking at the well and uses one charge. Type use waterskin or call the
use waterskin action; the server counts every charge and refuses a use at
full health or with no waterskin.

Tuning numbers for Jermont, all in game/world/training.json unless noted:

- Training reach: 2 tiles (x plus y gap).
- Accuracy: base 70, min 5, max 95.
- Melee effect: +3 accuracy per level above 1, max level 20.
- Toughness effect: +1 full health per level above 1, max level 20.
- Beat accuracy: light 0, heavy -10, sweep -15.
- Strength: base 2, random spread 1 (minus 1 to plus 1 on harm).
- Beat strength: light 0, heavy +3, sweep -1.
- Harm bounds: light 1 to 3, heavy 4 to 6, sweep 1 to 2 per target.
- Open time after a beat: light 0.4 seconds, heavy 1.2 seconds, sweep 0.8 seconds.
- Heavy hold threshold on the client: 350 ms.
- Targets: straw dummy at 10, 12 with health 12, reset 20 seconds, no swing
  back, 5 experience, find item-straw-wisp x1; sparring post at 12, 12 with
  health 14, reset 20 seconds, swings back, 5 experience, find item-splinter x1.
- Experience: 5 per level times the current level (beating one target crosses
  level 1 to level 2).
- Finds: 1 item per target per day, first landed hit, day is 1440 game minutes.
- Waterskin: item-waterskin, max 3 charges, health 1 (same as well_health in
  game/world/town_actions.json); well cooldown 20 real seconds.
- Combat log keeps the last 12 training lines; the party log keeps its usual
  short rotation.

## Move

- Click a free tile to walk there. The server finds the path and moves you one
  tile at a time.
- Or use `W`, `A`, `S`, `D` on the keyboard, or the left stick on a controller.
- Press `Escape` or right click to stop walking.
- Press `M` or `Back` to open the map panel.

## Read the map panel

The map panel shows what the server tells your game, in plain words:

- The map name and map id, such as `PLACEHOLDER: Town (town)`.
- Where you stand, such as `You are at 16, 13.`.
- Each exit and its tile, such as `PLACEHOLDER: Wilds at 19, 29`.
- Nearby things you can use, with their state, such as
  `PLACEHOLDER: Town Sign (ready)` or `PLACEHOLDER: Town House Door (open)`.

The server owns the clock, weather, exits and the state of every object. The
map panel only shows what the server sends.

## Travel between the five areas

There are six areas at present. These are current placeholder names:

- `PLACEHOLDER: Town` (`town`): the safe home area with the chapter mark, rest
  spot, work spot, shop, door and chest.
- `PLACEHOLDER: Wilds` (`wild`): the first wild area with creatures.
- `PLACEHOLDER: Market Lane` (`market_lane`): the market, well, sign and gate.
- `PLACEHOLDER: The Wood` (`wood`): the wood with a chest, lever and campfire.
- PLACEHOLDER: The Mill Yard (`mill_yard`): the safe mill yard with wall, roof and tree height fields.
- `PLACEHOLDER: The Shore` (`shore`): the shore with a gate, lever, campfire and standing stone landmark.

Walk onto an exit tile to travel to the next area. You arrive at the matching
return exit tile. Two players cannot arrive on the same return tile at the same
moment; wait a moment and try again if the exit is blocked. Here is one full
route from the current placeholder data:

1. In Town, walk to `19, 29` to enter the Wilds.
2. In the Wilds, walk to `23, 8` to enter The Wood.
3. In The Wood, walk to `0, 8` to enter The Shore.
4. In The Shore, walk to `12, 13` to return to Town.
5. In Town, walk to `1, 15` to enter Market Lane.
6. In Market Lane, walk to `24, 7` to return to Town.

From Town, `38, 15` also goes to The Shore, and `11, 0` in the Wilds returns to
Town. In The Wood, `12, 17` returns to the Wilds. In The Shore, `25, 7` returns
to The Wood. These coordinates are current placeholders and may change.

## Use things

Stand near an object, within four tiles by the sum of the row and column gaps.
The object then appears under Nearby in the map panel. Type `use <id>` or
`interact <id>`, or press `E` on the object's tile when the client offers it.
Current placeholder kinds:

- **Sign**: read a short line. Signs work for every player and repeat.
- **Chest**: take its item once for your own character. Another character can
  still take the same chest once. After that, it says `taken` for you.
- **Door, gate and lever**: change a shared open or closed state. Every player
  near the object sees the same state, and it stays that way until someone
  changes it or the server restarts.
- **Campfire or well**: some give back health; the wood campfire can be lit.
  A lit campfire stays lit for everyone and is saved with the world.
- **Rest spot**: the town rest spot at `14, 14` and the shore rest spot at `17, 10` let you rest.
- **Landmark**: look closely at the shore standing stone inside reach. The first
  look records a discovery in your journal and pays its discovery reward once.
  Later looks repeat the line and pay nothing. A landmark refuses use from
  another area, from too far away, or during a fight.

## Rest

Stand on a rest tile and type `rest` or press `R`. The server heals you
a little at a time while you rest. Rest stops when you are at full health or
when you move, type another command, trade, bank or work. Rest only works in
Town and on the Shore and does not raise skills.

## Work

Walk near the town work spot, within four tiles of tile `26, 13`. Type `work`
or press `G`. One work act raises the existing `PLACEHOLDER: Repair` skill by
one use under the normal skill cap rules. There is a short wait between work
acts, and the server remembers the wait when you log in again. You can work
again after the wait.

## How skills rise

In Unacceptable Online, every skill starts at level 1. Each time you use a skill, it gains one use. At set use counts it rises one level, up to level 5. The skills panel shows a short line with the uses left to the next level, and when a skill rises in play you see one plain line with its new level and the uses needed for the next one. Level 5 is the top level.

A higher skill level gives a bonus to the shown fight percent for hit, block and parry. The same bonus goes into the roll, so the shown percent and the rolled percent stay equal. The percent is always kept between 0 and 100. At the top level the bonus stops growing. The numbers live in game/rpg/skill_rules.json.

## Read the skills panel

Press `K` or D-pad right to open or close the skills panel. You can rebind the
Skills panel action in **Controls and options** like every other control. The
panel stops the world while it is open.

The panel lists every skill with its level and the uses left to the next level.
A fresh skill reads PLACEHOLDER: Run: level 1 (4 uses to next level). Level 5 is
the top level, and a top skill says top level instead of a number. When a skill
rises while the panel is open, the new level shows on the next frame without a
restart or a reopen. The panel reads the same skill lines as the sheet from the
same skill rules in game/rpg/skill_rules.json. An unknown skill in an old save
is skipped, and the panel never shows a negative or empty number.

## Read the character sheet

Press `V` or right stick up to open or close the character sheet panel. You can
rebind the Character sheet action in **Controls and options** like every other
control. The panel stops the world while it is open.

The panel shows your character in one place: stats from the role data,
experience to spend and in total, every skill with its level and the uses left
to the next level, each carried item with its count and its fight effect from
the item data, and one fight carry line. The fight carry line comes from the
same odds code as the fight odds preview, on the same baseline as the manual
odds table, so it never adds a second formula. Every name and number that has
no final value yet is marked as a placeholder in the panel.

A new character, an empty bag and a full bag all read plainly. No items says so
in one line, and a full bag lists every item kind with its count.

## Rare and mystic item caps

In Unacceptable Online, rare and mystic items have a carry cap: the most copies
one character may hold. If you try to buy, take, withdraw, trade for or receive
a rare or mystic item past your carry cap, the action is refused with one plain
line naming the item and its cap. Nothing moves and the item is never silently
dropped. Banked items are not carried, so they do not count toward the cap.
The caps are placeholders for Jermont to set and live in
`game/rpg/rare_limits.json`; see `docs/RARE-LIMITS.md` for the plain rules.

## Trade with the shop

Walk near the shop tile at `27, 13`, within four tiles. Type `shop` or press
`P` to see your wallet, the shop stock and each price in the placeholder money
`PLACEHOLDER: Coin`. Then:

- Type `talk shopkeeper` to hear the shopkeeper's greeting and the list of what it sells.
- Type `buy <item> [count]` to buy one or more items if the shop has stock and you can pay.
- Type `sell <item> [count]` to sell one or more held items for the sell price.
- The shop stock starts low, comes back over time from the restock table, and
  is shared by every player. The table ships with item-might 1 unit / 60 s,
  item-wits 1 unit / 90 s, item-rest 1 unit / 120 s, and cap 6. When stock
  comes back, players within 4 tiles of the shop get one plain world line of
  the form "shop restocked <item> x<units>" (for example
  "shop restocked item-might x1"), and the server log gets the same line. A
  backwards clock jump gives no stock. At the cap no stock is added and no line
  is sent. Your wallet and inventory
  belong to your character alone. If the shop has only some of the count you
  ask for, it says "the shop has only N of that".
- The shop view also shows when each item comes back. Each shop row has a
  restock_in field with the whole seconds until the next unit, 0 when the item
  is at the cap or has no restock row. Each row also shows a short plain line
  like "item-might: back in 35 s.", "item-might: at cap." when the stock is
  full, or "item-might: full." when nothing can come back. The line is in the
  shop view lines and text too. The wait uses the same server clock as the
  restock, so it matches the refill.

## Fight

- Press `F` or `X` next to the training partner in Town for a practice fight.
- In a wild area, stand next to a creature and type `fight creature` to start
  a fight with it.
- Type `fight <name>` to challenge a nearby player. The other player types
  `fight accept` or `fight decline`.
- In a fight, use moves `1` to `0` on the keyboard (or the controller buttons)
  and press `Space` to parry. The server rolls every result.
- If you lose a creature fight, you return to your last safe town tile. Your
  health stays saved until you rest or use something that gives health.

The coarse table below shows percent to land / percent to block for the first
move of each kind against each opponent posture at close distance, with fresh
fighters, no item, skill or progress bonus, no environment change and the
opponent in a wind-up. The number on screen is the real chance: the fight
shows the same percent it rolls.

| Your move | Opponent press | Opponent hold | Opponent give ground |
| --- | --- | --- | --- |
| Press | 74 / 40 | 84 / 50 | 64 / 30 |
| Hold | 62 / 30 | 72 / 40 | 82 / 50 |
| Give ground | 80 / 50 | 70 / 30 | 60 / 40 |

The values are in `game/tables/odds.json` and come from the fight code through
`tools/make_odds_table.py`.

## Read the fight percents

During a fight, the odds preview shows your current choice against the
opponent's visible tell. It shows the percent to land your choice and the
percent to block or avoid the opponent's possible action. It also shows the
posture triangle: press beats hold, hold beats ground, ground beats press.

The numbers come from the same odds code the fight rolls with and from
`game/tables/odds.json`; the preview adds no number of its own. Every new
label is marked as a placeholder. When the opponent hides their intent, the
preview marks the posture as a set and shows a range with one line for each
posture the tell allows. It never shows the hidden choice.

## Party

- Type `party <name>` to invite a nearby player to your party. The invited
  player types `party accept` or `party decline`.
- Type `party leave` to leave your party, or `party kick <name>` as the leader
  to remove a member.
- A party holds up to four players, a player can be in only one party, and an
  invite expires after 30 seconds.
- When you or a party member starts a fight with a wild creature, every party
  member on the same map within four tiles joins one shared fight against the
  same creature. Each member acts on their own turn with the usual fight
  commands. Moving out of reach or leaving the party drops only that member
  out of the fight.
- The killing member gets the usual skill use and the one item drop. Every
  present member who took part gets one plain share line in the fight result,
  and the item is never duplicated.

## Event schedule

The server has a repeating event schedule. Your game receives the events that
are active now, the next event, and how early its notice appears. Current
placeholder events:

- `PLACEHOLDER: Market Evening Hours` (`PLACEHOLDER market evening`): every
  game day from 18:00 to 20:00. The town market stays open late.
- `PLACEHOLDER: Evening Rest Bonus` (`PLACEHOLDER rest evening`): every day
  from 19:00 to 22:00. Rest gives extra health.
- `PLACEHOLDER: Morning Work Bonus` (`PLACEHOLDER work morning`): every day
  from 12:00 to 14:00. The wait between work acts is shorter.
- `PLACEHOLDER: Wild Creature Surge` (`PLACEHOLDER wild surge`): day 6 of each
  week from 12:00 to 15:00. One extra wild creature appears.
- `PLACEHOLDER: Town Gather Node` (`PLACEHOLDER gather day`): day 5 only from
  10:00 to 12:00. A small gather pile appears in Town.

- `PLACEHOLDER: Mill Yard Gather` (`PLACEHOLDER mill gather`): every game day
  in The Mill Yard from 07:00 to 08:00. A gather pile appears in the yard.
- `PLACEHOLDER: Mill Yard Work` (`PLACEHOLDER mill work`): every game day in
  The Mill Yard from 10:00 to 11:00. Mill work waits a little less between acts.

When an event is on in your place, the town view shows one plain line for it.
Press `J` or D-pad left, or press the Take part button, to join once. Joining
gives one small real result: one item or one skill use. A second join is
refused plainly, and the join state is saved in event_join_state.json beside
routine_state.json, so a restart does not give it twice.

## The Mill Yard

PLACEHOLDER: The Mill Yard (`mill_yard`) is a safe new place. In Town, walk
to `20, 0` to enter The Mill Yard. In The Mill Yard, `9, 13` returns to Town.
It has walls, a roof and trees that use the map height fields.

The server clock starts at day 1, 6:40 and moves one game minute per real
second. Event names, hours, effects and join results are placeholder data in
`game/world/events.json` and can change without code edits.

## Forging and weapons

The forge station stands on the town pavement just east of the crossing, in
front of the open ground on the north side of Main Street. Walk within two
tiles and press E (or the controller button shown in the prompt) to open the
forge view. Pick a design, a head, guard and grip, a material for each part, a
heat and a quench, then press Make the weapon. Parts and materials come from
the character's own stock; a material with none in stock is marked plainly,
and a design not yet discovered shows a plain not discovered line. Weapon
Smithing rises by one use on each forge, enhance or harden action.

The same panel has a Weapons tab that lists each weapon with weight, reach,
speed, damage band, poise, wear, repair need and traits in plain words. The
trait list is read from the server view. The Enhance and Harden tabs show the
cost and the risk before the button: enhance spends folded steel and time with
a failure risk, and harden changes the weapon step by step up to the data
limit. A gun item in the Weapons tab shows the guard and law refusal in plain
words; a gun never appears in the forge design list or in a shop list. The
weapon data lives in game/world/weapons.json, and the server view feeds every
name, count and trait the panel shows.

## Townsperson lines for Jermont to replace

Every line below is placeholder text in game/world/town_actions.json for the
townsperson near the square, Townsperson 1. Replace them with the final text.

- Morning: Good morning. Market Lane is west along the road.
- Morning: Morning. The mill yard is north of the square.
- Day: Hello. The shore is east along the road.
- Day: Good day. The wilds are south through the gate.
- Evening: Good evening. The lamps are lit around the square.
- Evening: Evening. The market lane is west of the square.
- Night: Late night. The lamps still light the square.
- Night: The town is quiet now. The wilds wait south through the gate.
