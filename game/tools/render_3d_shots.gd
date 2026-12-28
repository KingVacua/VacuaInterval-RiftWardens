extends SceneTree
## Renders the real 3D world of Unacceptable Online to PNG files.
##
## Run it through game/tools/render_3d_shots.sh, which starts a virtual display
## with xvfb-run. It needs a real renderer, so --headless cannot take these
## pictures: the window is drawn to a 1280x720 viewport and each viewport frame
## is saved under docs/screenshots/3d/.
##
## Every shot uses fixed camera numbers, fixed player tiles, a fixed look and
## no random input, so repeated renders write the same pictures. The world
## loads the town from the town map and the normal drop-in folders, so models
## in game/art3d/models/ and textures in game/art3d/textures/ show up in the
## next render.
##
##   GODOT=/path/to/godot-4.4 sh game/tools/render_3d_shots.sh
##
## Prints "3D SHOTS OK 43" and exits 0, or one error line and exits 1.

const World3DScene := preload("res://world3d/world_3d.tscn")
const MapLoader := preload("res://world/map.gd")
const WorldTownActions := preload("res://server/world_town_actions.gd")
const WorldRules := preload("res://server/world_rules.gd")
const SkillsPanelScene := preload("res://rpg/skills_panel.tscn")
const WeaponPanelScene := preload("res://rpg/weapon_panel.tscn")
const PetPanelScene := preload("res://rpg/pet_panel.tscn")
const MagicPanelScene := preload("res://rpg/magic_panel.tscn")
const WorldMethod := preload("res://rpg/method.gd")
const WEAPONS_CONFIG := "res://world/weapons.json"
const CHAPTER := "res://chapters/chapter_01.json"
const TOWN_MAP_PATH := "res://world/maps/town.txt"
const SHORE_MAP := "shore"
const SIZE := Vector2i(1280, 720)
const SETTLE_FRAMES := 10
## Fixed random seed. The shots use no random input, and the seed keeps that
## true if a later change adds one.
const RANDOM_SEED := 44

