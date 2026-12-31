extends RefCounted
# gdlint: disable=max-file-lines
## The authoritative world: one chapter, one party, many players.
##
## Every rule that decides an outcome runs here, on the server. A client sends a
## request and gets a view back. It never rolls a die, never adds a bonus and
## never decides a pass or a fail.
##
## The rules themselves live in game/rpg and are called, not copied: Rules holds
## the die, health, items and experience, Method holds the weight table and the
## offers, Skills holds the levels. This file owns only the order they run in and
## the state they run on.
##
## A character is saved through game/server/store.gd at the end of every beat,
## on a clean disconnect and when the server stops. The store is the only place
## that touches a file; a database later replaces that one file.

const Rules := preload("res://rpg/rules.gd")
const RareLimits := preload("res://rpg/rare_limits.gd")
const Method := preload("res://rpg/method.gd")
const Skills := preload("res://rpg/skills.gd")
const Progress := preload("res://progress/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
const Discoveries := preload("res://progress/discoveries.gd")
const Caps := preload("res://server/skill_caps.gd")
const ChapterLoader := preload("res://chapters/chapter_loader.gd")
const MapLoader := preload("res://world/map.gd")
const PathFinder := preload("res://world/path.gd")
const Fight := preload("res://fight/fight.gd")
const WorldEnv := preload("res://server/world_env.gd")
const WorldPeople := preload("res://server/world_people.gd")
const WorldRoutine := preload("res://server/world_routine.gd")
const WorldLife := preload("res://server/world_life.gd")
const WorldTalk := preload("res://server/world_talk.gd")
const WorldTrade := preload("res://server/world_trade.gd")
const WorldBank := preload("res://server/world_bank.gd")
const WorldWork := preload("res://server/world_work.gd")
const WorldRest := preload("res://server/world_rest.gd")
const WorldSkills := preload("res://server/world_skills.gd")
const WorldDiscoveries := preload("res://server/world_discoveries.gd")
const WorldGround := preload("res://server/world_ground.gd")
const WorldShop := preload("res://server/world_shop.gd")
const WorldCreatures := preload("res://server/world_creatures.gd")
const WorldEvents := preload("res://server/world_events.gd")
const WorldAreas := preload("res://server/world_areas.gd")
const WorldInteractives := preload("res://server/world_interactives.gd")
const WorldTownActions := preload("res://server/world_town_actions.gd")
const WorldTraining := preload("res://server/world_training.gd")
const WorldWeapons := preload("res://server/world_weapons.gd")
const WorldWeaponParts := preload("res://server/world_weapon_parts.gd")
const WorldPets := preload("res://server/world_pets.gd")
const WorldHybrids := preload("res://server/world_hybrids.gd")
const WorldMagic := preload("res://server/world_magic.gd")
const StoreFile := preload("res://server/store.gd")

const MAX_PLAYERS := 4
const MAX_NAME := 24
const MAX_TRADE_ITEM := 64
const TOWN := "res://world/maps/town.txt"
const WILD := "res://world/maps/wild.txt"
const TOWN_MAP := "town"
const WILD_MAP := "wild"
## Plain lines on the two gate moves.
const GATE_OUT_LINE := "you leave town through the gate"
const GATE_IN_LINE := "you come back into town"
## Plain lines on area exits.
const EXIT_LINE_PREFIX := "you travel to "
const NO_EXIT_LINE := "no exit here"
const EXIT_BLOCKED_LINE := "the exit is blocked"
## Plain refusal for chapter actions outside the town map.
const NO_CHAPTER_LINE := "no chapter here"
const INTERACTIVE_ACTIONS := ["use", "use_interactive", "interact"]
const JOIN_EVENT_ACTIONS := ["join_event", "join"]
const EVENT_NO_EVENT_LINE := "no event is on here"
const EVENT_ALREADY_JOINED_LINE := "you already joined this event"
const EVENT_JOIN_LINE_PREFIX := "you joined the event: "
const CHAPTER_ACTIONS := [
	"choose",
	"roll",
	"advance",
	"use_item",
	"act",
	"take_offer",
	"pass_offer",
	"raise",
	"press",
]
const TRAINER := "res://fight/trainer.json"
const TRAINER_RANGE := 1
const TRAINER_EMPTY_LINE := "no one here to train with"
## A challenge needs both players within four tiles, the same reach as talk
## and trade.
const FIGHT_REACH := WorldTalk.TALK_DISTANCE
const TOO_FAR_LINE := "too far to fight"
const ALREADY_FIGHTING_LINE := "you are already in a fight"
const OTHER_FIGHTING_LINE := "the other fighter is already in a fight"
const CHALLENGE_OPEN_LINE := "a challenge is already open"
const FIGHT_OVER_LINE := "that fight is over"
## The one fixed server fight tick rate in Hz. Both sides advance on this step.
const FIGHT_TICK_RATE_HZ := 30
const SERVER_CLOCK_LINE := "the server runs the fight clock"
const FIGHT_LEFT_LINE := "the fight ended: "
const FIGHT_ENDED_NOTICE := "the fight ended"
## Server-owned parties: up to four players, one party each, invites last 30 seconds.
const PARTY_MAX := 4
const PARTY_INVITE_SECONDS := 30.0
const PARTY_STATE_NAME := "party_state.json"
const PARTY_FULL_LINE := "the party is full"
const PARTY_TARGET_IN_PARTY_LINE := "that player is already in a party"
const PARTY_ALREADY_IN_LINE := "you are already in a party"
const PARTY_NO_INVITE_LINE := "no party invite"
const PARTY_EXPIRED_LINE := "party invite expired"
const PARTY_NO_PARTY_LINE := "you are not in a party"
const PARTY_NOT_LEADER_LINE := "only the party leader can do that"
const PARTY_NOT_MEMBER_LINE := "that player is not in your party"
const PARTY_SELF_LINE := "you cannot invite yourself"


## A plain line for both players when a fight ends before a result.
func _fight_left_line(who: String, how := "left") -> String:
	if how == "left":
		return FIGHT_LEFT_LINE + who + " left the fight."
	return FIGHT_LEFT_LINE + who + " " + how
const TRAINER_TARGETS := [
	"",
	"npc",
	"trainer",
	"training partner",
	"PLACEHOLDER: Training Partner",
	"PLACEHOLDER: Foe",
]
## Wild creature lines and generic target names. Every kind id and display
## name lives in game/world/creatures.json and is checked against the loaded
## kinds, so no creature kind is hardcoded here.
const NO_CREATURE_LINE := "no creature here"
const CREATURE_BUSY_LINE := "the creature is already in a fight"
const CREATURE_WIN_LINE := "you win the fight"
const CREATURE_LOSS_LINE := "you lose the fight and return to your last safe tile"
const CREATURE_TRADING_LINE := "you are trading"
const CREATURE_BANKING_LINE := "you are banking"
const CREATURE_WORKING_LINE := "you are working"
const CREATURE_TARGETS := [
	"creature",
	"wild creature",
	"wild",
]
## The line a client gets when it tries to set the time or the weather.
const SERVER_OWNS_CLOCK := "the server owns the time"
## Actions that ask a client to set the world clock or the weather.
const TIME_ACTIONS := [
	"set_time",
	"set_clock",
	"set_hour",
	"set_weather",
	"set_world_clock",
	"set_world_weather",
	"clock",
	"weather",
]
## The line a client gets when it tries to move or place a townsperson.
const SERVER_MOVES_PEOPLE := "the server moves the townspeople"
## Actions that ask a client to place or move a townsperson.
const PEOPLE_ACTIONS := [
	"move_townsperson",
	"set_townsperson",
	"place_townsperson",
	"set_townspeople",
	"townsperson",
	"townspeople",
	"move_npc",
	"set_npc",
]
## Lines a client gets when it tries to change the market, shop, crowd or night.
const SERVER_OWNS_MARKET := "the server opens and closes the market"
const SERVER_OWNS_SHOP := "the server restocks the shop"
const SERVER_OWNS_WALLET := "the server owns the wallet"
const SERVER_OWNS_CROWD := "the server sets the crowd"
const SERVER_OWNS_NIGHT_OUT := "the server sets who is out"
const SERVER_OWNS_AREAS := "the server owns the maps"
const SERVER_OWNS_EVENTS := "the server owns the event schedule"
const SERVER_OWNS_EXPERIENCE := "the server awards experience"
const SERVER_OWNS_SKILL := "the server awards skill gains"
## Actions that ask a client to set experience or xp directly instead of earning it.
const EXPERIENCE_SET_ACTIONS := [
	"set_experience",
	"set_xp",
	"set_total_experience",
	"add_experience",
	"add_xp",
	"add_total_experience",
	"give_experience",
	"give_xp",
	"grant_experience",
	"grant_xp",
	"award_experience",
	"award_xp",
	"experience_result",
	"xp_result",
]
## Actions that ask a client to set a skill gain directly instead of doing the work.
const SKILL_GRANT_ACTIONS := [
	"give_skill",
	"grant_skill",
	"add_skill",
	"award_skill",
	"train_skill",
	"skill_gain",
	"set_skill_progress",
	"give_skill_tiers",
	"grant_skill_tiers",
	"add_skill_tiers",
	"grant_progress_skill",
	"give_progress_skill",
	"set_progress_skill",
	"add_progress_skill",
]
const AREA_SET_ACTIONS := [
	"set_map",
	"set_player_map",
	"change_map",
	"set_area",
	"set_areas",
	"set_exit",
	"set_exits",
	"open_exit",
	"close_exit",
	"map_result",
	"area_result",
	"map_change",
	"travel_to",
	"warp",
	"set_map_id",
	"leave_map",
	"enter_map",
	"set_map_position",
	"set_location",
	"teleport_to",
	"go_to",
	"travel_map",
	"set_player_position",
]
const EVENT_SET_ACTIONS := [
	"trigger_event",
	"start_event",
	"stop_event",
	"end_event",
	"set_event",
	"set_events",
	"set_event_phase",
	"set_event_schedule",
	"set_event_active",
	"advance_event",
	"event_result",
	"set_event_effect",
	"apply_event_effect",
	"trigger_effect",
	"activate_event",
	"deactivate_event",
	"force_event",
	"run_event",
	"set_event_time",
	"set_phase",
	"set_event_join",
	"set_event_joins",
	"clear_event_joins",
	"reset_event_joins",
	"set_joined_events",
	"join_event_result",
]
const INTERACTIVE_SET_ACTIONS := [
	"set_interactive_state",
	"set_interactive",
	"set_interactives",
	"interactive_result",
	"reset_interactives",
	"clear_interactives",
	"open_interactive",
	"close_interactive",
	"toggle_interactive",
	"set_door",
	"open_door",
	"close_door",
	"set_gate",
	"set_lever",
	"set_light",
	"light",
	"set_chest",
	"take_chest",
	"claim_chest",
	"claim_reward",
	"pick_reward",
	"give_reward",
	"set_interactive_taken",
	"clear_interactive_taken",
	"set_open",
	"set_lit",
	"set_door_state",
	"set_gate_state",
	"set_lever_state",
	"set_chest_state",
	"set_light_state",
	"interact_state",
	"interactive_set",
	"open_gate",
	"close_gate",
	"open_chest",
	"take_reward",
]
const MARKET_ACTIONS := ["open_market", "close_market", "set_market", "set_market_open", "market"]
const SHOP_ACTIONS := [
	"restock_shop",
	"restock",
	"set_shop",
	"set_stock",
	"set_shop_stock",
	"set_stock_count",
	"set_price",
	"set_prices",
	"set_buy_price",
	"set_sell_price",
	"set_item_price",
	"set_item_prices",
	"set_shop_price",
	"set_shop_prices",
	"set_currency",
	"set_currency_name",
	"set_shop_currency",
	"set_quantity",
	"set_stock_value",
	"add_stock",
	"remove_stock",
	"restock_items",
]
const WALLET_ACTIONS := [
	"set_wallet",
	"set_wallet_amount",
	"set_wallet_value",
	"set_shop_wallet",
	"set_starting_wallet",
	"add_wallet",
	"give_wallet",
	"add_money",
	"set_money",
	"give_money",
	"add_coins",
	"set_coins",
	"give_coins",
	"add_cash",
	"set_cash",
	"give_cash",
	"set_wallet_balance",
	"add_wallet_value",
	"set_balance",
	"clear_wallet",
	"reset_wallet",
	"wallet_result",
]
const CROWD_ACTIONS := ["set_crowd", "set_crowd_size", "spawn_crowd", "crowd"]
const NIGHT_OUT_ACTIONS := ["set_people_out", "set_night_out", "set_who_is_out", "who_is_out"]
## Actions that try to set or clear the board directly instead of the owner rules.
const BOARD_SET_ACTIONS := [
	"set_board", "clear_board", "set_notices", "set_board_notices", "board_clear"
]
## Actions that try to set inventories or trades directly instead of the rules.
const TRADE_SET_ACTIONS := [
	"set_inventory",
	"set_items",
	"give_item",
	"grant_item",
	"add_item",
	"award_item",
	"take_item",
	"set_trade",
	"force_trade",
	"trade_result",
	"complete_trade",
	"set_bank",
	"set_banks",
	"set_bank_items",
	"give_bank_item",
	"take_bank_item",
	"clear_bank",
	"bank_result",
	"bank_set",
	"set_ground",
	"set_ground_items",
	"set_ground_piles",
	"give_ground_item",
	"take_ground_item",
	"clear_ground",
	"ground_result",
]
## A challenge that nobody answers in this many seconds expires.
const CHALLENGE_SECONDS := 20.0
## Where a new character stands in the town, in seat order.
const START_TILES := [Vector2i(16, 14), Vector2i(17, 14), Vector2i(15, 14), Vector2i(16, 15)]

var chapter: Dictionary = {}
var beats: Dictionary = {}
var party: Dictionary = {}
var roles: Array = []
var items: Dictionary = {}
## Loaded rare and mystic item caps. Empty when the world is not started.
var rare_limits: Dictionary = {}
## The rare limits data path; tests can point it at a temporary file.
var rare_limits_path := RareLimits.PATH
## The fight item data path used for effect caps; tests can point it elsewhere.
var fight_items_path := RareLimits.FIGHT_ITEMS_PATH
var traits: Dictionary = {}
var rituals: Dictionary = {}
var hints: Dictionary = {}
var skills: Dictionary = {}
var errors: Array = []
var notes: Array = []
var beat_id := ""
var check: Dictionary = {}
var finished := false
var advanced_beat := ""
## Tests set a die to make the server's roll repeatable. -1 rolls a real one.
var fixed_die := -1
## Tests set a fight seed to replay one setup and its rolls. -1 picks a real one.
var fixed_fight_seed := -1
## The fights the server is running, by id. This job only makes one at a time.
var fights: Dictionary = {}
var fight_seq := 0
## Pending pvp challenges, by id.
var challenges: Dictionary = {}
var challenge_seq := 0
## Server-owned parties, by id, and pending party invites, by id.
var parties: Dictionary = {}
var party_invites: Dictionary = {}
var party_seq := 0
var party_invite_seq := 0
## Seconds on the server clock, set by world.gd before each request.
var now_time := 0.0
## name -> {role, peer, seq, acted, online}
var players: Dictionary = {}
var order: Array = []
## The store that keeps the characters. Null in a world with no accounts.
var store
## The chapter file this world plays, saved with every character.
var chapter_path := ""
## The training partner figure and its stated reading rule.
var trainer_conf: Dictionary = {}
## Placeholder rest tuning from game/world/rest.json, loaded at start.
var rest_config: Dictionary = {}
var progress_config: Dictionary = {}
## Placeholder reward numbers from game/progress/discoveries.json, loaded at start.
var discoveries_config: Dictionary = {}
## Placeholder shop currency, wallet and prices from game/world/shop.json.
var shop_config: Dictionary = {}
## The shop data file path; tests can point it at a temporary file.
var shop_config_path := WorldShop.CONFIG_PATH
## The shop restock table from game/tables/shop_restock.json, loaded at start.
var restock_config: Dictionary = {}
## The restock table path; tests can point it at a temporary file.
var restock_config_path := WorldShop.RESTOCK_PATH
## Injectable clock in seconds for shop restock. Empty uses now_time. Tests set
## a Callable that returns a chosen time so restock needs no wall clock.
var shop_clock: Callable = Callable()
## The town map. It decides which tiles are walkable, and where the beat is.
var map
var map_name := "town"
## All loaded maps by id: "town" and "wild". Each has its own tiles and gate.
var maps: Dictionary = {}
## The playable area list from game/world/areas.json and its map table.
var areas
## The areas data file path; tests can point it at a temporary file.
var areas_path := WorldAreas.CONFIG_PATH
## The server world clock and weather, shared by every player in the world.
var env
## Tests or a deterministic server inject one clock before start.
var env_override = null
## The recurring world event schedule from game/world/events.json.
var world_events
## The event data path; tests can point it at a temporary file.
var events_path := WorldEvents.CONFIG_PATH
## The daily routine and opening hours file; tests can point it at a temporary file.
var routine_path := WorldRoutine.CONFIG_PATH
## Server-owned world objects from game/world/interactives.json.
var interactives
## The interactive data path; tests can point it at a temporary file.
var interactives_path := WorldInteractives.CONFIG_PATH
## Server-owned training yard from game/world/training.json.
var training
## The training data path; tests can point it at a temporary file.
var training_path := WorldTraining.CONFIG_PATH
## Server-owned 3D town actions from game/world/town_actions.json.
var town_actions
## The town action data path; tests can point it at a temporary file.
var town_actions_path := WorldTownActions.CONFIG_PATH
## Server-owned weapon forging, enhancement, hardening and gun rule from
## game/world/weapons.json.
var weapons
## The weapons data path; tests can point it at a temporary file.
var weapons_path := WorldWeapons.CONFIG_PATH
## Server-owned part-based weapon making, enhancing and hardening from
## game/world/weapon_parts.json.
var part_weapons
## The weapon parts data path; tests can point it at a temporary file.
var part_weapons_path := WorldWeaponParts.CONFIG_PATH
## Server-owned pet house, pets, loyalty, bond, stray timers, taming and
## capturing from game/world/pets.json.
var pets
## The pets data path; tests can point it at a temporary file.
var pets_path := WorldPets.CONFIG_PATH
## Server-owned pet pairing and created hybrids from game/world/hybrids.json.
var hybrids
## The hybrids data path; tests can point it at a temporary file.
var hybrids_path := WorldHybrids.CONFIG_PATH
## Server-owned magic ways, study, proofs, ranks, prices and effects from
## game/world/magic.json.
var magic
## The magic data path; tests can point it at a temporary file.
var magic_path := WorldMagic.CONFIG_PATH
var _interactive_state_loaded := false
var _routine_state_loaded := false
var _event_announcements: Array = []
var _event_ground: Dictionary = {}
var _event_ground_loaded: Dictionary = {}
var _event_joins: Dictionary = {}
var _event_creatures_dead: Dictionary = {}
var _event_spawn_sig := ""
## The townspeople and their daily plan, owned by the server.
var people
## The market, shop stock, crowd and night street count, owned by the server.
var life
## Per-character shop wallets, owned by the server and saved with the character.
var shop
## The last shop stock written to shop_state.json. Saves skip the file when equal.
var _saved_shop_stock := -1
## Say events and server log lines from the latest shop restock sync. They are
## attached to the answer for the nearby shop players only, once per refill.
var _shop_events: Array = []
var _shop_event_logs: Array = []
## Nearby talk and the town board, owned by the server.
var talk
## Per-character inventories and the open trades, owned by the server.
var trade
## Per-character bank lists, owned by the server and saved with the character.
var bank
## Piles of items on town tiles, owned by the server as world state. Not saved
## with any character; they last while the server runs.
var ground
## Wild creatures, owned by the server. Spawns come from the wild map file and
## nothing about them is saved, so a restart puts every creature back.
var creatures
## The one character name that may add or remove board notices. Empty means
## the board is read-only for every player until the server sets an owner.
var owner_name := ""
var _trade_pending: Dictionary = {}
var _expired_trade_names: Dictionary = {}
## Plain trade result lines made by a cancel or timeout, for the server log.
var _trade_logs: Array = []
var _board_cleared := false
## Per-request grant reason overrides set by a finished fight.
var _grant_reasons: Dictionary = {}
## Fractional fight tick accumulator, driven by the fixed server rate.
var fight_tick_accum := 0.0
## Set when a fixed fight tick recorded a finished fight and the world must save.
var _fight_tick_recorded := false


## Reads a chapter and builds an empty party. Returns false and keeps `errors`.
func start(path: String, save_path := "") -> bool:
	chapter_path = path
	var loader := ChapterLoader.new()
	chapter = loader.load_file(path)
	errors = loader.errors
	notes = loader.notes
	if chapter.is_empty():
		return false
	for beat: Dictionary in chapter["beats"]:
		beats[String(beat["id"])] = beat
	roles = Rules.load_roles()
	items = Rules.load_items()
	rare_limits = RareLimits.load_config(rare_limits_path)
	var rare_errors: Array = RareLimits.validate(
		rare_limits, items, RareLimits.load_fight_items(fight_items_path), rare_limits_path
	)
	if not rare_errors.is_empty():
		errors.append_array(rare_errors)
		_abort_start()
		return false
	traits = Method.load_traits()
	rituals = Method.load_rituals()
	hints = Method.load_hints()
	skills = Skills.load_skills()
	progress_config = Progress.load_config()
	discoveries_config = Discoveries.load_config()
	errors.append_array(Discoveries.validate(discoveries_config, progress_config))
	areas = WorldAreas.new()
	if not areas.setup(areas_path):
		return _config_failure("areas.json", areas_path, areas.errors)
	maps = areas.maps
	map = maps.get(TOWN_MAP, null)
	if map == null:
		errors.append("areas.json: areas data has no town map")
		_abort_start()
		return false
	map_name = String(map.name)
	party = Rules.new_party([], roles, {})
	party["save_path"] = save_path
	beat_id = ""
	check = {}
	finished = false
	advanced_beat = ""
	players = {}
	order = []
	fights = {}
	fight_seq = 0
	challenges = {}
	challenge_seq = 0
	parties = {}
	party_invites = {}
	party_seq = 0
	party_invite_seq = 0
	env = env_override if env_override != null else WorldEnv.new()
	world_events = WorldEvents.new()
	if not world_events.setup(events_path):
		return _config_failure("events.json", events_path, world_events.errors)
	people = WorldPeople.new()
	if not people.setup(map, env.total_minutes(), routine_path):
		return _config_failure("routine.json", routine_path, people.errors)
	life = WorldLife.new()
	life.setup(env.total_minutes())
	talk = WorldTalk.new()
	talk.setup(env.total_minutes())
	trade = WorldTrade.new()
	trade.setup()
	trade.rare_limits = rare_limits
	bank = WorldBank.new()
	bank.setup()
	ground = WorldGround.new()
	ground.setup()
	creatures = WorldCreatures.new()
	if not creatures.setup_areas(areas.all_areas(), maps):
		errors.append_array(creatures.errors)
		_abort_start()
		return false
	var event_error_count := errors.size()
	_validate_event_effects()
	if errors.size() > event_error_count:
		var effect_errors: Array = errors.slice(event_error_count)
		errors.resize(event_error_count)
		return _config_failure("events.json", events_path, effect_errors)
	shop_config = WorldShop.load_config(shop_config_path)
	var shop_errors: Array = WorldShop.validate(shop_config, items)
	if not shop_errors.is_empty():
		errors.append_array(shop_errors)
		_abort_start()
		return false
	restock_config = WorldShop.load_restock(restock_config_path)
	var restock_errors: Array = WorldShop.validate_restock(
		restock_config, shop_config, items
	)
	if not restock_errors.is_empty():
		errors.append_array(restock_errors)
		_abort_start()
		return false
	shop = WorldShop.new()
	shop.setup(WorldShop.starting_wallet(shop_config))
	trade.shop = shop
	interactives = WorldInteractives.new()
	if not interactives.setup(interactives_path, areas, maps, items):
		return _config_failure("interactives.json", interactives_path, interactives.errors)
	town_actions = WorldTownActions.new()
	if not town_actions.setup(map, town_actions_path):
		return _config_failure("town_actions.json", town_actions_path, town_actions.errors)
	training = WorldTraining.new()
	if not training.setup(map, training_path):
		return _config_failure("training.json", training_path, training.errors)
	weapons = WorldWeapons.new()
	if not weapons.setup(map, weapons_path, _weapon_known_discoveries()):
		return _config_failure("weapons.json", weapons_path, weapons.errors)
	part_weapons = WorldWeaponParts.new()
	if not part_weapons.setup(part_weapons_path):
		return _config_failure("weapon_parts.json", part_weapons_path, part_weapons.errors)
	pets = WorldPets.new()
	if not pets.setup(maps.get(WILD_MAP, map), pets_path):
		return _config_failure("pets.json", pets_path, pets.errors)
	hybrids = WorldHybrids.new()
	if not hybrids.setup(pets, hybrids_path):
		return _config_failure("hybrids.json", hybrids_path, hybrids.errors)
	pets.hybrids = weakref(hybrids)
	magic = WorldMagic.new()
	if not magic.setup(areas, maps, interactives, trade, items, magic_path):
		return _config_failure("magic.json", magic_path, magic.errors)
	maps[WorldTownActions.INTERIOR_MAP_ID] = town_actions.interior_map
	rest_config = WorldRest.load_config()
	if rest_config.is_empty():
		errors.append("rest config is missing or invalid: " + WorldRest.CONFIG_PATH)
		_abort_start()
		return false
	if map != null and map.rest != WorldRest.REST_TILE:
		errors.append("town rest tile does not match world_rest REST_TILE")
		_abort_start()
		return false
	for rest_map_id: String in WorldRest.REST_TILES:
		var rest_map = _map_of(rest_map_id)
		var rest_want: Vector2i = WorldRest.REST_TILES[rest_map_id]
		if rest_map == null or rest_map.rest != rest_want:
			errors.append(
				rest_map_id + " rest tile does not match world_rest REST_TILES"
			)
			_abort_start()
			return false
	trainer_conf = {}
	var trainer_text := FileAccess.get_file_as_string(TRAINER)
	if not trainer_text.is_empty():
		var parsed_trainer: Variant = JSON.parse_string(trainer_text)
		if typeof(parsed_trainer) == TYPE_DICTIONARY:
			trainer_conf = parsed_trainer
	_trade_pending = {}
	_expired_trade_names = {}
	_trade_logs = []
	_board_cleared = false
	_event_announcements = []
	_event_ground = {}
	_event_ground_loaded = {}
	_event_creatures_dead = {}
	_event_spawn_sig = ""
	world_events.prime(env.total_minutes())
	_load_event_world_state()
	if not _load_event_join_state():
		return _config_failure(
			WorldEvents.JOIN_STATE_NAME,
			String(store.root).path_join(WorldEvents.JOIN_STATE_NAME),
			["the event join state is corrupt or unreadable"]
		)
	if not _load_party_state():
		return _config_failure(
			PARTY_STATE_NAME,
			String(store.root).path_join(PARTY_STATE_NAME),
			["the party state is corrupt or unreadable"]
		)
	_sync_event_world()
	_interactive_state_loaded = false
	_load_interactive_world_state()
	_routine_state_loaded = false
	_load_routine_world_state()
	_load_shop_state()
	_saved_shop_stock = life.shop_stock if life != null else -1
	return true


## Stops start after a bad data file and leaves no half-loaded world behind.
func _config_failure(file_name: String, path: String, raw_errors: Array) -> bool:
	var line := "invalid data"
	if not raw_errors.is_empty():
		line = String(raw_errors[0])
	line = line.replace("\r", " ").replace("\n", " ").strip_edges()
	if line.is_empty():
		line = "invalid data"
	errors.append(file_name + " (" + path + "): " + line)
	_abort_start()
	return false


func _abort_start() -> void:
	areas = null
	maps = {}
	map = null
	map_name = "town"
	party = {}
	beat_id = ""
	check = {}
	finished = false
	advanced_beat = ""
	world_events = null
	people = null
	life = null
	talk = null
	trade = null
	bank = null
	ground = null
	creatures = null
	shop = null
	restock_config = {}
	rare_limits = {}
	interactives = null
	town_actions = null
	training = null
	weapons = null
	part_weapons = null
	pets = null
	magic = null
	env = null
	_routine_state_loaded = false
	players = {}
	order = []
	fights = {}
	challenges = {}
	parties = {}
	party_invites = {}
	party_seq = 0
	party_invite_seq = 0
	_event_announcements = []
	_event_ground = {}
	_event_ground_loaded = {}
	_event_joins = {}
	_event_creatures_dead = {}
	_event_spawn_sig = ""
	_interactive_state_loaded = false
	_trade_pending = {}
	_expired_trade_names = {}
	_trade_logs = []
	_board_cleared = false


## A player joins, or comes back with the same name. The role and the character
## stay in the world, so a reconnect gets the same character.
func join(name: String, peer := 0) -> Dictionary:
	var clean := _clean_plain(name).substr(0, MAX_NAME)
	if clean.is_empty():
		return {}
	if players.has(clean):
		players[clean]["peer"] = peer
		players[clean]["online"] = true
		trade.inventory_of(clean)
		if bank != null:
			bank.bank_of(clean)
		return view(clean)
	if players.size() >= MAX_PLAYERS:
		return {}
	var role := _free_role()
	if role.is_empty():
		return {}
	var start := _start_tile()
	players[clean] = {
		"role": role,
		"peer": peer,
		"seq": 0,
		"acted": "",
		"online": true,
		"map": TOWN_MAP,
		"x": start.x,
		"y": start.y,
		"safe": {"map": TOWN_MAP, "x": start.x, "y": start.y},
		"path": [],
		"page": false,
		"line": "",
		"resting": false,
		"rest_elapsed": 0.0,
		"work": {},
		"interactive_taken": {},
		"interactive_rest": {},
		"fight_id": "",
		"fight_log": [],
		"training_log": [],
		"training_open_until": 0.0,
		"last_fight": {},
	}
	trade.set_inventory(clean, [])
	if bank != null:
		bank.set_bank(clean, [])
	order.append(clean)
	_add_role(role)
	if beat_id.is_empty() and not finished:
		_enter(String(chapter["start"]))
	_note_start_grant(clean, "join")
	return view(clean)


## The player leaves, but the character stays. This is what a reconnect finds.
func leave(name: String) -> void:
	if not players.has(name):
		return
	_end_rest(name)
	if _in_party_fight(name):
		_party_drop_member(name)
	elif _in_fight(name):
		_end_fight_state(name, _fight_left_line(name, "left"))
	players[name]["online"] = false
	players[name]["peer"] = 0
	_cancel_trade_for_player(name, WorldTrade.LEFT_LINE, true)
	Rules.add_log(party, name + " left. The character waits.")
	_save_one(name)


## What one player may see. It holds no die and no decision, only the state.
func view(name: String) -> Dictionary:
	var p: Dictionary = players.get(name, {})
	if p.is_empty():
		return {}
	var role := String(p["role"])
	var beat := current_beat()
	var character := Method.character(party, role)
	var player_map := _map_of_player(name)
	var here_map = _map_of(player_map)
	var wallet: int = shop.wallet_of(name) if shop != null else 0
	var stock: int = clampi(life.shop_stock, 0, _shop_max_stock()) if life != null else 0
	var shop_now := _shop_now()
	var shop_restock_state: Dictionary = shop.restock_state() if shop != null else {}
	var shop_facts: Dictionary = (
		WorldShop.build_view(
			wallet,
			WorldShop.currency_name(shop_config),
			stock,
			_shop_max_stock(),
			shop_config,
			restock_config,
			shop_now,
			shop_restock_state
		)
	)
	if people != null and env != null and not people.shop_open(env.total_minutes()):
		shop_facts["text"] = WorldRoutine.SHOP_CLOSED_LINE
		shop_facts["lines"] = [WorldRoutine.SHOP_CLOSED_LINE]
	var training_facts: Dictionary = {}
	if training != null and env != null:
		training_facts = training.view_state(
			character,
			trade.inventory_of(name) if trade != null else [],
			p,
			now_time,
			_training_day(),
			player_map == TOWN_MAP
		)
	var weapon_facts: Dictionary = {}
	if weapons != null:
		weapon_facts = weapons.build_view(
			character,
			player_map,
			Vector2i(int(p.get("x", 0)), int(p.get("y", 0))),
			now_time
		)
	var part_weapon_facts: Dictionary = {}
	if part_weapons != null:
		part_weapon_facts = part_weapons.build_view(character)
	var pet_facts: Dictionary = {}
	if pets != null:
		pet_facts = pets.build_view(
			party,
			character,
			role,
			player_map,
			Vector2i(int(p.get("x", 0)), int(p.get("y", 0))),
			now_time,
			_online_roles()
		)
	if hybrids != null:
		pet_facts = hybrids.attach_view(
			pet_facts,
			character,
			player_map,
			Vector2i(int(p.get("x", 0)), int(p.get("y", 0))),
			wallet,
			WorldShop.currency_name(shop_config)
		)
	var magic_facts: Dictionary = {}
	if magic != null:
		var minute_now: int = int(env.total_minutes()) % 1440 if env != null else 0
		magic_facts = magic.build_view(
			party,
			character,
			role,
			player_map,
			Vector2i(int(p.get("x", 0)), int(p.get("y", 0))),
			now_time,
			minute_now
		)
	var creature_ladder_facts: Dictionary = {}
	if creatures != null:
		creature_ladder_facts = creatures.ladder_view(character)
	return {
		"name": name,
		"role": role,
		"map": player_map if here_map != null else map_name,
		"map_name": _map_display_name(player_map),
		"exits": _exits_view(player_map),
		"interactives":
		interactives.near_view(player_map, Vector2i(int(p.get("x", 0)), int(p.get("y", 0))), _interactive_taken_of(p))
		if interactives != null
		else [],
		"town_actions": town_actions.view_actions(player_map) if town_actions != null else [],
		"town_action_radius": town_actions.radius if town_actions != null else 0,
		"training": training_facts,
		"weapons": weapon_facts,
		"part_weapons": part_weapon_facts,
		"pets": pet_facts,
		"magic": magic_facts,
		"combat_log": training_facts.get("combat_log", []),
		"training_targets": training_facts.get("targets", []),
		"training_radius": int(training_facts.get("radius", 0)),
		"wallet": wallet,
		"shop": shop_facts,
		"shopkeeper":
		WorldShop.shopkeeper_view(shop_config) if player_map == TOWN_MAP else {},
		"world": env.state() if env != null else {},
		"events":
		world_events.view(env.total_minutes()) if world_events != null and env != null else {},
		"event_here": _event_here_view(name),
		"townspeople": people.state() if people != null and player_map == TOWN_MAP else [],
		"town_life": town_life() if player_map == TOWN_MAP else {},
		"page": bool(p.get("page", false)),
		"line": String(p.get("line", "")),
		"resting": bool(p.get("resting", false)),
		"health": _health_of(name),
		"health_max": _full_health(name),
		"skills":
		WorldSkills.build(party, character, skills, progress_config, now_time),
		"discoveries":
		WorldDiscoveries.build(
			character, creatures.plain_kinds() if creatures != null else [], _area_discovery_kinds()
		),
		"you": {"x": int(p.get("x", 0)), "y": int(p.get("y", 0))},
		"path": _tiles_json(p.get("path", [])),
		"marked": {"x": here_map.mark.x, "y": here_map.mark.y} if here_map != null else {},
		"players_at": _players_at(name),
		"ground_piles": ground.view_list(player_map) if ground != null else [],
		"creatures":
		creatures.view_list(player_map) if creatures != null and _is_wild_map(player_map) else [],
		"creature_ladder": creature_ladder_facts,
		"title": String(chapter.get("title", "")),
		"notice": String(chapter.get("text_status", "")) == "placeholder",
		"text": String(beat.get("text", "")),
		"kind": String(beat.get("kind", "")),
		"beat": beat_id,
		"seq": int(p.get("seq", 0)),
		"turn": Rules.current_role(party),
		"finished": finished,
		"check": check.duplicate(true),
		"check_line": Rules.check_line(check) if not check.is_empty() else "",
		"buttons": _buttons(name),
		"party": party.duplicate(true),
		"player_party": _party_view(name),
		"inventory": trade.inventory_of(name).duplicate() if trade != null else [],
		"journal": Method.reflection(character),
		"offer": _offer_of(character),
		"players": _players_line(),
		"log": party.get("log", []).duplicate(),
		"fight": _fight_view(name),
		"challenge": _challenge_for(name),
	}


## The small town life state: market flag, shop stock, crowd size and the
## number of townspeople out. No clutter list is sent.
func town_life() -> Dictionary:
	if env == null:
		return {}
	var out: Dictionary = life.state(env.minute) if life != null else {}
	if not _event_effects("market_extra_hours").is_empty():
		out["market_open"] = true
		out["crowd_size"] = maxi(int(out.get("crowd_size", 0)), 1)
	if out.has("crowd_size"):
		out["crowd_size"] = clampi(int(out.get("crowd_size", 0)), 0, WorldLife.MAX_CROWD)
	if out.has("shop_stock"):
		out["shop_stock"] = clampi(int(out.get("shop_stock", 0)), 0, _shop_max_stock())
	out["people_out"] = people.out_count() if people != null else 0
	return out


## The board state for a view sent when the board changes or a player reads it.
func board_view() -> Dictionary:
	return talk.state() if talk != null else {}


## True once after the board clear hour removed notices, so the server can
## send the empty board to every player one time.
func take_board_cleared() -> bool:
	var was := _board_cleared
	_board_cleared = false
	return was


## Moves the world clock, town life, townspeople and board by real seconds.
func advance_world(delta: float) -> bool:
	if env == null:
		return false
	var changed: bool = env.advance(delta)
	var life_changed := false
	if life != null and life.advance(env.total_minutes()):
		changed = true
		life_changed = true
	if life_changed:
		_save_shop_state()
	if people != null:
		if people.advance(delta, env.total_minutes(), Callable(self, "_blocked_for_person")):
			changed = true
		var late_lines: Array = people.take_notices()
		if not late_lines.is_empty():
			_event_announcements.append_array(late_lines)
			changed = true
	if talk != null and talk.advance(env.total_minutes()):
		_board_cleared = true
		changed = true
	if creatures != null:
		if creatures.advance(delta):
			changed = true
		var encounter_env: Dictionary = {
			"minute": env.minute if env != null else 400,
			"weather": env.weather if env != null else "clear",
		}
		if creatures.advance_encounters(party, players, encounter_env, delta, now_time, progress_config):
			changed = true
			save_all()
	if pets != null:
		var pet_env: Dictionary = {}
		if env != null and creatures != null:
			pet_env = creatures.env_state_for(env.minute, env.weather, pets.house_map)
		if pets.advance_pets(party, _online_roles(), delta, now_time, _pet_owner_places(), pet_env):
			changed = true
			save_all()
	if magic != null and magic.advance_magic(party, now_time):
		changed = true
		save_all()
	if world_events != null:
		var announced: Array = world_events.advance(env.total_minutes())
		if not announced.is_empty():
			_event_announcements.append_array(announced)
			changed = true
	if _sync_event_world():
		changed = true
	if advance_rest(delta):
		save_all()
		changed = true
	return changed


## Returns and clears event announcement say events for the server to deliver
## to every online player through the existing chat path.
func take_event_announcements() -> Array:
	var out := _event_announcements.duplicate(true)
	_event_announcements = []
	return out


## One effect kind from every event active at the server clock minute.
func _event_effects(effect_kind: String) -> Array:
	if world_events == null or env == null:
		return []
	return world_events.active_effects(env.total_minutes(), effect_kind)


## Checks event effect targets against the loaded maps, items and creatures so
## a bad event file refuses server start instead of applying a broken effect.
func _validate_event_effects() -> void:
	if world_events == null:
		return
	for event: Dictionary in world_events.entries:
		var event_id := String(event.get("id", ""))
		var place_id := String(event.get("place", ""))
		if maps.get(place_id, null) == null:
			errors.append("event place is not a loaded area: " + event_id + " " + place_id)
		var join: Dictionary = event.get("join", {})
		if String(join.get("kind", "")) == "item":
			var join_item := String(join.get("item", ""))
			if not items.has(join_item):
				errors.append("event join item is unknown: " + event_id + " " + join_item)
		elif String(join.get("kind", "")) == "skill":
			var join_skill := String(join.get("skill", ""))
			if not skills.has(join_skill):
				errors.append("event join skill is unknown: " + event_id + " " + join_skill)
	var wild_map = maps.get(WILD_MAP, null)
	var used_wild: Dictionary = {}
	if creatures != null:
		for creature: Dictionary in creatures.creatures:
			used_wild[Vector2i(int(creature.get("x", 0)), int(creature.get("y", 0)))] = true
	for entry: Dictionary in world_events.all_effects():
		var event_id := String(entry.get("event_id", ""))
		var effect: Dictionary = entry.get("effect", {})
		var effect_kind := String(effect.get("kind", ""))
		if effect_kind == "extra_creature_spawn":
			var kind_id := String(effect.get("creature_kind", ""))
			if creatures == null or not creatures.kinds.has(kind_id):
				errors.append("event extra_creature_spawn has unknown creature kind: " + event_id + " " + kind_id)
			var tile := Vector2i(int(effect.get("x", -1)), int(effect.get("y", -1)))
			if wild_map == null or not wild_map.walkable(tile.x, tile.y):
				errors.append("event extra_creature_spawn tile is not walkable wild: " + event_id)
			elif wild_map.gate.x >= 0 and tile == wild_map.gate:
				errors.append("event extra_creature_spawn tile is on the wild gate: " + event_id)
			elif used_wild.has(tile):
				errors.append("event extra_creature_spawn tile is already in use: " + event_id)
			used_wild[tile] = true
		elif effect_kind == "gather_node":
			var item_id := String(effect.get("item", ""))
			if not items.has(item_id):
				errors.append("event gather_node has unknown item: " + event_id + " " + item_id)
			var place_id := String(entry.get("place", TOWN_MAP))
			var place_map = maps.get(place_id, null)
			var tile := Vector2i(int(effect.get("x", -1)), int(effect.get("y", -1)))
			if place_map == null or not place_map.walkable(tile.x, tile.y):
				errors.append("event gather_node tile is not walkable in " + place_id + ": " + event_id)


## Keeps event-only wild creatures and gather piles in step with the active
## events. Called at start and whenever the server clock moves.
func _sync_event_world() -> bool:
	if world_events == null or env == null:
		return false
	var changed := false
	var spawn_entries: Array = []
	var wanted_ground: Dictionary = {}
	for event: Dictionary in world_events.active_events(env.total_minutes()):
		var event_id := String(event.get("id", ""))
		var occurrence_start := -1
		for raw_span: Variant in event.get("spans", []):
			if typeof(raw_span) != TYPE_DICTIONARY:
				continue
			var span_from := int((raw_span as Dictionary).get("from", 0))
			if occurrence_start < 0 or span_from < occurrence_start:
				occurrence_start = span_from
		var occurrence := event_id + "|" + str(occurrence_start)
		for raw_effect: Variant in event.get("effects", []):
			if typeof(raw_effect) != TYPE_DICTIONARY:
				continue
			var effect: Dictionary = raw_effect
			var effect_kind := String(effect.get("kind", ""))
			if effect_kind == "extra_creature_spawn":
				spawn_entries.append(
					{
						"event": event_id,
						"occurrence": occurrence,
						"creature_kind": String(effect.get("creature_kind", "")),
						"x": int(effect.get("x", 0)),
						"y": int(effect.get("y", 0)),
					}
				)
			elif effect_kind == "gather_node":
				var x := int(effect.get("x", 0))
				var y := int(effect.get("y", 0))
				var item_id := String(effect.get("item", ""))
				var place_id := String(event.get("place", TOWN_MAP))
				var key := occurrence + "|" + str(x) + "," + str(y) + "|" + item_id
				wanted_ground[key] = {
					"x": x,
					"y": y,
					"item": item_id,
					"count": maxi(1, int(effect.get("count", 1))),
					"map": place_id,
				}
	var spawn_sig := JSON.stringify(spawn_entries)
	if spawn_sig != _event_spawn_sig:
		_event_spawn_sig = spawn_sig
		if creatures != null:
			creatures.set_event_creatures(spawn_entries, _event_creatures_dead)
		changed = true
	for key: Variant in _event_ground.keys():
		if wanted_ground.has(key):
			continue
		var old: Dictionary = _event_ground[key]
		if ground != null:
			var old_left := int(old.get("left", 0))
			if old_left > 0:
				ground.remove_items(
					Vector2i(int(old.get("x", 0)), int(old.get("y", 0))),
					String(old.get("item", "")),
					old_left,
					String(old.get("map", TOWN_MAP))
				)
		_event_ground.erase(key)
		changed = true
	for key: Variant in wanted_ground:
		if _event_ground.has(key):
			continue
		var node: Dictionary = wanted_ground[key]
		var tile := Vector2i(int(node.get("x", 0)), int(node.get("y", 0)))
		var left := int(node.get("count", 1))
		if _event_ground_loaded.has(key):
			var saved_node: Dictionary = _event_ground_loaded[key]
			left = clampi(int(saved_node.get("left", 0)), 0, int(node.get("count", 1)))
			_event_ground_loaded.erase(key)
		var node_map := String(node.get("map", TOWN_MAP))
		_event_ground[key] = {
			"x": tile.x,
			"y": tile.y,
			"item": String(node.get("item", "")),
			"left": left,
			"map": node_map,
		}
		changed = true
		if ground != null and left > 0:
			ground.add_items(tile, String(node.get("item", "")), left, node_map)
	return changed


## Loads saved event ground amounts and defeated event creature keys.
## Loads the small join state beside routine_state.json. A missing file is
## clean. A corrupt or unreadable file returns false so start refuses plainly.
func _load_event_join_state() -> bool:
	_event_joins = {}
	if store == null or String(store.root).is_empty():
		return true
	var state_name := WorldEvents.JOIN_STATE_NAME
	var read: Dictionary = store.read_strict_state(state_name)
	if not bool(read.get("present", false)):
		return true
	if not bool(read.get("ok", false)):
		return false
	var data: Dictionary = read.get("data", {})
	for key: Variant in data:
		if StoreFile.is_format_key(String(key)):
			continue
		if String(key) != "joins":
			return false
	if typeof(data.get("joins", null)) != TYPE_DICTIONARY:
		return false
	var raw_joins: Dictionary = data.get("joins", {})
	if raw_joins.size() > 100000:
		return false
	var clean: Dictionary = {}
	for key: Variant in raw_joins:
		if typeof(key) != TYPE_STRING or String(key).is_empty():
			return false
		if typeof(raw_joins[key]) != TYPE_BOOL or not bool(raw_joins[key]):
			return false
		clean[String(key)] = true
	_event_joins = clean
	return true


## Writes the join state through the store beside routine_state.json.
func _save_event_join_state() -> void:
	if store == null or String(store.root).is_empty():
		return
	store.write_json(
		String(store.root).path_join(WorldEvents.JOIN_STATE_NAME),
		{"joins": _event_joins.duplicate(true)}
	)


## The small public event line for the player's current place, or {} when no
## event is on there. `joined` is true after this player joined this occurrence.
func _event_here_view(name: String) -> Dictionary:
	if world_events == null or env == null:
		return {}
	var here_map := _map_of_player(name)
	var current: Dictionary = world_events.current_event(env.total_minutes(), here_map)
	if current.is_empty():
		return {}
	var event_id := String(current.get("id", ""))
	var occurrence := String(current.get("occurrence", ""))
	return {
		"id": event_id,
		"name": String(current.get("name", "")),
		"description": String(current.get("description", "")),
		"kind": String(current.get("kind", "")),
		"place": here_map,
		"line": String(current.get("line", "")),
		"hour": int(current.get("hour", 0)),
		"minute": int(current.get("minute", 0)),
		"length": int(current.get("length", 0)),
		"joined": _event_joins.has(name + "|" + occurrence),
	}


## One small real result for the active event here: one item or one skill use.
## One join per player per occurrence, refused plainly the second time.
func _join_event(name: String, payload: Dictionary) -> Dictionary:
	if not payload.is_empty():
		return _no_change(name, Fight.SERVER_OWNS)
	if _in_fight(name):
		return _no_change(name, ALREADY_FIGHTING_LINE)
	var busy := _town_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	if world_events == null or env == null:
		return _no_change(name, EVENT_NO_EVENT_LINE)
	var here_map := _map_of_player(name)
	var current: Dictionary = world_events.current_event(env.total_minutes(), here_map)
	if current.is_empty():
		return _no_change(name, EVENT_NO_EVENT_LINE)
	var event_id := String(current.get("id", ""))
	var occurrence := String(current.get("occurrence", ""))
	var key := name + "|" + occurrence
	if _event_joins.has(key):
		return _no_change(name, EVENT_ALREADY_JOINED_LINE)
	var join: Dictionary = world_events.join_of(event_id)
	var join_kind := String(join.get("kind", ""))
	var line := ""
	if join_kind == "item":
		var item_id := String(join.get("item", ""))
		var count := maxi(1, int(join.get("count", 1)))
		if trade == null or not items.has(item_id):
			return _no_change(name, EVENT_NO_EVENT_LINE)
		if trade.inventory_of(name).size() + count > WorldGround.MAX_HELD_ITEMS:
			return _no_change(name, WorldGround.NO_ROOM_LINE)
		var moving: Array = []
		for _i: int in count:
			moving.append(item_id)
		var carry: String = trade.carry_refusal(name, moving)
		if not carry.is_empty():
			return _no_change(name, carry)
		trade.add_items(name, moving)
		if not (party.get("items", []) as Array).has(item_id):
			(party["items"] as Array).append(item_id)
		Rules.add_log(party, name + " joined " + event_id + " and got " + item_id + " x" + str(count) + ".")
		line = EVENT_JOIN_LINE_PREFIX + item_id + " x" + str(count)
	elif join_kind == "skill":
		var skill_id := String(join.get("skill", ""))
		if not skills.has(skill_id):
			return _no_change(name, EVENT_NO_EVENT_LINE)
		var role := String(players[name]["role"])
		var character := Method.character(party, role)
		var cap := Caps.state_of(character)
		if not Caps.try_use(cap, now_time):
			character[Caps.FIELD] = cap
			return _no_change(name, Caps.CAP_LINE)
		character[Caps.FIELD] = cap
		var skill_name := String(skills.get(skill_id, {}).get("name", skill_id))
		if Skills.use_one(character, skills, skill_id):
			Rules.add_log(
				party,
				(
					skill_name
					+ " is now level "
					+ str(Skills.level_of(character, skill_id, skills))
					+ "."
				)
			)
		Rules.add_log(party, name + " joined " + event_id + " and used " + skill_name + ".")
		line = EVENT_JOIN_LINE_PREFIX + skill_name + " +1 use"
	else:
		return _no_change(name, EVENT_NO_EVENT_LINE)
	_event_joins[key] = true
	players[name]["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": true, "ignored": ""}


func _load_event_world_state() -> void:
	if store == null or String(store.root).is_empty():
		return
	store.recover_state_file(WorldEvents.STATE_NAME)
	var path := String(store.root).path_join(WorldEvents.STATE_NAME)
	var data: Dictionary = store.read_json(path)
	if data.is_empty():
		return
	var raw_ground: Variant = data.get("ground", null)
	if typeof(raw_ground) == TYPE_DICTIONARY:
		for raw_key: Variant in raw_ground:
			var node_raw: Variant = (raw_ground as Dictionary)[raw_key]
			if typeof(node_raw) != TYPE_DICTIONARY:
				continue
			var node: Dictionary = node_raw
			var x := int(node.get("x", -1))
			var y := int(node.get("y", -1))
			var item_id := String(node.get("item", ""))
			var left := int(node.get("left", 0))
			if x < 0 or y < 0 or item_id.is_empty() or left < 0:
				continue
			_event_ground_loaded[String(raw_key)] = {
				"x": x,
				"y": y,
				"item": item_id,
				"left": left,
				"map": String(node.get("map", TOWN_MAP)),
			}
	var raw_dead: Variant = data.get("creatures", null)
	if typeof(raw_dead) == TYPE_DICTIONARY:
		for raw_key: Variant in raw_dead:
			if bool((raw_dead as Dictionary)[raw_key]):
				_event_creatures_dead[String(raw_key)] = true


## Saves event ground amounts and defeated event creature keys through the store.
func _save_event_world_state() -> void:
	if store == null or String(store.root).is_empty():
		return
	var path := String(store.root).path_join(WorldEvents.STATE_NAME)
	store.write_json(
		path,
		{"ground": _event_ground.duplicate(true), "creatures": _event_creatures_dead.duplicate(true)}
	)


## Work wait after any active work_bonus effects, never below zero.
func _work_cooldown_seconds() -> float:
	var cut := 0.0
	for effect: Dictionary in _event_effects("work_bonus"):
		cut += maxf(0.0, float(effect.get("cooldown_cut_seconds", 0.0)))
	return maxf(0.0, WorldWork.WORK_COOLDOWN_SECONDS - cut)


## The refusal line for a client action that tries to change town life.
func _town_life_refusal(action: String) -> String:
	if MARKET_ACTIONS.has(action):
		return SERVER_OWNS_MARKET
	if SHOP_ACTIONS.has(action):
		return SERVER_OWNS_SHOP
	if CROWD_ACTIONS.has(action):
		return SERVER_OWNS_CROWD
	if NIGHT_OUT_ACTIONS.has(action):
		return SERVER_OWNS_NIGHT_OUT
	return ""


## One message from one player. `seq` is the client's own counter: a repeat is
## ignored, a stale number gets the state back, and a new number is accepted.
func handle(name: String, action: String, payload: Dictionary, seq: int) -> Dictionary:
	if action == "hello":
		return _hello(name, seq)
	if not players.has(name):
		return {"view": {}, "changed": false, "ignored": "unknown player"}
	if not fights.is_empty():
		_party_check_drops()
	var p: Dictionary = players[name]
	for fid: Variant in fights:
		var active_fight = fights[fid]
		if active_fight != null:
			active_fight.server_now = now_time
	var expired_deliver := expire_trades()
	var answer := {"view": view(name), "changed": false, "ignored": ""}
	var grant_before: Dictionary = {}
	var trade_before: Dictionary = {}
	var grant_active := store != null and not INTERACTIVE_ACTIONS.has(action)
	var previous_seq := int(p.get("seq", 0))
	if seq > 0 and seq == int(p.get("seq", 0)):
		answer["ignored"] = "repeat"
	elif seq > 0 and seq < int(p.get("seq", 0)):
		answer["ignored"] = "stale"
	else:
		if seq > 0:
			p["seq"] = seq
		var was_resting := bool(p.get("resting", false))
		trade_before = _trade_log_snapshot(name, action)
		if grant_active:
			grant_before = _grant_snapshot()
			_grant_reasons = {}
		answer = _dispatch(name, action, payload)
		if String(answer.get("ignored", "")) == "unknown command":
			p["seq"] = previous_seq
			answer["view"] = view(name)
		if was_resting and not bool(p.get("resting", false)) and not bool(answer.get("changed", false)):
			answer["changed"] = true
		if bool(answer.get("changed", false)):
			save_all()
		if grant_active:
			_grant_record(grant_before, _grant_snapshot(), name, _grant_reason(action))
			_grant_reasons = {}
	if not expired_deliver.is_empty():
		answer = _merge_trade_deliver(answer, expired_deliver)
	if not _trade_logs.is_empty() and not answer.has("trade_log"):
		answer["trade_log"] = _trade_logs.pop_front()
	if (
		action.begins_with("trade_")
		and not answer.has("trade_log")
		and String(answer.get("ignored", "")) != ""
	):
		answer["trade_log"] = _trade_refusal_log(name, action, payload, answer, trade_before)
	return _attach_shop_announcements(answer)


## A character joins the world. A saved character comes back to its own party,
## beat, turn and sequence number. A new character takes a free seat.
func resume(doc: Dictionary, peer: int) -> Dictionary:
	var name := String(doc.get("name", ""))
	if name.is_empty():
		return {}
	if players.has(name):
		players[name]["peer"] = peer
		players[name]["online"] = true
		trade.inventory_of(name)
		if bank != null:
			bank.bank_of(name)
		return view(name)
	if players.size() >= MAX_PLAYERS:
		return {}
	var saved: Dictionary = doc.get("party", {})
	# A live party is never overwritten by a saved one. A character that comes
	# back while others play takes a free seat in the party that is running.
	if saved.is_empty() or not players.is_empty():
		return _seat_new(doc, peer)
	party = saved.duplicate(true)
	party["save_path"] = ""
	beat_id = String(doc.get("beat", ""))
	finished = bool(doc.get("finished", false))
	advanced_beat = String(doc.get("advanced_beat", ""))
	check = doc.get("check", {}).duplicate(true)
	var start := _start_tile()
	var place := _saved_place(doc, start)
	var saved_tile: Vector2i = place["tile"]
	players[name] = {
		"role": String(doc.get("role", "")),
		"peer": peer,
		"seq": int(doc.get("seq", 0)),
		"acted": "",
		"online": true,
		"character": String(doc.get("id", "")),
		"map": String(place["map"]),
		"x": saved_tile.x,
		"y": saved_tile.y,
		"safe": _safe_after_place(String(place["map"]), saved_tile),
		"path": [],
		"page": false,
		"line": "",
		"resting": false,
		"rest_elapsed": 0.0,
		"work": WorldWork.normalize(doc.get(WorldWork.FIELD, {})),
		"interactive_taken": {},
		"interactive_rest": {},
		"fight_id": "",
		"fight_log": doc.get("fight_log", []).duplicate(true),
		"training_log": doc.get("training_log", []).duplicate(true) if typeof(doc.get("training_log", [])) == TYPE_ARRAY else [],
		"training_open_until": 0.0,
		"last_fight": doc.get("last_fight", {}).duplicate(true),
	}
	_restore_weapon_state(doc, String(players[name].get("role", "")))
	_restore_part_weapon_state(doc, String(players[name].get("role", "")))
	_restore_pet_state(doc, String(players[name].get("role", "")))
	_restore_magic_state(doc, String(players[name].get("role", "")))
	_restore_encounter_state(doc, String(players[name].get("role", "")))
	_load_inventory(name, doc)
	_load_bank(name, doc)
	_load_wallet(name, doc)
	_load_interactive_taken(name, doc)
	_load_interactive_rest(name, doc)
	order.append(name)
	_skip_turn_to_a_seat()
	return view(name)


## A character with no saved party, or one that joins a party already running.
func _seat_new(doc: Dictionary, peer: int) -> Dictionary:
	var name := String(doc.get("name", ""))
	var role := String(doc.get("role", ""))
	if role.is_empty() or party.get("roles", []).has(role):
		role = _free_role()
	if role.is_empty():
		return {}
	var start := _start_tile()
	var place := _saved_place(doc, start)
	var saved_tile: Vector2i = place["tile"]
	players[name] = {
		"role": role,
		"peer": peer,
		"seq": 0,
		"acted": "",
		"online": true,
		"character": String(doc.get("id", "")),
		"map": String(place["map"]),
		"x": saved_tile.x,
		"y": saved_tile.y,
		"safe": _safe_after_place(String(place["map"]), saved_tile),
		"path": [],
		"page": false,
		"line": "",
		"resting": false,
		"rest_elapsed": 0.0,
		"work": WorldWork.normalize(doc.get(WorldWork.FIELD, {})),
		"interactive_taken": {},
		"interactive_rest": {},
		"fight_id": "",
		"fight_log": doc.get("fight_log", []).duplicate(true),
		"training_log": doc.get("training_log", []).duplicate(true) if typeof(doc.get("training_log", [])) == TYPE_ARRAY else [],
		"training_open_until": 0.0,
		"last_fight": doc.get("last_fight", {}).duplicate(true),
	}
	_load_inventory(name, doc)
	_load_bank(name, doc)
	_load_wallet(name, doc)
	_load_interactive_taken(name, doc)
	_load_interactive_rest(name, doc)
	order.append(name)
	_add_role(role)
	_restore_weapon_state(doc, role)
	_restore_part_weapon_state(doc, role)
	_restore_pet_state(doc, role)
	_restore_magic_state(doc, role)
	_restore_encounter_state(doc, role)
	if beat_id.is_empty() and not finished:
		_enter(String(chapter["start"]))
	_note_start_grant(name, "join")
	return view(name)


## Writes every seated character. Called after every beat, on a disconnect and
## when the server stops.
func save_all() -> void:
	if store == null:
		return
	for name: String in players:
		_save_one(name)
	_save_interactive_world_state()
	_save_event_world_state()
	_save_event_join_state()
	_save_party_state()
	_save_routine_world_state()
	_save_shop_state()


func _save_one(name: String) -> void:
	if store == null:
		return
	var p: Dictionary = players.get(name, {})
	var id := String(p.get("character", ""))
	if id.is_empty():
		return
	# Keep the account that owns this character, so a saved character still
	# belongs to its account after a restart.
	var owned: Dictionary = store.load_character(id)
	var character_role := String(p.get("role", ""))
	var weapon_state: Dictionary = {}
	if weapons != null and not character_role.is_empty():
		weapon_state = weapons.ensure_state(Method.character(party, character_role)).duplicate(true)
	var part_weapon_state: Dictionary = {}
	if part_weapons != null and not character_role.is_empty():
		part_weapon_state = part_weapons.ensure_state(Method.character(party, character_role)).duplicate(true)
	var pet_state: Dictionary = {}
	if pets != null and not character_role.is_empty():
		pet_state = pets.ensure_state(Method.character(party, character_role)).duplicate(true)
	var magic_state: Dictionary = {}
	if magic != null and not character_role.is_empty():
		magic_state = magic.ensure_state(Method.character(party, character_role)).duplicate(true)
	var encounter_state: Dictionary = {}
	if creatures != null and not character_role.is_empty():
		encounter_state = creatures.ensure_state(Method.character(party, character_role)).duplicate(true)
	var doc := {
		"id": id,
		"account": String(owned.get("account", "")),
		"email": String(owned.get("email", "")),
		"created": String(owned.get("created", "")),
		"name": name,
		"role": String(p.get("role", "")),
		"chapter": chapter_path,
		"beat": beat_id,
		"finished": finished,
		"advanced_beat": advanced_beat,
		"check": check,
		"seq": int(p.get("seq", 0)),
		"map": _map_of_player(name),
		"x": int(p.get("x", 0)),
		"y": int(p.get("y", 0)),
		"party": party,
		"weapons": weapon_state,
		"part_weapons": part_weapon_state,
		"pets": pet_state,
		"magic": magic_state,
		"creature_encounters": encounter_state,
		"inventory": trade.inventory_of(name).duplicate() if trade != null else [],
		"bank": bank.bank_of(name).duplicate() if bank != null else [],
		"wallet": shop.wallet_of(name) if shop != null else 0,
		"work": WorldWork.normalize(p.get("work", {})),
		"interactive_taken": _interactive_taken_of(p).keys(),
		"interactive_rest": p.get("interactive_rest", {}).duplicate(true) if typeof(p.get("interactive_rest", {})) == TYPE_DICTIONARY else {},
		"interactive_world": interactives.snapshot() if interactives != null else {},
		"fight_log": p.get("fight_log", []),
		"training_log": p.get("training_log", []),
		"last_fight": p.get("last_fight", {}),
		"session_id": String(owned.get("session_id", "")),
		"login_time": owned.get("login_time", 0),
		"last_seen": owned.get("last_seen", 0),
		"updated": Time.get_datetime_string_from_system(true),
	}
	store.save_character(doc)


## The saved turn may point at a role nobody plays. Move it to the next role
## that has a player, so the party can still act.
func _skip_turn_to_a_seat() -> void:
	var ids: Array = party.get("roles", [])
	if ids.is_empty():
		return
	var turn := int(party.get("turn", 0)) % ids.size()
	for step in ids.size():
		if _role_seated(String(ids[(turn + step) % ids.size()])):
			party["turn"] = (turn + step) % ids.size()
			return


func _role_seated(role: String) -> bool:
	for name: String in players:
		if String(players[name]["role"]) == role:
			return true
	return false


func _hello(name: String, seq: int) -> Dictionary:
	var joined := join(name, 0)
	if joined.is_empty():
		return {"view": {}, "changed": false, "ignored": "the world is full"}
	players[name]["seq"] = seq
	return {"view": joined, "changed": true}


func _dispatch(name: String, action: String, payload: Dictionary) -> Dictionary:
	var answer := {"view": view(name), "changed": false, "ignored": "unknown command"}
	if action != "rest":
		_end_rest(name)
	var refusal := ""
	if action in TIME_ACTIONS:
		refusal = SERVER_OWNS_CLOCK
	elif action in PEOPLE_ACTIONS:
		refusal = SERVER_MOVES_PEOPLE
	elif action in EVENT_SET_ACTIONS:
		refusal = SERVER_OWNS_EVENTS
	elif action in AREA_SET_ACTIONS:
		refusal = SERVER_OWNS_AREAS
	elif action in INTERACTIVE_SET_ACTIONS:
		refusal = WorldInteractives.SERVER_OWNS_LINE
	elif action in BOARD_SET_ACTIONS:
		refusal = WorldTalk.SERVER_OWNS_BOARD
	elif action in TRADE_SET_ACTIONS:
		refusal = WorldTrade.SERVER_OWNS_ITEMS
	elif action in WALLET_ACTIONS:
		refusal = SERVER_OWNS_WALLET
	else:
		refusal = _town_life_refusal(action)
	if not refusal.is_empty():
		return _no_change(name, refusal)
	if action in ["move", "teleport", "position", "set_position"]:
		return _no_change(name, "the server moves you")
	if action in EXPERIENCE_SET_ACTIONS:
		return _no_change(name, SERVER_OWNS_EXPERIENCE)
	if action in SKILL_GRANT_ACTIONS:
		return _no_change(name, SERVER_OWNS_SKILL)
	if action == "fight_result" and (not _in_fight(name) or _fight_finished(name)):
		return _no_change(name, FIGHT_OVER_LINE)
	if (
		action
		in [
			"fight_result",
			"fight_health",
			"fight_position",
			"fight_stamina",
			"fight_percent",
			"fight_clock",
			"fight_seed",
			"fight_roll",
			"set_result",
			"set_health",
			"set_roll",
			"set_fight_seed",
			"set_skill_cap",
			"skill_cap",
			"clear_skill_cap",
			"reset_skill_cap",
			"set_skill",
			"set_progress_skills",
			"set_skill_tiers",
			"skill_tiers",
			"clear_skill_tiers",
			"set_tier",
			"tier_result",
			"set_discoveries",
			"set_discovery",
			"add_discovery",
			"clear_discoveries",
			"reset_discoveries",
			"discovery_result",
			"set_work",
			"work_time",
			"set_work_time",
			"clear_work",
			"reset_work",
			"work_result",
		]
	):
		return _no_change(name, Fight.SERVER_OWNS)
	if action == "roll" and _in_fight(name):
		return _no_change(name, Fight.SERVER_OWNS)
	if _in_fight(name) and action in ["drop", "drop_item", "take"]:
		return _no_change(name, ALREADY_FIGHTING_LINE)
	if (
		_in_fight(name)
		and (
			action
			in [
				"training_strike",
				"train_strike",
				"training_attack",
				"train_attack",
				"attack_target",
				"strike",
				"train",
				"spar",
				"train_light",
				"train_heavy",
				"train_sweep",
				"training_light",
				"training_heavy",
				"training_sweep",
				"use_waterskin",
				"drink_waterskin",
				"waterskin",
				"waterskin_use",
				"choose",
				"advance",
				"use_item",
				"rest",
				"act",
				"take_offer",
				"pass_offer",
				"raise",
				"press",
				"close",
				"trade_offer",
				"trade_accept",
				"trade_decline",
				"trade_change",
				"bank",
				"bank_read",
				"bank_list",
				"bank_deposit",
				"bank_withdraw",
				"work",
				"shop",
				"buy",
				"sell",
				"use",
				"use_interactive",
				"interact",
				"town_talk",
				"talk_townsperson",
				"town_drink",
				"drink",
				"town_read_sign",
				"read_sign",
				"town_enter",
				"enter_building",
				"town_leave",
				"leave_building",
			]
		)
	):
		return _no_change(name, "the fight is open")
	if _map_of_player(name) != TOWN_MAP and CHAPTER_ACTIONS.has(action):
		return _no_change(name, NO_CHAPTER_LINE)
	if (
		_in_fight(name)
		and action
		in ["weapon_make", "forge_weapon", "make_weapon", "weapon_forge", "weapon_enhance", "enhance_weapon", "weapon_harden", "harden_weapon", "part_weapon_make", "weapon_parts_make", "make_part_weapon", "part_weapon_enhance", "weapon_parts_enhance", "enhance_part_weapon", "part_weapon_harden", "weapon_parts_harden", "harden_part_weapon"]
	):
		return _no_change(name, "the fight is open")
	if (
		(action.begins_with("fight_") or action in ["challenge", "start_fight", "creature_fight"])
		and not _client_number_refusal(payload).is_empty()
	):
		return _no_change(name, Fight.SERVER_OWNS)
	match action:
		"start_fight":
			answer = _start_fight(name, payload)
		"fight_creature", "creature_fight":
			answer = _start_creature_fight(name, payload)
		"party_invite", "party":
			answer = _party_invite(name, payload)
		"party_accept", "party_join":
			answer = _party_accept(name, payload)
		"party_decline":
			answer = _party_decline(name, payload)
		"party_leave":
			answer = _party_leave(name, payload)
		"party_kick", "party_remove":
			answer = _party_kick(name, payload)
		"fight_challenge":
			answer = _challenge(name, payload)
		"challenge":
			answer = _challenge(name, payload)
		"fight_answer":
			answer = _challenge_answer(name, payload)
		"fight_respond":
			answer = _challenge_answer(name, payload)
		"fight_accept":
			answer = _challenge_answer(name, payload, "accept")
		"fight_decline":
			answer = _challenge_answer(name, payload, "decline")
		"fight_action":
			answer = _fight_action(name, payload)
		"fight_pick":
			answer = _fight_pick(name, payload)
		"fight_move":
			answer = _fight_move(name, payload)
		"fight_ring":
			answer = _fight_ring(name, payload)
		"fight_press":
			answer = _fight_press(name, payload)
		"fight_tick":
			answer = _fight_tick(name, payload)
		"fight_close":
			answer = _fight_close(name)
		"fight_leave", "leave_fight", "walk_away":
			answer = _fight_close(name)
		"choose":
			answer = _choose(name, payload)
		"roll":
			answer = _roll(name, payload)
		"advance":
			answer = _advance(name)
		"use_item":
			answer = _use_item(name, payload)
		"rest":
			answer = _rest(name)
		"act":
			answer = _act(name, payload)
		"take_offer":
			answer = _take_offer(name, payload)
		"pass_offer":
			answer = _pass_offer(name)
		"raise":
			answer = _raise(name, payload)
		"walk":
			answer = _walk(name, payload)
		"use_exit", "exit", "travel":
			answer = _use_exit(name, payload)
		"stop":
			answer = _stop(name)
		"press":
			answer = _press(name)
		"close":
			answer = _close(name)
		"say":
			answer = _say(name, payload)
		"who", "nearby", "who_around":
			answer = _who(name)
		"board", "board_read", "read_board":
			answer = _read_board(name)
		"board_add", "board_post", "post_notice":
			answer = _board_add(name, payload)
		"board_remove", "board_delete", "remove_notice":
			answer = _board_remove(name, payload)
		"trade_offer":
			answer = _trade_offer(name, payload)
		"trade_accept", "trade_answer", "trade_respond":
			answer = _trade_answer(name, payload)
		"trade_decline":
			answer = _trade_answer(name, payload, "decline")
		"trade_change":
			answer = _trade_change(name, payload)
		"drop_item", "drop":
			answer = _drop_item(name, payload)
		"take":
			answer = _take_ground(name, payload)
		"bank", "bank_read", "bank_list":
			answer = _bank_read(name)
		"bank_deposit":
			answer = _bank_deposit(name, payload)
		"bank_withdraw":
			answer = _bank_withdraw(name, payload)
		"work":
			answer = _work(name)
		"join_event", "join":
			answer = _join_event(name, payload)
		"shop":
			answer = _shop_read(name, payload)
		"buy":
			answer = _shop_buy(name, payload)
		"sell":
			answer = _shop_sell(name, payload)
		"talk", "talk_shopkeeper", "talk_to_shopkeeper", "greet", "greet_shopkeeper", "speak_shopkeeper":
			answer = _shopkeeper_talk(name, payload)
		"use", "use_interactive", "interact":
			answer = _use_interactive(name, payload)
		"town_talk", "talk_townsperson":
			answer = _town_talk(name, payload)
		"town_drink", "drink":
			answer = _town_drink(name, payload)
		"training_strike", "train_strike", "training_attack", "train_attack", "attack_target", "strike", "train", "spar":
			answer = _training_strike(name, payload)
		"train_light", "training_light":
			answer = _training_strike(name, payload, "light")
		"train_heavy", "training_heavy":
			answer = _training_strike(name, payload, "heavy")
		"train_sweep", "training_sweep":
			answer = _training_strike(name, payload, "sweep")
		"use_waterskin", "drink_waterskin", "waterskin", "waterskin_use":
			answer = _use_waterskin(name, payload)
		"town_read_sign", "read_sign":
			answer = _town_read_sign(name, payload)
		"town_enter", "enter_building":
			answer = _town_enter(name, payload)
		"town_leave", "leave_building":
			answer = _town_leave(name, payload)
		"skills":
			answer = _skills(name)
		"discoveries":
			answer = _discoveries(name)
		"weapons", "weapon_list", "weapon_show":
			answer = _weapons(name)
		"weapon_make", "forge_weapon", "make_weapon", "weapon_forge":
			answer = _weapon_make(name, payload)
		"weapon_enhance", "enhance_weapon":
			answer = _weapon_enhance(name, payload)
		"weapon_harden", "harden_weapon":
			answer = _weapon_harden(name, payload)
		"weapon_carry", "carry_weapon":
			answer = _weapon_carry(name, payload)
		"part_weapons", "weapon_parts_view":
			answer = _part_weapons(name)
		"part_weapon_make", "weapon_parts_make", "make_part_weapon":
			answer = _part_weapon_action(name, payload, "make")
		"part_weapon_enhance", "weapon_parts_enhance", "enhance_part_weapon":
			answer = _part_weapon_action(name, payload, "enhance")
		"part_weapon_harden", "weapon_parts_harden", "harden_part_weapon":
			answer = _part_weapon_action(name, payload, "harden")
		"law_check", "guard_check", "weapon_law_check":
			answer = _weapon_law_check(name, payload)
		"pets", "pet_list", "pet_view":
			answer = _pets(name)
		"pet_tame", "tame_pet":
			answer = _pet_action(name, payload, "tame")
		"pet_capture", "capture_pet":
			answer = _pet_action(name, payload, "capture")
		"pet_catch", "catch_stray", "pet_stray":
			answer = _pet_action(name, payload, "catch")
		"pet_call", "call_pet":
			answer = _pet_action(name, payload, "call")
		"pet_spend_time", "pet_time", "spend_time_pet":
			answer = _pet_action(name, payload, "time")
		"pet_feed", "feed_pet":
			answer = _pet_action(name, payload, "feed")
		"pet_hit", "hit_pet":
			answer = _pet_action(name, payload, "hit")
		"pet_pair", "pair_pets", "pet_hybrid":
			answer = _pet_action(name, payload, "pair")
		"magic", "magic_view", "magic_list":
			answer = _magic(name)
		"magic_self", "magic_self_view":
			answer = _magic_self(name, payload)
		"magic_way", "magic_discover", "magic_ask_teacher", "magic_read_text":
			answer = _magic_action(name, payload, "way")
		"magic_study", "magic_lesson":
			answer = _magic_action(name, payload, "study")
		"magic_practice", "magic_practise":
			answer = _magic_action(name, payload, "practice")
		"magic_part", "magic_learn_part":
			answer = _magic_action(name, payload, "part")
		"magic_prove":
			answer = _magic_action(name, payload, "prove")
		"magic_learn":
			answer = _magic_action(name, payload, "learn")
		"magic_cast", "cast_spell":
			answer = _magic_action(name, payload, "cast")
	return answer


## One step for every character on a path. The server moves them; a client only
## asked for a tile. Returns true when anyone moved.
func step() -> bool:
	var moved := false
	var grant_active := store != null
	var grant_before: Dictionary = {}
	if grant_active:
		grant_before = _grant_snapshot()
		_grant_reasons = {}
	for name: String in players:
		var p: Dictionary = players[name]
		var route: Array = p.get("path", [])
		if route.is_empty():
			continue
		var next: Vector2i = route.pop_front()
		p["path"] = route
		var map_id := _map_of_player(name)
		var exit: Dictionary = areas.exit_at(map_id, next) if areas != null else {}
		if not exit.is_empty():
			_end_rest(name)
			if _travel_exit(name, map_id, exit):
				if grant_active:
					_grant_reasons[name] = "gate"
				moved = true
				continue
			p["path"] = []
			p["line"] = EXIT_BLOCKED_LINE
			moved = true
			continue
		var here_map = _map_of(map_id)
		var blocked: bool = here_map == null or not here_map.walkable(next.x, next.y) or _blocked_tiles(map_id, name).has(next)
		if blocked:
			p["path"] = []
			p["line"] = "that tile is blocked"
			moved = true
			continue
		_end_rest(name)
		p["x"] = next.x
		p["y"] = next.y
		if map_id == TOWN_MAP:
			_remember_safe_town(name, next)
		if grant_active:
			_grant_reasons[name] = "walk"
		moved = true
	_check_trades_after_step()
	if moved:
		_party_check_drops()
	if grant_active and moved:
		_grant_record(grant_before, _grant_snapshot(), "", "walk")
		_grant_reasons = {}
	return moved


## "Walk to this tile". The server checks the tile and finds the path itself,
## so a client never says where its character is.
func _walk(name: String, payload: Dictionary) -> Dictionary:
	if map == null:
		return _no_change(name, "no map")
	var p: Dictionary = players[name]
	if bool(p.get("page", false)):
		return _no_change(name, "the chapter is open")
	for key: Variant in payload:
		if String(key) != "to":
			return _no_change(name, SERVER_OWNS_AREAS)
	var raw_to: Variant = payload.get("to", null)
	if typeof(raw_to) != TYPE_DICTIONARY:
		return _no_change(name, "no tile")
	for key: Variant in raw_to:
		if String(key) != "x" and String(key) != "y":
			return _no_change(name, SERVER_OWNS_AREAS)
	var to := _strict_tile_of(raw_to)
	if to.x < 0 or to.y < 0:
		return _no_change(name, "no tile")
	var map_id := _map_of_player(name)
	var player_map = _map_of(map_id)
	if player_map == null:
		return _no_change(name, "no map")
	if not player_map.walkable(to.x, to.y):
		return _no_change(name, "that tile is blocked")
	var blocked := _blocked_tiles(map_id, name)
	if blocked.has(to):
		return _no_change(name, "that tile is blocked")
	var from := Vector2i(int(p["x"]), int(p["y"]))
	var route: Array = PathFinder.find(player_map, from, to, blocked)
	if route.is_empty():
		return _no_change(name, "no way there")
	_end_rest(name)
	if _in_fight(name):
		if _in_party_fight(name):
			# Moving within reach keeps the member in the shared fight; a step
			# out of reach drops only that member in step().
			pass
		else:
			_end_fight_state(name, _fight_left_line(name, "walked away"))
	p["path"] = route
	p["line"] = ""
	return {"view": view(name), "changed": true, "ignored": ""}


func _stop(name: String) -> Dictionary:
	_end_rest(name)
	if _in_fight(name):
		if _in_party_fight(name):
			_party_drop_member(name)
		else:
			_end_fight_state(name, _fight_left_line(name, "walked away"))
	players[name]["path"] = []
	return {"view": view(name), "changed": true}


func _is_trainer_target(target: String) -> bool:
	return TRAINER_TARGETS.has(target)


func _trainer_id() -> String:
	return String(trainer_conf.get("id", "training partner"))


func _trainer_tile() -> Vector2i:
	var tid := _trainer_id()
	if people != null:
		for entry: Dictionary in people.state():
			if String(entry.get("id", "")) == tid:
				return Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))
	var tile: Variant = trainer_conf.get("tile", {})
	if typeof(tile) == TYPE_DICTIONARY:
		var d: Dictionary = tile
		return Vector2i(int(d.get("x", -1)), int(d.get("y", -1)))
	return Vector2i(-1, -1)


