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
var folder := ""
const SECTIONS := 1
var angle := 0.0                # the simulated board's turn now (deg)
var centre := Vector2.ZERO


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() > 0 else OS.get_user_data_dir() + "/shots"
	Store.root = "user://capture_sitar_data"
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


func shot(name_: String) -> void:
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder + "/" + name_ + ".png")
	print("SAVED ", name_)


func test_run() -> void:
	session.start("P005")
	session.check_in = {"arm": "left", "touch_mode": "board"}
	session.save_assessment("reach_map", {"home_x_mm": 460.0, "home_y_mm": 430.0}, ["home_x_mm", "home_y_mm"], [], ["n"])
	var scene = await open()
	record_boards(scene)
	scene._build_intro()
	scene._build_touch_mode()
	scene.save_check_in()
	centre = scene.spot_mm()
	put(scene, "cup", centre)
	wait(scene, 0.4)
	scene.start()
	await process_frame
	wait(scene, 0.7)
	wait(scene, 0.1)
	await shot("b1_turn_cue")
	turn_to(scene, 38.0)
	wait(scene, 0.6)
	await shot("b2_turning_hold")
	wait(scene, 0.6)
	turn_to(scene, 0.0)
	wait(scene, 1.5)
	for to in [60.0, -45.0, 70.0, -40.0]: one_turn(scene, to)
	wait(scene, 0.7)
	turn_to(scene, 14.0)
	wait(scene, 0.1)
	await shot("b3_aim")
	turn_to(scene, 21.0)
	wait(scene, 1.1)
	turn_to(scene, 0.0)
	wait(scene, 1.5)
	one_turn(scene, 33.0)
	one_turn(scene, -18.0)
	scene.finish()
	await create_timer(1.2).timeout
	await shot("b4_results")
	session.end()
	passed += 1


## Time passes in 50 ms frames, as on the table (the tracker needs several frames).
func wait(scene: Node, secs: float) -> void:
	var left := secs
	while left > 0.0001:
		var step := minf(0.05, left)
		scene._process(step)
		left -= step
