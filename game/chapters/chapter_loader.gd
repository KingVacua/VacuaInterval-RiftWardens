extends RefCounted
## Reads one chapter file and checks its shape.
##
## A chapter is data: game/chapters/<id>.json. This file holds the rules, never
## the story. Story text comes from KingVacua/VacuaInterval-Canon, so this repo
## ships placeholder text only, and every placeholder starts with PLACEHOLDER:.
##
## Bad data never crashes the game. A load collects its problems in `errors` and
## returns an empty chapter; the caller shows the messages.

const Method := preload("res://rpg/method.gd")
const Skills := preload("res://rpg/skills.gd")
const PLACEHOLDER := "PLACEHOLDER:"
const KINDS := ["text", "choice", "combat", "rest"]
## The tags a beat or a choice may add weight to. See trait-method.md, 3.1.
const TAGS := ["sneak", "talk", "strike", "tend", "study", "carry", "wait", "take"]
## The conditions the game can read. See trait-method.md, 3.3.
const CONDITIONS := [
	"low_health",
	"no_items",
	"three_items",
	"alone",
	"first_to_act",
	"last_to_act",
	"after_rest",
	"without_rest",
]
const TEXT_STATUS := ["placeholder", "canon"]
const REQUIRED := ["id", "title", "issue", "text_status", "beats"]
## The three stats a check may name. game/rpg/characters.json holds the roles.
const STATS := ["might", "wits", "nerve"]

var errors: Array = []
## Lines the chapter is allowed to carry but the player should know about, such
## as a tag that no skill names. A note is not an error.
var notes: Array = []
var _noted := {}
var _skills := {}


