extends PanelContainer
## A small plain panel: role, stats, health, items, experience and the run log.
##
## The runner sends it the party after every change, so both players read the
## same numbers as the host.

const Rules := preload("res://rpg/rules.gd")
const Method := preload("res://rpg/method.gd")
const Skills := preload("res://rpg/skills.gd")

@onready var _text: Label = $Margin/Rows/Scroll/Text


func show_party(
	party: Dictionary,
	roles: Array,
	items: Dictionary,
	traits := {},
	mine_role := "",
	skills := {},
	growth := {}
) -> void:
	if party.is_empty():
		_text.text = "No party yet."
		return
	var table: Dictionary = traits if not traits.is_empty() else Method.load_traits()
	var lines := PackedStringArray()
	lines.append("CHARACTER SHEET")
	for role_id: String in party.get("roles", []):
		var role := Rules.role_by_id(roles, role_id)
		lines.append("")
		lines.append(role_id)
		lines.append(_short(String(role.get("name", ""))))
		(
			lines
			. append(
				(
					"might %d   wits %d   nerve %d"
					% [
						Rules.stat_of(party, role_id, "might"),
						Rules.stat_of(party, role_id, "wits"),
						Rules.stat_of(party, role_id, "nerve"),
					]
				)
			)
		)
		lines.append("health %d / %d" % [Rules.health_of(party, role_id), Rules.HEALTH_MAX])
	var turn := Rules.current_role(party)
	if not turn.is_empty():
		lines.append("")
		lines.append("Turn: " + turn)
	var mine := mine_role if not mine_role.is_empty() else turn
	var character: Dictionary = party.get("characters", {}).get(mine, {})
	if not character.is_empty():
		lines.append("")
		lines.append("YOUR CHANGES")
		for kind: String in ["talent", "trait", "characteristic", "mark", "bond"]:
			var names := PackedStringArray()
			for id: String in character.get(kind + "s", []):
				names.append(_short(String(table.get(id, {}).get("name", id)), 40))
			lines.append(
				kind.to_upper() + "S: " + ("none" if names.is_empty() else ", ".join(names))
			)
		lines.append("")
		lines.append("SKILLS")
		var growth_lines: Array = growth.get("lines", []) if typeof(growth) == TYPE_DICTIONARY else []
		if not growth_lines.is_empty():
			for growth_line: Variant in growth_lines:
				lines.append(String(growth_line))
		else:
			var skill_table: Dictionary = skills if not skills.is_empty() else Skills.load_skills()
			for id: String in skill_table:
				lines.append(Skills.line(character, skill_table, id))
	lines.append("")
	lines.append("ITEMS")
	var held: Array = party.get("items", [])
	if held.is_empty():
		lines.append("none")
	for item_id: String in held:
		lines.append(item_id + _item_text(items.get(item_id, {})))
	lines.append("")
	lines.append("EXPERIENCE")
	var growth_present := (
		typeof(growth) == TYPE_DICTIONARY
		and typeof(growth.get("lines", null)) == TYPE_ARRAY
		and not (growth.get("lines", []) as Array).is_empty()
	)
	if not growth_present:
		lines.append(
			(
				"%d to spend, %d in total"
				% [int(party.get("experience", 0)), int(party.get("total_experience", 0))]
			)
		)
	var used: Array = party.get("used_items", [])
	if not used.is_empty():
		lines.append("item used this chapter: " + String(used[0]))
	if bool(party.get("rested", false)):
		lines.append("rest used this chapter")
	lines.append("")
	lines.append("LOG")
	var log: Array = party.get("log", [])
	if log.is_empty():
		lines.append("nothing yet")
	for line: String in log:
		lines.append(line)
	_text.text = "\n".join(lines)


func text_now() -> String:
	return _text.text


## A long placeholder name is cut, so the panel stays readable at 1280x720.
func _short(text: String, limit := 40) -> String:
	if text.length() <= limit:
		return text
	return text.substr(0, limit - 3) + "..."


func _item_text(item: Dictionary) -> String:
	var bonus: Dictionary = item.get("bonus", {})
	if not String(bonus.get("stat", "")).is_empty():
		return " (" + String(bonus["stat"]) + " +" + str(int(bonus.get("amount", 0))) + ")"
	var health := int(item.get("health", 0))
	if health > 0:
		return " (health +" + str(health) + ")"
	return ""
