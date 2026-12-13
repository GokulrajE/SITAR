extends SceneTree
## Home (patient tiles, register, menu, therapist mode by long press, back buttons),
## Assessments and Choose game: how a patient moves between them. Own data folder, wiped.
## Run:  godot --headless --path . --script tests/test_home.gd
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const HOME := "res://scenes/ui/launcher.tscn"

var passed := 0
const SECTIONS := 3


func _initialize() -> void:
	call_deferred("run")


func settle() -> void:
	for i in 3: await process_frame


func pick(row: HBoxContainer, text: String) -> void:
	for b in row.get_children():
		if b is Button: b.button_pressed = b.text == text


func run() -> void:
	Store.root = "user://test_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	await test_register_and_login()
	await test_menu_and_scenes()
	await test_tools()
	var session: Node = root.get_node("Session")
	if session.recording(): session.end()
	Store.wipe()
	if passed == SECTIONS: print("PASS: all home tests")
	else: print("FAIL: only %d of %d sections finished" % [passed, SECTIONS])
	quit(0 if passed == SECTIONS else 1)


## Holds a finger on the logo for `seconds`.
## A finger down and up on the current screen.
func touch_at(point: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 7
		e.position = point
		e.pressed = down
		current_scene._input(e)


func hold_logo(home: Node, seconds: float) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 5
	e.position = Vector2(60, 48)
	e.pressed = true
	home._watch_hold(e)
	home._process(seconds)
	e.pressed = false
	home._watch_hold(e)


func test_register_and_login() -> void:
	var session: Node = root.get_node("Session")
	assert(ProjectSettings.get_setting("application/run/main_scene") == HOME, "Home is the start scene")
	assert(not Store.default_root().contains("OneDrive"), "data stays in the local Documents folder")
	change_scene_to_file(HOME)
	await settle()
	var home = current_scene
	assert(home.state == "patients" and not home._back.visible, "the tiles are the root: no back button")
	assert(Store.exists("device.csv"), "device.csv written on start")
	# Register from Home (sign up), step 1: the ID is typed on the on-screen keyboard.
	home.start_new()
	assert(home.state == "new_id" and home._back.visible)
	home.confirm_id()
	assert(home.state == "new_id" and home._id_hint.text != "", "no ID: stays on step 1")
	for k in "P0 1":
		if k != " ": UiKit._type(home.id_field, k)
	UiKit._type(home.id_field, "BACK")
	UiKit._type(home.id_field, "0")
	UiKit._type(home.id_field, "1")
	assert(home.id_field.text == "P001")
	home.id_field.text = "p-x y"
	home.id_field.text_changed.emit(home.id_field.text)
	assert(home.id_field.text == "P-X Y" and home._id_hint.text.contains("letters"), "capitals, and a hint for a space")
	home.id_field.text = "p001"
	home.id_field.text_changed.emit(home.id_field.text)
	home.confirm_id()
	# Step 2: affected side and gender must be chosen; the end date cannot be before the start.
	assert(home.state == "form" and home._new_id == "P001")
	home.save_form()
	assert(home.state == "form" and Patients.patients().is_empty(), "missing fields are asked for")
	pick(home._form.affected_arm, "Right")
	pick(home._form.gender, "Female")
	home._form.therapy_start.set_meta("date", {"year": 2026, "month": 12, "day": 10})
	home._form.therapy_end.set_meta("date", {"year": 2026, "month": 12, "day": 1})
	home.save_form()
	assert(home.state == "form" and Patients.patients().is_empty(), "end before start is refused")
	home._form.therapy_end.set_meta("date", {"year": 2027, "month": 1, "day": 7})
	home.save_form()
	assert(home.state == "patients" and Patients.patients().size() == 1, "back to the tiles after registering")
	var p := Patients.load_patient("P001")
	assert(p.affected_arm == "right" and p.gender == "female" and p.therapy_start == "2026-12-10" and p.therapy_end == "2027-01-07")
	assert(not p.has("arm_length_right_mm") and not p.has("name") and not p.has("consent"))
	# The same ID cannot be registered twice. Back from step 1 goes back without saving.
	home.start_new()
	home.id_field.text = "P001"
	home.id_field.text_changed.emit(home.id_field.text)
	home.confirm_id()
	assert(home.state == "new_id" and home._id_hint.text.contains("already registered"))
	home.go_back()
	assert(home.state == "patients" and Patients.patients().size() == 1)
	# The power button (patients screen only) asks first; Stay keeps SITAR open.
	assert(home._power.visible)
	home.ask_quit()
	assert(is_instance_valid(home._quit_layer) and home._quit_layer.find_children("*", "Button", true, false).size() == 2)
	home.cancel_quit()
	await process_frame
	assert(home._quit_layer == null)
	# A new patient taps their tile: the menu, with Assessments as the first step and the
	# thinking games open; Movement and Pegboard wait for the reach check.
	home.choose_patient("P001")
	await settle()
	assert(session.recording() and session.patient_code() == "P001")
	assert(current_scene == home and home.state == "menu", "no assessment yet: the menu")
	assert(not home._power.visible, "no power button while a patient is in")
	var cards: Array = home._page.find_children("*", "Button", true, false).filter(func(b): return b.custom_minimum_size == Vector2(880, 600)).slice(-2)
	assert(cards.size() == 2 and not cards[0].disabled and not cards[1].disabled, "Play games is open before the first reach check")
	home.open_games()
	await settle()
	var library = current_scene
	assert(library.gate() == "")
	for skill in ["Attention", "Memory", "Perception", "Numbers"]:
		var tile = library.get_node("%" + skill + "Tile")
		assert(tile.visible and not tile.disabled and tile.locked_note == "", skill + " is open without a reach check")
	for skill in ["Movement", "Pegboard"]:
		var tile = library.get_node("%" + skill + "Tile")
		assert(tile.visible and tile.disabled and tile.locked_note != "", skill + " waits for the reach check")
	library.show_group(1)
	assert(library.get_node("%Shelf").visible, "Memory's games open")
	library._back()
	library._back()
	await settle()
	assert(current_scene.scene_file_path == HOME and current_scene.state == "menu")
	current_scene.open_assessments()
	await settle()
	assert(current_scene.scene_file_path.ends_with("assessments.tscn"))
	print("PASS: register on Home, log in by tile, new patient: thinking games open, Movement and Pegboard wait")
	passed += 1


func test_menu_and_scenes() -> void:
	var session: Node = root.get_node("Session")
	# Assessments: Start opens the reach check, which comes back to Assessments.
	var assess = current_scene
	assess.start_reach()
	await settle()
	assert(current_scene.scene_file_path.ends_with("reach_map.tscn"))
	assert(session.return_scene.ends_with("assessments.tscn"))
	var rm = current_scene
	assert(rm._panel.find_children("*", "Button", true, false).any(func(b): return b.text.contains("back")), "the reach check has a back button")
	rm._leave()
	await settle()
	assert(current_scene.scene_file_path.ends_with("assessments.tscn"))
	# Back from Assessments: the patient's menu on Home.
	current_scene.go_back()
	await settle()
	var home = current_scene
	assert(home.state == "menu" and not home._back.visible, "the patient's menu goes back with Done only")
	var cards: Array
	# With an assessment, Play games opens Choose game with every skill.
	var now := Store.now_iso()
	Store.write_csv(Patients.assessment_file("P001", "reach_map"), ["saved", "kind"], [{"saved": now, "kind": "reach_map"}])
	home.show_state("menu")
	cards = home._page.find_children("*", "Button", true, false).filter(func(b): return b.custom_minimum_size == Vector2(880, 600)).slice(-2)
	assert(not cards[0].disabled)
	home.open_games()
	await settle()
	var library = current_scene
	assert(library.scene_file_path.ends_with("choose_game.tscn") and library.gate() == "")
	assert(library.get_node("%MovementTile").visible and not library.get_node("%MovementTile").disabled and library.get_node("%BackArrow").visible)
	assert(not library.has_node("%PatientButton"), "session buttons are on Home only")
	# Back arrow: from a skill's games to the skill cards, then to the menu on Home.
	library.show_group(0)
	library._back()
	assert(library.get_node("%Home").visible)
	library._back()
	await settle()
	assert(current_scene.scene_file_path == HOME and current_scene.state == "menu")
	# The menu's back ends the session: the tiles again.
	current_scene.go_back()
	assert(not session.recording() and current_scene.state == "patients")
	# No game was played: sessions.csv has no row yet, the session's app log has its start and end.
	assert(Store.read_csv("data/P001/sessions/sessions.csv").is_empty())
	var logs := Store.list_files("data/P001/applog")
	assert(logs.size() == 1 and logs[0].ends_with("-sess01-application.log"), "one app log for the session")
	var lines := FileAccess.get_file_as_string(Store.path("data/P001/applog/" + logs[0]))
	assert(lines.contains("session_start") and lines.contains("session_end"))
	# A due reach check (8 days old) is optional: Play games stays open.
	var old := Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) - 8 * 86400)
	Store.write_csv(Patients.assessment_file("P001", "reach_map"), ["saved", "kind"], [{"saved": old, "kind": "reach_map"}])
	current_scene.choose_patient("P001")
	assert(current_scene.state == "menu", "an assessment exists: the menu, not Assessments")
	cards = current_scene._page.find_children("*", "Button", true, false).filter(func(b): return b.custom_minimum_size == Vector2(880, 600)).slice(-2)
	assert(not cards[0].disabled)
	current_scene.end_session()
	print("PASS: menu, Assessments and back, Choose game and back, due is optional")
	passed += 1


