extends SceneTree
## Saves the three fight pictures at 1280 by 720 into game/shots/.
##
##   godot --headless --path game --script res://fight/save_shots.gd
##
## The pictures are made by the Image API from the palette, so they need no
## display and no renderer. Each picture is a real real-time fight state made
## by the fight engine:
##   fight-pick.png        start pick of 10, categories and percents
##   fight-reads.png       a mid round, both wind-ups, tells and percents
##   fight-night-rain.png  night, rain, wet road, heavy move mid-recovery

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
		{"name": "fight-pick", "state": _pick_state()},
		{"name": "fight-reads", "state": _reads_state()},
		{"name": "fight-night-rain", "state": _night_rain_state()},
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
	f.auto_npc = false
	return f


func _pick_offers(f, fid: String, stage: String, count: int) -> void:
	var guard := 0
	while guard < 40:
		guard += 1
		var chosen: Array = f.fighters[fid]["chosen"][stage]
		if chosen.size() >= count:
			return
		var picked := false
		for card: Dictionary in f.offers_for(fid, stage):
			if bool(card.get("disabled", false)):
				continue
			if (f.fighters[fid]["chosen"][stage] as Array).has(String(card["id"])):
				continue
			var answer: Dictionary = f.pick_move(fid, String(card["id"]))
			if bool(answer.get("ok", false)):
				picked = true
				break
		if not picked:
			return


func _start_picks(f) -> void:
	_pick_offers(f, "left", "start", 10)
	_pick_offers(f, "right", "start", 10)
	f.advance(4)


func _mid_picks(f) -> void:
	if f.clock < Fight.MID_AT:
		f.advance(Fight.MID_AT - f.clock)
	_pick_offers(f, "left", "middle", 5)
	_pick_offers(f, "right", "middle", 5)


func _chosen_move(f, fid: String, category: String, want_windup: bool) -> String:
	for stage: String in ["start", "middle", "end"]:
		for move_id: Variant in f.fighters[fid]["chosen"][stage]:
			var move: Dictionary = f.build_move(_parts_of(String(move_id)))
			if String(move.get("category", "")) != category:
				continue
			if not want_windup or int(move.get("windup", 0)) >= 5:
				return String(move_id)
	return ""


func _parts_of(move_id: String) -> Dictionary:
	var bits := move_id.split("|")
	if bits.size() < 8:
		return {}
	return {
		"category": bits[0],
		"line": bits[1],
		"angle": bits[2],
		"distance": bits[3],
		"ground": bits[4],
		"when": bits[5],
		"weight": bits[6],
		"link": bits[7],
	}


## The opening: day, car and bench, start pick with two moves already chosen
## so the clock has moved and the offers show categories and percents.
func _pick_state() -> Dictionary:
	var f = _fresh(24)
	_pick_offers(f, "left", "start", 2)
	f.advance(2)
	_pick_offers(f, "left", "start", 4)
	return f.state_for("you")


## The middle: both fighters have their 10 and 5, the clock is in the middle
## stretch, both are in a wind-up with tells showing and percents on screen.
func _reads_state() -> Dictionary:
	var f = _fresh(9)
	_start_picks(f)
	_mid_picks(f)
	while f.distance_int() > 2 and not f.finished:
		f.act("left", "close")
	var left_move := _first_move(f, "left")
	var right_move := _first_move(f, "right")
	if not left_move.is_empty():
		f.begin_move("left", "move:" + left_move)
	f.advance(2)
	if not right_move.is_empty() and not f.finished:
		f.begin_move("right", "move:" + right_move)
	f.advance(1)
	return f.state_for("you")


## Night, rain, wet road: seed 7976. Left starts a powerful attack and the
## picture is taken while the heavy move is in its recovery.
func _night_rain_state() -> Dictionary:
	var f = _fresh(7976)
	_start_picks(f)
	while f.distance_int() > 1 and not f.finished:
		f.act("left", "close")
	var heavy := _chosen_move(f, "left", "powerful", false)
	if heavy.is_empty():
		heavy = _first_move(f, "left")
	if not heavy.is_empty():
		f.begin_move("left", "move:" + heavy)
		var guard := 0
		while not f.finished and guard < 60:
			guard += 1
			if String(f.fighters["left"]["phase"]) == "recovery":
				break
			f.advance(1)
		if not f.finished and String(f.fighters["left"]["phase"]) == "recovery":
			f.advance(1)
	return f.state_for("you")


func _first_move(f, fid: String) -> String:
	for stage: String in ["middle", "start", "end"]:
		var chosen: Array = f.fighters[fid]["chosen"][stage]
		if not chosen.is_empty():
			return String(chosen[0])
	return ""