## Fixed shot list. Each shot names its file, player view, camera distance in
## metres, camera pitch in degrees, camera yaw in degrees around the player,
## the look target height in metres and the town look setting.
const SHOTS := [
	{
		"name": "3d-world-default",
		"caption": "Default third-person view of one player: town street, low sun and long shadow.",
		"players": [{"name": "Ash", "x": 19, "y": 15}],
		"you": Vector2i(19, 15),
		"distance": 12.0,
		"pitch": 25.0,
		"yaw": 0.0,
		"look_height": 1.2,
		"look": "day",
	},
	{
		"name": "3d-world-close",
		"caption": "Close low-angle view of one player at 6 metres: body shape, facing mark, name label and the sky line.",
		"players": [{"name": "Ash", "x": 19, "y": 15}],
		"you": Vector2i(19, 15),
		"distance": 6.0,
		"pitch": 14.0,
		"yaw": 28.0,
		"look_height": 1.35,
		"look": "day",
	},
	{
		"name": "3d-world-far",
		"caption": "High-angle far view of one player at 20 metres: the town blocks and the long diagonal shadow.",
		"players": [{"name": "Ash", "x": 19, "y": 15}],
		"you": Vector2i(19, 15),
		"distance": 20.0,
		"pitch": 36.0,
		"yaw": -24.0,
		"look_height": 1.2,
		"look": "day",
	},
	{
		"name": "3d-world-two-players",
		"caption": "Connected-play view of two player bodies, Ash and Fen, on the town street with plain name labels.",
		"players": [
			{"name": "Ash", "x": 19, "y": 15},
			{"name": "Fen", "x": 23, "y": 15},
		],
		"you": Vector2i(19, 15),
		"distance": 11.0,
		"pitch": 22.0,
		"yaw": 8.0,
		"look_height": 1.15,
		"look": "day",
	},
	{
		"name": "3d-town-square-low",
		"caption": "Low-angle view of the town square from the map mark tile: building fronts, the square marker and lamp posts.",
		"players": [{"name": "Ash", "x": 16, "y": 13}],
		"you": Vector2i(16, 13),
		"distance": 8.0,
		"pitch": 8.0,
		"yaw": 0.0,
		"look_height": 1.5,
		"look": "day",
	},
	{
		"name": "3d-town-street-side",
		"caption": "Side view along the east-west street: road, pavement, building fronts, car and props built from the map data.",
		"players": [{"name": "Ash", "x": 12, "y": 15}],
		"you": Vector2i(12, 15),
		"distance": 12.0,
		"pitch": 18.0,
		"yaw": 75.0,
		"look_height": 1.4,
		"look": "day",
	},
	{
		"name": "3d-town-rooftops-high",
		"caption": "High view over the town: two roof blocks, the cross road, the fenced trees and the pond laid out from the 2D map.",
		"players": [{"name": "Ash", "x": 16, "y": 13}],
		"you": Vector2i(16, 13),
		"distance": 20.0,
		"pitch": 55.0,
		"yaw": 0.0,
		"look_height": 2.0,
		"look": "day",
	},
	{
		"name": "3d-town-two-players-street",
		"caption": "Two player bodies, Ash and Fen, on the town street in connected play with buildings behind them.",
		"players": [
			{"name": "Ash", "x": 14, "y": 15},
			{"name": "Fen", "x": 18, "y": 15},
		],
		"you": Vector2i(14, 15),
		"distance": 11.0,
		"pitch": 20.0,
		"yaw": 20.0,
		"look_height": 1.3,
		"look": "day",
	},
	{
		"name": "3d-town-night",
		"caption": "Night look at the town square: dark blue ambient, warm lamp pools, lit windows and long shadows.",
		"players": [{"name": "Ash", "x": 17, "y": 13}],
		"you": Vector2i(17, 13),
		"distance": 12.0,
		"pitch": 22.0,
		"yaw": 12.0,
		"look_height": 1.3,
		"look": "night",
	},
	{
		"name": "3d-town-wall-corner",
		"caption": "Close view of a building wall corner: box wall shape, roof edge and the blocked tile next to the player.",
		"players": [{"name": "Ash", "x": 14, "y": 11}],
		"you": Vector2i(14, 11),
		"distance": 5.5,
		"pitch": 12.0,
		"yaw": 35.0,
		"look_height": 1.6,
		"look": "day",
	},
	{
		"name": "3d-town-prompt-square",
		"caption": "Connected-play view at the square: the prompt line names the action and the interact key, the square marker sits under the player and the townsperson stands nearby.",
		"players": [{"name": "Ash", "x": 16, "y": 13}],
		"you": Vector2i(16, 13),
		"distance": 9.0,
		"pitch": 18.0,
		"yaw": 20.0,
		"look_height": 1.4,
		"look": "day",
		"map": "town",
		"town_actions": "town",
	},
	{
		"name": "3d-town-interior",
		"caption": "Simple interior room inside a town building: pavement floor, walls, the door back to the street and the prompt for the way out.",
		"players": [{"name": "Ash", "x": 4, "y": 2}],
		"you": Vector2i(4, 2),
		"distance": 7.0,
		"pitch": 20.0,
		"yaw": 0.0,
		"look_height": 1.3,
		"look": "day",
		"map": "interior",
		"town_actions": "interior",
	},
	{
		"name": "3d-town-training-yard",
		"caption": "The training yard beside the square: the straw dummy and sparring post with name and health labels, and the strike prompt for the dummy.",
		"players": [{"name": "Ash", "x": 11, "y": 12}],
		"you": Vector2i(11, 12),
		"distance": 10.0,
		"pitch": 22.0,
		"yaw": 0.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"training_setup": "yard",
	},
	{
		"name": "3d-town-training-combat-log",
		"caption": "The combat log after a heavy strike on the straw dummy and a light miss, with the target health and strike prompt on screen.",
		"players": [{"name": "Ash", "x": 11, "y": 12}],
		"you": Vector2i(11, 12),
		"distance": 9.0,
		"pitch": 18.0,
		"yaw": -15.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"training_setup": "combat",
	},
	{
		"name": "3d-town-skills-panel",
		"caption": "The real skills panel with the server training skill lines: Melee and Toughness levels after practice in the yard.",
		"players": [{"name": "Ash", "x": 11, "y": 12}],
		"you": Vector2i(11, 12),
		"distance": 9.0,
		"pitch": 18.0,
		"yaw": 0.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"training_setup": "skills",
		"panel": "skills",
	},
	{
		"name": "3d-settings-controls",
		"caption": "The Settings screen over the 3D town with its Controls tab: one row per action with the current key and gamepad button.",
		"players": [{"name": "Ash", "x": 16, "y": 13}],
		"you": Vector2i(16, 13),
		"distance": 10.0,
		"pitch": 20.0,
		"yaw": 0.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"settings_tab": "Controls",
	},
	{
		"name": "3d-settings-display",
		"caption": "The Settings screen over the 3D town with its Display tab: UI scale, window mode, vertical sync and render distance.",
		"players": [{"name": "Ash", "x": 16, "y": 13}],
		"you": Vector2i(16, 13),
		"distance": 10.0,
		"pitch": 20.0,
		"yaw": 0.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"settings_tab": "Display",
	},
	{
		"name": "3d-manual",
		"caption": "The scrollable in-game player manual in plain words over the 3D town.",
		"players": [{"name": "Ash", "x": 16, "y": 13}],
		"you": Vector2i(16, 13),
		"distance": 10.0,
		"pitch": 20.0,
		"yaw": 0.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"manual_shot": true,
	},
	{
		"name": "3d-shore-arrival",
		"caption": "The shore from the arrival path: sand beside water, rock outcrops and the standing stone in view.",
		"players": [{"name": "Ash", "x": 10, "y": 10}],
		"you": Vector2i(10, 10),
		"distance": 12.0,
		"pitch": 24.0,
		"yaw": 38.0,
		"look_height": 1.5,
		"look": "day",
		"map": SHORE_MAP,
		"shore_setup": true,
	},
	{
		"name": "3d-shore-stone-close",
		"caption": "The shore standing stone up close: a tall weathered monolith with a soft rune and the examine prompt.",
		"players": [{"name": "Ash", "x": 6, "y": 6}],
		"you": Vector2i(6, 6),
		"distance": 6.0,
		"pitch": 12.0,
		"yaw": -20.0,
		"look_height": 2.0,
		"look": "day",
		"map": SHORE_MAP,
		"shore_setup": true,
	},
	{
		"name": "3d-shore-rest",
		"caption": "The shore rest spot at its map rest tile: a clear bed mark beside the shore campfire.",
		"players": [{"name": "Ash", "x": 16, "y": 11}],
		"you": Vector2i(16, 11),
		"distance": 8.0,
		"pitch": 24.0,
		"yaw": 0.0,
		"look_height": 1.2,
		"look": "day",
		"map": SHORE_MAP,
		"shore_setup": true,
	},
	{
		"name": "3d-shore-gate-closed",
		"caption": "The shore gate closed: its bars span the opening between the posts, with the use prompt on screen.",
		"players": [{"name": "Ash", "x": 19, "y": 12}],
		"you": Vector2i(19, 12),
		"distance": 8.0,
		"pitch": 16.0,
		"yaw": -30.0,
		"look_height": 1.2,
		"look": "day",
		"map": SHORE_MAP,
		"shore_setup": true,
	},
	{
		"name": "3d-shore-gate-open",
		"caption": "The shore gate after the server opened it: the bars swing aside and the opening is clear.",
		"players": [{"name": "Ash", "x": 19, "y": 12}],
		"you": Vector2i(19, 12),
		"distance": 8.0,
		"pitch": 16.0,
		"yaw": -30.0,
		"look_height": 1.2,
		"look": "day",
		"map": SHORE_MAP,
		"shore_setup": true,
		"server_actions": [{"action": "use_interactive", "payload": {"id": "PLACEHOLDER shore gate"}}],
	},
	{
		"name": "3d-shore-stone-found",
		"caption": "The standing stone after the server discovery: the rune glows bright and the examine prompt is still shown.",
		"players": [{"name": "Ash", "x": 6, "y": 6}],
		"you": Vector2i(6, 6),
		"distance": 6.0,
		"pitch": 12.0,
		"yaw": -20.0,
		"look_height": 2.0,
		"look": "day",
		"map": SHORE_MAP,
		"shore_setup": true,
		"server_actions": [{"action": "use_interactive", "payload": {"id": "PLACEHOLDER shore standing stone"}}],
	},
	{
		"name": "3d-shore-back-to-town",
		"caption": "The view back toward town from the shore path, with the town exit arch and its plain label in view.",
		"players": [{"name": "Ash", "x": 11, "y": 11}],
		"you": Vector2i(11, 11),
		"distance": 12.0,
		"pitch": 22.0,
		"yaw": 170.0,
		"look_height": 1.5,
		"look": "day",
		"map": SHORE_MAP,
		"shore_setup": true,
	},
	{
		"name": "3d-forge-in-town",
		"caption": "The forge station on the town street from the road to the south-west: stone hearth with fire, dark anvil and quench barrel beside the pavement.",
		"players": [{"name": "Ash", "x": 21, "y": 13}],
		"you": Vector2i(21, 13),
		"distance": 6.0,
		"pitch": 16.0,
		"yaw": -68.0,
		"look_height": 1.15,
		"look": "day",
		"map": "town",
		"forge_setup": "plain",
	},
	{
		"name": "3d-forge-close",
		"caption": "The forge station up close near the forge tile: hearth, flame, anvil, quench barrel and the use prompt.",
		"players": [{"name": "Ash", "x": 23, "y": 12}],
		"you": Vector2i(23, 12),
		"distance": 5.5,
		"pitch": 16.0,
		"yaw": -35.0,
		"look_height": 1.0,
		"look": "day",
		"map": "town",
		"forge_setup": "plain",
	},
	{
		"name": "3d-forge-view-parts",
		"caption": "The forge view open with a design, head, guard, grip, a material for each part, heat and quench chosen, and the make button ready.",
		"players": [{"name": "Ash", "x": 22, "y": 13}],
		"you": Vector2i(22, 13),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 20.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"forge_setup": "plain",
		"forge_panel": "forge",
	},
	{
		"name": "3d-forge-weapon-panel",
		"caption": "A finished weapon in the weapon panel: weight, reach, speed, damage, poise, wear, repair need and traits in plain words.",
		"players": [{"name": "Ash", "x": 22, "y": 13}],
		"you": Vector2i(22, 13),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 20.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"forge_setup": "weapon",
		"forge_panel": "weapons",
	},
	{
		"name": "3d-forge-traits",
		"caption": "The trait list in the weapon panel, read from the server trait rows, with one plain line per trait.",
		"players": [{"name": "Ash", "x": 22, "y": 13}],
		"you": Vector2i(22, 13),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 20.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"forge_setup": "plain",
		"forge_panel": "traits",
	},
	{
		"name": "3d-forge-enhance",
		"caption": "The enhance step in the weapon panel with its material cost and failure risk shown before the enhance button.",
		"players": [{"name": "Ash", "x": 22, "y": 13}],
		"you": Vector2i(22, 13),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 20.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"forge_setup": "enhance",
		"forge_panel": "enhance",
	},
	{
		"name": "3d-forge-harden",
		"caption": "The harden step in the weapon panel with its step number, cost and trade-off risk shown before the harden button.",
		"players": [{"name": "Ash", "x": 22, "y": 13}],
		"you": Vector2i(22, 13),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 20.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"forge_setup": "harden",
		"forge_panel": "harden",
	},
	{
		"name": "3d-forge-law-refusal",
		"caption": "A gun item in the weapon panel with the guard and law refusal in plain words from the server gun rule.",
		"players": [{"name": "Ash", "x": 22, "y": 13}],
		"you": Vector2i(22, 13),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 20.0,
		"look_height": 1.3,
		"look": "day",
		"map": "town",
		"forge_setup": "gun",
		"forge_panel": "gun",
	},
	{
		"name": "3d-pet-house",
		"caption": "The pet house outside town on the wild map: cabin, door, fenced pen with beds and two visible pets as palette shapes, with the visit prompt.",
		"players": [{"name": "Ash", "x": 12, "y": 3}],
		"you": Vector2i(12, 3),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 38.0,
		"look_height": 1.0,
		"look": "day",
		"map": "wild",
		"pet_setup": "house",
	},
	{
		"name": "3d-pet-panel",
		"caption": "The pet panel open on My Pets: the pet house, the pet's name and intelligence rank, loyalty and bond in plain words, state and stray timer.",
		"players": [{"name": "Ash", "x": 14, "y": 2}],
		"you": Vector2i(14, 2),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 38.0,
		"look_height": 1.0,
		"look": "day",
		"map": "wild",
		"pet_setup": "panel",
		"pet_panel": "pets",
	},
	{
		"name": "3d-pet-tame",
		"caption": "The pet panel on the Tame tab: a chosen creature, its intelligence rank, tame difficulty, steps needed, tame progress and approach.",
		"players": [{"name": "Ash", "x": 14, "y": 2}],
		"you": Vector2i(14, 2),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 38.0,
		"look_height": 1.0,
		"look": "day",
		"map": "wild",
		"pet_setup": "tame",
		"pet_panel": "tame",
	},
	{
		"name": "3d-pet-capture",
		"caption": "The pet panel on the Capture tab: a wild creature with its capture difficulty, the right capture approach and the separate capture button.",
		"players": [{"name": "Ash", "x": 14, "y": 2}],
		"you": Vector2i(14, 2),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 38.0,
		"look_height": 1.0,
		"look": "day",
		"map": "wild",
		"pet_setup": "panel",
		"pet_panel": "capture",
	},
	{
		"name": "3d-pet-capture-refusal",
		"caption": "The pet panel on the Catch Stray tab: another player's strayed pet shown with its owner away and a plain refusal line saying the viewer is too far to catch it.",
		"players": [{"name": "Birch", "x": 14, "y": 2}],
		"you": Vector2i(14, 2),
		"distance": 9.0,
		"pitch": 20.0,
		"yaw": 38.0,
		"look_height": 1.0,
		"look": "day",
		"map": "wild",
		"pet_setup": "refusal",
		"pet_panel": "strays",
	},
	{
		"name": "3d-magic-hidden-mark",
		"caption": "The hidden mark at the far shore edge from a close 6 metre third-person camera at dusk: a low stone cairn with a faint rune, no shop sign and the examine prompt.",
		"players": [{"name": "Ash", "x": 23, "y": 2}],
		"you": Vector2i(23, 2),
		"distance": 6.0,
		"pitch": 16.0,
		"yaw": -28.0,
		"look_height": 1.0,
		"look": "dusk",
		"map": "shore",
		"magic_setup": "mark",
		"magic_way": "hidden_mark",
		"magic_minute": 1200,
	},
	{
		"name": "3d-magic-teacher",
		"caption": "The wood teacher waiting at the far wood edge from a 12 metre third-person camera in daylight: a plain cloaked figure with a staff, the visit prompt and the opened way in.",
		"players": [{"name": "Ash", "x": 2, "y": 16}],
		"you": Vector2i(2, 16),
		"distance": 12.0,
		"pitch": 20.0,
		"yaw": -35.0,
		"look_height": 1.2,
		"look": "day",
		"map": "wood",
		"magic_setup": "teacher",
		"magic_way": "wood_teacher",
		"magic_minute": 720,
	},
	{
		"name": "3d-magic-old-text",
		"caption": "The old text on its stone lectern at the far wild edge from a 20 metre third-person camera at dusk, with the read prompt and the opened way in.",
		"players": [{"name": "Ash", "x": 2, "y": 16}],
		"you": Vector2i(2, 16),
		"distance": 20.0,
		"pitch": 30.0,
		"yaw": -30.0,
		"look_height": 1.2,
		"look": "dusk",
		"map": "wild",
		"magic_setup": "old_text",
		"magic_way": "wild_old_text",
		"magic_minute": 1200,
	},
	{
		"name": "3d-magic-light",
		"caption": "The light spell cast on the shore from a 9 metre third-person camera: a warm orb and its light at the player's tile after a real server cast, with its item price paid and its 40 second limit showing.",
		"players": [{"name": "Ash", "x": 23, "y": 2}],
		"you": Vector2i(23, 2),
		"distance": 9.0,
		"pitch": 18.0,
		"yaw": -22.0,
		"look_height": 1.1,
		"look": "dusk",
		"map": "shore",
		"magic_setup": "light",
		"magic_way": "hidden_mark",
		"magic_minute": 1200,
	},
	{
		"name": "3d-magic-panel",
		"caption": "The magic panel open on the Study tab at the hidden mark from an 8 metre third-person camera: the hidden way, the small practice step and progress, the rank proof gate, study time, learning price and spell limit from the real server view.",
		"players": [{"name": "Ash", "x": 23, "y": 2}],
		"you": Vector2i(23, 2),
		"distance": 8.0,
		"pitch": 18.0,
		"yaw": -22.0,
		"look_height": 1.1,
		"look": "dusk",
		"map": "shore",
		"magic_setup": "panel",
		"magic_way": "hidden_mark",
		"magic_minute": 1200,
		"magic_panel": "study",
	},
]

