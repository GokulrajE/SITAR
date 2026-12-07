extends SceneTree
## Pick and place (M4): one recorded board on its spot, plain targets, the placements and
## the results.
## Boards are simulated as three touch contacts in their recorded leg pattern.
## Screenshots: godot --path . --script tests/capture_pick_place.gd -- <folder>
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")
const Logic = preload("res://assessments/scripts/reach_logic.gd")
const PL = preload("res://assessments/scripts/pick_place_logic.gd")
const SCENE := "res://assessments/scenes/pick_place.tscn"

## Leg patterns (mm): different enough for the library to tell them apart.
const LEGS := {
	"cup": [Vector2(0, 0), Vector2(30, 0), Vector2(0, 40)],
	"cone": [Vector2(0, 0), Vector2(50, 0), Vector2(15, 45)],
	"square": [Vector2(0, 0), Vector2(60, 0), Vector2(10, 25)],
}

var session: Node
var next_index := 100
var down := {}                  # object -> its contact indices on the glass
var spot := {}                  # object -> its parking spot (mm)
var passed := 0
const SECTIONS := 3


var folder := ""


func _initialize() -> void:
	call_deferred("run")


func shot(name_: String) -> void:
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder + "/" + name_ + ".png")
	print("SAVED ", name_)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() > 0 else OS.get_user_data_dir() + "/shots"
	Store.root = "user://capture_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	session = root.get_node("Session")
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	load("res://games/pegboard/scripts/peg_library.gd").persist = false
	Patients.create_patient("P004", {"affected_arm": "right", "consent": "yes"})
	session.start("P004")
	session.check_in = {"arm": "right", "touch_mode": "board"}
	var row := {"home_x_mm": 460.0, "home_y_mm": 440.0}
	var reach := {0.0: 280.0, 30.0: 320.0, 60.0: 420.0, 90.0: 440.0, 120.0: 400.0, 150.0: 300.0, 180.0: 200.0}
	for deg in Logic.DIRECTIONS: row["arm_only_%d" % int(deg)] = reach[deg]
	session.save_assessment("reach_map", row, row.keys(), [], ["n"])
	var scene = await open()
	record_boards(scene)
	scene._build_intro()
	scene._build_touch_mode()
	scene.save_check_in()
	var object := "cone"
	spot[object] = PL.spot(scene.home_mm)
	put(scene, object, spot[object])
	wait(scene, 0.4)
	await shot("p1_setup")
	scene.start()
	await process_frame
	wait(scene, 0.6)
	await shot("p2_parking_ready")
	wait(scene, 0.6)
	wait(scene, 0.15)
	await shot("p3_cue")
	var n := 0
	while scene.phase != "last_check" and n < 12:
		n += 1
		if scene.phase != "go": until_cue(scene)
		wait(scene, 0.4)
		lift(scene, object)
		wait(scene, 0.5 + 0.05 * (n % 4))
		put(scene, object, scene.target_mm(scene.current.key) + Vector2(4 * (n % 5) - 8, 9 * (n % 3) - 9))
		wait(scene, 0.4)
		if n == 3:
			wait(scene, 0.15)
			await shot("p4_placed")
		lift(scene, object)
		wait(scene, 0.5)
		put(scene, object, spot[object])
		wait(scene, 0.4)
		wait(scene, 1.0)
	scene.finish()
	await create_timer(1.2).timeout
	await shot("p5_results")
	session.end()
	Store.wipe()
	quit()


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


## Waits for the cue: all three parked and still for 1 s.
func until_cue(scene: Node) -> void:
	wait(scene, 0.1)
	wait(scene, 1.0)
	assert(scene.phase == "go", "parked and still: the target lights up (%s)" % scene.phase)


## One plain try: lift the shown board, carry it for `carry` s, place it `off` mm from the
## target, then put it back in its spot.
func plain_try(scene: Node, carry := 0.5, off := Vector2.ZERO) -> Dictionary:
	until_cue(scene)
	var object: String = scene.object_of(scene.current.board)
	wait(scene, 0.4)
	lift(scene, object)
	wait(scene, carry - 0.05)
	wait(scene, 0.05)
	put(scene, object, scene.target_mm(scene.current.key) + off)
	wait(scene, 0.4)
	assert(scene.phase == "pause", "placed on the target")
	var t: Dictionary = scene.tries.back()
	lift(scene, object)
	wait(scene, 0.5)
	put(scene, object, spot[object])
	wait(scene, 0.4)
	wait(scene, 1.0)
	return t


## Time passes in 50 ms frames, as on the table (the tracker needs several frames).
func wait(scene: Node, secs: float) -> void:
	var left := secs
	while left > 0.0001:
		var step := minf(0.05, left)
		scene._process(step)
		left -= step