func _is_training_fight(name: String) -> bool:
	var fid := String(players.get(name, {}).get("fight_id", ""))
	var fight = fights.get(fid, null)
	return fight != null and bool(fight.get("trainer_mode"))


func _fight_finished(name: String) -> bool:
	var fid := String(players.get(name, {}).get("fight_id", ""))
	var fight = fights.get(fid, null)
	return fight != null and bool(fight.get("finished"))


## Ends one fight for the player. A pvp fight left before a result ends for
## both players, and both get one plain line. A finished fight is recorded
## first, then both players return to their town tiles together with the same
## server result line. Position, inventory and chapter place do not change.
func _end_fight_state(name: String, line := "") -> bool:
	var fid := String(players.get(name, {}).get("fight_id", ""))
	if fid.is_empty():
		return false
	var fight = fights.get(fid, null)
	if fight != null and String(fight.get("mode")) == "pvp":
		if bool(fight.get("finished")):
			_record_fight(fight)
			var result_line := _fight_result_line(fight)
			if result_line.is_empty():
				result_line = FIGHT_ENDED_NOTICE
			for other: String in players:
				if String(players[other].get("fight_id", "")) != fid:
					continue
				players[other]["fight_id"] = ""
				if bool(players[other].get("online", true)) or other == name:
					players[other]["line"] = result_line
			fights.erase(fid)
			return true
		var spoken := line if not line.is_empty() else _fight_left_line(name, "left")
		var shared := false
		for other: String in players:
			if String(players[other].get("fight_id", "")) != fid:
				continue
			players[other]["fight_id"] = ""
			if bool(players[other].get("online", true)) or other == name:
				players[other]["line"] = spoken
			shared = true
		if shared:
			fights.erase(fid)
		return true
	players[name]["fight_id"] = ""
	var kept := false
	for other: String in players:
		if String(players[other].get("fight_id", "")) == fid:
			kept = true
			break
	if not kept:
		fights.erase(fid)
		if fight != null and String(fight.mode) == "creature":
			_release_creature_fight(fight)
	return true