var shots := 0
var out_dir := ""
var town_actions_reader = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(RANDOM_SEED)
	var game_dir := ProjectSettings.globalize_path("res://").rstrip("/")
	out_dir = game_dir.get_base_dir().path_join("docs/screenshots/3d")
	var err := DirAccess.make_dir_recursive_absolute(out_dir)
	if err != OK and not DirAccess.dir_exists_absolute(out_dir):
		_fail("cannot create the screenshot folder: " + out_dir)
		quit(1)
		return
	var town_map = MapLoader.new()
	town_map.load_file(TOWN_MAP_PATH)
	town_actions_reader = WorldTownActions.new()
	if not town_actions_reader.setup(town_map):
		_fail("town actions did not load: " + str(town_actions_reader.errors))
		quit(1)
		return
	var controls_path := "user://render3d_shots_%d_controls.json" % OS.get_process_id()
	var settings_path := "user://render3d_shots_%d_settings.json" % OS.get_process_id()
	_remove_file(controls_path)
	_remove_file(settings_path)
	_set_window()
	var world = World3DScene.instantiate()
	world.controls_path = controls_path
	world.settings_path = settings_path
	root.add_child(world)
	await process_frame
	await physics_frame
	world.set_process(false)
	world.set_physics_process(false)
	for shot: Dictionary in SHOTS:
		await _take_shot(world, shot)
	world.queue_free()
	await process_frame
	_remove_file(controls_path)
	_remove_file(settings_path)
	if shots == SHOTS.size():
		print("3D SHOTS OK ", shots)
		quit(0)
	else:
		_fail("only %d of %d screenshots were written" % [shots, SHOTS.size()])
		quit(1)


