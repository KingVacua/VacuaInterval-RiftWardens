extends SceneTree
## Headless dump used by tools/make_odds_table.py.
## Prints the full odds table document from game/tables/odds_reader.gd.

const OddsReader := preload("res://tables/odds_reader.gd")


func _initialize() -> void:
	var doc: Dictionary = OddsReader.build_doc()
	print("ODDS_TABLE_BEGIN")
	print(JSON.stringify(doc))
	print("ODDS_TABLE_END")
	quit(0)