## The key. On a door it names the door; on the marked tile it opens the chapter.
func _press(name: String) -> Dictionary:
	var p: Dictionary = players[name]
	var here := Vector2i(int(p["x"]), int(p["y"]))
	var current = _map_of(_map_of_player(name))
	var tile: String = current.tile_at(here.x, here.y) if current != null else ""
	if tile == "door":
		p["line"] = "PLACEHOLDER: This is the door at " + str(here.x) + ", " + str(here.y) + "."
	elif current != null and here == current.mark:
		p["page"] = true
		p["path"] = []
		p["line"] = "PLACEHOLDER: The chapter opens."
	else:
		p["line"] = "PLACEHOLDER: Nothing here. Stand on the marked tile to open the chapter."
	return {"view": view(name), "changed": true}


func _close(name: String) -> Dictionary:
	players[name]["page"] = false
	players[name]["line"] = ""
	return {"view": view(name), "changed": true}


func _is_creature_target(target: String) -> bool:
	if target.is_empty():
		return false
	if CREATURE_TARGETS.has(target.to_lower()):
		return true
	return creatures != null and creatures.matches_target(target)


## Plain refusal when the player is in the middle of another wild action.
func _creature_busy_line(name: String) -> String:
	var p: Dictionary = players.get(name, {})
	if bool(p.get("page", false)):
		return "the chapter is open"
	if trade != null and not trade.offer_id_for(name).is_empty():
		return CREATURE_TRADING_LINE
	if _at_bank(name) or bool(p.get("banking", false)):
		return CREATURE_BANKING_LINE
	var last := WorldWork.last_of(p.get("work", {}))
	if last >= 0.0 and now_time - last < WorldWork.WORK_COOLDOWN_SECONDS:
		return CREATURE_WORKING_LINE
	return ""


func _release_creature_fight(fight) -> void:
	if creatures == null or fight == null:
		return
	var cid := String(fight.creature_id)
	if not cid.is_empty():
		creatures.release(cid)


## Loads the server-owned party state beside routine_state.json. A missing
## file is clean. A corrupt or invalid file returns false so start refuses.
func _load_party_state() -> bool:
	parties = {}
	party_invites = {}
	party_seq = 0
	party_invite_seq = 0
	if store == null or String(store.root).is_empty():
		return true
	var read: Dictionary = store.read_strict_state(PARTY_STATE_NAME)
	if not bool(read.get("present", false)):
		return true
	if not bool(read.get("ok", false)):
		return false
	var data: Dictionary = read.get("data", {})
	for key: Variant in data:
		if StoreFile.is_format_key(String(key)):
			continue
		if String(key) != "parties":
			return false
	if typeof(data.get("parties", null)) != TYPE_DICTIONARY:
		return false
	var raw_parties: Dictionary = data.get("parties", {})
	if raw_parties.size() > 100000:
		return false
	var clean: Dictionary = {}
	var claimed: Dictionary = {}
	for raw_pid: Variant in raw_parties:
		if typeof(raw_pid) != TYPE_STRING or String(raw_pid).is_empty():
			return false
		var pid := String(raw_pid)
		if typeof(raw_parties[raw_pid]) != TYPE_DICTIONARY:
			return false
		var entry: Dictionary = raw_parties[raw_pid]
		for key: Variant in entry:
			if not ["id", "leader", "members"].has(String(key)):
				return false
		if String(entry.get("id", "")) != pid:
			return false
		if typeof(entry.get("leader", null)) != TYPE_STRING:
			return false
		var leader := String(entry.get("leader", ""))
		if leader.is_empty() or typeof(entry.get("members", null)) != TYPE_ARRAY:
			return false
		var raw_members: Array = entry.get("members", [])
		if raw_members.is_empty() or raw_members.size() > PARTY_MAX:
			return false
		var members: Array = []
		for raw_member: Variant in raw_members:
			if typeof(raw_member) != TYPE_STRING or String(raw_member).is_empty():
				return false
			var member_name := String(raw_member)
			if members.has(member_name) or claimed.has(member_name):
				return false
			members.append(member_name)
			claimed[member_name] = true
		if not members.has(leader):
			return false
		clean[pid] = {"id": pid, "leader": leader, "members": members}
		if pid.begins_with("party-") and pid.trim_prefix("party-").is_valid_int():
			party_seq = maxi(party_seq, int(pid.trim_prefix("party-")))
	parties = clean
	return true


## Writes the party state through the store beside routine_state.json.
func _save_party_state() -> void:
	if store == null or String(store.root).is_empty():
		return
	store.write_json(
		String(store.root).path_join(PARTY_STATE_NAME), {"parties": parties.duplicate(true)}
	)


func _party_id_of(name: String) -> String:
	for raw_pid: Variant in parties:
		var pid := String(raw_pid)
		var entry: Dictionary = parties[pid]
		if (entry.get("members", []) as Array).has(name):
			return pid
	return ""


func _party_of(name: String) -> Dictionary:
	var pid := _party_id_of(name)
	if pid.is_empty() or not parties.has(pid):
		return {}
	return parties[pid]


func _expire_party_invites() -> void:
	for raw_id: Variant in party_invites.keys():
		var invite_id := String(raw_id)
		var invite: Dictionary = party_invites[invite_id]
		if now_time - float(invite.get("created", 0.0)) >= PARTY_INVITE_SECONDS:
			party_invites.erase(invite_id)


func _party_view(name: String) -> Dictionary:
	var group := _party_of(name)
	if group.is_empty():
		return {}
	var leader := String(group.get("leader", ""))
	var members: Array = []
	var in_fight: Array = []
	for raw_member: Variant in group.get("members", []):
		var member_name := String(raw_member)
		var member_role := ""
		if players.has(member_name):
			member_role = String(players[member_name].get("role", ""))
		var fighting := _in_party_fight(member_name)
		if fighting:
			in_fight.append(member_name)
		members.append({
			"name": member_name,
			"role": member_role,
			"leader": member_name == leader,
			"in_fight": fighting,
		})
	return {
		"id": String(group.get("id", "")),
		"leader": leader,
		"members": members,
		"in_fight": in_fight,
	}


func _in_party_fight(name: String) -> bool:
	var fid := String(players.get(name, {}).get("fight_id", ""))
	if fid.is_empty() or not fights.has(fid):
		return false
	var fight = fights[fid]
	return (
		fight != null
		and bool(fight.party_mode)
		and not bool(fight.finished)
		and bool(fight.party_has(name))
	)


## Drops one member from a shared party creature fight. The fight stays open
## for the remaining members, and drops when no member is left.
func _party_drop_member(name: String) -> void:
	var fid := String(players.get(name, {}).get("fight_id", ""))
	if fid.is_empty() or not fights.has(fid):
		return
	var fight = fights[fid]
	if fight == null or not bool(fight.party_mode):
		return
	var kept: bool = bool(fight.party_drop(name))
	players[name]["fight_id"] = ""
	players[name]["line"] = "you dropped out of the party fight"
	if not kept:
		fights.erase(fid)
		_release_creature_fight(fight)


## After any server movement, a party creature fight member who left the map
## or stepped out of the shared reach drops out without breaking the fight.
func _party_check_drops() -> void:
	for raw_name: Variant in players.keys():
		var member_name := String(raw_name)
		if not _in_party_fight(member_name):
			continue
		var fight = fights.get(String(players[member_name].get("fight_id", "")), null)
		if fight == null:
			continue
		var anchor: Dictionary = fight.party_anchor
		if anchor.is_empty():
			continue
		var here_map := _map_of_player(member_name)
		var p: Dictionary = players[member_name]
		var dx := absi(int(p.get("x", 0)) - int(anchor.get("x", 0)))
		var dy := absi(int(p.get("y", 0)) - int(anchor.get("y", 0)))
		if here_map != String(anchor.get("map", "")) or dx + dy > FIGHT_REACH:
			_party_drop_member(member_name)


## Invites a nearby player to the caller's party. A leaderless caller starts a
## new party only after all refusals pass, and an invite expires after 30 s.
func _party_invite(name: String, payload: Dictionary) -> Dictionary:
	for key: Variant in payload:
		if String(key) != "target":
			return _no_change(name, Fight.SERVER_OWNS)
	var target := String(payload.get("target", "")).strip_edges()
	if target.is_empty():
		return _no_change(name, "name a player to invite")
	if target == name:
		return _no_change(name, PARTY_SELF_LINE)
	var to := _player_by_id(target)
	if to.is_empty():
		return _no_change(name, "no such player")
	if to == name:
		return _no_change(name, PARTY_SELF_LINE)
	var pid := _party_id_of(name)
	var group: Dictionary = {}
	if not pid.is_empty():
		group = parties[pid]
	if not _party_id_of(to).is_empty():
		return _no_change(name, PARTY_TARGET_IN_PARTY_LINE)
	var member_count := (group.get("members", []) as Array).size() if not group.is_empty() else 1
	if member_count >= PARTY_MAX:
		return _no_change(name, PARTY_FULL_LINE)
	if not _in_fight_band(name, to):
		return _no_change(name, TOO_FAR_LINE)
	if group.is_empty():
		party_seq += 1
		pid = "party-" + str(party_seq)
		group = {"id": pid, "leader": name, "members": [name]}
		parties[pid] = group
	_expire_party_invites()
	for raw_id: Variant in party_invites.keys():
		var old_id := String(raw_id)
		var old_invite: Dictionary = party_invites[old_id]
		if String(old_invite.get("from", "")) == name and String(old_invite.get("to", "")) == to:
			party_invites.erase(old_id)
	party_invite_seq += 1
	var invite_id := "party-invite-" + str(party_invite_seq)
	party_invites[invite_id] = {
		"id": invite_id,
		"from": name,
		"to": to,
		"party": pid,
		"created": now_time,
		"expires": now_time + PARTY_INVITE_SECONDS,
	}
	players[name]["line"] = "party invite sent to " + to
	players[to]["line"] = name + " invites you to a party. Type party accept or party decline."
	_save_party_state()
	return {"view": view(name), "changed": true, "ignored": ""}


## Accepts the newest open party invite naming this player only.
func _party_accept(name: String, payload: Dictionary) -> Dictionary:
	if not payload.is_empty():
		return _no_change(name, Fight.SERVER_OWNS)
	if not _party_id_of(name).is_empty():
		return _no_change(name, PARTY_ALREADY_IN_LINE)
	var found := ""
	var found_created := -1.0
	var had_expired := false
	for raw_id: Variant in party_invites.keys():
		var invite_id := String(raw_id)
		var invite: Dictionary = party_invites[invite_id]
		if String(invite.get("to", "")) != name:
			continue
		if now_time - float(invite.get("created", 0.0)) >= PARTY_INVITE_SECONDS:
			party_invites.erase(invite_id)
			had_expired = true
			continue
		var created := float(invite.get("created", 0.0))
		if found.is_empty() or created >= found_created:
			found = invite_id
			found_created = created
	if found.is_empty():
		var missing := PARTY_EXPIRED_LINE if had_expired else PARTY_NO_INVITE_LINE
		if had_expired:
			players[name]["line"] = missing
		var expired_out: Dictionary = _no_change(name, missing)
		if had_expired:
			expired_out["changed"] = true
			_save_party_state()
		return expired_out
	var invite: Dictionary = party_invites[found]
	var from := String(invite.get("from", ""))
	var pid := String(invite.get("party", ""))
	party_invites.erase(found)
	if pid.is_empty() or not parties.has(pid):
		return _no_change(name, PARTY_NO_INVITE_LINE)
	var group: Dictionary = parties[pid]
	if not _party_id_of(name).is_empty():
		return _no_change(name, PARTY_ALREADY_IN_LINE)
	if (group.get("members", []) as Array).size() >= PARTY_MAX:
		return _no_change(name, PARTY_FULL_LINE)
	if not _in_fight_band(from, name):
		players[name]["line"] = TOO_FAR_LINE
		return {"view": view(name), "changed": true, "ignored": TOO_FAR_LINE}
	(group["members"] as Array).append(name)
	for raw_id: Variant in party_invites.keys():
		var other_id := String(raw_id)
		if String((party_invites[other_id] as Dictionary).get("to", "")) == name:
			party_invites.erase(other_id)
	players[name]["line"] = "you joined the party"
	if players.has(from):
		players[from]["line"] = name + " joined the party"
	_save_party_state()
	return {"view": view(name), "changed": true, "ignored": ""}


func _party_decline(name: String, payload: Dictionary) -> Dictionary:
	if not payload.is_empty():
		return _no_change(name, Fight.SERVER_OWNS)
	var found := ""
	var had_expired := false
	for raw_id: Variant in party_invites.keys():
		var invite_id := String(raw_id)
		var invite: Dictionary = party_invites[invite_id]
		if String(invite.get("to", "")) != name:
			continue
		if now_time - float(invite.get("created", 0.0)) >= PARTY_INVITE_SECONDS:
			party_invites.erase(invite_id)
			had_expired = true
			continue
		found = invite_id
		break
	if found.is_empty():
		var missing := PARTY_EXPIRED_LINE if had_expired else PARTY_NO_INVITE_LINE
		if had_expired:
			players[name]["line"] = missing
		var expired_out: Dictionary = _no_change(name, missing)
		if had_expired:
			expired_out["changed"] = true
			_save_party_state()
		return expired_out
	var invite: Dictionary = party_invites[found]
	var from := String(invite.get("from", ""))
	party_invites.erase(found)
	players[name]["line"] = "party invite declined"
	if players.has(from):
		players[from]["line"] = name + " declined the party invite"
	_save_party_state()
	return {"view": view(name), "changed": true, "ignored": ""}


func _party_leave(name: String, payload: Dictionary) -> Dictionary:
	if not payload.is_empty():
		return _no_change(name, Fight.SERVER_OWNS)
	var pid := _party_id_of(name)
	if pid.is_empty():
		return _no_change(name, PARTY_NO_PARTY_LINE)
	if _in_party_fight(name):
		_party_drop_member(name)
	var group: Dictionary = parties[pid]
	var members: Array = group.get("members", [])
	members.erase(name)
	for raw_id: Variant in party_invites.keys():
		var invite_id := String(raw_id)
		if String((party_invites[invite_id] as Dictionary).get("from", "")) == name:
			party_invites.erase(invite_id)
	if members.is_empty():
		parties.erase(pid)
	elif String(group.get("leader", "")) == name:
		group["leader"] = String(members[0])
	players[name]["line"] = "you left the party"
	_save_party_state()
	return {"view": view(name), "changed": true, "ignored": ""}


func _party_kick(name: String, payload: Dictionary) -> Dictionary:
	for key: Variant in payload:
		if String(key) != "target":
			return _no_change(name, Fight.SERVER_OWNS)
	var pid := _party_id_of(name)
	if pid.is_empty():
		return _no_change(name, PARTY_NO_PARTY_LINE)
	var group: Dictionary = parties[pid]
	if String(group.get("leader", "")) != name:
		return _no_change(name, PARTY_NOT_LEADER_LINE)
	var target := String(payload.get("target", "")).strip_edges()
	if target.is_empty():
		return _no_change(name, "name a player to kick")
	var members: Array = group.get("members", [])
	var to := target if members.has(target) else _player_by_id(target)
	if to == name:
		return _no_change(name, "you cannot kick yourself")
	if to.is_empty() or not members.has(to):
		return _no_change(name, PARTY_NOT_MEMBER_LINE)
	if _in_party_fight(to):
		_party_drop_member(to)
	members.erase(to)
	for raw_id: Variant in party_invites.keys():
		var invite_id := String(raw_id)
		var invite: Dictionary = party_invites[invite_id]
		if String(invite.get("from", "")) == to or String(invite.get("to", "")) == to:
			party_invites.erase(invite_id)
	if players.has(to):
		players[to]["line"] = "you were removed from the party"
	players[name]["line"] = to + " was removed from the party"
	_save_party_state()
	return {"view": view(name), "changed": true, "ignored": ""}


## Starts a fight with the living wild creature on the player's own tile or an
## adjacent tile. The server owns the creature, its seed and its intent stream.
func _start_creature_fight(name: String, payload: Dictionary) -> Dictionary:
	for key: Variant in payload:
		if not ["target"].has(String(key)):
			return _no_change(name, Fight.SERVER_OWNS)
	var target := String(payload.get("target", ""))
	if not target.is_empty() and not _is_creature_target(target):
		return _no_change(name, NO_CREATURE_LINE)
	var p: Dictionary = players[name]
	if _in_fight(name):
		if _fight_finished(name):
			return _no_change(name, FIGHT_OVER_LINE)
		return _no_change(name, ALREADY_FIGHTING_LINE)
	var map_id := _map_of_player(name)
	if not _is_wild_map(map_id):
		return _no_change(name, NO_CREATURE_LINE)
	var busy := _creature_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	var creature: Dictionary = {}
	if creatures != null:
		creature = creatures.at_or_adjacent(map_id, int(p["x"]), int(p["y"]))
	if creature.is_empty() or not bool(creature.get("alive", false)):
		return _no_change(name, NO_CREATURE_LINE)
	if bool(creature.get("engaged", false)):
		return _no_change(name, CREATURE_BUSY_LINE)
	var role := String(p["role"])
	var kind_id := String(creature.get("kind", ""))
	var character := Method.character(party, role)
	var had_discoveries := character.has(Discoveries.FIELD)
	var raw_discoveries: Variant = character.get(Discoveries.FIELD, {})
	var before_discoveries: Variant = (
		(raw_discoveries as Dictionary).duplicate(true)
		if typeof(raw_discoveries) == TYPE_DICTIONARY
		else {}
	)
	var had_progress := character.has("progress_skills")
	var raw_progress: Variant = character.get("progress_skills", {})
	var before_progress: Variant = (
		(raw_progress as Dictionary).duplicate(true)
		if typeof(raw_progress) == TYPE_DICTIONARY
		else {}
	)
	var met: Dictionary = Discoveries.record(
		character, kind_id, "seen", discoveries_config, progress_config
	)
	var pick := fixed_fight_seed if fixed_fight_seed >= 0 else randi_range(1, 999999999)
	var fight = Fight.new()
	fight.server_now = now_time
	var style_in: Dictionary = p.get("last_fight", {}).get("style", {}).get("left", {})
	var party_members: Array = []
	var party_id := _party_id_of(name)
	if not party_id.is_empty():
		for raw_member: Variant in (parties[party_id].get("members", []) as Array):
			var member_name := String(raw_member)
			if member_name == name or not players.has(member_name):
				continue
			var member_player: Dictionary = players[member_name]
			if not bool(member_player.get("online", false)) or _in_fight(member_name):
				continue
			if not _in_fight_band(name, member_name):
				continue
			var member_style: Variant = (
				member_player.get("last_fight", {}).get("style", {}).get("left", {})
			)
			party_members.append({
				"owner": member_name,
				"role": String(member_player.get("role", "")),
				"style": member_style if typeof(member_style) == TYPE_DICTIONARY else {},
			})
	party_members.push_front({"owner": name, "role": role, "style": style_in})
	if not fight.start_creature(
		pick, name, role, party, roles, skills, style_in, kind_id, party_members
	):
		if had_discoveries:
			character[Discoveries.FIELD] = before_discoveries
		else:
			character.erase(Discoveries.FIELD)
		if had_progress:
			character["progress_skills"] = before_progress
		else:
			character.erase("progress_skills")
		return _no_change(name, "the fight cannot start")
	if bool(met.get("changed", false)):
		_write_grant(name, ["discovery " + kind_id + " seen"], "creature discovery")
	fight.creature_id = String(creature.get("id", ""))
	fight.party_anchor = {"map": map_id, "x": int(p["x"]), "y": int(p["y"])}
	creatures.engage(fight.creature_id, name)
	fight_seq += 1
	var fight_id := "fight-" + str(fight_seq)
	fights[fight_id] = fight
	p["fight_id"] = fight_id
	p["path"] = []
	p["line"] = ""
	for raw_entry: Variant in party_members:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var member_name := String((raw_entry as Dictionary).get("owner", ""))
		if member_name.is_empty() or member_name == name or not players.has(member_name):
			continue
		if not bool(fight.party_has(member_name)):
			continue
		players[member_name]["fight_id"] = fight_id
		players[member_name]["path"] = []
		players[member_name]["line"] = ""
		_end_rest(member_name)
	return {"view": view(name), "changed": true}


## F near the training partner starts a fight against the figure in
## trainer.json. A target player instead receives a challenge, which that
## player accepts or declines. The server picks the seed and keeps every number.
# gdlint: disable=max-returns
func _start_fight(name: String, payload: Dictionary) -> Dictionary:
	for key: Variant in payload:
		if not ["target", "mode"].has(String(key)):
			return _no_change(name, Fight.SERVER_OWNS)
	var target := String(payload.get("target", ""))
	var wanted_mode := String(payload.get("mode", ""))
	if wanted_mode == "pvp" or target == "pvp":
		if target.is_empty() or target == "pvp":
			return _no_change(name, "name a player to challenge")
		return _challenge(name, {"target": target})
	if _is_creature_target(target) and not target.is_empty():
		return _start_creature_fight(name, payload)
	if not _is_trainer_target(target):
		if target == name:
			return _no_change(name, "you cannot challenge yourself")
		return _challenge(name, {"target": target})
	var p: Dictionary = players[name]
	if _in_fight(name):
		if _fight_finished(name):
			return _no_change(name, FIGHT_OVER_LINE)
		return _no_change(name, ALREADY_FIGHTING_LINE)
	if bool(p.get("page", false)):
		return _no_change(name, "the chapter is open")
	if _map_of_player(name) != TOWN_MAP:
		return _no_change(name, TRAINER_EMPTY_LINE)
	var here := Vector2i(int(p["x"]), int(p["y"]))
	var trainer_at := _trainer_tile()
	if (
		trainer_at.x < 0
		or absi(here.x - trainer_at.x) + absi(here.y - trainer_at.y) > TRAINER_RANGE
	):
		return _no_change(name, TRAINER_EMPTY_LINE)
	var pick := fixed_fight_seed if fixed_fight_seed >= 0 else randi_range(1, 999999999)
	var fight = Fight.new()
	fight.server_now = now_time
	var style_in: Dictionary = p.get("last_fight", {}).get("style", {}).get("left", {})
	if not fight.start_training(pick, name, String(p["role"]), party, roles, skills, style_in):
		return _no_change(name, "the fight cannot start")
	fight_seq += 1
	var fight_id := "fight-" + str(fight_seq)
	fights[fight_id] = fight
	p["fight_id"] = fight_id
	p["path"] = []
	p["line"] = ""
	return {"view": view(name), "changed": true}


## Challenges another player by player name or character id. The challenge
## waits for an answer and expires after CHALLENGE_SECONDS.
func _challenge(name: String, payload: Dictionary) -> Dictionary:
	for key: Variant in payload:
		if not ["target"].has(String(key)):
			return _no_change(name, Fight.SERVER_OWNS)
	expire_challenges()
	var target := String(payload.get("target", ""))
	if target.is_empty():
		return _no_change(name, "name a player to challenge")
	if target == name:
		return _no_change(name, "you cannot challenge yourself")
	var to := _player_by_id(target)
	if to.is_empty():
		return _no_change(name, "no such player")
	if to == name:
		return _no_change(name, "you cannot challenge yourself")
	if _in_fight(name):
		return _no_change(name, FIGHT_OVER_LINE if _fight_finished(name) else ALREADY_FIGHTING_LINE)
	if _in_fight(to):
		return _no_change(name, OTHER_FIGHTING_LINE)
	for cid: String in challenges:
		var open: Dictionary = challenges[cid]
		if String(open.get("from", "")) == name or String(open.get("to", "")) == name:
			return _no_change(name, CHALLENGE_OPEN_LINE)
		if String(open.get("from", "")) == to or String(open.get("to", "")) == to:
			return _no_change(name, OTHER_FIGHTING_LINE)
	if not _in_fight_band(name, to):
		return _no_change(name, TOO_FAR_LINE)
	challenge_seq += 1
	var cid := "challenge-" + str(challenge_seq)
	challenges[cid] = {
		"id": cid,
		"from": name,
		"to": to,
		"created": now_time,
		"expires": now_time + CHALLENGE_SECONDS,
	}
	players[name]["line"] = ""
	players[to]["line"] = ""
	_end_rest(name)
	_end_rest(to)
	return {"view": view(name), "changed": true, "ignored": "", "challenge": cid}


## Finds an online player by player name or by character id.
func _player_by_id(id: String) -> String:
	if players.has(id) and bool(players[id].get("online", false)):
		return id
	for other: String in players:
		if not bool(players[other].get("online", false)):
			continue
		if String(players[other].get("character", "")) == id:
			return other
	return ""


## Same place and within fighting reach: four tiles, the same as talk and
## trade.
func _in_fight_band(a: String, b: String) -> bool:
	if not players.has(a) or not players.has(b):
		return false
	if _map_of_player(a) != _map_of_player(b):
		return false
	var pa: Dictionary = players[a]
	var pb: Dictionary = players[b]
	var dx := absi(int(pa.get("x", 0)) - int(pb.get("x", 0)))
	var dy := absi(int(pa.get("y", 0)) - int(pb.get("y", 0)))
	return dx + dy <= FIGHT_REACH


## The challenge that names one player, as the client list needs it.
func _challenge_for(name: String) -> Dictionary:
	for cid: String in challenges:
		var ch: Dictionary = challenges[cid]
		if String(ch.get("from", "")) == name or String(ch.get("to", "")) == name:
			if _map_of_player(String(ch.get("from", ""))) != _map_of_player(String(ch.get("to", ""))):
				return {}
			var remaining := CHALLENGE_SECONDS - (now_time - float(ch.get("created", 0.0)))
			if remaining <= 0.0:
				return {}
			return {
				"id": cid,
				"from": String(ch.get("from", "")),
				"to": String(ch.get("to", "")),
				"remaining": remaining,
			}
	return {}


## Ends every challenge older than CHALLENGE_SECONDS. Returns true when one
## ended, so the caller can broadcast the new lines.
func expire_challenges() -> bool:
	var changed := false
	for cid: Variant in challenges.keys():
		var ch: Dictionary = challenges[cid]
		if now_time - float(ch.get("created", 0.0)) < CHALLENGE_SECONDS:
			continue
		challenges.erase(cid)
		for who: String in [String(ch.get("from", "")), String(ch.get("to", ""))]:
			if players.has(who):
				players[who]["line"] = "challenge expired"
		changed = true
	return changed


