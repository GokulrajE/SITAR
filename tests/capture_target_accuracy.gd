extends SceneTree
## Screenshots of target accuracy: intro, check-in, the target, a touch outside waiting, a hit
## and the results, using a throw-away data folder. Run windowed:
##   godot --path . --script tests/capture_target_accuracy.gd -- <folder>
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
	change_scene_to_file("res://assessments/scenes/target_accuracy.tscn")
	for i in 3: await process_frame
	var scene = current_scene
	scene.set_process(false)
	await shot("t1_intro", 0.8)
	scene._build_touch_mode()
	await shot("t2_check_in", 0.6)
	scene.save_check_in()
	# Practice and five circles: inside, inside, a miss (shown while the circle waits), inside, a miss.
	var offs := [Vector2(3, -2), Vector2(-6, 14), Vector2(4, 26), Vector2(3, 4), Vector2(2, 3), Vector2(-7, 4)]
	var n := 10
	for i in offs.size():
		while scene.phase == "pause": scene._process(0.1)
		n += 1
		touch(scene, n, scene.home_mm, true)
		scene._process(0.35)
		scene._process(0.02)
		var target: Vector2 = scene.target_mm(scene.current.key)
		if i == 3:
			scene._process(0.25)
			await shot("t3_target")
		touch(scene, n, scene.home_mm, false)
		scene._process(0.4)
		n += 1
		touch(scene, n, target + offs[i], true)
		scene._process(0.07)
		if scene.phase == "go":
			scene._process(0.3)
			if i == 2: await shot("t4_outside_waits")
			touch(scene, n, target + offs[i], false)
			scene._process(0.5)                      # lift, then touch again
			n += 1
			touch(scene, n, target, true)
			scene._process(0.07)
		if i == 1:
			scene._process(0.15)
			await shot("t5_hit")
		touch(scene, n, target, false)
		scene._process(1.0)
	scene.finish()
	await shot("t7_results", 1.2)
	session.end()
	Store.wipe()
	quit()
