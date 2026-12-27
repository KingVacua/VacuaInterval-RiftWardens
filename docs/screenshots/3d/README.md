# 3D world screenshots

These are real frames from the 3D world of Unacceptable Online
(`game/world3d/world_3d.tscn`). The workflow `.github/workflows/render3d.yml`
renders them on every push to main inside a virtual display with the normal
OpenGL renderer, and saves them as the artifact `3d-world-screenshots`.
`sh game/tools/render_3d_shots.sh` makes the same files on a machine with Godot
4.4 and xvfb.

The shots use a fixed random seed (44), fixed player tiles and fixed camera
settings, so repeated renders give the same pictures. The town is built from
the same map data as the 2D town view: roads, pavements, grass, water, box
buildings with roofs and lit windows, fences, lamp posts, trees, props and a
square marker at the map mark tile, all on the 60 by 60 metre playable ground.
The shore shots come from the shore map and the server data: sand and rock
beside the water, the standing stone, the gate and lever, the rest spot and the
exit arches, drawn on the same ground plane. The day look uses a warm sun at rotation
(-38, -52, 0) degrees with shadows on and a low side angle for long shadows.
The night look uses dark blue ambient light, warm lamp pools, lit windows and a
low sun for long shadows. The camera field of view is 75 degrees in every shot.
Each frame is held for 10 frames and then saved at 1280 by 720.

## What the numbers mean

- Camera distance: how far the camera sits from the point it looks at, in metres.
- Camera pitch: how many degrees the camera looks down.
- Camera yaw: how many degrees the camera swings around the player.
- Look height: how far above the player's feet the camera aims, in metres.
- Camera height: how far above the ground the camera sits, in metres.
- Town lighting: the Town lighting setting in Options under Graphics (Day, Dusk
  or Night). Day is the default; Night is used only for the night shot.

## Shots

### Default third-person view

![Default third-person view of the player on the town street](3d-world-default.png)

One player body, Ash, on the town street at the default camera distance.

- Town lighting: Day
- Camera distance: 12 m
- Camera pitch: 25 degrees down
- Camera yaw: 0 degrees
- Look height: 1.2 m above the ground
- Camera height: about 7.3 m above the ground

### Close low-angle view

![Close low-angle view of the player](3d-world-close.png)

One player body at the closest camera distance. The low angle puts the figure
against the sky line and shows the body, facing mark and name label.

- Town lighting: Day
- Camera distance: 6 m
- Camera pitch: 14 degrees down
- Camera yaw: 28 degrees
- Look height: 1.35 m above the ground
- Camera height: about 3.8 m above the ground

### Far high-angle view

![Far high-angle view of the player and town](3d-world-far.png)

One player body at the farthest camera distance, with the town blocks and the
long diagonal shadow in view.

- Town lighting: Day
- Camera distance: 20 m
- Camera pitch: 36 degrees down
- Camera yaw: -24 degrees
- Look height: 1.2 m above the ground
- Camera height: about 14 m above the ground

### Two players in connected play

![Two player bodies with name labels on the town street](3d-world-two-players.png)

Two player bodies, Ash and Fen, on the town street in connected play, with a
plain name label above each body.

- Town lighting: Day
- Camera distance: 11 m
- Camera pitch: 22 degrees down
- Camera yaw: 8 degrees
- Look height: 1.15 m above the ground
- Camera height: about 6.3 m above the ground

### Square from a low angle

![Low-angle view of the town square](3d-town-square-low.png)

The town square from a low angle at the map mark tile, with the building
fronts, the square marker and the lamp posts.

- Town lighting: Day
- Camera distance: 8 m
- Camera pitch: 8 degrees down
- Camera yaw: 0 degrees
- Look height: 1.5 m above the ground
- Camera height: about 3.6 m above the ground

### Street from the side

![Side view along the east-west town street](3d-town-street-side.png)

