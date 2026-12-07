extends SceneTree
## Target accuracy (M3): finger only, no set-up, five circles straight ahead from large to
## small, one touch each, a miss stays until touched, a slid touch, the size for the games,
## the bullseye measures and the saved files.
## Run:  godot --headless --path . --script tests/test_target_accuracy.gd
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")
const Logic = preload("res://assessments/scripts/reach_logic.gd")
const AL = preload("res://assessments/scripts/accuracy_logic.gd")
const SCENE := "res://assessments/scenes/target_accuracy.tscn"

var session: Node
var next_index := 100
var passed := 0
const SECTIONS := 3


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	Store.root = "user://test_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	session = root.get_node("Session")
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	Patients.create_patient("P003", {"affected_arm": "left", "seat_distance_cm": 15, "consent": "yes"})
	test_logic()
	await test_run()
	await test_kept_next_time()
	Store.wipe()
	if passed == SECTIONS: print("PASS: all target accuracy tests")
	else: print("FAIL: only %d of %d sections finished" % [passed, SECTIONS])
	quit(0 if passed == SECTIONS else 1)


func test_logic() -> void:
	var d := AL.from_reach({30.0: 400.0, 90.0: 300.0})
	assert(d.keys() == ["90"] and d["90"] == 150.0, "straight ahead, half the reach")
	assert(AL.from_reach({90.0: 150.0})["90"] == null, "not too near")
	assert(AL.SIZES == [60.0, 40.0, 25.0, 15.0, 10.0])
	assert(AL.game_size(15.0, 4.0) == 15.0 and AL.game_size(10.0, 13.2) == 27.0 and AL.game_size(null, 10.0) == 60.0,
		"the smallest hit, but at least twice the average error; none hit: the largest")
	var c := AL.components(Vector2(465, 190), Vector2(460, 200), 90.0)
	assert(c.along_mm == 10.0 and c.across_mm == 5.0 and absf(c.error_mm - 11.2) < 0.05, "farther and to the right")
	var s := AL.summary([{"along_mm": 2.0, "across_mm": 0.0, "error_mm": 2.0}, {"along_mm": -2.0, "across_mm": 0.0, "error_mm": 2.0}])
	assert(s.along_mean_mm == 0.0 and s.spread_mm == 2.0 and s.error_mean_mm == 2.0)
	print("PASS: accuracy logic (straight ahead, sizes, size for the games, along/across, aim and spread)")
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


func open() -> Node:
	change_scene_to_file(SCENE)
	for i in 3: await process_frame
	var scene = current_scene
	scene.set_process(false)
	return scene


## One try: hold home, the target lights up at once, lift, land `off` mm from its centre.
## A miss leaves the circle there: the finger then touches its middle.
func one_try(scene: Node, off := Vector2.ZERO) -> Dictionary:
	next_index += 1
	var f := next_index
	touch(scene, f, scene.home_mm, true)
	scene._process(0.35)
	scene._process(0.02)
	assert(scene.phase == "go", "the target lights up right after the hold")
	var target: Vector2 = scene.target_mm(scene.current.key)
	scene._process(0.3)
	touch(scene, f, scene.home_mm, false)
	scene._process(0.4)
	next_index += 1
	touch(scene, next_index, target + off, true)
	scene._process(0.16)
	if scene.phase == "go":
		assert(off.length() > scene.target_r(), "only a miss keeps the circle")
		scene._update_prompt()
		assert(scene._prompt.text == "Now touch the circle")
		touch(scene, next_index, target + off, false)
		scene._process(0.5)
		next_index += 1
		touch(scene, next_index, target, true)
		scene._process(0.16)
	assert(scene.phase == "pause", "touched: the try ends")
	touch(scene, next_index, target, false)
	var t: Dictionary = scene.tries.back()
	scene._process(1.0)
	return t


