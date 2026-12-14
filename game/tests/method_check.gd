extends SceneTree
## Headless check of the method: how a character becomes different.
##
##   godot --headless --path game --script res://tests/method_check.gd
##
## One check per line of section 12 of trait-method.md, plus the chapter run.
## Prints "METHOD OK" and exits 0, or lists the failures and exits 1.

const Method := preload("res://rpg/method.gd")
const Loader := preload("res://chapters/chapter_loader.gd")
const RunnerScene := preload("res://chapters/chapter_runner.tscn")
const CHAPTER := "res://chapters/chapter_01.json"

var traits: Dictionary = {}
var rituals: Dictionary = {}
var hints: Dictionary = {}
var failures: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	traits = Method.load_traits()
	rituals = Method.load_rituals()
	hints = Method.load_hints()
	_test_three_acts_show_a_hint()
	_test_six_acts_open_a_trait()
	_test_ten_acts_open_a_talent()
	_test_two_sixes_offer_the_talent()
	_test_two_ones_offer_the_mark_and_its_talent()
	_test_a_condition_offers_once()
	_test_a_costly_decision_adds_two()
	_test_a_refused_offer_returns()
	_test_a_conflict_stops_the_second_trait()
	_test_a_full_slot_forces_a_replace()
	_test_a_second_change_waits_for_the_next_chapter()
	_test_a_taken_trait_leaves_the_party_pool()
	_test_weight_decays_by_one()
	_test_a_full_table_offers_nothing()
	_test_release_drops_the_weight()
	_test_the_reflection_lists_acts_in_order()
	_test_the_chapter_plays_with_every_field()
	if failures.is_empty():
		print("METHOD OK")
		quit(0)
		return
	for failure: String in failures:
		printerr("METHOD FAIL: " + failure)
	quit(1)


func _fail(line: String) -> void:
	failures.append(line)


func _test_three_acts_show_a_hint() -> void:
	var character := Method.new_character()
	Method.add_weight(character, "wait", 1)
	Method.add_weight(character, "wait", 1)
	if not Method.hint(character, hints, "wait").is_empty():
		_fail("two acts showed a hint")
	Method.add_weight(character, "wait", 1)
	var line := Method.hint(character, hints, "wait")
	if line.is_empty() or not line.begins_with("PLACEHOLDER:"):
		_fail("three acts did not show a placeholder hint: " + line)
	if not Method.hint(character, hints, "wait").is_empty():
		_fail("the hint showed twice")


func _test_six_acts_open_a_trait() -> void:
	var character := Method.new_character()
	for i in 5:
		Method.add_weight(character, "wait", 1)
	if not Method.behaviour_offer(character, traits, [], "wait").is_empty():
		_fail("five acts opened an offer")
	Method.add_weight(character, "wait", 1)
	var offer := Method.behaviour_offer(character, traits, [], "wait")
	if String(offer.get("id", "")) != "patient":
		_fail("six acts did not offer the trait: " + str(offer))


func _test_ten_acts_open_a_talent() -> void:
	var character := Method.new_character()
	for i in 9:
		Method.add_weight(character, "strike", 1)
	var at_nine := Method.behaviour_offer(character, traits, [], "strike")
	if String(at_nine.get("kind", "")) == "talent":
		_fail("nine acts offered a talent")
	character["pending"] = {}
	Method.add_weight(character, "strike", 1)
	var at_ten := Method.behaviour_offer(character, traits, [], "strike")
	if String(at_ten.get("kind", "")) != "talent":
		_fail("ten acts did not offer a talent: " + str(at_ten))


func _test_two_sixes_offer_the_talent() -> void:
	var character := Method.new_character()
	if not Method.record_die(character, traits, [], "strike", 6).is_empty():
		_fail("one clean success offered something")
	var offer := Method.record_die(character, traits, [], "strike", 6)
	if String(offer.get("kind", "")) != "talent":
		_fail("two clean successes did not offer a talent: " + str(offer))


func _test_two_ones_offer_the_mark_and_its_talent() -> void:
	var character := Method.new_character()
	if not Method.record_die(character, traits, [], "strike", 1).is_empty():
		_fail("one clean fail offered something")
	var offer := Method.record_die(character, traits, [], "strike", 1)
	if String(offer.get("kind", "")) != "mark":
		_fail("two clean fails did not offer a mark: " + str(offer))
		return
	var answer := Method.accept(character, traits, offer)
	if not bool(answer.get("ok", false)):
		_fail("the mark offer could not be taken: " + str(answer))
		return
	if not character["marks"].has("burned_hand"):
		_fail("the mark is not held")
	var pair := String(offer.get("pairs_with", ""))
	if pair.is_empty() or not Method.held(character).has(pair):
		_fail("the mark did not bring its paired talent")