A side view along the east-west street with the road, pavement, building
fronts, car and props built from the map data.

- Town lighting: Day
- Camera distance: 12 m
- Camera pitch: 18 degrees down
- Camera yaw: 75 degrees
- Look height: 1.4 m above the ground
- Camera height: about 6.1 m above the ground

### Rooftops from high

![High view over the town rooftops](3d-town-rooftops-high.png)

A high view over the town showing both roof blocks, the cross road, the fenced
trees and the pond laid out from the 2D map.

- Town lighting: Day
- Camera distance: 20 m
- Camera pitch: 55 degrees down
- Camera yaw: 0 degrees
- Look height: 2 m above the ground
- Camera height: about 19.4 m above the ground

### Two players on a street

![Two player bodies on the town street with buildings behind them](3d-town-two-players-street.png)

Two player bodies, Ash and Fen, on the town street in connected play with
buildings behind them.

- Town lighting: Day
- Camera distance: 11 m
- Camera pitch: 20 degrees down
- Camera yaw: 20 degrees
- Look height: 1.3 m above the ground
- Camera height: about 6.1 m above the ground

### Night look

![Night view of the town square with warm lamp pools](3d-town-night.png)

The night look at the town square: dark blue ambient light, warm lamp pools,
lit windows and long shadows.

- Town lighting: Night
- Camera distance: 12 m
- Camera pitch: 22 degrees down
- Camera yaw: 12 degrees
- Look height: 1.3 m above the ground
- Camera height: about 6.8 m above the ground

### Close view of a wall corner

![Close view of a building wall corner](3d-town-wall-corner.png)

A close view of a building wall corner so the box wall shape, roof edge and the
blocked tile next to the player read clearly.

- Town lighting: Day
- Camera distance: 5.5 m
- Camera pitch: 12 degrees down
- Camera yaw: 35 degrees
- Look height: 1.6 m above the ground
- Camera height: about 3.7 m above the ground

### Prompt on screen at the square

![Prompt on screen at the square](3d-town-prompt-square.png)

Connected play at the square: the action prompt line names the action and the
interact key, the square marker sits under the player and the townsperson
stands nearby.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 18 degrees down
- Camera yaw: 20 degrees
- Look height: 1.4 m above the ground
- Camera height: about 4.2 m above the ground

### Interior room

![Interior room inside a town building](3d-town-interior.png)

The simple interior room inside a town building: pavement floor, walls, the
door back to the street and the prompt for the way out.

- Town lighting: Day
- Camera distance: 7 m
- Camera pitch: 20 degrees down
- Camera yaw: 0 degrees
- Look height: 1.3 m above the ground
- Camera height: about 3.7 m above the ground

### Training yard with a target and its health

![Training yard with a target and its health](3d-town-training-yard.png)

The training yard beside the square: the straw dummy and sparring post with
their plain name and health labels, and the strike prompt for the straw dummy
with the attack key and target health.

- Town lighting: Day
- Camera distance: 10 m
- Camera pitch: 22 degrees down
- Camera yaw: 0 degrees
- Look height: 1.3 m above the ground
- Camera height: about 5.0 m above the ground

### Combat log after a heavy strike with a miss

![Combat log after a heavy strike with a miss](3d-town-training-combat-log.png)

The combat log panel after a heavy strike on the straw dummy and a light miss:
the log shows the heavy hit and the plain miss line, and the dummy label shows
its reduced health.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 18 degrees down
- Camera yaw: -15 degrees
- Look height: 1.3 m above the ground
- Camera height: about 4.1 m above the ground

### Skills panel with Melee and Toughness levels

![Skills panel with Melee and Toughness levels](3d-town-skills-panel.png)

The real skills panel over the town after practice in the yard: the ordinary
skill rows plus the server training rows for Melee and Toughness with their
levels, uses and effects.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 18 degrees down
- Camera yaw: 0 degrees
- Look height: 1.3 m above the ground
- Camera height: about 4.1 m above the ground

