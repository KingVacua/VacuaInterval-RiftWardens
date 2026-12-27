# 3D art drop-in folder

The world of Unacceptable Online is 3D. Solo play and connected play open the
same 3D world from `game/world3d/world_3d.tscn`: a ground plane, a sun light, a
sky background, a third-person camera and a 3D player body. In connected play
the local player spawns at the server tile, other online players appear as 3D
bodies at their server tiles, and the camera follows the local player.

This folder is the clear place where 3D models and textures drop in. No code
change is needed.

## What you should see

- A flat ground plane, 60 by 60 metres, centred at the origin.
- A 2 metre tall capsule player body, 0.8 metres wide, standing on the ground.
- A third-person camera behind the player. At the default Camera distance of
  12 metres the camera sits about 7.3 metres above the ground and looks down
  25 degrees at the player. The field of view is 75 degrees.
- Camera distance can be set from 6 to 20 metres. The default is 12 metres.
- The ground maps one server tile to 1.5 metres. The tile grid is 40 by 30
  tiles and is centred on the origin; town tile 0, 0 starts at the top left of
  that grid.
- With empty or missing art folders, the simple placeholder body and ground
  stay in use and the game logs one line that starts with PLACEHOLDER 3D.

No art binary is needed for the world to run; the scene ships with the simple
placeholder body and ground meshes.

## See the 3D world

The 3D world builds the town from the same map data as the 2D town view: ground
tiles, box buildings with roofs, walls, lamps, trees, fences, props and a square
marker. It also builds the shore map from its own map data and the server data:
sand and rock beside the water, the standing stone, the gate and lever, the rest
spot and the exit arches on the routes to town and to the wood. A model file
named after a kind replaces the plain shape for that kind.
The night option is the Town lighting setting in Options under Graphics: it picks
Day (the warm default), Dusk or Night (dark blue ambient, warm lamp pools and
long shadows).

Pets outside town live in the pet house on the wild map, built from the same
palette shapes: a cabin with a door and a fenced pen. Pets stand in the world
as palette shapes from the server pets view and show their stray timer in plain
words. The pet house data is in
game/world/pets.json.

Hidden ways into magic stand on the shore, wood and wild maps from
`game/world/magic.json` as plain palette shapes: a low stone mark with a faint
rune on the shore, a waiting teacher figure with a staff in the wood and an old
text on a stone lectern in the wild. Active spells draw as palette shapes from
the server magic view: a warm orb and light for the light spell, rings for the
sound spell and a rune beam at an opened lock. No car is part of any site.

Pictures of the real 3D world are in docs/screenshots/3d/. The caption file
docs/screenshots/3d/README.md lists each shot, its camera numbers and what the
numbers mean. The forty-three shots are:

- 3d-world-default.png: the default third-person view of one player at 12
  metres.
- 3d-world-close.png: a low-angle close view at 6 metres.
- 3d-world-far.png: a high-angle far view at 20 metres.
- 3d-world-two-players.png: two player bodies, Ash and Fen, with the plain
  name labels shown above both bodies.
- 3d-town-square-low.png: the square from a low angle at 8 metres.
- 3d-town-street-side.png: a street from the side at 12 metres.
- 3d-town-rooftops-high.png: the rooftops from high at 20 metres.
- 3d-town-two-players-street.png: two players on the town street.
- 3d-town-night.png: the night look at the square.
- 3d-town-wall-corner.png: a close view of a wall corner at 5.5 metres.
- 3d-town-prompt-square.png: the action prompt on screen at the square.
- 3d-town-interior.png: the simple interior room with the door back out.
- 3d-town-training-yard.png: the training yard with the straw dummy and
  sparring post, their health labels and the strike prompt.
- 3d-town-training-combat-log.png: the combat log after a heavy strike and a
  miss.
- 3d-town-skills-panel.png: the skills panel with the Melee and Toughness
  levels.
- 3d-settings-controls.png: the Settings screen with its Controls tab.
- 3d-settings-display.png: the Settings screen with its Display tab.
- 3d-manual.png: the scrollable in-game player manual.
- 3d-shore-arrival.png: the shore from the arrival path, with sand beside
  water, rock outcrops and the standing stone.