## Accepts or declines the challenge that names this player.
# gdlint: disable=max-returns
func _challenge_answer(name: String, payload: Dictionary, forced := "") -> Dictionary:
	for key: Variant in payload:
		if not ["accept", "decline", "id"].has(String(key)):
			return _no_change(name, Fight.SERVER_OWNS)
	var wanted := String(payload.get("id", ""))
	var found := ""
	for cid: String in challenges:
		var ch: Dictionary = challenges[cid]
		if String(ch.get("to", "")) != name:
			continue
		if not wanted.is_empty() and cid != wanted:
			continue
		found = cid
		break
	if found.is_empty():
		return _no_change(name, "no challenge")
	var ch: Dictionary = challenges[found]
	var from := String(ch.get("from", ""))
	if now_time - float(ch.get("created", 0.0)) >= CHALLENGE_SECONDS:
		challenges.erase(found)
		for who: String in [from, name]:
			if players.has(who):
				players[who]["line"] = "challenge expired"
		return {"view": view(name), "changed": true, "ignored": "challenge expired"}
	var accept := false
	if forced == "accept":
		accept = true
	elif forced == "decline":
		accept = false
	elif payload.has("accept"):
		accept = bool(payload.get("accept", false))
	elif payload.has("decline"):
		accept = not bool(payload.get("decline", false))
	else:
		return _no_change(name, "say accept or decline")
	if not accept:
		challenges.erase(found)
		for who: String in [from, name]:
			if players.has(who):
				players[who]["line"] = "challenge declined"
		return {"view": view(name), "changed": true, "ignored": "challenge declined"}
	if not _in_fight_band(from, name):
		challenges.erase(found)
		for who: String in [from, name]:
			if players.has(who):
				players[who]["line"] = TOO_FAR_LINE
		return {"view": view(name), "changed": true, "ignored": TOO_FAR_LINE}
	challenges.erase(found)
	var problem := _start_pvp_fight(from, name)
	if not problem.is_empty():
		return _no_change(name, problem)
	return {"view": view(name), "changed": true, "ignored": ""}


## Builds one fighter's party from that character's own saved file: skills by
## use, stats and items all come from the character, never from the challenger.
func _pvp_party(name: String) -> Dictionary:
	var role := String(players[name].get("role", ""))
	var source: Dictionary = party
	if store != null:
		var character_id := String(players[name].get("character", ""))
		if not character_id.is_empty():
			var doc: Dictionary = store.load_character(character_id)
			if not doc.is_empty() and typeof(doc.get("party", {})) == TYPE_DICTIONARY:
				var saved: Dictionary = doc.get("party", {})
				if not saved.is_empty():
					source = saved
	var out := Rules.new_party([role], roles, {})
	out["roles"] = [role]
	if source.get("stats", {}).has(role):
		out["stats"][role] = (source["stats"][role] as Dictionary).duplicate(true)
	if source.get("characters", {}).has(role):
		out["characters"][role] = (source["characters"][role] as Dictionary).duplicate(true)
	if source.get("health", {}).has(role):
		out["health"][role] = int(source["health"][role])
	out["items"] = (source.get("items", []) as Array).duplicate()
	return out


## Starts one pvp fight on the server. Both sides are players; both own their
## picks and their own moves. Returns "" or the reason it could not start.
func _start_pvp_fight(a: String, b: String) -> String:
	if not players.has(a) or not players.has(b):
		return "no such player"
	if _in_fight(a) or _in_fight(b):
		return ALREADY_FIGHTING_LINE
	if not _in_fight_band(a, b):
		return TOO_FAR_LINE
	var role_a := String(players[a].get("role", ""))
	var role_b := String(players[b].get("role", ""))
	var party_a := _pvp_party(a)
	var party_b := _pvp_party(b)
	var pick := fixed_fight_seed if fixed_fight_seed >= 0 else randi_range(1, 999999999)
	var fight = Fight.new()
	fight.server_now = now_time
	if not fight.start_pvp(pick, a, role_a, party_a, b, role_b, party_b, roles, skills):
		return "the fight cannot start"
	fight_seq += 1
	var fight_id := "fight-" + str(fight_seq)
	fights[fight_id] = fight
	for who: String in [a, b]:
		players[who]["fight_id"] = fight_id
		players[who]["path"] = []
		players[who]["page"] = false
		players[who]["line"] = ""
	return ""


## True when a pick or press names the other fighter instead of the sender.
func _claims_other_side(fight, name: String, payload: Dictionary) -> bool:
	var mine: String = fight.fighter_of(name)
	if mine.is_empty():
		return false
	for key: String in ["side", "fid", "fighter", "owner", "target", "for"]:
		if not payload.has(key):
			continue
		var value := String(payload.get(key, ""))
		if value.is_empty() or value == mine or value == name:
			continue
		var other: String = fight.opponent_of(mine)
		var other_owner := String(fight.fighters.get(other, {}).get("owner", ""))
		if value == other or (value == other_owner and other_owner != name):
			return true
	return false


## Refuses any fight message that carries a client percent, phase or stamina
## number anywhere in its payload. The server never reads or trusts such a number.
func _client_number_refusal(value: Variant) -> String:
	if typeof(value) == TYPE_DICTIONARY:
		var data: Dictionary = value
		for raw_key: Variant in data:
			var key := String(raw_key).to_lower()
			if key == "phase" or key.contains("percent") or key.contains("stamina"):
				return Fight.SERVER_OWNS
			var nested := _client_number_refusal(data[raw_key])
			if not nested.is_empty():
				return nested
	elif typeof(value) == TYPE_ARRAY:
		for item: Variant in value:
			var nested_item := _client_number_refusal(item)
			if not nested_item.is_empty():
				return nested_item
	return ""


## One fight action, kept for the old action ids. The client sends only the
## action id and, when it needs one, the target. Any other key is refused.
func _fight_action(name: String, payload: Dictionary) -> Dictionary:
	if not _in_fight(name):
		return _no_change(name, FIGHT_OVER_LINE)
	for key: Variant in payload:
		if not ["id", "target"].has(String(key)):
			return _no_change(name, Fight.SERVER_OWNS)
	var action_id := String(payload.get("id", ""))
	if action_id.is_empty():
		return _no_change(name, "no action")
	var target := String(payload.get("target", ""))
	var p: Dictionary = players[name]
	var fight = fights.get(String(p["fight_id"]), null)
	if fight == null:
		return _no_change(name, FIGHT_OVER_LINE)
	if bool(fight.get("finished")):
		return _no_change(name, FIGHT_OVER_LINE)
	if not target.is_empty() and not fight.fighters.has(target):
		var known := false
		for fid: String in fight.fighters:
			if (
				String(fight.fighters[fid].get("owner", "")) == target
				or String(fight.fighters[fid].get("name", "")) == target
			):
				known = true
		if not known:
			return _no_change(name, "no such target")
	var answer: Dictionary
	if String(fight.mode) == "creature":
		if not action_id.begins_with("table:"):
			return _no_change(name, "pick a table move")
		answer = fight.creature_play(fight.fighter_of(name), action_id, name)
	else:
		answer = fight.act(fight.fighter_of(name), action_id, target)
	if not bool(answer.get("ok", false)):
		return _no_change(name, String(answer.get("line", "the action cannot work")))
	return _fight_result(name, fight, answer.get("lines", []).duplicate())


## A pick of one offered move. The client sends only the move id. Naming the
## other side is refused: a player moves only his own fighter.
func _fight_pick(name: String, payload: Dictionary) -> Dictionary:
	if not _in_fight(name):
		return _no_change(name, FIGHT_OVER_LINE)
	for key: Variant in payload:
		if not ["id", "side", "fid", "fighter", "owner", "target", "for"].has(String(key)):
			return _no_change(name, Fight.SERVER_OWNS)
	var fight = fights.get(String(players[name]["fight_id"]), null)
	if fight == null:
		return _no_change(name, FIGHT_OVER_LINE)
	if bool(fight.get("finished")):
		return _no_change(name, FIGHT_OVER_LINE)
	if _claims_other_side(fight, name, payload):
		return _no_change(name, "you move only your own fighter")
	var move_id := String(payload.get("id", ""))
	if move_id.is_empty():
		return _no_change(name, "no pick")
	var answer: Dictionary
	if String(fight.mode) == "creature":
		answer = fight.creature_play(fight.fighter_of(name), move_id, name)
	else:
		answer = fight.pick_move(fight.fighter_of(name), move_id)
	if not bool(answer.get("ok", false)):
		return _no_change(name, String(answer.get("line", "that move cannot be picked")))
	return _fight_result(name, fight, answer.get("lines", []).duplicate())


## A move built from its parts. The client sends only an action id, and the
## parts for a chosen move. No number, percent or result is accepted.
func _fight_move(name: String, payload: Dictionary) -> Dictionary:
	if not _in_fight(name):
		return _no_change(name, FIGHT_OVER_LINE)
	for key: Variant in payload:
		if not ["id", "parts", "side", "fid", "fighter", "owner", "target", "for"].has(String(key)):
			return _no_change(name, Fight.SERVER_OWNS)
	var fight = fights.get(String(players[name]["fight_id"]), null)
	if fight == null:
		return _no_change(name, FIGHT_OVER_LINE)
	if bool(fight.get("finished")):
		return _no_change(name, FIGHT_OVER_LINE)
	if _claims_other_side(fight, name, payload):
		return _no_change(name, "you move only your own fighter")
	var action_id := String(payload.get("id", ""))
	if action_id.is_empty():
		return _no_change(name, "no move")
	if String(fight.mode) == "creature":
		var creature_answer: Dictionary = fight.creature_play(fight.fighter_of(name), action_id, name)
		if not bool(creature_answer.get("ok", false)):
			return _no_change(name, String(creature_answer.get("line", "the move cannot start")))
		return _fight_result(name, fight, creature_answer.get("lines", []).duplicate())
	if action_id.begins_with("move:") and payload.has("parts"):
		var parts: Variant = payload.get("parts")
		if typeof(parts) != TYPE_DICTIONARY or not fight.valid_parts(parts):
			return _no_change(name, "unknown move")
		var built: Dictionary = fight.build_move(parts)
		if String(built.get("id", "")) != action_id.trim_prefix("move:"):
			return _no_change(name, "that move is not yours")
	var answer: Dictionary = fight.begin_move(fight.fighter_of(name), action_id)
	if not bool(answer.get("ok", false)):
		return _no_change(name, String(answer.get("line", "the move cannot start")))
	return _fight_result(name, fight, answer.get("lines", []).duplicate())


## One ring choice: press, hold or give ground. The server keeps the rule.
func _fight_ring(name: String, payload: Dictionary) -> Dictionary:
	if not _in_fight(name):
		return _no_change(name, FIGHT_OVER_LINE)
	for key: Variant in payload:
		if not ["choice", "ring", "side", "fid", "fighter", "owner", "target", "for"].has(
			String(key)
		):
			return _no_change(name, Fight.SERVER_OWNS)
	var fight = fights.get(String(players[name]["fight_id"]), null)
	if fight == null:
		return _no_change(name, FIGHT_OVER_LINE)
	if bool(fight.get("finished")):
		return _no_change(name, FIGHT_OVER_LINE)
	if _claims_other_side(fight, name, payload):
		return _no_change(name, "you move only your own fighter")
	var choice := String(payload.get("choice", payload.get("ring", "")))
	if choice.is_empty():
		return _no_change(name, "no ring choice")
	var answer: Dictionary = fight.choose_ring(fight.fighter_of(name), choice)
	if not bool(answer.get("ok", false)):
		return _no_change(name, String(answer.get("line", "that ring choice cannot work")))
	return _fight_result(name, fight, answer.get("lines", []).duplicate())


## A timed press. It lands only inside the parry window the tell shows.
func _fight_press(name: String, payload: Dictionary) -> Dictionary:
	if not _in_fight(name):
		return _no_change(name, FIGHT_OVER_LINE)
	for key: Variant in payload:
		if not ["side", "fid", "fighter", "owner", "target", "for"].has(String(key)):
			return _no_change(name, Fight.SERVER_OWNS)
	var fight = fights.get(String(players[name]["fight_id"]), null)
	if fight == null:
		return _no_change(name, FIGHT_OVER_LINE)
	if bool(fight.get("finished")):
		return _no_change(name, FIGHT_OVER_LINE)
	if _claims_other_side(fight, name, payload):
		return _no_change(name, "you move only your own fighter")
	var answer: Dictionary = fight.timed_press(fight.fighter_of(name))
	if not bool(answer.get("ok", false)):
		return _no_change(name, String(answer.get("line", "the press does not land")))
	return _fight_result(name, fight, answer.get("lines", []).duplicate())


## The client cannot drive the fight clock. The server advances every fight on
## its fixed tick in advance_fights below.
func _fight_tick(name: String, payload: Dictionary) -> Dictionary:
	if not _in_fight(name):
		return _no_change(name, FIGHT_OVER_LINE)
	if not payload.is_empty():
		return _no_change(name, Fight.SERVER_OWNS)
	var fight = fights.get(String(players[name]["fight_id"]), null)
	if fight == null:
		return _no_change(name, FIGHT_OVER_LINE)
	if bool(fight.get("finished")):
		return _no_change(name, FIGHT_OVER_LINE)
	return _no_change(name, SERVER_CLOCK_LINE)


## Moves every live fight on the one fixed server tick. Returns true when the
## server changed a fight and views should go out. Each tick advances the clock
## for both sides by the same one-step.
func advance_fights(delta: float) -> bool:
	if not is_finite(delta) or delta <= 0.0:
		return false
	if fights.is_empty():
		fight_tick_accum = 0.0
		return false
	fight_tick_accum += delta * float(FIGHT_TICK_RATE_HZ)
	var changed := false
	while fight_tick_accum >= 1.0:
		fight_tick_accum -= 1.0
		if _advance_all_fights_one_tick():
			changed = true
	return changed


## True once after a fixed tick recorded a finished fight, so the server can
## save the result one time without writing on every clock tick.
func take_fight_tick_recorded() -> bool:
	var recorded_now := _fight_tick_recorded
	_fight_tick_recorded = false
	return recorded_now


func _advance_all_fights_one_tick() -> bool:
	var changed := false
	for raw_fid: Variant in fights.keys():
		var fight = fights.get(String(raw_fid), null)
		if fight == null:
			continue
		fight.server_now = now_time
		if bool(fight.get("finished")):
			if not bool(fight.get("recorded")):
				_record_fight(fight)
				_fight_tick_recorded = true
				changed = true
			continue
		if String(fight.mode) == "creature":
			continue
		var lines: Array = fight.advance(1)
		fight.last_lines = lines.duplicate()
		if bool(fight.finished):
			_record_fight(fight)
			_fight_tick_recorded = true
		changed = true
	return changed


func _fight_result(name: String, fight, lines: Array) -> Dictionary:
	var fid := String(players[name]["fight_id"])
	fight.last_lines = lines.duplicate()
	if fight.finished:
		_record_fight(fight)
	var out: Dictionary = view(name)
	var shared := false
	for other: String in players:
		if String(players[other].get("fight_id", "")) == fid:
			shared = true
			break
	if shared:
		out["fight_shared"] = true
	out["fight_lines"] = lines.duplicate()
	return {"view": out, "changed": true, "ignored": ""}


## After a finished fight the result is saved with each character. In a pvp
## fight only the winner keeps the fight log; the loser gets the last result
## and his health never falls below 0.
func _record_fight(fight) -> void:
	if bool(fight.get("recorded")):
		return
	fight.recorded = true
	_commit_fight_skills(fight)
	var pvp := String(fight.mode) == "pvp"
	var party_creature := (
		String(fight.mode) == "creature" and bool(fight.party_mode)
	)
	var winner_owner := ""
	if pvp:
		var winner_id := String(fight.result.get("winner", ""))
		if not winner_id.is_empty() and fight.fighters.has(winner_id):
			winner_owner = String(fight.fighters[winner_id].get("owner", ""))
	var owners: Array = []
	if party_creature:
		for raw_owner: Variant in fight.party_owners():
			owners.append(String(raw_owner))
	else:
		for fid: String in fight.fighters:
			var owner := String(fight.fighters[fid].get("owner", ""))
			if not owner.is_empty() and not owners.has(owner):
				owners.append(owner)
	var killer := String(fight.result.get("killer", ""))
	for raw_owner: Variant in owners:
		var owner := String(raw_owner)
		if owner.is_empty() or not players.has(owner):
			continue
		var fid_owner := String(fight.fighter_of(owner))
		var result_copy: Dictionary = fight.result.duplicate(true)
		var health: Dictionary = result_copy.get("health", {})
		for side: String in ["left", "right"]:
			health[side] = maxi(0, int(health.get(side, 0)))
		result_copy["health"] = health
		if String(fight.mode) == "creature":
			if party_creature:
				var winner_side := String(fight.result.get("winner", ""))
				if winner_side == "left" and owner == killer:
					_apply_creature_outcome(fight, owner, result_copy)
					_grant_reasons[owner] = "fight win"
				elif winner_side == "left":
					_apply_party_share_outcome(fight, owner, result_copy)
					_grant_reasons[owner] = "fight share"
				else:
					_apply_creature_outcome(fight, owner, result_copy)
					_grant_reasons[owner] = "fight loss"
			else:
				_apply_creature_outcome(fight, owner, result_copy)
				_grant_reasons[owner] = (
					"fight win" if String(fight.result.get("winner", "")) == "left" else "fight loss"
				)
		elif pvp:
			_grant_reasons[owner] = "fight win" if owner == winner_owner else "fight loss"
		else:
			_grant_reasons[owner] = "training fight"
		players[owner]["last_fight"] = result_copy
		if pvp:
			# The fight health becomes the character's saved health, side by side.
			var role := String(players[owner].get("role", ""))
			if not role.is_empty():
				var limit := maxi(
					Rules.HEALTH_MAX,
					int(fight.fighters[fid_owner].get("health_max", Rules.HEALTH_MAX))
				)
				var saved_health: Dictionary = party.get("health", {})
				saved_health[role] = clampi(int(health.get(fid_owner, 0)), 0, limit)
				party["health"] = saved_health
			if not winner_owner.is_empty() and owner == winner_owner:
				var joined: Array = (players[owner].get("fight_log", []) as Array).duplicate()
				joined.append_array(fight.log.duplicate())
				players[owner]["fight_log"] = joined
		else:
			players[owner]["fight_log"] = fight.log.duplicate()


## A present party member who did not land the killing blow gets the same
## plain share result and keeps the health used in the fight, with no second
## item drop and no second creature defeat.
func _apply_party_share_outcome(fight, owner: String, result_copy: Dictionary) -> void:
	if not players.has(owner):
		return
	var fighter: Dictionary = fight.party_fighter_of(owner)
	var role := String(players[owner].get("role", ""))
	var limit := maxi(
		Rules.HEALTH_MAX, int(fighter.get("health_max", Rules.HEALTH_MAX))
	)
	if not role.is_empty():
		var hp: Variant = (result_copy.get("party_health", {}) as Dictionary).get(
			owner, fighter.get("health", 1)
		)
		var saved: Dictionary = party.get("health", {})
		saved[role] = clampi(int(hp), 1, limit)
		party["health"] = saved
	var share := String((result_copy.get("share_for", {}) as Dictionary).get(owner, ""))
	result_copy["share_line"] = share
	if not share.is_empty():
		players[owner]["line"] = share


## Records one finished creature fight: a win leaves the drop on the creature's
## tile and marks it defeated for the respawn delay; a loss never deletes items
## or skills, restores full health and puts the player on the last safe tile.
func _apply_creature_outcome(fight, owner: String, result_copy: Dictionary) -> void:
	if not players.has(owner):
		return
	var p: Dictionary = players[owner]
	var fid := String(fight.fighter_of(owner))
	if fid.is_empty():
		fid = "left"
	var fighter: Dictionary = fight.fighters.get(fid, {})
	if bool(fight.party_mode):
		fighter = fight.party_fighter_of(owner)
	var role := String(p.get("role", ""))
	var limit := maxi(
		Rules.HEALTH_MAX, int(fighter.get("health_max", Rules.HEALTH_MAX))
	)
	var winner_side := String(fight.result.get("winner", ""))
	var line := CREATURE_LOSS_LINE
	if winner_side == "left":
		line = CREATURE_WIN_LINE
		if creatures != null:
			var cid := String(fight.creature_id)
			var creature: Dictionary = creatures.mark_defeated(cid)
			if cid.begins_with("event:"):
				var occurrence := String(creature.get("occurrence", ""))
				if not occurrence.is_empty():
					_event_creatures_dead[occurrence + "|" + cid] = true
			var kind_id := String(fight.creature_kind_id)
			if kind_id.is_empty():
				kind_id = String(creature.get("kind", ""))
			_note_creature_discovery(owner, kind_id, "beaten")
			if not creature.is_empty() and ground != null:
				var kind: Dictionary = creature.get("kind_def", {})
				var item := String(kind.get("drop", ""))
				var count := maxi(1, int(kind.get("drop_count", 1)))
				var drop_map := String(creature.get("map", WILD_MAP))
				if not item.is_empty():
					var tile := Vector2i(int(creature.get("x", 0)), int(creature.get("y", 0)))
					if ground.can_add(tile, item, drop_map):
						var added: bool = ground.add_items(tile, item, count, drop_map)
						if added:
							_write_grant(
								owner,
								[
									(
										"creature drop %s x%d on tile %d,%d"
										% [item, count, tile.x, tile.y]
									)
								],
								"creature drop"
							)
		if not role.is_empty():
			var saved: Dictionary = party.get("health", {})
			var left_health := int((result_copy.get("health", {}) as Dictionary).get(fid, 1))
			if bool(fight.party_mode):
				left_health = int(
					(result_copy.get("party_health", {}) as Dictionary).get(owner, left_health)
				)
			saved[role] = clampi(left_health, 1, limit)
			party["health"] = saved
	else:
		var safe := _safe_place(owner)
		p["map"] = String(safe.get("map", TOWN_MAP))
		p["x"] = int(safe.get("x", 0))
		p["y"] = int(safe.get("y", 0))
		p["path"] = []
		if not role.is_empty():
			var saved: Dictionary = party.get("health", {})
			saved[role] = limit
			party["health"] = saved
		if creatures != null:
			var cid := String(fight.creature_id)
			if not cid.is_empty():
				creatures.release(cid)
	p["line"] = line
	result_copy["line"] = line
	fight.result["line"] = line


## Writes fight-skill gains into the player's saved character once the fight is
## recorded. A fight left early never reaches here, so it keeps only the
## skills the character had before the fight started.
func _commit_fight_skills(fight) -> void:
	var config := Progress.load_config()
	var fighters_list: Array = []
	for fid: String in fight.fighters:
		fighters_list.append(fight.fighters[fid])
	if bool(fight.party_mode):
		for raw_owner: Variant in fight.party_owners():
			var member_fighter: Dictionary = fight.party_fighter_of(String(raw_owner))
			if not member_fighter.is_empty():
				fighters_list.append(member_fighter)
	var seen: Dictionary = {}
	for raw_fighter: Variant in fighters_list:
		if typeof(raw_fighter) != TYPE_DICTIONARY:
			continue
		var fighter: Dictionary = raw_fighter
		if bool(fighter.get("npc", false)):
			continue
		if (
			int(fighter.get("progress_earned", 0)) <= 0
			and int(fighter.get("tier_earned", 0)) <= 0
		):
			continue
		var owner := String(fighter.get("owner", ""))
		if owner.is_empty() or not players.has(owner) or seen.has(owner):
			continue
		seen[owner] = true
		var role := String(players[owner].get("role", ""))
		if role.is_empty():
			continue
		var character: Dictionary = Method.character(party, role)
		Progress.commit(character, fighter.get("progress_skills", {}), config)
		Tiers.commit(character, fighter.get("skill_tiers", {}), Tiers.load_config())
		Caps.commit(character, fighter.get("skill_cap", {}))


func _fight_close(name: String) -> Dictionary:
	if not _in_fight(name):
		return _no_change(name, FIGHT_OVER_LINE)
	var fid := String(players[name]["fight_id"])
	var fight = fights.get(fid, null)
	if fight != null and bool(fight.party_mode) and not bool(fight.finished):
		_party_drop_member(name)
		return {"view": view(name), "changed": true}
	if fight != null and bool(fight.get("finished")):
		_record_fight(fight)
	_end_fight_state(name, _fight_left_line(name, "left"))
	return {"view": view(name), "changed": true}


func _in_fight(name: String) -> bool:
	return not String(players.get(name, {}).get("fight_id", "")).is_empty()


func _fight_view(name: String) -> Dictionary:
	var fid := String(players.get(name, {}).get("fight_id", ""))
	if fid.is_empty() or not fights.has(fid):
		return {}
	var fight = fights[fid]
	var state: Dictionary = fight.state_for(name)
	if bool(fight.get("finished")):
		state["result_line"] = _fight_result_line(fight)
	return state


## One plain result line from the server result. It names the player
## characters, never the fighter side, and goes to both players.
func _fight_result_line(fight) -> String:
	if fight == null or not bool(fight.finished):
		return ""
	var result: Dictionary = fight.result
	if result.is_empty():
		return ""
	if String(fight.mode) == "creature":
		var creature_line := String(result.get("line", ""))
		if not creature_line.is_empty():
			return creature_line
		return CREATURE_WIN_LINE if String(result.get("winner", "")) == "left" else CREATURE_LOSS_LINE
	var winner_side := String(result.get("winner", ""))
	if winner_side.is_empty():
		return FIGHT_ENDED_NOTICE + ": draw"
	var loser_side := String(result.get("loser", ""))
	if loser_side.is_empty():
		loser_side = "right" if winner_side == "left" else "left"
	var winner_name := _fighter_owner_name(fight, winner_side)
	var loser_name := _fighter_owner_name(fight, loser_side)
	if winner_name.is_empty():
		return FIGHT_ENDED_NOTICE
	if loser_name.is_empty():
		return FIGHT_ENDED_NOTICE + ": " + winner_name + " wins"
	return FIGHT_ENDED_NOTICE + ": " + winner_name + " wins against " + loser_name


## The player character name behind one fighter side, or empty when none.
func _fighter_owner_name(fight, side: String) -> String:
	var fighter: Variant = fight.fighters.get(side, {})
	if typeof(fighter) != TYPE_DICTIONARY:
		return ""
	var data: Dictionary = fighter
	var owner := String(data.get("owner", ""))
	if not owner.is_empty():
		return owner
	return String(data.get("name", ""))


## Online players within TALK_DISTANCE tiles, in join order, by character name
## only. The caller is included when online. Account names and emails never sit
## in this list, and no position is sent.
func _nearby_names(name: String) -> Array:
	var out: Array = []
	if not players.has(name):
		return out
	var p: Dictionary = players[name]
	var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var map_id := _map_of_player(name)
	for other: String in order:
		var q: Dictionary = players[other]
		if not bool(q.get("online", false)):
			continue
		if _map_of_player(other) != map_id:
			continue
		var there := Vector2i(int(q.get("x", 0)), int(q.get("y", 0)))
		if absi(here.x - there.x) + absi(here.y - there.y) <= WorldTalk.TALK_DISTANCE:
			out.append(other)
	return out


## One nearby line. The sender name comes from the session, never the payload.
## Only nearby players get the one-shot say event, and the sender always does.
func _say(name: String, payload: Dictionary) -> Dictionary:
	var raw := ""
	if typeof(payload.get("text", null)) == TYPE_STRING:
		raw = String(payload.get("text", ""))
	var clean: String = talk.clean_text(raw)
	if clean.is_empty():
		return _no_change(name, WorldTalk.SAY_BLANK_LINE)
	if clean.length() > WorldTalk.LINE_MAX:
		return _no_change(name, WorldTalk.SAY_LONG_LINE)
	var event := {"type": "say", "from": name, "text": clean}
	var deliver := {}
	for target: String in _nearby_names(name):
		deliver[target] = {"events": [event.duplicate(true)]}
	return {"view": view(name), "changed": false, "ignored": "", "deliver": deliver}


## The nearby list for one player, by character name only, sent once.
func _who(name: String) -> Dictionary:
	var out := view(name)
	out["nearby"] = _nearby_names(name)
	return {"view": out, "changed": false, "ignored": ""}


## Reads the board. Any player may read it; it is sent only in this reply.
func _read_board(name: String) -> Dictionary:
	if _map_of_player(name) != TOWN_MAP:
		return _no_change(name, WorldTalk.NO_BOARD_LINE)
	var out := view(name)
	out["board"] = board_view()
	return {"view": out, "changed": false, "ignored": ""}


func _is_board_owner(name: String) -> bool:
	return not owner_name.is_empty() and name == owner_name


## Adds one plain notice for the owner. Every online player gets the new board
## once, in the same tick.
func _board_add(name: String, payload: Dictionary) -> Dictionary:
	if _map_of_player(name) != TOWN_MAP:
		return _no_change(name, WorldTalk.NO_BOARD_LINE)
	if not _is_board_owner(name):
		return _no_change(name, WorldTalk.OWNER_ONLY_LINE)
	var raw := ""
	if typeof(payload.get("text", null)) == TYPE_STRING:
		raw = String(payload.get("text", ""))
	var clean: String = talk.clean_text(raw)
	if clean.is_empty():
		return _no_change(name, WorldTalk.BOARD_BLANK_LINE)
	if clean.length() > WorldTalk.BOARD_LINE_MAX:
		return _no_change(name, WorldTalk.BOARD_LONG_LINE)
	if talk.notices.size() >= WorldTalk.BOARD_MAX:
		return _no_change(name, WorldTalk.BOARD_FULL_LINE)
	talk.notices.append(clean)
	return _board_delivery(name)


## Removes one notice by its 1-based number in the read order.
func _board_remove(name: String, payload: Dictionary) -> Dictionary:
	if _map_of_player(name) != TOWN_MAP:
		return _no_change(name, WorldTalk.NO_BOARD_LINE)
	if not _is_board_owner(name):
		return _no_change(name, WorldTalk.OWNER_ONLY_LINE)
	var index := int(payload.get("index", 0))
	if index < 1 or index > talk.notices.size():
		return _no_change(name, WorldTalk.NO_NOTICE_LINE)
	talk.notices.remove_at(index - 1)
	return _board_delivery(name)


## Sends the changed board to every online player one time. The sender also
## gets it in the returned view.
func _board_delivery(name: String) -> Dictionary:
	var board := board_view()
	var deliver := {}
	for other: String in order:
		if bool(players[other].get("online", false)) and _map_of_player(other) == TOWN_MAP:
			deliver[other] = {"board": board.duplicate(true)}
	var out := view(name)
	out["board"] = board
	return {"view": out, "changed": false, "ignored": "", "deliver": deliver}


## Restores one character's own inventory from a saved character document.
func _load_inventory(name: String, doc: Dictionary) -> void:
	if trade == null:
		return
	trade.set_inventory(name, doc.get("inventory", []))


## Restores one character's bank list from a saved character document.
func _load_bank(name: String, doc: Dictionary) -> void:
	if bank == null:
		return
	bank.set_bank(name, doc.get("bank", []))


## Restores one character's wallet from a saved character document, or starts
## it at the placeholder starting amount when the save has no wallet.
func _load_wallet(name: String, doc: Dictionary) -> void:
	if shop == null:
		return
	shop.load_wallet(name, doc.get(WorldShop.FIELD, null))


## Restores one character's own taken chest ids from a saved document.
func _load_interactive_taken(name: String, doc: Dictionary) -> void:
	if not players.has(name):
		return
	var taken: Dictionary = {}
	var raw: Variant = doc.get("interactive_taken", [])
	if typeof(raw) == TYPE_ARRAY:
		for entry: Variant in raw:
			if typeof(entry) == TYPE_STRING and not String(entry).is_empty():
				taken[String(entry)] = true
	elif typeof(raw) == TYPE_DICTIONARY:
		for key: Variant in raw:
			if bool((raw as Dictionary)[key]):
				taken[String(key)] = true
	players[name]["interactive_taken"] = taken
	if not _interactive_state_loaded and interactives != null:
		var world_saved: Variant = doc.get("interactive_world", null)
		if typeof(world_saved) == TYPE_DICTIONARY and not (world_saved as Dictionary).is_empty():
			interactives.load_snapshot(world_saved)
			_interactive_state_loaded = true


func _interactive_taken_of(p: Dictionary) -> Dictionary:
	var raw: Variant = p.get("interactive_taken", {})
	if typeof(raw) == TYPE_DICTIONARY:
		return raw
	return {}


func _load_interactive_rest(name: String, doc: Dictionary) -> void:
	if not players.has(name):
		return
	var rest: Dictionary = {}
	var raw: Variant = doc.get("interactive_rest", null)
	if typeof(raw) == TYPE_DICTIONARY:
		for key: Variant in raw:
			var minute_raw: Variant = (raw as Dictionary)[key]
			if typeof(minute_raw) == TYPE_INT or typeof(minute_raw) == TYPE_FLOAT:
				rest[String(key)] = int(minute_raw)
	players[name]["interactive_rest"] = rest


## Loads the saved routine state when the saved clock matches the current
## clock, so people keep their place, state and mid-walk route. A different
## clock recomputes from the clock so nothing drifts.
func _load_routine_world_state() -> void:
	if store == null or people == null or env == null or String(store.root).is_empty():
		return
	store.recover_state_file(WorldPeople.STATE_NAME)
	var path := String(store.root).path_join(WorldPeople.STATE_NAME)
	var data: Dictionary = store.read_json(path)
	if data.is_empty():
		return
	var raw_total: Variant = data.get("total_minutes", null)
	if typeof(raw_total) != TYPE_INT and typeof(raw_total) != TYPE_FLOAT:
		return
	if int(raw_total) != env.total_minutes():
		return
	var blocked := _fixed_blocked_tiles(TOWN_MAP)
	people.restore(data.get("people", {}), env.total_minutes(), blocked)
	_routine_state_loaded = true


## Writes the routine state beside the other shared world state files.
func _save_routine_world_state() -> void:
	if store == null or people == null or env == null or String(store.root).is_empty():
		return
	var path := String(store.root).path_join(WorldPeople.STATE_NAME)
	store.write_json(
		path,
		{"total_minutes": env.total_minutes(), "people": people.snapshot()}
	)
	_routine_state_loaded = true


## Loads saved open, gate, lever and lit states from the server store.
func _load_interactive_world_state() -> void:
	if store == null or interactives == null or String(store.root).is_empty():
		return
	store.recover_state_file(WorldInteractives.STATE_NAME)
	var path := String(store.root).path_join(WorldInteractives.STATE_NAME)
	var data: Dictionary = store.read_json(path)
	if data.is_empty():
		return
	interactives.load_snapshot(data)
	_interactive_state_loaded = true


## Writes shared open, gate, lever and lit states through the server store.
func _save_interactive_world_state() -> void:
	if store == null or interactives == null or String(store.root).is_empty():
		return
	var path := String(store.root).path_join(WorldInteractives.STATE_NAME)
	store.write_json(path, interactives.snapshot())
	_interactive_state_loaded = true


## Expires offers past the time limit and returns the plain notices for both
## sides. Also records the names so an accept after the limit says expired.
func expire_trades() -> Dictionary:
	_expired_trade_names = {}
	if trade == null:
		return {}
	var expired: Array = trade.expire(now_time)
	if expired.is_empty():
		return {}
	var deliver := {}
	for entry: Variant in expired:
		var offer: Dictionary = entry
		_push_trade_log(
			WorldTrade.refused_log_line(
				String(offer.get("from", "")),
				String(offer.get("to", "")),
				offer.get("give", []),
				offer.get("want", []),
				int(offer.get("coins_give", 0)),
				int(offer.get("coins_want", 0)),
				WorldTrade.EXPIRED_LINE,
				now_time
			)
		)
		for who: String in [String(offer.get("from", "")), String(offer.get("to", ""))]:
			if not players.has(who):
				continue
			players[who]["line"] = WorldTrade.EXPIRED_LINE
			_expired_trade_names[who] = true
			if bool(players[who].get("online", false)):
				deliver[who] = {
					"trade": {},
					"trade_line": WorldTrade.EXPIRED_LINE,
					"refused": WorldTrade.EXPIRED_LINE,
				}
	return deliver


