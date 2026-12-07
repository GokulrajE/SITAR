extends SceneTree
## Turn the board (M5): range right and left (held 1 s), aim targets within the range,
## a lift redone, results and files. The board is simulated as three touch contacts that
## rotate round their centre.
## Run:  godot --headless --path . --script tests/test_turn_board.gd
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")
const Logic = preload("res://assessments/scripts/reach_logic.gd")
const SCENE := "res://assessments/scenes/turn_board.tscn"

## Leg patterns (mm): different enough for the library to tell them apart.
const LEGS := {
	"cup": [Vector2(0, 0), Vector2(30, 0), Vector2(0, 40)],
	"cone": [Vector2(0, 0), Vector2(50, 0), Vector2(15, 45)],
	"square": [Vector2(0, 0), Vector2(60, 0), Vector2(10, 25)],
}

var session: Node
var next_index := 100
var down := {}
var spot := {}
var passed := 0
const SECTIONS := 1
var angle := 0.0                # the simulated board's turn now (deg)
var centre := Vector2.ZERO


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	Store.root = "user://test_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	session = root.get_node("Session")
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	load("res://games/pegboard/scripts/peg_library.gd").persist = false
	Patients.create_patient("P005", {"affected_arm": "left", "consent": "yes"})
	await test_run()
	Store.wipe()
	if passed == SECTIONS: print("PASS: all turn the board tests")
	else: print("FAIL: only %d of %d sections finished" % [passed, SECTIONS])
	quit(0 if passed == SECTIONS else 1)


