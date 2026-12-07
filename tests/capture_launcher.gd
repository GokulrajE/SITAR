extends SceneTree
## Saves screenshots of the launcher (and Memory Meadow setup) to the folder given after "--",
## or to user://shots: home, one skill's games, and the settings panel.
## Run windowed (not headless):  godot --path . --script tests/capture_launcher.gd -- <folder>


func _initialize() -> void:
	call_deferred("run")


func wait(secs: float) -> void:
	await create_timer(secs).timeout


func shot(folder: String, name_: String) -> void:
	for i in 3:
		await process_frame
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder + "/launcher_" + name_ + ".png"
	root.get_texture().get_image().save_png(path)
	print("SAVED ", path)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder: String = args[0] if args.size() > 0 else OS.get_user_data_dir() + "/shots"
	root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://scenes/ui/choose_game.tscn")
	await wait(1.5)
	var g = current_scene
	await shot(folder, "home")
	for index in g.GROUPS.size():
		g.show_group(index)
		await wait(1.2)
		await shot(folder, g.GROUPS[index].to_lower())
	change_scene_to_file("res://scenes/ui/launcher.tscn")
	await wait(1.0)
	current_scene.open_settings()
	await wait(0.6)
	await shot(folder, "settings")
	change_scene_to_file("res://games/cognitive/scenes/memory_meadow.tscn")
	await wait(1.0)
	await shot(folder, "memory_meadow_setup")
	quit()
