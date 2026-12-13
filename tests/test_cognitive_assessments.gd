extends SceneTree
## The cognitive assessments (C1-C3): fixed layouts, the touch rules, a full run of each with
## simulated touches, "not yet", and the saved files.
## Run:  godot --headless --path . --script tests/test_cognitive_assessments.gd
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")
const CL = preload("res://assessments/scripts/cognitive_logic.gd")

var session: Node
var next_index := 100
var passed := 0
const SECTIONS := 6


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	Store.root = "user://test_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	session = root.get_node("Session")
	load("res://assessments/scripts/cognitive_task.gd").go_fullscreen = false
	Patients.create_patient("P004", {"affected_arm": "left", "seat_distance_cm": 15, "consent": "yes"})
	session.start("P004")
	test_logic()
	await test_visual_search()
	await test_touch_rules()
	await test_selective_attention()
	await test_spatial_sequence()
	await test_not_yet()
	Store.wipe()
	if passed == SECTIONS: print("PASS: all cognitive assessment tests")
	else: print("FAIL: only %d of %d sections finished" % [passed, SECTIONS])
	quit(0 if passed == SECTIONS else 1)


func test_logic() -> void:
	var screen := Table.to_mm(Vector2(1920, 1080))
	var f := CL.field(screen)
	var a := CL.search_items(screen)
	assert(a.size() == 24 and CL.search_items(screen) == a, "24 circles, the same every time")
	for z in CL.ZONES:
		assert(a.filter(func(it): return it.zone == z).size() == 4, "4 circles in zone " + z)
	for it in a: assert(f.has_point(it.mm), "inside the field")
	for i in a.size():
		for j in range(i + 1, a.size()):
			assert(a[i].mm.distance_to(a[j].mm) >= CL.ITEM_MM + 4.0, "circles never overlap")
	var b := CL.attention_items(screen)
	for z in CL.ZONES:
		var mine := b.filter(func(it): return it.zone == z)
		assert(mine.filter(func(it): return it.shape == "circle").size() == 2 and mine.size() == 4, "2 circles + 2 squares in " + z)
	var seqs := CL.sequences()
	assert(seqs.keys().size() == 8 and seqs[2].size() == 2 and seqs[9][0].size() == 9 and CL.sequences() == seqs)
	for n in seqs:
		for s in seqs[n]:
			var seen := {}
			for x in s: seen[x] = true
			assert(seen.size() == n, "no stone twice in a sequence")
	assert(CL.order_errors([1, 2, 3], [1, 3, 2]) == 2 and CL.order_errors([1, 2, 3], [1]) == 2 and CL.order_errors([1, 2], [1, 2]) == 0)
	var tries := [{"length": 2, "correct": true}, {"length": 2, "correct": true}, {"length": 3, "correct": false}, {"length": 3, "correct": true},
		{"length": 4, "correct": false}]
	assert(CL.span_scores(tries) == {"span": 3, "correct_tries": 3, "total_score": 9})
	assert(not CL.span_over(tries) and CL.span_over(tries + [{"length": 4, "correct": false}]), "two misses at one length")
	# Only the left side missed: positive centre of cancellation, right minus left > 0.
	var found := {}
	for it in a:
		if not it.zone.begins_with("left"): found[it.id] = 1.0
	var s := CL.cancel_scores(a, found, f)
	assert(s.found_left == 0 and s.found_right == 8 and s.left_right_diff == 8 and s.centre_of_cancellation > 0.2)
	var all := {}
	for it in a: all[it.id] = 1.0
	assert(absf(CL.cancel_scores(a, all, f).centre_of_cancellation) < 0.001, "all found: no bias")
	print("PASS: cognitive logic (fixed layouts, zones, sequences, order errors, span, centre of cancellation)")
	passed += 1


func open(path: String) -> Node:
	change_scene_to_file(path)
	for i in 3: await process_frame
	var scene = current_scene
	scene.set_process(false)
	return scene