func ev_touch(scene: Node, index: int, mm: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = Table.to_px(mm)
	e.pressed = pressed
	scene._input(e)


func ev_drag(scene: Node, index: int, mm: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = Table.to_px(mm)
	scene._input(e)


func legs_at(object: String, centre: Vector2) -> Array:
	var pts: Array = LEGS[object]
	var mid: Vector2 = (pts[0] + pts[1] + pts[2]) / 3.0
	return pts.map(func(p): return centre + p - mid)


## A board stands on the glass at `centre` (mm): its three legs come down.
func put(scene: Node, object: String, centre: Vector2) -> void:
	var ids := []
	for p in legs_at(object, centre):
		next_index += 1
		ev_touch(scene, next_index, p, true)
		ids.append(next_index)
	down[object] = ids


func lift(scene: Node, object: String) -> void:
	for i in down.get(object, []): ev_touch(scene, i, Vector2.ZERO, false)
	down.erase(object)


func slide(scene: Node, object: String, centre: Vector2) -> void:
	var pts := legs_at(object, centre)
	for j in 3: ev_drag(scene, down[object][j], pts[j])


func record_boards(scene: Node) -> void:
	var k := Table.mm_per_px()
	var origin := Vector2(100, 100)
	for object in LEGS:
		var px: Array[Vector2] = []
		for p in LEGS[object]: px.append((origin + p) / k)
		var r: Dictionary = scene.lib.record(object, px, k)
		assert(r.has("slot"), "recorded %s: %s" % [object, r])
		origin.x += 120


func open() -> Node:
	change_scene_to_file(SCENE)
	for i in 3: await process_frame
	var scene = current_scene
	scene.set_process(false)
	return scene


## Turns the standing cup board to `to` degrees (+ = clockwise), 4 degrees a frame.
func turn_to(scene: Node, to: float) -> void:
	while absf(to - angle) > 0.01:
		angle += clampf(to - angle, -4.0, 4.0)
		var pts: Array = LEGS["cup"]
		var mid: Vector2 = (pts[0] + pts[1] + pts[2]) / 3.0
		for j in 3:
			ev_drag(scene, down["cup"][j], centre + (pts[j] - mid).rotated(deg_to_rad(angle)))
		wait(scene, 0.05)


## One turn: wait for the cue, turn to `to`, hold 1.1 s, then back to the start.
func one_turn(scene: Node, to: float) -> Dictionary:
	wait(scene, 0.7)
	assert(scene.phase == "go", "back at the start and still: go (%s)" % scene.phase)
	turn_to(scene, to)
	wait(scene, 1.1)
	assert(scene.phase == "pause", "held 1 s: done")
	var t: Dictionary = scene.tries.back()
	turn_to(scene, 0.0)
	wait(scene, 1.5)
	return t


func test_run() -> void:
	session.start("P005")
	session.check_in = {"arm": "left", "touch_mode": "board"}
	session.save_assessment("reach_map", {"home_x_mm": 460.0, "home_y_mm": 430.0}, ["home_x_mm", "home_y_mm"], [], ["n"])
	var scene = await open()
	record_boards(scene)
	scene._build_intro()
	scene._build_touch_mode()
	scene.save_check_in()
	await process_frame
	wait(scene, 0.05)
	assert(scene._start_btn.disabled, "no board on the circle yet")
	centre = scene.spot_mm()
	put(scene, "cup", centre)
	wait(scene, 0.4)
	assert(not scene._start_btn.disabled and scene.board_on_spot() != "")
	scene.start()
	await process_frame
	assert(scene.current.practice and scene.current.dir == "cw")
	var p := one_turn(scene, 50.0)
	assert(p.practice and absf(p.held_deg - 50.0) < 2.5, "held angle %s" % p.held_deg)
	one_turn(scene, 60.0)
	var l := one_turn(scene, -45.0)
	assert(l.dir == "ccw" and absf(l.held_deg + 45.0) < 2.5 and l.reaction_ms != null)
	one_turn(scene, 70.0)
	one_turn(scene, -40.0)
	assert(absf(scene.best_range("cw") - 70.0) < 2.5 and absf(scene.best_range("ccw") - 45.0) < 2.5)
	# Aim: only targets inside 80% of the range (right 56, left 36): +20, +40, -20.
	assert(scene.aim_targets() == [20.0, 40.0, -20.0], "%s" % [scene.aim_targets()])
	var a := one_turn(scene, 23.0)
	assert(a.part == "aim" and a.within and absf(a.error_deg - 3.0) < 2.5)
	var b := one_turn(scene, 32.0)
	assert(not b.within and b.error_deg < -5.0)
	# A lift during a turn: keep the board on the glass; done again.
	wait(scene, 0.7)
	assert(scene.phase == "go" and scene.current.target == -20.0)
	lift(scene, "cup")
	wait(scene, 0.5)
	assert(scene.tries.back().end == "lifted" and not scene.tries.back().valid)
	scene._update_prompt()
	assert(scene._prompt.text.begins_with("Keep the board on the glass"))
	angle = 0.0
	put(scene, "cup", centre)
	wait(scene, 1.5)
	one_turn(scene, -18.0)
	assert(scene.phase == "last_check")
	scene.finish()
	var rec: Dictionary = scene.record
	assert(absf(rec.total_range_deg - 115.0) < 5.0 and rec.aim_tries == 3 and rec.within == 2 and rec.lifts == 1, "%s" % [rec])
	assert(rec.not_yet == [-40.0, 60.0, -60.0])
	scene.save_results()
	var saved := Patients.last_assessment("P005", "turn_board")
	assert(absf(float(saved.cw_range_deg) - 70.0) < 2.5 and int(saved.within) == 2 and saved.board_object == "cup")
	var rows := Store.read_csv(scene.saved_path.get_base_dir().path_join("tries").path_join(saved.file))
	assert(Store.exists(Patients.folder("P005").path_join("rawdata").path_join(saved.raw_file)), "raw data of the assessment")
	assert(rows.size() == scene.tries.size())
	session.end()
	print("PASS: turn the board (range each way, aim inside the range, lift redone, results, files)")
	passed += 1


## Time passes in 50 ms frames, as on the table (the tracker needs several frames).
func wait(scene: Node, secs: float) -> void:
	var left := secs
	while left > 0.0001:
		var step := minf(0.05, left)
		scene._process(step)
		left -= step