func _set_window() -> void:
	DisplayServer.window_set_size(SIZE)
	root.size = SIZE


func _take_shot(world, shot: Dictionary) -> void:
	world.settings.set_value("world_light", String(shot.get("look", "day")))
	var you_tile: Vector2i = shot["you"]
	var view := {
		"name": "Ash",
		"you": {"x": you_tile.x, "y": you_tile.y},
		"players_at": shot["players"],
	}
	if shot.has("map"):
		view["map"] = shot["map"]
	if shot.has("town_actions") and not shot.has("shore_setup"):
		view["town_actions"] = town_actions_reader.view_actions(String(shot["town_actions"]))
		view["town_action_radius"] = town_actions_reader.radius
	var rules_for_shot = null
	var server_view: Dictionary = {}
	if shot.has("training_setup"):
		rules_for_shot = WorldRules.new()
		if not rules_for_shot.start(CHAPTER):
			_fail("training rules did not start for " + String(shot["name"]) + ": " + str(rules_for_shot.errors))
			return
		rules_for_shot.join("Ash", 1)
		rules_for_shot.players["Ash"]["x"] = 11
		rules_for_shot.players["Ash"]["y"] = 12
		_setup_training_shot(rules_for_shot, String(shot["training_setup"]))
		server_view = rules_for_shot.view("Ash")
		view["training"] = server_view.get("training", {})
		view["combat_log"] = server_view.get("combat_log", [])
		view["training_targets"] = server_view.get("training_targets", [])
		view["training_radius"] = int(server_view.get("training_radius", 0))
		if shot.has("town_actions"):
			view["town_actions"] = []
			view["town_action_radius"] = 0
		if shot.has("panel"):
			# The skills panel overlays an empty corner so its lines are clear.
			view["you"] = {"x": 1, "y": 1}
			view["players_at"] = [{"name": "Ash", "x": 1, "y": 1}]
			view["combat_log"] = []
			var panel_training: Dictionary = (server_view.get("training", {}) as Dictionary).duplicate(true)
			panel_training["combat_log"] = []
			view["training"] = panel_training
	if shot.has("shore_setup"):
		server_view = _build_shore_view(shot)
		if server_view.is_empty():
			return
		view = server_view
	if shot.has("forge_setup"):
		server_view = _build_forge_view(shot)
		if server_view.is_empty():
			return
		view = server_view
	if shot.has("pet_setup"):
		server_view = _build_pet_view(shot)
		if server_view.is_empty():
			return
		view = server_view
	if shot.has("magic_setup"):
		server_view = _build_magic_view(shot)
		if server_view.is_empty():
			return
		view = server_view
	world.apply_server_view(view)
	var panel: Control = null
	if shot.has("panel") and String(shot.get("panel", "")) == "skills" and not server_view.is_empty():
		panel = SkillsPanelScene.instantiate()
		root.add_child(panel)
		panel.setup(world.controls)
		panel.show_save(
			server_view.get("party", {}),
			rules_for_shot.skills,
			String(server_view.get("role", ""))
		)
		panel.show_training(server_view.get("training", {}))
		panel.visible = true
		panel.refresh()
	var forge_panel: Control = null
	if shot.has("forge_panel") and not server_view.is_empty():
		world.set_prompt_suppressed(true)
		forge_panel = WeaponPanelScene.instantiate()
		root.add_child(forge_panel)
		forge_panel.setup(world.controls)
		forge_panel.show_weapons(server_view.get("weapons", {}), "")
		_prepare_forge_panel(forge_panel, shot, server_view)
		forge_panel.visible = true
		forge_panel.refresh()
	var pet_panel: Control = null
	if shot.has("pet_panel") and not server_view.is_empty():
		world.set_prompt_suppressed(true)
		pet_panel = PetPanelScene.instantiate()
		root.add_child(pet_panel)
		pet_panel.setup(world.controls)
		pet_panel.show_pets(server_view.get("pets", {}), "")
		_prepare_pet_panel(pet_panel, shot)
		pet_panel.visible = true
		pet_panel.refresh()
	var magic_panel: Control = null
	if shot.has("magic_panel") and not server_view.is_empty():
		world.set_prompt_suppressed(true)
		magic_panel = MagicPanelScene.instantiate()
		root.add_child(magic_panel)
		magic_panel.setup(world.controls)
		magic_panel.show_magic(server_view.get("magic", {}), "")
		_prepare_magic_panel(magic_panel, shot, server_view)
		magic_panel.visible = true
		magic_panel.refresh()
	world.set_camera_distance(float(shot["distance"]))
	_place_camera(world, float(shot["distance"]), float(shot["pitch"]), float(shot["yaw"]), float(shot["look_height"]))
	if shot.has("settings_tab"):
		world.open_settings(String(shot["settings_tab"]))
	elif bool(shot.get("manual_shot", false)):
		world.open_manual()
	for i in SETTLE_FRAMES:
		await process_frame
		if i == 3 and forge_panel != null and String(shot.get("forge_panel", "")) == "traits":
			forge_panel.scroll_to_section("traits")
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		_fail("no image for " + String(shot["name"]))
		return
	var path := out_dir.path_join(String(shot["name"]) + ".png")
	var err := image.save_png(path)
	if err != OK:
		_fail("cannot save " + path + " (error " + str(err) + ")")
		return
	shots += 1
	print("SHOT ", path, " ", image.get_size(), " ", FileAccess.get_file_as_bytes(path).size(), " bytes")
	if world.settings_screen != null and world.settings_screen.is_open():
		world.settings_screen.close()
		await process_frame
	if panel != null and is_instance_valid(panel):
		panel.queue_free()
		await process_frame
	if forge_panel != null and is_instance_valid(forge_panel):
		forge_panel.queue_free()
		world.set_prompt_suppressed(false)
		await process_frame
	if pet_panel != null and is_instance_valid(pet_panel):
		pet_panel.queue_free()
		world.set_prompt_suppressed(false)
		await process_frame
	if magic_panel != null and is_instance_valid(magic_panel):
		magic_panel.queue_free()
		world.set_prompt_suppressed(false)
		await process_frame