func _test_a_condition_offers_once() -> void:
	var character := Method.new_character()
	if not Method.record_conditions(character, traits, [], ["low_health"]).is_empty():
		_fail("one point of a condition offered a trait")
	var offer := Method.record_conditions(character, traits, [], ["low_health"])
	if String(offer.get("id", "")) != "steady_under_fire":
		_fail("two points of a condition did not offer its trait: " + str(offer))
		return
	Method.refuse(character, offer)
	if not Method.record_conditions(character, traits, [], ["low_health"]).is_empty():
		_fail("a condition offered twice in one chapter")


func _test_a_costly_decision_adds_two() -> void:
	if Method.decision_points(true) != 2:
		_fail("a costly decision is not 2 points")
	if Method.decision_points(false) != 1:
		_fail("a free decision is not 1 point")
	var character := Method.new_character()
	Method.add_weight(character, "talk", Method.decision_points(true))
	if Method.weight_of(character, "talk") != 2:
		_fail("the costly decision did not add 2")
	Method.add_weight(character, "talk", Method.decision_points(false))
	if Method.weight_of(character, "talk") != 3:
		_fail("the free decision did not add 1")


func _test_a_refused_offer_returns() -> void:
	var character := Method.new_character()
	for i in 6:
		Method.add_weight(character, "wait", 1)
	var offer := Method.behaviour_offer(character, traits, [], "wait")
	if offer.is_empty():
		_fail("six acts did not open the offer")
		return
	Method.refuse(character, offer)
	if character["journal"].is_empty():
		_fail("a refusal is not in the journal")
	Method.add_weight(character, "wait", 1)
	var again := Method.behaviour_offer(character, traits, [], "wait")
	if String(again.get("id", "")) != "patient":
		_fail("the refused offer did not return: " + str(again))


func _test_a_conflict_stops_the_second_trait() -> void:
	var character := Method.new_character()
	character["traits"].append("patient")
	Method.add_weight(character, "strike", 6)
	if not Method.behaviour_offer(character, traits, [], "strike").is_empty():
		_fail("a trait that conflicts with a held trait was offered")


func _test_a_full_slot_forces_a_replace() -> void:
	var fake := {}
	for i in 5:
		var id := "t" + str(i)
		fake[id] = {
			"id": id,
			"kind": "trait",
			"name": "PLACEHOLDER: trait " + str(i),
			"hint": "PLACEHOLDER: hint " + str(i),
			"source": "behaviour",
			"tag": "wait",
			"weight": 6,
			"cost": {},
			"conflicts": [],
		}
	var character := Method.new_character()
	character["traits"] = ["t0", "t1", "t2", "t3"]
	var entry: Dictionary = fake["t4"]
	Method.open_offer(character, entry)
	var answer := Method.accept(character, fake, entry)
	if bool(answer.get("ok", false)):
		_fail("a full slot accepted without a replace")
	var replaced := Method.accept(character, fake, entry, "t0")
	if not bool(replaced.get("ok", false)):
		_fail("a full slot did not accept a replace: " + str(replaced))
	if character["traits"].has("t0"):
		_fail("the replaced trait is still held")
	if not character["lost"].has("t0"):
		_fail("the replaced trait is not gone for good")


func _test_a_second_change_waits_for_the_next_chapter() -> void:
	var character := Method.new_character()
	Method.add_weight(character, "wait", 6)
	character["changes"] = 1
	if not Method.behaviour_offer(character, traits, [], "wait").is_empty():
		_fail("a second change was offered in the same chapter")
	var entry: Dictionary = traits["patient"]
	Method.open_offer(character, entry)
	if bool(Method.accept(character, traits, entry).get("ok", false)):
		_fail("a second change was accepted in the same chapter")
	Method.decay(character)
	character["pending"] = {}
	Method.add_weight(character, "wait", 1)
	if Method.behaviour_offer(character, traits, [], "wait").is_empty():
		_fail("the next chapter did not offer again")


func _test_a_taken_trait_leaves_the_party_pool() -> void:
	var one := Method.new_character()
	var other := Method.new_character()
	for i in 6:
		Method.add_weight(one, "wait", 1)
		Method.add_weight(other, "wait", 1)
	var offer := Method.behaviour_offer(one, traits, [], "wait")
	if offer.is_empty():
		_fail("the first player got no offer")
		return
	Method.accept(one, traits, offer)
	var pool: Array = ["patient"]
	if not Method.behaviour_offer(other, traits, pool, "wait").is_empty():
		_fail("a trait taken by one player was offered to the other")


func _test_weight_decays_by_one() -> void:
	var character := Method.new_character()
	character["weights"] = {"wait": 3, "strike": 1, "talk": 0}
	Method.decay(character)
	if Method.weight_of(character, "wait") != 2:
		_fail("decay did not take one from wait")
	if Method.weight_of(character, "strike") != 0:
		_fail("decay did not stop at 0")
	if Method.weight_of(character, "talk") != 0:
		_fail("decay went below 0")
	Method.decay(character)
	if Method.weight_of(character, "wait") != 1:
		_fail("the second decay did not take one more")


