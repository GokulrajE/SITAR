extends SceneTree
## Screenshots of the start screen, therapist mode, the reach check and the
## launcher's locked state, using a throw-away data folder. Run windowed:
##   godot --path . --script tests/capture_assessment.gd -- <folder>
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Table = preload("res://scripts/core/table.gd")
const Logic = preload("res://assessments/scripts/reach_logic.gd")

var folder := ""


func _initialize() -> void:
	call_deferred("run")


func shot(name_: String, wait := 0.6) -> void:
	await create_timer(wait).timeout
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder + "/" + name_ + ".png")
	print("SAVED ", name_)


func open(path: String) -> Node:
	change_scene_to_file(path)
	for i in 3: await process_frame
	return current_scene


func run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() > 0 else OS.get_user_data_dir() + "/shots"
	Store.root = "user://capture_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	var session: Node = root.get_node("Session")
	var home = await open("res://scenes/ui/launcher.tscn")
	await shot("a1_no_patients")
	Patients.create_patient("P001", {"affected_arm": "left", "seat_distance_cm": 15, "sex": "female", "consent": "yes"})
	Patients.create_patient("P002", {"affected_arm": "right", "seat_distance_cm": 18, "sex": "male", "consent": "yes"})
	Patients.create_patient("P003", {"affected_arm": "left", "seat_distance_cm": 16, "sex": "male", "consent": "yes"})
	var old := Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) - 8 * 86400)
	Store.write_csv(Patients.assessment_file("P002", "reach_map"), ["saved", "kind", "reach_area_cm2", "directions_done"], [{"saved": old, "kind": "reach_map", "reach_area_cm2": 1180, "directions_done": 9}])
	var now := Store.now_iso()
	Store.write_csv(Patients.assessment_file("P003", "reach_map"), ["saved", "kind"], [{"saved": now, "kind": "reach_map"}])
	home.show_state("patients")
	await shot("a2_home", 0.8)
	home.show_state("therapist")
	await shot("a3_therapist")
	home.start_new()
	for k in "MRN-2041": UiKit._type(home.id_field, k)
	await shot("a4_register_id")
	home.confirm_id()
	await shot("a5_register_details")
	# The patient's menu: closed games for P001, "due" for P002
	session.start("P001")
	home.show_state("menu")
	await shot("b1_menu_new", 0.8)
	session.start("P002")
	home.show_state("menu")
	await shot("b2_menu_due", 0.8)
	await open("res://scenes/ui/assessments.tscn")
	await shot("b3_assessments", 0.8)
	await open("res://scenes/ui/choose_game.tscn")
	await shot("b4_choose_game", 1.0)
	session.start("P001")
	# Reach check
	var rm = await open("res://assessments/scenes/reach_map.tscn")
	await shot("c1_reach_intro")
	rm._build_touch_mode()
	await shot("c1_reach_touch_mode")
	rm.choose_touch_mode("finger")
	await shot("c1_reach_check_in")
	rm.save_check_in()
	await shot("c2_reach_setup")
	rm.start()
	await shot("c3_reach_practice_hint", 1.1)
	# A finger down beside the white circle: arrows lead it there.
	var missed := InputEventScreenTouch.new()
	missed.index = 30
	missed.position = Table.to_px(rm.home_mm + Vector2(170, -90))
	missed.pressed = true
	rm._input(missed)
	await shot("c3m_reach_missed_home", 0.7)
	missed.pressed = false
	rm._input(missed)
	var e := InputEventScreenTouch.new()
	e.index = 7
	e.position = Table.to_px(rm.home_mm)
	e.pressed = true
	rm._input(e)
	rm._process(0.35)
	rm.set_process(false)
	rm._process(0.25)
	rm.queue_redraw()
	await shot("c3a_reach_sweep", 0.02)
	rm.set_process(true)
	e.pressed = false
	rm._input(e)
	var tap := InputEventScreenTouch.new()
	tap.index = 8
	tap.position = Table.to_px(rm.home_mm + Logic.direction(90) * 240.0)
	tap.pressed = true
	rm._input(tap)
	rm._process(0.55)
	await shot("c4_reach_hold", 0.05)
	# Finish the practice try, then one scored touch: its number and the way back.
	rm._process(0.5)
	tap.pressed = false
	rm._input(tap)
	rm._process(1.5)
	var home_touch := InputEventScreenTouch.new()
	home_touch.index = 9
	home_touch.position = Table.to_px(rm.home_mm)
	home_touch.pressed = true
	rm._input(home_touch)
	rm._process(0.35)
	home_touch.pressed = false
	rm._input(home_touch)
	var touch2 := InputEventScreenTouch.new()
	touch2.index = 10
	touch2.position = Table.to_px(rm.home_mm + Logic.direction(rm.current.deg) * 230.0)
	touch2.pressed = true
	rm._input(touch2)
	rm._process(1.05)
	touch2.pressed = false
	rm._input(touch2)
	rm._process(0.3)
	await shot("c4b_reach_feedback", 0.05)
	rm.toggle_tools()
	await shot("c4c_reach_tools", 0.8)
	rm.toggle_tools()
	# A touch outside the beam: no wrong try, the beam glows to show where to touch.
	rm._process(1.5)
	home_touch.index = 11
	home_touch.pressed = true
	rm._input(home_touch)
	rm._process(0.35)
	home_touch.pressed = false
	rm._input(home_touch)
	rm._process(0.7)
	var stray := InputEventScreenTouch.new()
	stray.index = 12
	stray.position = Table.to_px(rm.home_mm + Logic.direction(rm.current.deg + 25.0) * 230.0)
	stray.pressed = true
	rm._input(stray)
	await shot("c4d_reach_outside_a", 0.5)
	await shot("c4e_reach_outside_b", 0.45)
	stray.pressed = false
	rm._input(stray)
	# The therapist removes the last touch: it shrinks away, and the line says it is redone.
	rm.mark_last_invalid()
	await shot("c4f_reach_removed", 0.35)
	# Hand mode: the hand's centre on the beam, the bigger hold circle around it.
	rm.touch_mode = "whole hand"
	var centre: Vector2 = rm.home_mm + Logic.direction(rm.current.deg) * 230.0
	var side := Logic.direction(rm.current.deg + 90.0)
	for k in 3:
		var hand := InputEventScreenTouch.new()
		hand.index = 20 + k
		hand.position = Table.to_px(centre + side * (k - 1) * 45.0)
		hand.pressed = true
		rm._input(hand)
	await shot("c4i_reach_hand_hold", 0.45)
	for k in 3:
		var up := InputEventScreenTouch.new()
		up.index = 20 + k
		up.position = Table.to_px(centre)
		rm._input(up)
	rm.touch_mode = "finger"
	# Finish with made-up tries so the results screen has a shape.
	var reach := {0.0: 210, 30.0: 280, 60.0: 325, 90.0: 340, 120.0: 300, 150.0: 220, 180.0: 150}
	rm.tries.clear()
	for deg in Logic.DIRECTIONS:
		for t in rm.TRIES:
			var far: Vector2 = rm.home_mm + Logic.direction(deg) * (reach[deg] - t * 10)
			rm.tries.append({"deg": deg, "practice": false, "valid": true, "try": t + 1, "leaned": deg == 90.0 and t == 0,
				"reach_mm": reach[deg] - t * 10 + (60 if deg == 90.0 and t == 0 else 0), "at_screen_edge": false, "far_mm": [far.x, far.y]})
	rm._ask_last()
	await shot("c4g_reach_last_card", 0.8)
	rm.last_leaned()
	await shot("c4h_reach_last_leaned", 0.4)
	rm.finish()
	await shot("c5_reach_results")
	var grid = await open("res://device_tools/scenes/mm_grid.tscn")
	var a := InputEventScreenTouch.new()
	a.index = 1
	a.position = Vector2(700, 600)
	a.pressed = true
	grid._input(a)
	var b := InputEventScreenTouch.new()
	b.index = 2
	b.position = Vector2(1100, 450)
	b.pressed = true
	grid._input(b)
	await shot("d1_mm_grid")
	session.end()
	Store.wipe()
	quit()
