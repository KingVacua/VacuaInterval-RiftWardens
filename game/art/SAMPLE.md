# The style sheet sample

This is one picture made to answer one question: is this the right look for the
town before more world work is done? Nobody has drawn real art. Every pixel is
made by code in `game/art/`, from colours in `game/world/palette.json`.

The same picture is saved twice in `game/shots/`:

- `art-sample.png`, 960 by 576: 20 by 12 tiles at 48 pixels.
- `art-sample-2x.png`, 1920 by 1152: the same picture at a whole multiple of
  two, with the nearest pixel, so every edge stays a hard step.

## What the picture shows

A dusk street, seen from above at a slight angle, with the light from the top
left.

- A strip of road with a zebra crossing and a curb along the pavement.
- A pavement of 24 pixel slabs running on both sides of the road.
- The corner of a building: a slate roof of small tiles with a ridge, a brick
  wall face with a stone top edge and a corner quoin, two windows with frames,
  cross bars, sills and diagonal glass reflections, and one wooden door with a
  stone step.
- One lamp post: a wide foot, a collar, a square base, a pole, an arm and a
  lantern with a warm glass and a bright core. Under it is a pool of warm light
  in four hard steps, with a darker dusk outside.
- One parked car on the road: a body with cut corners, a cabin with glass and a
  reflection, a door line, a handle, a head light, two wheels with hubs, and a
  shadow under it.
- One wooden bench: four back slats, three seat slats, metal legs and arm
  rests, and a shadow under it.
- A grass verge with a hedge. The hedge has a bumpy top and leaf clusters.
- One person on the pavement, with a head, hair, eyes, a shirt, arms and hands,
  trousers and shoes. He stands behind the lamp post, so the pole crosses his
  right side, and his head is drawn over the foot of the hedge behind him, so
  both depth cases show in one picture.

There are no words in the picture. No sign, no shop front and no car carries
text.

## The rules it obeys

**Tile size.** 48 by 48 pixels. The 2x picture is made by doubling, never by a
fraction, and a test checks that every second pixel of the 2x picture equals the
native pixel.

**Palette.** Every colour is a name in `game/world/palette.json`. Each material
has four steps: `_hi`, `_light`, `_mid`, `_dark` (ground, road, pavement, curb,
grass, water, wall, wall_top, roof, door, glass, frame, lamp_metal, lamp_glass,
car_body, car_glass, car_tyre, bench_wood, bench_metal, bin, fence, hedge, skin,
cloth, trouser, hair, shadow, outline). The four `lamp_glow_` steps drive the
pool. No colour is written in code: the art code asks an `Ink` object for a
name, the object writes every name down, and the test fails on a name the
palette file does not hold or on a colour literal in `game/art/*.gd`.

**Shading.** The light comes from the top left for every tile and every sprite:
the top and the left edge catch `_hi` or `_light`, the bottom and the right edge
fall to `_dark`, and every shadow falls to the bottom right. A brick, a slab, a
shingle, a frame and a car body all get their own light top and dark foot.

**Outlines.** Selective, never a ring: a solid pixel that meets empty space on
its top or left gets `outline_dark`, one that meets empty space on its bottom or
right gets `outline_light`. The person and the car use it.

**Light.** The dusk ambient is one flat `dusk` layer at 0.30 over the whole
picture. The pool is four circles, 156, 118, 80 and 42 pixels, each a
`lamp_glow_` step at 0.18 to 0.24, drawn with hard edges and no blur. A small
halo sits under the lantern. The lamp post itself is drawn after the light and
after the person, because it stands at a bigger row.

**Depth.** Row by row, and inside a row the ground, then what stands on it, then
a player. The hedge is at row 8, the person at row 9, the lamp post at row 10.

## What is still missing for a real map

- The picture is 20 by 12 tiles. A real map needs edge tiles (roof corners,
  wall ends, pavement corners), transitions between materials, and a way to
  place objects that are wider or taller than one tile.
- There is one person in one pose. Walking needs frames (at least four), and
  each role needs a colour change.
- No other props yet: no bin, fence, water, sign, tree, or second building
  type. The palette has steps for some of them, but no drawing code.
- The night hour, rain or snow, window light at night, and shadows that change
  with the hour are not drawn.
- The picture is a still. Nothing here is wired into the town scene, the walk
  rules or the light layer.
- The drawing code redraws the whole picture each time. That is fine for a
  sample; the town will need to draw a tile once and reuse it.

## Strong and weak

Strong: the bricks and the slate roof, the window reflections, the lamp post
with its pool, and the readable depth order all hold up at 1x and look crisp at
2x. Weak: the person is stiff and small with a blocky face, the hedge still
reads as a dark box with a scalloped top, the grass is a fairly even field, and
the car and the bench are simple side shapes. The top right of the picture is a
large empty lawn, so the sample does not show how a dense street would look.
