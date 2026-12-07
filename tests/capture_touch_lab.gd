extends SceneTree
## Saves a screenshot of the touch lab with a few fake contacts, to the folder after "--".
## Run windowed:  godot --path . --script tests/capture_touch_lab.gd -- <folder>
const TouchLab = preload("res://device_tools/scripts/touch_lab.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder: String = args[0] if args.size() > 0 else OS.get_user_data_dir() + "/shots"
	TouchLab.go_fullscreen = false
	root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://device_tools/scenes/touch_lab.tscn")
	for i in 3: await process_frame
	var lab = current_scene
	lab._choose(7)
	for i in 3:
		var e := InputEventScreenTouch.new()
		e.index = i
		e.position = Vector2(640 + i * 50, 560 - i * 20)
		e.pressed = true
		lab._input(e)
	for i in 5: await process_frame
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder + "/touch_lab.png")
	print("SAVED ", folder + "/touch_lab.png")
	quit()
