extends RefCounted
## The player's own plain growth view and the `skills` command text.
##
## Everything here is built from the existing skill-use, progress and cap
## helpers: rpg/skills.gd for chapter skills, progress/skills.gd for fight
## skills and server/skill_caps.gd for the shared hourly and daily caps. No
## level, experience or cap math is copied. The caller passes only the
## player's own character, so another player's skills can never appear.

const RpgSkills := preload("res://rpg/skills.gd")
const Progress := preload("res://progress/skills.gd")
const Caps := preload("res://server/skill_caps.gd")

const NOTHING_RISEN_LINE := "Nothing has risen yet."
const EXPERIENCE_NAME := "Experience"
const FIGHT_PICK_LINE := "pick your moves first"


static func experience_line(party: Dictionary) -> String:
	return (
		"%s: %d to spend, %d in total."
		% [
			EXPERIENCE_NAME,
			int(party.get("experience", 0)),
			int(party.get("total_experience", 0)),
		]
	)


## Builds the plain facts for one character only. Every row carries the word
## the player sees, the current level, the plain number to the next level and
## the exact line for the command. Fight skill rows also carry the saved
## experience and the experience needed for the current level.
static func build(
	party: Dictionary,
	character: Dictionary,
	rpg_skills: Dictionary,
	progress_config: Dictionary,
	now: float
) -> Dictionary:
	var rows: Array = []
	var nothing_risen := true
	for id: String in rpg_skills:
		var entry: Dictionary = rpg_skills[id]
		var name := String(entry.get("name", id))
		var level: int = RpgSkills.level_of(character, id, rpg_skills)
		var left: int = RpgSkills.to_next(character, id, rpg_skills)
		var uses: int = RpgSkills.uses_of(character, id)
		if uses > 0 or level > 1:
			nothing_risen = false
		var progress_text := "top" if left <= 0 else str(left) + " to go"
		rows.append(
			{
				"name": name,
				"kind": "skill",
				"level": level,
				"to_next": left,
				"progress_text": progress_text,
				"line": RpgSkills.line(character, rpg_skills, id),
			}
		)
	var state: Dictionary = Progress.skills_of(character, progress_config)
	var low: int = Progress.min_level(progress_config)
	for entry: Dictionary in Progress.entries(progress_config):
		var id := String(entry.get("id", ""))
		var name := String(entry.get("name", id))
		var level: int = Progress.level_in(state, id, progress_config)
		var experience: int = Progress.experience_in(state, id, progress_config)
		var need: int = Progress.need_for(level, progress_config)
		var left: int = Progress.to_next_in(state, id, progress_config)
		if level > low or experience > 0:
			nothing_risen = false
		var progress_text := "top" if left <= 0 else str(left) + " to go"
		var line := "%s: level %d, top" % [name, level]
		if left > 0:
			line = (
				"%s: level %d, %d of %d experience, %s"
				% [name, level, experience, need, progress_text]
			)
		rows.append(
			{
				"name": name,
				"kind": "fight skill",
				"level": level,
				"experience": experience,
				"experience_needed": need,
				"to_next": left,
				"progress_text": progress_text,
				"line": line,
			}
		)
	var cap_state: Dictionary = Caps.state_of(character)
	var cap_reached: bool = Caps.at_cap(cap_state, now)
	var cap_line := Caps.CAP_LINE if cap_reached else ""
	var experience_text := experience_line(party)
	var lines: Array = []
	if nothing_risen:
		lines.append(NOTHING_RISEN_LINE)
	for row: Dictionary in rows:
		lines.append(String(row.get("line", "")))
	lines.append(experience_text)
	if not cap_line.is_empty():
		lines.append(cap_line)
	return {
		"nothing_risen": nothing_risen,
		"cap_reached": cap_reached,
		"cap_line": cap_line,
		"experience":
		{
			"name": EXPERIENCE_NAME,
			"to_spend": int(party.get("experience", 0)),
			"total": int(party.get("total_experience", 0)),
			"line": experience_text,
		},
		"rows": rows,
		"lines": lines,
		"text": "\n".join(PackedStringArray(lines)),
	}
