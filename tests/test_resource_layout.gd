extends SceneTree
var checked := 0
func _initialize() -> void:
	for folder in ["res://games", "res://assessments", "res://device_tools", "res://scenes", "res://assets/themes"]:
		check_folder(folder)
	# unused scenes live in archive/, which Godot ignores
	assert(FileAccess.file_exists("res://archive/.gdignore"), "archive/ must stay ignored by Godot")
	print("PASS: %d scenes and themes load (games, assessments, device tools, scenes, themes)" % checked)
	quit()
func check_folder(path: String) -> void:
	for file in DirAccess.get_files_at(path):
		if file.ends_with(".tscn") or file.ends_with(".tres"):
			assert(load(path.path_join(file)) != null, path.path_join(file))
			checked += 1
	for folder in DirAccess.get_directories_at(path):
		check_folder(path.path_join(folder))