## Merges expired-trade notices into another answer's targeted delivery.
func _merge_trade_deliver(answer: Dictionary, extra: Dictionary) -> Dictionary:
	var out := answer.duplicate(true)
	var deliver := {}
	if typeof(out.get("deliver", null)) == TYPE_DICTIONARY:
		deliver = (out["deliver"] as Dictionary).duplicate(true)
	for who: String in extra:
		var add: Dictionary = (extra[who] as Dictionary).duplicate(true)
		if deliver.has(who) and typeof(deliver[who]) == TYPE_DICTIONARY:
			var merged: Dictionary = (deliver[who] as Dictionary).duplicate(true)
			for key: Variant in add:
				if not merged.has(key):
					merged[key] = add[key]
			deliver[who] = merged
		else:
			deliver[who] = add
	out["deliver"] = deliver
	return out


## Notices queued by an async stop such as a leave or a step out of range.
func take_trade_pending() -> Dictionary:
	var out := _trade_pending
	_trade_pending = {}
	return out


## Trade result lines queued by a cancel or timeout, for the server log.
func take_trade_logs() -> Array:
	var out: Array = _trade_logs
	_trade_logs = []
	return out


func _push_trade_log(line: String) -> void:
	if not line.is_empty():
		_trade_logs.append(line)


func _queue_trade(who: String, extra: Dictionary) -> void:
	if not players.has(who) or not bool(players[who].get("online", false)):
		return
	if not _trade_pending.has(who):
		_trade_pending[who] = {}
	var target: Dictionary = _trade_pending[who]
	for key: Variant in extra:
		target[key] = extra[key]


## Extra fields for both sides of one offer: open state or closed {}, a plain
## line, and a refusal line where the line is a refusal or a change warning.
func _trade_deliver(offer: Dictionary, line: String, closed := false) -> Dictionary:
	var body := {}
	body["trade"] = {} if closed else trade.state_for(String(offer.get("id", "")), now_time)
	if not line.is_empty():
		body["trade_line"] = line
		var plain_notice := [
			WorldTrade.OFFERED_LINE,
			WorldTrade.ACCEPTED_LINE,
			WorldTrade.COMPLETE_LINE,
			WorldTrade.DECLINED_LINE,
			WorldTrade.LEFT_LINE,
			WorldTrade.WALKED_LINE,
		]
		if not plain_notice.has(line):
			body["refused"] = line
	var deliver := {}
	for who: String in [String(offer.get("from", "")), String(offer.get("to", ""))]:
		if players.has(who) and bool(players[who].get("online", false)):
			deliver[who] = body.duplicate(true)
	return deliver


## Removes one open offer and tells both sides. Pending mode is for a server
## tick or leave; direct mode returns the delivery for the action answer.


func _cancel_trade(id: String, line: String, use_pending := false) -> Dictionary:
	var offer: Dictionary = trade.offer_of(id)
	if offer.is_empty():
		return {}
	_push_trade_log(
		WorldTrade.refused_log_line(
			String(offer.get("from", "")),
			String(offer.get("to", "")),
			offer.get("give", []),
			offer.get("want", []),
			int(offer.get("coins_give", 0)),
			int(offer.get("coins_want", 0)),
			line,
			now_time
		)
	)
	trade.remove(id)
	var deliver := _trade_deliver(offer, line, true)
	if use_pending:
		for who: String in deliver:
			players[who]["line"] = line
			_queue_trade(who, deliver[who])
		return {}
	return deliver


func _cancel_trade_for_player(name: String, line: String, use_pending := false) -> Dictionary:
	if trade == null:
		return {}
	var id: String = trade.offer_id_for(name)
	if id.is_empty():
		return {}
	return _cancel_trade(id, line, use_pending)


func _within_trade_distance(a: String, b: String) -> bool:
	if not players.has(a) or not players.has(b):
		return false
	if _map_of_player(a) != _map_of_player(b):
		return false
	var pa: Dictionary = players[a]
	var pb: Dictionary = players[b]
	var dx := absi(int(pa.get("x", 0)) - int(pb.get("x", 0)))
	var dy := absi(int(pa.get("y", 0)) - int(pb.get("y", 0)))
	return dx + dy <= WorldTrade.TRADE_DISTANCE


## Stops every open trade whose players moved out of range or left.
func _check_trades_after_step() -> void:
	if trade == null:
		return
	for id: Variant in trade.offers.keys():
		var offer: Dictionary = trade.offer_of(String(id))
		if offer.is_empty():
			continue
		var line := _trade_pair_line(offer)
		if not line.is_empty():
			_cancel_trade(String(id), line, true)


## The plain line when one player cannot trade: gone, offline, dead or jailed.
func _trade_stop_line_for(name: String) -> String:
	if not players.has(name):
		return WorldTrade.LEFT_LINE
	var p: Dictionary = players[name]
	if not bool(p.get("online", false)):
		return WorldTrade.LEFT_LINE
	if bool(p.get("dead", false)) or bool(p.get("is_dead", false)):
		return WorldTrade.DEAD_LINE
	if bool(p.get("jailed", false)) or bool(p.get("in_jail", false)) or bool(p.get("jail", false)):
		return WorldTrade.JAILED_LINE
	if _health_of(name) <= 0:
		return WorldTrade.DEAD_LINE
	return ""


## Marks one player dead and closes any open offer at once. Nothing moves.
func mark_dead(name: String, dead := true) -> void:
	if not players.has(name):
		return
	players[name]["dead"] = dead
	if not dead:
		return
	var line := WorldTrade.DEAD_LINE
	players[name]["line"] = line
	_cancel_trade_for_player(name, line, true)
	if store != null:
		_save_one(name)


## Marks one player jailed and closes any open offer at once. Nothing moves.
func mark_jailed(name: String, jailed := true) -> void:
	if not players.has(name):
		return
	players[name]["jailed"] = jailed
	if not jailed:
		return
	var line := WorldTrade.JAILED_LINE
	players[name]["line"] = line
	_cancel_trade_for_player(name, line, true)
	if store != null:
		_save_one(name)


## The plain line when an offer cannot continue, or "" when both can trade.
func _trade_pair_line(offer: Dictionary) -> String:
	var a := String(offer.get("from", ""))
	var b := String(offer.get("to", ""))
	var stopped := _trade_stop_line_for(a)
	if stopped.is_empty():
		stopped = _trade_stop_line_for(b)
	if not stopped.is_empty():
		return stopped
	if not _within_trade_distance(a, b):
		return WorldTrade.WALKED_LINE
	return ""


## The open offer (or last completed one) that names this player, for one log.
func _trade_log_snapshot(name: String, action: String) -> Dictionary:
	if trade == null or not action.begins_with("trade_"):
		return {}
	var id: String = trade.offer_id_for(name)
	if not id.is_empty():
		return trade.offer_of(id).duplicate(true)
	if action in ["trade_accept", "trade_answer", "trade_respond", "trade_decline"]:
		return trade.last_completed_offer(name).duplicate(true)
	return {}


func _trade_refusal_log(
	name: String, action: String, payload: Dictionary, answer: Dictionary, offer: Dictionary
) -> String:
	var info: Dictionary = offer.duplicate(true)
	if info.is_empty():
		var raw_items: Variant = payload.get("items", [])
		var raw_coins: Variant = payload.get("coins", 0)
		info = {
			"from": name,
			"to": String(payload.get("target", "")),
			"give": raw_items if typeof(raw_items) == TYPE_ARRAY else [],
			"want": [],
			"coins_give": int(raw_coins) if typeof(raw_coins) == TYPE_INT else 0,
			"coins_want": 0,
		}
	var reason := String(answer.get("ignored", ""))
	if reason.is_empty():
		var shown: Variant = answer.get("view", {})
		if typeof(shown) == TYPE_DICTIONARY:
			reason = String((shown as Dictionary).get("trade_line", ""))
	return WorldTrade.refused_log_line(
		String(info.get("from", name)),
		String(info.get("to", "")),
		info.get("give", []),
		info.get("want", []),
		int(info.get("coins_give", 0)),
		int(info.get("coins_want", 0)),
		reason,
		now_time
	)


