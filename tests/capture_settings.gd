extends SceneTree
## Screenshots: Home with the Settings panel, and pick and place asking for the boards.
## Run windowed:  godot --path . --script tests/capture_settings.gd -- <folder>


func _initialize() -> void:
	call_deferred("run")


func wait(secs: float) -> void:
	await create_timer(secs).timeout


func shot(folder: String, name: String) -> void:
	await process_frame
	root.get_texture().get_image().save_png(folder + "/" + name + ".png")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder: String = args[0] if args.size() > 0 else OS.get_user_data_dir() + "/shots"
	root.size = Vector2i(1920, 1080)
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	change_scene_to_file("res://scenes/ui/launcher.tscn")
	await wait(1.0)
	await shot(folder, "home")
	current_scene.open_settings()
	await wait(0.8)
	await shot(folder, "settings")
	current_scene._show_settings("credits")
	await wait(0.5)
	await shot(folder, "credits")
	change_scene_to_file("res://assessments/scenes/pick_place.tscn")
	await wait(1.0)
	await shot(folder, "pick_place_intro")
	quit()