func _test_a_full_table_offers_nothing() -> void:
	var character := Method.new_character()
	character["weights"] = {"wait": 30}
	if not Method.behaviour_offer(character, traits, [], "wait").is_empty():
		_fail("a table at 30 offered something new")
	Method.add_weight(character, "wait", 5)
	if Method.total_weight(character) != 30:
		_fail("the total weight passed 30")
	Method.decay(character)
	if Method.total_weight(character) != 29:
		_fail("the decay did not free a point")
	if Method.behaviour_offer(character, traits, [], "wait").is_empty():
		_fail("a decayed table still offered nothing")


func _test_release_drops_the_weight() -> void:
	var character := Method.new_character()
	character["traits"] = ["patient"]
	character["weights"] = {"wait": 6}
	var answer := Method.release(character, traits, "patient")
	if not bool(answer.get("ok", false)):
		_fail("the release was refused: " + str(answer))
	if Method.weight_of(character, "wait") != 3:
		_fail("the release did not drop the weight by 3")
	if character["traits"].has("patient"):
		_fail("the released trait is still held")
	if not character["lost"].has("patient"):
		_fail("the released trait is not gone for good")
	if bool(Method.release(character, traits, "patient").get("ok", false)):
		_fail("the character released twice in one chapter")


func _test_the_reflection_lists_acts_in_order() -> void:
	var character := Method.new_character()
	Method.add_weight(character, "wait", 6)
	var offer := Method.behaviour_offer(character, traits, [], "wait")
	Method.accept(character, traits, offer)
	Method.find(character, traits, rituals, [], {"id": "d1", "grants": "wary"})
	var journal: Array = character["journal"]
	var reflection := Method.reflection(character)
	if reflection.size() != journal.size():
		_fail("the reflection does not match the journal")
		return
	for i in journal.size():
		if String(reflection[i].get("id", "")) != String(journal[i].get("id", "")):
			_fail("the reflection is out of order at " + str(i))
	if String(reflection[0].get("id", "")) != "patient":
		_fail("the reflection does not start with the first act")


## The chapter still plays start to end with every new field set, and the
## loader still reports an unknown tag, trait id, condition and beat.
func _test_the_chapter_plays_with_every_field() -> void:
	var first := _play(0, "user://method_check_a.json")
	if first.is_empty():
		return
	var one: Dictionary = first.get("characters", {}).get("vanguard", {})
	if one.get("traits", []).is_empty():
		_fail("the first path gave no trait")
	if not one.get("rituals", {}).has("count_the_stones"):
		_fail("the first path gave no ritual from its discovery")
	if one.get("journal", []).is_empty():
		_fail("the first path wrote no journal")
	var second := _play(1, "user://method_check_b.json")
	if second.is_empty():
		return
	var other: Dictionary = second.get("characters", {}).get("vanguard", {})
	if not other.get("characteristics", []).has("kind"):
		_fail("the second path gave no characteristic from its discovery")
	if not other.get("rituals", {}).has("count_the_stones"):
		_fail("the second path gave no ritual from its discovery")
	_check_loader_error({"tags": ["nope"]}, "nope")
	_check_loader_error({"discovery": {"id": "d", "grants": "nope"}}, "nope")
	_check_loader_error({"condition_offer": "nope"}, "nope")
	_check_loader_error({"next": "beat-99"}, "beat-99")


func _play(choice: int, save: String) -> Dictionary:
	if FileAccess.file_exists(save):
		DirAccess.remove_absolute(save)
	var runner: Control = RunnerScene.instantiate()
	runner.chapter_path = ""
	runner.save_path = save
	root.add_child(runner)
	if not runner.start(CHAPTER):
		_fail("the chapter cannot start: " + runner.error_text())
		return {}
	runner.fixed_die = 6
	var steps := 0
	while not runner.is_finished() and steps < 50:
		steps += 1
		var beat: Dictionary = runner.current_beat()
		if beat.is_empty():
			_fail("the runner lost the beat at step " + str(steps))
			return {}
		if String(beat["kind"]) == "choice":
			runner.choose(choice)
		else:
			runner.advance()
		if not runner.pending_offer().is_empty():
			runner.take_offer("")
	if not runner.is_finished():
		_fail("the chapter did not end on choice " + str(choice))
		return {}
	var party: Dictionary = runner.party_state()
	runner.queue_free()
	return party


func _check_loader_error(fields: Dictionary, needle: String) -> void:
	var beat := {"id": "beat-01", "kind": "text", "text": "PLACEHOLDER: one", "next": ""}
	for key: String in fields:
		beat[key] = fields[key]
	var data := {
		"id": "sample",
		"title": "PLACEHOLDER: sample",
		"issue": 1,
		"text_status": "placeholder",
		"start": "beat-01",
		"beats": [beat],
	}
	var loader := Loader.new()
	loader.check(data, "sample")
	for line: String in loader.errors:
		if line.contains(needle):
			return
	_fail('the loader did not report "' + needle + '": ' + str(loader.errors))