### Settings screen, Controls tab

![Settings screen with the Controls tab](3d-settings-controls.png)

The Settings screen over the 3D town with its Controls tab: one row per action
with the current key and gamepad button, and the Reset to defaults button.

- Town lighting: Day
- Camera distance: 10 m
- Camera pitch: 20 degrees down
- Camera yaw: 0 degrees
- Look height: 1.3 m above the ground

### Settings screen, Display tab

![Settings screen with the Display tab](3d-settings-display.png)

The Settings screen with its Display tab: UI scale from 75 to 150 percent,
window mode, vertical sync and render distance near, normal or far.

- Town lighting: Day
- Camera distance: 10 m
- Camera pitch: 20 degrees down
- Camera yaw: 0 degrees
- Look height: 1.3 m above the ground

### In-game manual

![The scrollable in-game player manual](3d-manual.png)

The in-game player manual in plain words over the 3D town. It scrolls with the
mouse wheel, keyboard and gamepad.

- Town lighting: Day
- Camera distance: 10 m
- Camera pitch: 20 degrees down
- Camera yaw: 0 degrees
- Look height: 1.3 m above the ground

### Shore from the arrival path

![The shore from the arrival path with the standing stone in view](3d-shore-arrival.png)

The shore from the arrival path: sand and rock beside the water, the water edge
beside the shore path, rock outcrops in the shallows and the standing stone in
view. The map is the same data as the 2D shore view.

- Town lighting: Day
- Camera distance: 12 m
- Camera pitch: 24 degrees down
- Camera yaw: 38 degrees
- Look height: 1.5 m above the ground
- Camera height: about 7.4 m above the ground

### Standing stone up close

![The shore standing stone up close with the examine prompt](3d-shore-stone-close.png)

The shore standing stone at its map tile up close: a tall weathered monolith
with a soft rune on its face and the examine prompt on screen, from the server
interactive data.

- Town lighting: Day
- Camera distance: 6 m
- Camera pitch: 12 degrees down
- Camera yaw: -20 degrees
- Look height: 2 m above the ground
- Camera height: about 4.2 m above the ground

### Shore rest spot

![The shore rest spot at its map rest tile](3d-shore-rest.png)

The shore rest spot at the map rest tile: a clear bed mark with frame, blanket
and pillow, the same mark as the town rest spot, beside the shore campfire.

- Town lighting: Day
- Camera distance: 8 m
- Camera pitch: 24 degrees down
- Camera yaw: 0 degrees
- Look height: 1.2 m above the ground
- Camera height: about 5.5 m above the ground

### Shore gate closed

![The shore gate closed with its bars across the opening](3d-shore-gate-closed.png)

The shore gate closed as the server view says: the bars span the opening
between the posts and the use prompt names the gate.

- Town lighting: Day
- Camera distance: 8 m
- Camera pitch: 16 degrees down
- Camera yaw: -30 degrees
- Look height: 1.2 m above the ground
- Camera height: about 4.4 m above the ground

### Shore gate open

![The shore gate after the server opened it](3d-shore-gate-open.png)

The shore gate after the server opened it: the bars swing aside and the
opening is clear.

- Town lighting: Day
- Camera distance: 8 m
- Camera pitch: 16 degrees down
- Camera yaw: -30 degrees
- Look height: 1.2 m above the ground
- Camera height: about 4.4 m above the ground

### Standing stone after the discovery

![The shore standing stone after the server discovery](3d-shore-stone-found.png)

The standing stone after the server discovery: the rune glows bright and the
examine prompt is still shown. The server answer line names the discovery.

- Town lighting: Day
- Camera distance: 6 m
- Camera pitch: 12 degrees down
- Camera yaw: -20 degrees
- Look height: 2 m above the ground
- Camera height: about 4.2 m above the ground

### View back toward town

