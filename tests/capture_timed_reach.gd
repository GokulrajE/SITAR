extends SceneTree
## Screenshots of the timed reach: intro, set-up, get ready, the cue, a miss, the hit burst
## and the results (the first time, then a second time compared with it, and a tapped
## target's details), using a throw-away data folder. Run windowed:
##   godot --path . --script tests/capture_timed_reach.gd -- <folder>
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Logic = preload("res://assessments/scripts/reach_logic.gd")

var folder := ""


func _initialize() -> void:
	call_deferred("run")


func shot(name_: String, wait := 0.0) -> void:
	if wait > 0.0: await create_timer(wait).timeout
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder + "/" + name_ + ".png")
	print("SAVED ", name_)


func touch(scene: Node, index: int, mm: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = mm / (920.0 / 1920.0)
	e.pressed = down
	scene._input(e)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() > 0 else OS.get_user_data_dir() + "/shots"
	Store.root = "user://capture_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	var session: Node = root.get_node("Session")
	Patients.create_patient("P001", {"affected_arm": "right", "seat_distance_cm": 15, "consent": "yes"})
	session.start("P001")
	session.check_in = {"arm": "right", "touch_mode": "finger"}
	var row := {"home_x_mm": 500.0, "home_y_mm": 440.0}
	var reach := {0.0: 280.0, 30.0: 320.0, 60.0: 360.0, 90.0: 380.0, 120.0: 330.0, 150.0: 250.0, 180.0: 200.0}
	for deg in Logic.DIRECTIONS: row["arm_only_%d" % int(deg)] = reach[deg]
	session.save_assessment("reach_map", row, row.keys(), [], ["n"])
	session.save_assessment("target_accuracy", {"game_size_mm": 36.0}, ["game_size_mm"], [], ["n"])
	change_scene_to_file("res://assessments/scenes/timed_reach.tscn")
	for i in 3: await process_frame
	var scene = current_scene
	scene.set_process(false)
	await shot("t1_intro", 0.8)
	scene._build_touch_mode()
	scene.choose_touch_mode("finger")
	scene.save_check_in()
	await shot("t2_setup", 0.6)
	scene.start()
	scene.queue.pop_front()
	scene._next()               # skip the practice try for the pictures
	var home: Vector2 = scene.home_mm
	touch(scene, 1, home, true)
	scene._process(0.35)
	await shot("t3_ready")
	scene._process(scene._fore / 1000.0 + 0.01)
	scene._process(0.08)
	await shot("t4_cue")
	var target: Vector2 = scene.target_mm(scene.current.key)
	scene._process(0.3)
	touch(scene, 1, home, false)
	scene._process(0.2)
	var off := target + (home - target).normalized() * 90.0 + Vector2(40, 0)
	touch(scene, 2, off, true)
	scene._process(0.16)
	scene._process(0.6)
	await shot("t5_miss")
	touch(scene, 2, off, false)
	touch(scene, 3, target, true)
	scene._process(0.16)
	scene._process(0.15)
	await shot("t6_hit")
	touch(scene, 3, target, false)
	scene._process(1.0)
	# The rest quickly, then the results.
	run_rest(scene, 0.0)
	scene.finish()
	await shot("t7_results", 1.2)
	scene.save_results()
	# A second time: some targets faster, some slower, then one tapped.
	change_scene_to_file("res://assessments/scenes/timed_reach.tscn")
	for i in 3: await process_frame
	scene = current_scene
	scene.set_process(false)
	scene._build_touch_mode()
	scene.choose_touch_mode("finger")
	scene.save_check_in()
	scene.start()
	run_rest(scene, 1.0)
	scene.finish()
	await shot("t8_compared", 1.2)
	var t: Dictionary = scene.record.targets.filter(func(x): return x.status == "done")[3]
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = scene._map_xf() * scene._px(Vector2(t.x_mm, t.y_mm))
	scene._results_tap(tap)
	await shot("t9_details", 0.6)
	session.end()
	Store.wipe()
	quit()


var _n := 10

## Every remaining try: start and move times vary by target; `second` > 0 changes them
## (faster on the arm's side, slower across the body).
func run_rest(scene: Node, second: float) -> void:
	while scene.phase != "last_check" and _n < 200:
		_n += 1
		var deg: float = scene.current.get("deg", float(str(scene.current.key).get_slice("_", 0)))
		var shift := 0.0
		if second > 0.0: shift = -0.12 if deg < 90.0 else (0.15 if deg > 90.0 else 0.0)
		touch(scene, _n, scene.home_mm, true)
		scene._process(0.35)
		scene._process(scene._fore / 1000.0 + 0.01)
		scene._process(0.3 + 0.01 * (_n % 7))
		touch(scene, _n, scene.home_mm, false)
		scene._process(maxf(0.35 + 0.02 * (_n % 5) + shift, 0.15))
		_n += 1
		touch(scene, _n, scene.target_mm(scene.current.key), true)
		scene._process(0.16)
		touch(scene, _n, scene.target_mm(scene.current.key), false)
		scene._process(1.0)
