extends SceneTree
## Pick and place (M4): the board on the start spot once, the hand on the white circle, the
## board carried from target to target, raw leg times, the hand's times, distances, false
## starts, no sliding, another board ignored, results, taps and files.
## Boards are simulated as three touch contacts in their recorded leg pattern.
## Run:  godot --headless --path . --script tests/test_pick_place.gd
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
var at_ := {}                   # object -> where it stands (mm)
var passed := 0
const SECTIONS := 3


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	Store.root = "user://test_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	session = root.get_node("Session")
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	load("res://games/pegboard/scripts/peg_library.gd").persist = false
	Patients.create_patient("P004", {"affected_arm": "right", "seat_distance_cm": 15, "consent": "yes"})
	test_logic()
	await test_run()
	await test_kept_next_time()
	Store.wipe()
	if passed == SECTIONS: print("PASS: all pick and place tests")
	else: print("FAIL: only %d of %d sections finished" % [passed, SECTIONS])
	quit(0 if passed == SECTIONS else 1)


func test_logic() -> void:
	assert(PL.keys().size() == 9 and PL.keys()[0] == PL.START and PL.keys()[1] == PL.PRACTICE)
	# One target in each of the 7 directions, all at 70%, in the reach check's order.
	assert(PL.TARGETS.map(func(k): return PL.deg_of(k)) == Logic.ORDER)
	assert(PL.TARGETS.all(func(k): return is_equal_approx(PL.share_of(k), 0.7)))
	var d := PL.from_reach({90.0: 400.0, 120.0: 300.0, 30.0: 200.0, 150.0: 0.0, 60.0: 400.0})
	assert(d[PL.START] == 160.0 and d["90_70"] == 280.0 and d["120_70"] == 210.0 and d["30_70"] == 140.0 and d["150_70"] == null)
	assert(PL.fit(105.0, 400.0) == 110.0, "clear of the white circle")
	assert(PL.fit(300.0, 400.0) == 300.0 and PL.fit(380.0, 400.0) == null, "the whole board on the screen")
	print("PASS: pick and place logic (7 directions at 70%, clearance, on screen)")
	passed += 1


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
	at_[object] = centre


func lift(scene: Node, object: String) -> void:
	for i in down.get(object, []): ev_touch(scene, i, Vector2.ZERO, false)
	down.erase(object)


func slide(scene: Node, object: String, centre: Vector2) -> void:
	var pts := legs_at(object, centre)
	for j in 3: ev_drag(scene, down[object][j], pts[j])
	at_[object] = centre


## The patient's finger on the white circle (returns its contact).
func hand_down(scene: Node) -> int:
	next_index += 1
	ev_touch(scene, next_index, scene.home_mm + Vector2(4, 2), true)
	return next_index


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


## The finger rests on the white circle until the target lights up; returns the finger.
func until_cue(scene: Node) -> int:
	var f := hand_down(scene)
	wait(scene, 0.4)
	assert(scene.phase == "ready", "resting: get ready (%s)" % scene.phase)
	wait(scene, scene._fore / 1000.0 + 0.06)
	assert(scene.phase == "go", "the target lights up after the wait")
	return f


## One plain try: start after `rt` s, reach for `reach` s, carry for `carry` s, place it
## `off` mm from the target, back on the white circle `back` s later.
func plain_try(scene: Node, object: String, rt := 0.3, reach := 0.4, carry := 0.5, off := Vector2.ZERO, back := 0.6) -> Dictionary:
	var f := until_cue(scene)
	wait(scene, rt)
	ev_touch(scene, f, scene.home_mm, false)
	wait(scene, reach)
	lift(scene, object)
	wait(scene, carry)
	put(scene, object, scene.target_mm(scene.current.key) + off)
	wait(scene, 0.5)
	assert(scene.phase == "back", "placed: now back to the white circle (%s)" % scene.phase)
	wait(scene, back - 0.5)
	var f2 := hand_down(scene)
	wait(scene, 0.1)
	assert(scene.phase == "pause", "back on the white circle: done")
	var t: Dictionary = scene.tries.back()
	ev_touch(scene, f2, scene.home_mm, false)
	wait(scene, 1.0)
	return t