## Builds a real server view on the shore: the server travels Ash from town
## through the town exit to the shore arrival tile, places him at the shot
## tile, runs any shot server action through the normal server handler and
## returns the view. The 3D world draws only what this view says.
func _build_shore_view(shot: Dictionary) -> Dictionary:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		_fail("shore rules did not start for " + String(shot["name"]) + ": " + str(rules.errors))
		return {}
	rules.join("Ash", 1)
	var town_exit: Dictionary = {}
	for raw: Variant in rules.areas.exits_of("town"):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("to", "")) == SHORE_MAP:
			town_exit = raw
			break
	if town_exit.is_empty() or not rules._travel_exit("Ash", "town", town_exit):
		_fail("shore travel from town did not work for " + String(shot["name"]))
		return {}
	var you_tile: Vector2i = shot["you"]
	rules.players["Ash"]["x"] = you_tile.x
	rules.players["Ash"]["y"] = you_tile.y
	var seq := 0
	for raw_action: Variant in shot.get("server_actions", []):
		if typeof(raw_action) != TYPE_DICTIONARY:
			continue
		var action: Dictionary = raw_action
		seq += 1
		rules.handle(
			"Ash", String(action.get("action", "")), action.get("payload", {}), seq
		)
	return rules.view("Ash")


## Builds a real server view for a forge shot: the server joins Ash, places him
## at the shot tile and runs the normal handlers to make or grant the weapon
## the shot needs. The panel draws only what this view and weapons.json say.
func _build_forge_view(shot: Dictionary) -> Dictionary:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		_fail("forge rules did not start for " + String(shot["name"]) + ": " + str(rules.errors))
		return {}
	rules.join("Ash", 1)
	var you_tile: Vector2i = shot["you"]
	rules.players["Ash"]["x"] = you_tile.x
	rules.players["Ash"]["y"] = you_tile.y
	rules.players["Ash"]["path"] = []
	rules.players["Ash"]["map"] = WorldRules.TOWN_MAP
	var mode := String(shot.get("forge_setup", "plain"))
	if mode == "gun":
		_grant_gun_for_shot(rules)
		return rules.view("Ash")
	if mode in ["weapon", "enhance", "harden"]:
		_make_weapon_for_shot(rules, mode == "harden")
	return rules.view("Ash")


