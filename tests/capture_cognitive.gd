extends SceneTree
## Screenshots of the cognitive assessments (C1-C3): intro, check-in, the task and the
## results, using a throw-away data folder. Run windowed:
##   godot --path . --script tests/capture_cognitive.gd -- <folder>
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")
const CL = preload("res://assessments/scripts/cognitive_logic.gd")

var folder := ""
var n := 10


func _initialize() -> void:
	call_deferred("run")


func shot(name_: String, wait := 0.0) -> void:
	if wait > 0.0: await create_timer(wait).timeout
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder + "/" + name_ + ".png")
	print("SAVED ", name_)


func tap(scene: Node, mm: Vector2) -> void:
	n += 1
	var e := InputEventScreenTouch.new()
	e.index = n
	e.position = Table.to_px(mm)
	e.pressed = true
	scene._input(e)
	scene._process(0.08)
	e = e.duplicate()
	e.pressed = false
	scene._input(e)
	scene._process(0.25)


func open(path: String) -> Node:
	change_scene_to_file(path)
	for i in 3: await process_frame
	var scene = current_scene
	scene.set_process(false)
	return scene


func run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() > 0 else OS.get_user_data_dir() + "/shots"
	Store.root = "user://capture_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	load("res://assessments/scripts/cognitive_task.gd").go_fullscreen = false
	var session: Node = root.get_node("Session")
	Patients.create_patient("P001", {"affected_arm": "left", "seat_distance_cm": 15, "consent": "yes"})
	session.start("P001")
	# C1: missing the far left.
	var scene = await open("res://assessments/scenes/visual_search.tscn")
	await shot("c1_intro", 0.8)
	scene._build_check_in()
	await shot("c1_check_in", 0.6)
	scene.save_check_in()
	await shot("c1_practice", 0.3)
	tap(scene, scene.field().get_center())
	scene._process(1.0)
	var some: Array = scene.items.filter(func(it): return it.zone != "left_far")
	for i in some.size():
		if i % 5 != 3: tap(scene, some[i].mm + Vector2(4, -3))
	await shot("c1_test", 0.3)
	scene.end_now()
	await shot("c1_results", 1.2)
	scene.save_results()
	# C2
	scene = await open("res://assessments/scenes/selective_attention.tscn")
	scene._build_check_in()
	scene.save_check_in()
	tap(scene, scene.practice_items[1].mm)
	scene._process(0.1)
	await shot("c2_practice_square", 0.3)
	tap(scene, scene.practice_items[0].mm)
	scene._process(1.0)
	var circles: Array = scene.targets()
	for i in 8: tap(scene, circles[i].mm)
	tap(scene, scene.items.filter(func(it): return it.shape == "square")[2].mm)
	await shot("c2_test", 0.3)
	scene.end_now()
	await shot("c2_results", 1.2)
	# C3
	scene = await open("res://assessments/scenes/spatial_sequence.tscn")
	scene._build_check_in()
	scene.save_check_in()
	scene._process(1.0)
	scene._process(0.6)
	await shot("c3_lit", 0.2)
	var seqs := CL.sequences()
	for answer in [CL.practice_sequence(), seqs[2][0], seqs[2][1], seqs[3][0], [0, 1, 2], seqs[4][0], [1, 2, 3, 4], [5, 6, 7, 8]]:
		while scene.step != "respond" and scene.phase != "results": scene._process(0.1)
		if scene.phase == "results": break
		for s in answer: tap(scene, scene.stones[s])
		scene._process(0.5)
		if answer == seqs[3][0]: await shot("c3_turn", 0.1)
		scene._process(1.0)
	while scene.phase != "results": scene._process(0.1)
	await shot("c3_results", 1.2)
	Store.wipe()
	quit()
