extends SceneTree
## Saves the three fight pictures at 1280 by 720 into game/shots/.
##
##   godot --headless --path game --script res://fight/save_shots.gd
##
## The pictures are made by the Image API from the palette, so they need no
## display and no renderer. Each picture is a real fight state made by the
## fight engine: seed 24 at the start, seed 9 in the middle and seed 195 at
## dusk. The seed decides the time of day and the two props.

const Fight := preload("res://fight/fight.gd")
const FightDraw := preload("res://fight/fight_draw.gd")
const Rules := preload("res://rpg/rules.gd")
const Skills := preload("res://rpg/skills.gd")
const OUT := "res://shots"
const W := 1280
const H := 720


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var shots := [
		{"name": "fight-start", "state": _start_state()},
		{"name": "fight-mid", "state": _mid_state()},
		{"name": "fight-dusk", "state": _dusk_state()},
	]
	var ok := true
	var draw := FightDraw.new()
	for shot: Dictionary in shots:
		var image: Image = draw.render(shot["state"])
		if not draw.errors.is_empty():
			printerr("FIGHT SHOTS: " + str(draw.errors))
			ok = false
		if image.get_width() != W or image.get_height() != H:
			printerr("FIGHT SHOTS: bad size for " + String(shot["name"]))
			ok = false
		var path := OUT.path_join(String(shot["name"]) + ".png")
		if image.save_png(path) != OK:
			printerr("FIGHT SHOTS: cannot save " + path)
			ok = false
		else:
			print("FIGHT SHOTS ", path, " ", image.get_size())
	if not ok:
		quit(1)
		return
	print("FIGHT SHOTS SAVED 3")
	quit(0)


func _party() -> Dictionary:
	var roles: Array = Rules.load_roles()
	var party := Rules.new_party(["vanguard"], roles, {})
	Rules.give_item(party, "item-might")
	return party


func _fresh(seed_value: int):
	var f := Fight.new()
	var ok: bool = f.start_npc(
		seed_value, "you", "vanguard", _party(), Rules.load_roles(), Skills.load_skills()
	)
	if not ok:
		printerr("FIGHT SHOTS: the fight did not start: " + str(f.errors))
	return f


## The opening: daylight, seed 24, car and bench, mid band, full health.
func _start_state() -> Dictionary:
	var f = _fresh(24)
	return f.state_for("you")


## The middle: daylight, seed 9, bin and fence, near band, both hurt.
func _mid_state() -> Dictionary:
	var f = _fresh(9)
	var steps := 0
	while not f.finished and steps < 80:
		if f.turn == "left":
			if f.distance > 2:
				f.act("left", "close")
			else:
				f.act("left", "strike")
		else:
			f.run_brain_turns()
		steps += 1
		if f.finished:
			break
		var lh := int(f.fighters["left"]["health"])
		var rh := int(f.fighters["right"]["health"])
		if f.round >= 3 and f.distance <= 2 and lh <= 5 and rh <= 5 and lh >= 2 and rh >= 2:
			break
	return f.state_for("you")


## Dusk: seed 195, lamp post and bench, close, both hurt.
func _dusk_state() -> Dictionary:
	var f = _fresh(195)
	var steps := 0
	while not f.finished and steps < 100:
		if f.turn == "left":
			if f.distance > 1:
				f.act("left", "close")
			elif f.round < 3:
				f.act("left", "close")
			else:
				f.act("left", "strike")
		else:
			f.run_brain_turns()
		steps += 1
		if f.finished:
			break
		var lh := int(f.fighters["left"]["health"])
		var rh := int(f.fighters["right"]["health"])
		if f.round >= 4 and f.distance <= 2 and lh <= 5 and rh <= 5 and lh >= 2 and rh >= 2:
			break
	return f.state_for("you")