## Builds a real server view for a pet shot: the server joins the players,
## places them at the shot tile and runs the normal handlers to create the
## pets, tame progress or strayed pet the shot needs. The panel and the 3D
## world draw only what this view and pets.json say.
func _build_pet_view(shot: Dictionary) -> Dictionary:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		_fail("pet rules did not start for " + String(shot["name"]) + ": " + str(rules.errors))
		return {}
	rules.join("Ash", 1)
	var you_tile: Vector2i = shot["you"]
	var mode := String(shot.get("pet_setup", "house"))
	rules.set_pet_seed(17)
	rules.now_time = 1000.0
	rules.players["Ash"]["map"] = rules.pets.house_map
	rules.players["Ash"]["x"] = rules.pets.house_tile.x
	rules.players["Ash"]["y"] = rules.pets.house_tile.y
	rules.players["Ash"]["path"] = []
	var ash_char = WorldMethod.character(rules.party, String(rules.players["Ash"].get("role", "")))
	_give_pet_for_shot(rules, "Ash", ash_char, "hearth_hound", "calm", 19)
	if mode == "house":
		rules.set_pet_seed(23)
		_give_pet_for_shot(rules, "Ash", ash_char, "bramble_cat", "calm", 41)
		rules.players["Ash"]["x"] = you_tile.x
		rules.players["Ash"]["y"] = you_tile.y
		return rules.view("Ash")
	if mode == "tame":
		rules.set_pet_seed(7)
		for attempt in 10:
			var seq := int(rules.players["Ash"].get("seq", 0)) + 1
			var ans: Dictionary = rules.handle("Ash", "pet_tame", {"species": "hearth_hound", "approach": "lure"}, seq)
			rules.now_time += 10.0
			if bool(ans.get("ok", false)):
				break
		rules.now_time += 2.0
		return rules.view("Ash")
	if mode == "refusal":
		rules.join("Birch", 2)
		ash_char = WorldMethod.character(rules.party, String(rules.players["Ash"].get("role", "")))
		var ash_record: Dictionary = (rules.pets.ensure_state(ash_char).get("list", []) as Array)[0]
		ash_record["state"] = "strayed"
		ash_record["x"] = rules.pets.stray_tile.x
		ash_record["y"] = rules.pets.stray_tile.y
		ash_record["away_seconds"] = 240.0
		rules.players["Ash"]["online"] = false
		rules.players["Birch"]["map"] = "wild"
		rules.players["Birch"]["x"] = you_tile.x
		rules.players["Birch"]["y"] = you_tile.y
		rules.players["Birch"]["path"] = []
		return rules.view("Birch")
	return rules.view("Ash")


func _give_pet_for_shot(rules, who: String, character, species_id: String, approach: String, seed: int) -> void:
	rules.set_pet_seed(seed)
	for attempt in 60:
		var seq := int(rules.players[who].get("seq", 0)) + 1
		rules.handle(who, "pet_capture", {"species": species_id, "approach": approach}, seq)
		if not (rules.pets.ensure_state(character).get("list", []) as Array).is_empty():
			return


func _prepare_pet_panel(panel, shot: Dictionary) -> void:
	var mode := String(shot.get("pet_panel", "pets"))
	match mode:
		"pets":
			var pets_view: Dictionary = panel._pets_view
			var rows: Array = pets_view.get("pets", [])
			if not rows.is_empty():
				panel.select_pet(String((rows[0] as Dictionary).get("id", "")))
			panel.set_tab("pets")
		"tame":
			panel.select_species("hearth_hound")
			panel.set_approach("lure")
			panel.set_tab("tame")
		"capture":
			panel.select_species("hearth_hound")
			panel.set_approach("calm")
			panel.set_tab("capture")
		"strays":
			panel.set_tab("strays")


