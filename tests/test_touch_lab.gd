extends SceneTree
## Touch lab: summary numbers on known data, and a recording written to file.
## Run:  godot --headless --path . --script tests/test_touch_lab.gd
const TouchLab = preload("res://device_tools/scripts/touch_lab.gd")


func _initialize() -> void:
	call_deferred("run")


func ev(t: float, i: int, e: String, x: float, y: float) -> Dictionary:
	return {"t": t, "i": i, "e": e, "x": x, "y": y}


func touch(lab: Control, index: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = down
	lab._input(e)


func run() -> void:
	# --- summary on known events
	var list: Array[Dictionary] = [
		ev(0, 0, "d", 100, 100),          # a real tap: 120 ms, moves every 8 ms
		ev(8, 0, "m", 100.2, 100),
		ev(16, 0, "m", 100.4, 100.1),
		ev(120, 0, "u", 100.4, 100.1),
		ev(200, 1, "d", 300, 300),        # a ghost: 16 ms
		ev(216, 1, "u", 300, 300),
		ev(300, 2, "d", 500, 200),        # a resting palm: 2.5 s, with a neighbour starting beside it
		ev(310, 3, "d", 530, 210),
		ev(400, 3, "u", 530, 210),
		ev(2800, 2, "u", 500, 200),
		ev(3000, 4, "d", 50, 50),         # never ends
	]
	var s := TouchLab.summarise(list, 3100.0)
	assert(s.contacts == 5, "five contacts started")
	assert(s.ghost_contacts == 1, "one ghost")
	assert(s.resting_contacts == 1, "one resting contact")
	assert(s.open_contacts == 1, "one contact never ended")
	assert(s.max_simultaneous == 2, "two at once")
	assert(not s.frame_limit_hit)
	assert(s.cluster_starts == 1, "the neighbour started beside the palm")
	assert(is_equal_approx(s.report_hz, 125.0), "8 ms between moves = 125 Hz")
	assert(s.median_contact_ms == 105.0, "median of 16, 90, 120 and 2500 ms")
	print("PASS: touch lab summary")

	# --- a recording through the real scene, saved to a test folder
	TouchLab.folder = "user://test_touch_lab"
	TouchLab.go_fullscreen = false
	root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://device_tools/scenes/touch_lab.tscn")
	for i in 3: await process_frame
	var lab = current_scene
	lab._choose(6)   # five fingers in a line
	lab.start_recording()
	for i in 5: touch(lab, i, Vector2(500 + i * 46, 600), true)
	await process_frame
	for i in 5: touch(lab, i, Vector2(500 + i * 46, 600), false)
	var path: String = lab.stop_recording()
	assert(path != "" and FileAccess.file_exists(path), "recording saved")
	var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
	assert(lines.size() == 12, "header + 10 events + summary")
	var header: Dictionary = JSON.parse_string(lines[0])
	assert(header.type == "header" and header.scenario == "five_line")
	assert(header.guide_mm.size() == 5, "five pads in the guide")
	var first: Dictionary = JSON.parse_string(lines[1])
	assert(first.e == "d" and absf(first.x - 500.0 * header.mm_per_px) < 0.2, "positions are in mm")
	var summary: Dictionary = JSON.parse_string(lines[11])
	assert(summary.type == "summary" and summary.contacts == 5 and summary.max_simultaneous == 5)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(TouchLab.folder)
	print("PASS: touch lab recording")
	quit()


