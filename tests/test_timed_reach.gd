extends SceneTree
## Timed reach (M2): target plan, fixed order, timing, false starts, misses, results and files.
## Uses its own data folder (user://test_sitar_data), wiped before and after.
## Run:  godot --headless --path . --script tests/test_timed_reach.gd
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")
const Logic = preload("res://assessments/scripts/reach_logic.gd")
const TR = preload("res://assessments/scripts/timed_reach_logic.gd")
const SCENE := "res://assessments/scenes/timed_reach.tscn"

var session: Node
var next_index := 100
var passed := 0
const SECTIONS := 4


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	Store.root = "user://test_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	session = root.get_node("Session")
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	Patients.create_patient("P002", {"affected_arm": "right", "seat_distance_cm": 15, "consent": "yes"})
	test_logic()
	await test_needs_reach_map()
	await test_run()
	await test_same_targets_next_time()
	Store.wipe()
	if passed == SECTIONS: print("PASS: all timed reach tests")
	else: print("FAIL: only %d of %d sections finished" % [passed, SECTIONS])
	quit(0 if passed == SECTIONS else 1)


func test_logic() -> void:
	var d := TR.from_reach({0.0: 300.0, 30.0: 100.0, 90.0: 400.0})
	assert(d["90_near"] == 160.0 and d["90_far"] == 320.0, "near 40%, far 80%")
	assert(d["30_near"] == null and d["30_far"] == 80.0, "too close to home: not yet")
	assert(d["180_far"] == null, "no reach in that direction: not yet")
	assert(TR.fit(400.0, 300.0, 25.0) == 275.0 and TR.fit(null, 300.0, 25.0) == null, "kept on screen")
	var keys := TR.keys()
	assert(keys.size() == 14)
	var a := TR.order(keys)
	assert(a == TR.order(keys) and a != keys and a.size() == 14, "a fixed shuffle")
	for k in keys: assert(k in a)
	var TRS = load("res://assessments/scripts/timed_reach.gd")
	assert(TRS.finger_r_from(13.0) == 15.0 and TRS.finger_r_from(40.0) == 20.0 and TRS.finger_r_from(70.0) == 25.0,
		"finger size from accuracy, kept within 30-50 mm")
	assert(TRS.change_of(700.0, 800.0) == "faster" and TRS.change_of(780.0, 800.0) == "same" and TRS.change_of(900.0, 800.0) == "slower")
	assert(TRS.change_of(500.0, 530.0) == "same" and TRS.change_of(null, 800.0) == "" and TRS.change_of(700.0, null) == "", "within 50 ms: the same")
	assert(TRS.side_of(30.0, "right") == "side" and TRS.side_of(150.0, "right") == "across" and TRS.side_of(90.0, "left") == "ahead")
	assert(TRS.side_of(0.0, "left") == "across" and TRS.side_of(180.0, "left") == "side")
	assert(TRS.fingertip([Vector2(0, -80), Vector2(5, -120), Vector2(-20, -100)], Vector2.ZERO, Vector2(0, -200)) == Vector2(5, -120),
		"the fingertip: farthest forward towards the target")
	assert(TRS.fingertip([Vector2(150, 0), Vector2(120, 30)], Vector2.ZERO, Vector2(300, 0)) == Vector2(150, 0))
	for n in 20:
		var f := TR.foreperiod(n)
		assert(f >= TR.FORE_MIN_MS and f <= TR.FORE_MAX_MS and f == TR.foreperiod(n))
	assert(TR.foreperiod(0) != TR.foreperiod(1) or TR.foreperiod(1) != TR.foreperiod(2), "waits vary")
	assert(TR.median([300, null, 100, 200]) == 200.0 and TR.median([1, 2]) == 1.5 and TR.median([]) == null)
	print("PASS: timed reach logic (distances, fixed order, waits, medians)")
	passed += 1


func open() -> Node:
	change_scene_to_file(SCENE)
	for i in 3: await process_frame
	var scene = current_scene
	scene.set_process(false)
	return scene