## Reads `path`. Returns the checked chapter, or {} when it cannot be played.
func load_file(path: String) -> Dictionary:
	errors = []
	if not FileAccess.file_exists(path):
		_fail("cannot reach the chapter file: " + path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		_fail("the chapter file is empty: " + path)
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		_fail("the chapter file is not a JSON object: " + path)
		return {}
	return check(data, path.get_file())


## Checks a chapter that is already in memory. `name` appears in the messages.
func check(data: Dictionary, name := "chapter") -> Dictionary:
	errors = []
	notes = []
	_noted = {}
	_skills = Skills.load_skills()
	for field: String in REQUIRED:
		if not data.has(field):
			_fail(name + ': missing required field "' + field + '"')
	if not errors.is_empty():
		return {}
	var status := String(data["text_status"])
	if not TEXT_STATUS.has(status):
		_fail(name + ': text_status must be "placeholder" or "canon", not "' + status + '"')
	if typeof(data["beats"]) != TYPE_ARRAY:
		_fail(name + ': "beats" must be a list')
	if not errors.is_empty():
		return {}
	var beats: Array = data["beats"]
	if beats.is_empty():
		_fail(name + ": no beats. A chapter needs at least one beat.")
		return {}
	_check_beats(beats, name, status)
	if not errors.is_empty():
		return {}
	_check_links(data, beats, name)
	if not errors.is_empty():
		return {}
	var out: Dictionary = data.duplicate(true)
	out["id"] = String(data["id"])
	out["issue"] = int(data["issue"])
	var start := String(data.get("start", ""))
	out["start"] = start if not start.is_empty() else String(beats[0]["id"])
	return out


func _fail(message: String) -> void:
	errors.append(message)


func _check_beats(beats: Array, name: String, status: String) -> void:
	var seen := {}
	for i in beats.size():
		var where := name + ": beat " + str(i + 1)
		if typeof(beats[i]) != TYPE_DICTIONARY:
			_fail(where + " is not an object")
			continue
		var beat: Dictionary = beats[i]
		var id := String(beat.get("id", ""))
		if id.is_empty():
			_fail(where + ' has no "id"')
		elif seen.has(id):
			_fail(where + ' repeats the id "' + id + '"')
		else:
			seen[id] = true
			where = name + ': beat "' + id + '"'
		var kind := String(beat.get("kind", ""))
		if not KINDS.has(kind):
			_fail(where + ' has kind "' + kind + '"; use text, choice, combat or rest')
		_check_text(String(beat.get("text", "")), where, status)
		_check_way_on(beat, kind, where, status)
		_check_rpg(beat, where)


func _check_text(text: String, where: String, status: String) -> void:
	if text.is_empty():
		_fail(where + " has no text")
		return
	var marked := text.begins_with(PLACEHOLDER)
	if status == "placeholder" and not marked:
		_fail(where + " text is not marked PLACEHOLDER:; this repo holds no story text")
	if status == "canon" and marked:
		_fail(where + " still holds placeholder text; remove the PLACEHOLDER: marker")


func _check_way_on(beat: Dictionary, kind: String, where: String, status: String) -> void:
	if not beat.has("next"):
		_fail(where + ' has no "next" (use "" to end the chapter)')
		return
	if kind == "choice":
		if not String(beat["next"]).is_empty():
			_fail(
				where + ' is a choice, so each choice names the way on; leave its own "next" empty'
			)
		_check_choices(beat, where, status)


func _check_choices(beat: Dictionary, where: String, status: String) -> void:
	if typeof(beat.get("choices")) != TYPE_ARRAY:
		_fail(where + ' is a choice but has no "choices" list')
		return
	var choices: Array = beat["choices"]
	if choices.is_empty():
		_fail(where + ' has an empty "choices" list')
	for i in choices.size():
		var spot := where + ", choice " + str(i + 1)
		if typeof(choices[i]) != TYPE_DICTIONARY:
			_fail(spot + " is not an object")
			continue
		var choice: Dictionary = choices[i]
		_check_text(String(choice.get("text", "")), spot, status)
		if not choice.has("next"):
			_fail(spot + ' has no "next" (use "" to end the chapter)')
		_check_tags(choice.get("tags"), spot)
		if choice.has("costly") and typeof(choice["costly"]) != TYPE_BOOL:
			_fail(spot + ': "costly" must be true or false')


## The role-playing fields: a check, a health cost, a rest, an item, experience.
## A bad one is reported with the beat and the field, never as a crash.
func _check_rpg(beat: Dictionary, where: String) -> void:
	_check_tags(beat.get("tags"), where)
	if beat.has("condition_offer"):
		var value: Variant = beat["condition_offer"]
		if typeof(value) == TYPE_STRING:
			if not CONDITIONS.has(String(value)):
				_fail(
					(
						where
						+ ': condition "'
						+ String(value)
						+ '" is not one the game can read: '
						+ ", ".join(CONDITIONS)
					)
				)
		elif typeof(value) != TYPE_BOOL:
			_fail(where + ': "condition_offer" must be true, false or a condition name')
	if beat.has("discovery"):
		_check_discovery(beat["discovery"], where)
	if beat.has("check"):
		_check_check(beat, where)
	if beat.has("health_cost"):
		var cost: Variant = beat["health_cost"]
		if typeof(cost) != TYPE_DICTIONARY:
			_fail(where + ': "health_cost" must be an object with "pass" and "fail"')
		else:
			for key: String in ["pass", "fail"]:
				if not cost.has(key):
					_fail(where + ': "health_cost" has no "' + key + '"')
				elif not _is_number(cost[key]):
					_fail(where + ': health_cost "' + key + '" must be a number')
				elif int(cost[key]) < 0:
					_fail(where + ': health_cost "' + key + '" cannot be negative')
	if beat.has("rest"):
		var rest: Variant = beat["rest"]
		if typeof(rest) != TYPE_DICTIONARY or not rest.has("health"):
			_fail(where + ': "rest" must be an object with "health"')
		elif not _is_number(rest["health"]):
			_fail(where + ': rest "health" must be a number')
		elif int(rest["health"]) < 0:
			_fail(where + ': rest "health" cannot be negative')
	if beat.has("item"):
		_check_item(beat["item"], where)
	if beat.has("experience"):
		if not _is_number(beat["experience"]):
			_fail(where + ': "experience" must be a number')
		elif int(beat["experience"]) < 0:
			_fail(where + ': "experience" cannot be negative')


func _check_check(beat: Dictionary, where: String) -> void:
	if String(beat.get("kind", "")) == "choice":
		_fail(
			where + " is a choice, so it takes its way on from its choices and cannot carry a check"
		)
		return
	var check: Variant = beat["check"]
	if typeof(check) != TYPE_DICTIONARY:
		_fail(where + ': "check" must be an object with stat, target, pass and fail')
		return
	var stat := String(check.get("stat", ""))
	if stat.is_empty():
		_fail(where + ': "check" has no "stat"')
	elif not STATS.has(stat):
		_fail(where + ': check names stat "' + stat + '"; use might, wits or nerve')
	if not check.has("target"):
		_fail(where + ': "check" has no "target"')
	elif not _is_number(check["target"]):
		_fail(where + ': check "target" must be a number')
	elif int(check["target"]) < 1:
		_fail(where + ': check "target" must be 1 or more')
	for field: String in ["pass", "fail"]:
		if not check.has(field):
			_fail(where + ': "check" has no "' + field + '"; use "" to end the chapter')
		elif typeof(check[field]) != TYPE_STRING:
			_fail(where + ': check "' + field + '" must be a beat id or ""')
	if check.has("skill"):
		var skill := String(check["skill"])
		if not _skills.has(skill):
			_fail(where + ': check names skill "' + skill + '", which is not in skills.json')
	if check.has("skill_level"):
		if not check.has("skill"):
			_fail(where + ': check has "skill_level" but no "skill"')
		elif not _is_number(check["skill_level"]):
			_fail(where + ': check "skill_level" must be a number')
		elif int(check["skill_level"]) < 1:
			_fail(where + ': check "skill_level" must be 1 or more')
	if not String(beat.get("next", "")).is_empty():
		_fail(
			where + ' carries a check, so its own "next" stays empty; the check names pass and fail'
		)


func _check_tags(value: Variant, where: String) -> void:
	if value == null:
		return
	if typeof(value) != TYPE_ARRAY:
		_fail(where + ': "tags" must be a list of tags')
		return
	for tag: Variant in value:
		if not TAGS.has(String(tag)):
			_fail(where + ': tag "' + String(tag) + '" is not one of ' + ", ".join(TAGS))
			continue
		_note_skill(String(tag))


## A tag that no skill names is allowed. It changes no skill, and the loader
## says so once, so a chapter author can see the gap without a failure.
func _note_skill(tag: String) -> void:
	if not Skills.for_tag(_skills, tag).is_empty() or _noted.has(tag):
		return
	_noted[tag] = true
	notes.append('tag "' + tag + '" has no skill, so it changes no skill')


## A discovery grants a characteristic, a bond or a ritual, and leaves the pool.
func _check_discovery(value: Variant, where: String) -> void:
	if typeof(value) != TYPE_DICTIONARY:
		_fail(where + ': "discovery" must be an object with "id" and "grants"')
		return
	if String(value.get("id", "")).is_empty():
		_fail(where + ': "discovery" has no "id"')
	var grants := String(value.get("grants", ""))
	if grants.is_empty():
		_fail(where + ': "discovery" has no "grants"')
		return
	var traits := Method.load_traits()
	var rituals := Method.load_rituals()
	if not traits.has(grants) and not rituals.has(grants):
		_fail(where + ': discovery grants "' + grants + '", which is not a trait or a ritual')
	var requires := String(value.get("requires", ""))
	if not requires.is_empty() and not traits.has(requires):
		_fail(where + ': discovery requires "' + requires + '", which is not a trait')


func _check_item(value: Variant, where: String) -> void:
	if typeof(value) != TYPE_DICTIONARY:
		_fail(where + ': "item" must be an object with "give" or "take"')
		return
	var give := String(value.get("give", ""))
	var take := String(value.get("take", ""))
	if give.is_empty() and take.is_empty():
		_fail(where + ': "item" needs a "give" or a "take" id')
	if not give.is_empty() and not take.is_empty():
		_fail(where + ': "item" has both "give" and "take"; use one')


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


func _check_links(data: Dictionary, beats: Array, name: String) -> void:
	var ids := {}
	for item: Variant in beats:
		var beat: Dictionary = item
		ids[String(beat["id"])] = true
	var start := String(data.get("start", ""))
	if not start.is_empty() and not ids.has(start):
		_fail(name + ': "start" names beat "' + start + '", which is not in this chapter')
	for item: Variant in beats:
		var beat: Dictionary = item
		var from := 'beat "' + String(beat["id"]) + '"'
		_check_link(beat.get("next"), ids, name, from)
		if typeof(beat.get("check")) == TYPE_DICTIONARY:
			var check: Dictionary = beat["check"]
			_check_link(check.get("pass"), ids, name, from + ", check pass")
			_check_link(check.get("fail"), ids, name, from + ", check fail")
		if typeof(beat.get("choices")) != TYPE_ARRAY:
			continue
		var choices: Array = beat["choices"]
		for i in choices.size():
			var choice: Dictionary = choices[i]
			_check_link(choice.get("next"), ids, name, from + ", choice " + str(i + 1))


func _check_link(target: Variant, ids: Dictionary, name: String, where: String) -> void:
	if target == null:
		return
	var next := String(target)
	if next.is_empty():
		return
	if not ids.has(next):
		_fail(name + ": " + where + ' goes to "' + next + '", which is not a beat in this chapter')
