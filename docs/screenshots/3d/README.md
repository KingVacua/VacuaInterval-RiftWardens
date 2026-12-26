# 3D world screenshots

These are real frames from the 3D world of Unacceptable Online
(`game/world3d/world_3d.tscn`). The workflow `.github/workflows/render3d.yml`
renders them on every push to main inside a virtual display with the normal
OpenGL renderer, and saves them as the artifact `3d-world-screenshots`.
`sh game/tools/render_3d_shots.sh` makes the same files on a machine with Godot
4.4 and xvfb.

The shots use a fixed random seed (44), fixed player tiles and fixed camera
settings, so repeated renders give the same pictures. The sun is fixed at rotation (-38, -52, 0) degrees with warm
light, shadows on and a low side angle for long shadows. The camera field of
view is 75 degrees in every shot. Each frame is held for 10 frames and then
saved at 1280 by 720.

## Shots

### Default third-person view

![Default third-person view of the player](3d-world-default.png)

One player body, Ash, on the 60 by 60 metre playable ground. This is the normal
third-person view at the default camera distance.

- Camera distance: 12 m
- Camera pitch: 25 degrees down
- Camera yaw: 0 degrees
- Look height: 1.2 m above the ground
- Camera height: about 7.3 m above the ground

### Close low-angle view

![Close low-angle view of the player](3d-world-close.png)

One player body at the closest camera distance. The low angle puts the figure
against the sky line and shows the body, facing mark and name label.

- Camera distance: 6 m
- Camera pitch: 14 degrees down
- Camera yaw: 28 degrees
- Look height: 1.35 m above the ground
- Camera height: about 3.8 m above the ground

### Far high-angle view

![Far high-angle view of the player](3d-world-far.png)

One player body at the farthest camera distance. The high angle makes the
figure small in the big world and shows the long diagonal shadow.

- Camera distance: 20 m
- Camera pitch: 36 degrees down
- Camera yaw: -24 degrees
- Look height: 1.2 m above the ground
- Camera height: about 14 m above the ground

### Two players in connected play

![Two player bodies with name labels](3d-world-two-players.png)

Two player bodies, Ash and Fen, on the ground in connected play, with a plain
name label above each body.

- Camera distance: 11 m
- Camera pitch: 22 degrees down
- Camera yaw: 8 degrees
- Look height: 1.15 m above the ground
- Camera height: about 6.3 m above the ground

## Use your own models

Put 3D models in `game/art3d/models/` and textures in `game/art3d/textures/`.
The 3D world loads them at start, so the next render shows them in these
shots. With empty folders, the simple placeholder body and ground stay in use.
See `game/art3d/README.md`.