![The view back toward town from the shore path](3d-shore-back-to-town.png)

The view back toward town from the shore path: the ground path, the town exit
arch and its plain label, with the shore edge beside the path.

- Town lighting: Day
- Camera distance: 12 m
- Camera pitch: 22 degrees down
- Camera yaw: 170 degrees
- Look height: 1.5 m above the ground
- Camera height: about 7.0 m above the ground

### Forge in town

![The forge station on the town street](3d-forge-in-town.png)

The forge station on the town street from a few tiles away: the stone hearth
with its orange fire, the dark anvil on its stand and the quench barrel beside
the pavement. Standing near the forge shows the use prompt.

- Town lighting: Day
- Camera distance: 6 m
- Camera pitch: 16 degrees down
- Camera yaw: -68 degrees
- Look height: 1.15 m above the ground
- Camera height: about 2.8 m above the ground

### Forge up close

![The forge station up close near the forge tile](3d-forge-close.png)

The forge station up close near the forge tile: hearth, flame, anvil, quench
barrel, its plain name label and the use prompt on screen.

- Town lighting: Day
- Camera distance: 5.5 m
- Camera pitch: 16 degrees down
- Camera yaw: -35 degrees
- Look height: 1 m above the ground
- Camera height: about 2.5 m above the ground

### Forge view with parts chosen

![The forge view with every choice picked](3d-forge-view-parts.png)

The forge view open with a design, head, guard and grip chosen, a material
for each part, heat and quench chosen, and the make button ready.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 20 degrees
- Look height: 1.3 m above the ground
- Camera height: about 4.4 m above the ground

### Finished weapon panel

![A finished weapon in the weapon panel](3d-forge-weapon-panel.png)

A finished weapon in the weapon panel: weight, reach, speed, damage band,
poise, wear, repair need and traits in plain words.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 20 degrees
- Look height: 1.3 m above the ground
- Camera height: about 4.4 m above the ground

### Trait list

![The trait list in the weapon panel](3d-forge-traits.png)

The trait list in the weapon panel, read from the server trait rows, with one
plain line per trait.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 20 degrees
- Look height: 1.3 m above the ground
- Camera height: about 4.4 m above the ground

### Enhance step

![The enhance step with its cost and risk](3d-forge-enhance.png)

The enhance step in the weapon panel with its material cost and failure risk
shown before the enhance button.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 20 degrees
- Look height: 1.3 m above the ground
- Camera height: about 4.4 m above the ground

### Harden step

![The harden step with its step number, cost and risk](3d-forge-harden.png)

The harden step in the weapon panel with its step number, cost and trade-off
risk shown before the harden button.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 20 degrees
- Look height: 1.3 m above the ground
- Camera height: about 4.4 m above the ground

### Law refusal on a gun item

![A gun item in the weapon panel with the law refusal](3d-forge-law-refusal.png)

A gun item in the weapon panel with the guard and law refusal in plain words
from the server gun rule, and the open-carry line.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 20 degrees
- Look height: 1.3 m above the ground
- Camera height: about 4.4 m above the ground

### The pet house on the wild map

![The pet house outside town with its pen and visible pets](3d-pet-house.png)

The pet house outside town on the wild map: cabin, door, fenced pen with beds
and two visible pets as palette shapes, with the visit prompt.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 38 degrees
- Look height: 1.0 m above the ground
- Camera height: about 4.2 m above the ground

### The pet panel on My Pets

![The pet panel on My Pets with loyalty and bond in plain words](3d-pet-panel.png)

The pet panel open on My Pets: the pet house, the pet's name and intelligence
rank, loyalty and bond in plain words, state and stray timer.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 38 degrees
- Look height: 1.0 m above the ground
- Camera height: about 4.2 m above the ground

### The pet panel on the Tame tab

![The pet panel on the Tame tab with tame progress](3d-pet-tame.png)

