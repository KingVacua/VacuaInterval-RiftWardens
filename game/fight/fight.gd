# gdlint: disable=max-public-methods
# gdlint: disable=max-file-lines
extends RefCounted
## The fight engine. Pure rules: no node, no renderer, no network.
##
## A fight runs on a clock in real time, in tenths of a second (one tick).
## The dice are gone. Each fighter is a body on a line with a position, health,
## poise, stamina and balance. A move has a wind-up, an active moment and a
## recovery. A fighter is open during wind-up, and the other fighter can read
## the tell and answer with a timed press inside the parry window.
##
## Before the fight the player picks 10 moves, at the middle 5 more and at the
## end the last 5. Picks run on the same clock and cost a moment. A move is
## never taken from a stored list: it is built from its parts (where, when,
## weight, link) plus a category, and its plain name comes from those parts.
##
## Every percent comes from the read edge, the skill, the band, the environment,
## stamina, link and lateness. The move clock adds a time-in-window factor and
## a stamina factor from game/fight/move_windows.json; the clock decides the
## result and the view only draws it. Every result is settled by distance,
## reach, mass, speed, balance, stamina and the ground before a frame is drawn.
## The same seed and the same inputs always replay to the same result.
##
## The engine has two modes: "npc" and "pvp". In pvp the engine holds both
## sides and both owners; each owner sends only his own pick and his own press.

const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const Progress := preload("res://progress/skills.gd")
const Tiers := preload("res://rpg/skill_tiers.gd")
const Caps := preload("res://server/skill_caps.gd")
const Odds := preload("res://fight/odds.gd")
const FightClock := preload("res://fight/fight_clock.gd")

const ITEMS_PATH := "res://fight/items.json"
const MOVE_WINDOWS_PATH := "res://fight/move_windows.json"
const SKILLS_PATH := "res://fight/skills.json"
const PROPS_PATH := "res://fight/props.json"
const PLACES_PATH := "res://fight/places.json"
const NPC_PATH := "res://fight/npc.json"
const CATEGORIES_PATH := "res://fight/categories.json"
const ENV_PATH := "res://fight/environment.json"
const MOVES_PATH := "res://fight/moves.json"
const TRAINER_PATH := "res://fight/trainer.json"
const CREATURES_PATH := "res://world/creatures.json"
const READING_PATH := "res://fight/reading.json"
const PROGRESS_PATH := "res://progress/skills.json"
const Awareness := preload("res://fight/awareness.gd")
const AWARENESS_PATH := "res://fight/awareness.json"

const MODES := ["npc", "pvp"]
const PVP_REFUSED := "two players cannot fight yet"
const SERVER_OWNS := "the server rolls and keeps every number"
const PRESS_WINDUP_LINE := "cannot press during wind-up"
const PRESS_RECOVERY_LINE := "cannot press during recovery"
const RECOVERY_HIT_LINE := "cannot hit during recovery"
const ONE_START_LINE := "one move start per tick"
const LATE_PRESS_LINE := "press is too late"

const BANDS := ["close", "near", "mid", "far"]
const BAND_DEFENCE := {"close": 0, "near": 1, "mid": 2, "far": 3}
const REACH := {"close": 0, "near": 2, "mid": 4, "far": 6}

const STRIKE_BANDS := ["close", "near"]
const STRIKE_SKILL := "fight hand to hand"
const RING_CHOICES := ["press", "hold", "give_ground"]
const RING_BEATS := {"press": "hold", "hold": "give_ground", "give_ground": "press"}
const RING_RULE := "press beats hold, hold beats give ground, give ground beats press"
const START_DISTANCE := 4
const MAX_DISTANCE := 6
const MAX_ROUNDS := 20
const ROUND_TICKS := 30
const MAX_CLOCK := MAX_ROUNDS * ROUND_TICKS
const MID_AT := 180
const END_AT := 360
const PICK_START := 10
const PICK_MID := 5
const PICK_END := 5
const PICK_TICKS := 2
const POISE_START := 6
const POISE_MAX := 6
const POISE_REFILL := 3
const STAMINA_START := 10
const STAMINA_MAX := 10
const STAMINA_REGEN_EVERY := 20
const BALANCE_START := 4
const BALANCE_MAX := 6
const STAGGER_TICKS := 12
const FALL_TICKS := 12
const DOWN_REFILL := 2
const OPEN_REFILL := 4

const WEATHER_STEP_AT := 120
const WEATHER_STEP_2_AT := 300
const TIME_STEP_AT := 240
const TIME_STEP_2_AT := 420
const CROWD_GATHER_AT := 90
const INITIAL_WEATHERS := ["clear", "rain", "wind", "cold"]
const INITIAL_CROWDS := ["quiet", "noisy"]
const CROWD_READ := {"noisy": 10, "gathered": 10, "shouting": 18}
const PROP_EFFECTS := {
	"bin":
	{
		"state": "moved",
		"band": "mid",
		"hit": -6,
		"block": 4,
		"parry": 2,
		"text": "bin blocks mid",
	},
	"lamp":
	{
		"state": "broken",
		"hit": -4,
		"block": -4,
		"parry": -6,
		"text": "broken lamp dark",
	},
	"bench":
	{
		"state": "moved",
		"side": true,
		"hit": -6,
		"block": 0,
		"parry": 0,
		"text": "bench cover",
	},
	"car":
	{
		"state": "moved",
		"side": true,
		"hit": -6,
		"block": 0,
		"parry": 0,
		"text": "car cover",
	},
	"fence":
	{
		"state": "broken",
		"band": "close",
		"hit": -4,
		"block": 3,
		"parry": 1,
		"text": "broken fence blocks close",
	},
	"hedge":
	{
		"state": "moved",
		"side": true,
		"hit": -4,
		"block": 1,
		"parry": 0,
		"text": "hedge cover",
	},
	"pond":
	{
		"state": "moved",
		"hit": 0,
		"block": 0,
		"parry": 0,
		"text": "pond mud",
	},
}

const CATEGORY_IDS := [
	"offence_high",
	"offence_low",
	"defence_high",
	"defence_low",
	"magic",
	"sacred",
	"powerful",
	"weapon",
	"surroundings",
]
const PART_VALUES := {
	"line": ["high", "low"],
	"angle": ["straight", "side", "arc"],
	"distance": ["close", "near", "mid", "far"],
	"ground": ["planted", "step", "slide"],
	"when": ["before", "during", "after"],
	"weight": ["light", "normal", "heavy"],
	"link": ["start", "follow", "reset"],
}
const WEIGHT_TIER := {"light": 0, "normal": 1, "heavy": 2}
const WEIGHT_MASS := {"light": 1, "normal": 2, "heavy": 3}
const STATS := ["might", "wits", "nerve"]

var seed_value := 1
var mode := "npc"
var setup: Dictionary = {}
var env: Dictionary = {}
var clock := 0
var finished := false
## Set once the server has recorded a finished fight, so it records it once.
var recorded := false
## Server clock in seconds for the skill gain caps. Negative turns the caps off,
## for solo play and direct engine tests.
var server_now := -1.0
var result: Dictionary = {}
var log: Array = []
var last_lines: Array = []
var fighters: Dictionary = {}
var items_data: Dictionary = {}
var skills_data: Dictionary = {}
var props_data: Dictionary = {}
var places_data: Dictionary = {}
var npc_data: Dictionary = {}
var trainer_data: Dictionary = {}
var creatures_data: Dictionary = {}
var reading_data: Dictionary = {}
var awareness_data: Dictionary = {}
var awareness_rng := RandomNumberGenerator.new()
var progress_data: Dictionary = {}
var tiers_data: Dictionary = {}
var categories_data: Dictionary = {}
var env_data: Dictionary = {}
var moves_data: Dictionary = {}
var move_numbers: Dictionary = {}
var clock_config: Dictionary = {}
var errors: Array = []
## Tests can turn the opponent's brain off and drive both bodies by hand.
var auto_npc := true
## The training partner uses only the ten table moves, the ring rule and this rule.
var trainer_mode := false
var trainer_step := 2
var trainer_history: Array = []
var trainer_ring_losses := 0
var trainer_desired_ring := ""
var trainer_ready_at := 0

var creature_mode := false
var creature_kind_id := ""
var creature_def: Dictionary = {}
var creature_defs: Dictionary = {}
var creature_intents: Array = []
var creature_rng := RandomNumberGenerator.new()
var creature_round := 0
var creature_pending_intent := ""
var creature_pending_tell := ""
var creature_pending_tell_clear := false
var creature_pending_clear_tell := ""
var creature_read_rng := RandomNumberGenerator.new()
var creature_read_level := 1
var creature_read_chance := 0
var creature_read_bonus := 0
var creature_id := ""
var awaiting_creature_pick := false
## Party creature fight state, used only when two to four players share one
## wild creature fight. Each member keeps a full fighter snapshot; the active
## member's snapshot is the one in fighters["left"].
var party_mode := false
var party_roster: Dictionary = {}
var party_order: Array = []
var party_turn := 0
var party_active := ""
var party_anchor: Dictionary = {}
## The record of external inputs, for an identical replay.
var journal: Array = []
var stop_flash := 0
var spots: Array = []
var spot_index := 0
var spot_moved := false
var prop_states: Dictionary = {}
var crowd_state: Dictionary = {}
var time_of_day := "day"
var weather_step := 0
var time_step := 0
## Set for the non-player side in pvp: both sides send their own moves.
var _rng := RandomNumberGenerator.new()
var _auto_picking := false
var _loaded := false
var _replaying := false
var _start_args: Dictionary = {}


## Starts a fight against the opponent in npc.json.
func start_npc(
	seed_in: int,
	owner: String,
	role: String,
	party: Dictionary,
	roles: Array,
	rpg_skills: Dictionary,
	style_in := {}
) -> bool:
	_load_data()
	if not errors.is_empty():
		return false
	seed_value = seed_in
	mode = "npc"
	_begin_common()
	fighters = {}
	fighters["left"] = _player_fighter("left", owner, role, party, roles, rpg_skills, style_in)
	fighters["right"] = _npc_fighter("right", "", owner, {})
	_start_args = {
		"kind": "npc",
		"seed": seed_in,
		"owner": owner,
		"role": role,
		"party": party.duplicate(true),
		"roles": roles,
		"skills": rpg_skills,
		"style": style_in.duplicate(true),
	}
	_after_start()
	return true


## Starts a fight between two players. The engine holds both sides; both
## sides send their own picks and their own presses.
## Starts a fight against the training partner in trainer.json. The partner
## uses the same ten moves, ring rule and percent display as a player, and it
## reads only the player's completed moves and ring outcomes.
func start_training(
	seed_in: int,
	owner: String,
	role: String,
	party: Dictionary,
	roles: Array,
	rpg_skills: Dictionary,
	style_in := {},
	step := -1
) -> bool:
	_load_data()
	if not errors.is_empty() or trainer_data.is_empty():
		return false
	seed_value = seed_in
	mode = "npc"
	_begin_common()
	trainer_mode = true
	trainer_step = _trainer_default_step()
	if step > 0 and not _trainer_step_data(step).is_empty():
		trainer_step = step
	trainer_history = []
	trainer_ring_losses = 0
	trainer_desired_ring = String(trainer_data.get("start_ring", "press"))
	if not RING_CHOICES.has(trainer_desired_ring):
		trainer_desired_ring = "press"
	fighters = {}
	fighters["left"] = _player_fighter("left", owner, role, party, roles, rpg_skills, style_in)
	fighters["right"] = _trainer_fighter("right", owner, style_in)
	_start_args = {
		"kind": "trainer",
		"seed": seed_in,
		"owner": owner,
		"role": role,
		"party": party.duplicate(true),
		"roles": roles,
		"skills": rpg_skills,
		"style": style_in.duplicate(true),
		"step": trainer_step,
	}
	_after_start()
	trainer_ready_at = clock + _trainer_reaction_ticks()
	if not trainer_desired_ring.is_empty():
		choose_ring("right", trainer_desired_ring, false)
	return true


func start_pvp(
	seed_in: int,
	owner_a: String,
	role_a: String,
	party_a: Dictionary,
	owner_b: String,
	role_b: String,
	party_b: Dictionary,
	roles: Array,
	rpg_skills: Dictionary
) -> bool:
	_load_data()
	if not errors.is_empty():
		return false
	seed_value = seed_in
	mode = "pvp"
	_begin_common()
	fighters = {}
	fighters["left"] = _player_fighter("left", owner_a, role_a, party_a, roles, rpg_skills, {})
	fighters["right"] = _player_fighter("right", owner_b, role_b, party_b, roles, rpg_skills, {})
	_start_args = {
		"kind": "pvp",
		"seed": seed_in,
		"owner_a": owner_a,
		"role_a": role_a,
		"party_a": party_a.duplicate(true),
		"owner_b": owner_b,
		"role_b": role_b,
		"party_b": party_b.duplicate(true),
		"roles": roles,
		"skills": rpg_skills,
	}
	_after_start()
	return true


## Starts a fight against one wild creature kind from game/world/creatures.json.
## The creature uses the same ten player moves, ring rule and shared percent and
## resolution path. Each round the creature picks one fixed intent from its own
## seeded stream before the player chooses, and shows the plain tell.
func start_creature(
	seed_in: int,
	owner: String,
	role: String,
	party: Dictionary,
	roles: Array,
	rpg_skills: Dictionary,
	style_in := {},
	kind_id := "",
	party_members: Array = []
) -> bool:
	_load_data()
	if not errors.is_empty() or reading_data.is_empty():
		return false
	var cfg := _find_creature(kind_id)
	if cfg.is_empty():
		return false
	seed_value = seed_in
	mode = "creature"
	_begin_common()
	creature_mode = true
	party_mode = false
	party_roster = {}
	party_order = []
	party_turn = 0
	party_active = ""
	party_anchor = {}
	creature_def = cfg.duplicate(true)
	creature_kind_id = String(cfg.get("id", ""))
	_build_creature_defs()
	if creature_defs.is_empty() or creature_intents.is_empty():
		creature_mode = false
		return false
	fighters = {}
	for raw_member: Variant in party_members:
		if typeof(raw_member) != TYPE_DICTIONARY:
			continue
		var member: Dictionary = raw_member
		var member_owner := String(member.get("owner", ""))
		if member_owner.is_empty() or party_roster.has(member_owner):
			continue
		var member_style: Variant = member.get("style", style_in)
		var style_in_member: Dictionary = (
			member_style if typeof(member_style) == TYPE_DICTIONARY else style_in
		)
		party_roster[member_owner] = _player_fighter(
			"left",
			member_owner,
			String(member.get("role", role)),
			party,
			roles,
			rpg_skills,
			style_in_member
		)
		party_order.append(member_owner)
	if party_order.size() > 1:
		party_mode = true
		party_active = String(party_order[0])
		fighters["left"] = party_roster[party_active]
	else:
		party_roster = {}
		party_order = []
		fighters["left"] = _player_fighter("left", owner, role, party, roles, rpg_skills, style_in)
	fighters["right"] = _creature_fighter(cfg)
	_start_args = {
		"kind": "creature",
		"seed": seed_in,
		"owner": owner,
		"role": role,
		"party": party.duplicate(true),
		"roles": roles,
		"skills": rpg_skills,
		"style": style_in.duplicate(true),
		"creature": creature_kind_id,
		"party_members": party_members.duplicate(true),
	}
	_after_start()
	auto_npc = false
	setup = {
		"time": "day",
		"props": [],
		"place": {"x": 0, "y": 0, "ground": "grass"},
		"env":
		{
			"ground": {"base": "grass", "condition": "dry"},
			"light": "day",
			"cover": [],
			"weather": "clear",
			"space": "open_road",
			"crowd": "quiet",
		},
		"spots": [],
	}
	env = (setup["env"] as Dictionary).duplicate(true)
	env["spot"] = "first spot"
	spots = []
	spot_index = 0
	spot_moved = false
	prop_states = {}
	crowd_state = {"state": "quiet", "count": 0}
	time_of_day = "day"
	weather_step = 0
	time_step = 0
	fighters["left"]["pos"] = 0.0
	fighters["right"]["pos"] = 0.0
	creature_rng = RandomNumberGenerator.new()
	creature_rng.seed = seed_in * 7919 + 17
	creature_read_rng = RandomNumberGenerator.new()
	creature_read_rng.seed = seed_in * 104729 + 31
	creature_read_level = 1
	creature_read_chance = 0
	creature_read_bonus = 0
	creature_pending_tell_clear = false
	creature_pending_clear_tell = ""
	creature_round = 0
	_creature_next_round()
	return true


func _find_creature(kind_id: String) -> Dictionary:
	var kinds: Array = []
	var raw: Variant = creatures_data.get("creatures", null)
	if typeof(raw) == TYPE_ARRAY:
		kinds = raw
	elif creatures_data.has("id"):
		kinds = [creatures_data]
	for entry: Variant in kinds:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var cfg: Dictionary = entry
		if kind_id.is_empty() or String(cfg.get("id", "")) == kind_id:
			return cfg
	return {}


func _build_creature_defs() -> void:
	creature_defs = {}
	creature_intents = []
	var timing: Variant = creature_def.get("timing", {})
	var damage: Variant = creature_def.get("damage", {})
	if typeof(timing) != TYPE_DICTIONARY or typeof(damage) != TYPE_DICTIONARY:
		return
	var intents: Variant = creature_def.get("intents", [])
	if typeof(intents) != TYPE_ARRAY:
		return
	var windup := maxi(1, int((timing as Dictionary).get("windup", 4)))
	var active := maxi(1, int((timing as Dictionary).get("active", 3)))
	var recovery := maxi(1, int((timing as Dictionary).get("recovery", 4)))
	var damage_min := maxi(1, int((damage as Dictionary).get("min", 1)))
	var damage_max := maxi(damage_min, int((damage as Dictionary).get("max", damage_min)))
	var base_name := String(creature_def.get("name", "PLACEHOLDER: Creature")).trim_prefix(
		"PLACEHOLDER: "
	)
	for raw_intent: Variant in intents:
		if typeof(raw_intent) != TYPE_DICTIONARY:
			continue
		var intent: Dictionary = raw_intent
		var kind := String(intent.get("kind", intent.get("id", "press")))
		if not RING_CHOICES.has(kind):
			continue
		var intent_id := String(intent.get("id", kind)).strip_edges().replace(" ", "_")
		if intent_id.is_empty():
			intent_id = kind
		var tid := "c_" + intent_id
		if creature_defs.has(tid):
			continue
		var label := String(intent.get("label", kind.replace("_", " ")))
		var tell := String(intent.get("tell", "it " + label))
		var vague_tell := String(intent.get("vague_tell", "it shifts"))
		if vague_tell.is_empty():
			vague_tell = "it shifts"
		creature_defs[tid] = {
			"id": tid,
			"name": "PLACEHOLDER: " + base_name + " " + label,
			"kind": kind,
			"aim": String(intent.get("aim", "body")),
			"tell": tell,
			"vague_tell": vague_tell,
			"plain_tell": true,
			"creature": true,
			"windup": windup,
			"active": active,
			"recovery": recovery,
			"reach": MAX_DISTANCE,
			"poise": 1,
			"poise_damage": 1,
			"accuracy": 0,
			"block": 30,
			"damage": damage_max,
			"damage_min": damage_min,
			"damage_max": damage_max,
			"effect": "strike",
			"beats": "",
			"beaten_by": "",
			"line": String(intent.get("line", "")),
		}
		creature_intents.append(tid)


func _creature_fighter(cfg: Dictionary) -> Dictionary:
	var stats := {"might": 2, "wits": 1, "nerve": 1}
	var raw_stats: Variant = cfg.get("stats", {})
	if typeof(raw_stats) == TYPE_DICTIONARY:
		for stat: String in STATS:
			stats[stat] = int((raw_stats as Dictionary).get(stat, stats[stat]))
	var creature_skills := {STRIKE_SKILL: 1}
	var f := _fighter_base(
		"right",
		"",
		true,
		String(cfg.get("name", "PLACEHOLDER: Creature")),
		String(cfg.get("colour", "cipher")),
		stats,
		creature_skills,
		[],
		"",
		[],
		{}
	)
	var hp := maxi(1, int(cfg.get("health", 6)))
	f["health"] = hp
	f["health_max"] = hp
	f["poise"] = POISE_MAX
	f["poise_max"] = POISE_MAX
	var pool := FightClock.pool_of(clock_config, STAMINA_MAX)
	f["stamina"] = pool
	f["stamina_max"] = pool
	f["balance"] = BALANCE_START
	f["balance_max"] = BALANCE_MAX
	return f


func _creature_prepare_round(fid: String) -> void:
	if not fighters.has(fid):
		return
	var f: Dictionary = fighters[fid]
	f["phase"] = "idle"
	f["phase_start"] = clock
	f["phase_end"] = clock
	f["move"] = {}
	f["action_id"] = ""
	f["tell"] = ""
	f["staggered"] = false
	f["down"] = false
	f["parry_ready"] = false
	f["open"] = false
	f["guard_defence"] = 0
	f["stance"] = "normal"
	f["read_edge"] = 0
	f["read_against"] = ""
	f["ring_choice"] = ""
	f["ring_chosen_clock"] = -1
	f["ring_late"] = false
	f["move_started"] = -1
	f["table_plan"] = {}
	f["table_resolved"] = false
	f["recovery_extra"] = 0
	f["poise"] = int(f["poise_max"])
	f["stamina"] = int(f["stamina_max"])
	f["balance"] = int(f["balance_max"])


func _reading_skill() -> String:
	var skill := String(reading_data.get("skill", "guarding"))
	return skill if not skill.is_empty() else "guarding"


