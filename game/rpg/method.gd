extends RefCounted
## The method: how a character becomes different. See trait-method.md.
##
## A player never picks a build. Acts, dice, conditions, discoveries, rituals and
## costly choices add weight to one hidden table. The table decides what is
## offered. Nothing here writes story text: every name and hint is a placeholder
## from game/rpg/traits.json.
##
## A character is a plain Dictionary, so the host can send it to every player as
## JSON. The five lists are kept apart on purpose: each kind changes something
## different.

const KINDS := ["talent", "trait", "characteristic", "mark", "bond"]
const SLOTS := {"talent": 2, "trait": 4, "characteristic": 3, "mark": 2, "bond": 3}
const CAP := 30
const OFFERS_PER_CHAPTER := 3
const CHANGES_PER_CHAPTER := 1
const RELEASE_COST := 3
const TRAITS_PATH := "res://rpg/traits.json"
const RITUALS_PATH := "res://rpg/rituals.json"
const TAGS := ["sneak", "talk", "strike", "tend", "study", "carry", "wait", "take"]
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
const HINT_AT := 3
const TRAIT_AT := 6
const TALENT_AT := 10
const CONDITION_AT := 2
const CHANCE_SIX := 2
const CHANCE_ONE := 2
const RELEASE_WEIGHT := 3


## The entries in the data file, by id. Empty when the file cannot be read.
static func load_traits(path := TRAITS_PATH) -> Dictionary:
	var data := _read(path)
	var out := {}
	for entry: Variant in data.get("traits", []):
		if typeof(entry) == TYPE_DICTIONARY and not String(entry.get("id", "")).is_empty():
			out[String(entry["id"])] = entry
	return out


static func load_rituals(path := RITUALS_PATH) -> Dictionary:
	var data := _read(path)
	var out := {}
	for entry: Variant in data.get("rituals", []):
		if typeof(entry) == TYPE_DICTIONARY and not String(entry.get("id", "")).is_empty():
			out[String(entry["id"])] = entry
	return out


static func load_tags(path := TRAITS_PATH) -> Array:
	return _read(path).get("tags", TAGS)


static func load_conditions(path := TRAITS_PATH) -> Array:
	return _read(path).get("conditions", CONDITIONS)


static func load_hints(path := TRAITS_PATH) -> Dictionary:
	return _read(path).get("hints", {})


static func hint_for(hints: Dictionary, tag := "") -> String:
	return String(hints.get(tag, "PLACEHOLDER: Something in you is changing."))


## The one hint line at 3 points, once per tag per chapter. Empty before that.
static func hint(character: Dictionary, hints: Dictionary, tag: String) -> String:
	if tag.is_empty() or weight_of(character, tag) < HINT_AT:
		return ""
	var hinted: Dictionary = character.get("hinted", {})
	if bool(hinted.get(tag, false)):
		return ""
	hinted[tag] = true
	character["hinted"] = hinted
	return hint_for(hints, tag)


static func _read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data


## A blank character, or one built from the saved file.
static func new_character(saved := {}) -> Dictionary:
	var character := {
		"talents": [],
		"traits": [],
		"characteristics": [],
		"marks": [],
		"bonds": [],
		"lost": [],
		"refusals": [],
		"weights": {},
		"skills": {},
		"progress_skills": {},
		"skill_cap": {},
		"rituals": {},
		"chance": {},
		"hinted": {},
		"offers_by_source": {},
		"pending": {},
		"journal": [],
		"offers": 0,
		"changes": 0,
		"released": false,
	}
	if typeof(saved) != TYPE_DICTIONARY:
		return character
	for kind: String in KINDS:
		character[_list_for(kind)] = _list(saved.get(_list_for(kind), []))
	for key: String in ["lost", "refusals", "journal"]:
		character[key] = _list(saved.get(key, []))
	for key: String in [
		"weights",
		"skills",
		"progress_skills",
		"skill_cap",
		"rituals",
		"chance",
		"hinted",
		"offers_by_source",
		"pending",
	]:
		character[key] = _dict(saved.get(key, {}))
	character["offers"] = int(saved.get("offers", 0))
	character["changes"] = int(saved.get("changes", 0))
	character["released"] = bool(saved.get("released", false))
	return character