The pet panel on the Tame tab: a chosen creature, its intelligence rank, tame
difficulty, steps needed, tame progress and approach.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 38 degrees
- Look height: 1.0 m above the ground
- Camera height: about 4.2 m above the ground

### The pet panel on the Capture tab

![The pet panel on the Capture tab with capture difficulty and approach](3d-pet-capture.png)

The pet panel on the Capture tab: a wild creature with its capture difficulty,
the right capture approach and the separate capture button.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 38 degrees
- Look height: 1.0 m above the ground
- Camera height: about 4.2 m above the ground

### The Catch Stray tab with a plain refusal

![The pet panel on Catch Stray with a plain refusal line](3d-pet-capture-refusal.png)

The pet panel on the Catch Stray tab: another player's strayed pet shown with
its owner away and a plain refusal line saying the viewer is too far to catch
it.

- Town lighting: Day
- Camera distance: 9 m
- Camera pitch: 20 degrees down
- Camera yaw: 38 degrees
- Look height: 1.0 m above the ground
- Camera height: about 4.2 m above the ground

### The hidden mark on the shore

![The hidden mark on the shore at dusk](3d-magic-hidden-mark.png)

The hidden mark at the far shore edge from a close 6 metre third-person camera
at dusk: a low stone cairn with a faint rune, no shop sign and the examine
prompt.

- Town lighting: Dusk
- Camera distance: 6 m
- Camera pitch: 16 degrees down
- Camera yaw: -28 degrees
- Look height: 1.0 m above the ground
- Camera height: about 2.7 m above the ground

### The wood teacher

![The wood teacher at the far wood edge](3d-magic-teacher.png)

The wood teacher waiting at the far wood edge from a 12 metre third-person
camera in daylight: a plain cloaked figure with a staff, the visit prompt and
the opened way in.

- Town lighting: Day
- Camera distance: 12 m
- Camera pitch: 20 degrees down
- Camera yaw: -35 degrees
- Look height: 1.2 m above the ground
- Camera height: about 5.3 m above the ground

### The old text in the wild

![The old text on its stone lectern at dusk](3d-magic-old-text.png)

The old text on its stone lectern at the far wild edge from a 20 metre
third-person camera at dusk, with the read prompt and the opened way in.

- Town lighting: Dusk
- Camera distance: 20 m
- Camera pitch: 30 degrees down
- Camera yaw: -30 degrees
- Look height: 1.2 m above the ground
- Camera height: about 11.2 m above the ground

### The light spell on the shore

![The light spell cast on the shore](3d-magic-light.png)

The light spell cast on the shore from a 9 metre third-person camera: a warm
orb and its light at the player's tile after a real server cast, with its item
price paid and its 40 second limit showing.

- Town lighting: Dusk
- Camera distance: 9 m
- Camera pitch: 18 degrees down
- Camera yaw: -22 degrees
- Look height: 1.1 m above the ground
- Camera height: about 3.9 m above the ground

### The magic panel on the Study tab

![The magic panel open on the Study tab](3d-magic-panel.png)

The magic panel open on the Study tab at the hidden mark from an 8 metre
third-person camera: the hidden way, the small practice step and progress, the
rank proof gate, study time, learning price and spell limit from the real
server view.

- Town lighting: Dusk
- Camera distance: 8 m
- Camera pitch: 18 degrees down
- Camera yaw: -22 degrees
- Look height: 1.1 m above the ground
- Camera height: about 3.6 m above the ground

## Use your own models

Put 3D models in `game/art3d/models/` and textures in `game/art3d/textures/`.
A model named after a town kind (`building`, `lamp`, `car`, `bench`, `bin`,
`fence`, `sign`, `tree` or `square`) replaces the plain shape for that kind.
The 3D world loads them at start, so the next render shows them in these shots.
With empty folders, the simple placeholder body, ground and town shapes stay in
use. See `game/art3d/README.md`.
