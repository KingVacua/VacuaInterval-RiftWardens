extends Node
# Keep ALL platform-specific calls in this file. Swap the implementation per platform.


func get_user_id() -> String:
	return "local-user"


func get_display_name() -> String:
	return "Warden"


func unlock_achievement(_id: String) -> void:
	pass


func save_data(_key: String, _data: Dictionary) -> void:
	pass


func load_data(_key: String) -> Dictionary:
	return {}
