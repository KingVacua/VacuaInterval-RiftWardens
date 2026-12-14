extends PanelContainer
## The reflection at chapter end: the acts that changed you, in order, and what
## they became. It reads the journal and nothing else.

@onready var _text: Label = $Margin/Rows/Text


func show_journal(journal: Array, traits: Dictionary) -> void:
	var lines := PackedStringArray()
	lines.append("WHAT CHANGED YOU")
	if journal.is_empty():
		lines.append("Nothing changed you this chapter.")
	else:
		for i in journal.size():
			var row: Dictionary = journal[i]
			var became := String(row.get("became", ""))
			if became.is_empty():
				became = String(traits.get(String(row.get("id", "")), {}).get("name", ""))
			lines.append(str(i + 1) + ". " + String(row.get("act", "")) + " -> " + became)
	var risen := PackedStringArray()
	for row: Dictionary in journal:
		if String(row.get("kind", "")) == "skill":
			risen.append(String(row.get("became", "")))
	if not risen.is_empty():
		lines.append("")
		lines.append("SKILLS THAT ROSE: " + ", ".join(risen))
	_text.text = "\n".join(lines)
	show()


func text_now() -> String:
	return _text.text
