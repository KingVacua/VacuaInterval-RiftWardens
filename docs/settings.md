# Settings

Unacceptable Online has a Settings screen. You reach it from the title screen
with the **Settings** button, or with the **Open settings** action (`O` on a
keyboard, `Start` on a gamepad). It has four tabs: **Controls**, **Display**,
**Quality** and **Server**. A **Manual** button on the same screen opens the
in-game manual, also described in [manual.md](manual.md).

Every value is saved at once and loaded when the game starts. Bindings are
saved in `controls.json` and the other settings in `options.json`, both in your
game data folder (`user://`). Settings only change what the client draws or how
it reads input. The server owns every hit, miss, harm, roll and position, and
the client never sends one of those because of a setting. The network contract
did not change in this piece, so the protocol stays 26.

## Controls

The Controls tab has one row per action. Each row shows the action name, the
current key or mouse button, and the current gamepad button or stick.

1. Press the action row. The status line asks for a new key or gamepad button.
2. Press the new key, mouse button or gamepad button.
3. If another action on the same screen already holds it, the status line names
   that action and refuses the change, for example
   `X is already used by Move down.`
4. Press **Reset to defaults** to restore every shipped binding and setting.
5. Press Escape, `B`, or **Close** to leave the screen.

Keyboard and mouse and a standard gamepad both work out of the box. No setup is
needed.

## Display

- **UI scale** from 75 percent to 150 percent.
- **Window mode** is Windowed or Fullscreen.
- **Vertical sync** is On or Off.
- **Render distance** has three named steps: Near, Normal and Far. It sets how
  far the 3D world draws.

## Quality

Quality has three presets that set shadows, anti-aliasing and render distance
together:

| Preset | Shadows | Anti-aliasing | Render distance |
| --- | --- | --- | --- |
| Low | Off | Off | Near |
| Normal | Low | 2x | Normal |
| High | High | 4x | Far |

The advanced toggle **Turn shadows off** turns shadows off alone and leaves
anti-aliasing and render distance as they are. Changing one value by hand moves
the preset to Custom.

## Server

The Server tab is read only. It shows the server name and the protocol number.
There is nothing to set there.

## Defaults table

The action column is the input action id, the key and gamepad columns are the
shipped defaults, and the menu label is the name shown on the Settings row.

<!-- DEFAULTS TABLE START -->
| Action | Key | Gamepad button | Menu label |
| --- | --- | --- | --- |
| `move_up` | W | Left stick up | Move up |
| `move_down` | S | Left stick down | Move down |
| `move_left` | A | Left stick left | Move left |
| `move_right` | D | Left stick right | Move right |
| `camera_zoom_in` | ] | Right stick right | Camera zoom in |
| `camera_zoom_out` | [ | Right stick left | Camera zoom out |
| `interact` | E / Middle click | A | Use / interact |
| `pick` | Space / Left click | Y | Pick / click |
| `attack` | F | X | Attack / fight |
| `talk` | T | L3 | Talk |
| `chat` | Enter | R3 | Chat |
| `inventory` | I | LB | Inventory / bag |
| `character` | C | RB | Character / skills |
| `map` | M | Back | Map |
| `shop` | P | LT | Shop |
| `bank` | B | RT | Bank |
| `work` | G | D-pad up | Work |
| `rest` | R | D-pad down | Rest |
| `join_event` | J | D-pad left | Join event |
| `skills_panel` | K | D-pad right | Skills panel |
| `character_sheet` | V | Right stick up | Character sheet |
| `fight_parry` | Space | L3 | Parry |
| `menu_up` | Up arrow | D-pad up | Menu up |
| `menu_down` | Down arrow | D-pad down | Menu down |
| `menu_left` | Left arrow | D-pad left | Menu left |
| `menu_right` | Right arrow | D-pad right | Menu right |
| `confirm` | Enter | A | Confirm |
| `cancel` | Escape / Right click | B | Cancel / close |
| `options` | O | Start | Open settings |
| `manual` | F1 | Share | Open manual |
| `fight_move_1` | 1 | X | Fight move 1 |
| `fight_move_2` | 2 | Y | Fight move 2 |
| `fight_move_3` | 3 | LB | Fight move 3 |
| `fight_move_4` | 4 | RB | Fight move 4 |
| `fight_move_5` | 5 | LT | Fight move 5 |
| `fight_move_6` | 6 | RT | Fight move 6 |
| `fight_move_7` | 7 | Right stick left | Fight move 7 |
| `fight_move_8` | 8 | Right stick up | Fight move 8 |
| `fight_move_9` | 9 | Right stick down | Fight move 9 |
| `fight_move_10` | 0 | Right stick right | Fight move 10 |
<!-- DEFAULTS TABLE END -->