func _trade_items_from_payload(payload: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = payload.get("items", null)
	if typeof(raw) != TYPE_ARRAY:
		return out
	for entry: Variant in raw:
		if typeof(entry) != TYPE_STRING:
			return []
		var id := _clean_plain(String(entry))
		if id.is_empty() or id.length() > MAX_TRADE_ITEM:
			return []
		out.append(id)
	return out


func _trade_coins_from_payload(payload: Dictionary) -> Dictionary:
	if not payload.has("coins") or typeof(payload.get("coins", null)) == TYPE_NIL:
		return {"ok": true, "amount": 0, "line": ""}
	var raw: Variant = payload.get("coins", null)
	var amount := 0
	if typeof(raw) == TYPE_INT:
		amount = int(raw)
	elif typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		if not is_finite(value) or value != floorf(value):
			return {"ok": false, "amount": 0, "line": WorldTrade.COINS_WHOLE_LINE}
		amount = int(value)
	else:
		return {"ok": false, "amount": 0, "line": WorldTrade.COINS_WHOLE_LINE}
	if amount < 0:
		return {"ok": false, "amount": 0, "line": WorldTrade.COINS_NEGATIVE_LINE}
	if amount > WorldTrade.MAX_TRADE_COINS:
		return {"ok": false, "amount": 0, "line": WorldTrade.COINS_TOO_LARGE_LINE}
	return {"ok": true, "amount": amount, "line": ""}


# gdlint: disable=max-returns


# gdlint: disable=max-returns
func _trade_offer(name: String, payload: Dictionary) -> Dictionary:
	var target := ""
	if typeof(payload.get("target", null)) == TYPE_STRING:
		target = _clean_plain(String(payload.get("target", "")))
	if target.length() > MAX_NAME:
		return _no_change(name, WorldTrade.NO_PLAYER_LINE)
	if target.is_empty() or target == name:
		return _no_change(
			name, WorldTrade.SELF_LINE if target == name else WorldTrade.NO_PLAYER_LINE
		)
	if not players.has(target) or not bool(players[target].get("online", false)):
		return _no_change(name, WorldTrade.NO_PLAYER_LINE)
	if not _within_trade_distance(name, target):
		return _no_change(name, WorldTrade.TOO_FAR_LINE)
	var coin_check := _trade_coins_from_payload(payload)
	if not bool(coin_check.get("ok", false)):
		return _no_change(name, String(coin_check.get("line", "")))
	var coins := int(coin_check.get("amount", 0))
	var list := _trade_items_from_payload(payload)
	if list.is_empty() and coins <= 0:
		return _no_change(name, WorldTrade.NEED_ITEMS_LINE)
	if not trade.holds(name, list):
		return _no_change(name, WorldTrade.NO_ITEM_LINE)
	if coins > 0 and (shop == null or shop.wallet_of(name) < coins):
		return _no_change(name, WorldTrade.NOT_ENOUGH_COINS_LINE)
	if not trade.offer_id_for(name).is_empty() or not trade.offer_id_for(target).is_empty():
		return _no_change(name, WorldTrade.ALREADY_OPEN_LINE)
	if trade.conflicts_with_other("", name, target, list):
		return _no_change(name, WorldTrade.ITEM_CONFLICT_LINE)
	var offer: Dictionary = trade.open_offer(name, target, list, now_time, coins)
	_end_rest(target)
	var out := view(name)
	out["trade"] = trade.state_for(String(offer.get("id", "")), now_time)
	out["trade_line"] = WorldTrade.OFFERED_LINE
	return {
		"view": out,
		"changed": false,
		"ignored": "",
		"deliver": _trade_deliver(offer, WorldTrade.OFFERED_LINE),
	}


# gdlint: disable=max-returns


func _trade_answer(name: String, payload: Dictionary, forced := "") -> Dictionary:
	var accept := false
	if forced == "accept":
		accept = true
	elif forced == "decline":
		accept = false
	elif payload.has("accept") and typeof(payload.get("accept", null)) == TYPE_BOOL:
		accept = bool(payload.get("accept", false))
	elif payload.has("decline") and typeof(payload.get("decline", null)) == TYPE_BOOL:
		accept = not bool(payload.get("decline", false))
	else:
		return _no_change(name, WorldTrade.SAY_ACCEPT_LINE)
	var claimed_id := ""
	for key: String in ["offer_id", "trade_id", "id"]:
		if payload.has(key) and typeof(payload.get(key)) == TYPE_STRING:
			claimed_id = String(payload.get(key))
			break
	var id: String = trade.offer_id_for(name)
	if id.is_empty():
		if not claimed_id.is_empty() and trade.was_applied(claimed_id):
			return _no_change(name, WorldTrade.DOUBLE_APPLY_LINE)
		if _expired_trade_names.has(name):
			return _no_change(name, WorldTrade.EXPIRED_LINE)
		return _no_change(name, WorldTrade.NOT_OPEN_LINE)
	if not claimed_id.is_empty() and claimed_id != id:
		if trade.was_applied(claimed_id):
			return _no_change(name, WorldTrade.DOUBLE_APPLY_LINE)
		return _no_change(name, WorldTrade.NOT_OPEN_LINE)
	var offer: Dictionary = trade.offer_of(id)
	var stopped := _trade_pair_line(offer)
	if not stopped.is_empty():
		var deliver := _cancel_trade(id, stopped, false)
		return {"view": view(name), "changed": false, "ignored": stopped, "deliver": deliver}
	var own_side := ""
	if String(offer.get("from", "")) == name:
		own_side = "from"
	elif String(offer.get("to", "")) == name:
		own_side = "to"
	else:
		return _no_change(name, WorldTrade.NOT_OPEN_LINE)
	for key: String in ["side", "confirm_side", "as"]:
		if payload.has(key) and typeof(payload.get(key)) == TYPE_STRING:
			var claimed := String(payload.get(key)).strip_edges().to_lower()
			if not claimed.is_empty() and claimed != own_side and claimed != name.to_lower():
				var wrong := _cancel_trade(id, WorldTrade.WRONG_SIDE_LINE, false)
				return {
					"view": view(name),
					"changed": false,
					"ignored": WorldTrade.WRONG_SIDE_LINE,
					"deliver": wrong,
				}
	if not accept:
		var closed := _cancel_trade(id, WorldTrade.DECLINED_LINE, false)
		return {"view": view(name), "changed": false, "ignored": "", "deliver": closed}
	trade.mark_accepted(id, name)
	if not (bool(offer.get("from_accepted", false)) and bool(offer.get("to_accepted", false))):
		var state: Dictionary = trade.state_for(id, now_time)
		var deliver := _trade_deliver(offer, WorldTrade.ACCEPTED_LINE, false)
		var out := view(name)
		out["trade"] = state
		out["trade_line"] = WorldTrade.ACCEPTED_LINE
		return {"view": out, "changed": false, "ignored": "", "deliver": deliver}
	var from_name := String(offer.get("from", ""))
	var to_name := String(offer.get("to", ""))
	var give: Array = (offer.get("give", []) as Array).duplicate()
	var want: Array = (offer.get("want", []) as Array).duplicate()
	var coins_give := int(offer.get("coins_give", 0))
	var coins_want := int(offer.get("coins_want", 0))
	if trade.was_applied(id):
		var repeated := _cancel_trade(id, WorldTrade.DOUBLE_APPLY_LINE, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": WorldTrade.DOUBLE_APPLY_LINE,
			"deliver": repeated,
		}
	if trade.side_changed_after_accept(offer):
		var altered := _cancel_trade(id, WorldTrade.SIDE_CHANGED_LINE, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": WorldTrade.SIDE_CHANGED_LINE,
			"deliver": altered,
		}
	if trade.conflicts_with_other(id, from_name, to_name, give + want):
		var other_trade := _cancel_trade(id, WorldTrade.ITEM_CONFLICT_LINE, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": WorldTrade.ITEM_CONFLICT_LINE,
			"deliver": other_trade,
		}
	if not trade.holds(from_name, give) or not trade.holds(to_name, want):
		var missing := _cancel_trade(id, WorldTrade.NO_ITEM_LINE, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": WorldTrade.NO_ITEM_LINE,
			"deliver": missing,
		}
	if (coins_give > 0 or coins_want > 0) and (
		shop == null
		or shop.wallet_of(from_name) < coins_give
		or shop.wallet_of(to_name) < coins_want
	):
		var no_coins := _cancel_trade(id, WorldTrade.NOT_ENOUGH_COINS_LINE, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": WorldTrade.NOT_ENOUGH_COINS_LINE,
			"deliver": no_coins,
		}
	var limits: String = trade.limit_refusal(to_name, give, want)
	if limits.is_empty():
		limits = trade.limit_refusal(from_name, want, give)
	if not limits.is_empty():
		var full := _cancel_trade(id, limits, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": limits,
			"deliver": full,
		}
	var carry: String = trade.carry_refusal(to_name, give)
	if carry.is_empty():
		carry = trade.carry_refusal(from_name, want)
	if not carry.is_empty():
		var capped := _cancel_trade(id, carry, false)
		return {
			"view": view(name),
			"changed": false,
			"ignored": carry,
			"deliver": capped,
		}
	trade.record_completed(offer)
	trade.remove(id)
	trade.remove_items(from_name, give)
	trade.remove_items(to_name, want)
	trade.add_items(to_name, give)
	trade.add_items(from_name, want)
	if shop != null:
		shop.add_wallet(from_name, coins_want - coins_give)
		shop.add_wallet(to_name, coins_give - coins_want)
	var complete := _trade_deliver(offer, WorldTrade.COMPLETE_LINE, true)
	var out := view(name)
	out["trade"] = {}
	out["trade_line"] = WorldTrade.COMPLETE_LINE
	return {
		"view": out,
		"changed": true,
		"ignored": "",
		"deliver": complete,
		"trade_log": WorldTrade.completed_log_line(
			from_name, to_name, give, want, coins_give, coins_want, now_time
		),
	}


# gdlint: disable=max-returns


func _trade_change(name: String, payload: Dictionary) -> Dictionary:
	var id: String = trade.offer_id_for(name)
	if id.is_empty():
		if _expired_trade_names.has(name):
			return _no_change(name, WorldTrade.EXPIRED_LINE)
		return _no_change(name, WorldTrade.NOT_OPEN_LINE)
	var offer: Dictionary = trade.offer_of(id)
	var stopped := _trade_pair_line(offer)
	if not stopped.is_empty():
		var deliver := _cancel_trade(id, stopped, false)
		return {"view": view(name), "changed": false, "ignored": stopped, "deliver": deliver}
	var coin_check := _trade_coins_from_payload(payload)
	if not bool(coin_check.get("ok", false)):
		return _no_change(name, String(coin_check.get("line", "")))
	var coins := int(coin_check.get("amount", 0))
	var list := _trade_items_from_payload(payload)
	if list.is_empty() and coins <= 0:
		return _no_change(name, WorldTrade.NEED_ITEMS_LINE)
	if not trade.holds(name, list):
		return _no_change(name, WorldTrade.NO_ITEM_LINE)
	if coins > 0 and (shop == null or shop.wallet_of(name) < coins):
		return _no_change(name, WorldTrade.NOT_ENOUGH_COINS_LINE)
	if trade.conflicts_with_other(
		id, String(offer.get("from", "")), String(offer.get("to", "")), list
	):
		return _no_change(name, WorldTrade.ITEM_CONFLICT_LINE)
	trade.change_side(id, name, list, coins)
	var state: Dictionary = trade.state_for(id, now_time)
	var deliver := _trade_deliver(offer, WorldTrade.CHANGED_LINE, false)
	var out := view(name)
	out["trade"] = state
	out["trade_line"] = WorldTrade.CHANGED_LINE
	out["refused"] = WorldTrade.CHANGED_LINE
	return {"view": out, "changed": false, "ignored": "", "deliver": deliver}


## True when a character stands within bank reach: 4 tiles from BANK_TILE,
## the same x plus y gap rule as trade.


func _at_bank(name: String) -> bool:
	if not players.has(name):
		return false
	if _map_of_player(name) != TOWN_MAP:
		return false
	var p: Dictionary = players[name]
	var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var dx := absi(here.x - WorldBank.BANK_TILE.x)
	var dy := absi(here.y - WorldBank.BANK_TILE.y)
	return dx + dy <= WorldBank.BANK_DISTANCE


## The bank tile, in one place for tests and server data.
func bank_tile() -> Vector2i:
	return WorldBank.BANK_TILE


## A positive whole count from the payload. Missing means 1; anything else
## that is not a positive whole number gives 0, which the caller refuses.
func _bank_count(payload: Dictionary) -> int:
	if not payload.has("count") or payload.get("count", null) == null:
		return 1
	var raw: Variant = payload.get("count")
	if typeof(raw) == TYPE_INT:
		var value := int(raw)
		return value if value > 0 else 0
	if typeof(raw) == TYPE_FLOAT:
		var number := float(raw)
		if is_finite(number) and number == floor(number) and number > 0.0:
			return int(number)
		return 0
	if typeof(raw) == TYPE_STRING:
		var text := String(raw).strip_edges()
		if not text.is_valid_int():
			return 0
		var value := int(text)
		return value if value > 0 else 0
	return 0


func _bank_item(payload: Dictionary) -> String:
	if typeof(payload.get("item", null)) == TYPE_STRING:
		return String(payload.get("item", "")).strip_edges()
	return ""


## Lists the caller's own bank when at the bank. The plain list line uses the
## existing view line field, so the bank needs no new field.
func _bank_read(name: String) -> Dictionary:
	if not _at_bank(name):
		return _no_change(name, WorldBank.NO_BANK_LINE)
	var line: String = bank.list_line(name)
	players[name]["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": false, "ignored": ""}


## Moves items from the caller's own inventory into the caller's bank.
func _bank_deposit(name: String, payload: Dictionary) -> Dictionary:
	if not _at_bank(name):
		return _no_change(name, WorldBank.NO_BANK_LINE)
	var count := _bank_count(payload)
	if count <= 0:
		return _no_change(name, WorldBank.NOT_NUMBER_LINE)
	var item_id := _bank_item(payload)
	if item_id.is_empty() or trade.count_item(name, item_id) < count:
		return _no_change(name, WorldBank.NO_ITEM_LINE)
	var moving: Array = []
	for i in count:
		moving.append(item_id)
	trade.remove_items(name, moving)
	bank.add_items(name, item_id, count)
	# A banked item is no longer held, so it is not carried into a fight either.
	if trade.count_item(name, item_id) <= 0 and (party.get("items", []) as Array).has(item_id):
		(party["items"] as Array).erase(item_id)
	players[name]["line"] = bank.deposit_line(item_id, count)
	var deliver := _cancel_trade_for_player(name, WorldTrade.INVENTORY_LINE, false)
	var out := view(name)
	out["line"] = String(players[name]["line"])
	if deliver.has(name):
		out["trade"] = {}
		out["trade_line"] = WorldTrade.INVENTORY_LINE
	return {"view": out, "changed": true, "ignored": "", "deliver": deliver}


## Moves items from the caller's own bank back into the caller's own inventory.
func _bank_withdraw(name: String, payload: Dictionary) -> Dictionary:
	if not _at_bank(name):
		return _no_change(name, WorldBank.NO_BANK_LINE)
	var count := _bank_count(payload)
	if count <= 0:
		return _no_change(name, WorldBank.NOT_NUMBER_LINE)
	var item_id := _bank_item(payload)
	if item_id.is_empty() or bank.count_item(name, item_id) < count:
		return _no_change(name, WorldBank.BANK_NO_ITEM_LINE)
	var moving: Array = []
	for i in count:
		moving.append(item_id)
	var carry: String = trade.carry_refusal(name, moving)
	if not carry.is_empty():
		return _no_change(name, carry)
	bank.remove_items(name, item_id, count)
	trade.add_items(name, moving)
	if not (party.get("items", []) as Array).has(item_id):
		(party["items"] as Array).append(item_id)
	players[name]["line"] = bank.withdraw_line(item_id, count)
	var deliver := _cancel_trade_for_player(name, WorldTrade.INVENTORY_LINE, false)
	var out := view(name)
	out["line"] = String(players[name]["line"])
	if deliver.has(name):
		out["trade"] = {}
		out["trade_line"] = WorldTrade.INVENTORY_LINE
	return {"view": out, "changed": true, "ignored": "", "deliver": deliver}


## True when a character stands within work reach: 4 tiles from WORK_TILE,
## the same x plus y gap rule as trade.
func _at_work(name: String) -> bool:
	if not players.has(name):
		return false
	if _map_of_player(name) != TOWN_MAP:
		return false
	var p: Dictionary = players[name]
	var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var dx := absi(here.x - WorldWork.WORK_TILE.x)
	var dy := absi(here.y - WorldWork.WORK_TILE.y)
	return dx + dy <= WorldWork.WORK_DISTANCE


## True when a fight is open and this player still has a move pick to make.
func _fight_needs_pick(name: String) -> bool:
	if not _in_fight(name):
		return false
	var fid := String(players[name]["fight_id"])
	var fight = fights.get(fid, null)
	if fight == null or bool(fight.get("finished")):
		return false
	var state := _fight_view(name)
	if String(state.get("mode", "")) == "creature":
		return bool(state.get("creature", {}).get("awaiting_pick", false))
	return String(state.get("picks", {}).get("stage", "")) != ""


## Records one first meet or first win discovery on one character and writes
## one plain grant line for it. A repeated event changes nothing and writes
## nothing, and one character's discovery never touches another character.
func _note_creature_discovery(name: String, kind_id: String, event: String) -> void:
	if kind_id.is_empty() or not players.has(name):
		return
	var role := String(players[name].get("role", ""))
	if role.is_empty():
		return
	var character := Method.character(party, role)
	var answer: Dictionary = Discoveries.record(
		character, kind_id, event, discoveries_config, progress_config
	)
	if not bool(answer.get("changed", false)):
		return
	_write_grant(name, ["discovery " + kind_id + " " + event], "creature discovery")


## Extra area discovery kinds from discover interactives, so the player's own
## discoveries view can show a found landmark beside the creature kinds.
func _area_discovery_kinds() -> Array:
	var out: Array = []
	if interactives == null:
		return out
	for raw_entry: Variant in interactives.entries:
		var entry: Dictionary = raw_entry
		var effect: Dictionary = entry.get("effect", {})
		if String(effect.get("kind", "")) != "discover":
			continue
		out.append(
			{
				"id": String(effect.get("discovery", "")),
				"name": String(entry.get("label", "")),
			}
		)
	return out


## The player's own plain discoveries view. It works in town and wild, is
## refused during an open fight round that waits for a move pick like skills,
## and follows the rest rule because the dispatcher ends rest first.
func _discoveries(name: String) -> Dictionary:
	if _fight_needs_pick(name):
		return _no_change(name, WorldSkills.FIGHT_PICK_LINE)
	var out := view(name)
	var facts: Dictionary = out.get("discoveries", {})
	out["line"] = String(facts.get("text", ""))
	if _in_fight(name):
		out["fight_lines"] = (facts.get("lines", []) as Array).duplicate()
	return {"view": out, "changed": false, "ignored": ""}


## The player's own plain skills view. A fight round that waits for a move pick
## refuses the command with a clear line. Resting follows the rest rule: any
## other command ends rest before the answer is built.
func _skills(name: String) -> Dictionary:
	if _fight_needs_pick(name):
		return _no_change(name, WorldSkills.FIGHT_PICK_LINE)
	var out := view(name)
	var facts: Dictionary = out.get("skills", {})
	out["line"] = String(facts.get("text", ""))
	if _in_fight(name):
		out["fight_lines"] = (facts.get("lines", []) as Array).duplicate()
	return {"view": out, "changed": false, "ignored": ""}


## True when a character stands within 4 tiles of the shop tile in town, the
## same x plus y gap rule as trade.
func _at_shop(name: String) -> bool:
	if not players.has(name):
		return false
	if _map_of_player(name) != TOWN_MAP:
		return false
	var p: Dictionary = players[name]
	var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var dx := absi(here.x - WorldLife.SHOP_TILE.x)
	var dy := absi(here.y - WorldLife.SHOP_TILE.y)
	return dx + dy <= WorldShop.SHOP_DISTANCE


## The shop tile, in one place for tests and server data.
func shop_tile() -> Vector2i:
	return WorldLife.SHOP_TILE


## Only `item` and `count` are allowed on buy and sell; `shop` takes no keys.
## Any other key is a client try to set a price, stock or wallet directly.
func _shop_payload_allowed(payload: Dictionary, item_ok: bool) -> bool:
	for key: Variant in payload:
		var name := String(key)
		if item_ok and (name == "item" or name == "count"):
			continue
		return false
	return true


func _shop_item(payload: Dictionary) -> String:
	if typeof(payload.get("item", null)) == TYPE_STRING:
		return String(payload.get("item", "")).strip_edges()
	return ""


## The requested count, 1 when absent, or -1 for a malformed value.
func _shop_count(payload: Dictionary) -> int:
	if not payload.has("count"):
		return 1
	var raw: Variant = payload.get("count", null)
	if typeof(raw) == TYPE_INT:
		return int(raw)
	if typeof(raw) == TYPE_FLOAT:
		var number := float(raw)
		if is_finite(number) and number == floor(number):
			return int(number)
	return -1


## The shop refusal for being away, in another map or busy. Empty when the
## shop command can run.
## The table stock cap, or the world life cap when no table is loaded.
func _shop_max_stock() -> int:
	var cap := WorldShop.restock_max(restock_config)
	return cap if cap > 0 else WorldLife.SHOP_MAX


## The shop restock clock in seconds. Tests inject one with shop_clock; the
## default is the server request time, so no wall clock is read here.
func _shop_now() -> float:
	if shop_clock.is_valid():
		return float(shop_clock.call())
	return now_time


## Restocks the shop stock from the table at the injected clock time. Called on
## a shop read and before a shop trade. Writes shop_state.json only when the
## stock count actually changed. Returns true when the stock changed.
func _shop_sync_restock() -> bool:
	_shop_events = []
	_shop_event_logs = []
	if life == null or shop == null or restock_config.is_empty():
		return false
	var result: Dictionary = shop.restock(
		life.shop_stock,
		_shop_now(),
		restock_config,
		WorldShop.item_ids(shop_config)
	)
	var before := clampi(life.shop_stock, 0, _shop_max_stock())
	var next := clampi(int(result.get("stock", before)), 0, _shop_max_stock())
	if next == before:
		return false
	var refills: Variant = result.get("refills", [])
	if typeof(refills) == TYPE_ARRAY:
		for raw_refill: Variant in refills:
			if typeof(raw_refill) != TYPE_DICTIONARY:
				continue
			var refill: Dictionary = raw_refill
			var item_id := String(refill.get("item", ""))
			var units := int(refill.get("units", 0))
			if item_id.is_empty() or units <= 0:
				continue
			var line := WorldShop.restock_line(item_id, units)
			_shop_event_logs.append(line)
			_shop_events.append(
				{"type": "say", "from": WorldEvents.ANNOUNCE_FROM, "text": line}
			)
	life.shop_stock = next
	_save_shop_state()
	return true


## Attaches the pending restock say events to the online players within shop
## reach only, and the plain server log lines to the answer. No other player
## gets a restock announcement.
func _attach_shop_announcements(answer: Dictionary) -> Dictionary:
	if _shop_events.is_empty() and _shop_event_logs.is_empty():
		return answer
	if not _shop_event_logs.is_empty():
		var logs: Array = []
		if typeof(answer.get("event_log", null)) == TYPE_ARRAY:
			logs = (answer["event_log"] as Array).duplicate(true)
		logs.append_array(_shop_event_logs.duplicate(true))
		answer["event_log"] = logs
	if not _shop_events.is_empty():
		var deliver: Dictionary = {}
		if typeof(answer.get("deliver", null)) == TYPE_DICTIONARY:
			deliver = (answer["deliver"] as Dictionary).duplicate(true)
		for who: String in order:
			if not players.has(who):
				continue
			if not bool(players[who].get("online", false)):
				continue
			if not _at_shop(who):
				continue
			var body: Dictionary = {}
			if deliver.has(who) and typeof(deliver[who]) == TYPE_DICTIONARY:
				body = (deliver[who] as Dictionary).duplicate(true)
			var events: Array = []
			if typeof(body.get("events", null)) == TYPE_ARRAY:
				events = (body["events"] as Array).duplicate(true)
			events.append_array(_shop_events.duplicate(true))
			body["events"] = events
			deliver[who] = body
		answer["deliver"] = deliver
	_shop_events = []
	_shop_event_logs = []
	return answer


func _shop_guard(name: String) -> String:
	if not _at_shop(name):
		return WorldShop.NO_SHOP_LINE
	if people != null and env != null and not people.shop_open(env.total_minutes()):
		return WorldRoutine.SHOP_CLOSED_LINE
	return _town_busy_line(name)


## Lists the viewing player's own wallet, the shop stock and each item's buy
## and sell price in plain lines. Uses the existing view line, and never sends
## anything to another player.
func _shop_read(name: String, payload: Dictionary) -> Dictionary:
	if not _shop_payload_allowed(payload, false):
		return _no_change(name, Fight.SERVER_OWNS)
	var blocked := _shop_guard(name)
	if not blocked.is_empty():
		return _no_change(name, blocked)
	var restocked := _shop_sync_restock()
	var out := view(name)
	var facts: Dictionary = out.get("shop", {})
	var line := String(facts.get("text", ""))
	players[name]["line"] = line
	out["line"] = line
	return {"view": out, "changed": restocked, "ignored": ""}


## True when any player in the world still carries this item. Used so a sell
## never removes a shared carried item from another player.
func _shop_anyone_holds(item_id: String) -> bool:
	if trade == null:
		return false
	for other: String in players:
		if trade.count_item(other, item_id) > 0:
			return true
	return false


## True when a character stands within 4 tiles of the fixed shopkeeper in town.
func _at_shopkeeper(name: String) -> bool:
	if not players.has(name):
		return false
	if _map_of_player(name) != TOWN_MAP:
		return false
	var p: Dictionary = players[name]
	var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var dx := absi(here.x - WorldShop.SHOPKEEPER_TILE.x)
	var dy := absi(here.y - WorldShop.SHOPKEEPER_TILE.y)
	return dx + dy <= WorldShop.SHOP_DISTANCE


## Talking to the fixed shopkeeper shows the short greeting and the list of
## what the shop sells. It changes nothing and never trades.
func _shopkeeper_talk(name: String, payload: Dictionary) -> Dictionary:
	for key: Variant in payload:
		if String(key) != "target":
			return _no_change(name, Fight.SERVER_OWNS)
	if payload.has("target"):
		if typeof(payload.get("target", null)) != TYPE_STRING:
			return _no_change(name, WorldShop.NO_TALK_LINE)
		var target := String(payload.get("target", "")).strip_edges().to_lower()
		if not target.is_empty() and target != "shopkeeper" and target != "shop keeper" and target != "keeper":
			return _no_change(name, WorldShop.NO_TALK_LINE)
	if not _at_shopkeeper(name):
		return _no_change(name, WorldShop.NO_SHOP_LINE)
	var blocked := _town_busy_line(name)
	if not blocked.is_empty():
		return _no_change(name, blocked)
	var line := WorldShop.shopkeeper_text(shop_config)
	players[name]["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": false, "ignored": ""}


func _shop_state_path() -> String:
	if store == null or String(store.root).is_empty():
		return ""
	return String(store.root).path_join(WorldShop.STATE_NAME)


## Restores the saved shared shop stock so it survives a restart.
func _load_shop_state() -> void:
	if store == null or life == null or String(store.root).is_empty():
		return
	store.recover_state_file(WorldShop.STATE_NAME)
	var path := _shop_state_path()
	if path.is_empty():
		return
	var data: Dictionary = store.read_json(path)
	if data.is_empty():
		return
	var raw: Variant = data.get("shop_stock", null)
	if typeof(raw) == TYPE_INT:
		life.shop_stock = clampi(int(raw), 0, _shop_max_stock())
	elif typeof(raw) == TYPE_FLOAT:
		var number := float(raw)
		if is_finite(number) and number == floor(number):
			life.shop_stock = clampi(int(number), 0, _shop_max_stock())


## Writes the shared shop stock beside the other shared world state files. It
## skips the write when the stock has not changed since the last save.
func _save_shop_state() -> void:
	var path := _shop_state_path()
	if path.is_empty() or life == null:
		return
	var current := clampi(life.shop_stock, 0, _shop_max_stock())
	if current == _saved_shop_stock:
		return
	if store.write_json(path, {"shop_stock": current}):
		_saved_shop_stock = current


## Buys the requested count of one configured item when the character can pay,
## the shop has that much stock and the inventory holds the whole count. The
## server lowers the stock and wallet at once and adds every item. A refusal
## changes nothing.
func _shop_buy(name: String, payload: Dictionary) -> Dictionary:
	if not _shop_payload_allowed(payload, true):
		return _no_change(name, Fight.SERVER_OWNS)
	var blocked := _shop_guard(name)
	if not blocked.is_empty():
		return _no_change(name, blocked)
	var item_id := _shop_item(payload)
	if not WorldShop.has_item(shop_config, item_id):
		return _no_change(name, WorldShop.UNKNOWN_ITEM_LINE)
	var count := _shop_count(payload)
	if count <= 0:
		return _no_change(name, WorldShop.BAD_COUNT_LINE)
	if life == null:
		return _no_change(name, WorldShop.NO_STOCK_LINE)
	_shop_sync_restock()
	life.shop_stock = clampi(life.shop_stock, 0, _shop_max_stock())
	if life.shop_stock <= 0:
		return _no_change(name, WorldShop.NO_STOCK_LINE)
	if life.shop_stock < count:
		return _no_change(name, WorldShop.only_stock_line(life.shop_stock))
	var price := WorldShop.buy_price(shop_config, item_id) * count
	if shop.wallet_of(name) < price:
		return _no_change(name, WorldShop.NOT_ENOUGH_MONEY_LINE)
	var incoming: Array = []
	for i in count:
		incoming.append(item_id)
	var carry: String = trade.carry_refusal(name, incoming)
	if carry.is_empty():
		carry = trade.limit_refusal(name, incoming, [])
	if not carry.is_empty():
		return _no_change(name, carry)
	shop.add_wallet(name, -price)
	life.shop_stock -= count
	trade.add_items(name, incoming)
	if not (party.get("items", []) as Array).has(item_id):
		(party["items"] as Array).append(item_id)
	var line := WorldShop.buy_line(
		item_id, price, WorldShop.currency_name(shop_config), count
	)
	players[name]["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": true, "ignored": ""}


## Sells the requested count of one carried configured item for the sell price.
## The items leave held inventory, the wallet rises by the total sell price and
## the shop stock rises by the count up to the existing SHOP_MAX. A refusal
## changes nothing.
func _shop_sell(name: String, payload: Dictionary) -> Dictionary:
	if not _shop_payload_allowed(payload, true):
		return _no_change(name, Fight.SERVER_OWNS)
	var blocked := _shop_guard(name)
	if not blocked.is_empty():
		return _no_change(name, blocked)
	var item_id := _shop_item(payload)
	if not WorldShop.has_item(shop_config, item_id):
		return _no_change(name, WorldShop.UNKNOWN_ITEM_LINE)
	var count := _shop_count(payload)
	if count <= 0:
		return _no_change(name, WorldShop.BAD_COUNT_LINE)
	if trade.count_item(name, item_id) < count:
		return _no_change(name, WorldShop.NO_ITEM_LINE)
	_shop_sync_restock()
	var outgoing: Array = []
	for i in count:
		outgoing.append(item_id)
	trade.remove_items(name, outgoing)
	if (
		trade.count_item(name, item_id) <= 0
		and not _shop_anyone_holds(item_id)
		and (party.get("items", []) as Array).has(item_id)
	):
		(party["items"] as Array).erase(item_id)
	var price := WorldShop.sell_price(shop_config, item_id) * count
	shop.add_wallet(name, price)
	if life != null:
		life.shop_stock = clampi(life.shop_stock, 0, _shop_max_stock())
		life.shop_stock = mini(_shop_max_stock(), life.shop_stock + count)
	var line := WorldShop.sell_line(
		item_id, price, WorldShop.currency_name(shop_config), count
	)
	players[name]["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": true, "ignored": ""}


## Uses one interactive within the same 4-tile x-plus-y reach as the shop.
## The server owns every effect and refuses a bad target, wrong map, out-of-
## reach tile, busy character, already used chest, already open or closed
## door, gate or lever, already lit light object or full health. A refusal
## changes nothing and writes no grant line. Successful shared state changes
## are saved through the store; chest taken state is saved with the character.
func _use_interactive(name: String, payload: Dictionary) -> Dictionary:
	if not players.has(name):
		return _no_change(name, "unknown player")
	var target := ""
	if payload.is_empty():
		return _no_change(name, WorldInteractives.BAD_TARGET_LINE)
	for raw_key: Variant in payload:
		var key := String(raw_key)
		if key != "id" and key != "target":
			return _no_change(name, WorldInteractives.SERVER_OWNS_LINE)
		if typeof(payload[raw_key]) != TYPE_STRING:
			return _no_change(name, WorldInteractives.BAD_TARGET_LINE)
		if not target.is_empty():
			return _no_change(name, WorldInteractives.SERVER_OWNS_LINE)
		target = String(payload[raw_key]).strip_edges()
	if target.is_empty():
		return _no_change(name, WorldInteractives.BAD_TARGET_LINE)
	if interactives == null:
		return _no_change(name, WorldInteractives.NO_INTERACTIVE_LINE)
	var entry: Dictionary = interactives.entry_of(target)
	if entry.is_empty():
		return _no_change(name, WorldInteractives.BAD_TARGET_LINE)
	var map_id := _map_of_player(name)
	if map_id != String(entry.get("map", "")):
		return _no_change(name, WorldInteractives.WRONG_MAP_LINE)
	var p: Dictionary = players[name]
	var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var gap := absi(here.x - int(entry.get("x", 0))) + absi(here.y - int(entry.get("y", 0)))
	if gap > WorldInteractives.INTERACTIVE_DISTANCE:
		return _no_change(name, WorldInteractives.TOO_FAR_LINE)
	var busy := _town_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	var effect: Dictionary = entry.get("effect", {})
	var effect_kind := String(effect.get("kind", ""))
	var label := String(entry.get("label", ""))
	var line := ""
	var changed := false
	match effect_kind:
		"read_text":
			line = String(entry.get("description", ""))
		"open_close", "open", "close":
			var mode := String(effect.get("mode", "toggle"))
			var current: bool = interactives.is_open(target)
			var desired: bool = not current
			if mode == "open":
				desired = true
			elif mode == "close":
				desired = false
			if desired == current:
				return _no_change(name, WorldInteractives.ALREADY_OPEN_LINE if current else WorldInteractives.ALREADY_CLOSED_LINE)
			interactives.set_open(target, desired)
			line = ("you open the " if desired else "you close the ") + label
			changed = true
		"take_once":
			var taken: Dictionary = _interactive_taken_of(p)
			if taken.has(target):
				return _no_change(name, WorldInteractives.ALREADY_USED_LINE)
			var item_id := String(effect.get("item", ""))
			var count := maxi(1, int(effect.get("count", 1)))
			var item_list: Array = []
			for _i in count:
				item_list.append(item_id)
			if trade != null:
				var carry: String = trade.carry_refusal(name, item_list)
				if not carry.is_empty():
					return _no_change(name, carry)
				trade.add_items(name, item_list)
			if not (party.get("items", []) as Array).has(item_id):
				(party["items"] as Array).append(item_id)
			taken[target] = true
			p["interactive_taken"] = taken
			line = WorldGround.take_line(item_id, count)
			changed = true
		"rest_bonus":
			var full := _full_health(name)
			var health := _health_of(name)
			if health >= full:
				return _no_change(name, WorldRest.FULL_HEALTH_LINE)
			var now_minute: int = int(env.total_minutes()) if env != null else 0
			var rest_uses: Dictionary = {}
			if typeof(p.get("interactive_rest", null)) == TYPE_DICTIONARY:
				rest_uses = p.get("interactive_rest", {})
			if int(rest_uses.get(target, -999999)) == now_minute:
				return _no_change(name, WorldInteractives.ALREADY_USED_LINE)
			var amount := maxi(1, int(effect.get("health", 1)))
			var next := mini(full, health + amount)
			var role := String(p.get("role", ""))
			var health_table: Dictionary = party.get("health", {})
			health_table[role] = next
			party["health"] = health_table
			rest_uses[target] = now_minute
			p["interactive_rest"] = rest_uses
			line = "you rest: health +" + str(next - health) + ", now " + str(next) + " of " + str(full)
			changed = true
		"light":
			if interactives.is_lit(target):
				return _no_change(name, WorldInteractives.ALREADY_LIT_LINE)
			interactives.set_lit(target, true)
			line = "you light the " + label
			changed = true
		"discover":
			var discovery_id := String(effect.get("discovery", ""))
			var role := String(p.get("role", ""))
			var character: Dictionary = Method.character(party, role)
			var recorded: Dictionary = Discoveries.record(
				character, discovery_id, "seen", discoveries_config, progress_config
			)
			if bool(recorded.get("changed", false)):
				if typeof(character.get("journal", null)) != TYPE_ARRAY:
					character["journal"] = []
				var journal: Array = character["journal"]
				journal.append(
					{
						"act": String(entry.get("description", "")),
						"became": WorldDiscoveries.display_name(label),
						"kind": "discovery",
						"id": discovery_id,
					}
				)
				character["journal"] = journal
				_write_grant(name, ["discovery " + discovery_id + " seen"], "area discovery")
				changed = true
			line = String(entry.get("description", ""))
		_:
			return _no_change(name, WorldInteractives.BAD_TARGET_LINE)
	p["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": changed, "ignored": ""}


## The display name for one map, including the server-owned interior room.
func _map_display_name(map_id: String) -> String:
	if town_actions != null and town_actions.is_interior_map(map_id):
		return town_actions.interior_name
	if areas != null:
		return areas.display_name(map_id)
	return map_id


## True when the payload has only the allowed keys.
func _town_payload_allowed(payload: Dictionary, allowed: Array) -> bool:
	for raw_key: Variant in payload:
		if not allowed.has(String(raw_key)):
			return false
	return true


func _town_on_map(name: String, map_id: String) -> bool:
	return _map_of_player(name) == map_id


func _town_gap_to(player: Dictionary, entry: Dictionary) -> int:
	var here := Vector2i(int(player.get("x", 0)), int(player.get("y", 0)))
	var there := Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
	return WorldTownActions.candidate_gap(here, there)


## The busy line for the 3D town actions. Standing near the bank does not
## count as busy here, because the square marker well and the townsperson are
## near the bank tile. Chapter open, a trade offer and work still refuse.
func _town_action_busy_line(name: String) -> String:
	var p: Dictionary = players.get(name, {})
	if bool(p.get("page", false)):
		return "the chapter is open"
	if trade != null and not trade.offer_id_for(name).is_empty():
		return CREATURE_TRADING_LINE
	var last := WorldWork.last_of(p.get("work", {}))
	if (
		bool(p.get("working", false))
		or (last >= 0.0 and now_time - last < _work_cooldown_seconds())
	):
		return CREATURE_WORKING_LINE
	return ""


## Talk to the townsperson near the square. The server picks the line from
## the data by the person name and the time of day.
func _town_talk(name: String, payload: Dictionary) -> Dictionary:
	if town_actions == null or not _town_payload_allowed(payload, []):
		return _no_change(name, WorldTownActions.SERVER_OWNS_LINE)
	if not _town_on_map(name, TOWN_MAP):
		return _no_change(name, WorldTownActions.WRONG_MAP_LINE)
	var p: Dictionary = players[name]
	var entry: Dictionary = town_actions.action_of_kind("talk")
	if entry.is_empty() or _town_gap_to(p, entry) > town_actions.radius:
		return _no_change(name, WorldTownActions.TOO_FAR_TALK_LINE)
	var busy := _town_action_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	var line: String = town_actions.line_for(int(env.total_minutes()) if env != null else 0)
	if line.is_empty():
		return _no_change(name, WorldTownActions.TOO_FAR_TALK_LINE)
	p["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": false, "ignored": ""}


## Drink at the well on the square marker. It restores a little health through
## the same party health table the rest and fight rules use, with the cooldown
## kept on the server for this character.
func _town_drink(name: String, payload: Dictionary) -> Dictionary:
	if town_actions == null or not _town_payload_allowed(payload, []):
		return _no_change(name, WorldTownActions.SERVER_OWNS_LINE)
	if not _town_on_map(name, TOWN_MAP):
		return _no_change(name, WorldTownActions.WRONG_MAP_LINE)
	var p: Dictionary = players[name]
	var entry: Dictionary = town_actions.action_of_kind("well")
	if entry.is_empty() or _town_gap_to(p, entry) > town_actions.radius:
		return _no_change(name, WorldTownActions.TOO_FAR_DRINK_LINE)
	var busy := _town_action_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	var full := _full_health(name)
	var health := _health_of(name)
	var item_id: String = training.waterskin_id if training != null else ""
	var charges: int = trade.count_item(name, item_id) if trade != null and not item_id.is_empty() else 0
	var room: bool = trade == null or trade.inventory_of(name).size() < WorldGround.MAX_HELD_ITEMS
	var can_fill: bool = training != null and not item_id.is_empty() and charges < int(training.waterskin_max_charges) and room
	if health >= full and not can_fill:
		return _no_change(name, WorldRest.FULL_HEALTH_LINE)
	var now: int = int(env.total_minutes()) if env != null else 0
	var last := int(p.get("well_drink_at", -1))
	if last >= 0 and now - last < town_actions.well_cooldown:
		return _no_change(name, WorldTownActions.WELL_WAIT_LINE)
	var amount := maxi(1, town_actions.well_health)
	var next := mini(full, health + amount)
	var role := String(p.get("role", ""))
	var health_table: Dictionary = party.get("health", {})
	health_table[role] = next
	party["health"] = health_table
	p["well_drink_at"] = now
	var line := ""
	if next > health:
		line = WorldTownActions.drink_line(next - health, next, full)
	else:
		line = "you drink at the well: health is already full"
	var filled := false
	if can_fill and trade != null:
		trade.add_items(name, [item_id])
		if not (party.get("items", []) as Array).has(item_id):
			(party["items"] as Array).append(item_id)
		filled = true
		var now_charges: int = trade.count_item(name, item_id)
		line += ", waterskin " + str(now_charges) + " of " + str(int(training.waterskin_max_charges)) + " charges"
	p["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": next != health or filled, "ignored": ""}


## Which day the training finds use. One day is 1440 game minutes, counted
## from the server clock; a new day allows each target to find its item again.
func _training_day() -> int:
	if env == null:
		return 0
	return int(floor(env.total_minutes() / 1440.0))


## The server owns the training rolls. Only a beat name and a target id are
## read; any other key, such as a client hit, harm, damage or roll, refuses.
func _training_strike(name: String, payload: Dictionary, beat_hint := "") -> Dictionary:
	if training == null or not _town_payload_allowed(payload, ["beat", "target"]):
		return _no_change(name, WorldTraining.SERVER_OWNS_LINE)
	if not _town_on_map(name, TOWN_MAP):
		return _no_change(name, WorldTraining.WRONG_MAP_LINE)
	var beat := beat_hint
	if payload.has("beat"):
		if typeof(payload["beat"]) != TYPE_STRING:
			return _no_change(name, WorldTraining.SERVER_OWNS_LINE)
		var asked := String(payload["beat"]).strip_edges().to_lower()
		if not WorldTraining.BEAT_IDS.has(asked):
			return _no_change(name, WorldTraining.BAD_BEAT_LINE)
		if beat.is_empty():
			beat = asked
		elif asked != beat:
			return _no_change(name, WorldTraining.SERVER_OWNS_LINE)
	if beat.is_empty():
		beat = "light"
	if not WorldTraining.BEAT_IDS.has(beat):
		return _no_change(name, WorldTraining.BAD_BEAT_LINE)
	var target_id := ""
	if payload.has("target"):
		if typeof(payload["target"]) != TYPE_STRING:
			return _no_change(name, WorldTraining.SERVER_OWNS_LINE)
		target_id = String(payload["target"]).strip_edges()
	var busy := _town_action_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	var p: Dictionary = players[name]
	var role := String(p["role"])
	var character := Method.character(party, role)
	var tile := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var result: Dictionary = training.strike(character, tile, beat, target_id, now_time, _training_day())
	if not bool(result.get("ok", false)):
		return _no_change(name, String(result.get("line", WorldTraining.NO_TARGET_LINE)))
	p["training_open_until"] = now_time + float(result.get("open_seconds", 0.0))
	var lines: Array = (result.get("lines", []) as Array).duplicate()
	for raw_find: Variant in result.get("found", []):
		var find: Dictionary = raw_find
		var item_id := String(find.get("item", ""))
		var count := maxi(1, int(find.get("count", 1)))
		var item_def: Dictionary = training.items.get(item_id, {})
		var item_list: Array = []
		for _i in count:
			item_list.append(item_id)
		var carry: String = trade.carry_refusal(name, item_list) if trade != null else ""
		if (
			carry.is_empty()
			and trade != null
			and trade.inventory_of(name).size() + count <= WorldGround.MAX_HELD_ITEMS
		):
			trade.add_items(name, item_list)
			if not (party.get("items", []) as Array).has(item_id):
				(party["items"] as Array).append(item_id)
			lines.append("You put " + String(item_def.get("name", item_id)) + " x" + str(count) + " in your inventory.")
		else:
			lines.append("You find " + String(item_def.get("name", item_id)) + " but your inventory is full.")
	var log: Array = p.get("training_log", []) if typeof(p.get("training_log", [])) == TYPE_ARRAY else []
	for raw_line: Variant in lines:
		var text := String(raw_line)
		if text.is_empty():
			continue
		log.append(text)
		while log.size() > WorldTraining.COMBAT_LOG_LINES:
			log.pop_front()
		Rules.add_log(party, text)
	p["training_log"] = log
	var last_line := String(lines[-1]) if not lines.is_empty() else ""
	p["line"] = last_line
	var out := view(name)
	if not last_line.is_empty():
		out["line"] = last_line
	return {"view": out, "changed": true, "ignored": ""}


## Drinks one waterskin charge. Each copy of the waterskin item is one charge.
## It restores the same small health as the well and changes nothing when the
## player is already at full health or carries no waterskin.
func _use_waterskin(name: String, payload: Dictionary) -> Dictionary:
	if training == null or not _town_payload_allowed(payload, ["item"]):
		return _no_change(name, WorldTraining.SERVER_OWNS_LINE)
	if payload.has("item") and String(payload["item"]) != training.waterskin_id:
		return _no_change(name, WorldTraining.NO_ITEM_LINE)
	if not players.has(name):
		return _no_change(name, "unknown player")
	if trade == null or trade.count_item(name, training.waterskin_id) <= 0:
		return _no_change(name, WorldTraining.NO_ITEM_LINE)
	var busy := _town_action_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	var full := _full_health(name)
	var health := _health_of(name)
	if health >= full:
		return _no_change(name, WorldRest.FULL_HEALTH_LINE)
	var role := String(players[name]["role"])
	var next := mini(full, health + maxi(1, training.waterskin_health))
	var health_table: Dictionary = party.get("health", {})
	health_table[role] = next
	party["health"] = health_table
	trade.remove_items(name, [training.waterskin_id])
	var left: int = trade.count_item(name, training.waterskin_id)
	if left <= 0 and (party.get("items", []) as Array).has(training.waterskin_id):
		(party["items"] as Array).erase(training.waterskin_id)
	var line := (
		"you drink from the waterskin: health +"
		+ str(next - health)
		+ ", now "
		+ str(next)
		+ " of "
		+ str(full)
		+ ", "
		+ str(left)
		+ " charges left"
	)
	players[name]["line"] = line
	Rules.add_log(party, line)
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": true, "ignored": ""}


## Read the town sign. The plain line names the town and the square marker.
func _town_read_sign(name: String, payload: Dictionary) -> Dictionary:
	if town_actions == null or not _town_payload_allowed(payload, []):
		return _no_change(name, WorldTownActions.SERVER_OWNS_LINE)
	if not _town_on_map(name, TOWN_MAP):
		return _no_change(name, WorldTownActions.WRONG_MAP_LINE)
	var p: Dictionary = players[name]
	var entry: Dictionary = town_actions.action_of_kind("sign")
	if entry.is_empty() or _town_gap_to(p, entry) > town_actions.radius:
		return _no_change(name, WorldTownActions.TOO_FAR_SIGN_LINE)
	var busy := _town_action_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	var town_map = _map_of(TOWN_MAP)
	var mark := Vector2i(-1, -1)
	if town_map != null:
		mark = town_map.mark
	var town_name: String = areas.display_name(TOWN_MAP) if areas != null else TOWN_MAP
	var line: String = town_actions.sign_line(town_name, mark)
	p["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": false, "ignored": ""}


## The first walkable street tile next to a town door, for the way back out.
func _street_tile_beside_door(door: Vector2i, name: String) -> Vector2i:
	var town_map = _map_of(TOWN_MAP)
	if town_map == null:
		return Vector2i(-1, -1)
	var blocked := _blocked_tiles(TOWN_MAP, name)
	for step: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		var tile := door + step
		if town_map.walkable(tile.x, tile.y) and not blocked.has(tile):
			return tile
	return Vector2i(-1, -1)


## Enter the building through a door on the town map. The server moves the
## player into the interior room and keeps the street tile for the door out.
func _town_enter(name: String, payload: Dictionary) -> Dictionary:
	if town_actions == null or not _town_payload_allowed(payload, ["door", "id"]):
		return _no_change(name, WorldTownActions.SERVER_OWNS_LINE)
	if not _town_on_map(name, TOWN_MAP):
		return _no_change(name, WorldTownActions.WRONG_MAP_LINE)
	var p: Dictionary = players[name]
	var busy := _town_action_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	var wanted := ""
	for key: String in ["door", "id"]:
		if payload.has(key):
			if typeof(payload.get(key, null)) != TYPE_STRING:
				return _no_change(name, WorldTownActions.SERVER_OWNS_LINE)
			wanted = String(payload.get(key, "")).strip_edges()
	if not wanted.is_empty():
		var picked: Dictionary = town_actions.entry_of(wanted)
		if picked.is_empty() or String(picked.get("kind", "")) != "door":
			return _no_change(name, WorldTownActions.TOO_FAR_DOOR_LINE)
		if _town_gap_to(p, picked) > town_actions.radius:
			return _no_change(name, WorldTownActions.TOO_FAR_DOOR_LINE)
	else:
		var best := 9999
		var found := false
		for raw: Variant in town_actions.actions_of_kind("door"):
			var gap := _town_gap_to(p, raw)
			if gap <= town_actions.radius and gap < best:
				best = gap
				found = true
		if not found:
			return _no_change(name, WorldTownActions.TOO_FAR_DOOR_LINE)
	var door_tile := Vector2i(int(p.get("x", -1)), int(p.get("y", -1)))
	# Find the door the player used, so the way back lands beside that door.
	for raw: Variant in town_actions.actions_of_kind("door"):
		var entry: Dictionary = raw
		if wanted.is_empty() or String(entry.get("id", "")) == wanted:
			if _town_gap_to(p, entry) <= town_actions.radius:
				door_tile = Vector2i(int(entry.get("x", 0)), int(entry.get("y", 0)))
				if not wanted.is_empty():
					break
	var street := _street_tile_beside_door(door_tile, name)
	if street.x < 0:
		var safe := _safe_place(name)
		street = Vector2i(int(safe.get("x", 0)), int(safe.get("y", 0)))
	p["interior_return"] = {"x": street.x, "y": street.y}
	p["map"] = WorldTownActions.INTERIOR_MAP_ID
	p["x"] = town_actions.interior_enter.x
	p["y"] = town_actions.interior_enter.y
	p["path"] = []
	p["resting"] = false
	p["line"] = WorldTownActions.ENTER_LINE
	var out := view(name)
	out["line"] = WorldTownActions.ENTER_LINE
	return {"view": out, "changed": true, "ignored": ""}


## Use the door back out of the interior room. The server returns the player
## to the street tile beside the door that was used.
func _town_leave(name: String, payload: Dictionary) -> Dictionary:
	if town_actions == null or not _town_payload_allowed(payload, []):
		return _no_change(name, WorldTownActions.SERVER_OWNS_LINE)
	if not _town_on_map(name, WorldTownActions.INTERIOR_MAP_ID):
		return _no_change(name, WorldTownActions.WRONG_MAP_LINE)
	var p: Dictionary = players[name]
	var busy := _town_action_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	if WorldTownActions.candidate_gap(here, town_actions.interior_door) > town_actions.radius:
		return _no_change(name, WorldTownActions.TOO_FAR_EXIT_LINE)
	var town_map = _map_of(TOWN_MAP)
	var street := Vector2i(-1, -1)
	if typeof(p.get("interior_return", null)) == TYPE_DICTIONARY:
		var back: Dictionary = p.get("interior_return", {})
		var tile := Vector2i(int(back.get("x", -1)), int(back.get("y", -1)))
		if town_map != null and town_map.walkable(tile.x, tile.y):
			street = tile
	if street.x < 0:
		var safe := _safe_place(name)
		street = Vector2i(int(safe.get("x", 0)), int(safe.get("y", 0)))
	p["map"] = TOWN_MAP
	p["x"] = street.x
	p["y"] = street.y
	p["path"] = []
	p["resting"] = false
	p["line"] = WorldTownActions.LEAVE_LINE
	_remember_safe_town(name, street)
	var out := view(name)
	out["line"] = WorldTownActions.LEAVE_LINE
	return {"view": out, "changed": true, "ignored": ""}


## Reduces the event-owned share left on a tile after a character takes from
## a ground pile, so event cleanup never removes a player's own dropped items.
func _note_event_ground_taken(map_id: String, tile: Vector2i, item_id: String, amount: int) -> void:
	if amount <= 0:
		return
	var remaining := amount
	for key: Variant in _event_ground:
		if remaining <= 0:
			break
		var node: Dictionary = _event_ground[key]
		if int(node.get("x", -1)) != tile.x or int(node.get("y", -1)) != tile.y or String(node.get("item", "")) != item_id:
			continue
		if String(node.get("map", TOWN_MAP)) != map_id:
			continue
		var left := int(node.get("left", 0))
		var used := mini(left, remaining)
		node["left"] = left - used
		remaining -= used


## The work tile, in one place for tests and server data.
func work_tile() -> Vector2i:
	return WorldWork.WORK_TILE


## One work act at the work spot. The server picks the existing repair skill,
## checks the short server-clock wait, uses the shared skill cap and records
## one skill use through the same rule chapters and fights use. Over the cap
## the act still takes its wait, adds no use, and takes nothing away. The plain
## answer uses the existing view line, so work needs no new field.
func _work(name: String) -> Dictionary:
	if not _at_work(name):
		return _no_change(name, WorldWork.NO_WORK_LINE)
	if people != null and env != null and not people.work_open(env.total_minutes()):
		return _no_change(name, WorldRoutine.WORK_CLOSED_LINE)
	var p: Dictionary = players[name]
	var last := WorldWork.last_of(p.get("work", {}))
	if last >= 0.0 and now_time - last < _work_cooldown_seconds():
		return _no_change(name, WorldWork.TOO_SOON_LINE)
	var role := String(p["role"])
	var character := Method.character(party, role)
	var cap := Caps.state_of(character)
	var line := ""
	if not Caps.try_use(cap, now_time):
		character[Caps.FIELD] = cap
		line = Caps.CAP_LINE
	else:
		character[Caps.FIELD] = cap
		var skill_name := String(skills.get(WorldWork.SKILL_ID, {}).get("name", WorldWork.SKILL_ID))
		if Skills.use_one(character, skills, WorldWork.SKILL_ID):
			Rules.add_log(
				party,
				(
					skill_name
					+ " is now level "
					+ str(Skills.level_of(character, WorldWork.SKILL_ID, skills))
					+ "."
				)
			)
		var worked_tier: Dictionary = Tiers.practice(
			character, WorldWork.SKILL_ID, {"action_tier": 1}
		)
		var worked_proof: Dictionary = Tiers.note_proof(
			character, WorldWork.SKILL_ID, "work_done", {"action_tier": 1}
		)
		for tier_result: Dictionary in [worked_tier, worked_proof]:
			var tier_line := String(tier_result.get("line", ""))
			if not tier_line.is_empty():
				Rules.add_log(party, tier_line)
		line = WorldWork.work_line(skill_name)
	p["work"] = WorldWork.with_last(now_time)
	p["line"] = line
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": true, "ignored": ""}


## Drops `count` held copies of one item on the player's own tile. Banked items
## are never held, so they can never drop. The tile merges the same item into
## one pile and keeps other items as separate piles, up to MAX_PILES_PER_TILE.
## Returns the change and closes any open trade with the inventory notice.
func _drop_item(name: String, payload: Dictionary) -> Dictionary:
	var count := _bank_count(payload)
	if count <= 0:
		return _no_change(name, WorldGround.NOT_NUMBER_LINE)
	var item_id := _bank_item(payload)
	if item_id.is_empty() or trade.count_item(name, item_id) < count:
		return _no_change(name, WorldGround.NO_ITEM_LINE)
	var p: Dictionary = players[name]
	var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var map_id := _map_of_player(name)
	if not ground.can_add(here, item_id, map_id):
		return _no_change(name, WorldGround.TILE_FULL_LINE)
	var moving: Array = []
	for i in count:
		moving.append(item_id)
	trade.remove_items(name, moving)
	if trade.count_item(name, item_id) <= 0 and (party.get("items", []) as Array).has(item_id):
		(party["items"] as Array).erase(item_id)
	ground.add_items(here, item_id, count, map_id)
	Rules.add_log(party, name + " dropped " + item_id + " x" + str(count) + ".")
	p["line"] = WorldGround.drop_line(item_id, count)
	var deliver := _cancel_trade_for_player(name, WorldTrade.INVENTORY_LINE, false)
	var out := view(name)
	out["line"] = String(p["line"])
	if deliver.has(name):
		out["trade"] = {}
		out["trade_line"] = WorldTrade.INVENTORY_LINE
	return {"view": out, "changed": true, "ignored": "", "deliver": deliver}


## Takes up to `count` copies of one item from a pile on the player's own tile
## into held inventory. Same tile only, not reach. A missing item says nothing
## here to take; taking over the held count limit says no room and moves nothing.
## Returns the change and closes any open trade with the inventory notice.
func _take_ground(name: String, payload: Dictionary) -> Dictionary:
	var count := _bank_count(payload)
	if count <= 0:
		return _no_change(name, WorldGround.NOT_NUMBER_LINE)
	var item_id := _bank_item(payload)
	var p: Dictionary = players[name]
	var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var map_id := _map_of_player(name)
	var have: int = int(ground.count_at(here, item_id, map_id)) if not item_id.is_empty() else 0
	if have <= 0:
		return _no_change(name, WorldGround.NOTHING_LINE)
	var amount := mini(count, have)
	var moving: Array = []
	for i in amount:
		moving.append(item_id)
	var carry: String = trade.carry_refusal(name, moving)
	if not carry.is_empty():
		return _no_change(name, carry)
	if trade.inventory_of(name).size() + amount > WorldGround.MAX_HELD_ITEMS:
		return _no_change(name, WorldGround.NO_ROOM_LINE)
	ground.remove_items(here, item_id, amount, map_id)
	_note_event_ground_taken(map_id, here, item_id, amount)
	trade.add_items(name, moving)
	if not (party.get("items", []) as Array).has(item_id):
		(party["items"] as Array).append(item_id)
	Rules.add_log(party, name + " took " + item_id + " x" + str(amount) + ".")
	p["line"] = WorldGround.take_line(item_id, amount)
	var deliver := _cancel_trade_for_player(name, WorldTrade.INVENTORY_LINE, false)
	var out := view(name)
	out["line"] = String(p["line"])
	if deliver.has(name):
		out["trade"] = {}
		out["trade_line"] = WorldTrade.INVENTORY_LINE
	return {"view": out, "changed": true, "ignored": "", "deliver": deliver}


func _players_at(viewer := "") -> Array:
	var out: Array = []
	var viewer_map := _map_of_player(viewer) if not viewer.is_empty() else ""
	for name: String in order:
		var p: Dictionary = players[name]
		if not bool(p.get("online", false)):
			continue
		if not viewer_map.is_empty() and _map_of_player(name) != viewer_map:
			continue
		var here := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
		var here_map = _map_of(_map_of_player(name))
		(
			out
			. append(
				{
					"name": name,
					"role": String(p.get("role", "")),
					"x": here.x,
					"y": here.y,
					"now": here_map != null and here == here_map.mark,
				}
			)
		)
	return out


## The gate tile of one map, or (-1, -1) when it has none.
func gate_of(map_id: String) -> Vector2i:
	var m = _map_of(map_id)
	return m.gate if m != null else Vector2i(-1, -1)


func town_gate() -> Vector2i:
	return gate_of(TOWN_MAP)


func wild_gate() -> Vector2i:
	return gate_of(WILD_MAP)


## True when the map id is a loaded wild area that allows creatures.
func _is_wild_map(map_id: String) -> bool:
	if areas == null or areas.area(map_id).is_empty():
		return false
	return not bool(areas.is_safe(map_id))


## Plain view entries for every exit on one map, with where each exit leads.
func _exits_view(map_id: String) -> Array:
	var out: Array = []
	if areas == null:
		return out
	for raw_exit: Variant in areas.exits_of(map_id):
		var exit: Dictionary = raw_exit
		var to_id := String(exit.get("to", ""))
		out.append(
			{
				"x": int(exit.get("x", 0)),
				"y": int(exit.get("y", 0)),
				"to": to_id,
				"to_name": areas.display_name(to_id),
			}
		)
	return out


## Tiles blocked for every mover from fixed world state: closed interactive
## doors or gates and door tiles of places closed by their opening hours.
func _fixed_blocked_tiles(map_id: String) -> Dictionary:
	var blocked: Dictionary = {}
	if interactives != null:
		for raw_entry: Variant in interactives.entries:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			if String(entry.get("map", "")) != map_id:
				continue
			var kind := String(entry.get("kind", ""))
			if kind != "door" and kind != "gate":
				continue
			var effect: Dictionary = entry.get("effect", {})
			if not ["open_close", "open", "close"].has(String(effect.get("kind", ""))):
				continue
			var entry_id := String(entry.get("id", ""))
			if not interactives.is_open(entry_id):
				blocked[Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))] = true
	if people != null and map_id == TOWN_MAP and env != null:
		var closed_doors: Dictionary = people.closed_door_tiles(env.total_minutes())
		for tile: Variant in closed_doors:
			blocked[tile] = true
	return blocked


## Tiles a walking player cannot enter on one map: people, other online
## players, and closed doors or gates from interactives.json or opening hours.
func _blocked_tiles(map_id: String, except_name: String, except_person := "") -> Dictionary:
	var blocked: Dictionary = _fixed_blocked_tiles(map_id)
	if people != null and map_id == TOWN_MAP:
		for entry: Dictionary in people.state():
			if not except_person.is_empty() and String(entry.get("id", "")) == except_person:
				continue
			blocked[Vector2i(int(entry.get("x", -1)), int(entry.get("y", -1)))] = true
	for other: String in players:
		if other == except_name:
			continue
		if not bool(players[other].get("online", false)):
			continue
		if _map_of_player(other) != map_id:
			continue
		blocked[Vector2i(int(players[other].get("x", -1)), int(players[other].get("y", -1)))] = true
	return blocked


## Blocked set for one walking townsperson: other people, online players and
## the same closed doors or gates and closed place doors players use.
func _blocked_for_person(person_id: String) -> Dictionary:
	return _blocked_tiles(TOWN_MAP, "", person_id)


## True when one person or another online player already stands on a tile.
func _tile_occupied(map_id: String, tile: Vector2i, except_name: String) -> bool:
	if people != null and map_id == TOWN_MAP:
		for entry: Dictionary in people.state():
			if int(entry.get("x", -1)) == tile.x and int(entry.get("y", -1)) == tile.y:
				return true
	for other: String in players:
		if other == except_name:
			continue
		if not bool(players[other].get("online", false)):
			continue
		if _map_of_player(other) != map_id:
			continue
		if int(players[other].get("x", -1)) == tile.x and int(players[other].get("y", -1)) == tile.y:
			return true
	return false