## Builds a real server view for a magic shot: the server joins Ash, places
## him at the shot tile and hour, uses the hidden way through the normal
## handler, and for the light and panel shots calls the normal practice, learn
## state and cast handlers. The world and panel draw only what this view says.
func _build_magic_view(shot: Dictionary) -> Dictionary:
	var rules = WorldRules.new()
	if not rules.start(CHAPTER):
		_fail("magic rules did not start for " + String(shot["name"]) + ": " + str(rules.errors))
		return {}
	rules.now_time = 1000.0
	rules.join("Ash", 1)
	var you_tile: Vector2i = shot["you"]
	rules.players["Ash"]["map"] = String(shot.get("map", "shore"))
	rules.players["Ash"]["x"] = you_tile.x
	rules.players["Ash"]["y"] = you_tile.y
	rules.players["Ash"]["path"] = []
	rules.env.set_time(1, int(shot.get("magic_minute", 1200)))
	var mode := String(shot.get("magic_setup", "mark"))
	var way_id := String(shot.get("magic_way", "hidden_mark"))
	var seq := 0
	if mode in ["teacher", "light", "panel"]:
		rules.trade.add_items("Ash", ["item-wits"])
	elif mode == "old_text":
		rules.trade.add_items("Ash", ["item-rest"])
	seq += 1
	var opened: Dictionary = rules.handle("Ash", "magic_way", {"way": way_id}, seq)
	if String(opened.get("ignored", "")) != "":
		_fail("magic way did not open for " + String(shot["name"]) + ": " + String(opened.get("ignored", "")))
		return {}
	if mode == "light":
		var role := String(rules.players["Ash"].get("role", ""))
		var character: Dictionary = WorldMethod.character(rules.party, role)
		var state: Dictionary = rules.magic.ensure_state(character)
		var known: Array = state.get("known", [])
		for spell_id: String in ["bend_lock", "bend_light"]:
			if not known.has(spell_id):
				known.append(spell_id)
		state["known"] = known
		state["progress"] = {"bend_lock": 100, "bend_light": 100}
		state["parts"] = {
			"bend_light": {"theory": 100, "form": 100, "word": 100, "feel": 100},
		}
		state["study_time"] = 1000.0
		for seed in range(1, 500):
			rules.set_magic_seed(seed)
			if rules.magic._roll(rules.magic._cast_chance(state)):
				break
		rules.trade.add_items("Ash", ["item-wits"])
		seq += 1
		var cast: Dictionary = rules.handle("Ash", "magic_cast", {"spell": "bend_light"}, seq)
		if String(cast.get("ignored", "")) != "":
			_fail("magic light cast did not work for " + String(shot["name"]) + ": " + String(cast.get("ignored", "")))
			return {}
	elif mode == "panel":
		for _i in 10:
			rules.now_time += 25.0
			seq += 1
			rules.handle("Ash", "magic_practice", {"spell": "bend_lock", "way": way_id}, seq)
	return rules.view("Ash")


func _prepare_magic_panel(panel, shot: Dictionary, _server_view: Dictionary) -> void:
	var mode := String(shot.get("magic_panel", "ways"))
	panel.select_way("hidden_mark")
	panel.select_spell("bend_lock")
	panel.set_tab(mode)


func _config_data() -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(WEAPONS_CONFIG)) != OK:
		return {}
	return json.data as Dictionary if typeof(json.data) == TYPE_DICTIONARY else {}


func _forge_make_payload(rules) -> Dictionary:
	var cfg := _config_data()
	var design_id := ""
	for raw: Variant in cfg.get("designs", []):
		if typeof(raw) == TYPE_DICTIONARY and String((raw as Dictionary).get("requires_discovery", "")).is_empty():
			design_id = String((raw as Dictionary).get("id", ""))
			break
	var parts: Dictionary = {}
	for slot: String in ["head", "guard", "grip"]:
		var raw_rows: Variant = (cfg.get("parts", {}) as Dictionary).get(slot, [])
		var rows: Array = raw_rows if typeof(raw_rows) == TYPE_ARRAY else []
		parts[slot] = String((rows[0] as Dictionary).get("id", "")) if not rows.is_empty() else ""
	var materials: Dictionary = {}
	var material_id := ""
	var mat_rows: Array = cfg.get("materials", []) if typeof(cfg.get("materials", [])) == TYPE_ARRAY else []
	if not mat_rows.is_empty():
		material_id = String((mat_rows[mat_rows.size() - 1] as Dictionary).get("id", ""))
	for slot: String in ["head", "guard", "grip"]:
		materials[slot] = material_id
	var heats: Array = cfg.get("heats", []) if typeof(cfg.get("heats", [])) == TYPE_ARRAY else []
	var quenches: Array = cfg.get("quenches", []) if typeof(cfg.get("quenches", [])) == TYPE_ARRAY else []
	return {
		"design": design_id,
		"parts": parts,
		"materials": materials,
		"heat": String((heats[0] as Dictionary).get("id", "")) if not heats.is_empty() else "",
		"quench": String((quenches[0] as Dictionary).get("id", "")) if not quenches.is_empty() else "",
	}


func _make_weapon_for_shot(rules, harden_once: bool) -> void:
	var role := String(rules.players["Ash"].get("role", ""))
	var character: Dictionary = WorldMethod.character(rules.party, role)
	var counts: Dictionary = {}
	for mid: String in rules.weapons.material_order:
		counts[mid] = 30
	rules.weapons.add_materials(character, counts)
	var payload := _forge_make_payload(rules)
	var seed_value := _find_forge_make_seed(rules, payload)
	rules.weapons.set_seed(seed_value)
	var seq := int(rules.players["Ash"].get("seq", 0)) + 1
	rules.handle("Ash", "weapon_make", payload, seq)
	var view: Dictionary = rules.view("Ash")
	var records: Array = (view.get("weapons", {}) as Dictionary).get("weapons", [])
	if harden_once and not records.is_empty():
		var weapon_id := String((records[records.size() - 1] as Dictionary).get("id", ""))
		seq = int(rules.players["Ash"].get("seq", 0)) + 1
		rules.handle("Ash", "weapon_harden", {"weapon": weapon_id}, seq)


func _find_forge_make_seed(rules, payload: Dictionary) -> int:
	for seed_value in range(1, 400):
		var scratch: Dictionary = WorldMethod.new_character()
		var counts: Dictionary = {}
		for mid: String in rules.weapons.material_order:
			counts[mid] = 30
		rules.weapons.add_materials(scratch, counts)
		rules.weapons.set_seed(seed_value)
		var res: Dictionary = rules.weapons.make_weapon(scratch, payload, 0.0)
		if bool(res.get("ok", false)) and String(res.get("outcome", "")) == "good":
			return seed_value
	return 1


func _grant_gun_for_shot(rules) -> void:
	if rules.weapons.gun_design_order.is_empty():
		_fail("the forge gun shot found no gun design")
		return
	var gun_id := String(rules.weapons.gun_design_order[0])
	var found_seed := -1
	for seed_value in range(1, 400):
		var scratch := {}
		rules.weapons.set_seed(seed_value)
		var res: Dictionary = rules.weapons.grant_gun(
			scratch, gun_id, "elite", {"kind": "elite", "rank": 2}, 0.0
		)
		if bool(res.get("ok", false)):
			found_seed = seed_value
			break
	if found_seed < 0:
		_fail("the forge gun shot found no rare gun seed")
		return
	rules.weapons.set_seed(found_seed)
	var granted: Dictionary = rules.grant_gun(
		"Ash", gun_id, "elite", {"kind": "elite", "rank": 2}
	)
	var weapon_id := String((granted.get("weapon", {}) as Dictionary).get("id", ""))
	if weapon_id.is_empty():
		_fail("the forge gun shot could not grant a gun")
		return
	var seq := int(rules.players["Ash"].get("seq", 0)) + 1
	rules.handle("Ash", "weapon_carry", {"weapon": weapon_id, "concealed": false}, seq)


