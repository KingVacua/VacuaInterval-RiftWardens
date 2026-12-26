# Options and settings

Unacceptable Online has one options panel, opened with `O` or the Options
control (Start on a controller). It has four tabs: **Controls**, **Display**,
**Graphics** and **Performance**. The Controls tab is the same binding list
described in [CONTROLS.md](CONTROLS.md). Every tab saves at once to
`user://options.json` (plain JSON, version 1). A missing, old or broken file
falls back to safe defaults without a crash.

There is one **Reset all to defaults** button. It resets every control binding
and every setting on all tabs.

## If the screen looks wrong

If the screen looks wrong, delete `options.json` in your game data folder
(`user://`), or start the game from the command line with `--reset-options`:

```
godot --path game -- --reset-options
```

The command removes the saved options file, its backup and temporary files
before the game starts, so every setting returns to its default. A malformed
flag such as `--reset-options=yes` prints one plain line
`Error: --reset-options takes no value.` and exits with code 2. The command
never changes server rules, protocol 26, items, shop stock or any save file.

The Controls tab includes the town event key: **Join event** (`J` or D-pad left)
takes part in the world event active in your place. It adds no menu; the same
button is on the town screen when an event is on.

The Controls tab also includes the character sheet panel key: **Character
sheet** (`V` or right stick up) opens or closes the panel. It adds no setting.

Party commands use the normal chat line and add no key binding. Type `party <name>`
to invite a nearby player, then the invited player types `party accept` or
`party decline`. Any member types `party leave` to leave, and the leader types
`party kick <name>` to remove a member. A party holds up to four players, one
invite expires after 30 seconds, and the server owns the party state and every
refusal line.

## Display (UI)

The Display tab changes the real HUD, town line, fight labels and percents,
this options panel, and chapter screens at once. Default settings keep the
current look, sizes and colors.

- **Text size** has Small, Normal, Large and Extra large. The largest size is
  checked on a 1280 x 720 window by a headless layout test: text wraps inside
  its panel, scrolls when it is tall, and does not get cut off or overlap.
- **Interface scale** scales interface space and text together from 75% to
  150%. 100% keeps the current layout.
- **High contrast text** uses a brighter text color on dark panels. Turning it
  off restores every label's original color.
- **Reduce motion and flashing** stops rain motion and stop flash effects.
- **Colorblind-safe fight tells** adds a plain word marker to fight tells:
  `ROUND` for HEAD, `BOX` for BODY, `POINT` for LEGS and `MARK` for any other
  tell. It appears in the fight picture and in the fight status line, so color
  is not the only clue.
- **Render distance** is Near, Normal or Far. It sets how far the 3D world
  draws. It is also set by the quality preset.

## Graphics

The Graphics tab has safe defaults that keep today's look. High is the default
quality preset and matches the current picture.

- **Quality preset** sets shadows, particle and effect level, texture filtering,
  pixel snap, anti-aliasing and render distance together. Low sets shadows off,
  effects low, nearest filtering, pixel snap on, anti-aliasing off and render
  distance near. Normal sets shadows low, effects medium, linear filtering,
  pixel snap off, anti-aliasing 2x and render distance normal. High sets shadows
  high, effects high, linear filtering, pixel snap off, anti-aliasing 4x and
  render distance far. Editing any single graphics value switches the preset to
  **Custom**.
- **Window mode** is Windowed or Borderless fullscreen. **Window size** is
  960 x 540, 1280 x 720, 1600 x 900 or 1920 x 1080 when windowed. Changing
  window mode or window size may resize or restart the display.
- **Vertical sync** matches frame draws to the display to reduce tearing.
- **Frame rate cap** is 30 FPS, 60 FPS, 120 FPS or Unlimited.
- **Shadows** is Off, Low or High. It removes or halves town and fight shadows
  when lowered.
- **Particle and effect level** is Low, Medium or High. It changes the amount
  of rain and weather streaks drawn in town and fights.
- **Texture filtering** is Nearest (sharp pixels) or Linear (smooth).
- **Pixel snap** snaps drawn 2D transforms and vertices to the screen grid.
- **Anti-aliasing** is Off, 2x or 4x. It smooths jagged 3D edges.
- **Map zoom and view range** is 0.75x to 1.50x for the 2D town map. Map zoom changes the 2D town map view: how much of the map fits on screen and the drawn area, and it clips the view when zoomed in. In the 3D world, the camera distance sets how far the third-person camera sits behind the player.
- **Camera distance** sets how far the third-person camera sits behind the
  player in the 3D world, from 6 to 20 metres. The default is 12 metres. In
  the 3D world you can also change it in play with the Camera zoom in and
  Camera zoom out actions or the mouse wheel. The older 2D town map uses the
  same value as its follow-camera distance; it keeps the player in the safe
  part of the screen and fades walls, roofs or trees between the camera and
  the player, with whole-pixel tile edges at every distance.
- **Camera pitch** tilts the follow camera to one of two fixed angles: Low
  (35 degrees) or High (55 degrees). The default is Low. A bad saved value
  falls back to the default with one plain load note. The town map carries the
  height of each wall, wall top, roof and tree for occlusion.

