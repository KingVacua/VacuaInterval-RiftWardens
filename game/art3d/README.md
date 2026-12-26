# 3D art drop-in folder

The world of Unacceptable Online is 3D. The main scene opens the 3D world from
`game/world3d/world_3d.tscn`: a ground plane, a sun light, a sky background, a
third-person camera and a 3D player body. No art binary is needed for the world
to run; the scene ships with simple shapes made in code.

This folder is the clear place where 3D models and textures drop in. No code
change is needed.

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