func _reading_value_for(key: String, level: int) -> int:
	var raw: Variant = reading_data.get(key, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	var curve: Dictionary = raw
	var level_min := int(curve.get("level_min", 1))
	var level_max := maxi(level_min, int(curve.get("level_max", 60)))
	var at_min := int(curve.get("at_min", 0))
	var per_level := int(curve.get("per_level", 0))
	var cap := int(curve.get("max", 100))
	var lv := clampi(level, level_min, level_max)
	return clampi(at_min + per_level * (lv - level_min), 0, cap)


func _creature_read_chance_for(level: int) -> int:
	return _reading_value_for("clear_chance", level)


func _creature_read_bonus_for(level: int) -> int:
	return _reading_value_for("reading_bonus", level)


func _creature_next_round() -> void:
	if creature_intents.is_empty() or finished:
		return
	creature_round += 1
	_creature_prepare_round("left")
	_creature_prepare_round("right")
	var pick := creature_rng.randi_range(0, creature_intents.size() - 1)
	var tid := String(creature_intents[pick])
	var def := table_move_def(tid)
	creature_pending_intent = tid
	# The intent is fixed above. Now snapshot the player's reading skill and
	# decide what is shown this round on its own stream. Clarity never changes
	# the intent, the percents, the roll or the outcome; the reading bonus
	# comes from skill alone and is locked for the whole round.
	creature_read_level = Progress.level_of(fighters["left"], _reading_skill(), progress_data)
	creature_read_chance = _creature_read_chance_for(creature_read_level)
	creature_read_bonus = _creature_read_bonus_for(creature_read_level)
	var clear_roll := creature_read_rng.randi_range(1, 100)
	creature_pending_clear_tell = String(def.get("tell", ""))
	creature_pending_tell_clear = clear_roll <= creature_read_chance
	creature_pending_tell = (
		creature_pending_clear_tell
		if creature_pending_tell_clear
		else String(def.get("vague_tell", "it shifts"))
	)
	fighters["left"]["creature_read_bonus"] = creature_read_bonus
	fighters["right"]["move"] = _table_move_from_def(def)
	fighters["right"]["tell"] = creature_pending_tell
	awaiting_creature_pick = true


## One complete creature round. The player picks one of the ten table moves;
## the creature's pending intent was already picked before this call. Both
## moves start at the same clock and settle through the shared table path.
func creature_play(fid: String, move_id: String, owner := "") -> Dictionary:
	var before := log.size()
	if not creature_mode or finished:
		return {"ok": false, "line": "the fight is over"}
	if party_mode:
		var who := owner
		if who.is_empty():
			who = String(fighters.get("left", {}).get("owner", ""))
		if who != party_active:
			return {"ok": false, "line": "not your turn"}
		fid = "left"
	elif fid != "left":
		return {"ok": false, "line": "you move only your own fighter"}
	if not awaiting_creature_pick:
		return {"ok": false, "line": "no pick is open"}
	var action_id := String(move_id)
	if not action_id.begins_with("table:"):
		if action_id.begins_with("move:"):
			return {"ok": false, "line": "that move is not offered"}
		action_id = "table:" + action_id
	var tid := action_id.trim_prefix("table:")
	var def := table_move_def(tid)
	if def.is_empty() or tid.begins_with("c_"):
		return {"ok": false, "line": "that move is not offered"}
	var check := action_check(fid, action_id)
	if not bool(check.get("ok", false)):
		return {"ok": false, "line": String(check.get("reason", "the move cannot work"))}
	if not _replaying:
		journal.append({"kind": "creature_play", "fid": fid, "id": action_id})
	awaiting_creature_pick = false
	var pending := creature_pending_intent
	var left_ans: Dictionary = begin_move("left", action_id, false)
	if not bool(left_ans.get("ok", false)):
		awaiting_creature_pick = true
		return {"ok": false, "line": String(left_ans.get("line", "the move cannot start"))}
	if not pending.is_empty():
		begin_move("right", "table:" + pending, false)
	var guard := 0
	while (
		not finished
		and guard < 600
		and (
			String(fighters["left"]["phase"]) != "idle"
			or String(fighters["right"]["phase"]) != "idle"
			or bool(fighters["left"]["staggered"])
			or bool(fighters["left"]["down"])
			or bool(fighters["right"]["staggered"])
			or bool(fighters["right"]["down"])
		)
	):
		_advance_one()
		guard += 1
	if not finished and creature_round >= MAX_ROUNDS:
		_finish_by_rounds()
	if finished:
		creature_pending_intent = ""
		creature_pending_tell = ""
		creature_pending_tell_clear = false
		creature_pending_clear_tell = ""
	else:
		if party_mode:
			_party_next_turn()
		_creature_next_round()
	last_lines = log.slice(before)
	return {
		"ok": true,
		"line": String(last_lines[-1]) if not last_lines.is_empty() else "",
		"lines": last_lines.duplicate(),
		"round": creature_round,
	}


func _begin_common() -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_value
	awareness_rng = RandomNumberGenerator.new()
	awareness_rng.seed = seed_value * 15485863 + 977
	journal = []
	_replaying = false
	clock = 0
	stop_flash = 0
	finished = false
	recorded = false
	_auto_picking = false
	creature_mode = false
	creature_kind_id = ""
	creature_def = {}
	creature_defs = {}
	creature_intents = []
	creature_round = 0
	creature_pending_intent = ""
	creature_pending_tell = ""
	creature_pending_tell_clear = false
	creature_pending_clear_tell = ""
	creature_read_level = 1
	creature_read_chance = 0
	creature_read_bonus = 0
	creature_id = ""
	awaiting_creature_pick = false
	trainer_mode = false
	trainer_step = 2
	trainer_history = []
	trainer_ring_losses = 0
	trainer_desired_ring = ""
	trainer_ready_at = 0
	result = {}
	log = []
	last_lines = []
	setup = _pick_setup()
	env = setup.get("env", {}).duplicate(true)
	spots = setup.get("spots", []).duplicate(true)
	spot_index = 0
	spot_moved = false
	prop_states = {}
	time_of_day = String(setup.get("time", "day"))
	weather_step = 0
	time_step = 0
	for pid: Variant in _active_props():
		prop_states[String(pid)] = {"state": "standing", "band": "", "side": ""}
	var crowd_key := String(env.get("crowd", "quiet"))
	crowd_state = {"state": crowd_key, "count": 8 if crowd_key == "noisy" else 0}
	env["spot"] = "first spot"


func _after_start() -> void:
	fighters["left"]["pos"] = 0.0
	fighters["right"]["pos"] = float(START_DISTANCE)
	_npc_autopick()


func _load_data() -> void:
	if _loaded:
		return
	_loaded = true
	errors = []
	items_data = _read(ITEMS_PATH)
	skills_data = _read(SKILLS_PATH)
	props_data = _read(PROPS_PATH)
	places_data = _read(PLACES_PATH)
	npc_data = _read(NPC_PATH)
	trainer_data = _read(TRAINER_PATH)
	creatures_data = _read(CREATURES_PATH)
	reading_data = _read(READING_PATH)
	awareness_data = _read(AWARENESS_PATH)
	progress_data = Progress.load_config(PROGRESS_PATH)
	tiers_data = Tiers.load_config()
	categories_data = _read(CATEGORIES_PATH)
	env_data = _read(ENV_PATH)
	moves_data = _read(MOVES_PATH)
	move_numbers = moves_data.get("rules", {})
	clock_config = FightClock.load_config(MOVE_WINDOWS_PATH)
	for error: Variant in FightClock.validate(clock_config):
		errors.append(String(error))
	for path: String in [
		ITEMS_PATH,
		SKILLS_PATH,
		PROPS_PATH,
		PLACES_PATH,
		NPC_PATH,
		TRAINER_PATH,
		CREATURES_PATH,
		READING_PATH,
		AWARENESS_PATH,
		PROGRESS_PATH,
		CATEGORIES_PATH,
		ENV_PATH,
		MOVES_PATH,
		MOVE_WINDOWS_PATH,
	]:
		if not FileAccess.file_exists(path):
			errors.append("no fight data at " + path)


func _read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


## The setup one seed makes: time of day, two props, and the environment.
func _pick_setup() -> Dictionary:
	var times: Array = places_data.get("times", ["day", "dusk", "night"])
	var prop_ids: Array = []
	for prop: Dictionary in props_data.get("props", []):
		prop_ids.append(String(prop.get("id", "")))
	if times.is_empty() or prop_ids.is_empty():
		return {"time": "day", "props": [], "place": {}, "env": {}}
	var time := String(times[_rng.randi_range(0, times.size() - 1)])
	var first := _rng.randi_range(0, prop_ids.size() - 1)
	var second := first
	while second == first and prop_ids.size() > 1:
		second = _rng.randi_range(0, prop_ids.size() - 1)
	var chosen: Array = [prop_ids[first], prop_ids[second]]
	var places: Dictionary = places_data.get("props", {})
	var here: Dictionary = places.get(chosen[0], {})
	var at: Array = here.get("town_at", [0, 0])
	var base_ground := String(here.get("ground", "pavement"))
	var light_pool: Array = ["day"]
	if time == "dusk":
		light_pool = ["dusk", "lamp_pool", "shadow"]
	elif time == "night":
		light_pool = ["night", "lamp_pool", "shadow"]
	var light := String(light_pool[_rng.randi_range(0, light_pool.size() - 1)])
	var ground_defs: Dictionary = env_data.get("ground", {})
	var ground_keys: Array = ground_defs.keys()
	var ground := "dry"
	if not ground_keys.is_empty():
		ground = String(ground_keys[_rng.randi_range(0, ground_keys.size() - 1)])
	var weather_defs: Dictionary = env_data.get("weather", {})
	var weather_keys: Array = []
	for key: String in INITIAL_WEATHERS:
		if weather_defs.has(key):
			weather_keys.append(key)
	var weather := "clear"
	if not weather_keys.is_empty():
		weather = String(weather_keys[_rng.randi_range(0, weather_keys.size() - 1)])
	var space_defs: Dictionary = env_data.get("space", {})
	var space_keys: Array = space_defs.keys()
	var space := "open_road"
	if not space_keys.is_empty():
		space = String(space_keys[_rng.randi_range(0, space_keys.size() - 1)])
	var crowd_defs: Dictionary = env_data.get("crowd", {})
	var crowd_keys: Array = []
	for key: String in INITIAL_CROWDS:
		if crowd_defs.has(key):
			crowd_keys.append(key)
	var crowd := "quiet"
	if not crowd_keys.is_empty():
		crowd = String(crowd_keys[_rng.randi_range(0, crowd_keys.size() - 1)])
	var first_spot := {
		"index": 0,
		"name": "first spot",
		"place":
		{
			"x": int(at[0]) if at.size() > 0 else 0,
			"y": int(at[1]) if at.size() > 1 else 0,
			"ground": base_ground,
		},
		"ground": {"base": base_ground, "condition": ground},
		"light": light,
		"props": chosen.duplicate(),
		"cover": chosen.duplicate(),
		"clutter": chosen.duplicate(),
		"space": space,
	}
	var second_spot := _make_second_spot(
		chosen, time, base_ground, ground, light, space, prop_ids, at
	)
	return {
		"time": time,
		"props": chosen,
		"place":
		{
			"x": int(at[0]) if at.size() > 0 else 0,
			"y": int(at[1]) if at.size() > 1 else 0,
			"ground": base_ground,
		},
		"env":
		{
			"ground": {"base": base_ground, "condition": ground},
			"light": light,
			"cover": chosen.duplicate(),
			"weather": weather,
			"space": space,
			"crowd": crowd,
		},
		"spots": [first_spot, second_spot],
	}


## The second spot in the same street: its own ground, light, cover and clutter.
func _make_second_spot(
	first_props: Array,
	time: String,
	first_base: String,
	first_ground: String,
	first_light: String,
	first_space: String,
	prop_ids: Array,
	at: Array
) -> Dictionary:
	var local := RandomNumberGenerator.new()
	local.seed = seed_value * 7919 + 131
	var ground_defs: Dictionary = env_data.get("ground", {})
	var ground_keys: Array = ground_defs.keys()
	var ground := first_ground
	if ground_keys.size() > 1:
		var guard := 0
		while ground == first_ground and guard < 12:
			guard += 1
			ground = String(ground_keys[local.randi_range(0, ground_keys.size() - 1)])
	var bases := ["pavement", "road", "grass"]
	var base := first_base
	if bases.size() > 1:
		var guard_base := 0
		while base == first_base and guard_base < 12:
			guard_base += 1
			base = String(bases[local.randi_range(0, bases.size() - 1)])
	var light_pool: Array = ["day", "lamp_pool", "shadow", "glare"]
	if time == "dusk":
		light_pool = ["dusk", "lamp_pool", "shadow", "glare"]
	elif time == "night":
		light_pool = ["night", "lamp_pool", "shadow"]
	var light := first_light
	if light_pool.size() > 1:
		var guard_light := 0
		while light == first_light and guard_light < 12:
			guard_light += 1
			light = String(light_pool[local.randi_range(0, light_pool.size() - 1)])
	var clutter: Array = []
	for pid: Variant in prop_ids:
		if not first_props.has(pid):
			clutter.append(String(pid))
	var second_props: Array = []
	while clutter.size() > 0 and second_props.size() < 2:
		var pick_at := local.randi_range(0, clutter.size() - 1)
		second_props.append(String(clutter[pick_at]))
		clutter.remove_at(pick_at)
	if second_props.is_empty():
		second_props = first_props.duplicate()
	var space_defs: Dictionary = env_data.get("space", {})
	var space_keys: Array = space_defs.keys()
	var space := first_space
	if space_keys.size() > 1:
		var guard_space := 0
		while space == first_space and guard_space < 12:
			guard_space += 1
			space = String(space_keys[local.randi_range(0, space_keys.size() - 1)])
	return {
		"index": 1,
		"name": "second spot",
		"place":
		{
			"x": (int(at[0]) if at.size() > 0 else 0) + 3,
			"y": int(at[1]) if at.size() > 1 else 0,
			"ground": base,
		},
		"ground": {"base": base, "condition": ground},
		"light": light,
		"props": second_props,
		"cover": second_props.duplicate(),
		"clutter": second_props.duplicate(),
		"space": space,
	}


func _player_fighter(
	id: String,
	owner: String,
	role: String,
	party: Dictionary,
	roles: Array,
	rpg_skills: Dictionary,
	style_in: Dictionary
) -> Dictionary:
	var stats := {}
	for stat: String in STATS:
		var value := 0
		if party.get("stats", {}).has(role):
			value = Rules.stat_of(party, role, stat)
		else:
			value = int(Rules.role_by_id(roles, role).get("stats", {}).get(stat, 0))
		stats[stat] = value
	var character: Dictionary = party.get("characters", {}).get(role, {})
	var skills := {}
	for entry: Dictionary in skills_data.get("skills", []):
		var sid := String(entry.get("id", ""))
		skills[sid] = Skills.level_of(character, sid, rpg_skills)
	var table: Dictionary = items_data.get("items", {})
	var held: Array = []
	for item: String in party.get("items", []):
		if table.has(item) and not held.has(item):
			held.append(item)
	var weapon := String(character.get("weapon", party.get("weapon", "")))
	var conditions: Array = []
	for kind: String in ["marks", "bonds"]:
		for held_id: Variant in character.get(kind, []):
			conditions.append(kind + ":" + String(held_id))
	for trait_id: Variant in character.get("traits", []):
		conditions.append("trait:" + String(trait_id))
	for ritual_id: Variant in character.get("rituals", {}).keys():
		conditions.append("ritual:" + String(ritual_id))
	if String(party.get("sacred", "")) != "":
		conditions.append(String(party.get("sacred", "")))
	for prop_id: String in setup.get("props", []):
		if prop_id == "lamp" or prop_id == "pond":
			conditions.append("place:" + prop_id)
	var fighter := _fighter_base(
		id, owner, false, role, role, stats, skills, held, weapon, conditions, style_in
	)
	var progress := Progress.skills_of(character, progress_data)
	fighter["progress_skills"] = progress
	fighter["skill_cap"] = Caps.state_of(character)
	fighter["skill_tiers"] = Tiers.state_of(character, tiers_data)
	_refresh_tier_growth("left", fighter)
	var endurance := Progress.bonus_in(progress, "enduring", progress_data)
	var tier_health := int(fighter.get("tier_growth", {}).get("health_bonus", 0))
	fighter["health_max"] = Rules.HEALTH_MAX + endurance + tier_health
	# The fight starts from the health saved with the character. A defeated
	# character starts the next fight at 1 so the fight can still run; the
	# saved health is written back when the fight is recorded.
	var saved_health := Rules.health_of(party, role)
	if saved_health <= 0:
		saved_health = 1
	fighter["health"] = clampi(saved_health, 1, int(fighter["health_max"]))
	return fighter


func _npc_fighter(
	_id: String, owner: String, _owner_name: String, style_in: Dictionary = {}
) -> Dictionary:
	var stats := {}
	for stat: String in STATS:
		stats[stat] = int(npc_data.get("stats", {}).get(stat, 0))
	var skills := {}
	var skill_count := 0
	for entry: Dictionary in npc_data.get("skills", []):
		if skill_count >= 1:
			break
		skills[String(entry.get("id", ""))] = int(entry.get("level", 1))
		skill_count += 1
	var items: Array = []
	var item_id := String(npc_data.get("item", ""))
	if not item_id.is_empty():
		items.append(item_id)
	var weapon := String(npc_data.get("weapon", ""))
	var conditions: Array = []
	for one: Variant in npc_data.get("conditions", []):
		conditions.append(String(one))
	return _fighter_base(
		"right",
		owner,
		true,
		String(npc_data.get("name", "PLACEHOLDER: Foe")),
		String(npc_data.get("colour", "sentinel")),
		stats,
		skills,
		items,
		weapon,
		conditions,
		style_in
	)


## Applies the strong enemy balance profile from skill_tiers.json to the
## opponent of the current fight. Used by the balance checks and by any story
## fight that calls for a strong foe.
func make_strong_enemy(profile := {}) -> void:
	if not fighters.has("right"):
		return
	var cfg: Dictionary = (
		profile
		if typeof(profile) == TYPE_DICTIONARY and not (profile as Dictionary).is_empty()
		else Tiers.strong_enemy(tiers_data)
	)
	var right: Dictionary = fighters["right"]
	right["name"] = String(cfg.get("name", right.get("name", "PLACEHOLDER: Strong Enemy")))
	var health := maxi(1, int(cfg.get("health", right.get("health", 8))))
	right["health"] = health
	right["health_max"] = health
	var stats_raw: Variant = cfg.get("stats", {})
	if typeof(stats_raw) == TYPE_DICTIONARY:
		var stats: Dictionary = right.get("stats", {})
		for stat: String in STATS:
			stats[stat] = int((stats_raw as Dictionary).get(stat, stats.get(stat, 0)))
		right["stats"] = stats
		right["notice"] = int(stats.get("wits", right.get("notice", 0)))
	var skills_raw: Variant = right.get("skills", {})
	if typeof(skills_raw) != TYPE_DICTIONARY:
		skills_raw = {}
	(skills_raw as Dictionary)[STRIKE_SKILL] = int(cfg.get("skill_level", 5))
	right["skills"] = skills_raw
	right["tier_strength"] = clampi(int(cfg.get("tier_strength", 5)), 1, Tiers.MAX_TIER)
	right["strong_damage_bonus"] = maxi(0, int(cfg.get("damage_bonus", 0)))
	right["tell_hide_ticks"] = maxi(0, int(cfg.get("tell_hide_ticks", 0)))


func _trainer_steps() -> Array:
	var diff: Variant = trainer_data.get("difficulty", {})
	if typeof(diff) != TYPE_DICTIONARY:
		return []
	var raw: Variant = (diff as Dictionary).get("steps", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	return raw


func _trainer_step_data(step: int) -> Dictionary:
	for raw: Variant in _trainer_steps():
		if typeof(raw) == TYPE_DICTIONARY and int((raw as Dictionary).get("step", 0)) == step:
			var entry: Dictionary = raw
			return entry
	return {}


func _trainer_default_step() -> int:
	var steps := _trainer_steps()
	if steps.is_empty():
		return 1
	var want := 2
	var diff: Variant = trainer_data.get("difficulty", {})
	if typeof(diff) == TYPE_DICTIONARY:
		want = int((diff as Dictionary).get("default", 2))
	if not _trainer_step_data(want).is_empty():
		return want
	var first: Variant = steps[0]
	return int((first as Dictionary).get("step", 1)) if typeof(first) == TYPE_DICTIONARY else 1


func _trainer_rule_int(key: String, fallback: int) -> int:
	var rule: Variant = trainer_data.get("read_rule", {})
	if typeof(rule) != TYPE_DICTIONARY:
		return fallback
	return int((rule as Dictionary).get(key, fallback))


func _trainer_reaction_ticks() -> int:
	var data := _trainer_step_data(trainer_step)
	return maxi(1, int(data.get("reaction_ticks", 2)))


func _trainer_read_limit() -> int:
	var data := _trainer_step_data(trainer_step)
	return clampi(int(data.get("read_limit", 90)), 10, 90)


func _trainer_fighter(id: String, owner: String, style_in: Dictionary = {}) -> Dictionary:
	var stats := {}
	for stat: String in STATS:
		stats[stat] = int(trainer_data.get("stats", {}).get(stat, 0))
	var skills := {}
	var skill_count := 0
	for entry: Dictionary in trainer_data.get("skills", []):
		if skill_count >= 1:
			break
		skills[String(entry.get("id", ""))] = int(entry.get("level", 1))
		skill_count += 1
	var f := _fighter_base(
		id,
		owner,
		true,
		String(trainer_data.get("name", "PLACEHOLDER: Training Partner")),
		String(trainer_data.get("colour", "sentinel")),
		stats,
		skills,
		[],
		"",
		[],
		style_in
	)
	f["health"] = maxi(1, int(trainer_data.get("health", 8)))
	f["health_max"] = Rules.HEALTH_MAX
	var fixed_poise := maxi(1, int(trainer_data.get("poise", POISE_START)))
	f["poise"] = fixed_poise
	f["poise_max"] = fixed_poise
	return f


func _trainer_desired_move_id() -> String:
	var moves := table_moves()
	if moves.is_empty():
		return ""
	var start := String(trainer_data.get("start_move", ""))
	if table_move_def(start).is_empty():
		start = String((moves[0] as Dictionary).get("id", ""))
	var window := maxi(1, _trainer_rule_int("exchange_window", 3))
	if trainer_history.size() < window:
		return start
	var recent: Array = trainer_history.slice(
		trainer_history.size() - window, trainer_history.size()
	)
	var counts := {}
	var last_at := {}
	for i in recent.size():
		var mid := String(recent[i])
		counts[mid] = int(counts.get(mid, 0)) + 1
		last_at[mid] = i
	var top := ""
	var top_count := -1
	var top_last := -1
	for raw: Variant in moves:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var mid := String((raw as Dictionary).get("id", ""))
		var count := int(counts.get(mid, 0))
		if count <= 0:
			continue
		var last := int(last_at.get(mid, -1))
		if count > top_count or (count == top_count and last > top_last):
			top = mid
			top_count = count
			top_last = last
	if top.is_empty():
		return start
	var top_def := table_move_def(top)
	var answer := String(top_def.get("beaten_by", ""))
	if table_move_def(answer).is_empty():
		for raw: Variant in moves:
			if (
				typeof(raw) == TYPE_DICTIONARY
				and String((raw as Dictionary).get("beats", "")) == top
			):
				answer = String((raw as Dictionary).get("id", ""))
				break
	if table_move_def(answer).is_empty():
		return start
	return answer


func _trainer_action_id() -> String:
	var wanted := "table:" + _trainer_desired_move_id()
	if wanted != "table:" and bool(action_check("right", wanted).get("ok", false)):
		return wanted
	for raw: Variant in table_moves():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var aid := "table:" + String((raw as Dictionary).get("id", ""))
		if bool(action_check("right", aid).get("ok", false)):
			return aid
	return ""


func _trainer_counter_ring(left_ring: String) -> String:
	for ring: String in RING_CHOICES:
		if String(RING_BEATS.get(ring, "")) == left_ring:
			return ring
	return ""


func _trainer_record_exchange(player_move: String, left_ring: String, right_ring: String) -> void:
	if not trainer_mode or player_move.is_empty():
		return
	trainer_history.append(player_move)
	var window := maxi(1, _trainer_rule_int("exchange_window", 3))
	while trainer_history.size() > window:
		trainer_history.pop_front()
	var winner := _ring_winner(right_ring, left_ring)
	if winner == "b":
		trainer_ring_losses += 1
		if trainer_ring_losses >= maxi(1, _trainer_rule_int("ring_losses_in_a_row", 2)):
			var counter := _trainer_counter_ring(left_ring)
			if not counter.is_empty():
				trainer_desired_ring = counter
			trainer_ring_losses = 0
	else:
		trainer_ring_losses = 0


func _trainer_ring_safe() -> bool:
	var other: Dictionary = fighters.get("left", {})
	if other.is_empty():
		return true
	var other_move: Dictionary = other.get("move", {})
	if String(other_move.get("table_id", "")).is_empty():
		return true
	var phase := String(other.get("phase", "idle"))
	if phase == "active":
		return false
	if phase == "windup" and clock >= int(other.get("phase_end", 0)):
		return false
	return true


func _trainer_public() -> Dictionary:
	if not trainer_mode:
		return {}
	var data := _trainer_step_data(trainer_step)
	var rule: Variant = trainer_data.get("read_rule", {})
	return {
		"id": String(trainer_data.get("id", "training partner")),
		"name": String(trainer_data.get("name", "PLACEHOLDER: Training Partner")),
		"mode": "training",
		"difficulty": trainer_step,
		"difficulty_name": String(data.get("name", "")),
		"reaction_ticks": _trainer_reaction_ticks(),
		"read_limit": _trainer_read_limit(),
		"read_rule":
		(rule as Dictionary).duplicate(true) if typeof(rule) == TYPE_DICTIONARY else {},
		"history": trainer_history.duplicate(),
		"ring_losses": trainer_ring_losses,
		"ring": trainer_desired_ring,
		"next_move": _trainer_desired_move_id(),
	}


func _trainer_think() -> void:
	if finished or not fighters.has("right"):
		return
	var f: Dictionary = fighters["right"]
	if trainer_desired_ring.is_empty():
		trainer_desired_ring = String(trainer_data.get("start_ring", "press"))
	if bool(f.get("staggered", false)) or bool(f.get("down", false)):
		return
	if (
		(
			String(f.get("ring_choice", "")) != trainer_desired_ring
			or bool(f.get("ring_late", false))
		)
		and _trainer_ring_safe()
	):
		choose_ring("right", trainer_desired_ring, false)
	if String(f.get("phase", "idle")) != "idle" or clock < trainer_ready_at:
		return
	if String(fighters.get("left", {}).get("phase", "idle")) == "active":
		return
	var action_id := _trainer_action_id()
	if action_id.is_empty():
		return
	var started := begin_move("right", action_id, false)
	if not bool(started.get("ok", false)):
		return
	var def := table_move_def(action_id.trim_prefix("table:"))
	var total := (
		maxi(1, int(def.get("windup", 1)))
		+ maxi(1, _rule_int("active", 3))
		+ maxi(1, int(def.get("recovery", 1)))
	)
	trainer_ready_at = clock + total + _trainer_reaction_ticks()


# gdlint: disable=function-arguments-number
func _fighter_base(
	id: String,
	owner: String,
	npc: bool,
	display_name: String,
	colour: String,
	stats: Dictionary,
	skills: Dictionary,
	items: Array,
	weapon: String,
	conditions: Array,
	style_in: Dictionary
) -> Dictionary:
	var health := Rules.start_health() if not npc else int(npc_data.get("health", 8))
	var poise := POISE_START if not npc else int(npc_data.get("poise", POISE_START))
	var style := {}
	for key: String in [
		"line", "angle", "distance", "ground", "when", "weight", "link", "category"
	]:
		style[key] = {}
		var saved: Dictionary = style_in.get(key, {}) if typeof(style_in) == TYPE_DICTIONARY else {}
		for value: String in saved:
			style[key][value] = int(saved[value])
	return {
		"id": id,
		"owner": owner,
		"npc": npc,
		"name": display_name,
		"colour": colour,
		"health": health,
		"health_max": Rules.HEALTH_MAX,
		"poise": poise,
		"poise_max": POISE_MAX,
		"stamina": FightClock.pool_of(clock_config, STAMINA_START),
		"stamina_max": FightClock.pool_of(clock_config, STAMINA_MAX),
		"balance": BALANCE_START,
		"balance_max": BALANCE_MAX,
		"pos": 0.0,
		"facing": 1 if id == "left" else -1,
		"notice": int(stats.get("wits", 0)),
		"stats": stats,
		"skills": skills,
		"talk_level": int(skills.get("talk", 1)) if npc else maxi(1, int(skills.get("talk", 1))),
		"items": items,
		"used_items": [],
		"weapon": weapon,
		"conditions": conditions,
		"phase": "idle",
		"phase_start": 0,
		"phase_end": 0,
		"move": {},
		"action_id": "",
		"last_move": {},
		"tell": "",
		"read_edge": 0,
		"read_against": "",
		"parry_ready": false,
		"staggered": false,
		"stagger_until": 0,
		"down": false,
		"down_until": 0,
		"open": false,
		"stance": "normal",
		"guard_defence": 0,
		"style": style,
		"chosen": {"start": [], "middle": [], "end": []},
		"chosen_moves": {},
		"ring_choice": "",
		"ring_chosen_clock": -1,
		"ring_late": false,
		"move_started": -1,
		"table_plan": {},
		"table_resolved": false,
		"progress_skills": {},
		"progress_earned": 0,
		"skill_tiers": {},
		"tier_growth": {},
		"tier_earned": 0,
		"tier_strength": 1,
		"strong_damage_bonus": 0,
		"tell_hide_ticks": 0,
		"skill_cap": {"times": []},
	}


static func band_of(value: int) -> String:
	if value <= 0:
		return "close"
	if value <= 2:
		return "near"
	if value <= 4:
		return "mid"
	return "far"


static func band_defence(band: String) -> int:
	return int(BAND_DEFENCE.get(band, 0))


func opponent_of(fid: String) -> String:
	return "right" if fid == "left" else "left"


## The fighter this owner controls, or "" for the opponent with no owner.
func fighter_of(owner: String) -> String:
	if owner.is_empty():
		return ""
	if party_mode and party_roster.has(owner):
		return "left"
	for fid: String in fighters:
		if String(fighters[fid].get("owner", "")) == owner:
			return fid
	return ""


func party_owners() -> Array:
	return party_order.duplicate()


func party_has(owner: String) -> bool:
	return party_mode and party_roster.has(owner)


func party_fighter_of(owner: String) -> Dictionary:
	if party_mode and party_roster.has(owner):
		return party_roster[owner]
	var fid := fighter_of(owner)
	if not fid.is_empty() and fighters.has(fid):
		return fighters[fid]
	return {}


func _party_next_turn() -> void:
	if not party_mode or party_order.is_empty():
		return
	var index := party_order.find(party_active)
	index = (index + 1) % party_order.size() if index >= 0 else 0
	party_turn = index
	party_active = String(party_order[index])
	fighters["left"] = party_roster[party_active]


## Removes one member from an open party creature fight. Returns true while at
## least one member remains so the fight stays open for them.
func party_drop(owner: String) -> bool:
	if not party_mode or not party_roster.has(owner):
		return false
	var was_active := owner == party_active
	party_roster.erase(owner)
	party_order.erase(owner)
	if party_order.is_empty():
		party_active = ""
		return false
	if was_active:
		if party_turn >= party_order.size():
			party_turn = 0
		party_active = String(party_order[party_turn])
		fighters["left"] = party_roster[party_active]
		if not finished:
			_creature_next_round()
	else:
		var index := party_order.find(party_active)
		party_turn = index if index >= 0 else 0
	return true


func distance() -> float:
	if not fighters.has("left") or not fighters.has("right"):
		return float(START_DISTANCE)
	return absf(float(fighters["right"]["pos"]) - float(fighters["left"]["pos"]))


func distance_int() -> int:
	return int(round(distance()))


func band() -> String:
	return band_of(distance_int())


## A test helper: moves the right fighter so the distance is a whole number.
func set_distance(value: int) -> void:
	var d := clampi(value, 0, MAX_DISTANCE)
	fighters["left"]["pos"] = 0.0
	fighters["right"]["pos"] = float(d)


func round_of() -> int:
	return clampi(clock / ROUND_TICKS + 1, 1, MAX_ROUNDS)


func _signed(value: int) -> String:
	if value > 0:
		return "+" + str(value)
	return str(value)


func _event(who: Dictionary, what: String, detail: String) -> String:
	return "t=%.1f: %s: %s. No roll. %s" % [float(clock) / 10.0, String(who["name"]), what, detail]


func _label(who: Dictionary, text: String) -> String:
	return "PLACEHOLDER: %s: %s" % [String(who["name"]), text]


# --- environment -----------------------------------------------------------


func _env_factor(kind: String, key: String) -> Dictionary:
	var group: Dictionary = env_data.get(kind, {})
	var def: Dictionary = group.get(key, {})
	return {
		"hit": int(def.get("hit", 0)),
		"block": int(def.get("block", 0)),
		"parry": int(def.get("parry", 0)),
		"text": String(def.get("text", key)),
	}


func _factor_line(label: String, text: String, def: Dictionary) -> String:
	return (
		"PLACEHOLDER: %s: %s. Hit %s, block %s, parry %s."
		% [
			label,
			text,
			_signed(int(def.get("hit", 0))),
			_signed(int(def.get("block", 0))),
			_signed(int(def.get("parry", 0))),
		]
	)


func _active_props() -> Array:
	if spot_index == 0 or spots.is_empty() or spot_index >= spots.size():
		return setup.get("props", [])
	return spots[spot_index].get("props", [])


func _prop_state(pid: String) -> String:
	var info: Dictionary = prop_states.get(pid, {})
	return String(info.get("state", "standing"))


func _prop_factor(
	pid: String, attacker: String, band_name: String, for_display: bool
) -> Dictionary:
	var state := _prop_state(pid)
	if state == "standing":
		return {}
	var eff: Dictionary = PROP_EFFECTS.get(pid, {})
	if eff.is_empty() or String(eff.get("state", "")) != state:
		return {}
	var need_band := String(eff.get("band", ""))
	if not need_band.is_empty() and band_name != need_band:
		if not for_display:
			return {}
		return {
			"kind": "prop",
			"text": String(eff.get("text", pid)),
			"hit": 0,
			"block": 0,
			"parry": 0,
			"read": 0,
		}
	var info: Dictionary = prop_states.get(pid, {})
	var side := String(info.get("side", ""))
	if (
		bool(eff.get("side", false))
		and not for_display
		and not attacker.is_empty()
		and side == attacker
	):
		return {}
	return {
		"kind": "prop",
		"text": String(eff.get("text", pid)),
		"hit": int(eff.get("hit", 0)),
		"block": int(eff.get("block", 0)),
		"parry": int(eff.get("parry", 0)),
		"read": 0,
	}


func _env_factors(attacker := "", for_display := false) -> Array:
	var out: Array = []
	var ground: Dictionary = env.get("ground", {})
	var ground_base := String(ground.get("base", "pavement"))
	var ground_key := String(ground.get("condition", "dry"))
	var g := _env_factor("ground", ground_key)
	(
		out
		. append(
			{
				"kind": "ground",
				"text": String(g["text"]) + " " + ground_base,
				"hit": int(g["hit"]),
				"block": int(g["block"]),
				"parry": int(g["parry"]),
				"read": 0,
			}
		)
	)
	var light_key := String(env.get("light", "day"))
	var l := _env_factor("light", light_key)
	(
		out
		. append(
			{
				"kind": "light",
				"text": String(l["text"]),
				"hit": int(l["hit"]),
				"block": int(l["block"]),
				"parry": int(l["parry"]),
				"read": 0,
			}
		)
	)
	for prop_id: Variant in env.get("cover", []):
		var pid := String(prop_id)
		var c := _env_factor("cover", pid)
		(
			out
			. append(
				{
					"kind": "cover",
					"text": String(c["text"]),
					"hit": int(c["hit"]),
					"block": int(c["block"]),
					"parry": int(c["parry"]),
					"read": 0,
				}
			)
		)
	var weather_key := String(env.get("weather", "clear"))
	var w := _env_factor("weather", weather_key)
	(
		out
		. append(
			{
				"kind": "weather",
				"text": String(w["text"]),
				"hit": int(w["hit"]),
				"block": int(w["block"]),
				"parry": int(w["parry"]),
				"read": 0,
			}
		)
	)
	var space_key := String(env.get("space", "open_road"))
	var s := _env_factor("space", space_key)
	(
		out
		. append(
			{
				"kind": "space",
				"text": String(s["text"]),
				"hit": int(s["hit"]),
				"block": int(s["block"]),
				"parry": int(s["parry"]),
				"read": 0,
			}
		)
	)
	var crowd_key := String(env.get("crowd", "quiet"))
	var cr := _env_factor("crowd", crowd_key)
	(
		out
		. append(
			{
				"kind": "crowd",
				"text": String(cr["text"]),
				"hit": int(cr["hit"]),
				"block": int(cr["block"]),
				"parry": int(cr["parry"]),
				"read": int(CROWD_READ.get(crowd_key, 0)),
			}
		)
	)
	if spot_index > 0 or String(env.get("spot", "")) == "second spot":
		(
			out
			. append(
				{
					"kind": "spot",
					"text": "second spot",
					"hit": 0,
					"block": 0,
					"parry": 0,
					"read": 0,
				}
			)
		)
	for pid: Variant in _active_props():
		var pf := _prop_factor(String(pid), attacker, band(), for_display)
		if not pf.is_empty():
			out.append(pf)
	return out


func env_tags(attacker: String) -> Array:
	var tags: Array = []
	for factor: Dictionary in _env_factors(attacker, false):
		var kind := String(factor.get("kind", ""))
		var text := String(factor.get("text", ""))
		var hit := int(factor.get("hit", 0))
		var block := int(factor.get("block", 0))
		var parry := int(factor.get("parry", 0))
		var read := int(factor.get("read", 0))
		if (
			hit == 0
			and block == 0
			and parry == 0
			and read == 0
			and kind != "spot"
			and kind != "prop"
		):
			continue
		if kind == "spot":
			tags.append(text)
			continue
		var tag := "%s %s %s/%s/%s" % [kind, text, _signed(hit), _signed(block), _signed(parry)]
		if read > 0:
			tag += " read " + _signed(-read)
		tags.append(tag)
	return tags


## One plain line per environment factor: spot, ground, light, cover, weather,
## space, crowd and noise, and a moved or broken prop. Every line says what the
## factor does to hit, block, parry and read.
func env_lines() -> Array:
	var out: Array = []
	for factor: Dictionary in _env_factors("", true):
		var kind := String(factor.get("kind", ""))
		var label := kind
		if kind == "crowd":
			label = "crowd and noise"
		var def := {
			"hit": int(factor.get("hit", 0)),
			"block": int(factor.get("block", 0)),
			"parry": int(factor.get("parry", 0)),
		}
		var line := _factor_line(label, String(factor.get("text", "")), def)
		var read := int(factor.get("read", 0))
		if read > 0:
			line = line.trim_suffix(".") + " Read %s." % _signed(-read)
		out.append(line)
	return out


func env_sum(attacker := "") -> Dictionary:
	var total := {"hit": 0, "block": 0, "parry": 0}
	for factor: Dictionary in _env_factors(attacker, false):
		for key: String in total:
			total[key] += int(factor.get(key, 0))
	return total


func _world_who(fid: String) -> Dictionary:
	if fighters.has(fid):
		return fighters[fid]
	if fighters.has("left"):
		return fighters["left"]
	return {"name": "the street"}


func _use_prop(fid: String, pid: String) -> void:
	if not _active_props().has(pid):
		return
	var eff: Dictionary = PROP_EFFECTS.get(pid, {})
	if eff.is_empty() or _prop_state(pid) != "standing":
		return
	var state := String(eff.get("state", "moved"))
	var band_req := String(eff.get("band", ""))
	var side := ""
	if bool(eff.get("side", false)):
		side = fid
	prop_states[pid] = {"state": state, "band": band_req, "side": side}
	if pid == "pond":
		var ground: Dictionary = env.get("ground", {})
		if typeof(ground) == TYPE_DICTIONARY:
			ground["condition"] = "mud"
			env["ground"] = ground
	var who := _world_who(fid)
	var what := "the " + pid + " moves"
	var detail := "The %s is %s." % [pid, state]
	match pid:
		"bin":
			what = "the bin rolls"
			detail = "The bin is moved. It blocks the mid band."
		"lamp":
			what = "the lamp breaks"
			detail = "The lamp is broken. Part of the street is dark."
		"bench":
			what = "the bench tips"
			detail = "The bench is moved. It gives cover to %s." % String(who["name"])
		"car":
			what = "the car shifts"
			detail = "The car is moved. It gives cover to %s." % String(who["name"])
		"fence":
			what = "the fence breaks"
			detail = "The fence is broken. It blocks the close band."
		"hedge":
			what = "the hedge is pulled"
			detail = "The hedge is moved. It gives cover to %s." % String(who["name"])
		"pond":
			what = "the pond is stirred"
			detail = "The pond is moved. The ground turns to mud."
	log.append(_event(who, what, detail))


## Moves the fight to the second spot in the same street. Both fighters keep
## their distance; the second spot brings its own ground, light, cover and
## clutter. A prop already moved or broken never comes back.
func _move_to_second_spot(fid: String) -> void:
	if spot_moved or spots.size() < 2:
		return
	spot_moved = true
	spot_index = 1
	var spot: Dictionary = spots[1]
	var first_props: Array = spots[0].get("props", [])
	var second_props: Array = []
	for pid: Variant in spot.get("props", []):
		var one := String(pid)
		if first_props.has(one) or _prop_state(one) != "standing":
			continue
		second_props.append(one)
	if second_props.is_empty():
		second_props = (spot.get("props", []) as Array).duplicate()
	spot["props"] = second_props
	spot["cover"] = second_props.duplicate()
	env["ground"] = (spot.get("ground", {}) as Dictionary).duplicate(true)
	env["light"] = String(spot.get("light", "day"))
	env["cover"] = second_props.duplicate()
	env["space"] = String(spot.get("space", env.get("space", "open_road")))
	env["spot"] = "second spot"
	env["clutter"] = second_props.duplicate()
	for pid: String in second_props:
		if not prop_states.has(pid):
			prop_states[pid] = {"state": "standing", "band": "", "side": ""}
	var keep_distance := clampi(distance_int(), 0, MAX_DISTANCE)
	fighters["left"]["pos"] = 0.0
	fighters["right"]["pos"] = float(keep_distance)
	var who := _world_who(fid)
	var ground: Dictionary = env.get("ground", {})
	var ground_text := (
		String(ground.get("condition", "dry")) + " " + String(ground.get("base", "pavement"))
	)
	var cover_text := ", ".join(PackedStringArray(second_props))
	log.append(
		_event(
			who,
			"the fight moves",
			(
				"The fight moves to the %s. Ground %s, light %s, cover %s."
				% [
					String(spot.get("name", "second spot")),
					ground_text,
					String(env.get("light", "day")),
					cover_text
				]
			)
		)
	)


func _maybe_move_spot(
	fid: String, staggered: bool, fell: bool, weight_key: String, pushed_edge: bool
) -> void:
	if spot_moved or spots.size() < 2:
		return
	if not (
		staggered or fell or weight_key == "heavy" or pushed_edge or distance_int() >= MAX_DISTANCE
	):
		return
	_move_to_second_spot(fid)


func _crowd_key() -> String:
	return String(env.get("crowd", "quiet"))


func _crowd_transition(new_state: String, who: Dictionary) -> void:
	if _crowd_key() == new_state:
		return
	env["crowd"] = new_state
	var count := 8 if new_state in ["gathered", "shouting", "noisy"] else 0
	crowd_state = {"state": new_state, "count": count}
	var cr := _env_factor("crowd", new_state)
	var read := int(CROWD_READ.get(new_state, 0))
	var what := "the crowd changes"
	var detail := "The crowd is %s." % new_state
	match new_state:
		"gathered":
			what = "the crowd gathers"
			detail = (
				"A crowd gathers. Hit %s, block %s, parry %s."
				% [_signed(int(cr["hit"])), _signed(int(cr["block"])), _signed(int(cr["parry"]))]
			)
		"shouting":
			what = "the crowd shouts"
			detail = (
				"The crowd shouts. Hit %s, block %s, parry %s."
				% [_signed(int(cr["hit"])), _signed(int(cr["block"])), _signed(int(cr["parry"]))]
			)
		"scattered":
			what = "the crowd scatters"
			detail = (
				"The crowd scatters and leaves. Hit %s, block %s, parry %s."
				% [_signed(int(cr["hit"])), _signed(int(cr["block"])), _signed(int(cr["parry"]))]
			)
	if read > 0:
		detail += " Read %s." % _signed(-read)
	log.append(_event(who, what, detail))


func _crowd_on_heavy(fid: String, fell: bool, pushed_edge: bool) -> void:
	var key := _crowd_key()
	var who := _world_who(fid)
	if fell or pushed_edge:
		if key in ["noisy", "gathered", "shouting"]:
			_crowd_transition("scattered", who)
		return
	if key == "quiet" or key == "scattered" or key == "":
		_crowd_transition("gathered", who)
	elif key == "noisy" or key == "gathered":
		_crowd_transition("shouting", who)


func _weather_next(key: String) -> String:
	var next := ""
	match key:
		"clear":
			next = "wind"
		"wind":
			next = "wind_gust"
		"wind_gust":
			next = "gale"
		"rain":
			next = "rain_heavy"
		"rain_heavy":
			next = "downpour"
		"cold":
			next = "sleet"
	return next


func _change_weather(who: Dictionary) -> void:
	var before := String(env.get("weather", "clear"))
	var after := _weather_next(before)
	if after.is_empty() or after == before:
		return
	env["weather"] = after
	var w := _env_factor("weather", after)
	var what := "the weather changes"
	if before in ["rain", "rain_heavy"]:
		what = "the rain gets heavier"
	elif before in ["wind", "wind_gust"] or after in ["wind", "wind_gust", "gale"]:
		what = "the wind changes"
	elif before == "cold":
		what = "the cold turns to sleet"
	var detail := (
		"Weather is now %s. Hit %s, block %s, parry %s."
		% [
			String(w["text"]),
			_signed(int(w["hit"])),
			_signed(int(w["block"])),
			_signed(int(w["parry"])),
		]
	)
	log.append(_event(who, what, detail))


func _change_time(who: Dictionary) -> void:
	var before := time_of_day
	var after := before
	if before == "day":
		after = "dusk"
	elif before == "dusk":
		after = "night"
	if after == before:
		return
	time_of_day = after
	env["light"] = after
	var l := _env_factor("light", after)
	var detail := (
		"The light goes from %s to %s. Hit %s, block %s, parry %s."
		% [
			before,
			after,
			_signed(int(l["hit"])),
			_signed(int(l["block"])),
			_signed(int(l["parry"])),
		]
	)
	log.append(_event(who, "the light changes", detail))


func _tick_world() -> void:
	if creature_mode:
		return
	var who := _world_who("left")
	if clock >= CROWD_GATHER_AT and _crowd_key() == "quiet":
		_crowd_transition("gathered", who)
	if clock >= WEATHER_STEP_AT and weather_step == 0:
		weather_step = 1
		_change_weather(who)
	if clock >= WEATHER_STEP_2_AT and weather_step == 1:
		weather_step = 2
		_change_weather(who)
	if clock >= TIME_STEP_AT and time_step == 0:
		time_step = 1
		_change_time(who)
	if clock >= TIME_STEP_2_AT and time_step == 1:
		time_step = 2
		_change_time(who)


func world_state() -> Dictionary:
	return {
		"spot": spot_index,
		"spot_name": "second spot" if spot_index > 0 else "first spot",
		"ground": (env.get("ground", {}) as Dictionary).duplicate(true),
		"light": String(env.get("light", "day")),
		"props": prop_states.duplicate(true),
		"crowd": crowd_state.duplicate(true),
		"weather": String(env.get("weather", "clear")),
		"time_of_day": time_of_day,
	}


# --- moves built from parts ------------------------------------------------


func base_parts(category := "offence_high") -> Dictionary:
	return {
		"line": "high",
		"angle": "straight",
		"distance": "close",
		"ground": "planted",
		"when": "during",
		"weight": "normal",
		"link": "start",
		"category": category,
	}


func valid_parts(parts: Dictionary) -> bool:
	if not CATEGORY_IDS.has(String(parts.get("category", ""))):
		return false
	for key: String in PART_VALUES:
		if not (PART_VALUES[key] as Array).has(String(parts.get(key, ""))):
			return false
	return true


static func move_id_for(parts: Dictionary) -> String:
	return (
		"|"
		. join(
			PackedStringArray(
				[
					String(parts.get("category", "")),
					String(parts.get("line", "")),
					String(parts.get("angle", "")),
					String(parts.get("distance", "")),
					String(parts.get("ground", "")),
					String(parts.get("when", "")),
					String(parts.get("weight", "")),
					String(parts.get("link", "")),
				]
			)
		)
	)


func table_moves() -> Array:
	var raw: Variant = moves_data.get("moves", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	return raw


func table_move_def(mid: String) -> Dictionary:
	if creature_defs.has(mid):
		return creature_defs[mid]
	for raw: Variant in table_moves():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		if String(entry.get("id", "")) == mid:
			return entry
	return {}


func _rule_int(key: String, fallback: int) -> int:
	return int(move_numbers.get(key, fallback))


func _signal_for(move: Dictionary) -> String:
	if creature_mode and (bool(move.get("plain_tell", false)) or bool(move.get("creature", false))):
		return String(move.get("tell", ""))
	var tell := String(move.get("tell", ""))
	if not tell.is_empty():
		return tell.to_upper()
	var aim := String(move.get("aim", ""))
	if not aim.is_empty():
		return aim.to_upper()
	var parts: Dictionary = move.get("parts", {})
	if String(parts.get("line", "high")) == "high":
		return "HEAD"
	return "BODY"


func _signal_ticks() -> int:
	return maxi(1, _rule_int("signal_ticks", 2))


func _public_tell(fid: String) -> String:
	var f: Dictionary = fighters.get(fid, {})
	if f.is_empty():
		return ""
	if creature_mode:
		if finished:
			return ""
		if fid == "right" and awaiting_creature_pick:
			return creature_pending_tell
		return ""
	if String(f.get("phase", "idle")) != "windup":
		return ""
	var signal_ticks := maxi(1, _signal_ticks() - int(f.get("tell_hide_ticks", 0)))
	if clock - int(f.get("phase_start", 0)) >= signal_ticks:
		return ""
	return String(f.get("tell", ""))


func _table_bands(reach: int) -> Array:
	var out: Array = []
	for band_name: String in BANDS:
		if int(REACH.get(band_name, 0)) <= reach:
			out.append(band_name)
	if out.is_empty():
		out.append("close")
	return out


func _table_move_from_def(def: Dictionary) -> Dictionary:
	if def.is_empty():
		return {}
	var mid := String(def.get("id", ""))
	if mid.is_empty():
		return {}
	var aim := String(def.get("aim", "head"))
	var reach := int(def.get("reach", 0))
	var accuracy := int(def.get("accuracy", 0))
	var name := String(def.get("name", "PLACEHOLDER: " + mid))
	var effect := String(def.get("effect", "strike"))
	var mods := {"hit": accuracy, "block": 0, "parry": 0}
	if effect == "guard":
		mods = {"hit": 0, "block": 10, "parry": 8}
	var dmg_default := maxi(0, int(def.get("damage", _rule_int("damage", 1))))
	var dmg_min := maxi(1, int(def.get("damage_min", dmg_default if dmg_default > 0 else 1)))
	var dmg_max := maxi(dmg_min, int(def.get("damage_max", dmg_default if dmg_default > 0 else 1)))
	var windows := FightClock.windows_for(clock_config, "move", mid, def)
	var stamina_cost := FightClock.move_cost(clock_config, mid, maxi(0, _rule_int("stamina", 0)))
	return {
		"id": "table:" + mid,
		"table_id": mid,
		"name": name,
		"label": name,
		"category": "table",
		"category_name": "PLACEHOLDER: Move Table",
		"parts":
		{
			"line": "high" if aim == "head" else "low",
			"angle": "straight",
			"distance": band_of(reach),
			"ground": "planted",
			"when": "during",
			"weight": "normal",
			"link": "reset",
			"category": "table",
		},
		"windup": int(windows["windup"]),
		"active": int(windows["active"]),
		"recovery": int(windows["recovery"]),
		"stamina": stamina_cost,
		"damage": dmg_max,
		"damage_min": dmg_min,
		"damage_max": dmg_max,
		"plain_tell": bool(def.get("plain_tell", false)),
		"creature": bool(def.get("creature", false)),
		"poise": maxi(0, int(def.get("poise_damage", _rule_int("poise_damage", 1)))),
		"poise_cost": maxi(0, int(def.get("poise", 0))),
		"aim": aim,
		"tell": String(def.get("tell", aim.to_upper())),
		"kind": String(def.get("kind", "")),
		"line": String(def.get("line", "")),
		"beats": String(def.get("beats", "")),
		"beaten_by": String(def.get("beaten_by", "")),
		"accuracy": accuracy,
		"block_base": int(def.get("block", 30)),
		"special": String(def.get("special", "")),
		"stat": "might",
		"skill": STRIKE_SKILL,
		"bands": _table_bands(reach),
		"effect": effect,
		"requires": "",
		"reach": reach,
		"mods": mods,
		"table": true,
	}


## Builds one move from its parts. No move is ever read from a stored list.
## The plain name comes from the same parts, so two moves with one part changed
## have different names and different ids.
func build_move(parts: Dictionary) -> Dictionary:
	if not valid_parts(parts):
		return {}
	var category := String(parts["category"])
	var def: Dictionary = categories_data.get("categories", {}).get(category, {})
	if def.is_empty():
		return {}
	var name := (
		"PLACEHOLDER: %s - %s %s %s %s, %s, %s, %s"
		% [
			String(def.get("name", category)).trim_prefix("PLACEHOLDER: "),
			String(parts["line"]),
			String(parts["angle"]),
			String(parts["distance"]),
			String(parts["ground"]),
			String(parts["when"]),
			String(parts["weight"]),
			String(parts["link"]),
		]
	)
	var bands: Array = def.get("bands", BANDS)
	var reach_key := "close"
	var far_band := String(bands[bands.size() - 1]) if not bands.is_empty() else "close"
	reach_key = far_band
	var windows := FightClock.windows_for(clock_config, "category", category, def)
	return {
		"id": move_id_for(parts),
		"name": name,
		"label": name,
		"category": category,
		"category_name": String(def.get("name", category)),
		"parts": parts.duplicate(true),
		"windup": int(windows["windup"]),
		"active": int(windows["active"]),
		"recovery": int(windows["recovery"]),
		"stamina": int(def.get("stamina", 1)),
		"damage": int(def.get("damage", 1)),
		"poise": int(def.get("poise", 1)),
		"stat": String(def.get("stat", "might")),
		"skill": String(def.get("skill", STRIKE_SKILL)),
		"bands": bands.duplicate(),
		"effect": String(def.get("effect", "strike")),
		"requires": String(def.get("requires", "")),
		"reach": int(REACH.get(reach_key, 0)),
		"mods": def.get("mods", {"hit": 0, "block": 0, "parry": 0}).duplicate(),
	}


func _offer_bases(fid: String, stage: String) -> Array:
	var line_top := style_top(fid, "line")
	var alt_line := "low" if line_top != "low" else "high"
	var bases: Array = []
	if stage == "start":
		bases = [
			{
				"line": "high",
				"angle": "straight",
				"distance": "close",
				"ground": "planted",
				"when": "before",
				"weight": "normal",
				"link": "follow",
				"category": "offence_high"
			},
			{
				"line": "low",
				"angle": "side",
				"distance": "close",
				"ground": "step",
				"when": "during",
				"weight": "light",
				"link": "start",
				"category": "offence_low"
			},
			{
				"line": "high",
				"angle": "straight",
				"distance": "close",
				"ground": "planted",
				"when": "before",
				"weight": "light",
				"link": "reset",
				"category": "defence_high"
			},
			{
				"line": "low",
				"angle": "side",
				"distance": "close",
				"ground": "planted",
				"when": "during",
				"weight": "normal",
				"link": "follow",
				"category": "defence_low"
			},
			{
				"line": "high",
				"angle": "arc",
				"distance": "mid",
				"ground": "planted",
				"when": "during",
				"weight": "normal",
				"link": "start",
				"category": "magic"
			},
			{
				"line": "low",
				"angle": "straight",
				"distance": "close",
				"ground": "planted",
				"when": "after",
				"weight": "heavy",
				"link": "start",
				"category": "powerful"
			},
			{
				"line": "high",
				"angle": "side",
				"distance": "near",
				"ground": "step",
				"when": "during",
				"weight": "normal",
				"link": "follow",
				"category": "surroundings"
			},
			{
				"line": alt_line,
				"angle": "straight",
				"distance": "near",
				"ground": "step",
				"when": "after",
				"weight": "normal",
				"link": "follow",
				"category": "offence_high"
			},
			{
				"line": alt_line,
				"angle": "arc",
				"distance": "near",
				"ground": "planted",
				"when": "before",
				"weight": "light",
				"link": "reset",
				"category": "offence_low"
			},
			{
				"line": "low",
				"angle": "arc",
				"distance": "close",
				"ground": "slide",
				"when": "during",
				"weight": "light",
				"link": "follow",
				"category": "defence_low"
			},
			{
				"line": "high",
				"angle": "arc",
				"distance": "close",
				"ground": "planted",
				"when": "before",
				"weight": "normal",
				"link": "start",
				"category": "sacred"
			},
			{
				"line": "high",
				"angle": "straight",
				"distance": "near",
				"ground": "planted",
				"when": "during",
				"weight": "normal",
				"link": "follow",
				"category": "weapon"
			},
		]
	elif stage == "middle":
		bases = [
			{
				"line": "low",
				"angle": "side",
				"distance": "close",
				"ground": "step",
				"when": "during",
				"weight": "light",
				"link": "follow",
				"category": "offence_high"
			},
			{
				"line": "low",
				"angle": "straight",
				"distance": "close",
				"ground": "planted",
				"when": "after",
				"weight": "normal",
				"link": "follow",
				"category": "offence_low"
			},
			{
				"line": "high",
				"angle": "side",
				"distance": "near",
				"ground": "planted",
				"when": "during",
				"weight": "light",
				"link": "reset",
				"category": "defence_high"
			},
			{
				"line": "low",
				"angle": "straight",
				"distance": "near",
				"ground": "step",
				"when": "before",
				"weight": "normal",
				"link": "follow",
				"category": "defence_low"
			},
			{
				"line": "high",
				"angle": "straight",
				"distance": "close",
				"ground": "planted",
				"when": "during",
				"weight": "heavy",
				"link": "follow",
				"category": "powerful"
			},
			{
				"line": "low",
				"angle": "arc",
				"distance": "mid",
				"ground": "planted",
				"when": "after",
				"weight": "normal",
				"link": "start",
				"category": "sacred"
			},
			{
				"line": "low",
				"angle": "side",
				"distance": "close",
				"ground": "planted",
				"when": "before",
				"weight": "normal",
				"link": "reset",
				"category": "weapon"
			},
		]
	else:
		bases = [
			{
				"line": "high",
				"angle": "straight",
				"distance": "close",
				"ground": "planted",
				"when": "after",
				"weight": "heavy",
				"link": "follow",
				"category": "offence_high"
			},
			{
				"line": "low",
				"angle": "side",
				"distance": "close",
				"ground": "step",
				"when": "before",
				"weight": "normal",
				"link": "follow",
				"category": "offence_low"
			},
			{
				"line": "high",
				"angle": "straight",
				"distance": "close",
				"ground": "planted",
				"when": "during",
				"weight": "light",
				"link": "follow",
				"category": "defence_high"
			},
			{
				"line": "low",
				"angle": "arc",
				"distance": "near",
				"ground": "planted",
				"when": "after",
				"weight": "light",
				"link": "reset",
				"category": "defence_low"
			},
			{
				"line": "low",
				"angle": "arc",
				"distance": "far",
				"ground": "planted",
				"when": "during",
				"weight": "heavy",
				"link": "start",
				"category": "magic"
			},
		]
	return bases


## Offers are generated from parts and shaped a little by the fighter's style.
func offers_for(fid: String, stage: String) -> Array:
	var f: Dictionary = fighters.get(fid, {})
	if f.is_empty():
		return []
	var out: Array = []
	var seen := {}
	var style_line := style_top(fid, "line")
	var style_dist := style_top(fid, "distance")
	var style_weight := style_top(fid, "weight")
	var bases := _offer_bases(fid, stage)
	for i in bases.size():
		var parts: Dictionary = (bases[i] as Dictionary).duplicate(true)
		if i % 2 == 1:
			if style_line != "":
				parts["line"] = style_line
			if style_dist != "":
				parts["distance"] = style_dist
			if style_weight != "":
				parts["weight"] = style_weight
		if not valid_parts(parts):
			parts = (bases[i] as Dictionary).duplicate(true)
		var move := build_move(parts)
		if move.is_empty():
			continue
		var mid := String(move["id"])
		if seen.has(mid):
			parts["angle"] = "arc" if String(parts["angle"]) != "arc" else "side"
			move = build_move(parts)
			mid = String(move["id"])
		seen[mid] = true
		var card := _move_card(fid, move, _picked_ids(fid).has(mid))
		card["stage"] = stage
		card["action"] = "fight_pick"
		card["payload"] = {"id": mid}
		out.append(card)
	return out


func _offer_card(fid: String, stage: String, move_id: String) -> Dictionary:
	for card: Dictionary in offers_for(fid, stage):
		if String(card.get("id", "")) == move_id:
			return card
	return {}


func _requirement_reason(fid: String, move: Dictionary) -> String:
	var f: Dictionary = fighters.get(fid, {})
	var requires := String(move.get("requires", ""))
	if requires == "weapon" and String(f.get("weapon", "")).is_empty():
		return "needs a weapon"
	if requires == "sacred":
		var has_condition := not (f.get("conditions", []) as Array).is_empty()
		if not has_condition:
			return "needs a sacred condition"
	return ""


# gdlint: disable=max-returns
func _move_check(fid: String, move: Dictionary) -> Dictionary:
	var f: Dictionary = fighters.get(fid, {})
	if finished:
		return {"ok": false, "reason": "the fight is over"}
	if f.is_empty():
		return {"ok": false, "reason": "no such fighter"}
	if bool(f["staggered"]):
		return {"ok": false, "reason": "staggered"}
	if bool(f["down"]):
		return {"ok": false, "reason": "down"}
	if String(f["phase"]) != "idle":
		return {"ok": false, "reason": "no window"}
	var require := _requirement_reason(fid, move)
	if not require.is_empty():
		return {"ok": false, "reason": require}
	if int(f["stamina"]) < int(move.get("stamina", 0)):
		return {"ok": false, "reason": "not enough stamina"}
	if int(move.get("reach", 0)) < distance_int():
		return {"ok": false, "reason": "out of reach"}
	if int(move.get("poise_cost", 0)) > int(f["poise"]):
		return {"ok": false, "reason": "not enough poise"}
	return {"ok": true, "reason": ""}


func _move_card(fid: String, move: Dictionary, picked: bool) -> Dictionary:
	var pct := percent_for_move(fid, move)
	var reason := _requirement_reason(fid, move)
	var ok := reason.is_empty()
	if finished:
		ok = false
		reason = "the fight is over"
	if picked:
		ok = false
		reason = "already picked"
	return {
		"id": String(move["id"]),
		"name": String(move["name"]),
		"label": String(move["label"]),
		"category": String(move["category"]),
		"category_name": String(move["category_name"]),
		"parts": move["parts"].duplicate(true),
		"windup": int(move["windup"]),
		"active": int(move["active"]),
		"recovery": int(move["recovery"]),
		"stamina": int(move["stamina"]),
		"percents": pct,
		"percent_line": percent_line(pct),
		"disabled": not ok,
		"reason": reason,
	}


static func percent_line(pct: Dictionary) -> String:
	var line := (
		"Hit %d%% / block %d%% / parry %d%%"
		% [
			int(pct.get("hit", 0)),
			int(pct.get("block", 0)),
			int(pct.get("parry", 0)),
		]
	)
	var tags: Array = pct.get("env_tags", [])
	if not tags.is_empty():
		line += " | " + ", ".join(PackedStringArray(tags))
	if String(pct.get("factor", "none")) != "none":
		var factor_line := String(pct.get("factor_line", ""))
		if not factor_line.is_empty():
			line += " | " + factor_line
	return line


# --- percents --------------------------------------------------------------


func _skill_level(fid: String, sid: String) -> int:
	var f: Dictionary = fighters.get(fid, {})
	return int(f.get("skills", {}).get(sid, 0))


## What the progress skill adds right now. Only players carry progress skills;
## the opponent and the training partner have level 1, so their bonus is 0.
func _progress_bonus(fid: String, sid: String) -> int:
	var f: Dictionary = fighters.get(fid, {})
	if bool(f.get("npc", false)):
		return 0
	return Progress.bonus_in(f.get("progress_skills", {}), sid, progress_data)


## One real fight action gives experience to one skill. A level up prints one
## short line in the fight log and nothing else. Earned experience stays on the
## fight copy until the server records a finished fight.
func _refresh_tier_growth(fid: String, f: Dictionary) -> void:
	if f.is_empty() or bool(f.get("npc", false)):
		f["tier_growth"] = {}
		return
	f["tier_growth"] = Tiers.combat_growth(f, tiers_data)


func _tier_growth(fid: String) -> Dictionary:
	var f: Dictionary = fighters.get(fid, {})
	var growth: Variant = f.get("tier_growth", {})
	return growth if typeof(growth) == TYPE_DICTIONARY else {}


func _tier_damage(fid: String) -> int:
	return maxi(0, int(_tier_growth(fid).get("damage_bonus", 0)))


func _enemy_damage(fid: String) -> int:
	var f: Dictionary = fighters.get(fid, {})
	return maxi(0, int(f.get("strong_damage_bonus", 0)))


## The best fight skill a body carries, capped to the five tier steps.
func _awareness_combat_level(f: Dictionary) -> int:
	var best := 1
	var raw: Variant = f.get("skills", {})
	if typeof(raw) == TYPE_DICTIONARY:
		for sid: Variant in (raw as Dictionary):
			best = maxi(best, int((raw as Dictionary).get(sid, 1)))
	return clampi(best, 1, 5)


## The server's awareness read for one incoming attack. `roll_override` lets a
## headless check name the chance roll; the fight itself draws from its own
## seeded stream, apart from the hit and damage stream.
func awareness_read(
	defender_id: String,
	attacker_id: String,
	move: Dictionary = {},
	roll_override := -1
) -> Dictionary:
	if not fighters.has(defender_id) or not fighters.has(attacker_id):
		return {}
	var cfg: Dictionary = awareness_data if not awareness_data.is_empty() else Awareness.load_config()
	if cfg.is_empty():
		return {}
	var defender: Dictionary = fighters[defender_id]
	var attacker: Dictionary = fighters[attacker_id]
	var attack_skill := String(move.get("skill", ""))
	if attack_skill.is_empty():
		var action_id := String(attacker.get("action_id", ""))
		if not action_id.is_empty():
			attack_skill = String(_action_info(attacker_id, action_id).get("skill", STRIKE_SKILL))
	if attack_skill.is_empty():
		attack_skill = STRIKE_SKILL
	var defend_skill := Awareness.defending_skill(attack_skill, cfg)
	var tiers_cfg: Dictionary = tiers_data if not tiers_data.is_empty() else Tiers.load_config()
	var notice_skill := String(cfg.get("skill_ids", {}).get("notice", "notice"))
	var defender_state := {
		"balance": int(defender.get("balance", 0)),
		"wits": int(defender.get("stats", {}).get("wits", 0)),
		"combat_level": _awareness_combat_level(defender),
		"defend_level": clampi(
			Progress.level_of(defender, defend_skill, progress_data), 1, 5
		),
		"defend_tier": Tiers.tier_of(defender, defend_skill, tiers_cfg),
		"notice_tier": Tiers.tier_of(defender, notice_skill, tiers_cfg),
	}
	var attacker_state := {
		"skill_level": _skill_level(attacker_id, attack_skill),
		"tier_strength": int(attacker.get("tier_strength", 1)),
	}
	var cover_raw: Variant = env.get("cover", [])
	var cover_count := 0
	if typeof(cover_raw) == TYPE_ARRAY:
		cover_count = (cover_raw as Array).size()
	elif typeof(cover_raw) == TYPE_INT or typeof(cover_raw) == TYPE_FLOAT:
		cover_count = int(cover_raw)
	var env_state := {
		"weather": String(env.get("weather", "clear")),
		"light": String(env.get("light", "day")),
		"footing": String(env.get("ground", {}).get("condition", "dry")),
		"space": String(env.get("space", "open_road")),
		"cover": cover_count,
		"walls": maxi(0, int(env.get("walls", 0))),
		"distance": band(),
		"timing": String(attacker.get("phase", "idle")),
	}
	var roll := roll_override
	if roll <= 0:
		roll = awareness_rng.randi_range(1, 100)
	return Awareness.read(defender_state, attacker_state, env_state, roll, cfg)


## One awareness answer to a landed blow that no legacy guard stopped. Slip and
## catch stop the hit; half-catch cuts the harm; take lands full. Every read
## says its result and reasons in plain words for the log.
func _awareness_defend(
	attacker_id: String,
	defender_id: String,
	move: Dictionary,
	label: String
) -> Dictionary:
	var reading := awareness_read(defender_id, attacker_id, move)
	if reading.is_empty():
		return {
			"outcome": "take",
			"handled": false,
			"note": "",
			"damage_percent": 100,
			"poise_percent": 100,
			"min_damage": 0,
			"min_poise": 0,
		}
	var cfg: Dictionary = awareness_data if not awareness_data.is_empty() else Awareness.load_config()
	var attacker: Dictionary = fighters[attacker_id]
	var defender: Dictionary = fighters[defender_id]
	var outcome := String(reading.get("outcome", "take"))
	var is_you := not bool(defender.get("npc", false))
	var line := Awareness.outcome_line(
		cfg,
		outcome,
		is_you,
		String(defender.get("name", defender_id)),
		String(attacker.get("name", attacker_id)),
		label,
		String(reading.get("reason_line", ""))
	)
	var handled := outcome == "slip" or outcome == "catch"
	if handled:
		if outcome == "slip":
			attacker["open"] = true
			_widen_recovery(attacker, 2)
		log.append(_event(attacker, "awareness read", line))
		_award_awareness_use(defender_id, attacker_id)
		return {
			"outcome": outcome,
			"handled": true,
			"note": "",
			"damage_percent": 0,
			"poise_percent": 0,
			"min_damage": 0,
			"min_poise": 0,
		}
	log.append(_event(attacker, "awareness read", line))
	if outcome == "half":
		_award_awareness_use(defender_id, attacker_id)
	return {
		"outcome": outcome,
		"handled": false,
		"note": line,
		"damage_percent": int(reading.get("damage_percent", 100)),
		"poise_percent": int(reading.get("poise_percent", 100)),
		"min_damage": int(reading.get("min_damage", 0)),
		"min_poise": int(reading.get("min_poise", 0)),
	}


## A successful read raises the skills that shape awareness, like every other
## skill. The skills and proof event come from fight/awareness.json.
func _award_awareness_use(defender_id: String, attacker_id: String) -> void:
	if not fighters.has(defender_id):
		return
	var cfg: Dictionary = awareness_data if not awareness_data.is_empty() else Awareness.load_config()
	var practice: Variant = cfg.get("practice", {})
	if typeof(practice) != TYPE_DICTIONARY:
		return
	var skills: Variant = (practice as Dictionary).get("skills", [])
	if typeof(skills) == TYPE_ARRAY:
		for raw: Variant in skills:
			var sid := String(raw)
			if not sid.is_empty():
				_award_skill(defender_id, sid)
	var proof_event := String((practice as Dictionary).get("proof_event", ""))
	if not proof_event.is_empty():
		var defend_skill := String(cfg.get("skill_ids", {}).get("defending", "guarding"))
		_note_fight_proof(defender_id, defend_skill, proof_event, attacker_id)


## One proof event from an accepted fight action. The server names the act.
func _note_fight_proof(fid: String, sid: String, event: String, other_id: String) -> void:
	if not fighters.has(fid):
		return
	var f: Dictionary = fighters[fid]
	if bool(f.get("npc", false)):
		return
	var other: Dictionary = fighters.get(other_id, {})
	var action_tier := clampi(int(other.get("tier_strength", 1)), 1, Tiers.MAX_TIER)
	var result: Dictionary = Tiers.note_proof(
		f, sid, event, {"action_tier": action_tier}, tiers_data
	)
	if not bool(result.get("changed", false)):
		return
	f["tier_earned"] = int(f.get("tier_earned", 0)) + 1
	_refresh_tier_growth(fid, f)
	if bool(result.get("rose", false)):
		var line := String(result.get("line", ""))
		if not line.is_empty():
			log.append(_event(f, "tier up", line))


func _award_skill(fid: String, sid: String, amount := 1) -> void:
	if not fighters.has(fid):
		return
	var f: Dictionary = fighters[fid]
	if bool(f.get("npc", false)):
		return
	var cap := Caps.normalize(f.get("skill_cap", {}))
	if server_now >= 0.0 and Caps.at_cap(cap, server_now):
		f["skill_cap"] = cap
		log.append(_event(f, "skill cap", Caps.CAP_LINE))
		return
	var result := {"changed": false, "rose": false, "lines": []}
	var can_progress := Progress.level_of(f, sid, progress_data) < Progress.max_level(progress_data)
	if can_progress:
		result = Progress.award(f, sid, amount, progress_data)
		if bool(result.get("changed", false)):
			if server_now >= 0.0:
				Caps.record(cap, server_now)
				f["skill_cap"] = cap
			f["progress_earned"] = int(f.get("progress_earned", 0)) + amount
			for raw_line: Variant in result.get("lines", []):
				log.append(_event(f, "level up", String(raw_line)))
			if bool(result.get("rose", false)) and sid == "enduring":
				var gained := int(result.get("level", 1)) - int(result.get("before_level", 1))
				if gained > 0:
					f["health_max"] = int(f["health_max"]) + gained
	# Tiers also rise by practice, with a smaller gain when the act is easy.
	if Tiers.skill_def(sid, tiers_data).is_empty():
		return
	var other: Dictionary = fighters.get(opponent_of(fid), {})
	var action_tier := clampi(int(other.get("tier_strength", 1)), 1, Tiers.MAX_TIER)
	var before_health_max := int(f.get("health_max", Rules.HEALTH_MAX))
	var practiced: Dictionary = Tiers.practice(
		f, sid, {"action_tier": action_tier}, tiers_data
	)
	if bool(practiced.get("changed", false)):
		f["tier_earned"] = int(f.get("tier_earned", 0)) + 1
		_refresh_tier_growth(fid, f)
		if bool(practiced.get("rose", false)) and sid == "enduring":
			var new_health := Rules.HEALTH_MAX + Progress.bonus_in(
				f.get("progress_skills", {}), "enduring", progress_data
			) + int(_tier_growth(fid).get("health_bonus", 0))
			var extra := maxi(0, new_health - before_health_max)
			if extra > 0:
				f["health_max"] = new_health
		var tier_line := String(practiced.get("line", ""))
		if bool(practiced.get("rose", false)) and not tier_line.is_empty():
			log.append(_event(f, "tier up", tier_line))


# gdlint: disable=max-returns
func _action_info(fid: String, action_id: String) -> Dictionary:
	var f: Dictionary = fighters.get(fid, {})
	var info := {
		"kind": "unknown",
		"category": "",
		"move": {},
		"stat": "might",
		"skill": STRIKE_SKILL,
		"skill_level": 0,
		"effect": "none",
		"damage": 0,
		"poise": 0,
		"stamina": 0,
		"reach": 0,
		"bands": BANDS,
		"mods": {"hit": 0, "block": 0, "parry": 0},
		"label": action_id,
		"requires": "",
	}
	if action_id == "close" or action_id == "back_off":
		info["kind"] = "move"
		info["effect"] = "close" if action_id == "close" else "back_off"
		info["label"] = "close" if action_id == "close" else "back off"
		info["move"] = build_move(base_parts("surroundings"))
		info["move"]["effect"] = "close" if action_id == "close" else "back_off"
		info["move"]["name"] = "PLACEHOLDER: " + String(info["label"])
		info["move"]["label"] = String(info["label"])
		info["move"]["windup"] = 2
		info["move"]["active"] = 2
		info["move"]["recovery"] = 2
		info["move"]["stamina"] = 0
		info["move"]["reach"] = MAX_DISTANCE
		return info
	if action_id == "brace":
		info["kind"] = "guard"
		info["effect"] = "guard"
		info["label"] = "brace"
		info["move"] = build_move(base_parts("defence_high"))
		info["move"]["effect"] = "guard"
		info["move"]["name"] = "PLACEHOLDER: brace"
		info["move"]["label"] = "brace"
		info["move"]["windup"] = 2
		info["move"]["active"] = 4
		info["move"]["recovery"] = 4
		info["move"]["stamina"] = 0
		info["move"]["reach"] = MAX_DISTANCE
		info["mods"] = {"hit": 0, "block": 10, "parry": 8}
		return info
	if action_id == "talk":
		info["kind"] = "talk"
		info["effect"] = "talk"
		info["stat"] = "nerve"
		info["skill"] = "talk"
		info["skill_level"] = maxi(1, int(f.get("talk_level", 1)))
		info["label"] = "talk"
		info["move"] = build_move(base_parts("sacred"))
		info["move"]["requires"] = ""
		info["move"]["effect"] = "talk"
		info["move"]["name"] = "PLACEHOLDER: talk"
		info["move"]["label"] = "talk"
		info["move"]["windup"] = 4
		info["move"]["active"] = 2
		info["move"]["recovery"] = 6
		info["move"]["stamina"] = 1
		info["move"]["damage"] = 0
		info["move"]["reach"] = MAX_DISTANCE
		return info
	if action_id == "strike":
		var move := build_move(base_parts("offence_high"))
		info["kind"] = "attack"
		info["category"] = "offence_high"
		info["move"] = move
		info["effect"] = "strike"
		info["stat"] = "might"
		info["skill"] = STRIKE_SKILL
		info["skill_level"] = _skill_level(fid, STRIKE_SKILL)
		info["damage"] = int(move["damage"])
		info["poise"] = int(move["poise"])
		info["stamina"] = int(move["stamina"])
		info["reach"] = int(move["reach"])
		info["bands"] = move["bands"]
		info["mods"] = move["mods"]
		info["label"] = String(move["name"])
		return info
	if action_id.begins_with("skill:"):
		var sid := action_id.trim_prefix("skill:")
		var def := _skill_def(sid)
		if def.is_empty() or not f.get("skills", {}).has(sid):
			return info
		var level := _skill_level(fid, sid)
		info["kind"] = "attack" if String(def.get("effect", "strike")) == "strike" else "mend"
		info["effect"] = String(def.get("effect", "strike"))
		info["stat"] = String(def.get("stat", "might"))
		info["skill"] = sid
		info["skill_level"] = level
		info["damage"] = int(def.get("damage", 1))
		info["poise"] = 1
		info["stamina"] = 1
		info["bands"] = def.get("bands", BANDS)
		info["reach"] = int(REACH.get(String((def.get("bands", BANDS) as Array)[-1]), 0))
		info["mods"] = {"hit": 5, "block": 0, "parry": 0}
		info["label"] = String(def.get("name", sid))
		info["category"] = "magic" if sid == "shoot" else "offence_low"
		info["move"] = build_move(base_parts(String(info["category"])))
		info["move"]["requires"] = ""
		info["move"]["name"] = "PLACEHOLDER: " + sid
		info["move"]["label"] = String(info["label"])
		info["move"]["effect"] = String(info["effect"])
		info["move"]["windup"] = 7
		info["move"]["active"] = 3
		info["move"]["recovery"] = 5
		info["move"]["skill"] = sid
		info["move"]["stat"] = String(info["stat"])
		info["move"]["bands"] = (info["bands"] as Array).duplicate()
		info["move"]["reach"] = int(info["reach"])
		info["move"]["stamina"] = 1
		return info
	if action_id.begins_with("item:"):
		var iid := action_id.trim_prefix("item:")
		var def: Dictionary = items_data.get("items", {}).get(iid, {})
		if def.is_empty():
			return info
		info["label"] = String(def.get("label", iid))
		info["move"] = build_move(base_parts("surroundings"))
		info["move"]["name"] = "PLACEHOLDER: use " + iid
		info["move"]["label"] = String(info["label"])
		info["move"]["effect"] = String(def.get("effect", "steady"))
		info["move"]["windup"] = 4
		info["move"]["active"] = 2
		info["move"]["recovery"] = 4
		info["move"]["stamina"] = 0
		info["move"]["reach"] = MAX_DISTANCE
		if String(def.get("effect", "")) == "throw":
			info["kind"] = "attack"
			info["effect"] = "throw"
			info["stat"] = String(def.get("stat", "might"))
			info["skill"] = STRIKE_SKILL
			info["skill_level"] = 1
			info["damage"] = int(def.get("damage", 1))
			info["poise"] = 1
			info["bands"] = def.get("bands", BANDS)
			info["reach"] = MAX_DISTANCE
			info["mods"] = {"hit": int(def.get("bonus", 0)) * 4, "block": 0, "parry": 0}
			info["category"] = "surroundings"
			info["move"]["damage"] = int(info["damage"])
			info["move"]["bands"] = BANDS.duplicate()
		else:
			info["kind"] = "steady"
			info["effect"] = "steady"
		return info
	if action_id.begins_with("prop:"):
		var pid := action_id.trim_prefix("prop:")
		var def := _prop_def(pid)
		if def.is_empty():
			return info
		info["label"] = String(def.get("action", pid))
		info["move"] = build_move(base_parts("surroundings"))
		info["move"]["name"] = "PLACEHOLDER: " + String(info["label"]).trim_prefix("PLACEHOLDER: ")
		info["move"]["label"] = String(info["label"])
		info["move"]["windup"] = 6
		info["move"]["active"] = 3
		info["move"]["recovery"] = 5
		info["move"]["stamina"] = 1
		info["move"]["reach"] = int(REACH.get(String((def.get("bands", BANDS) as Array)[-1]), 0))
		info["move"]["band"] = def.get("bands", BANDS)
		if String(def.get("effect", "strike")) == "guard":
			info["kind"] = "guard"
			info["effect"] = "guard"
			info["move"]["effect"] = "guard"
			info["mods"] = {
				"hit": 0,
				"block": int(def.get("defence", 2)) * 4,
				"parry": int(def.get("defence", 2)) * 2
			}
		else:
			info["kind"] = "attack"
			info["effect"] = "prop"
			info["category"] = "surroundings"
			info["stat"] = String(def.get("stat", "might"))
			info["skill"] = STRIKE_SKILL
			info["skill_level"] = _skill_level(fid, STRIKE_SKILL)
			info["damage"] = int(def.get("damage", 1))
			info["poise"] = int(def.get("poise", 1))
			info["bands"] = def.get("bands", BANDS)
			info["reach"] = int(REACH.get(String((def.get("bands", BANDS) as Array)[-1]), 0))
			info["mods"] = {"hit": int(def.get("bonus", 0)) * 4, "block": 0, "parry": 0}
			info["move"]["damage"] = int(info["damage"])
			info["move"]["bands"] = (def.get("bands", BANDS) as Array).duplicate()
		return info
	if action_id.begins_with("table:"):
		var tid := action_id.trim_prefix("table:")
		var def := table_move_def(tid)
		var table_move := _table_move_from_def(def)
		if table_move.is_empty():
			return info
		info["category"] = "table"
		info["move"] = table_move
		info["effect"] = String(table_move.get("effect", "strike"))
		info["kind"] = "guard" if String(info["effect"]) == "guard" else "attack"
		info["stat"] = "might"
		info["skill"] = STRIKE_SKILL
		info["skill_level"] = _skill_level(fid, STRIKE_SKILL)
		info["damage"] = int(table_move["damage"])
		info["poise"] = int(table_move["poise"])
		info["stamina"] = int(table_move["stamina"])
		info["reach"] = int(table_move["reach"])
		info["bands"] = (table_move["bands"] as Array).duplicate()
		info["mods"] = (table_move["mods"] as Dictionary).duplicate()
		info["label"] = String(table_move["name"])
		return info
	if action_id.begins_with("move:"):
		var mid := action_id.trim_prefix("move:")
		var move: Dictionary = f.get("chosen_moves", {}).get(mid, {})
		if move.is_empty():
			return info
		info["kind"] = "guard" if String(move.get("effect", "strike")) == "guard" else "attack"
		info["category"] = String(move.get("category", ""))
		info["move"] = move
		info["effect"] = String(move.get("effect", "strike"))
		info["stat"] = String(move.get("stat", "might"))
		info["skill"] = String(move.get("skill", STRIKE_SKILL))
		info["skill_level"] = _skill_level(fid, String(info["skill"]))
		info["damage"] = int(move.get("damage", 1))
		info["poise"] = int(move.get("poise", 1))
		info["stamina"] = int(move.get("stamina", 1))
		info["reach"] = int(move.get("reach", 0))
		info["bands"] = move.get("bands", BANDS)
		info["mods"] = move.get("mods", {"hit": 0, "block": 0, "parry": 0})
		info["label"] = String(move.get("name", mid))
		info["requires"] = String(move.get("requires", ""))
		if String(move.get("category", "")) == "surroundings":
			info["damage"] = maxi(1, int(info["damage"]))
		return info
	return info


## How much the previous move changes this one. A good link raises the percent;
## a repeated line or the same beat lowers it. One plain line for the button.
func link_delta(fid: String, move: Dictionary) -> Dictionary:
	return Odds.link_delta(fighters.get(fid, {}), move)


func _lateness() -> int:
	return 0


func _timing_ok(move: Dictionary, other_phase: String) -> bool:
	if creature_mode:
		return true
	var when := String(move.get("parts", {}).get("when", "during"))
	if when == "before":
		return other_phase == "windup"
	if when == "after":
		return other_phase == "recovery"
	return other_phase == "idle" or other_phase == "active"


func _odds_table_defs() -> Dictionary:
	var defs := {}
	for raw: Variant in table_moves():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var mid := String(entry.get("id", ""))
		if not mid.is_empty():
			defs[mid] = entry
	for cid: String in creature_defs:
		defs[cid] = creature_defs[cid]
	return defs


## The time-in-window factor and the stamina factor for one fighter, read
## from the move clock. Both are 1.0 at full. The view never computes these.
func odds_clock_factors(fid: String, other: Dictionary = {}) -> Dictionary:
	var f: Dictionary = fighters.get(fid, {})
	if f.is_empty():
		return {"time_factor": {"hit": 1.0, "block": 1.0}, "stamina_factor": 1.0}
	var other_dict: Dictionary = (
		other if not other.is_empty() else fighters.get(opponent_of(fid), {})
	)
	var phase := String(f.get("phase", "idle"))
	var progress := 0.0
	if phase != "idle":
		progress = FightClock.phase_progress(
			int(f.get("phase_start", 0)), int(f.get("phase_end", 0)), clock
		)
	var time := FightClock.time_factor(
		clock_config, phase, progress, String(other_dict.get("phase", "idle"))
	)
	var pool := maxi(1, int(f.get("stamina_max", FightClock.pool_of(clock_config, STAMINA_MAX))))
	var stamina := FightClock.stamina_factor(
		clock_config, int(f.get("stamina", pool)), pool
	)
	return {"time_factor": time, "stamina_factor": stamina}


## The one source of the shown and rolled percents. The pure function in
## game/fight/odds.gd computes both numbers; fight.gd only supplies the state.
func _percent_core(
	fid: String,
	info: Dictionary,
	overrides: Dictionary = {},
	other_override: Dictionary = {}
) -> Dictionary:
	if not fighters.has(fid):
		return {"hit": 0, "land": 0, "block": 0, "parry": 0, "lines": []}
	var other_id := opponent_of(fid)
	if not fighters.has(other_id):
		return {"hit": 0, "land": 0, "block": 0, "parry": 0, "lines": []}
	var f: Dictionary = fighters[fid]
	var other: Dictionary = (
		other_override if not other_override.is_empty() else fighters[other_id]
	)
	var reading_bonus := 0
	if creature_mode and fid == "left":
		reading_bonus = int(f.get("creature_read_bonus", 0))
	var clock_factors := odds_clock_factors(fid, other)
	var growth: Dictionary = f.get("tier_growth", {})
	var state := {
		"band": band(),
		"distance": distance_int(),
		"tier_hit": int(growth.get("hit_bonus", 0)),
		"tier_guard": int(growth.get("guard_bonus", 0)),
		"unique_relief": int(growth.get("repeat_relief", 0)),
		"env": env_sum(fid),
		"env_tags": env_tags(fid),
		"progress_striking": _progress_bonus(fid, "striking"),
		"progress_guarding": _progress_bonus(fid, "guarding"),
		"reading_bonus": reading_bonus,
		"creature_mode": creature_mode,
		"clock": clock,
		"rules": move_numbers,
		"table_defs": _odds_table_defs(),
		"min_percent": 5,
		"max_percent": 95,
		"time_factor": clock_factors.get("time_factor", {"hit": 1.0, "block": 1.0}),
		"stamina_factor": float(clock_factors.get("stamina_factor", 1.0)),
	}
	for key: Variant in overrides:
		state[key] = overrides[key]
	return Odds.preview(info, f, other, state)


func percent_for_action(fid: String, action_id: String) -> Dictionary:
	if not fighters.has(fid):
		return {"hit": 0, "land": 0, "block": 0, "parry": 0, "lines": []}
	var info := _action_info(fid, action_id)
	return _percent_core(fid, info)


func percent_for_move(fid: String, move: Dictionary) -> Dictionary:
	var f: Dictionary = fighters.get(fid, {})
	if f.is_empty() or move.is_empty():
		return {"hit": 0, "land": 0, "block": 0, "parry": 0, "lines": []}
	var mid := String(move["id"])
	var fake: Dictionary = f.get("chosen_moves", {}).get(mid, {})
	if fake.is_empty():
		fake = move
	var info := {
		"kind": "guard" if String(fake.get("effect", "strike")) == "guard" else "attack",
		"category": String(fake.get("category", "")),
		"move": fake,
		"stat": String(fake.get("stat", "might")),
		"skill": String(fake.get("skill", STRIKE_SKILL)),
		"skill_level": _skill_level(fid, String(fake.get("skill", STRIKE_SKILL))),
		"effect": String(fake.get("effect", "strike")),
		"damage": int(fake.get("damage", 1)),
		"poise": int(fake.get("poise", 1)),
		"stamina": int(fake.get("stamina", 1)),
		"reach": int(fake.get("reach", 0)),
		"bands": fake.get("bands", BANDS),
		"mods": fake.get("mods", {"hit": 0, "block": 0, "parry": 0}),
		"label": String(fake.get("label", mid)),
		"requires": String(fake.get("requires", "")),
	}
	return _percent_core(fid, info)


func percent_breakdown(fid: String, action_id: String) -> Array:
	var pct := percent_for_action(fid, action_id)
	return pct.get("lines", [])


## The posture kinds the opponent's visible tell allows, in triangle order.
## An empty list means no visible tell narrowed them.
func _preview_tell_kinds(tell: String) -> Array:
	var found := []
	if tell.is_empty():
		return found
	for raw: Variant in table_moves():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var def: Dictionary = raw
		var kind := String(def.get("kind", ""))
		if not RING_CHOICES.has(kind):
			continue
		if _signal_for(_table_move_from_def(def)).to_upper() != tell.to_upper():
			continue
		if not found.has(kind):
			found.append(kind)
	var out: Array = []
	for kind: String in RING_CHOICES:
		if found.has(kind):
			out.append(kind)
	return out


func _preview_creature_kinds() -> Array:
	var found := []
	for raw: Variant in creature_intents:
		var def := table_move_def(String(raw))
		var kind := String(def.get("kind", ""))
		if RING_CHOICES.has(kind) and not found.has(kind):
			found.append(kind)
	var out: Array = []
	for kind: String in RING_CHOICES:
		if found.has(kind):
			out.append(kind)
	if out.is_empty():
		out = RING_CHOICES.duplicate()
	return out


## The opponent postures the player can read now, and whether the intent is
## hidden. A committed ring is public; a creature clear tell names its kind;
## otherwise the visible tell allows a set of kinds.
func _preview_postures(me: String, other_id: String, tell: String) -> Dictionary:
	var other: Dictionary = fighters.get(other_id, {})
	var known := ""
	if not creature_mode:
		var ring := String(other.get("ring_choice", ""))
		if RING_CHOICES.has(ring) and not bool(other.get("ring_late", false)):
			known = ring
	if known.is_empty() and creature_mode and me == "left":
		if creature_pending_tell_clear and not creature_pending_intent.is_empty():
			var pending := table_move_def(creature_pending_intent)
			var kind := String(pending.get("kind", ""))
			if RING_CHOICES.has(kind):
				known = kind
	if not known.is_empty():
		return {"postures": [known], "hidden": false, "mark": ""}
	var kinds: Array = []
	if creature_mode and me == "left":
		kinds = _preview_creature_kinds()
	else:
		kinds = _preview_tell_kinds(tell)
		if kinds.is_empty():
			kinds = RING_CHOICES.duplicate()
	return {
		"postures": kinds,
		"hidden": true,
		"mark": "set",
	}


## The fight view preview: the current choice's percent to land and percent to
## block against each opponent posture the visible tell allows. Every number
## comes from Odds.preview through _percent_core. The opponent's hidden move
## is cleared so no hidden choice changes the preview.
func odds_preview_for(owner: String) -> Dictionary:
	var me := fighter_of(owner)
	if me.is_empty() and not fighters.is_empty():
		me = "left"
	if me.is_empty() or finished:
		return {}
	var other_id := opponent_of(me)
	if not fighters.has(other_id) or not fighters.has(me):
		return {}
	var f: Dictionary = fighters[me]
	var action_id := String(f.get("action_id", ""))
	if action_id.is_empty():
		action_id = "table:m1" if creature_mode else "strike"
	var info := _action_info(me, action_id)
	var table_defs := _odds_table_defs()
	var own_kind := Odds.move_kind_from_info(info, table_defs)
	if not RING_CHOICES.has(own_kind):
		own_kind = ""
	var tell := _public_tell(other_id)
	var allowed := _preview_postures(me, other_id, tell)
	var other_copy: Dictionary = fighters[other_id].duplicate(true)
	other_copy["move"] = {}
	other_copy["ring_choice"] = ""
	other_copy["ring_late"] = false
	var entries: Array = []
	var land_min := 100
	var land_max := 0
	var block_min := 100
	var block_max := 0
	for raw: Variant in allowed.get("postures", []):
		var posture := String(raw)
		var pct := _percent_core(
			me,
			info,
			{"own_ring": own_kind, "posture": posture},
			other_copy
		)
		var land := int(pct.get("land", 0))
		var block := int(pct.get("block", 0))
		land_min = mini(land_min, land)
		land_max = maxi(land_max, land)
		block_min = mini(block_min, block)
		block_max = maxi(block_max, block)
		entries.append(
			{
				"posture": posture,
				"posture_label": posture.replace("_", " "),
				"land": land,
				"block": block,
				"hit": int(pct.get("hit", 0)),
				"parry": int(pct.get("parry", 0)),
				"lines": (pct.get("lines", []) as Array).duplicate(),
				"factor_line": String(pct.get("factor_line", "")),
			}
		)
	if entries.is_empty():
		return {}
	var preview_factor_line := String((entries[0] as Dictionary).get("factor_line", ""))
	return {
		"choice": action_id,
		"factor_line": preview_factor_line,
		"choice_name": String(info.get("label", action_id)),
		"choice_kind": own_kind,
		"tell": tell,
		"hidden": bool(allowed.get("hidden", false)),
		"mark": String(allowed.get("mark", "")),
		"range":
		{
			"land_min": land_min,
			"land_max": land_max,
			"block_min": block_min,
			"block_max": block_max,
		},
		"postures": entries,
		"triangle": RING_RULE,
		"choices": RING_CHOICES.duplicate(),
	}


# --- reads and tells -------------------------------------------------------


func read_percent(fid: String) -> int:
	var f: Dictionary = fighters.get(fid, {})
	var skill := int(f.get("skills", {}).get(STRIKE_SKILL, 0))
	var wits := int(f.get("stats", {}).get("wits", 0))
	var crowd_penalty := int(CROWD_READ.get(_crowd_key(), 0))
	var tier_read := int(f.get("tier_growth", {}).get("read_chance_bonus", 0))
	var chance := clampi(35 + skill * 18 + wits * 4 - crowd_penalty + tier_read, 10, 95)
	if trainer_mode and fid == "right":
		chance = mini(chance, _trainer_read_limit())
	return chance


func _read_value(fid: String) -> int:
	var f: Dictionary = fighters.get(fid, {})
	var skill := int(f.get("skills", {}).get(STRIKE_SKILL, 0))
	var tier_edge := int(f.get("tier_growth", {}).get("read_edge_bonus", 0))
	return 15 + skill * 3 + tier_edge


func _tell_for(move: Dictionary) -> String:
	if move.is_empty():
		return ""
	return _signal_for(move)


func _attempt_read(reader_id: String, target_id: String, move: Dictionary) -> bool:
	var reader: Dictionary = fighters[reader_id]
	reader["read_edge"] = 0
	reader["read_against"] = ""
	if bool(reader["down"]) or bool(reader["staggered"]):
		return false
	var chance := read_percent(reader_id)
	var roll := _rng.randi_range(1, 100)
	if roll <= chance:
		reader["read_edge"] = _read_value(reader_id)
		reader["read_against"] = target_id
		stop_flash = 3
		var detail := (
			"Read chance %d%%. Edge +%d hit. Tell: %s."
			% [
				chance,
				int(reader["read_edge"]),
				_tell_for(move),
			]
		)
		log.append(_event(reader, "reads the tell", detail))
		_note_fight_proof(reader_id, "guarding", "guard_act", target_id)
		return true
	log.append(
		_event(
			reader,
			"reads nothing",
			"Read chance %d%%. Tell: %s. Target %s." % [chance, _tell_for(move), target_id]
		)
	)
	return false


## One ring choice for the coming moment: press, hold or give ground.
func choose_ring(fid: String, choice: String, record := true) -> Dictionary:
	if _replaying == false and record:
		journal.append({"kind": "ring", "fid": fid, "ring": choice})
	var before := log.size()
	if finished:
		return {"ok": false, "line": "the fight is over"}
	if not fighters.has(fid):
		return {"ok": false, "line": "no such fighter"}
	if not RING_CHOICES.has(choice):
		return {"ok": false, "line": "unknown ring choice"}
	var f: Dictionary = fighters[fid]
	if bool(f["staggered"]) or bool(f["down"]):
		return {"ok": false, "line": "cannot answer"}
	var other: Dictionary = fighters[opponent_of(fid)]
	var late := false
	var other_move: Dictionary = other.get("move", {})
	if not String(other_move.get("table_id", "")).is_empty():
		if String(other.get("phase", "idle")) == "active":
			late = true
		elif String(other.get("phase", "idle")) == "windup" and clock >= int(other["phase_end"]):
			late = true
	f["ring_choice"] = choice
	f["ring_chosen_clock"] = clock
	f["ring_late"] = late
	var line := ""
	if late:
		line = _event(f, "late choice", "Late choice gets nothing.")
	else:
		line = _event(f, "ring " + choice, "Ring is %s. %s." % [choice, RING_RULE])
	log.append(line)
	last_lines = log.slice(before)
	return {"ok": true, "line": line, "late": late, "lines": last_lines.duplicate()}


func _ring_winner(a_ring: String, b_ring: String) -> String:
	return Odds.ring_winner(a_ring, b_ring)


func _table_moment_start(fid: String) -> int:
	var f: Dictionary = fighters.get(fid, {})
	var other: Dictionary = fighters.get(opponent_of(fid), {})
	return Odds.table_moment_start(f, other, clock)


func _valid_ring_at(fid: String, moment_start: int) -> String:
	return Odds.valid_ring(fighters.get(fid, {}), moment_start)


# --- picking 10, then 5, then 5 --------------------------------------------


func _clinch() -> bool:
	if not fighters.has("left") or not fighters.has("right"):
		return false
	return (
		distance() <= 1.0
		and int(fighters["left"]["health"]) <= 3
		and int(fighters["right"]["health"]) <= 3
	)


## Which pick stage is open for this fighter now: "start", "middle", "end" or "".
# gdlint: disable=max-returns
func pick_stage_for(fid: String) -> String:
	var f: Dictionary = fighters.get(fid, {})
	if f.is_empty() or finished:
		return ""
	var picked: Dictionary = f.get("chosen", {})
	if (picked.get("start", []) as Array).size() < PICK_START:
		return "start"
	if clock < MID_AT:
		return ""
	if (picked.get("middle", []) as Array).size() < PICK_MID:
		return "middle"
	if clock < END_AT and not _clinch():
		return ""
	if (picked.get("end", []) as Array).size() < PICK_END:
		return "end"
	return ""


func _need_for(stage: String) -> int:
	if stage == "start":
		return PICK_START
	if stage == "middle":
		return PICK_MID
	return PICK_END


func _picked_ids(fid: String) -> Array:
	var f: Dictionary = fighters.get(fid, {})
	var out: Array = []
	for stage: String in ["start", "middle", "end"]:
		out.append_array(f["chosen"].get(stage, []))
	return out


## Picks one offered move. The clock does not stop: each pick costs PICK_TICKS.
# gdlint: disable=max-returns
func pick_move(fid: String, move_id: String) -> Dictionary:
	if _replaying == false:
		journal.append({"kind": "pick", "fid": fid, "id": move_id})
	var before := log.size()
	if finished:
		return {"ok": false, "line": "the fight is over"}
	if not fighters.has(fid):
		return {"ok": false, "line": "no such fighter"}
	var f: Dictionary = fighters[fid]
	var stage := pick_stage_for(fid)
	if stage.is_empty():
		return {"ok": false, "line": "no picks are open"}
	var need := _need_for(stage)
	if (f["chosen"][stage] as Array).size() >= need:
		return {"ok": false, "line": "no picks are open"}
	var card := _offer_card(fid, stage, move_id)
	if card.is_empty():
		return {"ok": false, "line": "that move is not offered"}
	if bool(card.get("disabled", false)):
		return {"ok": false, "line": String(card.get("reason", "that move cannot be picked"))}
	if _picked_ids(fid).has(move_id):
		return {"ok": false, "line": "already picked"}
	var move := build_move(card.get("parts", {}))
	f["chosen"][stage].append(move_id)
	f["chosen_moves"][move_id] = move
	var count := (f["chosen"][stage] as Array).size()
	log.append(
		_event(
			f,
			"picks " + stage + " " + str(count) + "/" + str(need),
			"%s. Clock costs %d ticks." % [String(move["name"]), PICK_TICKS]
		)
	)
	_advance_ticks(PICK_TICKS)
	if clock >= MAX_CLOCK and not finished:
		_finish_by_rounds()
	last_lines = log.slice(before)
	return {
		"ok": true,
		"line": String(last_lines[-1]) if not last_lines.is_empty() else "",
		"lines": last_lines.duplicate(),
		"stage": stage
	}


## The cheapest available move of one stage: lowest stamina cost first, then
## the shorter wind-up. Used when a pvp player makes no pick in the window.
func _cheapest_offer(fid: String, stage: String) -> Dictionary:
	var picked := _picked_ids(fid)
	var best: Dictionary = {}
	for card: Dictionary in offers_for(fid, stage):
		if bool(card.get("disabled", false)):
			continue
		if picked.has(String(card.get("id", ""))):
			continue
		if best.is_empty():
			best = card
			continue
		var cost := int(card.get("stamina", 0))
		var best_cost := int(best.get("stamina", 0))
		if cost < best_cost:
			best = card
		elif cost == best_cost and int(card.get("windup", 0)) < int(best.get("windup", 0)):
			best = card
	return best


func _auto_fill_stage(fid: String, stage: String) -> void:
	if not fighters.has(fid):
		return
	var f: Dictionary = fighters[fid]
	var need := _need_for(stage)
	var guard := 0
	while (f["chosen"][stage] as Array).size() < need and guard < 20:
		guard += 1
		var card := _cheapest_offer(fid, stage)
		if card.is_empty():
			return
		var mid := String(card.get("id", ""))
		var move := build_move(card.get("parts", {}))
		f["chosen"][stage].append(mid)
		f["chosen_moves"][mid] = move
		log.append(
			_event(
				f,
				"no pick, so the fight took the quickest option",
				"Chose %s. Clock costs %d ticks." % [String(move.get("name", mid)), PICK_TICKS]
			)
		)
		_advance_ticks(PICK_TICKS)


## A pvp player who made no pick inside his window gets the cheapest moves.
func _auto_fill_for_clock() -> void:
	if _auto_picking or String(mode) != "pvp" or finished:
		return
	_auto_picking = true
	for fid: String in ["left", "right"]:
		if not fighters.has(fid) or bool(fighters[fid].get("npc", false)):
			continue
		var chosen: Dictionary = fighters[fid]["chosen"]
		if clock >= MID_AT and (chosen["start"] as Array).size() < PICK_START:
			_auto_fill_stage(fid, "start")
		if clock >= END_AT and (chosen["middle"] as Array).size() < PICK_MID:
			_auto_fill_stage(fid, "middle")
		if clock >= MAX_CLOCK and (chosen["end"] as Array).size() < PICK_END:
			_auto_fill_stage(fid, "end")
	_auto_picking = false


func _npc_autopick() -> void:
	if creature_mode:
		return
	if not fighters.has("right") or not bool(fighters["right"].get("npc", false)):
		return
	var fid := "right"
	var guard := 0
	while guard < 40:
		guard += 1
		var stage := pick_stage_for(fid)
		if stage.is_empty():
			return
		var need := _need_for(stage)
		if (fighters[fid]["chosen"][stage] as Array).size() >= need:
			return
		var picked_one := false
		for card: Dictionary in offers_for(fid, stage):
			if bool(card.get("disabled", false)):
				continue
			if _picked_ids(fid).has(String(card["id"])):
				continue
			var mid := String(card["id"])
			var move := build_move(card["parts"])
			fighters[fid]["chosen"][stage].append(mid)
			fighters[fid]["chosen_moves"][mid] = move
			picked_one = true
			break
		if not picked_one:
			return


# --- actions and checks ----------------------------------------------------


func action_check(fid: String, action_id: String) -> Dictionary:
	if fighters.is_empty():
		return {"ok": false, "reason": "no fight"}
	if finished:
		return {"ok": false, "reason": "the fight is over"}
	if not fighters.has(fid):
		return {"ok": false, "reason": "no such fighter"}
	var f: Dictionary = fighters[fid]
	if bool(f["staggered"]):
		return {"ok": false, "reason": "staggered"}
	if bool(f["down"]):
		return {"ok": false, "reason": "down"}
	if action_id == "close":
		if band() == "close":
			return {"ok": false, "reason": "already close"}
		return {"ok": true, "reason": ""}
	if action_id == "back_off":
		if band() == "far":
			return {"ok": false, "reason": "already far"}
		return {"ok": true, "reason": ""}
	if action_id == "brace" or action_id == "talk" or action_id == "strike":
		if action_id == "strike" and not STRIKE_BANDS.has(band()):
			return {"ok": false, "reason": "needs close or near"}
		if String(f["phase"]) != "idle":
			return {"ok": false, "reason": "busy"}
		if action_id == "talk" and int(f["stamina"]) < 1:
			return {"ok": false, "reason": "not enough stamina"}
		if action_id == "strike" and int(f["stamina"]) < 1:
			return {"ok": false, "reason": "not enough stamina"}
		return {"ok": true, "reason": ""}
	if action_id.begins_with("skill:"):
		var sid := action_id.trim_prefix("skill:")
		if not f["skills"].has(sid):
			return {"ok": false, "reason": "unknown skill"}
		var def := _skill_def(sid)
		if def.is_empty():
			return {"ok": false, "reason": "unknown skill"}
		var bands: Array = def.get("bands", BANDS)
		if not bands.has(band()):
			return {"ok": false, "reason": "needs " + _bands_text(bands)}
		if String(f["phase"]) != "idle":
			return {"ok": false, "reason": "busy"}
		return {"ok": true, "reason": ""}
	if action_id.begins_with("item:"):
		var iid := action_id.trim_prefix("item:")
		if f["used_items"].has(iid):
			return {"ok": false, "reason": "already used this fight"}
		if not f["items"].has(iid):
			return {"ok": false, "reason": "not held"}
		var table: Dictionary = items_data.get("items", {})
		if not table.has(iid):
			return {"ok": false, "reason": "unknown item"}
		var bands: Array = table[iid].get("bands", BANDS)
		if not bands.has(band()):
			return {"ok": false, "reason": "needs " + _bands_text(bands)}
		if String(f["phase"]) != "idle":
			return {"ok": false, "reason": "busy"}
		return {"ok": true, "reason": ""}
	if action_id.begins_with("prop:"):
		var pid := action_id.trim_prefix("prop:")
		var def := _prop_def(pid)
		if def.is_empty():
			return {"ok": false, "reason": "unknown prop"}
		if not _active_props().has(pid):
			return {"ok": false, "reason": "that prop is not in this setup"}
		if _prop_state(pid) != "standing":
			return {"ok": false, "reason": "that prop is already down"}
		var bands: Array = def.get("bands", BANDS)
		if not bands.has(band()):
			return {"ok": false, "reason": "needs " + _bands_text(bands)}
		if String(f["phase"]) != "idle":
			return {"ok": false, "reason": "busy"}
		return {"ok": true, "reason": ""}
	if action_id.begins_with("table:"):
		var tid := action_id.trim_prefix("table:")
		var def := table_move_def(tid)
		if def.is_empty():
			return {"ok": false, "reason": "unknown action"}
		return _move_check(fid, _table_move_from_def(def))
	if action_id.begins_with("move:"):
		var mid := action_id.trim_prefix("move:")
		var move: Dictionary = f.get("chosen_moves", {}).get(mid, {})
		if move.is_empty():
			return {"ok": false, "reason": "not a chosen move"}
		return _move_check(fid, move)
	return {"ok": false, "reason": "unknown action"}


func _bands_text(bands: Array) -> String:
	if bands.size() >= 4:
		return "any band"
	if bands.is_empty():
		return "no band"
	if bands.size() == 1:
		return String(bands[0])
	var head := PackedStringArray()
	for i in bands.size() - 1:
		head.append(String(bands[i]))
	return ", ".join(head) + " or " + String(bands[bands.size() - 1])


func _skill_def(sid: String) -> Dictionary:
	for entry: Dictionary in skills_data.get("skills", []):
		if String(entry.get("id", "")) == sid:
			return entry
	return {}


func _prop_def(pid: String) -> Dictionary:
	for entry: Dictionary in props_data.get("props", []):
		if String(entry.get("id", "")) == pid:
			return entry
	return {}


func _button_def(fid: String, action_id: String, label: String) -> Dictionary:
	var check := action_check(fid, action_id)
	var info := _action_info(fid, action_id)
	var pct := percent_for_action(fid, action_id)
	var link_text: String = String(
		link_delta(fid, info.get("move", {})).get("text", "first move +0")
	)
	var move: Dictionary = info.get("move", {})
	return {
		"id": action_id,
		"label": label,
		"action": "fight_move",
		"payload": {"id": action_id},
		"disabled": not bool(check.get("ok", false)),
		"reason": String(check.get("reason", "")),
		"category": String(info.get("category", "")),
		"kind": String(move.get("kind", "")),
		"line": String(move.get("line", "")),
		"tell": String(move.get("tell", "")),
		"parts": move.get("parts", {}).duplicate(true) if not move.is_empty() else {},
		"percents": pct,
		"percent_line": percent_line(pct),
		"link_line": link_text,
	}


## Every button this fighter can have now. Chosen moves carry their percents
## and their link line. An action that cannot work is greyed with its reason.
func button_defs(fid: String) -> Array:
	var out: Array = []
	if not fighters.has(fid):
		return out
	var f: Dictionary = fighters[fid]
	if creature_mode:
		for raw: Variant in table_moves():
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw
			var tid := String(entry.get("id", ""))
			if tid.is_empty():
				continue
			out.append(_button_def(fid, "table:" + tid, String(entry.get("name", tid))))
		return out
	out.append(_button_def(fid, "close", "Close"))
	out.append(_button_def(fid, "back_off", "Back off"))
	out.append(_button_def(fid, "strike", "Strike"))
	for entry: Dictionary in skills_data.get("skills", []):
		var sid := String(entry.get("id", ""))
		if f["skills"].has(sid):
			out.append(_button_def(fid, "skill:" + sid, String(entry.get("name", sid))))
	var table: Dictionary = items_data.get("items", {})
	for item_id: String in f["items"]:
		var label := String(table.get(item_id, {}).get("label", "PLACEHOLDER: Use " + item_id))
		out.append(_button_def(fid, "item:" + item_id, label))
	for prop_id: Variant in _active_props():
		var def := _prop_def(String(prop_id))
		if def.is_empty():
			continue
		out.append(
			_button_def(fid, "prop:" + String(prop_id), String(def.get("action", String(prop_id))))
		)
	out.append(_button_def(fid, "brace", "Brace"))
	out.append(_button_def(fid, "talk", "Talk"))
	for raw: Variant in table_moves():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var tid := String(entry.get("id", ""))
		if tid.is_empty():
			continue
		out.append(_button_def(fid, "table:" + tid, String(entry.get("name", tid))))
	for stage: String in ["start", "middle", "end"]:
		for mid: Variant in f["chosen"].get(stage, []):
			var key := "move:" + String(mid)
			var move: Dictionary = f["chosen_moves"].get(String(mid), {})
			out.append(_button_def(fid, key, String(move.get("name", String(mid)))))
	return out


# --- the clock -------------------------------------------------------------


func _style_count(fid: String, parts: Dictionary) -> void:
	var f: Dictionary = fighters[fid]
	var style: Dictionary = f["style"]
	for key: String in [
		"line", "angle", "distance", "ground", "when", "weight", "link", "category"
	]:
		var value := String(parts.get(key, ""))
		if value.is_empty():
			continue
		if not style[key].has(value):
			style[key][value] = 0
		style[key][value] = int(style[key][value]) + 1


func style_top(fid: String, key: String) -> String:
	var f: Dictionary = fighters.get(fid, {})
	if f.is_empty():
		return ""
	var table: Dictionary = f.get("style", {}).get(key, {})
	var best := ""
	var best_count := 0
	for value: String in table:
		if int(table[value]) > best_count:
			best_count = int(table[value])
			best = value
	return best


func style_label(fid: String) -> String:
	var parts := PackedStringArray()
	for key: String in ["line", "distance", "weight", "when"]:
		var top := style_top(fid, key)
		if not top.is_empty():
			parts.append(key + " " + top)
	if parts.is_empty():
		return "PLACEHOLDER: no style yet"
	return "PLACEHOLDER: " + ", ".join(parts)


func _start_windup(fid: String, action_id: String, info: Dictionary) -> Dictionary:
	var f: Dictionary = fighters[fid]
	var move: Dictionary = info.get("move", {})
	if move.is_empty():
		return {"ok": false, "line": "unknown action"}
	var growth := _tier_growth(fid)
	var stamina_cost := maxi(0, int(info.get("stamina", 0)) - int(growth.get("stamina_cut", 0)))
	f["stamina"] = maxi(0, int(f["stamina"]) - stamina_cost)
	var poise_cost := maxi(0, int(move.get("poise_cost", 0)) - int(growth.get("poise_cut", 0)))
	if poise_cost > 0:
		f["poise"] = maxi(0, int(f["poise"]) - poise_cost)
	f["move_started"] = clock
	f["table_plan"] = {}
	f["table_resolved"] = false
	if action_id.begins_with("item:"):
		var used_id := action_id.trim_prefix("item:")
		if not f["used_items"].has(used_id):
			f["used_items"].append(used_id)
	var windup_effective := maxi(1, int(move.get("windup", 1)) - int(growth.get("windup_cut", 0)))
	var recovery_effective := maxi(1, int(move.get("recovery", 1)) - int(growth.get("recovery_cut", 0)))
	f["phase"] = "windup"
	f["phase_start"] = clock
	f["phase_end"] = clock + windup_effective
	f["move"] = move.duplicate(true)
	f["move"]["windup"] = windup_effective
	f["move"]["recovery"] = recovery_effective
	f["move"]["stamina"] = stamina_cost
	f["move"]["action_id"] = action_id
	f["move"]["label"] = String(info.get("label", action_id))
	f["action_id"] = action_id
	f["tell"] = _tell_for(move)
	f["guard_defence"] = 0
	f["stance"] = "normal"
	f["open"] = false
	f["recovery_extra"] = 0
	_style_count(fid, move.get("parts", {}))
	var start_detail := (
		"Wind-up %d, active %d, recovery %d. Stamina is %d. Tell: %s."
		% [
			windup_effective,
			int(move.get("active", 0)),
			recovery_effective,
			int(f["stamina"]),
			String(f["tell"]),
		]
	)
	var move_line := String(move.get("line", ""))
	if not move_line.is_empty():
		start_detail += " " + move_line
	var line := _event(f, "begins " + String(info.get("label", action_id)), start_detail)
	log.append(line)
	if String(move.get("special", "")) == "gain_ground":
		var before_distance := distance_int()
		_move_close(fid)
		if distance_int() != before_distance:
			log.append(
				_event(
					f,
					"gains ground",
					"Distance is now %d (%s)." % [distance_int(), band()]
				)
			)
	var other_id := opponent_of(fid)
	if fighters.has(other_id):
		var other: Dictionary = fighters[other_id]
		other["open"] = false
		var is_table := not String(move.get("table_id", "")).is_empty()
		if (
			is_table
			and String(other.get("phase", "idle")) == "active"
			and not String(other.get("move", {}).get("table_id", "")).is_empty()
		):
			log.append(_event(f, "late choice", "Late choice gets nothing."))
		if not is_table:
			_attempt_read(other_id, fid, move)
	return {"ok": true, "line": line}


## Starts a move. The clock runs; the wind-up, active and recovery windows
## settle on later ticks. `act` below runs one action to its end for tests.
func begin_move(fid: String, action_id: String, record := true) -> Dictionary:
	var before := log.size()
	var f: Dictionary = fighters.get(fid, {})
	if not f.is_empty():
		if String(f.get("phase", "idle")) == "recovery":
			return {"ok": false, "line": RECOVERY_HIT_LINE}
		if int(f.get("move_started", -1)) == clock:
			return {"ok": false, "line": ONE_START_LINE}
	var check := action_check(fid, action_id)
	if not bool(check.get("ok", false)):
		return {"ok": false, "line": String(check.get("reason", "the action cannot work"))}
	var info := _action_info(fid, action_id)
	if String(info.get("kind", "unknown")) == "unknown":
		return {"ok": false, "line": "unknown action"}
	var started := _start_windup(fid, action_id, info)
	if not bool(started.get("ok", false)):
		return started
	if record and _replaying == false:
		journal.append({"kind": "move", "fid": fid, "id": action_id})
	last_lines = log.slice(before)
	return {"ok": true, "line": String(started.get("line", "")), "lines": last_lines.duplicate()}


## One action, driven to its end. Used by tests, the solo client and the brain.
func act(fid: String, action_id: String, _target := "") -> Dictionary:
	if _replaying == false:
		journal.append({"kind": "act", "fid": fid, "id": action_id})
	var before := log.size()
	var answer := begin_move(fid, action_id)
	if (
		not _replaying
		and not journal.is_empty()
		and String(journal[-1].get("kind", "")) == "move"
		and String(journal[-1].get("fid", "")) == fid
		and String(journal[-1].get("id", "")) == action_id
	):
		journal.pop_back()
	if not bool(answer.get("ok", false)):
		return {"ok": false, "line": String(answer.get("line", ""))}
	var guard := 0
	while not finished and guard < 120:
		var f: Dictionary = fighters.get(fid, {})
		if (
			f.is_empty()
			or (String(f["phase"]) == "idle" and not bool(f["staggered"]) and not bool(f["down"]))
		):
			break
		_advance_one()
		guard += 1
	last_lines = log.slice(before)
	return {
		"ok": true,
		"line": String(last_lines[-1]) if not last_lines.is_empty() else "",
		"lines": last_lines.duplicate(),
		"state": {},
	}


## Advances the clock by a number of ticks. Returns the new log lines.
func advance(ticks: int) -> Array:
	if _replaying == false:
		journal.append({"kind": "advance", "ticks": ticks})
	var before := log.size()
	_advance_ticks(ticks)
	last_lines = log.slice(before)
	return last_lines.duplicate()


func _advance_ticks(ticks: int) -> void:
	for i in maxi(0, ticks):
		if finished:
			break
		_advance_one()


func _advance_one() -> void:
	clock += 1
	if stop_flash > 0:
		stop_flash -= 1
	_tick_world()
	if not finished and not _auto_picking:
		_auto_fill_for_clock()
	if clock % STAMINA_REGEN_EVERY == 0:
		for fid: String in ["left", "right"]:
			var f: Dictionary = fighters[fid]
			if String(f["phase"]) == "idle" or String(f["phase"]) == "recovery":
				if not bool(f["down"]) and not bool(f["staggered"]):
					f["stamina"] = mini(int(f["stamina_max"]), int(f["stamina"]) + 1)
	for fid: String in ["left", "right"]:
		if finished:
			break
		_tick_fighter(fid)
	if not finished:
		_npc_autopick()
		_npc_autopick()
		if auto_npc:
			_npc_think()
	if not finished and not _auto_picking and clock >= MAX_CLOCK:
		_finish_by_rounds()


func _tick_fighter(fid: String) -> void:
	var f: Dictionary = fighters[fid]
	if bool(f["staggered"]) and clock >= int(f["stagger_until"]):
		f["staggered"] = false
		f["poise"] = maxi(int(f["poise"]), POISE_REFILL)
	if bool(f["down"]) and clock >= int(f["down_until"]):
		f["down"] = false
		f["balance"] = DOWN_REFILL
		log.append(_event(f, "rises", "Balance is %d." % int(f["balance"])))
	var phase := String(f["phase"])
	if phase == "idle":
		return
	var move_for_clock: Dictionary = f.get("move", {})
	var phase_span := maxi(1, int(f["phase_end"]) - int(f["phase_start"]))
	var remaining_before := maxi(0, int(f["phase_end"]) - (clock - 1))
	var step_state := {
		"phase": phase,
		"remaining": remaining_before,
		"span": phase_span,
		"windup": maxi(1, int(move_for_clock.get("windup", 1))),
		"active": maxi(1, int(move_for_clock.get("active", 1))),
		"recovery": maxi(1, int(move_for_clock.get("recovery", 1))),
	}
	var stepped: Dictionary = FightClock.step(clock_config, step_state, 1)
	var next_phase := String(stepped.get("phase", "idle"))
	if next_phase == phase:
		return
	var next_remaining := maxi(1, int(stepped.get("remaining", 1)))
	if next_phase == "active":
		f["phase"] = "active"
		f["phase_start"] = clock
		f["phase_end"] = clock + next_remaining
		if not String(move_for_clock.get("table_id", "")).is_empty():
			_lock_table_plan(fid)
			return
		_resolve_active(fid)
		return
	if next_phase == "recovery":
		var active_move: Dictionary = f["move"]
		if (
			not String(active_move.get("table_id", "")).is_empty()
			and not bool(f.get("table_resolved", false))
		):
			_resolve_active(fid)
			if finished:
				return
		f["phase"] = "recovery"
		f["phase_start"] = clock
		var extra := int(f.get("recovery_extra", 0))
		f["recovery_extra"] = 0
		f["phase_end"] = clock + next_remaining + extra
		return
	if next_phase == "idle":
		f["phase"] = "idle"
		f["phase_start"] = clock
		f["phase_end"] = clock
		var done: Dictionary = f["move"]
		if (
			not done.is_empty()
			and String(done.get("effect", "")) != "close"
			and String(done.get("effect", "")) != "back_off"
		):
			f["last_move"] = done.duplicate(true)
		f["move"] = {}
		f["action_id"] = ""
		f["tell"] = ""
		f["read_edge"] = 0
		f["read_against"] = ""
		f["table_plan"] = {}
		f["table_resolved"] = false
		f["move_started"] = -1


func _parry_window_for(defender_id: String, attacker_id: String) -> Dictionary:
	var attacker: Dictionary = fighters.get(attacker_id, {})
	if attacker.is_empty() or String(attacker.get("phase", "idle")) != "windup":
		return {"open": -1, "close": -1}
	var start := int(attacker["phase_start"])
	var finish := int(attacker["phase_end"])
	var span := maxi(1, finish - start)
	var open := start + int(float(span) * 0.35)
	var close := finish - maxi(1, int(float(span) * 0.10))
	var defender: Dictionary = fighters.get(defender_id, {})
	if (
		int(defender.get("read_edge", 0)) > 0
		and String(defender.get("read_against", "")) == attacker_id
	):
		open -= 1
		close += 1
	open = clampi(open, start, finish - 1)
	close = clampi(close, open, finish - 1)
	return {"open": open, "close": close}


## A timed press. Only a press inside the parry window the tell shows lands.
func timed_press(fid: String) -> Dictionary:
	var before := log.size()
	if finished:
		return {"ok": false, "line": "the fight is over"}
	if not fighters.has(fid):
		return {"ok": false, "line": "no such fighter"}
	var f: Dictionary = fighters[fid]
	if bool(f["staggered"]) or bool(f["down"]):
		return {"ok": false, "line": "cannot answer"}
	var my_phase := String(f.get("phase", "idle"))
	if my_phase == "windup":
		return {"ok": false, "line": PRESS_WINDUP_LINE}
	if my_phase == "recovery":
		return {"ok": false, "line": PRESS_RECOVERY_LINE}
	var other_id := opponent_of(fid)
	var other: Dictionary = fighters[other_id]
	var other_phase := String(other.get("phase", "idle"))
	if other_phase == "recovery":
		return {"ok": false, "line": LATE_PRESS_LINE}
	if other_phase == "idle" and not (other.get("last_move", {}) as Dictionary).is_empty():
		return {"ok": false, "line": LATE_PRESS_LINE}
	if other_phase != "windup":
		return {"ok": false, "line": "no tell to answer"}
	var win := _parry_window_for(fid, other_id)
	if clock < int(win["open"]):
		return {"ok": false, "line": "press is too early"}
	if clock > int(win["close"]):
		return {"ok": false, "line": LATE_PRESS_LINE}
	if _replaying == false:
		journal.append({"kind": "press", "fid": fid})
	f["parry_ready"] = true
	(
		log
		. append(
			_event(
				f,
				"timed press",
				(
					"Parry window %d to %d answered at %d. Parry is ready."
					% [
						int(win["open"]),
						int(win["close"]),
						clock,
					]
				)
			)
		)
	)
	last_lines = log.slice(before)
	return {"ok": true, "line": String(last_lines[-1]), "lines": last_lines.duplicate()}


# --- physical resolution ---------------------------------------------------


## The hit and block pair the resolution applies for one fighter at this clock.
## During a table move's wind-up and active phases, hit is the attacker's
## chance and block is the defender's chance to block. Once the plan is locked
## the active pair stays. In idle and recovery both come from the fighter's own
## action percent, so the shown and applied numbers share one source.
func applied_percent(fid: String) -> Dictionary:
	var f: Dictionary = fighters.get(fid, {})
	if f.is_empty():
		return {"hit": 0, "block": 0, "lines": [], "factor_line": "", "factor": "none"}
	var action_id := String(f.get("action_id", ""))
	if action_id.is_empty():
		action_id = "table:m1" if creature_mode else "strike"
	var pct := _percent_core(fid, _action_info(fid, action_id))
	var phase := String(f.get("phase", "idle"))
	var is_table := not String(f.get("move", {}).get("table_id", "")).is_empty()
	if is_table and (phase == "windup" or phase == "active"):
		var plan: Dictionary = f.get("table_plan", {})
		if phase == "active" and not plan.is_empty():
			return {
				"hit": int(plan.get("hit", 0)),
				"block": int(plan.get("block", 0)),
				"lines": (plan.get("lines", []) as Array).duplicate(),
				"factor_line": String(plan.get("factor_line", "")),
				"factor": String(pct.get("factor", "none")),
			}
		var other_id := opponent_of(fid)
		if fighters.has(other_id):
			var other: Dictionary = fighters[other_id]
			var other_action := String(other.get("action_id", ""))
			if other_action.is_empty():
				other_action = "strike"
			var other_pct := _percent_core(other_id, _action_info(other_id, other_action))
			return {
				"hit": int(pct.get("hit", 0)),
				"block": int(other_pct.get("block", 0)),
				"lines": (pct.get("lines", []) as Array).duplicate(),
				"factor_line": String(pct.get("factor_line", "")),
				"factor": String(pct.get("factor", "none")),
			}
	return {
		"hit": int(pct.get("hit", 0)),
		"block": int(pct.get("block", 0)),
		"lines": (pct.get("lines", []) as Array).duplicate(),
		"factor_line": String(pct.get("factor_line", "")),
		"factor": String(pct.get("factor", "none")),
	}


func _lock_table_plan(fid: String) -> Dictionary:
	var f: Dictionary = fighters[fid]
	var other_id := opponent_of(fid)
	var moment := applied_percent(fid)
	var move: Dictionary = f.get("move", {})
	var plan := {
		"attacker": fid,
		"defender": other_id,
		"move": String(move.get("table_id", "")),
		"hit": int(moment.get("hit", 0)),
		"block": int(moment.get("block", 0)),
		"lines": (moment.get("lines", []) as Array).duplicate(),
		"factor_line": String(moment.get("factor_line", "")),
		"factor": String(moment.get("factor", "none")),
		"distance": distance_int(),
		"locked_clock": clock,
	}
	f["table_plan"] = plan
	return plan


func _current_moment() -> Dictionary:
	var attacker := ""
	for fid: String in ["left", "right"]:
		var f: Dictionary = fighters.get(fid, {})
		var phase := String(f.get("phase", "idle"))
		if phase != "windup" and phase != "active":
			continue
		if String(f.get("move", {}).get("table_id", "")).is_empty():
			continue
		if attacker.is_empty() or phase == "active":
			attacker = fid
	if attacker.is_empty():
		return {}
	var f: Dictionary = fighters[attacker]
	var defender_id := opponent_of(attacker)
	var plan: Dictionary = f.get("table_plan", {})
	var locked := String(f.get("phase", "")) == "active" and not plan.is_empty()
	var moment_pct := applied_percent(attacker)
	var hit := int(moment_pct.get("hit", 0))
	var block := int(moment_pct.get("block", 0))
	var lines: Array = (moment_pct.get("lines", []) as Array).duplicate()
	var factor_line := String(moment_pct.get("factor_line", ""))
	var def := table_move_def(String(f.get("move", {}).get("table_id", "")))
	return {
		"attacker": attacker,
		"defender": defender_id,
		"move": String(f.get("move", {}).get("table_id", "")),
		"aim": String(def.get("aim", "")),
		"signal": _public_tell(attacker),
		"hit": hit,
		"block": block,
		"lines": lines,
		"factor_line": factor_line,
		"phase": String(f.get("phase", "")),
		"active": String(f.get("phase", "")) == "active",
		"locked": locked,
	}


## A guard turns the shown block percent into an actual block roll. A blocked
## hit deals no damage and raises Guarding for the defender.
func _blocked_by_guard(
	fid: String, defender_id: String, label: String, chance_text: String
) -> bool:
	var defender: Dictionary = fighters.get(defender_id, {})
	if defender.is_empty():
		return false
	if (
		String(defender.get("stance", "normal")) != "brace"
		and int(defender.get("guard_defence", 0)) <= 0
	):
		return false
	var attacker: Dictionary = fighters[fid]
	var block_chance := 0
	var plan: Dictionary = attacker.get("table_plan", {})
	if not String(attacker.get("move", {}).get("table_id", "")).is_empty() and not plan.is_empty():
		block_chance = int(plan.get("block", 0))
	else:
		var defender_action := String(defender.get("action_id", ""))
		if defender_action.is_empty():
			defender_action = "strike"
		var defender_info := _action_info(defender_id, defender_action)
		block_chance = int(_percent_core(defender_id, defender_info).get("block", 0))
	if block_chance <= 0:
		return false
	var roll := _rng.randi_range(1, 100)
	if roll > block_chance:
		return false
	attacker["open"] = true
	_widen_recovery(attacker, 2)
	log.append(
		_event(
			attacker, label, chance_text + " Blocked by %s. No damage." % String(defender["name"])
		)
	)
	_award_skill(defender_id, "guarding")
	_note_fight_proof(defender_id, "guarding", "guard_act", fid)
	return true


func _resolve_table_active(fid: String) -> void:
	var f: Dictionary = fighters[fid]
	if String(f.get("phase", "idle")) != "active":
		return
	var other: Dictionary = fighters[opponent_of(fid)]
	var move: Dictionary = f.get("move", {})
	if move.is_empty():
		return
	var plan: Dictionary = f.get("table_plan", {})
	if plan.is_empty():
		plan = _lock_table_plan(fid)
	var hit_chance := int(plan.get("hit", 0))
	var block_chance := int(plan.get("block", 0))
	var chance_text := "Chance: hit %d%%, block %d%%." % [hit_chance, block_chance]
	if (
		trainer_mode
		and fid == "left"
		and not bool(f.get("table_resolved", false))
		and not String(move.get("table_id", "")).is_empty()
	):
		var moment_start := _table_moment_start(fid)
		_trainer_record_exchange(
			String(move.get("table_id", "")),
			_valid_ring_at(fid, moment_start),
			_valid_ring_at("right", moment_start)
		)
	f["table_resolved"] = true
	var label := String(move.get("label", move.get("name", "move")))
	var effect := String(move.get("effect", "strike"))
	var special := String(move.get("special", ""))
	if effect == "guard":
		if special == "guard_retreat":
			_move_back(fid)
		f["stance"] = "brace"
		f["guard_defence"] = maxi(2, int(move.get("mods", {}).get("block", 8)) / 4)
		log.append(
			_event(
				f,
				label,
				(
					chance_text
					+ " Gives ground. Guard is up. Distance is now %d (%s)."
					% [distance_int(), band()]
				)
			)
		)
		_award_skill(fid, "guarding")
		_note_fight_proof(fid, "guarding", "guard_act", opponent_of(fid))
		return
	if distance_int() > int(move.get("reach", 0)):
		_widen_recovery(f, 2)
		log.append(
			_event(f, label, "Miss: out of reach at %d steps. " % distance_int() + chance_text)
		)
		return
	if (
		bool(other.get("parry_ready", false))
		and not bool(other.get("staggered", false))
		and not bool(other.get("down", false))
	):
		other["parry_ready"] = false
		f["open"] = true
		_widen_recovery(f, 4)
		log.append(
			_event(
				f,
				label,
				"Parried by %s. The attacker is off balance and open." % String(other["name"])
			)
		)
		return
	if special == "punish_guard":
		var guard_up := (
			String(other.get("stance", "normal")) == "brace"
			or int(other.get("guard_defence", 0)) > 0
		)
		if not guard_up:
			log.append(_event(f, label, chance_text + " No guard to punish. Miss."))
			return
	var roll := _rng.randi_range(1, 100)
	if roll > hit_chance:
		f["open"] = true
		_widen_recovery(f, 2)
		log.append(_event(f, label, chance_text + " Miss."))
		return
	if special != "punish_guard":
		if _blocked_by_guard(fid, opponent_of(fid), label, chance_text):
			return
	var awareness := _awareness_defend(fid, opponent_of(fid), move, label)
	if bool(awareness.get("handled", false)):
		return
	var dmg_min := maxi(1, int(move.get("damage_min", move.get("damage", 1))))
	var dmg_max := maxi(dmg_min, int(move.get("damage_max", move.get("damage", 1))))
	var damage := dmg_min
	if dmg_max > dmg_min:
		damage = _rng.randi_range(dmg_min, dmg_max)
	damage += _tier_damage(fid) + _enemy_damage(fid)
	var damage_pct := int(awareness.get("damage_percent", 100))
	if damage_pct < 100:
		damage = maxi(
			int(awareness.get("min_damage", 0)),
			int(floor(float(damage) * float(damage_pct) / 100.0))
		)
	var poise_loss := maxi(0, int(move.get("poise", 1)))
	var poise_pct := int(awareness.get("poise_percent", 100))
	if poise_pct < 100:
		poise_loss = maxi(
			int(awareness.get("min_poise", 0)),
			int(floor(float(poise_loss) * float(poise_pct) / 100.0))
		)
	if special == "punish_guard":
		other["stance"] = "normal"
		other["guard_defence"] = 0
	other["health"] = clampi(int(other["health"]) - damage, 0, int(other["health_max"]))
	other["poise"] = int(other["poise"]) - poise_loss
	var staggered := false
	if int(other["poise"]) <= 0:
		other["poise"] = POISE_REFILL
		other["staggered"] = true
		other["stagger_until"] = clock + STAGGER_TICKS
		other["parry_ready"] = false
		staggered = true
		if String(other["phase"]) != "idle":
			other["phase"] = "idle"
			other["move"] = {}
			other["action_id"] = ""
			other["tell"] = ""
	other["balance"] = int(other["balance"]) - 1
	var fell := false
	if int(other["balance"]) <= 0:
		other["balance"] = DOWN_REFILL
		other["down"] = true
		other["down_until"] = clock + FALL_TICKS
		other["staggered"] = false
		other["parry_ready"] = false
		fell = true
		other["phase"] = "idle"
		other["move"] = {}
		other["action_id"] = ""
		other["tell"] = ""
	other["read_edge"] = 0
	other["read_against"] = ""
	f["open"] = false
	var detail := chance_text + " Hit for %d damage." % damage
	detail += (
		" Health is %d, poise is %d, stamina is %d, balance is %d."
		% [
			int(other["health"]),
			int(other["poise"]),
			int(other["stamina"]),
			int(other["balance"]),
		]
	)
	if staggered:
		detail += " Staggered: the next action is lost."
	if fell:
		detail += " Falls: balance is gone, down for %d ticks." % FALL_TICKS
	if special == "punish_guard":
		detail += " The guard breaks."
	if int(other["health"]) <= 0:
		detail += " %s wins." % String(f["name"])
	log.append(_event(f, label, detail))
	_award_skill(fid, "striking")
	_note_fight_proof(fid, "striking", "land_hit", opponent_of(fid))
	if int(other["health"]) > 0 and not bool(other.get("down", false)):
		_award_skill(opponent_of(fid), "enduring")
		_note_fight_proof(opponent_of(fid), "enduring", "survive_hit", fid)
	_maybe_move_spot(fid, staggered, fell, "normal", false)
	_check_health_end()


func _resolve_active(fid: String) -> void:
	var f: Dictionary = fighters[fid]
	if String(f.get("phase", "idle")) != "active":
		return
	var other: Dictionary = fighters[opponent_of(fid)]
	var move: Dictionary = f.get("move", {})
	if move.is_empty():
		return
	if not String(move.get("table_id", "")).is_empty():
		_resolve_table_active(fid)
		return
	var action_id := String(f.get("action_id", ""))
	var info := _action_info(fid, action_id)
	var effect := String(info.get("effect", "strike"))
	var label := String(info.get("label", action_id))
	if action_id.begins_with("prop:"):
		_use_prop(fid, action_id.trim_prefix("prop:"))
	if effect == "guard":
		f["stance"] = "brace"
		f["guard_defence"] = maxi(2, int(info.get("mods", {}).get("block", 8)) / 4)
		log.append(_event(f, label, "Guard is up. Block and parry rise until the next move."))
		_award_skill(fid, "guarding")
		_note_fight_proof(fid, "guarding", "guard_act", opponent_of(fid))
		return
	if effect == "mend":
		var before_h := int(f["health"])
		f["health"] = mini(int(f["health_max"]), before_h + 1)
		log.append(
			_event(
				f,
				label,
				"Mends %d health. Health is %d." % [int(f["health"]) - before_h, int(f["health"])]
			)
		)
		return
	if effect == "steady":
		var iid := action_id.trim_prefix("item:")
		var def: Dictionary = items_data.get("items", {}).get(iid, {})
		f["health"] = mini(int(f["health_max"]), int(f["health"]) + int(def.get("health", 0)))
		f["poise"] = mini(int(f["poise_max"]), int(f["poise"]) + int(def.get("poise", 0)))
		log.append(
			_event(f, label, "Health is %d, poise is %d." % [int(f["health"]), int(f["poise"])])
		)
		return
	if effect == "close":
		_move_close(fid)
		log.append(_event(f, "close", "Distance is now %d (%s)." % [distance_int(), band()]))
		return
	if effect == "back_off":
		_move_back(fid)
		log.append(_event(f, "back off", "Distance is now %d (%s)." % [distance_int(), band()]))
		return
	if effect == "talk":
		var pct := _percent_core(fid, info)
		var chance := int(pct["hit"])
		var roll := _rng.randi_range(1, 100)
		if roll <= chance:
			other["open"] = true
			log.append(
				_event(
					f,
					"talk",
					"Chance: hit %d%%. Success. The defender is open (+10 to hit)." % chance
				)
			)
		else:
			log.append(_event(f, "talk", "Chance: hit %d%%. No opening." % chance))
		return
	# An attack or a throw. Physics decides: distance, timing, parry, percent.
	var dist_now := distance_int()
	if dist_now > int(info.get("reach", 0)):
		log.append(_event(f, label, "Miss: out of reach at %d steps." % dist_now))
		_widen_recovery(f, 2)
		return
	if not _timing_ok(move, String(other.get("phase", "idle"))):
		log.append(
			_event(
				f,
				label,
				(
					"Miss: timing. Needed %s, the other body was %s."
					% [
						String(move.get("parts", {}).get("when", "during")),
						String(other.get("phase", "idle"))
					]
				)
			)
		)
		_widen_recovery(f, 2)
		f["open"] = true
		return
	if (
		bool(other.get("parry_ready", false))
		and not bool(other.get("staggered", false))
		and not bool(other.get("down", false))
	):
		other["parry_ready"] = false
		f["open"] = true
		_widen_recovery(f, 4)
		log.append(
			_event(
				f,
				label,
				"Parried by %s. The attacker is off balance and open." % String(other["name"])
			)
		)
		return
	var pct2 := _percent_core(fid, info)
	var hit_chance := int(pct2["hit"])
	var roll2 := _rng.randi_range(1, 100)
	var chance_text := "Chance: hit %d%%." % hit_chance
	if roll2 > hit_chance:
		f["open"] = true
		_widen_recovery(f, 2)
		log.append(_event(f, label, chance_text + " Miss."))
		return
	if _blocked_by_guard(fid, opponent_of(fid), label, chance_text):
		return
	if info.get("kind") == "guard":
		return
	var awareness := _awareness_defend(fid, opponent_of(fid), move, label)
	if bool(awareness.get("handled", false)):
		return
	var parts: Dictionary = move.get("parts", {})
	var weight_key := String(parts.get("weight", "normal"))
	var tier := int(WEIGHT_TIER.get(weight_key, 1))
	var mass := float(WEIGHT_MASS.get(weight_key, 2))
	var damage := maxi(1, int(info.get("damage", 1)))
	if weight_key == "heavy":
		damage += 1
	damage += _tier_damage(fid) + _enemy_damage(fid)
	var damage_pct := int(awareness.get("damage_percent", 100))
	if damage_pct < 100:
		damage = maxi(
			int(awareness.get("min_damage", 0)),
			int(floor(float(damage) * float(damage_pct) / 100.0))
		)
	var base_poise := maxi(1, int(info.get("poise", 1)))
	var poise_loss := base_poise + (1 if tier >= 2 else 0)
	var poise_pct := int(awareness.get("poise_percent", 100))
	if poise_pct < 100:
		poise_loss = maxi(
			int(awareness.get("min_poise", 0)),
			int(floor(float(poise_loss) * float(poise_pct) / 100.0))
		)
	other["health"] = clampi(int(other["health"]) - damage, 0, int(other["health_max"]))
	other["poise"] = int(other["poise"]) - poise_loss
	var staggered := false
	if int(other["poise"]) <= 0:
		other["poise"] = POISE_REFILL
		other["staggered"] = true
		other["stagger_until"] = clock + STAGGER_TICKS
		other["parry_ready"] = false
		staggered = true
		if String(other["phase"]) != "idle":
			other["phase"] = "idle"
			other["move"] = {}
			other["action_id"] = ""
			other["tell"] = ""
	# Balance and momentum: a heavy move carries and a wet or muddy ground slides.
	var slip := 0
	var ground_key := String(env.get("ground", {}).get("condition", "dry"))
	if ground_key == "wet" or ground_key == "mud":
		slip = 1
	var balance_loss := tier + (1 if bool(other.get("down", false)) else 0)
	if weight_key == "heavy":
		balance_loss += 1
	other["balance"] = int(other["balance"]) - balance_loss
	var push_steps := int(round(mass * 0.5 + float(slip) * mass * 0.4))
	var fell := false
	if int(other["balance"]) <= 0:
		other["balance"] = DOWN_REFILL
		other["down"] = true
		other["down_until"] = clock + FALL_TICKS
		other["staggered"] = false
		other["parry_ready"] = false
		fell = true
		other["phase"] = "idle"
		other["move"] = {}
		other["action_id"] = ""
		other["tell"] = ""
	_push_apart(fid, push_steps)
	other["read_edge"] = 0
	other["read_against"] = ""
	f["open"] = false
	var detail := ""
	if chance_text.find("Chance:") >= 0:
		detail = chance_text
	detail += " Hit for %d damage." % damage
	detail += (
		" Health is %d, poise is %d, stamina is %d, balance is %d."
		% [
			int(other["health"]),
			int(other["poise"]),
			int(other["stamina"]),
			int(other["balance"]),
		]
	)
	if push_steps > 0:
		detail += " Pushed %d steps; distance is %d (%s)." % [push_steps, distance_int(), band()]
	if staggered:
		detail += " Staggered: the next action is lost."
	if fell:
		detail += " Falls: balance is gone, down for %d ticks." % FALL_TICKS
	if int(other["health"]) <= 0:
		detail += " %s wins." % String(f["name"])
	log.append(_event(f, label, detail))
	if effect == "strike":
		_award_skill(fid, "striking")
		_note_fight_proof(fid, "striking", "land_hit", opponent_of(fid))
	if int(other["health"]) > 0 and not bool(other.get("down", false)):
		_award_skill(opponent_of(fid), "enduring")
		_note_fight_proof(opponent_of(fid), "enduring", "survive_hit", fid)
	var pushed_edge := push_steps > 0 and distance_int() >= MAX_DISTANCE
	if weight_key == "heavy" or fell or pushed_edge:
		_crowd_on_heavy(fid, fell, pushed_edge)
	_maybe_move_spot(fid, staggered, fell, weight_key, pushed_edge)
	_check_health_end()


func _widen_recovery(f: Dictionary, ticks: int) -> void:
	if ticks > 0:
		var cut := int(_tier_growth(String(f.get("id", ""))).get("miss_cut", 0))
		ticks = maxi(1, ticks - cut)
	var phase := String(f["phase"])
	if phase == "active":
		f["recovery_extra"] = int(f.get("recovery_extra", 0)) + ticks
	elif phase == "recovery" or phase == "windup":
		f["phase_end"] = int(f["phase_end"]) + ticks


func _push_apart(attacker_id: String, steps: int) -> void:
	if steps <= 0:
		return
	var attacker: Dictionary = fighters[attacker_id]
	var other: Dictionary = fighters[opponent_of(attacker_id)]
	if attacker_id == "left":
		other["pos"] = clampf(
			float(other["pos"]) + float(steps), float(attacker["pos"]), float(MAX_DISTANCE)
		)
	else:
		other["pos"] = clampf(float(other["pos"]) - float(steps), 0.0, float(attacker["pos"]))


func _move_close(fid: String) -> void:
	var f: Dictionary = fighters[fid]
	var other: Dictionary = fighters[opponent_of(fid)]
	if fid == "left":
		f["pos"] = clampf(float(f["pos"]) + 2.0, 0.0, float(other["pos"]))
	else:
		f["pos"] = clampf(float(f["pos"]) - 2.0, float(other["pos"]), float(MAX_DISTANCE))


func _move_back(fid: String) -> void:
	var f: Dictionary = fighters[fid]
	var other: Dictionary = fighters[opponent_of(fid)]
	if fid == "left":
		var new_left := float(f["pos"]) - 2.0
		if new_left < 0.0:
			other["pos"] = clampf(float(other["pos"]) - new_left, 0.0, float(MAX_DISTANCE))
			f["pos"] = 0.0
		else:
			f["pos"] = new_left
	else:
		var new_right := float(f["pos"]) + 2.0
		if new_right > float(MAX_DISTANCE):
			other["pos"] = clampf(
				float(other["pos"]) - (new_right - float(MAX_DISTANCE)), 0.0, float(MAX_DISTANCE)
			)
			f["pos"] = float(MAX_DISTANCE)
		else:
			f["pos"] = new_right


# --- the opponent's brain --------------------------------------------------


## The opponent's simple brain, now on the real-time clock: item when hurt,
## a prop when hurt, back off at health 3 or lower, close from far, strike in
## band. Returns an action id or "".
# gdlint: disable=max-returns
func brain_choice() -> String:
	if fighters.is_empty() or finished:
		return ""
	if not fighters.has("right") or not bool(fighters["right"].get("npc", false)):
		return ""
	var fid := "right"
	var f: Dictionary = fighters[fid]
	if String(f["phase"]) != "idle" or bool(f["staggered"]) or bool(f["down"]):
		return ""
	var brain: Dictionary = npc_data.get("brain", {})
	var health := int(f["health"])
	var item_id := String(npc_data.get("item", ""))
	if (
		health <= int(brain.get("item_health", 5))
		and not item_id.is_empty()
		and not f["used_items"].has(item_id)
		and bool(action_check(fid, "item:" + item_id).get("ok", false))
	):
		return "item:" + item_id
	if health <= int(brain.get("hurt_health", 5)):
		for prop_id: Variant in _active_props():
			var prop_action := "prop:" + String(prop_id)
			if bool(action_check(fid, prop_action).get("ok", false)):
				return prop_action
	if (
		health <= int(brain.get("back_off_health", 3))
		and bool(action_check(fid, "back_off").get("ok", false))
	):
		return "back_off"
	if band() == "far" and bool(action_check(fid, "close").get("ok", false)):
		return "close"
	if band() in STRIKE_BANDS:
		if bool(action_check(fid, "strike").get("ok", false)):
			return "strike"
	if bool(action_check(fid, "close").get("ok", false)):
		return "close"
	return "brace"


func _brain_action() -> String:
	var choice := brain_choice()
	if choice != "strike":
		return choice
	var f: Dictionary = fighters["right"]
	var best := "strike"
	var best_hit := -1
	for stage: String in ["start", "middle", "end"]:
		for mid: Variant in f["chosen"].get(stage, []):
			var move: Dictionary = f["chosen_moves"].get(String(mid), {})
			if move.is_empty():
				continue
			var cat := String(move.get("category", ""))
			if not ["offence_high", "offence_low", "powerful", "weapon", "surroundings"].has(cat):
				continue
			var action_id := "move:" + String(mid)
			if not bool(action_check("right", action_id).get("ok", false)):
				continue
			var pct := percent_for_action("right", action_id)
			if int(pct["hit"]) > best_hit:
				best_hit = int(pct["hit"])
				best = action_id
	return best


func _npc_think() -> void:
	if finished:
		return
	if not fighters.has("right") or not bool(fighters["right"].get("npc", false)):
		return
	if trainer_mode:
		_trainer_think()
		return
	var choice := _brain_action()
	if choice.is_empty():
		return
	begin_move("right", choice, false)


## Runs the opponent until it is idle again, for tests and the old flow.
func run_brain_turns() -> Array:
	var lines: Array = []
	if finished or not fighters.has("right") or not bool(fighters["right"].get("npc", false)):
		return lines
	var f: Dictionary = fighters["right"]
	if String(f["phase"]) == "idle" and not bool(f["staggered"]) and not bool(f["down"]):
		_npc_think()
	var guard := 0
	while not finished and guard < 120 and String(fighters["right"]["phase"]) != "idle":
		guard += 1
		_advance_one()
	lines = log.duplicate()
	return lines


# --- finish and replay -----------------------------------------------------


## Extra result facts for a shared party creature fight: each present member's
## health, the killing member and one plain share line for each present member.
func _add_party_result_fields(out: Dictionary, winner_id: String) -> void:
	if not party_mode:
		return
	out["party_mode"] = true
	out["party_members"] = party_order.duplicate()
	var health: Dictionary = {}
	for raw_owner: Variant in party_order:
		var owner := String(raw_owner)
		var fighter: Dictionary = party_roster.get(owner, {})
		if fighter.is_empty():
			continue
		health[owner] = maxi(0, int(fighter.get("health", 0)))
	out["party_health"] = health
	if winner_id != "left" or party_active.is_empty():
		return
	out["killer"] = party_active
	var lines: Array = []
	var share_for: Dictionary = {}
	for raw_owner: Variant in party_order:
		var owner := String(raw_owner)
		if not party_roster.has(owner):
			continue
		var line := owner + " shares the kill."
		lines.append(line)
		share_for[owner] = line
	out["share_lines"] = lines
	out["share_for"] = share_for


func _finish(winner_id: String, loser_id: String, reason: String) -> void:
	finished = true
	result = {
		"winner": winner_id,
		"loser": loser_id,
		"reason": reason,
		"rounds": mini(round_of(), MAX_ROUNDS),
		"clock": clock,
		"health":
		{
			"left": int(fighters["left"]["health"]),
			"right": int(fighters["right"]["health"]),
		},
		"seed": seed_value,
		"mode": mode,
		"setup": setup.duplicate(true),
		"world": world_state(),
		"style":
		{
			"left": fighters["left"]["style"].duplicate(true),
			"right": fighters["right"]["style"].duplicate(true),
		},
		"replay": _replay_record(),
	}
	_add_party_result_fields(result, winner_id)


func _finish_by_rounds() -> void:
	finished = true
	var left_health := int(fighters["left"]["health"])
	var right_health := int(fighters["right"]["health"])
	var winner := ""
	var loser := ""
	if left_health > right_health:
		winner = "left"
		loser = "right"
	elif right_health > left_health:
		winner = "right"
		loser = "left"
	result = {
		"winner": winner,
		"loser": loser,
		"reason": "rounds",
		"rounds": MAX_ROUNDS,
		"clock": clock,
		"health": {"left": left_health, "right": right_health},
		"seed": seed_value,
		"mode": mode,
		"setup": setup.duplicate(true),
		"world": world_state(),
		"style":
		{
			"left": fighters["left"]["style"].duplicate(true),
			"right": fighters["right"]["style"].duplicate(true),
		},
		"replay": _replay_record(),
	}
	_add_party_result_fields(result, winner)


func _replay_record() -> Dictionary:
	if _replaying:
		return {}
	return {
		"journal": journal.duplicate(true),
		"log_hash": _hash_lines(log),
		"clock": clock,
		"finished": finished,
	}


func _hash_lines(lines: Array) -> String:
	var text := "\n".join(PackedStringArray(lines))
	return str(text.hash())


## Replays the recorded inputs on a fresh fight with the same seed. The same
## inputs always give the same log and the same result.
func replay() -> Dictionary:
	if _start_args.is_empty():
		return {"ok": false, "line": "no start to replay"}
	var again = get_script().new()
	var args: Dictionary = _start_args
	if String(args.get("kind", "npc")) == "creature":
		again.start_creature(
			int(args["seed"]),
			String(args["owner"]),
			String(args["role"]),
			(args["party"] as Dictionary).duplicate(true),
			args["roles"],
			args["skills"],
			(args.get("style", {}) as Dictionary).duplicate(true),
			String(args.get("creature", "")),
			args.get("party_members", []) as Array
		)
	elif String(args.get("kind", "npc")) == "trainer":
		again.start_training(
			int(args["seed"]),
			String(args["owner"]),
			String(args["role"]),
			(args["party"] as Dictionary).duplicate(true),
			args["roles"],
			args["skills"],
			(args.get("style", {}) as Dictionary).duplicate(true),
			int(args.get("step", -1))
		)
	elif String(args.get("kind", "npc")) == "npc":
		again.start_npc(
			int(args["seed"]),
			String(args["owner"]),
			String(args["role"]),
			(args["party"] as Dictionary).duplicate(true),
			args["roles"],
			args["skills"],
			(args.get("style", {}) as Dictionary).duplicate(true)
		)
	else:
		again.start_pvp(
			int(args["seed"]),
			String(args["owner_a"]),
			String(args["role_a"]),
			(args["party_a"] as Dictionary).duplicate(true),
			String(args["owner_b"]),
			String(args["role_b"]),
			(args["party_b"] as Dictionary).duplicate(true),
			args["roles"],
			args["skills"]
		)
	again.auto_npc = auto_npc
	again._replaying = true
	for entry: Dictionary in journal:
		var kind := String(entry.get("kind", ""))
		if kind == "pick":
			again.pick_move(String(entry["fid"]), String(entry["id"]))
		elif kind == "move":
			again.begin_move(String(entry["fid"]), String(entry["id"]))
		elif kind == "press":
			again.timed_press(String(entry["fid"]))
		elif kind == "ring":
			again.choose_ring(String(entry["fid"]), String(entry["ring"]))
		elif kind == "advance":
			again.advance(int(entry["ticks"]))
		elif kind == "act":
			again.act(String(entry["fid"]), String(entry["id"]))
		elif kind == "creature_play":
			again.creature_play(String(entry["fid"]), String(entry["id"]))
	var same_log: bool = again.log == log
	var core_now: Dictionary = result.duplicate(true)
	core_now.erase("replay")
	var core_again: Dictionary = again.result.duplicate(true)
	core_again.erase("replay")
	var same_result: bool = core_now == core_again
	return {
		"ok": same_log and same_result,
		"same_log": same_log,
		"same_result": same_result,
		"log": again.log.duplicate(),
		"result": again.result.duplicate(true),
		"state": "idle" if String(again.result.get("reason", "")) != "" else "",
	}


func _finish_by_health_if_needed(attacker_id: String) -> void:
	if finished:
		return
	var other_id := opponent_of(attacker_id)
	if int(fighters[other_id]["health"]) <= 0:
		_finish(attacker_id, other_id, "health")


func _check_health_end() -> void:
	if finished:
		return
	if int(fighters["right"]["health"]) <= 0:
		_finish("left", "right", "health")
	elif int(fighters["left"]["health"]) <= 0:
		_finish("right", "left", "health")


# --- public state ----------------------------------------------------------


func camera_state() -> Dictionary:
	var left: Dictionary = fighters.get("left", {})
	var right: Dictionary = fighters.get("right", {})
	if left.is_empty() or right.is_empty():
		return {"center": 3.0, "zoom": 1.0, "focus": "line"}
	var lp := float(left.get("pos", 0.0))
	var rp := float(right.get("pos", START_DISTANCE))
	var center := (lp + rp) * 0.5
	var zoom := 1.0 + clampf(float(MAX_DISTANCE) - distance(), 0.0, 6.0) * 0.06
	var focus := "line"
	if bool(left.get("down", false)):
		center = lp
		zoom += 0.15
		focus = "left fall"
	elif bool(right.get("down", false)):
		center = rp
		zoom += 0.15
		focus = "right fall"
	elif bool(left.get("parry_ready", false)):
		focus = "left parry"
	elif bool(right.get("parry_ready", false)):
		focus = "right parry"
	return {"center": center, "zoom": zoom, "focus": focus}


func _public_move(move: Dictionary) -> Dictionary:
	if move.is_empty():
		return {}
	return {
		"id": String(move.get("id", "")),
		"name": String(move.get("name", "")),
		"label": String(move.get("label", move.get("name", ""))),
		"category": String(move.get("category", "")),
		"parts": move.get("parts", {}).duplicate(true),
		"windup": int(move.get("windup", 0)),
		"active": int(move.get("active", 0)),
		"recovery": int(move.get("recovery", 0)),
		"kind": String(move.get("kind", "")),
		"line": String(move.get("line", "")),
		"effect": String(move.get("effect", "strike")),
		"special": String(move.get("special", "")),
	}


func _public_fighter(f: Dictionary, mine: String) -> Dictionary:
	var phase := String(f["phase"])
	var fid := String(f["id"])
	var shown_move: Dictionary = f.get("move", {})
	if creature_mode and fid != mine:
		shown_move = {}
	elif (
		fid != mine
		and (phase == "windup" or phase == "active")
		and not String(shown_move.get("table_id", "")).is_empty()
	):
		shown_move = {}
	var span := maxi(1, int(f["phase_end"]) - int(f["phase_start"]))
	var phase_t := 0.0
	if phase != "idle":
		phase_t = clampf(float(clock - int(f["phase_start"])) / float(span), 0.0, 1.0)
	var style_top_values := {}
	for key: String in [
		"line", "angle", "distance", "ground", "when", "weight", "link", "category"
	]:
		style_top_values[key] = style_top(String(f["id"]), key)
	return {
		"id": String(f["id"]),
		"name": String(f["name"]),
		"colour": String(f["colour"]),
		"npc": bool(f["npc"]),
		"mine": String(f["id"]) == mine,
		"health": int(f["health"]),
		"health_max": int(f["health_max"]),
		"poise": int(f["poise"]),
		"poise_max": int(f["poise_max"]),
		"stamina": int(f["stamina"]),
		"stamina_max": int(f["stamina_max"]),
		"balance": int(f["balance"]),
		"balance_max": int(f["balance_max"]),
		"pos": float(f["pos"]),
		"facing": int(f["facing"]),
		"staggered": bool(f["staggered"]),
		"down": bool(f["down"]),
		"open": bool(f["open"]),
		"stance": String(f["stance"]),
		"guard_defence": int(f["guard_defence"]),
		"phase": phase,
		"phase_start": int(f["phase_start"]),
		"phase_end": int(f["phase_end"]),
		"phase_t": phase_t,
		"move": _public_move(shown_move),
		"tell": _public_tell(fid),
		"read_edge": int(f.get("read_edge", 0)),
		"parry_ready": bool(f.get("parry_ready", false)),
		"style": style_label(String(f["id"])),
		"style_top": style_top_values,
		"style_counts": f["style"].duplicate(true),
		"picks":
		{
			"start": (f["chosen"]["start"] as Array).size(),
			"middle": (f["chosen"]["middle"] as Array).size(),
			"end": (f["chosen"]["end"] as Array).size(),
		},
	}


## What one client may see. It holds the state, the percents and the buttons,
## never a die and never the other fighter's coming pick.
func state_for(owner: String) -> Dictionary:
	var me := fighter_of(owner)
	if me.is_empty() and not fighters.is_empty():
		me = "left"
	var buttons: Array = []
	var offers: Array = []
	var pct_current: Dictionary = {}
	var parry: Dictionary = {"open": -1, "close": -1, "ready": false, "windup": false}
	var ring: Dictionary = {
		"choices": RING_CHOICES.duplicate(),
		"choice": "",
		"late": false,
		"valid": false,
		"rule": RING_RULE,
	}
	var stage := ""
	var need := 0
	var have := 0
	if not me.is_empty():
		buttons = button_defs(me)
		for button: Dictionary in buttons:
			if finished:
				button["disabled"] = true
				button["reason"] = "the fight is over"
		if not creature_mode:
			stage = pick_stage_for(me)
			if not stage.is_empty():
				need = _need_for(stage)
				have = (fighters[me]["chosen"][stage] as Array).size()
				offers = offers_for(me, stage)
		var f: Dictionary = fighters[me]
		var action_id := String(f.get("action_id", ""))
		if action_id.is_empty():
			action_id = "table:m1" if creature_mode else "strike"
		pct_current = percent_for_action(me, action_id)
		pct_current["lines"] = _percent_core(me, _action_info(me, action_id)).get("lines", [])
		pct_current["percent_line"] = percent_line(pct_current)
		pct_current["link_line"] = link_delta(me, _action_info(me, action_id).get("move", {})).get(
			"text", "first move +0"
		)
		if creature_mode:
			ring["choices"] = []
		var my_ring := String(f.get("ring_choice", ""))
		var ring_late := bool(f.get("ring_late", false))
		ring["choice"] = my_ring
		ring["late"] = ring_late
		ring["valid"] = not my_ring.is_empty() and not ring_late
		var other_id := opponent_of(me)
		if fighters.has(other_id):
			var win := _parry_window_for(me, other_id)
			parry = {
				"open": int(win["open"]),
				"close": int(win["close"]),
				"ready": bool(f["parry_ready"]),
				"windup": String(fighters[other_id]["phase"]) == "windup",
			}
	var view_fighters := {}
	for fid: String in fighters:
		view_fighters[fid] = _public_fighter(fighters[fid], me)
	var tells := {}
	for fid: String in fighters:
		tells[fid] = _public_tell(fid)
	var creature_public := {}
	var reading_public := {}
	var show_tell := creature_pending_tell if not finished and awaiting_creature_pick else ""
	var show_clear := creature_pending_tell_clear and not finished and awaiting_creature_pick
	var show_state := ("clear" if show_clear else "vague") if not show_tell.is_empty() else ""
	if creature_mode:
		var right: Dictionary = fighters.get("right", {})
		var timing: Variant = creature_def.get("timing", {})
		var damage: Variant = creature_def.get("damage", {})
		var timing_dict: Dictionary = timing if typeof(timing) == TYPE_DICTIONARY else {}
		var damage_dict: Dictionary = damage if typeof(damage) == TYPE_DICTIONARY else {}
		var shown_hit := int(pct_current.get("hit", 0))
		var shown_block := int(pct_current.get("block", 0))
		var pending_kind := ""
		if not creature_pending_intent.is_empty():
			pending_kind = String(table_move_def(creature_pending_intent).get("kind", ""))
		creature_public = {
			"party_mode": party_mode,
			"turn": party_active if party_mode else String(fighters.get("left", {}).get("owner", "")),
			"party_members": party_order.duplicate(),
			"id": creature_kind_id,
			"name": String(right.get("name", "")),
			"colour": String(right.get("colour", "")),
			"health": int(right.get("health", 0)),
			"health_max": int(right.get("health_max", 0)),
			"windup": int(timing_dict.get("windup", 0)),
			"active": int(timing_dict.get("active", 0)),
			"recovery": int(timing_dict.get("recovery", 0)),
			"damage_min": int(damage_dict.get("min", 1)),
			"damage_max": int(damage_dict.get("max", 1)),
			"round": creature_round,
			"tell": show_tell,
			"tell_state": show_state,
			"tell_clear": show_clear,
			"intent": (
				pending_kind
				if not finished and show_clear
				else ("unknown" if not finished else "")
			),
			"reading_skill": _reading_skill(),
			"reading_level": creature_read_level,
			"reading_chance": creature_read_chance,
			"reading_bonus": creature_read_bonus,
			"shown_hit": shown_hit,
			"shown_block": shown_block,
			"awaiting_pick": awaiting_creature_pick,
		}
		reading_public = {
			"skill": _reading_skill(),
			"level": creature_read_level,
			"chance": creature_read_chance,
			"bonus": creature_read_bonus,
			"tell": show_tell,
			"tell_state": show_state,
			"tell_clear": show_clear,
			"shown_hit": shown_hit,
			"shown_block": shown_block,
		}
	var moment := _current_moment()
	if not moment.is_empty():
		pct_current["hit"] = int(moment.get("hit", 0))
		pct_current["block"] = int(moment.get("block", 0))
		if not String(moment.get("factor_line", "")).is_empty():
			pct_current["factor_line"] = String(moment.get("factor_line", ""))
		pct_current["lines"] = (moment.get("lines", []) as Array).duplicate()
		pct_current["percent_line"] = percent_line(pct_current)
		pct_current["moment"] = moment.duplicate(true)
	return {
		"mode": mode,
		"creature": creature_public,
		"reading": reading_public,
		"seed": seed_value,
		"setup": setup.duplicate(true),
		"env": env.duplicate(true),
		"env_lines": env_lines(),
		"time_of_day": time_of_day,
		"spot_index": spot_index,
		"spot":
		{
			"index": spot_index,
			"name": "second spot" if spot_index > 0 else "first spot",
			"ground": (env.get("ground", {}) as Dictionary).duplicate(true),
			"light": String(env.get("light", "day")),
			"props": _active_props().duplicate(),
			"cover": (env.get("cover", []) as Array).duplicate(),
			"clutter": _active_props().duplicate(),
		},
		"prop_states": prop_states.duplicate(true),
		"crowd_state": crowd_state.duplicate(true),
		"weather": String(env.get("weather", "clear")),
		"world": world_state(),
		"clock": clock,
		"time": float(clock) / 10.0,
		"round": creature_round if creature_mode else round_of(),
		"max_rounds": MAX_ROUNDS,
		"max_clock": MAX_CLOCK,
		"distance": distance_int(),
		"distance_f": distance(),
		"band": band(),
		"you": me,
		"finished": finished,
		"result": result.duplicate(true),
		"log": log.duplicate(),
		"last_log": last_lines.duplicate(),
		"fighters": view_fighters,
		"buttons": buttons,
		"picks":
		{
			"stage": stage,
			"need": need,
			"have": have,
			"offers": offers,
			"chosen":
			{
				"start":
				(fighters[me]["chosen"]["start"] as Array).size() if not me.is_empty() else 0,
				"middle":
				(fighters[me]["chosen"]["middle"] as Array).size() if not me.is_empty() else 0,
				"end": (fighters[me]["chosen"]["end"] as Array).size() if not me.is_empty() else 0,
			},
		},
		"percent": pct_current,
		"odds_preview": odds_preview_for(owner),
		"progress": Progress.public_state(fighters[me] if not me.is_empty() else {}, progress_data),
		"progress_line":
		Progress.status_line(fighters[me] if not me.is_empty() else {}, progress_data),
		"moment": moment,
		"ring": ring,
		"parry": parry,
		"tells": tells,
		"trainer": _trainer_public(),
		"stop_flash": stop_flash,
		"camera": camera_state(),
	}