func touch(scene: Node, index: int, mm: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = Table.to_px(mm)
	e.pressed = down
	scene._input(e)


## A finger tap at `mm`: down, 80 ms, up, then the touch is resolved.
func tap(scene: Node, mm: Vector2) -> void:
	next_index += 1
	touch(scene, next_index, mm, true)
	scene._process(0.08)
	touch(scene, next_index, mm, false)
	scene._process(0.05)
	scene._process(0.2)


func to_test(scene: Node) -> void:
	scene._build_check_in()
	assert(scene.phase == "check_in" and scene.arm == "right", "the better hand by default (affected: left)")
	scene.save_check_in()
	assert(scene.phase == "practice")


func test_visual_search() -> void:
	var scene = await open("res://assessments/scenes/visual_search.tscn")
	to_test(scene)
	tap(scene, scene.field().get_center() + Vector2(150, 0))
	assert(scene.phase == "practice", "a touch beside the practice circle does nothing")
	tap(scene, scene.field().get_center())
	scene._process(1.0)
	assert(scene.phase == "test" and scene.items.size() == 24)
	# Everything but the left side, one circle twice, and one touch on nothing.
	var right: Array = scene.items.filter(func(it): return not it.zone.begins_with("left"))
	for it in right: tap(scene, it.mm + Vector2(5, 3))
	tap(scene, right[0].mm)
	tap(scene, scene.field().position + Vector2(2, 2))
	assert(scene.found.size() == 16 and scene.phase == "test")
	scene._process(121.0)
	assert(scene.phase == "results" and scene.record.end_reason == "time", "the time limit ends it")
	var r: Dictionary = scene.record
	assert(r.found == 16 and r.missed == 8 and r.found_left == 0 and r.found_right == 8 and r.repeats == 1 and r.strays == 1)
	assert(r.centre_of_cancellation > 0.2 and r.status == "done" and r.time_ms != null)
	scene.save_results()
	var rows := Patients.assessments("P004").filter(func(x): return x.kind == "visual_search")
	assert(rows.size() == 1 and str(rows[0].found) == "16" and str(rows[0].found_left_far) == "0"
		and str(rows[0].arm) == "right" and str(rows[0].status) == "done")
	var tries := Store.read_csv(Patients.folder("P004").path_join("assessment/tries/" + str(rows[0].file)))
	assert(tries.size() == 2 + 16 + 2, "the practice touches and every scored touch")
	print("PASS: visual search run (practice, found per zone, repeat, stray, time limit, files)")
	passed += 1


func test_touch_rules() -> void:
	var scene = await open("res://assessments/scenes/visual_search.tscn")
	to_test(scene)
	tap(scene, scene.field().get_center())
	scene._process(1.0)
	var it: Dictionary = scene.items[0]
	# Single finger: three contacts together are a resting hand, not a touch.
	for k in 3: touch(scene, 500 + k, it.mm + Vector2(k * 20, 0), true)
	scene._process(0.15)
	assert(scene.found.is_empty() and scene.resting_hand == 1)
	for k in 3: touch(scene, 500 + k, it.mm, false)
	scene._process(0.1)
	# A ghost double beside a real touch: one touch.
	touch(scene, 600, it.mm, true)
	scene._process(0.016)
	touch(scene, 601, it.mm + Vector2(30, 0), true)
	scene._process(0.03)
	touch(scene, 601, it.mm + Vector2(30, 0), false)
	scene._process(0.1)
	assert(scene.found.size() == 1 and scene.tries.filter(func(t): return not t.practice).size() == 1)
	# Another contact beside the finger still held down: part of the same touch.
	touch(scene, 602, it.mm + Vector2(10, 5), true)
	scene._process(0.2)
	assert(scene.tries.filter(func(t): return not t.practice).size() == 1, "a settling contact never counts twice")
	touch(scene, 600, it.mm, false)
	touch(scene, 602, it.mm, false)
	# Whole hand: the centre of the contacts.
	scene.touch_mode = "whole hand"
	var b: Dictionary = scene.items[5]
	touch(scene, 700, b.mm + Vector2(-30, 0), true)
	touch(scene, 701, b.mm + Vector2(30, 0), true)
	touch(scene, 702, b.mm + Vector2(0, 20), true)
	scene._process(0.15)
	assert(scene.found.has(b.id), "the hand's centre is on the circle")
	for k in 3: touch(scene, 700 + k, b.mm, false)
	# A busy table: nothing counts.
	for k in 8: touch(scene, 800 + k, scene.items[10].mm + Vector2(k * 8, 0), true)
	scene._process(0.15)
	assert(not scene.found.has(scene.items[10].id) and scene.busy_count == 1)
	print("PASS: touch rules (resting hand, ghost double, settling contact, whole hand centre, busy table)")
	passed += 1


func test_selective_attention() -> void:
	var scene = await open("res://assessments/scenes/selective_attention.tscn")
	to_test(scene)
	var sq: Dictionary = scene.practice_items[1]
	assert(sq.shape == "square")
	tap(scene, sq.mm)
	assert(scene.phase == "practice" and scene.practice_errors == 1, "the square in practice: tried again")
	scene._update_status()
	scene.add_prompt()
	tap(scene, scene.practice_items[0].mm)
	scene._process(1.0)
	assert(scene.phase == "test" and scene.items.size() == 24 and scene.targets().size() == 12)
	var squares: Array = scene.items.filter(func(it): return it.shape == "square")
	tap(scene, squares[0].mm)
	tap(scene, squares[0].mm)
	tap(scene, squares[3].mm)
	for it in scene.targets(): tap(scene, it.mm)
	scene._process(1.0)
	assert(scene.phase == "results" and scene.record.end_reason == "all found", "every circle found: it ends")
	var r: Dictionary = scene.record
	assert(r.found == 12 and r.missed == 0 and r.distractors == 2 and r.distractor_repeats == 1 and r.prompts == 1 and r.practice_errors == 1)
	scene.save_results()
	var row: Dictionary = Patients.last_assessment("P004", "selective_attention")
	assert(str(row.distractors) == "2" and str(row.prompts) == "1" and str(row.found) == "12")
	print("PASS: selective attention run (rule practice, circles, squares touched and repeated, prompts, files)")
	passed += 1


## Plays the current try: waits for the lights, touches `stones` (indexes).
func answer(scene: Node, stones: Array) -> void:
	var guard := 0
	while scene.step != "respond" and guard < 200:
		scene._process(0.1)
		guard += 1
	for s in stones: tap(scene, scene.stones[s])
	scene._process(0.5)
	scene._process(1.0)


func test_spatial_sequence() -> void:
	var scene = await open("res://assessments/scenes/spatial_sequence.tscn")
	to_test(scene)
	assert(scene.step == "ready" and scene.current.practice and scene.sequence == CL.practice_sequence())
	scene._process(1.05)
	assert(scene.lit_stone() == CL.practice_sequence()[0], "the first stone lights up")
	tap(scene, scene.stones[0])
	assert(scene.response.is_empty() and scene._early == 1, "a touch while watching does not count")
	# Practice wrong once, then right.
	answer(scene, [2, 4])
	assert(scene.phase == "practice" and scene.current.practice)
	answer(scene, CL.practice_sequence())
	assert(scene.phase == "test" and scene.current.length == 2 and not scene.current.practice)
	# Right at 2 and 3 (one of two at 3), then both wrong at 4: span 3.
	var seqs := CL.sequences()
	answer(scene, seqs[2][0])
	answer(scene, seqs[2][1])
	answer(scene, seqs[3][0])
	var wrong: Array = seqs[3][1].duplicate()
	wrong.reverse()
	answer(scene, wrong)
	assert(scene.current.length == 4, "one right of two: one more stone")
	answer(scene, seqs[4][0].slice(0, 2))       # incomplete: waits, then ends
	var guard := 0
	while scene.step != "after" and guard < 200:
		scene._process(0.1)
		guard += 1
	scene._process(1.0)
	answer(scene, [seqs[4][1][1], seqs[4][1][0], seqs[4][1][2], seqs[4][1][3]])
	assert(scene.phase == "results" and scene.record.end_reason == "stopped")
	var r: Dictionary = scene.record
	assert(r.span == 3 and r.correct_tries == 3 and r.total_score == 9 and r.tries_scored == 6 and r.incomplete == 1 and r.longest_tried == 4)
	assert(r.practice_tries == 2 and r.early_touches == 1)
	scene.save_results()
	var row: Dictionary = Patients.last_assessment("P004", "spatial_sequence")
	assert(str(row.span) == "3" and str(row.total_score) == "9")
	var tries := Store.read_csv(Patients.folder("P004").path_join("assessment/tries/" + str(row.file)))
	assert(tries.size() == 8 and str(tries[2].sequence) == " ".join(seqs[2][0].map(func(s): return str(s + 1))))
	print("PASS: spatial sequence run (watch, early touch, practice again, two per length, incomplete, span, files)")
	passed += 1


func test_not_yet() -> void:
	var scene = await open("res://assessments/scenes/visual_search.tscn")
	to_test(scene)
	scene.not_yet()
	assert(scene.phase == "results" and scene.record.status == "not yet")
	scene.save_results()
	var row: Dictionary = Patients.last_assessment("P004", "visual_search")
	assert(str(row.status) == "not yet" and str(row.found) == "0")
	# Previous shows on the next run.
	scene = await open("res://assessments/scenes/visual_search.tscn")
	to_test(scene)
	scene.end_now()
	assert(not scene.record.previous.is_empty())
	print("PASS: not yet (saved as not yet, not 0), last time shown")
	passed += 1