func test_tools() -> void:
	var session: Node = root.get_node("Session")
	var home = current_scene
	# A short touch on the logo does nothing; a long one opens therapist mode.
	hold_logo(home, 0.5)
	assert(home.state == "patients")
	hold_logo(home, 1.6)
	assert(home.state == "therapist" and home._back.visible)
	home.start_edit("P001")
	pick(home._form.affected_arm, "Left")
	home.save_form()
	assert(home.state == "therapist" and Patients.load_patient("P001").affected_arm == "left")
	assert(Store.read_csv("data/P001/configdata.csv").size() == 2, "an edit adds a row")
	home.go_back()
	assert(home.state == "patients")
	# Settings on Home: the gear opens the panel, which keeps touches from the tiles behind it.
	home.show_state("patients")
	touch_at(home._gear.get_global_rect().get_center())
	assert(home.settings == "main" and home._fan.size() == 7, "the gear fans out 7 icons")
	touch_at(Vector2(100, 1000))
	assert(home.settings == "" and home.state == "patients", "a touch elsewhere folds them back, and presses nothing behind")
	TouchButtons.reset()                      # real taps are further apart than the ghost filter
	touch_at(home._gear.get_global_rect().get_center())
	assert(home.settings == "main")
	TouchButtons.reset()
	touch_at(home._gear.get_global_rect().get_center())
	assert(home.settings == "", "the gear again folds them back")
	home.open_settings()
	var muted := AudioServer.is_bus_mute(0)
	home.toggle_sound()
	assert(AudioServer.is_bus_mute(0) != muted)
	home.toggle_sound()
	home._show_settings("credits")
	assert(home.settings == "credits")
	home.close_settings()
	assert(home.settings == "")
	# mm grid from Settings comes back to Home.
	home.open_settings()
	home._open_grid()
	await settle()
	assert(current_scene.scene_file_path.ends_with("mm_grid.tscn"))
	current_scene._leave()
	await settle()
	assert(current_scene.scene_file_path == HOME and current_scene.state == "patients")
	# Record the boards: the pegboard set-up, whose Done comes back to Home.
	current_scene.record_boards()
	await settle()
	assert(current_scene.scene_file_path.ends_with("peg_setup.tscn"))
	current_scene._leave("res://scenes/ui/choose_game.tscn")
	await settle()
	assert(current_scene.scene_file_path == HOME)
	# Choose game without a patient: the big tile goes Home.
	change_scene_to_file("res://scenes/ui/choose_game.tscn")
	await settle()
	assert(current_scene.gate() == "sign_in")
	current_scene._back()
	await settle()
	assert(current_scene.scene_file_path == HOME and current_scene.state == "patients")
	assert(not session.recording())
	print("PASS: therapist mode, edit, back, Settings on Home (sound, credits, mm grid, boards), Choose game without a patient")
	passed += 1