The Graphics tab shows the detected graphics backend, rendering method, adapter
name, vendor, driver version and current frames per second, read from the
engine. A display without a reported adapter shows "Not reported on this
display" instead of guessing.

## Performance

The Performance tab changes client behavior only. **Server timing is set by the
server.** The shared beat, server tick and server physics stay in charge of the
game; no setting here can change them.

- **Background updates** runs full speed, or lowers updates when the window is
  in the background. Lower updates saves power, but the game may feel slower
  when you switch back.
- **Worker threads and process priority** are shown as plain notes read from
  the engine: the CPU thread count and CPU name come from the engine and OS,
  and process priority stays at the engine's normal default. There is no
  unsafe physics or tick rate setting in this panel; the client physics tick is
  shown read-only from the engine.
- **Performance readout** shows frames per second, frame time and memory use on
  screen when turned on. It is off by default.

Full speed, high frame rates and extra effects can raise heat, use more battery
and make fans louder. Lower the frame rate cap, use a lower quality preset, or
choose lower updates in the background if that happens.

## Settings catalog

<!-- SETTINGS TABLE START -->
| Setting | Key | Tab | Default | Allowed values |
| --- | --- | --- | --- | --- |
| Text size | `text_size` | Display | Normal | Small, Normal, Large, Extra large |
| Interface scale | `interface_scale` | Display | 100% | 75% to 150% (step 5%) |
| High contrast text | `high_contrast` | Display | Off | On, Off |
| Reduce motion and flashing | `reduce_motion` | Display | Off | On, Off |
| Colorblind-safe fight tells | `colorblind_safe` | Display | Off | On, Off |
| Render distance | `render_distance` | Display | Far | Near, Normal, Far |
| Quality preset | `quality` | Graphics | High | Low, Normal, High, Custom |
| Window mode | `window_mode` | Graphics | Windowed | Windowed, Borderless fullscreen |
| Window size | `window_size` | Graphics | 1280 x 720 | 960 x 540, 1280 x 720, 1600 x 900, 1920 x 1080 |
| Vertical sync | `vsync` | Graphics | On | On, Off |
| Frame rate cap | `fps_cap` | Graphics | Unlimited | 30 FPS, 60 FPS, 120 FPS, Unlimited |
| Shadows | `shadows` | Graphics | High | Off, Low, High |
| Particle and effect level | `effects` | Graphics | High | Low, Medium, High |
| Texture filtering | `texture_filter` | Graphics | Linear (smooth) | Nearest (sharp pixels), Linear (smooth) |
| Pixel snap | `pixel_snap` | Graphics | Off | On, Off |
| Anti-aliasing | `anti_aliasing` | Graphics | 4x | Off, 2x, 4x |
| Map zoom and view range | `view_zoom` | Graphics | 1.00x | 0.75x to 1.50x (step 0.05x) |
| Camera distance | `camera_distance` | Graphics | 12 m | 6 to 20 metres (step 1) |
| Camera pitch | `camera_pitch` | Graphics | Low (35 degrees) | Low (35 degrees), High (55 degrees) |
| Town lighting | `world_light` | Graphics | Day | Day, Dusk, Night |
| Background updates | `background_behavior` | Performance | Run full speed | Run full speed, Lower updates in background |
| Performance readout | `performance_readout` | Performance | Off | On, Off |
<!-- SETTINGS TABLE END -->

The Town lighting option sets the look of the 3D town: Day is the warm,
bright default; Dusk adds orange low light; Night adds dark blue ambient light,
warm lamp pools, lit windows and long shadows.

## Defaults and reset behavior

- Missing `options.json` uses every default above.
- A broken file (bad JSON or the wrong shape) uses every default.
- An old file (any version other than 1) uses every default.
- A valid version 1 file loads every valid value it holds and falls back to the
  default for any missing or invalid value, so one damaged entry never crashes
  the game. Bad values and unknown keys are dropped and named in plain load notes
  (one `load_notes` line each), with hostile control characters removed from the
  name.
- Saving writes a temporary file and renames it into place. The previous good
  file is kept in `options.json.bak`. If the main file is missing or broken,
  the game loads the backup when it is good and reports `recovered`.
- `options.json` is capped at 64 KiB. A file over the cap, an empty file or a
  wrong-shape file falls back to defaults. Saving only writes known settings
  and refuses output over the cap, so one option cannot grow the file without
  limit.
- Window size is clamped to 960 x 540 through 1920 x 1080, and map zoom and
  interface scale stay inside 0.75 to 1.5.
- Reset on one row restores that setting's default and saves at once. Reset all
  restores every control binding and every setting and saves at once.

## What Jermont can tune later

- The preset values in `game/controls/game_settings.gd` (`PRESETS`) if a
  different Low or Medium look is wanted.
- The text multipliers and high-contrast color in `game/controls/ui_style.gd`.
- The furniture of the options panel if a different tab order or wording is
  wanted; keep the `Controls` tab first and the setting keys in the table
  above, because the headless tests and this manual check them by key.