func _prepare_forge_panel(panel, shot: Dictionary, server_view: Dictionary) -> void:
	var weapons_view: Dictionary = server_view.get("weapons", {})
	var records: Array = weapons_view.get("weapons", [])
	var weapon_id := String((records[0] as Dictionary).get("id", "")) if not records.is_empty() else ""
	var mode := String(shot.get("forge_panel", ""))
	match mode:
		"forge":
			var cfg := _config_data()
			var design_id := ""
			for raw: Variant in cfg.get("designs", []):
				if (
					typeof(raw) == TYPE_DICTIONARY
					and String((raw as Dictionary).get("requires_discovery", "")).is_empty()
				):
					design_id = String((raw as Dictionary).get("id", ""))
					break
			panel.select_option("design", design_id)
			var part_pick := {"head": 1, "guard": 0, "grip": 1}
			for slot: String in ["head", "guard", "grip"]:
				var part_rows: Array = (cfg.get("parts", {}) as Dictionary).get(slot, [])
				if not part_rows.is_empty():
					var pick: int = mini(int(part_pick[slot]), part_rows.size() - 1)
					panel.select_option(slot, String((part_rows[pick] as Dictionary).get("id", "")))
			var mat_rows: Array = cfg.get("materials", [])
			var mat_pick := {"head": 1, "guard": 0, "grip": 3}
			for slot: String in ["head", "guard", "grip"]:
				if not mat_rows.is_empty():
					var pick: int = mini(int(mat_pick[slot]), mat_rows.size() - 1)
					panel.select_option(
						slot + "_material",
						String((mat_rows[pick] as Dictionary).get("id", ""))
					)
			var heats: Array = cfg.get("heats", [])
			var quenches: Array = cfg.get("quenches", [])
			if not heats.is_empty():
				panel.select_option("heat", String((heats[heats.size() - 1] as Dictionary).get("id", "")))
			if not quenches.is_empty():
				panel.select_option("quench", String((quenches[0] as Dictionary).get("id", "")))
			panel.set_tab("forge")
		"weapons", "traits":
			panel.select_weapon(weapon_id)
			panel.set_tab("weapons")
			if mode == "traits":
				panel.scroll_to_section("traits")
		"enhance":
			panel.select_weapon(weapon_id)
			panel.set_enhance_mode("stat")
			var raw_cfg: Variant = _config_data().get("enhance", {})
			var enh: Dictionary = raw_cfg if typeof(raw_cfg) == TYPE_DICTIONARY else {}
			var stats: Array = enh.get("stat_choices", [])
			if not stats.is_empty():
				panel.set_enhance_stat(String(stats[0]))
			panel.set_tab("enhance")
		"harden":
			panel.set_harden_weapon(weapon_id)
			panel.set_tab("harden")
		"gun":
			panel.set_tab("weapons")


## Prepares real server training state for a shot. The yard shot starts fresh,
## the combat log shot lands one heavy strike and then misses one light strike,
## and the skills shot lands two heavy strikes on the sparring post so both
## Melee and Toughness have risen to level 3.
func _setup_training_shot(rules, mode: String) -> void:
	var seq := 0
	rules.training.reset_all()
	if mode == "yard":
		return
	if mode == "combat":
		var hit_seed := _find_training_seed(rules, "heavy", "straw_dummy", true)
		var miss_seed := _find_training_seed(rules, "light", "straw_dummy", false)
		rules.training.reset_all()
		rules.set_training_seed(hit_seed)
		seq += 1
		rules.handle("Ash", "training_strike", {"beat": "heavy", "target": "straw_dummy"}, seq)
		rules.set_training_seed(miss_seed)
		seq += 1
		rules.handle("Ash", "training_strike", {"beat": "light", "target": "straw_dummy"}, seq)
		return
	if mode == "skills":
		for _i in 2:
			rules.training.reset_all()
			var seed_value := _find_training_seed(rules, "heavy", "sparring_post", true)
			rules.set_training_seed(seed_value)
			seq += 1
			rules.handle("Ash", "training_strike", {"beat": "heavy", "target": "sparring_post"}, seq)


func _find_training_seed(rules, beat: String, target_id: String, want_hit: bool) -> int:
	for seed_value in range(1, 600):
		rules.training.reset_all()
		rules.set_training_seed(seed_value)
		var scratch := {}
		var result: Dictionary = rules.training.strike(scratch, Vector2i(11, 12), beat, target_id, rules.now_time, 0)
		if not bool(result.get("ok", false)):
			continue
		var got := false
		for raw: Variant in result.get("targets", []):
			if bool((raw as Dictionary).get("hit", false)):
				got = true
		if got == want_hit:
			return seed_value
	return 1


## Places the camera at one fixed distance, pitch, yaw and look height around
## the local player. The normal game camera keeps its own 25 degree pitch;
## these numbers belong to the fixed shot list above.
func _place_camera(world, distance: float, pitch_deg: float, yaw_deg: float, look_height: float) -> void:
	var target: Vector3 = world.player.global_position + Vector3(0.0, look_height, 0.0)
	var pitch := deg_to_rad(pitch_deg)
	var yaw := deg_to_rad(yaw_deg)
	var horizontal := distance * cos(pitch)
	var offset := Vector3(sin(yaw) * horizontal, distance * sin(pitch), cos(yaw) * horizontal)
	world.camera.global_position = target + offset
	world.camera.look_at(target, Vector3.UP)


func _remove_file(path: String) -> void:
	for one: String in [path, path + ".bak", path + ".bak.tmp", path + ".tmp"]:
		if FileAccess.file_exists(one):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(one))


func _fail(line: String) -> void:
	printerr("3D SHOTS FAIL: " + line)