## The plain line for one exit move.
func _exit_line(from_id: String, to_id: String) -> String:
	if from_id == TOWN_MAP and to_id == WILD_MAP:
		return GATE_OUT_LINE
	if from_id == WILD_MAP and to_id == TOWN_MAP:
		return GATE_IN_LINE
	return EXIT_LINE_PREFIX + areas.display_name(to_id)


## Moves one player through an exit to the matching return exit in the next
## area. A blocked, void, out-of-bounds or occupied tile refuses the move.
func _travel_exit(name: String, from_id: String, exit: Dictionary) -> bool:
	if areas == null or not players.has(name):
		return false
	var to_id := String(exit.get("to", ""))
	if areas.area(to_id).is_empty():
		return false
	var back: Dictionary = areas.return_exit(to_id, from_id)
	if back.is_empty():
		return false
	var dest = _map_of(to_id)
	if dest == null:
		return false
	var tile := Vector2i(int(back.get("x", -1)), int(back.get("y", -1)))
	if tile.x < 0 or tile.y < 0 or tile.x >= int(dest.width) or tile.y >= int(dest.height):
		return false
	if dest.tile_at(tile.x, tile.y) == "void" or not dest.walkable(tile.x, tile.y):
		return false
	if _blocked_tiles(to_id, name).has(tile):
		return false
	if _in_fight(name):
		if _in_party_fight(name):
			_party_drop_member(name)
		else:
			_end_fight_state(name, _fight_left_line(name, "walked away"))
	var p: Dictionary = players[name]
	p["map"] = to_id
	p["x"] = tile.x
	p["y"] = tile.y
	p["path"] = []
	p["line"] = _exit_line(from_id, to_id)
	if to_id == TOWN_MAP:
		_remember_safe_town(name, tile)
	return true


## Uses the exit tile the player stands on. Plain action for a safe move.
func _use_exit(name: String, payload: Dictionary) -> Dictionary:
	if not players.has(name):
		return _no_change(name, "unknown player")
	if not payload.is_empty():
		return _no_change(name, SERVER_OWNS_AREAS)
	var p: Dictionary = players[name]
	var map_id := _map_of_player(name)
	var here := Vector2i(int(p.get("x", -1)), int(p.get("y", -1)))
	var exit: Dictionary = areas.exit_at(map_id, here) if areas != null else {}
	if exit.is_empty():
		return _no_change(name, NO_EXIT_LINE)
	if not _travel_exit(name, map_id, exit):
		p["path"] = []
		p["line"] = EXIT_BLOCKED_LINE
		var out := view(name)
		out["line"] = EXIT_BLOCKED_LINE
		return {"view": out, "changed": true, "ignored": EXIT_BLOCKED_LINE}
	var out := view(name)
	out["line"] = String(p.get("line", ""))
	return {"view": out, "changed": true, "ignored": ""}


## The map id a player is on. Old state or unknown ids read as town.
func _map_of_player(name: String) -> String:
	var map_id := String(players.get(name, {}).get("map", TOWN_MAP))
	if maps.has(map_id):
		return map_id
	return TOWN_MAP


func _map_of(map_id: String):
	if maps.has(map_id):
		return maps[map_id]
	return null


## The last safe town tile for a new or returning character.
func _safe_after_place(map_id: String, tile: Vector2i) -> Dictionary:
	if map_id == TOWN_MAP:
		return {"map": TOWN_MAP, "x": tile.x, "y": tile.y}
	return _default_safe_tile()


func _default_safe_tile() -> Dictionary:
	var town_map = _map_of(TOWN_MAP)
	if town_map != null and town_map.gate.x >= 0 and town_map.walkable(town_map.gate.x, town_map.gate.y):
		return {"map": TOWN_MAP, "x": town_map.gate.x, "y": town_map.gate.y}
	var start := _start_tile()
	return {"map": TOWN_MAP, "x": start.x, "y": start.y}


func _remember_safe_town(name: String, tile: Vector2i) -> void:
	if not players.has(name) or _map_of_player(name) != TOWN_MAP:
		return
	var town_map = _map_of(TOWN_MAP)
	if town_map == null or not town_map.walkable(tile.x, tile.y):
		return
	players[name]["safe"] = {"map": TOWN_MAP, "x": tile.x, "y": tile.y}


func _safe_place(name: String) -> Dictionary:
	var p: Dictionary = players.get(name, {})
	var safe: Variant = p.get("safe", {})
	if typeof(safe) == TYPE_DICTIONARY:
		var data: Dictionary = safe
		var map_id := String(data.get("map", TOWN_MAP))
		var m = _map_of(map_id)
		var tile := Vector2i(int(data.get("x", -1)), int(data.get("y", -1)))
		if m != null and tile.x >= 0 and tile.y >= 0 and m.walkable(tile.x, tile.y):
			return {"map": map_id, "x": tile.x, "y": tile.y}
	return _default_safe_tile()


## The saved map and tile when both are valid, otherwise the town fallback.
func _saved_place(doc: Dictionary, fallback: Vector2i) -> Dictionary:
	var map_id := String(doc.get("map", TOWN_MAP))
	if map_id.is_empty():
		map_id = TOWN_MAP
	var saved_tile := _tile_of(doc.get("tile", {}))
	if saved_tile.x < 0 and doc.has("x") and doc.has("y"):
		saved_tile = Vector2i(int(doc.get("x", -1)), int(doc.get("y", -1)))
	var m = _map_of(map_id)
	if m != null and saved_tile.x >= 0 and m.walkable(saved_tile.x, saved_tile.y):
		return {"map": map_id, "tile": saved_tile}
	return {"map": TOWN_MAP, "tile": fallback}


func _start_tile() -> Vector2i:
	var index := players.size() % START_TILES.size()
	var here_map := String(map.name) if map != null else TOWN_MAP
	var blocked := _blocked_tiles(here_map, "")
	for step in START_TILES.size():
		var tile: Vector2i = START_TILES[(index + step) % START_TILES.size()]
		if map == null or (map.walkable(tile.x, tile.y) and not blocked.has(tile)):
			return tile
	for step in START_TILES.size():
		var tile: Vector2i = START_TILES[(index + step) % START_TILES.size()]
		if map != null and map.walkable(tile.x, tile.y):
			return tile
	return Vector2i(0, 0)


func _strict_tile_of(data: Variant) -> Vector2i:
	if typeof(data) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var d: Dictionary = data
	if not d.has("x") or not d.has("y"):
		return Vector2i(-1, -1)
	var x := _strict_whole(d["x"])
	var y := _strict_whole(d["y"])
	if x < 0 or y < 0:
		return Vector2i(-1, -1)
	return Vector2i(x, y)


