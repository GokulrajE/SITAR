extends SceneTree
## Screenshots of the cognitive and number games in a patient's reach: Memory Meadow's start
## screen with a locked level, its boards, and the answer bubbles of the number games. Throw-away data folder. Run windowed:
##   godot --path . --script tests/capture_cognitive_reach.gd -- <folder>
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")

var folder := ""


func _initialize() -> void:
	call_deferred("run")


func shot(name_: String, wait := 1.0) -> void:
	await create_timer(wait).timeout
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder + "/" + name_ + ".png")
	print("SAVED ", name_)


func find_shell(node: Node) -> Node:
	for child in node.get_children():
		if child.has_signal("start_pressed"): return child
		var found := find_shell(child)
		if found: return found
	return null


func reach(ahead: int, sides: int) -> void:
	var row := {"kind": "reach_map", "saved": Time.get_datetime_string_from_system(), "touch_mode": "finger",
		"home_x_mm": "460", "home_y_mm": "450"}
	for deg in [0, 30, 60, 90, 120, 150, 180]:
		row["arm_only_%d" % deg] = str(lerpf(sides, ahead, sin(deg_to_rad(deg))))
	Patients.add_assessment("V001", "reach_map", row.keys(), row)


func game(path: String, level: int, name_: String) -> void:
	change_scene_to_file(path)
	for i in 3: await process_frame
	var shell := find_shell(current_scene)
	shell.auto_fullscreen = false
	await shot(name_ + "_start", 0.8)
	shell.choose_level(level)
	shell.begin()
	await shot(name_ + "_board", 2.0)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() > 0 else "user://capture_reach"
	root.size = Vector2i(1920, 1080)
	Store.root = "user://capture_reach_data"
	Store.wipe()
	Patients.create_patient("V001", {"affected_arm": "right", "consent": "yes"})
	root.get_node("Session").start("V001")
	reach(300, 220)
	await game("res://games/cognitive/scenes/memory_meadow.tscn", 1, "memory_300")
	await game("res://games/cognitive/scenes/focus_finder.tscn", 2, "focus_300")
	await game("res://games/numbers/scenes/quick_sums.tscn", 2, "sums_300")
	await game("res://games/numbers/scenes/market_basket.tscn", 2, "market_300")
	reach(180, 150)
	await game("res://games/cognitive/scenes/memory_meadow.tscn", 0, "memory_180")
	root.get_node("Session").end()
	Store.wipe()
	quit()