- 3d-shore-stone-close.png: the standing stone up close with its soft rune and
  the examine prompt.
- 3d-shore-rest.png: the shore rest spot at its map rest tile.
- 3d-shore-gate-closed.png: the shore gate closed.
- 3d-shore-gate-open.png: the shore gate opened by the server.
- 3d-shore-stone-found.png: the standing stone after the server discovery.
- 3d-shore-back-to-town.png: the view back toward town with the exit arch.
- 3d-forge-in-town.png: the forge station from the town street, with its fire,
  anvil and quench barrel.
- 3d-forge-close.png: the forge station up close with the use prompt.
- 3d-forge-view-parts.png: the forge view with every choice picked and ready.
- 3d-forge-weapon-panel.png: a finished weapon with its plain stats and traits.
- 3d-forge-traits.png: the trait list in the weapon panel.
- 3d-forge-enhance.png: the enhance step with its cost and risk.
- 3d-forge-harden.png: the harden step with its cost and risk.
- 3d-forge-law-refusal.png: a gun item with its plain law refusal.
- 3d-pet-house.png: the pet house outside town on the wild map, with its pen,
  door, visible pets as palette shapes and the visit prompt.
- 3d-pet-panel.png: the pet panel on My Pets, with loyalty and bond in plain
  words.
- 3d-pet-tame.png: the pet panel on the Tame tab with the creature's rank and
  tame progress.
- 3d-pet-capture.png: the pet panel on the Capture tab with the creature's
  capture difficulty and approach.
- 3d-pet-capture-refusal.png: the pet panel on the Catch Stray tab with a
  plain refusal line.

- 3d-magic-hidden-mark.png: the hidden mark on the shore at 6 metres with the
  examine prompt.
- 3d-magic-teacher.png: the wood teacher at 12 metres with the visit prompt.
- 3d-magic-old-text.png: the old text in the wild at 20 metres at dusk with
  the read prompt.
- 3d-magic-light.png: the light spell cast on the shore at 9 metres with the
  warm orb and light.
- 3d-magic-panel.png: the magic panel open on the Study tab at 8 metres from
  the hidden mark.

The workflow `.github/workflows/render3d.yml` renders these shots on every
push to main inside a virtual display, with no editor and no screen needed,
and saves them as the workflow artifact 3d-world-screenshots. Put your own
models in game/art3d/models/ and textures in game/art3d/textures/; the next render shows them in the pictures.

## Models

Put 3D model files in `game/art3d/models/`. The world loads every file with one
of these endings when it starts, in sorted file name order, and adds it under
the Models node:

- `.glb` and `.gltf` (loaded at run time with GLTFDocument)
- `.obj`
- `.tscn` and `.scn` (Godot scenes)

A file that cannot be read is skipped; it never stops the world from loading.
The Models node sits at the world origin, so a model's own position in the
file places it on the ground. The ground plane is 60 by 60 metres, centred at
the origin, with the top at height 0.

Some file names fill a town art slot instead of loading under the Models node.
Name a model after the kind: `building`, `lamp`, `car`, `bench`, `bin`, `fence`,
`sign`, `tree` or `square`, with any of the endings above. The town uses that
model for every object of that kind. Any kind with no model keeps its plain
shape and the game logs one PLACEHOLDER 3D line for that kind.

## Textures

Put texture files in `game/art3d/textures/`. These names are used by the world:

- `ground.png` (or `.jpg`, `.jpeg`, `.webp`, `.svg`): goes on the ground plane.
- `player.png` (same endings): goes on the 3D player body.

Any other texture file in this folder can be used by a model file. A texture
with a bad file type or a broken image is skipped.

## Check the folder

`game/tests/world3d_check.gd` loads the 3D world, checks the light, ground,
camera and player body, moves the player, changes the camera distance and loads
a test model and test texture from `game/tests/fixtures/art3d/`. The same check
runs inside `world_check.gd` in the CI headless job.