func _strict_whole(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT:
		return int(raw) if int(raw) >= 0 and int(raw) <= 1000000 else -1
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		if not is_finite(value) or value != floorf(value) or value < 0.0 or value > 1000000.0:
			return -1
		return int(value)
	return -1


func _tile_of(data) -> Vector2i:
	if typeof(data) != TYPE_DICTIONARY:
		return Vector2i(-1, -1)
	var d: Dictionary = data
	if not d.has("x") or not d.has("y"):
		return Vector2i(-1, -1)
	return Vector2i(int(d["x"]), int(d["y"]))


func _tiles_json(list) -> Array:
	var out: Array = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for tile in list:
		if typeof(tile) == TYPE_VECTOR2I:
			out.append({"x": (tile as Vector2i).x, "y": (tile as Vector2i).y})
		else:
			out.append(_tile_of(tile))
	return out


func current_beat() -> Dictionary:
	return beats.get(beat_id, {})


## Cleans one plain identifier or message with the talk cleaner. Used for
## names, trade targets and trade item strings so unsafe text never gets in.
func _clean_plain(raw: String) -> String:
	if talk != null:
		return talk.clean_text(raw)
	return raw.strip_edges()


## The discovery ids a weapon design may require: every wild creature kind and
## every interactive discover effect. The weapons data is checked against it.
func _weapon_known_discoveries() -> Array:
	var out: Array = []
	if creatures != null:
		for raw: Variant in creatures.plain_kinds():
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var kind_id := String((raw as Dictionary).get("id", ""))
			if not kind_id.is_empty() and not out.has(kind_id):
				out.append(kind_id)
	if interactives != null:
		for raw: Variant in interactives.entries:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var effect: Variant = (raw as Dictionary).get("effect", {})
			if typeof(effect) != TYPE_DICTIONARY:
				continue
			if String((effect as Dictionary).get("kind", "")) != "discover":
				continue
			var did := String((effect as Dictionary).get("discovery", ""))
			if not did.is_empty() and not out.has(did):
				out.append(did)
	return out


## Puts saved weapon state back on the seated character. The party save already
## carries it; the top-level field covers a saved character that joins a live
## party under a fresh seat.
func _restore_weapon_state(doc: Dictionary, role: String) -> void:
	if weapons == null or role.is_empty():
		return
	var character := Method.character(party, role)
	var saved: Variant = doc.get("weapons", null)
	if typeof(saved) == TYPE_DICTIONARY and not (saved as Dictionary).is_empty():
		var current: Variant = character.get(WorldWeapons.STATE_FIELD, null)
		if typeof(current) != TYPE_DICTIONARY or (current as Dictionary).is_empty():
			character[WorldWeapons.STATE_FIELD] = (saved as Dictionary).duplicate(true)
	elif typeof(character.get(WorldWeapons.STATE_FIELD, null)) != TYPE_DICTIONARY:
		var saved_party: Variant = doc.get("party", {})
		if typeof(saved_party) == TYPE_DICTIONARY:
			var chars: Variant = (saved_party as Dictionary).get("characters", {})
			if typeof(chars) == TYPE_DICTIONARY:
				var saved_role := String(doc.get("role", role))
				var saved_char: Variant = (chars as Dictionary).get(saved_role, {})
				if typeof(saved_char) == TYPE_DICTIONARY:
					var raw_weapons: Variant = (saved_char as Dictionary).get(WorldWeapons.STATE_FIELD, null)
					if typeof(raw_weapons) == TYPE_DICTIONARY:
						character[WorldWeapons.STATE_FIELD] = (raw_weapons as Dictionary).duplicate(true)
	weapons.ensure_state(character)


## Puts saved part-weapon state back on the seated character, like the older
## weapon state.
func _restore_part_weapon_state(doc: Dictionary, role: String) -> void:
	if part_weapons == null or role.is_empty():
		return
	var character := Method.character(party, role)
	var saved: Variant = doc.get("part_weapons", null)
	if typeof(saved) == TYPE_DICTIONARY and not (saved as Dictionary).is_empty():
		var current: Variant = character.get(WorldWeaponParts.STATE_FIELD, null)
		if typeof(current) != TYPE_DICTIONARY or (current as Dictionary).is_empty():
			character[WorldWeaponParts.STATE_FIELD] = (saved as Dictionary).duplicate(true)
	elif typeof(character.get(WorldWeaponParts.STATE_FIELD, null)) != TYPE_DICTIONARY:
		var saved_party: Variant = doc.get("party", {})
		if typeof(saved_party) == TYPE_DICTIONARY:
			var chars: Variant = (saved_party as Dictionary).get("characters", {})
			if typeof(chars) == TYPE_DICTIONARY:
				var saved_role := String(doc.get("role", role))
				var saved_char: Variant = (chars as Dictionary).get(saved_role, {})
				if typeof(saved_char) == TYPE_DICTIONARY:
					var raw_parts: Variant = (saved_char as Dictionary).get(WorldWeaponParts.STATE_FIELD, null)
					if typeof(raw_parts) == TYPE_DICTIONARY:
						character[WorldWeaponParts.STATE_FIELD] = (raw_parts as Dictionary).duplicate(true)
	part_weapons.ensure_state(character)


## The part-weapon view for one player, like the older weapon view.
func _part_weapons(name: String) -> Dictionary:
	var out := view(name)
	var facts: Dictionary = out.get("part_weapons", {})
	var text := String(facts.get("text", ""))
	players[name]["line"] = text
	out["line"] = text
	return {"view": out, "changed": false, "ignored": ""}


## One server entrance for part weapon make, enhance and harden. The forge
## rules refuse work away from the forge, in a fight or while busy.
func _part_weapon_action(name: String, payload: Dictionary, kind: String) -> Dictionary:
	if part_weapons == null:
		return _no_change(name, "the server owns the weapon rolls")
	var refusal := _weapon_forge_refusal(name)
	if not refusal.is_empty():
		return _no_change(name, refusal)
	var role := String(players[name].get("role", ""))
	var character := Method.character(party, role)
	var result: Dictionary = {}
	match kind:
		"make":
			result = part_weapons.make_weapon(character, payload, now_time)
		"enhance":
			result = part_weapons.enhance_weapon(character, payload, now_time)
		"harden":
			result = part_weapons.harden_weapon(character, payload, now_time)
		_:
			return _no_change(name, "no such weapon action")
	var line := String(result.get("line", ""))
	var changed := bool(result.get("changed", false))
	players[name]["line"] = line
	if bool(result.get("ok", false)) or changed:
		Rules.add_log(party, line)
	var out := view(name)
	out["line"] = line
	result["view"] = out
	result["changed"] = changed
	if not changed:
		result["ignored"] = line if bool(result.get("refused", false)) or not bool(result.get("ok", false)) else ""
	else:
		result["ignored"] = ""
	if changed and bool(result.get("ok", false)):
		_write_grant(name, ["part weapon " + String(result.get("id", "")) + " " + kind], "part weapon " + kind)
	return result


## The refusal line for forge work: the right map, forge reach and no busy
## state. Empty means the forge may be used.
func _weapon_forge_refusal(name: String) -> String:
	if weapons == null:
		return WorldWeapons.SERVER_OWNS_LINE
	if _in_fight(name):
		return "the fight is open"
	var busy := _town_action_busy_line(name)
	if not busy.is_empty():
		return busy
	var map_id := _map_of_player(name)
	if map_id != weapons.forge_map:
		return WorldWeapons.WRONG_FORGE_MAP_LINE
	var p: Dictionary = players[name]
	var tile := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	if not weapons.at_forge(map_id, tile):
		return WorldWeapons.TOO_FAR_FORGE_LINE
	return ""


func set_weapon_seed(value: int) -> void:
	if weapons != null:
		weapons.set_seed(value)
	if part_weapons != null:
		part_weapons.set_seed(value)


func set_part_weapon_seed(value: int) -> void:
	if part_weapons != null:
		part_weapons.set_seed(value)


## Roles with at least one online player right now.
func _online_roles() -> Dictionary:
	var out: Dictionary = {}
	for pname: String in players:
		var p: Dictionary = players[pname]
		if not bool(p.get("online", true)):
			continue
		var role := String(p.get("role", ""))
		if not role.is_empty():
			out[role] = true
	return out


## The server-owned map and tile of every online player, keyed by role, so the
## pet time-together rule never reads a client number.
func _pet_owner_places() -> Dictionary:
	var out: Dictionary = {}
	for pname: String in players:
		var p: Dictionary = players[pname]
		if not bool(p.get("online", true)):
			continue
		var role := String(p.get("role", ""))
		if role.is_empty():
			continue
		out[role] = {
			"map": _map_of_player(pname),
			"x": int(p.get("x", 0)),
			"y": int(p.get("y", 0)),
		}
	return out


func set_pet_seed(value: int) -> void:
	if pets != null:
		pets.set_seed(value)


## Puts saved pet state back on the seated character, like weapons.
func _restore_encounter_state(doc: Dictionary, role: String) -> void:
	if creatures == null or role.is_empty():
		return
	var character := Method.character(party, role)
	var saved: Variant = doc.get("creature_encounters", null)
	if typeof(saved) == TYPE_DICTIONARY and not (saved as Dictionary).is_empty():
		var current: Variant = character.get(WorldCreatures.STATE_FIELD, null)
		if typeof(current) != TYPE_DICTIONARY or (current as Dictionary).is_empty():
			character[WorldCreatures.STATE_FIELD] = (saved as Dictionary).duplicate(true)
	elif typeof(character.get(WorldCreatures.STATE_FIELD, null)) != TYPE_DICTIONARY:
		var saved_party: Variant = doc.get("party", {})
		if typeof(saved_party) == TYPE_DICTIONARY:
			var chars: Variant = (saved_party as Dictionary).get("characters", {})
			if typeof(chars) == TYPE_DICTIONARY:
				var saved_char: Variant = (chars as Dictionary).get(role, null)
				if typeof(saved_char) == TYPE_DICTIONARY:
					var raw_state: Variant = (saved_char as Dictionary).get(WorldCreatures.STATE_FIELD, null)
					if typeof(raw_state) == TYPE_DICTIONARY:
						character[WorldCreatures.STATE_FIELD] = (raw_state as Dictionary).duplicate(true)
	if character.has(WorldCreatures.STATE_FIELD):
		character[WorldCreatures.STATE_FIELD] = creatures.state_of(character)


func _restore_pet_state(doc: Dictionary, role: String) -> void:
	if pets == null or role.is_empty():
		return
	var character := Method.character(party, role)
	var saved: Variant = doc.get("pets", null)
	if typeof(saved) == TYPE_DICTIONARY and not (saved as Dictionary).is_empty():
		var current: Variant = character.get(WorldPets.STATE_FIELD, null)
		if typeof(current) != TYPE_DICTIONARY or (current as Dictionary).is_empty():
			character[WorldPets.STATE_FIELD] = (saved as Dictionary).duplicate(true)
	elif typeof(character.get(WorldPets.STATE_FIELD, null)) != TYPE_DICTIONARY:
		var saved_party: Variant = doc.get("party", {})
		if typeof(saved_party) == TYPE_DICTIONARY:
			var chars: Variant = (saved_party as Dictionary).get("characters", {})
			if typeof(chars) == TYPE_DICTIONARY:
				var saved_role := String(doc.get("role", role))
				var saved_char: Variant = (chars as Dictionary).get(saved_role, {})
				if typeof(saved_char) == TYPE_DICTIONARY:
					var raw_pets: Variant = (saved_char as Dictionary).get(WorldPets.STATE_FIELD, null)
					if typeof(raw_pets) == TYPE_DICTIONARY:
						character[WorldPets.STATE_FIELD] = (raw_pets as Dictionary).duplicate(true)
	pets.ensure_state(character)


## The pets view as the player's plain answer line. No roll happens here.
func _pets(name: String) -> Dictionary:
	if pets == null:
		return _no_change(name, "the server owns the pets")
	var out := view(name)
	var facts: Dictionary = out.get("pets", {})
	var text := String(facts.get("text", ""))
	players[name]["line"] = text
	out["line"] = text
	return {"view": out, "changed": false, "ignored": ""}


## One server entrance for every pet action: tame, capture a wild creature,
## catch another player's stray, call a pet back, feed a pet, hit a pet and
## spend time with a pet.
func _pet_action(name: String, payload: Dictionary, kind: String) -> Dictionary:
	if pets == null:
		return _no_change(name, "the server owns the pets")
	if _in_fight(name):
		return _no_change(name, "the fight is open")
	var p: Dictionary = players[name]
	var role := String(p.get("role", ""))
	var character := Method.character(party, role)
	var map_id := _map_of_player(name)
	var tile := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var pet_id := String(payload.get("pet", payload.get("pet_id", payload.get("id", ""))))
	var pet_a := String(payload.get("pet_a", payload.get("a", "")))
	var pet_b := String(payload.get("pet_b", payload.get("b", "")))
	var species_id := String(payload.get("species", payload.get("creature", "")))
	var approach := String(payload.get("approach", ""))
	var result: Dictionary = {}
	match kind:
		"tame":
			var familiar_id := String(payload.get("familiar", ""))
			if familiar_id.is_empty():
				familiar_id = pet_id
			result = pets.tame(character, map_id, tile, species_id, approach, now_time, name, role, {}, familiar_id)
		"capture":
			result = pets.capture_wild(character, map_id, tile, species_id, approach, now_time, name, role)
		"catch":
			result = pets.catch_stray(
				party, character, role, name, map_id, tile, pet_id, approach, now_time, _online_roles()
			)
		"call":
			result = pets.call_pet(character, pet_id, now_time, role)
		"time":
			result = pets.spend_time(character, pet_id, map_id, tile, now_time)
		"feed":
			result = pets.feed_pet(character, pet_id, map_id, tile, now_time)
		"hit":
			result = pets.hit_pet(character, pet_id, now_time)
		"pair":
			if hybrids == null:
				return _no_change(name, "the server owns the hybrids")
			result = hybrids.pair(
				character, name, role, map_id, tile, pet_a, pet_b, now_time, shop.wallet_of(name), shop
			)
		_:
			return _no_change(name, "no such pet action")
	var line := String(result.get("line", ""))
	var changed := bool(result.get("changed", false))
	if changed and pets != null and not pets.skill_id.is_empty():
		if Skills.use_one(character, skills, pets.skill_id):
			line = String(result.get("line", ""))
		var pet_tier: Dictionary = Tiers.practice(
			character, pets.skill_id, {"action_tier": 1}
		)
		var pet_proof: Dictionary = Tiers.note_proof(
			character, pets.skill_id, "pet_act", {"action_tier": 1}
		)
		for pet_result: Dictionary in [pet_tier, pet_proof]:
			var pet_line := String(pet_result.get("line", ""))
			if not pet_line.is_empty():
				Rules.add_log(party, pet_line)
	p["line"] = line
	if bool(result.get("ok", false)) or changed:
		Rules.add_log(party, line)
	var out := view(name)
	out["line"] = line
	result["view"] = out
	result["changed"] = changed
	if not changed:
		result["ignored"] = line if bool(result.get("refused", false)) or not bool(result.get("ok", false)) else ""
	else:
		result["ignored"] = ""
	if changed and kind == "catch" and bool(result.get("ok", false)):
		_write_grant(name, ["pet " + String(result.get("pet_id", "")) + " caught"], "pet catch")
	return result


func set_magic_seed(value: int) -> void:
	if magic != null:
		magic.set_seed(value)


## Puts saved magic state back on the seated character, like pets and weapons.
func _restore_magic_state(doc: Dictionary, role: String) -> void:
	if magic == null or role.is_empty():
		return
	var character := Method.character(party, role)
	var saved: Variant = doc.get("magic", null)
	if typeof(saved) == TYPE_DICTIONARY and not (saved as Dictionary).is_empty():
		var current: Variant = character.get(WorldMagic.STATE_FIELD, null)
		if typeof(current) != TYPE_DICTIONARY or (current as Dictionary).is_empty():
			character[WorldMagic.STATE_FIELD] = (saved as Dictionary).duplicate(true)
	elif typeof(character.get(WorldMagic.STATE_FIELD, null)) != TYPE_DICTIONARY:
		var saved_party: Variant = doc.get("party", {})
		if typeof(saved_party) == TYPE_DICTIONARY:
			var chars: Variant = (saved_party as Dictionary).get("characters", {})
			if typeof(chars) == TYPE_DICTIONARY:
				var saved_role := String(doc.get("role", role))
				var saved_char: Variant = (chars as Dictionary).get(saved_role, {})
				if typeof(saved_char) == TYPE_DICTIONARY:
					var raw_magic: Variant = (saved_char as Dictionary).get(WorldMagic.STATE_FIELD, null)
					if typeof(raw_magic) == TYPE_DICTIONARY:
						character[WorldMagic.STATE_FIELD] = (raw_magic as Dictionary).duplicate(true)
	magic.ensure_state(character)


## The magic view as the player's plain answer line. No roll happens here.
func _magic(name: String) -> Dictionary:
	if magic == null:
		return _no_change(name, "the server owns magic")
	var out := view(name)
	var facts: Dictionary = out.get("magic", {})
	var text := String(facts.get("text", ""))
	players[name]["line"] = text
	out["line"] = text
	return {"view": out, "changed": false, "ignored": ""}


## Read-only route for the caller's own four part knowledge values, the failed
## casts used today and the wait time left. Any payload asks for another
## character or another input, so the server refuses it and returns no other
## character's values.
func _magic_self(name: String, payload: Dictionary) -> Dictionary:
	if magic == null:
		return _no_change(name, "the server owns magic")
	if not payload.is_empty():
		return _no_change(name, magic._line("self_only"))
	return {"view": view(name), "changed": false, "ignored": ""}


## One server entrance for every magic action: use a hidden way, study, practise,
## prove understanding, learn a rank and cast a learned spell.
func _magic_action(name: String, payload: Dictionary, kind: String) -> Dictionary:
	if magic == null:
		return _no_change(name, "the server owns magic")
	if _in_fight(name):
		return _no_change(name, "the fight is open")
	var p: Dictionary = players[name]
	var role := String(p.get("role", ""))
	var character := Method.character(party, role)
	var map_id := _map_of_player(name)
	var tile := Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var minute_now: int = int(env.total_minutes()) % 1440 if env != null else 0
	var health := _health_of(name)
	var health_max := _full_health(name)
	var result: Dictionary = {}
	match kind:
		"way":
			result = magic.use_way(character, name, map_id, tile, payload, now_time, minute_now, health)
		"study":
			result = magic.study(character, name, map_id, tile, payload, now_time, minute_now, health)
		"practice":
			result = magic.practice(character, map_id, tile, payload, now_time, minute_now)
		"part":
			result = magic.gain_part(character, map_id, tile, payload, now_time, minute_now)
		"prove":
			result = magic.prove(character, name, map_id, tile, payload, now_time, minute_now, health)
		"learn":
			result = magic.learn(character, name, map_id, tile, payload, now_time, minute_now, health)
		"cast":
			result = magic.cast(party, character, role, name, map_id, tile, payload, now_time, health, health_max)
		_:
			return _no_change(name, "no such magic action")
	if kind == "cast" and bool(result.get("ok", false)):
		var positions: Dictionary = {}
		for raw_other: Variant in players:
			var other_name := String(raw_other)
			var other: Dictionary = players[other_name]
			var other_role := String(other.get("role", ""))
			if other_role.is_empty():
				continue
			positions[other_role] = {
				"map": _map_of_player(other_name),
				"x": int(other.get("x", 0)),
				"y": int(other.get("y", 0)),
			}
		var witnessed: Array = magic.witness_after_cast(
			party,
			role,
			map_id,
			tile,
			String(result.get("spell", "")),
			positions
		)
		if not witnessed.is_empty():
			result["witnessed"] = witnessed
			for raw_witness: Variant in witnessed:
				if typeof(raw_witness) == TYPE_DICTIONARY:
					for raw_line: Variant in (raw_witness as Dictionary).get("lines", []):
						Rules.add_log(party, String(raw_line))
	if result.has("health"):
		var health_table: Dictionary = party.get("health", {})
		health_table[role] = clampi(int(result.get("health", health)), 1, health_max)
		party["health"] = health_table
	var line := String(result.get("line", ""))
	var changed := bool(result.get("changed", false))
	if changed and magic != null and not magic.skill_id.is_empty():
		Skills.use_one(character, skills, magic.skill_id)
	var magic_known_raw: Variant = character.get("magic", {})
	var magic_known := 0
	if typeof(magic_known_raw) == TYPE_DICTIONARY:
		var known_raw: Variant = (magic_known_raw as Dictionary).get("known", [])
		if typeof(known_raw) == TYPE_ARRAY:
			magic_known = (known_raw as Array).size()
	if changed or bool(result.get("ok", false)):
		var magic_tier: Dictionary = Tiers.practice(
			character,
			"magic",
			{"action_tier": clampi(1 + magic_known, 1, Tiers.MAX_TIER)}
		)
		var proof_event := ""
		if kind == "learn" or kind == "prove" or kind == "cast":
			proof_event = kind
		var magic_proof: Dictionary = {}
		if not proof_event.is_empty():
			magic_proof = Tiers.note_proof(
				character,
				"magic",
				proof_event,
				{"action_tier": clampi(1 + magic_known, 1, Tiers.MAX_TIER)}
			)
		for magic_result: Dictionary in [magic_tier, magic_proof]:
			var magic_tier_line := String(magic_result.get("line", ""))
			if not magic_tier_line.is_empty():
				Rules.add_log(party, magic_tier_line)
	p["line"] = line
	if bool(result.get("ok", false)) or changed:
		Rules.add_log(party, line)
	var out := view(name)
	out["line"] = line
	result["view"] = out
	result["changed"] = changed
	if not changed:
		result["ignored"] = line if bool(result.get("refused", false)) or not bool(result.get("ok", false)) else ""
	else:
		result["ignored"] = ""
	if changed and kind == "learn" and bool(result.get("ok", false)):
		_write_grant(name, ["spell " + String(result.get("spell", "")) + " learned"], "magic lesson")
	return result


func _weapons(name: String) -> Dictionary:
	var out := view(name)
	var facts: Dictionary = out.get("weapons", {})
	var text := String(facts.get("text", ""))
	players[name]["line"] = text
	out["line"] = text
	return {"view": out, "changed": false, "ignored": ""}


func _weapon_make(name: String, payload: Dictionary) -> Dictionary:
	var refusal := _weapon_forge_refusal(name)
	if not refusal.is_empty():
		return _no_change(name, refusal)
	var p: Dictionary = players[name]
	var character := Method.character(party, String(p["role"]))
	var result: Dictionary = weapons.make_weapon(character, payload, now_time)
	if not bool(result.get("ok", false)):
		return _no_change(name, String(result.get("line", WorldWeapons.SERVER_OWNS_LINE)))
	var line := String(result.get("line", ""))
	p["line"] = line
	Rules.add_log(party, line)
	var record: Dictionary = result.get("weapon", {})
	var forge_tier: Dictionary = Tiers.practice(
		character, "weapon_smithing", {"action_tier": 1}
	)
	var forge_proof: Dictionary = Tiers.note_proof(
		character, "weapon_smithing", "forge_made", {"action_tier": 1}
	)
	for forge_result: Dictionary in [forge_tier, forge_proof]:
		var forge_line := String(forge_result.get("line", ""))
		if not forge_line.is_empty():
			Rules.add_log(party, forge_line)
	_write_grant(name, ["weapon " + String(record.get("id", "")) + " forged"], "weapon forge")
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": true, "ignored": ""}


func _weapon_enhance(name: String, payload: Dictionary) -> Dictionary:
	var refusal := _weapon_forge_refusal(name)
	if not refusal.is_empty():
		return _no_change(name, refusal)
	var p: Dictionary = players[name]
	var character := Method.character(party, String(p["role"]))
	var result: Dictionary = weapons.enhance_weapon(character, payload, now_time)
	if not bool(result.get("ok", false)):
		return _no_change(name, String(result.get("line", WorldWeapons.SERVER_OWNS_LINE)))
	var line := String(result.get("line", ""))
	p["line"] = line
	Rules.add_log(party, line)
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": true, "ignored": ""}


func _weapon_harden(name: String, payload: Dictionary) -> Dictionary:
	var refusal := _weapon_forge_refusal(name)
	if not refusal.is_empty():
		return _no_change(name, refusal)
	var p: Dictionary = players[name]
	var character := Method.character(party, String(p["role"]))
	var result: Dictionary = weapons.harden_weapon(character, payload, now_time)
	if not bool(result.get("ok", false)):
		return _no_change(name, String(result.get("line", WorldWeapons.SERVER_OWNS_LINE)))
	var line := String(result.get("line", ""))
	p["line"] = line
	Rules.add_log(party, line)
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": true, "ignored": ""}


func _weapon_carry(name: String, payload: Dictionary) -> Dictionary:
	if weapons == null:
		return _no_change(name, WorldWeapons.SERVER_OWNS_LINE)
	if _in_fight(name):
		return _no_change(name, "the fight is open")
	var busy := _town_action_busy_line(name)
	if not busy.is_empty():
		return _no_change(name, busy)
	if not _town_payload_allowed(payload, ["weapon", "id", "concealed"]):
		return _no_change(name, WorldWeapons.SERVER_OWNS_LINE)
	var weapon_id := ""
	for key: String in ["weapon", "id"]:
		if not payload.has(key):
			continue
		if typeof(payload[key]) != TYPE_STRING:
			return _no_change(name, WorldWeapons.SERVER_OWNS_LINE)
		var value := String(payload[key]).strip_edges()
		if not weapon_id.is_empty() and value != weapon_id:
			return _no_change(name, WorldWeapons.SERVER_OWNS_LINE)
		weapon_id = value
	var concealed := false
	if payload.has("concealed"):
		if typeof(payload["concealed"]) != TYPE_BOOL:
			return _no_change(name, WorldWeapons.SERVER_OWNS_LINE)
		concealed = bool(payload["concealed"])
	var p: Dictionary = players[name]
	var character := Method.character(party, String(p["role"]))
	var result: Dictionary = weapons.carry_weapon(character, weapon_id, concealed)
	if not bool(result.get("ok", false)):
		return _no_change(name, String(result.get("line", WorldWeapons.SERVER_OWNS_LINE)))
	var line := String(result.get("line", ""))
	p["line"] = line
	Rules.add_log(party, line)
	var out := view(name)
	out["line"] = line
	return {"view": out, "changed": true, "ignored": ""}


func _weapon_law_check(name: String, payload: Dictionary) -> Dictionary:
	if weapons == null:
		return _no_change(name, WorldWeapons.SERVER_OWNS_LINE)
	if not payload.is_empty():
		return _no_change(name, WorldWeapons.SERVER_OWNS_LINE)
	var p: Dictionary = players[name]
	var character := Method.character(party, String(p["role"]))
	var result: Dictionary = weapons.law_check(character)
	var line := String(result.get("line", ""))
	p["line"] = line
	var out := view(name)
	out["line"] = line
	if bool(result.get("refused", false)):
		return {"view": out, "changed": false, "ignored": line}
	return {"view": out, "changed": false, "ignored": ""}


## The only server entrance for a gun. It is not a client command: a future
## fight or underground source calls this with the source that earned it.
func grant_gun(name: String, design_id: String, path: String, source: Variant) -> Dictionary:
	if weapons == null or not players.has(name):
		return {"ok": false, "line": WorldWeapons.NO_GUN_FOUND_LINE, "found": false}
	var p: Dictionary = players[name]
	var character := Method.character(party, String(p["role"]))
	var result: Dictionary = weapons.grant_gun(character, design_id, path, source, now_time)
	if not bool(result.get("ok", false)):
		return result
	var line := String(result.get("line", ""))
	p["line"] = line
	Rules.add_log(party, line)
	var out := view(name)
	out["line"] = line
	result["view"] = out
	result["changed"] = true
	return result


func _no_change(name: String, why: String) -> Dictionary:
	return {"view": view(name), "changed": false, "ignored": why}


## One plain line for each character whose granted state changed, with the time
## added by the store, the character name, what changed, amount and reason.
func _grant_record(
	before: Dictionary, after: Dictionary, actor: String, default_reason: String
) -> void:
	if store == null:
		return
	for raw_name: Variant in after:
		var name := String(raw_name)
		if not before.has(name):
			continue
		var old_state: Dictionary = before[name]
		var new_state: Dictionary = after[name]
		var changes: Array = _grant_changes(old_state, new_state, name == actor)
		if changes.is_empty():
			continue
		var reason := String(_grant_reasons.get(name, default_reason))
		_write_grant(name, changes, reason)


func _write_grant(name: String, changes: Array, reason: String) -> void:
	if store == null or changes.is_empty():
		return
	var text := (
		"grant "
		+ name
		+ ": "
		+ ", ".join(PackedStringArray(changes))
		+ "; reason: "
		+ reason
	)
	store.grant(text)


func _note_start_grant(name: String, reason: String) -> void:
	if store == null:
		return
	var state: Dictionary = _grant_state_of(name)
	if state.is_empty():
		return
	var bits: Array = [
		"role " + String(state.get("role", "")),
		(
			"position %s %d,%d"
			% [
				String(state.get("map", "")),
				int(state.get("x", 0)),
				int(state.get("y", 0)),
			]
		),
		"health " + str(int(state.get("health", 0))),
	]
	_write_grant(name, bits, reason)


func _grant_snapshot() -> Dictionary:
	var out: Dictionary = {}
	for name: String in players:
		var state: Dictionary = _grant_state_of(name)
		if not state.is_empty():
			out[name] = state
	return out


func _grant_state_of(name: String) -> Dictionary:
	var p: Dictionary = players.get(name, {})
	if p.is_empty():
		return {}
	var role := String(p.get("role", ""))
	var character: Dictionary = {}
	var all_characters: Variant = party.get("characters", {})
	if typeof(all_characters) == TYPE_DICTIONARY:
		var raw_character: Variant = (all_characters as Dictionary).get(role, {})
		if typeof(raw_character) == TYPE_DICTIONARY:
			character = raw_character
	var skills_state: Dictionary = {}
	var raw_skills: Variant = character.get("skills", {})
	if typeof(raw_skills) == TYPE_DICTIONARY:
		for sid: Variant in raw_skills:
			var raw_row: Variant = (raw_skills as Dictionary)[sid]
			if typeof(raw_row) == TYPE_DICTIONARY:
				skills_state[String(sid)] = {
					"uses": int((raw_row as Dictionary).get("uses", 0)),
					"level": int((raw_row as Dictionary).get("level", 1)),
				}
	var progress_state: Dictionary = {}
	if not character.is_empty() and not progress_config.is_empty():
		progress_state = Progress.skills_of(character, progress_config).duplicate(true)
	var traits_state: Dictionary = {}
	for key: String in ["talents", "traits", "characteristics", "marks", "bonds"]:
		var raw_list: Variant = character.get(key, [])
		traits_state[key] = (raw_list as Array).duplicate() if typeof(raw_list) == TYPE_ARRAY else []
	var stats_state: Dictionary = {}
	var raw_stats: Variant = party.get("stats", {})
	if typeof(raw_stats) == TYPE_DICTIONARY:
		var role_stats: Variant = (raw_stats as Dictionary).get(role, {})
		if typeof(role_stats) == TYPE_DICTIONARY:
			for st: Variant in role_stats:
				stats_state[String(st)] = int((role_stats as Dictionary)[st])
	var party_items: Array = []
	var raw_items: Variant = party.get("items", [])
	if typeof(raw_items) == TYPE_ARRAY:
		party_items = (raw_items as Array).duplicate()
	var inventory: Array = []
	if trade != null:
		inventory = trade.inventory_of(name).duplicate()
	var bank_list: Array = []
	if bank != null:
		bank_list = bank.bank_of(name).duplicate()
	var safe: Dictionary = {}
	var raw_safe: Variant = p.get("safe", {})
	if typeof(raw_safe) == TYPE_DICTIONARY:
		safe = (raw_safe as Dictionary).duplicate(true)
	return {
		"role": role,
		"skills": skills_state.duplicate(true),
		"progress": progress_state,
		"traits": traits_state,
		"experience": int(party.get("experience", 0)),
		"total_experience": int(party.get("total_experience", 0)),
		"health": Rules.health_of(party, role) if not role.is_empty() else 0,
		"stats": stats_state,
		"party_items": party_items,
		"inventory": inventory,
		"bank": bank_list,
		"wallet": shop.wallet_of(name) if shop != null else 0,
		"map": _map_of_player(name),
		"x": int(p.get("x", 0)),
		"y": int(p.get("y", 0)),
		"safe": safe,
		"page": bool(p.get("page", false)),
		"beat": beat_id,
		"finished": finished,
	}


func _grant_signed(amount: int) -> String:
	if amount > 0:
		return "+" + str(amount)
	return str(amount)


func _grant_key_union(a: Variant, b: Variant) -> Array:
	var seen: Dictionary = {}
	if typeof(a) == TYPE_DICTIONARY:
		for key: Variant in a:
			seen[String(key)] = true
	if typeof(b) == TYPE_DICTIONARY:
		for key: Variant in b:
			seen[String(key)] = true
	var out: Array = seen.keys()
	out.sort()
	return out


func _grant_counts(list: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(list) != TYPE_ARRAY:
		return out
	for entry: Variant in list:
		var id := String(entry)
		out[id] = int(out.get(id, 0)) + 1
	return out


func _grant_item_diff(label: String, old_list: Variant, new_list: Variant) -> Array:
	var bits: Array = []
	var old_counts := _grant_counts(old_list)
	var new_counts := _grant_counts(new_list)
	for raw: Variant in _grant_key_union(old_counts, new_counts):
		var id := String(raw)
		var delta: int = int(new_counts.get(id, 0)) - int(old_counts.get(id, 0))
		if delta != 0:
			bits.append("%s %s %s" % [label, id, _grant_signed(delta)])
	return bits


func _grant_changes(old_state: Dictionary, new_state: Dictionary, include_shared: bool) -> Array:
	var bits: Array = []
	var old_map := String(old_state.get("map", ""))
	var new_map := String(new_state.get("map", ""))
	var old_x := int(old_state.get("x", 0))
	var new_x := int(new_state.get("x", 0))
	var old_y := int(old_state.get("y", 0))
	var new_y := int(new_state.get("y", 0))
	if old_map != new_map or old_x != new_x or old_y != new_y:
		bits.append(
			"position %s %d,%d to %s %d,%d" % [old_map, old_x, old_y, new_map, new_x, new_y]
		)
	var old_safe: Dictionary = old_state.get("safe", {})
	var new_safe: Dictionary = new_state.get("safe", {})
	if old_safe != new_safe:
		bits.append(
			"safe %s %d,%d to %s %d,%d"
			%
			[
				String(old_safe.get("map", "")),
				int(old_safe.get("x", 0)),
				int(old_safe.get("y", 0)),
				String(new_safe.get("map", "")),
				int(new_safe.get("x", 0)),
				int(new_safe.get("y", 0)),
			]
		)
	var old_health := int(old_state.get("health", 0))
	var new_health := int(new_state.get("health", 0))
	if old_health != new_health:
		bits.append(
			"health %d to %d (%s)" % [old_health, new_health, _grant_signed(new_health - old_health)]
		)
	bits.append_array(
		_grant_item_diff("inventory", old_state.get("inventory", []), new_state.get("inventory", []))
	)
	bits.append_array(_grant_item_diff("bank", old_state.get("bank", []), new_state.get("bank", [])))
	var old_wallet := int(old_state.get("wallet", 0))
	var new_wallet := int(new_state.get("wallet", 0))
	if old_wallet != new_wallet:
		bits.append(
			"wallet %d to %d (%s)" % [old_wallet, new_wallet, _grant_signed(new_wallet - old_wallet)]
		)
	var old_skills: Dictionary = old_state.get("skills", {})
	var new_skills: Dictionary = new_state.get("skills", {})
	for raw_sid: Variant in _grant_key_union(old_skills, new_skills):
		var sid := String(raw_sid)
		var old_row: Dictionary = old_skills.get(sid, {})
		var new_row: Dictionary = new_skills.get(sid, {})
		var old_uses := int(old_row.get("uses", 0))
		var new_uses := int(new_row.get("uses", 0))
		var old_level := int(old_row.get("level", 1))
		var new_level := int(new_row.get("level", 1))
		if old_uses != new_uses:
			bits.append("skill %s uses %s" % [sid, _grant_signed(new_uses - old_uses)])
		if old_level != new_level:
			bits.append("skill %s level %d to %d" % [sid, old_level, new_level])
	var old_progress: Dictionary = old_state.get("progress", {})
	var new_progress: Dictionary = new_state.get("progress", {})
	for raw_pid: Variant in _grant_key_union(old_progress, new_progress):
		var pid := String(raw_pid)
		var old_p: Dictionary = old_progress.get(pid, {})
		var new_p: Dictionary = new_progress.get(pid, {})
		var old_pl := int(old_p.get("level", 1))
		var new_pl := int(new_p.get("level", 1))
		var old_pe := int(old_p.get("experience", 0))
		var new_pe := int(new_p.get("experience", 0))
		if old_pl != new_pl:
			bits.append("skill progress %s level %d to %d" % [pid, old_pl, new_pl])
		elif old_pe != new_pe:
			bits.append("skill progress %s experience %s" % [pid, _grant_signed(new_pe - old_pe)])
	var old_stats: Dictionary = old_state.get("stats", {})
	var new_stats: Dictionary = new_state.get("stats", {})
	for raw_stat: Variant in _grant_key_union(old_stats, new_stats):
		var stat := String(raw_stat)
		var old_value := int(old_stats.get(stat, 0))
		var new_value := int(new_stats.get(stat, 0))
		if old_value != new_value:
			bits.append(
				"stat %s %d to %d (%s)"
				% [stat, old_value, new_value, _grant_signed(new_value - old_value)]
			)
	var old_traits: Dictionary = old_state.get("traits", {})
	var new_traits: Dictionary = new_state.get("traits", {})
	for kind: String in ["talents", "traits", "characteristics", "marks", "bonds"]:
		bits.append_array(_grant_item_diff(kind, old_traits.get(kind, []), new_traits.get(kind, [])))
	if bool(old_state.get("page", false)) != bool(new_state.get("page", false)):
		bits.append(
			"chapter page " + ("open" if bool(new_state.get("page", false)) else "closed")
		)
	if include_shared:
		var old_exp := int(old_state.get("experience", 0))
		var new_exp := int(new_state.get("experience", 0))
		if old_exp != new_exp:
			bits.append(
				"experience %s (now %d)" % [_grant_signed(new_exp - old_exp), new_exp]
			)
		var old_total := int(old_state.get("total_experience", 0))
		var new_total := int(new_state.get("total_experience", 0))
		if old_total != new_total:
			bits.append(
				"total experience %s (now %d)" % [_grant_signed(new_total - old_total), new_total]
			)
		bits.append_array(
			_grant_item_diff(
				"chapter items",
				old_state.get("party_items", []),
				new_state.get("party_items", [])
			)
		)
		var old_beat := String(old_state.get("beat", ""))
		var new_beat := String(new_state.get("beat", ""))
		if old_beat != new_beat:
			bits.append(
				"chapter beat %s to %s"
				%
				[
					old_beat if not old_beat.is_empty() else "(none)",
					new_beat if not new_beat.is_empty() else "(none)",
				]
			)
		if bool(old_state.get("finished", false)) != bool(new_state.get("finished", false)):
			bits.append(
				"chapter finished " + ("yes" if bool(new_state.get("finished", false)) else "no")
			)
	return bits


func _grant_reason(action: String) -> String:
	match action:
		"choose":
			return "chapter choice"
		"roll":
			return "chapter check"
		"advance":
			return "chapter advance"
		"use_item":
			return "item use"
		"act":
			return "chapter act"
		"press":
			return "chapter open"
		"close":
			return "chapter close"
		"take_offer", "pass_offer":
			return "chapter offer"
		"raise":
			return "chapter raise"
		"rest":
			return "chapter rest"
		"work":
			return "work"
		"bank_deposit", "bank_withdraw":
			return "bank"
		"shop", "buy", "sell":
			return "shop"
		"drop", "drop_item":
			return "drop"
		"take":
			return "take"
		"join_event", "join":
			return "event join"
		"trade_offer", "trade_answer", "trade_respond":
			return "trade"
		"trade_accept", "trade_decline", "trade_change":
			return "trade"
		"start_fight", "fight_action", "fight_pick", "fight_move", "fight_ring":
			return "fight"
		"fight_press", "fight_tick", "fight_close", "fight_leave", "leave_fight":
			return "fight"
		"walk_away", "fight_creature", "creature_fight":
			return "fight"
		"weapon_make", "forge_weapon", "make_weapon", "weapon_forge":
			return "weapon forge"
		"weapon_enhance", "enhance_weapon":
			return "weapon enhance"
		"weapon_harden", "harden_weapon":
			return "weapon harden"
		"part_weapon_make", "weapon_parts_make", "make_part_weapon":
			return "part weapon make"
		"part_weapon_enhance", "weapon_parts_enhance", "enhance_part_weapon":
			return "part weapon enhance"
		"part_weapon_harden", "weapon_parts_harden", "harden_part_weapon":
			return "part weapon harden"
		"weapon_carry", "carry_weapon":
			return "weapon carry"
		"walk":
			return "walk"
		"stop":
			return "stop"
	return action


func _choose(name: String, payload: Dictionary) -> Dictionary:
	var beat := current_beat()
	if String(beat.get("kind", "")) != "choice":
		return _no_change(name, "not a choice")
	if String(players[name]["role"]) != Rules.current_role(party):
		return _no_change(name, "not your turn")
	if String(players[name].get("acted", "")) == beat_id:
		return _no_change(name, "already acted")
	var choices: Array = beat.get("choices", [])
	var index := int(payload.get("index", -1))
	if index < 0 or index >= choices.size():
		return _no_change(name, "no such choice")
	var choice: Dictionary = choices[index]
	if choice.has("item") and typeof(choice["item"]) == TYPE_DICTIONARY:
		_apply_item(choice["item"], name)
	var role := String(players[name]["role"])
	var character := Method.character(party, role)
	var capped := false
	for tag: String in choice.get("tags", []):
		if not note_tag(
			party,
			character,
			tag,
			Method.decision_points(bool(choice.get("costly", false))),
			hints,
			traits,
			skills,
			now_time
		):
			capped = true
	players[name]["acted"] = beat_id
	_enter(String(choice.get("next", "")))
	if capped:
		players[name]["line"] = Caps.CAP_LINE
	return {"view": view(name), "changed": true}


## The server rolls. A die in the payload is never read.
func _roll(name: String, payload: Dictionary) -> Dictionary:
	var beat := current_beat()
	if not check.is_empty():
		return _no_change(name, "already rolled")
	var data: Dictionary = beat.get("check", {})
	if data.is_empty():
		return _no_change(name, "no check")
	var role := String(payload.get("role", ""))
	if role.is_empty():
		role = String(players[name]["role"])
	if role != String(players[name]["role"]):
		return _no_change(name, "not your role")
	if not Rules.can_roll_with(party).has(role):
		return _no_change(name, "not your turn")
	var result := apply_check(party, role, beat, data, skills, traits, fixed_die)
	fixed_die = -1
	if result.has("error"):
		return _no_change(name, String(result["error"]))
	check = result
	return {"view": view(name), "changed": true}


func _advance(name: String) -> Dictionary:
	if finished:
		return _no_change(name, "the chapter is over")
	var beat := current_beat()
	if beat.is_empty():
		return _no_change(name, "no beat")
	if advanced_beat == beat_id:
		return _no_change(name, "already moved on")
	var route := String(beat.get("next", ""))
	if not check.is_empty():
		route = String(check["pass_beat"] if bool(check["pass"]) else check["fail_beat"])
	advanced_beat = beat_id
	_enter(route)
	return {"view": view(name), "changed": true}


func _use_item(name: String, payload: Dictionary) -> Dictionary:
	var item_id := ""
	if typeof(payload.get("item", null)) == TYPE_STRING:
		item_id = String(payload.get("item", "")).strip_edges()
	if item_id.is_empty() or trade.count_item(name, item_id) <= 0:
		return _no_change(name, WorldTrade.NO_ITEM_LINE)
	if training != null and item_id == training.waterskin_id:
		return _use_waterskin(name, {})
	var had_party := (party.get("items", []) as Array).has(item_id)
	if not had_party:
		party["items"].append(item_id)
	var role := String(players[name]["role"])
	var had_log := party.has("log")
	var log_before: Variant = (
		(party.get("log", []) as Array).duplicate() if had_log else []
	)
	var answer := Rules.use_item(party, items, item_id, role)
	if not bool(answer.get("ok", false)):
		if not had_party and (party.get("items", []) as Array).has(item_id):
			(party["items"] as Array).erase(item_id)
		if had_log:
			party["log"] = log_before
		else:
			party.erase("log")
		return {"view": view(name), "changed": false, "ignored": String(answer.get("line", ""))}
	trade.remove_items(name, [item_id])
	var deliver := _cancel_trade_for_player(name, WorldTrade.INVENTORY_LINE, false)
	var out := view(name)
	if deliver.has(name):
		out["trade"] = {}
		out["trade_line"] = WorldTrade.INVENTORY_LINE
	return {"view": out, "changed": true, "ignored": "", "deliver": deliver}


func _rest(name: String) -> Dictionary:
	var beat := current_beat()
	if bool(players[name].get("page", false)) and beat.has("rest"):
		_end_rest(name)
		Rules.rest(party, int(beat.get("rest", {}).get("health", 0)))
		return {"view": view(name), "changed": true}
	return _rest_at_spot(name)


## The fixed town rest tile, in one place for tests and server data.
func rest_tile() -> Vector2i:
	return WorldRest.REST_TILE


func _health_of(name: String) -> int:
	var role := String(players.get(name, {}).get("role", ""))
	if role.is_empty():
		return 0
	return Rules.health_of(party, role)


## Full health uses the same value as a fight: base health plus the Enduring
## bonus and the Toughness training bonus. No rest code writes progress,
## skills or experience.
func _full_health(name: String) -> int:
	var role := String(players.get(name, {}).get("role", ""))
	if role.is_empty():
		return Rules.HEALTH_MAX
	var character := Method.character(party, role)
	var training_bonus: int = training.health_bonus_for(character) if training != null else 0
	return Rules.HEALTH_MAX + Progress.bonus_of(character, "enduring") + training_bonus


## Fixed training seed for deterministic hit, miss and harm checks. Hidden
## checks call this on the server, never through a client action.
func set_training_seed(value: int) -> void:
	if training != null:
		training.set_seed(value)


func _at_rest(name: String) -> bool:
	if not players.has(name):
		return false
	var tile: Vector2i = WorldRest.rest_tile_for(_map_of_player(name))
	if tile.x < 0 or tile.y < 0:
		return false
	var p: Dictionary = players[name]
	return int(p.get("x", -1)) == tile.x and int(p.get("y", -1)) == tile.y


func _end_rest(name: String) -> bool:
	if not players.has(name):
		return false
	var p: Dictionary = players[name]
	var was := bool(p.get("resting", false))
	p["resting"] = false
	p["rest_elapsed"] = 0.0
	return was


## The plain line when a player is in a common town busy state: chapter open,
## trading, banking or working. Empty means no busy line. Rest and the shop use
## the same plain refusals as the other town commands.
func _town_busy_line(name: String) -> String:
	var p: Dictionary = players.get(name, {})
	if bool(p.get("page", false)):
		return "the chapter is open"
	if trade != null and not trade.offer_id_for(name).is_empty():
		return CREATURE_TRADING_LINE
	if _at_bank(name) or bool(p.get("banking", false)):
		return CREATURE_BANKING_LINE
	var last := WorldWork.last_of(p.get("work", {}))
	if (
		bool(p.get("working", false))
		or (last >= 0.0 and now_time - last < _work_cooldown_seconds())
	):
		return CREATURE_WORKING_LINE
	return ""


## The plain line when a resting player is in another busy state. Empty means
## rest is allowed. A refusal never changes health.
func _rest_block_line(name: String) -> String:
	return _town_busy_line(name)


## Starts or stays in resting on a rest tile. A refusal never changes
## health or position, and rest only works on a map that has a rest spot.
func _rest_at_spot(name: String) -> Dictionary:
	var p: Dictionary = players[name]
	if not _at_rest(name):
		return _no_change(name, WorldRest.NO_REST_LINE)
	var busy := _rest_block_line(name)
	if not busy.is_empty():
		if bool(p.get("resting", false)):
			_end_rest(name)
		return _no_change(name, busy)
	var full := _full_health(name)
	var health := _health_of(name)
	if health >= full:
		_end_rest(name)
		return _no_change(name, WorldRest.FULL_HEALTH_LINE)
	if bool(p.get("resting", false)):
		return {"view": view(name), "changed": false, "ignored": ""}
	p["resting"] = true
	p["rest_elapsed"] = 0.0
	p["path"] = []
	p["line"] = WorldRest.START_LINE
	return {"view": view(name), "changed": true, "ignored": ""}


## Advances resting by server seconds. Each full tick restores health up to
## full, saves on the world clock path, and ends rest when full. Any invalid
## state ends rest at once with no gain for that partial tick.
func advance_rest(delta: float) -> bool:
	if rest_config.is_empty() or not WorldRest.is_plain_timer(rest_config):
		return false
	var step := WorldRest.seconds_per_tick(rest_config)
	var gain := WorldRest.health_per_tick(rest_config)
	for effect: Dictionary in _event_effects("rest_bonus"):
		gain += maxi(0, int(effect.get("health_per_tick", 0)))
	if step <= 0.0 or gain <= 0:
		return false
	var grant_active := store != null
	var grant_before: Dictionary = {}
	if grant_active:
		grant_before = _grant_snapshot()
		_grant_reasons = {}
	var changed := false
	for name: String in order:
		if not players.has(name):
			continue
		var p: Dictionary = players[name]
		if not bool(p.get("resting", false)):
			continue
		if (
			not bool(p.get("online", true))
			or _in_fight(name)
			or not _rest_block_line(name).is_empty()
			or not _at_rest(name)
		):
			if _end_rest(name):
				changed = true
			continue
		var full := _full_health(name)
		var health := _health_of(name)
		if health >= full:
			_end_rest(name)
			p["line"] = WorldRest.finish_line(health, full)
			changed = true
			continue
		var elapsed := float(p.get("rest_elapsed", 0.0)) + maxf(delta, 0.0)
		var ticks := 0
		while elapsed + 0.000001 >= step and bool(p.get("resting", false)):
			elapsed -= step
			health = _health_of(name)
			if health >= full:
				_end_rest(name)
				p["line"] = WorldRest.finish_line(health, full)
				break
			var before := health
			var next := mini(full, before + gain)
			party["health"][String(p["role"])] = next
			ticks += 1
			if next >= full:
				_end_rest(name)
				p["line"] = WorldRest.finish_line(next, full)
				break
			p["line"] = WorldRest.tick_line(next - before, next, full)
		if ticks > 0:
			changed = true
		if bool(p.get("resting", false)):
			p["rest_elapsed"] = elapsed
	if grant_active and changed:
		_grant_record(grant_before, _grant_snapshot(), "", "rest tick")
		_grant_reasons = {}
	return changed


## "I act this way": one use on the tag of this page, once per player per page.
func _act(name: String, payload: Dictionary) -> Dictionary:
	var beat := current_beat()
	if String(beat.get("kind", "")) == "choice":
		return _no_change(name, "a choice is the act")
	if String(players[name].get("acted", "")) == beat_id:
		return _no_change(name, "already acted")
	var tag := String(payload.get("tag", ""))
	if tag.is_empty():
		var tags: Array = beat.get("tags", [])
		if tags.is_empty():
			return _no_change(name, "nothing to act on")
		tag = String(tags[0])
	if not Method.TAGS.has(tag):
		return _no_change(name, "unknown tag")
	var role := String(players[name]["role"])
	var character := Method.character(party, role)
	if not note_tag(party, character, tag, 1, hints, traits, skills, now_time):
		players[name]["line"] = Caps.CAP_LINE
	players[name]["acted"] = beat_id
	return {"view": view(name), "changed": true}


func _take_offer(name: String, payload: Dictionary) -> Dictionary:
	var role := String(players[name]["role"])
	var character := Method.character(party, role)
	var pending: Dictionary = character.get("pending", {})
	var entry: Dictionary = traits.get(String(pending.get("id", "")), {})
	if entry.is_empty():
		return _no_change(name, "no offer")
	if not Method.can_pay(party, role, entry.get("cost", {})):
		return _no_change(name, "the cost cannot be paid")
	var answer := Method.accept(character, traits, entry, String(payload.get("replace", "")))
	if not bool(answer.get("ok", false)):
		return _no_change(name, String(answer.get("line", "the offer cannot be taken")))
	Method.pay(party, role, entry.get("cost", {}))
	if not party["pool"].has(String(entry["id"])):
		party["pool"].append(String(entry["id"]))
	Rules.add_log(party, "Taken: " + String(entry.get("name", "")) + ".")
	return {"view": view(name), "changed": true}


func _pass_offer(name: String) -> Dictionary:
	var role := String(players[name]["role"])
	var character := Method.character(party, role)
	var pending: Dictionary = character.get("pending", {})
	var entry: Dictionary = traits.get(String(pending.get("id", "")), {})
	if entry.is_empty():
		return _no_change(name, "no offer")
	Method.refuse(character, entry)
	Rules.add_log(party, "You let it pass.")
	return {"view": view(name), "changed": true}


func _raise(name: String, payload: Dictionary) -> Dictionary:
	var role := String(payload.get("role", players[name]["role"]))
	if role != String(players[name]["role"]):
		return _no_change(name, "not your role")
	var answer := Rules.raise_stat(party, role, String(payload.get("stat", "")))
	return {"view": view(name), "changed": bool(answer.get("ok", false))}


## Enters a page and applies what the page does. A rest is a player action here,
## so a rest page waits for the Rest button.
func _enter(id: String) -> void:
	beat_id = id
	check = {}
	var beat: Dictionary = beats.get(id, {})
	if beat.is_empty():
		finished = id.is_empty()
		return
	if beat.has("item") and typeof(beat["item"]) == TYPE_DICTIONARY:
		_apply_item(beat["item"])
	if beat.has("experience"):
		Rules.award(party, int(beat["experience"]))
	_apply_discovery(beat)


func _apply_item(data: Dictionary, owner := "") -> void:
	var give := String(data.get("give", ""))
	var take := String(data.get("take", ""))
	if not give.is_empty():
		if not owner.is_empty() and players.has(owner) and trade != null:
			var carry: String = trade.carry_refusal(owner, [give])
			if not carry.is_empty():
				Rules.add_log(party, carry)
				players[owner]["line"] = carry
			else:
				Rules.give_item(party, give)
				trade.add_items(owner, [give])
				_cancel_trade_for_player(owner, WorldTrade.INVENTORY_LINE, true)
		else:
			Rules.give_item(party, give)
	if not take.is_empty():
		Rules.take_item(party, take)
		var holder := owner
		if holder.is_empty() or trade.count_item(holder, take) <= 0:
			holder = ""
			for who: String in order:
				if trade.count_item(who, take) > 0:
					holder = who
					break
		if not holder.is_empty() and trade.count_item(holder, take) > 0:
			trade.remove_items(holder, [take])
			_cancel_trade_for_player(holder, WorldTrade.INVENTORY_LINE, true)


func _apply_discovery(beat: Dictionary) -> void:
	if not beat.has("discovery") or typeof(beat["discovery"]) != TYPE_DICTIONARY:
		return
	var role := Rules.current_role(party)
	if role.is_empty():
		return
	var character := Method.character(party, role)
	var found := Method.find(
		character, traits, rituals, party.get("discoveries", []), beat["discovery"]
	)
	if not bool(found.get("ok", false)):
		return
	var id := String(found.get("id", ""))
	var name := String(traits.get(id, {}).get("name", rituals.get(id, {}).get("name", id)))
	Rules.add_log(party, "Found: " + name + ".")


func _add_role(role_id: String) -> void:
	if party.get("roles", []).has(role_id):
		return
	var ids: Array = party.get("roles", []).duplicate()
	ids.append(role_id)
	var saved := {
		"experience": int(party.get("experience", 0)),
		"total": int(party.get("total_experience", 0)),
		"raises": party.get("raises", {}),
		"characters": party.get("characters", {}),
	}
	var fresh := Rules.new_party(ids, roles, saved)
	for key: String in [
		"items",
		"rested",
		"used_items",
		"used_roles",
		"turn",
		"check_bonus",
		"log",
		"pool",
		"discoveries",
		"save_path",
	]:
		fresh[key] = party.get(key, fresh.get(key))
	var health: Dictionary = party.get("health", {}).duplicate()
	health[role_id] = Rules.start_health()
	fresh["health"] = health
	party = fresh


func _free_role() -> String:
	for role: Dictionary in roles:
		var role_id := String(role.get("id", ""))
		var taken := false
		for name: String in players:
			if String(players[name]["role"]) == role_id:
				taken = true
				break
		if not taken:
			return role_id
	return ""


func _players_line() -> String:
	var parts := PackedStringArray()
	for name: String in order:
		if not bool(players[name].get("online", false)):
			continue
		parts.append(name + " (" + String(players[name]["role"]) + ")")
	return ", ".join(parts)


func _offer_of(character: Dictionary) -> Dictionary:
	var pending: Dictionary = character.get("pending", {})
	if pending.is_empty():
		return {}
	var entry: Dictionary = traits.get(String(pending.get("id", "")), {})
	if entry.is_empty():
		return {}
	return {
		"hint": String(entry.get("hint", "")),
		"cost": Method.cost_text(entry.get("cost", {})),
		"kind": String(entry.get("kind", "")),
		"full": Method.slot_full(character, String(entry.get("kind", ""))),
	}


func _buttons(name: String) -> Array:
	var out: Array = []
	if finished:
		_add_raise_buttons(out, name)
		_add_offer_buttons(out, name)
		return out
	var beat := current_beat()
	if beat.is_empty():
		return out
	var role := String(players[name]["role"])
	var turn := Rules.current_role(party)
	var kind := String(beat.get("kind", ""))
	if kind == "choice":
		var choices: Array = beat.get("choices", [])
		for i in choices.size():
			out.append(
				_button(String(choices[i].get("text", "")), "choose", {"index": i}, role != turn)
			)
	elif not check.is_empty():
		out.append(_button("Continue", "advance", {}, false))
	elif beat.has("check"):
		_add_roll_buttons(out, name, beat)
	else:
		if beat.has("rest") and not bool(party.get("rested", false)):
			out.append(_button("Rest", "rest", {}, false))
		var next := String(beat.get("next", ""))
		out.append(
			_button("End the chapter" if next.is_empty() else "Continue", "advance", {}, false)
		)
	_add_act_button(out, name, beat)
	_add_item_buttons(out, name)
	_add_offer_buttons(out, name)
	return out


func _add_roll_buttons(out: Array, name: String, beat: Dictionary) -> void:
	var data: Dictionary = beat.get("check", {})
	var role := String(players[name]["role"])
	var skill_id := String(data.get("skill", ""))
	var need := int(data.get("skill_level", 1))
	var stat := String(data.get("stat", ""))
	for role_id: String in Rules.can_roll_with(party):
		if role_id != role:
			continue
		var label := (
			"Roll with "
			+ role_id
			+ " ("
			+ stat
			+ " "
			+ str(Rules.stat_of(party, role_id, stat))
			+ ")"
		)
		if skill_id.is_empty():
			out.append(_button(label, "roll", {"role": role_id}, false))
			continue
		var character := Method.character(party, role_id)
		var level := Skills.level_of(character, skill_id, skills)
		if level >= need:
			out.append(_button(label, "roll", {"role": role_id}, false))
			continue
		out.append(_button(label + " - needs level " + str(need), "roll", {"role": role_id}, true))
		out.append(_button("Try anyway (" + role_id + ", -2)", "roll", {"role": role_id}, false))


func _add_act_button(out: Array, name: String, beat: Dictionary) -> void:
	if String(beat.get("kind", "")) == "choice":
		return
	if beat.get("tags", []).is_empty():
		return
	if String(players[name].get("acted", "")) == beat_id:
		return
	out.append(_button("I act this way", "act", {}, false))


func _add_item_buttons(out: Array, name: String) -> void:
	if not party.get("used_items", []).is_empty():
		return
	if trade == null:
		return
	for item_id: Variant in trade.inventory_of(name):
		var id := String(item_id)
		out.append(_button("Use " + id, "use_item", {"item": id}, false))


func _add_offer_buttons(out: Array, name: String) -> void:
	var role := String(players[name]["role"])
	var character := Method.character(party, role)
	var pending: Dictionary = character.get("pending", {})
	if pending.is_empty():
		return
	var entry: Dictionary = traits.get(String(pending.get("id", "")), {})
	if entry.is_empty():
		return
	var kind := String(entry.get("kind", ""))
	if Method.slot_full(character, kind):
		for id: String in character.get(Method.list_for(kind), []):
			var held: Dictionary = traits.get(id, {})
			out.append(
				_button(
					"Take it, release " + String(held.get("name", id)),
					"take_offer",
					{"replace": id},
					false
				)
			)
	else:
		out.append(_button("Take it", "take_offer", {}, false))
	out.append(_button("Let it pass", "pass_offer", {}, false))


func _add_raise_buttons(out: Array, name: String) -> void:
	if int(party.get("experience", 0)) < Rules.RAISE_COST:
		return
	var role := String(players[name]["role"])
	for stat: String in Rules.STATS:
		var now := Rules.stat_of(party, role, stat)
		out.append(
			_button(
				"Raise " + role + " " + stat + " (" + str(now) + " to " + str(now + 1) + ")",
				"raise",
				{"role": role, "stat": stat},
				false
			)
		)


func _button(label: String, action: String, payload: Dictionary, disabled: bool) -> Dictionary:
	return {"label": label, "action": action, "payload": payload, "disabled": disabled}


## One check, decided here: the die, the skill level bonus, the penalty and the
## pass or the fail. The local solo game calls this too, so there is one rule.
static func resolve_check(
	party: Dictionary, role_id: String, check: Dictionary, skills: Dictionary, die := -1
) -> Dictionary:
	var skill_id := String(check.get("skill", ""))
	var skill_bonus := 0
	var penalty := 0
	if not skill_id.is_empty():
		var character := Method.character(party, role_id)
		var level := Skills.level_of(character, skill_id, skills)
		skill_bonus = level - 1 + Tiers.check_bonus(character, skill_id)
		if level < int(check.get("skill_level", 1)):
			penalty = Skills.PENALTY
	return Rules.roll_check(party, role_id, check, die, skill_bonus, penalty)


## Rolls one check and applies everything it does: the turn, the log line, the
## die on the method and the health cost. Returns the result, or an error.
static func apply_check(
	party: Dictionary,
	role_id: String,
	beat: Dictionary,
	check: Dictionary,
	skills: Dictionary,
	traits: Dictionary,
	die := -1
) -> Dictionary:
	var result := resolve_check(party, role_id, check, skills, die)
	if result.has("error"):
		return result
	var proof_skill := String(check.get("skill", ""))
	if bool(result.get("pass", false)) and not proof_skill.is_empty():
		var proof_character := Method.character(party, role_id)
		var proof_tier := maxi(1, int(check.get("skill_level", 1)))
		var proof_result: Dictionary = Tiers.note_proof(
			proof_character, proof_skill, "pass_check", {"action_tier": proof_tier}
		)
		var proof_line := String(proof_result.get("line", ""))
		if not proof_line.is_empty():
			Rules.add_log(party, proof_line)
	party["check_bonus"] = {}
	party["used_roles"].append(role_id)
	var ids: Array = party["roles"]
	if not ids.is_empty():
		party["turn"] = (int(party["turn"]) + 1) % ids.size()
	Rules.add_log(party, Rules.check_line(result))
	var tag := first_tag(beat)
	if not tag.is_empty():
		var character := Method.character(party, role_id)
		Method.record_die(character, traits, party.get("pool", []), tag, int(result["die"]))
	var cost: Dictionary = beat.get("health_cost", {})
	var amount := int(cost.get("pass" if bool(result["pass"]) else "fail", 0))
	if amount > 0:
		Rules.damage(party, role_id, amount)
		Rules.add_log(party, role_id + " loses " + str(amount) + " health.")
	return result


## One act on one tag: weight, a hint, an offer, and one use for every skill the
## tag names. The weight and the skill count are separate: weight decides
## offers, skill use decides levels.
static func note_tag(
	party: Dictionary,
	character: Dictionary,
	tag: String,
	points: int,
	hints: Dictionary,
	traits: Dictionary,
	skills: Dictionary,
	now := -1.0
) -> bool:
	Method.add_weight(character, tag, points)
	var line := Method.hint(character, hints, tag)
	if not line.is_empty():
		Rules.add_log(party, line)
	Method.behaviour_offer(character, traits, party.get("pool", []), tag)
	if Skills.for_tag(skills, tag).is_empty():
		return true
	var cap := Caps.state_of(character)
	if now >= 0.0:
		if not Caps.try_use(cap, now):
			character[Caps.FIELD] = cap
			Rules.add_log(party, Caps.CAP_LINE)
			return false
		character[Caps.FIELD] = cap
	for id: String in Skills.for_tag(skills, tag):
		if Skills.use_one(character, skills, id):
			Rules.add_log(
				party,
				(
					String(skills[id].get("name", id))
					+ " is now level "
					+ str(Skills.level_of(character, id, skills))
					+ "."
				)
			)
		var tier_result: Dictionary = Tiers.practice(character, id, {"action_tier": 1})
		var tier_line := String(tier_result.get("line", ""))
		if not tier_line.is_empty():
			Rules.add_log(party, tier_line)
	return true


static func first_tag(beat: Dictionary) -> String:
	var tags: Array = beat.get("tags", [])
	if tags.is_empty():
		return ""
	return String(tags[0])