func test_run() -> void:
	session.start("P003")
	session.check_in = {"arm": "left", "touch_mode": "finger"}
	var row := {"home_x_mm": 460.0, "home_y_mm": 430.0}
	for deg in Logic.DIRECTIONS: row["arm_only_%d" % int(deg)] = 400.0
	session.save_assessment("reach_map", row, row.keys(), [], ["n"])
	var scene = await open()
	assert(scene.plan.source.begins_with("reach map") and scene.plan.dist == {"90": 200.0})
	# Finger only: no touch-mode screen; the check-in starts the test (no set-up screen).
	scene._build_touch_mode()
	assert(scene.phase == "check_in" and scene.touch_mode == "finger")
	scene.step_back()
	assert(scene.phase == "intro")
	scene._build_touch_mode()
	await process_frame
	var start_btn: Array = scene.find_children("*", "Button", true, false).filter(func(b): return b.text == "Start")
	assert(start_btn.size() == 1, "the check-in's button is Start")
	scene.save_check_in()
	await process_frame
	assert(scene.phase == "home" and scene.touch_mode == "finger", "straight into the test")
	assert(scene.current.practice and scene.current.key == "90" and scene.target_r() == 30.0)
	var p := one_try(scene)
	assert(p.practice and p.inside and p.size_mm == 60.0)
	# 60 mm: 25 mm off is still inside the 30 mm radius.
	assert(scene.current.size_i == 0 and not scene.current.practice)
	assert(one_try(scene, Vector2(0, -25)).inside)
	# 40 mm: 30 mm off is a miss; the circle stays until touched, the first touch counts.
	scene._update_prompt()
	assert(scene._prompt.text.contains("smaller"), "a new circle: it is smaller")
	var miss := one_try(scene, Vector2(30, 0))
	assert(not miss.inside and miss.valid and miss.end == "miss" and absf(miss.error_mm - 30.0) < 0.2 and miss.hit_ms != null)
	# 25 mm: a slide from home counts where it rests.
	assert(scene.current.size_i == 2)
	next_index += 1
	var f := next_index
	touch(scene, f, scene.home_mm, true)
	scene._process(0.35)
	scene._process(0.02)
	var target: Vector2 = scene.target_mm(scene.current.key)
	scene._process(0.3)
	drag(scene, f, scene.home_mm.lerp(target, 0.5))
	scene._process(0.1)
	drag(scene, f, target + Vector2(2, 0))
	scene._process(0.2)
	assert(scene.phase == "go", "still moving or just stopped")
	scene._process(0.3)
	assert(scene.phase == "pause" and scene.tries.back().slid and scene.tries.back().inside, "rested 400 ms: counted")
	touch(scene, f, target, false)
	scene._process(1.0)
	# 15 mm inside, 10 mm a miss by 6 mm: all five done, then the last check.
	assert(one_try(scene, Vector2(2, 2)).inside)
	# 10 mm: a miss by 6 mm that is never corrected: the circle goes 5 s after the miss.
	next_index += 1
	var f10 := next_index
	touch(scene, f10, scene.home_mm, true)
	scene._process(0.35)
	scene._process(0.02)
	var target10: Vector2 = scene.target_mm(scene.current.key)
	scene._process(0.3)
	touch(scene, f10, scene.home_mm, false)
	scene._process(0.4)
	next_index += 1
	touch(scene, next_index, target10 + Vector2(6, 0), true)
	scene._process(0.16)
	touch(scene, next_index, target10 + Vector2(6, 0), false)
	scene._process(4.8)
	assert(scene.phase == "go", "still waiting before 5 s")
	scene._process(0.3)
	assert(scene.phase == "pause", "5 s after the miss: the circle goes")
	var last: Dictionary = scene.tries.back()
	assert(last.valid and not last.inside and last.end == "miss" and last.hit_ms == null and absf(last.error_mm - 6.0) < 0.2)
	scene._process(1.0)
	assert(scene.phase == "last_check" and scene.queue.is_empty(), "five circles, then the end")
	scene.finish()
	var rec: Dictionary = scene.record
	assert(rec.touches == 5 and rec.inside == 3 and rec.smallest_hit_mm == 15.0, "%s" % [rec])
	# Errors 25, 30, 2, 2.8, 6 -> mean 13.2 -> twice that, rounded up: 27 mm (more than 15).
	assert(absf(rec.error_mean_mm - 13.2) < 0.15 and rec.game_size_mm == 27.0, "%s %s" % [rec.error_mean_mm, rec.game_size_mm])
	assert(rec.sizes[1].state == "outside" and rec.sizes[4].state == "outside" and rec.sizes[3].state == "inside")
	scene.save_results()
	var saved := Patients.last_assessment("P003", "target_accuracy")
	assert(float(saved.game_size_mm) == 27.0 and float(saved.smallest_hit_mm) == 15.0)
	assert(str(saved.inside_2) == "no" and absf(float(saved.error_2_mm) - 30.0) < 0.2 and float(saved.dist_90) == 200.0, "%s %s" % [saved.inside_2, saved.error_2_mm])
	assert(saved.touch_mode == "finger")
	var rows := Store.read_csv(scene.saved_path.get_base_dir().path_join("tries").path_join(saved.file))
	assert(Store.exists(Patients.folder("P003").path_join("rawdata").path_join(saved.raw_file)), "raw data of the assessment")
	assert(rows.size() == scene.tries.size())
	session.end()
	print("PASS: target accuracy run (finger, no set-up, 5 circles, miss stays, slide, size for the games, files)")
	passed += 1


func test_kept_next_time() -> void:
	session.start("P003")
	var scene = await open()
	assert(scene.plan.source.begins_with("target accuracy") and scene.plan.dist["90"] == 200.0)
	assert(scene._source_text().begins_with("the target accuracy of "))
	session.end()
	print("PASS: target accuracy keeps the same targets")
	passed += 1