static func _list(value: Variant) -> Array:
	if typeof(value) != TYPE_ARRAY:
		return []
	return value.duplicate(true)


static func _dict(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value.duplicate(true)


## The character of one role in a party. Creates it on first use.
static func character(party: Dictionary, role_id: String) -> Dictionary:
	var all: Dictionary = party.get("characters", {})
	if not all.has(role_id):
		all[role_id] = new_character()
		party["characters"] = all
	return all[role_id]


static func _list_for(kind: String) -> String:
	match kind:
		"talent":
			return "talents"
		"trait":
			return "traits"
		"characteristic":
			return "characteristics"
		"mark":
			return "marks"
		"bond":
			return "bonds"
	return ""


## The list a kind lives in: talent -> talents, and so on.
static func list_for(kind: String) -> String:
	return _list_for(kind)


static func held(character: Dictionary) -> Array:
	var out: Array = []
	for kind: String in KINDS:
		for id: String in character.get(_list_for(kind), []):
			out.append(id)
	return out


static func count(character: Dictionary, kind: String) -> int:
	return character.get(_list_for(kind), []).size()


static func slot_full(character: Dictionary, kind: String) -> bool:
	return count(character, kind) >= int(SLOTS.get(kind, 0))


static func weight_of(character: Dictionary, key: String) -> int:
	return int(character.get("weights", {}).get(key, 0))


static func total_weight(character: Dictionary) -> int:
	var total := 0
	var weights: Dictionary = character.get("weights", {})
	for key: String in weights:
		total += int(weights[key])
	return total


## Adds points to one key, up to the total cap. Returns the new weight.
static func add_weight(character: Dictionary, key: String, points: int) -> int:
	if key.is_empty() or points <= 0:
		return weight_of(character, key)
	var room := CAP - total_weight(character)
	if room <= 0:
		return weight_of(character, key)
	var weights: Dictionary = character.get("weights", {})
	var now := int(weights.get(key, 0)) + mini(points, room)
	weights[key] = now
	character["weights"] = weights
	return now


## One point off every key at chapter end, never below 0.
static func decay(character: Dictionary) -> void:
	var weights: Dictionary = character.get("weights", {})
	for key: String in weights:
		weights[key] = maxi(0, int(weights[key]) - 1)
	character["weights"] = weights
	character["offers"] = 0
	character["changes"] = 0
	character["released"] = false
	character["offers_by_source"] = {}
	character["hinted"] = {}
	character["chance"] = {}


## True when the candidate cannot sit beside anything the character holds. The
## check reads both lists, so one side is enough to stop it.
static func conflicts(held_ids: Array, traits: Dictionary, candidate_id: String) -> bool:
	var entry: Dictionary = traits.get(candidate_id, {})
	var mine: Array = entry.get("conflicts", [])
	for id: String in held_ids:
		if mine.has(id):
			return true
		var other: Dictionary = traits.get(id, {})
		if other.get("conflicts", []).has(candidate_id):
			return true
	return false


## The entries that may be offered now, for one source and one key.
static func eligible(
	character: Dictionary,
	traits: Dictionary,
	pool: Array,
	source: String,
	key: String,
	force := false,
	kind := "",
	any_source := false
) -> Array:
	var out: Array = []
	var held_ids := held(character)
	var lost: Array = character.get("lost", [])
	for id: String in traits:
		var entry: Dictionary = traits[id]
		if not any_source and String(entry.get("source", "")) != source:
			continue
		if not kind.is_empty() and String(entry.get("kind", "")) != kind:
			continue
		if not key.is_empty():
			var tag := String(entry.get("tag", ""))
			var condition := String(entry.get("condition", ""))
			if tag != key and condition != key:
				continue
		if held_ids.has(id) or lost.has(id) or pool.has(id):
			continue
		if conflicts(held_ids, traits, id):
			continue
		var need := int(entry.get("weight", 0))
		if not force and need > 0 and weight_of(character, key) < need:
			continue
		out.append(entry)
	return out


## Opens an offer when the rules allow one. Returns the entry, or {}.
static func maybe_offer(
	character: Dictionary,
	traits: Dictionary,
	pool: Array,
	source: String,
	key: String,
	force := false,
	kind := "",
	any_source := false
) -> Dictionary:
	if character.is_empty() or traits.is_empty():
		return {}
	if total_weight(character) >= CAP:
		return {}
	if int(character.get("offers", 0)) >= OFFERS_PER_CHAPTER:
		return {}
	if int(character.get("changes", 0)) >= CHANGES_PER_CHAPTER:
		return {}
	if not String(character.get("pending", {}).get("id", "")).is_empty():
		return {}
	var by_source: Dictionary = character.get("offers_by_source", {})
	if source == "happenstance" and int(by_source.get("happenstance", 0)) >= 1:
		return {}
	if source == "chance" and int(by_source.get("chance", 0)) >= 1:
		return {}
	var candidates := eligible(character, traits, pool, source, key, force, kind, any_source)
	if candidates.is_empty():
		return {}
	var entry := weighted_pick(candidates, character)
	open_offer(character, entry, source)
	return entry


## Picks one entry from a bag weighted by the character's own table, so a sneaky
## character meets sneaky trouble. Pass `roll` to make the pick repeatable.
static func weighted_pick(candidates: Array, character: Dictionary, roll := -1) -> Dictionary:
	if candidates.is_empty():
		return {}
	var total := 0
	for entry: Dictionary in candidates:
		total += maxi(1, weight_of(character, _key_of(entry)))
	if roll < 0 or roll >= total:
		roll = randi_range(0, total - 1)
	var walk := 0
	for entry: Dictionary in candidates:
		walk += maxi(1, weight_of(character, _key_of(entry)))
		if roll < walk:
			return entry
	return candidates[candidates.size() - 1]


static func _key_of(entry: Dictionary) -> String:
	var tag := String(entry.get("tag", ""))
	if not tag.is_empty():
		return tag
	return String(entry.get("condition", ""))


static func open_offer(character: Dictionary, entry: Dictionary, source := "") -> void:
	var key := _key_of(entry)
	var trigger := source if not source.is_empty() else String(entry.get("source", ""))
	character["pending"] = {
		"id": String(entry.get("id", "")),
		"kind": String(entry.get("kind", "")),
		"source": String(entry.get("source", "")),
		"with": String(entry.get("pairs_with", "")),
		"key": key,
	}
	character["offers"] = int(character.get("offers", 0)) + 1
	var by_source: Dictionary = character.get("offers_by_source", {})
	by_source[trigger] = int(by_source.get(trigger, 0)) + 1
	character["offers_by_source"] = by_source


## Takes the open offer. `replace_id` names what leaves a full slot.
static func accept(
	character: Dictionary, traits: Dictionary, entry: Dictionary, replace_id := ""
) -> Dictionary:
	var pending: Dictionary = character.get("pending", {})
	if pending.is_empty() or String(pending.get("id", "")) != String(entry.get("id", "")):
		return {"ok": false, "line": "There is no open offer for that."}
	if int(character.get("changes", 0)) >= CHANGES_PER_CHAPTER:
		return {"ok": false, "line": "One change per chapter."}
	var kind := String(entry.get("kind", ""))
	var list := _list_for(kind)
	if list.is_empty():
		return {"ok": false, "line": "That is not one of the five kinds."}
	var ids: Array = character[list]
	if ids.size() >= int(SLOTS[kind]):
		if replace_id.is_empty():
			return {
				"ok": false, "line": "The slot is full. Choose what to release.", "replace": true
			}
		if not ids.has(replace_id):
			return {"ok": false, "line": "That is not in the slot."}
		ids.erase(replace_id)
		character["lost"].append(replace_id)
	ids.append(String(entry["id"]))
	character[list] = ids
	var with := String(entry.get("pairs_with", ""))
	if not with.is_empty() and traits.has(with):
		_grant(character, traits, with)
	(
		character["journal"]
		. append(
			{
				"act": String(entry.get("hint", "")),
				"became": String(entry.get("name", "")),
				"kind": kind,
				"id": String(entry["id"]),
			}
		)
	)
	character["changes"] = int(character.get("changes", 0)) + 1
	character["pending"] = {}
	return {"ok": true, "cost": entry.get("cost", {}), "with": with}


## Refusing is always allowed. The weight stays, so the offer returns later.
static func refuse(character: Dictionary, entry: Dictionary) -> Dictionary:
	var pending: Dictionary = character.get("pending", {})
	if pending.is_empty():
		return {"ok": false, "line": "There is no open offer."}
	(
		character["journal"]
		. append(
			{
				"act": String(entry.get("hint", "")),
				"became": "PLACEHOLDER: let it pass",
				"kind": "refused",
				"id": String(entry.get("id", "")),
			}
		)
	)
	character["refusals"].append(String(entry.get("id", "")))
	character["pending"] = {}
	return {"ok": true}


## Lets go of a talent, a trait or a mark. The weight that produced it drops by
## 3. This is the only way to lose a mark.
static func release(character: Dictionary, traits: Dictionary, id: String) -> Dictionary:
	if bool(character.get("released", false)):
		return {"ok": false, "line": "One release per chapter."}
	var kind := ""
	for one: String in ["talent", "trait", "mark"]:
		if character[_list_for(one)].has(id):
			kind = one
	if kind.is_empty():
		return {"ok": false, "line": "Only a talent, a trait or a mark can be released."}
	character[_list_for(kind)].erase(id)
	character["lost"].append(id)
	var entry: Dictionary = traits.get(id, {})
	var key := _key_of(entry)
	if not key.is_empty():
		var weights: Dictionary = character.get("weights", {})
		weights[key] = maxi(0, int(weights.get(key, 0)) - RELEASE_WEIGHT)
		character["weights"] = weights
	character["released"] = true
	(
		character["journal"]
		. append(
			{
				"act": "PLACEHOLDER: You let it go.",
				"became": String(entry.get("name", id)),
				"kind": "release",
				"id": id,
			}
		)
	)
	return {"ok": true, "kind": kind}


## The offer a tag earns at its weight: a talent at 10, else a trait at 6.
static func behaviour_offer(
	character: Dictionary, traits: Dictionary, pool: Array, tag: String
) -> Dictionary:
	var now := weight_of(character, tag)
	if now >= TALENT_AT:
		var talent := maybe_offer(character, traits, pool, "behaviour", tag, false, "talent")
		if not talent.is_empty():
			return talent
	if now >= TRAIT_AT:
		return maybe_offer(character, traits, pool, "behaviour", tag, false, "trait")
	return {}


## A costly choice adds 2 points, a free one adds 1.
static func decision_points(costly: bool) -> int:
	return 2 if costly else 1


## One die result on one tag. Two clean successes offer a talent. Two clean
## failures offer a mark, and the mark brings its paired talent.
static func record_die(
	character: Dictionary, traits: Dictionary, pool: Array, tag: String, die: int
) -> Dictionary:
	if tag.is_empty() or (die != 1 and die != 6):
		return {}
	var chance: Dictionary = character.get("chance", {})
	var row: Dictionary = chance.get(tag, {"six": 0, "one": 0})
	if die == 6:
		row["six"] = int(row.get("six", 0)) + 1
	else:
		row["one"] = int(row.get("one", 0)) + 1
	chance[tag] = row
	character["chance"] = chance
	if die == 6 and int(row["six"]) == CHANCE_SIX:
		return maybe_offer(character, traits, pool, "chance", tag, true, "talent", true)
	if die == 1 and int(row["one"]) == CHANCE_ONE:
		return maybe_offer(character, traits, pool, "chance", tag, true, "mark", true)
	return {}


## Conditions the game can read, at the moment a beat resolves.
static func record_conditions(
	character: Dictionary, traits: Dictionary, pool: Array, active: Array
) -> Dictionary:
	var answer := {}
	for condition: String in active:
		add_weight(character, condition, 1)
		if weight_of(character, condition) >= CONDITION_AT:
			var offer := maybe_offer(character, traits, pool, "happenstance", condition)
			if not offer.is_empty():
				answer = offer
	return answer


## A discovery is spent for the party. It grants a characteristic, a bond or a
## ritual, never a stat. `spent` is the party's list of found discoveries.
static func find(
	character: Dictionary,
	traits: Dictionary,
	rituals: Dictionary,
	spent: Array,
	discovery: Dictionary
) -> Dictionary:
	var id := String(discovery.get("id", ""))
	if id.is_empty() or spent.has(id):
		return {}
	var requires := String(discovery.get("requires", ""))
	if not requires.is_empty() and not held(character).has(requires):
		return {}
	var grants := String(discovery.get("grants", ""))
	if grants.is_empty():
		return {}
	if rituals.has(grants):
		spent.append(id)
		var known: Dictionary = character.get("rituals", {})
		known[grants] = int(known.get(grants, 0))
		character["rituals"] = known
		(
			character["journal"]
			. append(
				{
					"act": String(discovery.get("hint", "")),
					"became": String(rituals[grants].get("name", grants)),
					"kind": "ritual",
					"id": grants,
				}
			)
		)
		return {"ok": true, "kind": "ritual", "id": grants}
	if not traits.has(grants):
		return {}
	var kind := String(traits[grants].get("kind", ""))
	var list := _list_for(kind)
	if list.is_empty() or character[list].size() >= int(SLOTS[kind]):
		return {}
	if conflicts(held(character), traits, grants):
		return {}
	spent.append(id)
	character[list].append(grants)
	(
		character["journal"]
		. append(
			{
				"act": String(discovery.get("hint", "")),
				"became": String(traits[grants].get("name", grants)),
				"kind": kind,
				"id": grants,
			}
		)
	)
	return {"ok": true, "kind": kind, "id": grants}


## One use of a known ritual. Three uses give the gift, six add the mark.
static func perform(character: Dictionary, traits: Dictionary, ritual: Dictionary) -> Dictionary:
	var id := String(ritual.get("id", ""))
	var known: Dictionary = character.get("rituals", {})
	if not known.has(id):
		return {"ok": false, "line": "The character does not know that ritual."}
	var uses := int(known[id]) + 1
	known[id] = uses
	character["rituals"] = known
	var answer := {"ok": true, "uses": uses, "gift": "", "mark": ""}
	if uses == int(ritual.get("gift_at", 3)):
		answer["gift"] = _grant(character, traits, String(ritual.get("gift", "")))
	if uses == int(ritual.get("mark_at", 6)):
		answer["mark"] = _grant(character, traits, String(ritual.get("mark", "")))
	return answer


## Adds one entry if its slot has room and nothing conflicts. Returns its id.
static func _grant(character: Dictionary, traits: Dictionary, id: String) -> String:
	if id.is_empty() or not traits.has(id):
		return ""
	var entry: Dictionary = traits[id]
	var kind := String(entry.get("kind", ""))
	var list := _list_for(kind)
	if list.is_empty():
		return ""
	if character[list].has(id) or character.get("lost", []).has(id):
		return ""
	if conflicts(held(character), traits, id):
		return ""
	if character[list].size() >= int(SLOTS[kind]):
		return ""
	character[list].append(id)
	(
		character["journal"]
		. append(
			{
				"act": String(entry.get("hint", "")),
				"became": String(entry.get("name", id)),
				"kind": kind,
				"id": id,
			}
		)
	)
	return id


static func can_pay(party: Dictionary, role_id: String, cost: Dictionary) -> bool:
	var health := int(cost.get("health", 0))
	if health > 0 and int(party.get("health", {}).get(role_id, 0)) <= 0:
		return false
	var item := String(cost.get("item", ""))
	if not item.is_empty() and not party.get("items", []).has(item):
		return false
	return true


static func pay(party: Dictionary, role_id: String, cost: Dictionary) -> void:
	var health := int(cost.get("health", 0))
	if health > 0:
		var table: Dictionary = party.get("health", {})
		table[role_id] = maxi(0, int(table.get(role_id, 0)) - health)
		party["health"] = table
	var item := String(cost.get("item", ""))
	if not item.is_empty() and party.get("items", []).has(item):
		party["items"].erase(item)


static func cost_text(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	if int(cost.get("health", 0)) > 0:
		parts.append(str(int(cost["health"])) + " health")
	var item := String(cost.get("item", ""))
	if not item.is_empty():
		parts.append(item)
	if parts.is_empty():
		return "nothing"
	return ", ".join(parts)


## The journal, in order. The reflection reads this and nothing else.
static func reflection(character: Dictionary) -> Array:
	return character.get("journal", []).duplicate(true)