## A recorded patient without a reach map cannot start: the targets come from it.
func test_needs_reach_map() -> void:
	session.start("P002")
	var scene = await open()
	assert(scene.plan.has("blocked"), "no reach map: asked to do it first")
	session.end()
	# Then a reach map is saved (as the reach check does).
	session.start("P002")
	session.check_in = {"arm": "right", "touch_mode": "finger"}
	var row := {"home_x_mm": 460.0, "home_y_mm": 430.0}
	for deg in Logic.DIRECTIONS:
		row["reach_%d" % int(deg)] = 320.0
		row["arm_only_%d" % int(deg)] = 300.0 if deg != 180.0 else ""
	var fields := ["home_x_mm", "home_y_mm"]
	for deg in Logic.DIRECTIONS: fields.append_array(["reach_%d" % int(deg), "arm_only_%d" % int(deg)])
	session.save_assessment("reach_map", row, fields, [], ["n"])
	session.end()
	print("PASS: timed reach waits for a reach map")
	passed += 1


func touch(scene: Node, index: int, mm: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = Table.to_px(mm)
	e.pressed = down
	scene._input(e)


func drag(scene: Node, index: int, mm: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = Table.to_px(mm)
	scene._input(e)


## Holds home until the target lights up; returns the home finger's index.
func until_cue(scene: Node) -> int:
	next_index += 1
	touch(scene, next_index, scene.home_mm, true)
	scene._process(0.35)
	assert(scene.phase == "ready", "held: get ready")
	scene._process(scene._fore / 1000.0 + 0.01)
	assert(scene.phase == "go", "the target lights up after the wait")
	return next_index


## One plain try: start after `rt` s, land on the target `mt` s later.
func plain_try(scene: Node, rt := 0.3, mt := 0.25) -> Dictionary:
	var f := until_cue(scene)
	var target: Vector2 = scene.target_mm(scene.current.key)
	scene._process(rt)
	touch(scene, f, scene.home_mm, false)
	scene._process(mt)
	next_index += 1
	touch(scene, next_index, target + Vector2(5, 5), true)
	scene._process(0.16)
	assert(scene.phase == "pause", "touched the target: done")
	touch(scene, next_index, target, false)
	var t: Dictionary = scene.tries.back()
	scene._process(1.0)
	return t


func test_run() -> void:
	session.start("P002")
	var scene = await open()
	assert(not scene.plan.has("blocked") and scene.plan.source.begins_with("reach map"))
	assert(scene.find_children("*", "Button", true, false).filter(func(b): return b.text == "Record the boards").is_empty(), "no boards needed here")
	assert(scene.home_mm.is_equal_approx(Logic.fixed_home(scene.screen_mm())), "the home spot is fixed in the middle")
	assert(scene.plan.dist["90_near"] == 120.0 and scene.plan.dist["90_far"] == 240.0, "from the arm-only reach")
	assert(scene.plan.dist["180_near"] == 128.0, "no arm-only reach: the reach is used")
	# No target accuracy yet: finger cannot be chosen (its size comes from it); a hand can.
	assert(scene.plan.finger_r == null and scene._mode_blocked("finger") != "" and scene._mode_blocked("whole hand") == "")
	scene._build_touch_mode()
	scene.choose_touch_mode("whole hand")
	assert(scene.touch_mode == "whole hand" and scene.target_r() == 45.0, "hand: fixed 90 mm")
	session.save_assessment("target_accuracy", {"game_size_mm": 13.0}, ["game_size_mm"], [], ["n"])
	session.end()
	session.start("P002")
	scene = await open()
	assert(scene.plan.finger_r == 15.0 and scene.plan.size_source.begins_with("target accuracy"), "13 mm -> at least 30 mm")
	scene._build_touch_mode()
	scene.choose_touch_mode("finger")
	assert(scene.touch_mode == "finger" and scene.target_r() == 15.0)
	scene.save_check_in()
	scene.start()
	await process_frame
	var n: int = scene.tested_keys().size()
	assert(scene.current.practice and scene.current.key == "90_near" and scene.queue.size() == n)
	assert(scene.queue.map(func(q): return q.key) == TR.order(scene.tested_keys()), "the fixed order")
	# False start: lifting during the wait sends the patient back, quietly.
	next_index += 1
	touch(scene, next_index, scene.home_mm, true)
	scene._process(0.35)
	assert(scene.phase == "ready")
	touch(scene, next_index, scene.home_mm, false)
	assert(scene.phase == "home" and scene._false_starts == 1)
	scene._update_prompt()
	assert(scene._prompt.text == "Wait for the circle to light up")
	# Practice try, then a timed try.
	var p := plain_try(scene)
	assert(p.practice and p.valid and p.first_hit and p.false_starts == 1)
	var t := plain_try(scene, 0.4, 0.3)
	assert(not t.practice and t.valid and t.end == "hit" and t.first_hit)
	assert(absf(t.reaction_ms - 400.0) < 5.0 and absf(t.movement_ms - 300.0) < 5.0, "times: %s %s" % [t.reaction_ms, t.movement_ms])
	assert(absf(t.hit_ms - 700.0) < 5.0 and t.extra_touches == 0)
	# A miss: the target stays; sliding onto it ends the try.
	var f := until_cue(scene)
	var target: Vector2 = scene.target_mm(scene.current.key)
	scene._process(0.3)
	touch(scene, f, scene.home_mm, false)
	scene._process(0.2)
	next_index += 1
	var off: Vector2 = target + Vector2(80, 0)
	touch(scene, next_index, off, true)
	scene._process(0.16)
	assert(scene.phase == "go" and scene._miss_mm != null, "missed: still waiting, guided")
	scene._update_prompt()
	assert(scene._prompt.text == "Slide onto the circle")
	scene._process(0.4)
	drag(scene, next_index, target + Vector2(10, 0))
	assert(scene.phase == "pause")
	var m: Dictionary = scene.tries.back()
	assert(m.valid and not m.first_hit and m.first_error_mm > 70.0 and absf(m.movement_ms - 200.0) < 5.0)
	assert(m.hit_ms > m.reaction_ms + m.movement_ms, "the correction adds to the hit time")
	touch(scene, next_index, target, false)
	scene._process(1.0)
	# Too early: leaving home within 100 ms of the cue is a guess; that target comes again.
	var early_key: String = scene.current.key
	f = until_cue(scene)
	scene._process(0.05)
	touch(scene, f, scene.home_mm, false)
	scene._process(0.2)
	next_index += 1
	touch(scene, next_index, scene.target_mm(early_key), true)
	scene._process(0.16)
	var e: Dictionary = scene.tries.back()
	assert(not e.valid and e.invalid_reason == "too early" and scene.queue.back().key == early_key)
	touch(scene, next_index, scene.home_mm, false)
	scene._process(1.0)
	# Curled fingers: a knuckle lands first (behind, off the target), a ghost flickers, then
	# the fingertip lands on the target 40 ms later. The fingertip is scored, at the
	# knuckle's time; the ghost is ignored.
	f = until_cue(scene)
	var tk: Vector2 = scene.target_mm(scene.current.key)
	var back: Vector2 = scene.home_mm + (tk - scene.home_mm) * 0.7
	scene._process(0.3)
	touch(scene, f, scene.home_mm, false)
	scene._process(0.25)
	var landed_at: float = scene.clock_ms
	touch(scene, 501, back, true)
	scene._process(0.02)
	touch(scene, 502, tk + Vector2(90, -90), true)
	scene._process(0.02)
	touch(scene, 502, tk + Vector2(90, -90), false)
	touch(scene, 503, tk + Vector2(3, 0), true)
	scene._process(0.08)
	assert(scene.phase == "go" and scene._first.is_empty(), "still gathering the touch")
	scene._process(0.08)
	assert(scene.phase == "pause", "the fingertip was on the target: a hit")
	var g: Dictionary = scene.tries.back()
	assert(g.valid and g.first_hit and g.first_contacts == 2 and g.extra_touches == 0, "%s" % [g])
	assert(absf(g.movement_ms - 250.0) < 25.0, "timed from the first contact: %s" % g.movement_ms)
	touch(scene, 501, back, false)
	touch(scene, 503, tk, false)
	scene._process(1.0)
	# The rest, then the last-target card and the results.
	var guard := 0
	while scene.phase != "last_check" and guard < 40:
		plain_try(scene)
		guard += 1
	assert(scene.phase == "last_check", "after the last target: the therapist's card")
	scene.finish()
	assert(scene.phase == "results")
	var rec: Dictionary = scene.record
	assert(rec.targets.filter(func(x): return x.status == "done").size() == n)
	assert(rec.first_hits == n - 1 and rec.rt_median_ms != null and rec.mt_median_ms != null)
	assert(rec.hit_side_median_ms != null and rec.hit_across_median_ms != null and rec.hit_far_median_ms != null, "the splits")
	assert(rec.targets.filter(func(x): return x.status == "done").all(func(x): return x.change == ""), "the first time: nothing to compare")
	# A tap on a target shows its details; a second tap closes them.
	var t0: Dictionary = rec.targets.filter(func(x): return x.status == "done")[0]
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = scene._map_xf() * scene._px(Vector2(t0.x_mm, t0.y_mm))
	scene._results_tap(tap)
	assert(scene._picked == t0.key, "tapped: its details")
	scene._results_tap(tap)
	assert(scene._picked == "", "tapped again: closed")
	scene.save_results()
	var saved := Patients.last_assessment("P002", "timed_reach")
	assert(not saved.is_empty() and float(saved.dist_90_near) == 120.0 and int(saved.targets_done) == n)
	assert(saved.distance_source.begins_with("reach map"))
	assert(str(saved.get("hit_90_near", "")) != "" and str(saved.get("hit_side_median_ms", "")) != "", "the time to touch per target and by side")
	assert(float(saved.finger_target_r_mm) == 15.0 and float(saved.target_r_mm) == 15.0 and saved.size_source.begins_with("target accuracy"))
	var rows := Store.read_csv(scene.saved_path.get_base_dir().path_join("tries").path_join(saved.file))
	assert(Store.exists(Patients.folder("P002").path_join("rawdata").path_join(saved.raw_file)), "raw data of the assessment")
	assert(rows.size() == scene.tries.size() and rows[0].key == "90_near")
	session.end()
	print("PASS: timed reach run (false start, times, miss and slide, too early, results, files)")
	passed += 1


## Next time the targets are the same as last time, even if the reach map changed.
func test_same_targets_next_time() -> void:
	session.start("P002")
	session.check_in = {"arm": "right", "touch_mode": "finger"}
	var row := {"home_x_mm": 400.0, "home_y_mm": 400.0}
	for deg in Logic.DIRECTIONS: row["reach_%d" % int(deg)] = 500.0
	session.save_assessment("reach_map", row, row.keys(), [], ["n"])
	session.save_assessment("target_accuracy", {"game_size_mm": 44.0}, ["game_size_mm"], [], ["n"])
	var scene = await open()
	assert(scene.plan.source.begins_with("timed reach"), "from the previous timed reach")
	assert(scene.plan.finger_r == 15.0 and scene.plan.size_source.begins_with("kept"), "the finger size is kept too")
	assert(scene.plan.dist["90_near"] == 120.0 and scene.home_mm.is_equal_approx(Logic.fixed_home(scene.screen_mm())))
	assert(scene.plan.reach[90.0] == 500.0, "the latest reach check, for its outline")
	# Reset: the first tap asks, the second sets the targets from the latest reach check.
	scene.reset_targets()
	assert(scene.plan.source.begins_with("timed reach") and scene._reset_armed)
	scene.reset_targets()
	assert(scene.plan.source.begins_with("reset from reach map") and scene.plan.dist["90_near"] == 200.0)
	assert(scene.home_mm.is_equal_approx(Logic.fixed_home(scene.screen_mm())), "the home spot stays fixed, whatever the reach check saved")
	assert(scene.plan.finger_r == 22.0 and scene.plan.size_source.begins_with("target accuracy"), "and the latest accuracy")
	assert(scene._finger_size_text().begins_with("Finger target 44 mm across, from the target accuracy of "))
	assert(scene._source_text().begins_with("the reach check of "))
	session.end()
	print("PASS: timed reach keeps the same targets")
	passed += 1