func test_run() -> void:
	session.start("P004")
	session.check_in = {"arm": "right", "touch_mode": "finger"}
	var row := {"home_x_mm": 460.0, "home_y_mm": 430.0}
	for deg in Logic.DIRECTIONS: row["arm_only_%d" % int(deg)] = 400.0
	session.save_assessment("reach_map", row, row.keys(), [], ["n"])
	var scene = await open()
	assert(scene.plan.get("blocked", "") == scene.BOARDS_TEXT, "no board recorded: blocked")
	record_boards(scene)
	scene._build_intro()
	assert(not scene.plan.has("blocked"))
	assert(scene.dist_of(PL.START) == 160.0 and scene.dist_of("90_70") == 280.0 and scene.dist_of("0_70") == 280.0)
	assert(scene.home_mm.is_equal_approx(Logic.fixed_home(scene.screen_mm())), "the home spot is fixed in the middle")
	assert(scene.targets() == PL.TARGETS, "every target fits")
	# Finger or hand: the touch mode is for the hand that rests on the white circle.
	scene._build_touch_mode()
	assert(scene.phase == "touch_mode")
	scene.choose_touch_mode("finger")
	assert(scene.phase == "check_in" and scene.touch_mode == "finger")
	scene.save_check_in()
	assert(scene.phase == "setup")
	await process_frame
	wait(scene, 0.01)
	assert(scene._start_btn.disabled, "Start waits for a board on the marked spot")
	# The cone stands on the start spot; the cup stands elsewhere on the glass and is ignored.
	var b_obj := "cone"
	put(scene, b_obj, scene.target_mm(PL.START) + Vector2(6, -4))
	put(scene, "cup", scene.home_mm + Vector2(-330, 60))
	wait(scene, 0.4)
	assert(not scene._start_btn.disabled and scene._board_on_start() != "", "a board on the spot: Start")
	scene.start()
	await process_frame
	assert(scene.current.practice and scene.current.key == PL.PRACTICE and scene.phase == "home")
	assert(scene.object_of(scene.board) == b_obj)
	scene._update_prompt()
	assert(scene._prompt.text == "Rest your finger on the white circle")
	# A false start: lifting during the wait sends the hand back, quietly.
	var f := hand_down(scene)
	wait(scene, 0.4)
	assert(scene.phase == "ready")
	ev_touch(scene, f, scene.home_mm, false)
	assert(scene.phase == "home" and scene._false_starts == 1)
	# Practice: the other board moved about does nothing; then the cone, timed.
	f = until_cue(scene)
	var cue_at: float = scene._cue_at
	lift(scene, "cup")
	wait(scene, 0.3)
	put(scene, "cup", scene.target_mm(scene.current.key))
	wait(scene, 0.3)
	assert(scene.phase == "go", "another board is not the test's board")
	lift(scene, "cup")
	wait(scene, 0.2)
	ev_touch(scene, f, scene.home_mm, false)
	var left_at: float = scene.clock_ms
	wait(scene, 0.4)
	var from: Vector2 = at_[b_obj]
	lift(scene, b_obj)
	var lifted_at: float = scene.clock_ms
	wait(scene, 0.5)
	put(scene, b_obj, scene.target_mm(scene.current.key) + Vector2(5, 0))
	var down_at: float = scene.clock_ms
	wait(scene, 0.5)
	assert(scene.phase == "back", scene.phase)
	scene._update_prompt()
	assert(scene._prompt.text == "Now back to the white circle")
	assert(scene._home_since < 0.0, "board down: the white circle calls the hand back")
	wait(scene, 0.2)
	var f2 := hand_down(scene)
	var home_at: float = scene.clock_ms
	wait(scene, 0.1)
	var p: Dictionary = scene.tries.back()
	assert(scene.phase == "pause" and p.practice and p.valid and p.on_target, "%s" % [p])
	assert(absf(p.reaction_ms - (left_at - cue_at)) < 25.0, "start: %s" % p.reaction_ms)
	assert(absf(p.reach_ms - (lifted_at - left_at)) < 25.0, "reach and pick up: %s" % p.reach_ms)
	assert(absf(p.carry_ms - (down_at - lifted_at)) < 25.0, "carry from the raw legs: %s" % p.carry_ms)
	assert(absf(p.back_ms - (home_at - down_at)) < 25.0, "back to the circle: %s" % p.back_ms)
	assert(absf(p.total_ms - (home_at - cue_at)) < 25.0 and absf(p.error_mm - 5.0) < 0.5 and p.legs_ms < 5.0)
	assert(absf(p.reach_dist_mm - scene.home_mm.distance_to(from)) < 2.0, "home to the board")
	assert(absf(p.carry_dist_mm - from.distance_to(scene.target_mm(PL.PRACTICE) + Vector2(5, 0))) < 2.0, "the board's way")
	ev_touch(scene, f2, scene.home_mm, false)
	wait(scene, 1.0)
	# The next try starts where the board now stands.
	assert(scene.phase == "home" and scene.current.key == PL.TARGETS[0])
	# No sliding: the board moves without being lifted -> done again later.
	f = until_cue(scene)
	var key: String = scene.current.key
	ev_touch(scene, f, scene.home_mm, false)
	slide(scene, b_obj, at_[b_obj] + Vector2(0, -40))
	wait(scene, 0.1)
	var s: Dictionary = scene.tries.back()
	assert(not s.valid and s.end == "slid" and scene.queue.back().key == key, "a slide is redone later")
	scene._update_prompt()
	assert(scene._prompt.text.contains("lift"))
	wait(scene, 1.5)
	# A placement off centre, then the rest.
	var miss := plain_try(scene, b_obj, 0.3, 0.4, 0.6, Vector2(0, -30))
	assert(miss.valid and not miss.on_target and absf(miss.error_mm - 30.0) < 0.5)
	var guard := 0
	while scene.phase != "last_check" and guard < 12:
		plain_try(scene, b_obj)
		guard += 1
	assert(scene.phase == "last_check")
	scene.finish()
	var rec: Dictionary = scene.record
	assert(rec.placed == 7 and rec.on_target == 6 and rec.slides == 1 and rec.false_starts == 1, "%s" % [rec])
	assert(absf(rec.carry_median_ms - 500.0) < 25.0 and absf(rec.reach_median_ms - 400.0) < 25.0)
	assert(rec.targets.all(func(x): return x.change == ""), "the first time: nothing to compare")
	# A tap on a target: its details; again: closed.
	var t0: Dictionary = rec.targets[0]
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = scene._map_xf() * scene._px(Vector2(t0.x_mm, t0.y_mm))
	scene._results_tap(tap)
	assert(scene._picked == t0.key)
	scene._results_tap(tap)
	assert(scene._picked == "")
	scene.save_results()
	var saved := Patients.last_assessment("P004", "pick_place")
	assert(int(saved.placed) == 7 and float(saved["dist_" + PL.START]) == 160.0 and saved.board_object == b_obj)
	assert(saved.layout == PL.LAYOUT, "the layout is saved with the result")
	assert(str(saved.get("place_" + PL.TARGETS[0], "")) != "" and str(saved.get("reach_median_ms", "")) != "")
	var rows := Store.read_csv(scene.saved_path.get_base_dir().path_join("tries").path_join(saved.file))
	assert(Store.exists(Patients.folder("P004").path_join("rawdata").path_join(saved.raw_file)), "raw data of the assessment")
	assert(rows.size() == scene.tries.size() and str(rows[0].reach_dist_mm) != "")
	session.end()
	print("PASS: pick and place run (start spot, hand on home, chained targets, times, distances, no sliding, results, files)")
	passed += 1


func test_kept_next_time() -> void:
	session.start("P004")
	var scene = await open()
	assert(scene.plan.source.begins_with("pick and place"), "the same spots next time")
	# A result of the older 5-spot layout (no "layout"): neither copied nor compared.
	var old := {"kind": "pick_place", "saved": "2099-01-01T10:00:00", "dist_90_45": "180", "place_median_ms": "1500"}
	Patients.add_assessment("P004", "pick_place", old.keys(), old)
	scene = await open()
	assert(scene.plan.source.begins_with("reach map") and scene._previous().is_empty(), "older layout: set again from the reach check")
	session.end()
	print("PASS: pick and place keeps the same spots; an older layout starts again")
	passed += 1


## Time passes in 50 ms frames, as on the table (the tracker needs several frames).
func wait(scene: Node, secs: float) -> void:
	var left := secs
	while left > 0.0001:
		var step := minf(0.05, left)
		scene._process(step)
		left -= step
