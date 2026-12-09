extends SceneTree
## Patient data (CSV), session logging, table scale and the reach map assessment.
## Uses its own data folder (user://test_sitar_data), wiped before and after.
## Run:  godot --headless --path . --script tests/test_reach_assessment.gd
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")
const Logic = preload("res://assessments/scripts/reach_logic.gd")
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")

var session: Node
var next_index := 100
## Sections that ran to the end; a script error inside a section stops it early.
var passed := 0
const SECTIONS := 7


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	Store.root = "user://test_sitar_data"
	Store.wipe()
	root.size = Vector2i(1920, 1080)
	session = root.get_node("Session")
	test_people()
	test_table_scale()
	test_reach_maths()
	await test_session_files()
	await test_reach_map_scene()
	await test_hand_mode()
	Store.wipe()
	if passed == SECTIONS: print("PASS: all reach assessment tests")
	else: print("FAIL: only %d of %d sections finished" % [passed, SECTIONS])
	quit(0 if passed == SECTIONS else 1)


# ---------------------------------------------------------------- patients

func test_people() -> void:
	assert(Patients.id_problem("") != "" and Patients.id_problem("a b") != "" and Patients.id_problem("CON") != "")
	assert(Patients.create_patient("", {}).is_empty(), "no ID, no patient")
	var p := Patients.create_patient(" p001 ", {"affected_arm": "left",
		"seat_distance_cm": 15, "birth_year": 1958, "sex": "female", "consent": "yes"})
	assert(p.patient_id == "P001", "the typed ID, trimmed and in capitals")
	assert(Patients.id_problem("p001") != "" and Patients.create_patient("P001", {}).is_empty(), "an ID is used once")
	assert(p.seat_distance_cm == 15 and not p.has("arm_length_left_mm") and p.tile_colour != "" and p.device == Store.device_name(), "numbers come back as numbers")
	assert(Store.exists("data/P001/configdata.csv") and Store.exists("patients.csv"))
	assert(Store.dir_exists("data/P001/assessment") and Store.dir_exists("data/P001/sessions"))
	assert(Patients.patients()[0].patient_id == "P001")
	assert(Patients.assessment_state("P001") == "needed", "no assessment yet: needed")
	# Editing adds a row: the last row is current, the first is kept.
	p.seat_distance_cm = 18
	Patients.save_patient(p)
	assert(Store.read_csv("data/P001/configdata.csv").size() == 2 and Patients.load_patient("P001").seat_distance_cm == 18)
	p.seat_distance_cm = 15
	Patients.save_patient(p)
	# Text with a comma and a quote survives the CSV round trip; lists are JSON.
	Store.write_csv("t/x.csv", ["a", "b"], [{"a": 'one, "two"', "b": [1, 2]}])
	var back: Dictionary = Store.read_csv("t/x.csv")[0]
	assert(back.a == 'one, "two"' and back.b == "[1,2]")
	print("PASS: patients (configdata.csv with history, patients.csv, folders)")
	passed += 1


# ---------------------------------------------------------------- table scale

func test_table_scale() -> void:
	# 920 mm over 1920 px.
	assert(is_equal_approx(Table.mm_per_px(), 920.0 / 1920.0))
	assert(Table.to_mm(Vector2(1920, 0)).is_equal_approx(Vector2(920, 0)))
	assert(Table.to_px(Table.to_mm(Vector2(300, 700))).is_equal_approx(Vector2(300, 700)))
	print("PASS: table scale (fixed mm per pixel)")
	passed += 1


# ---------------------------------------------------------------- reach measures

func test_reach_maths() -> void:
	var home := Vector2(460, 430)
	var m := Logic.evaluate(home + Vector2(5, -250), home, 90.0)
	assert(is_equal_approx(m.reach_mm, 250.0) and is_equal_approx(m.lateral_mm, 5.0), "touch: distance along the line")
	assert(Logic.evaluate(home + Vector2(0, 40), home, 90.0).reach_mm == 0.0, "behind home counts as 0")
	# A full half circle of radius 300 mm, through 7 points, is close to a half disc.
	var all := {}
	for d in Logic.DIRECTIONS: all[d] = 300.0
	var area := Logic.area_cm2(home, all)
	assert(area > 1340.0 and area < PI * 300.0 * 300.0 / 2.0 / 100.0, "7-point fan just under the half disc (%s)" % area)
	# The beam: +-10 deg around the line, seen from home.
	assert(Logic.in_beam(home + Logic.direction(98.0) * 200.0, home, 90.0, 10.0), "8 deg off: inside")
	assert(not Logic.in_beam(home + Logic.direction(103.0) * 200.0, home, 90.0, 10.0), "13 deg off: outside")
	assert(Logic.in_beam(home + Logic.direction(-5.0) * 200.0, home, 0.0, 10.0), "wraps around 0 deg")
	assert(not Logic.in_beam(home + Vector2(0, 50), home, 90.0, 10.0), "behind home: outside")
	print("PASS: reach measures (touch along the line, area, beam)")
	passed += 1


# ---------------------------------------------------------------- session files

func test_session_files() -> void:
	session.start("P001")
	assert(session.recording() and session.patient_code() == "P001" and session.session_id == "sess01")
	assert(Store.exists("device.csv") and Store.read_csv("device.csv")[0].device == Store.device_name())
	# A game played = one trial, as in PLUTO: a raw file and, at the end, a sessions.csv row.
	session.begin_trial("Dosa Master", 1, "Medium", {"pans": 4})
	assert(session.trial_open())
	var e := InputEventScreenTouch.new()
	e.index = 3
	e.position = Vector2(960, 540)
	e.pressed = true
	session._input(e)
	session.target_shown(1, Vector2(960, 540), 40.0)
	session.target_hit(1, Vector2(960, 540), {"reaction_ms": 400.0, "move_ms": 600.0})
	session.target_shown(2, Vector2(100, 100), 40.0)
	session.target_missed(2)
	session.pause_trial(true)
	session.pause_trial(false)
	session.log_event("prompt", {"count": 1})
	session.end_trial(2, "finished")
	assert(not session.trial_open())
	var rows := Store.read_csv("data/P001/sessions/sessions.csv")
	assert(rows.size() == 1)
	var r: Dictionary = rows[0]
	assert(r.SessionNumber == "1" and r.TrialNumberSession == "1" and r.TrialNumberDay == "1" and r.TrialType == "TRAIN")
	assert(r.GameName == "DOSA-MASTER" and r.GameLevel == "2" and JSON.parse_string(r.GameParameter).pans == 4)
	assert(r.CurrentTargets == "2" and r.CurrentHits == "1" and r.CurrentMisses == "1" and r.SuccessRate == "50.0")
	assert(r.ReactionTime == "400.0" and r.MoveTime == "600.0" and r.CurrentStar == "2" and r.EndedBy == "finished")
	assert(r.Arm == "left" and r.TrialRawDataFile == "raw-sess01-trial001-DOSA-MASTER-LEFT.csv")
	assert(Store.read_preheader("data/P001/sessions/sessions.csv").get("Device") == "SITAR", "PLUTO's preheader")
	var raw: String = "data/P001/rawdata/" + r.TrialRawDataFile
	var pre := Store.read_preheader(raw)
	assert(pre.Device == "SITAR" and pre.User == "P001" and pre.Game == "DOSA-MASTER" and pre.TrialType == "TRAIN" and pre.Units == "mm, s")
	var lines := Store.read_csv(raw)
	var events := lines.map(func(x): return x.Event)
	assert(events == ["START", "TOUCH_DOWN", "TARGET", "HIT", "TARGET", "MISS", "PAUSE", "RESUME", "EVENT", "END"], str(events))
	var touch: Dictionary = lines[1]
	assert(absf(float(touch.TouchX) - 460.0) < 0.2 and absf(float(touch.TouchY) - 258.8) < 0.2 and touch.Contacts == "1", "touch in mm")
	assert(absf(float(lines[2].GameTargetX) - 460.0) < 0.2 and absf(float(lines[2].GameTargetR) - 19.2) < 0.2, "target in mm")
	assert(lines[3].HitNumber == "1" and lines[5].MissNumber == "1")
	# A second play of the same game: the cumulative columns add up; the next trial number.
	session.begin_trial("Dosa Master", 1, "Medium")
	session.target_shown(1, Vector2(500, 500), 40.0)
	session.target_hit(1)
	session.end_trial(3)
	rows = Store.read_csv("data/P001/sessions/sessions.csv")
	assert(rows.size() == 2 and rows[1].TrialNumberSession == "2" and rows[1].TrialNumberDay == "2")
	assert(rows[1].CummulativeTargets == "3" and rows[1].CummulativeHits == "2" and rows[1].CummulativeStars == "5")
	# Left without finishing (Home): the row says so; nothing more after the session ends.
	session.begin_trial("Ocean Rescue", 0, "Easy")
	session.set_player(Vector2(300, 300))
	session.end("done")
	assert(not session.recording())
	rows = Store.read_csv("data/P001/sessions/sessions.csv")
	assert(rows.size() == 3 and rows[2].EndedBy == "session ended" and rows[2].CurrentStar == "0")
	var logs := Store.list_files("data/P001/applog")
	assert(logs.size() == 1 and logs[0].ends_with("-sess01-application.log"))
	var text := FileAccess.get_file_as_string(Store.path("data/P001/applog/" + logs[0]))
	assert(text.contains("session_start") and text.contains("game_start") and text.contains("prompt") and text.contains("session_end"))
	assert(Patients.patients()[0].last_session == Store.today())
	# The next session gets the next number.
	session.start("P001")
	assert(session.session_id == "sess02")
	# Only an assessment started in it (no games): the number is not used up.
	session._start_assessment("reach_map")
	session.log_event("assessment_start")
	session.end()
	assert(Array(Store.list_files("data/P001/rawdata")).any(func(n): return n.begins_with("assess-sess02-")))
	session.start("P001")
	assert(session.session_id == "sess02", "a session without games keeps its number: %s" % session.session_id)
	session.begin_trial("Dosa Master", 0, "Easy")
	session.end_trial(1)
	session.end()
	session.start("P001")
	assert(session.session_id == "sess03", "after games the number goes on: %s" % session.session_id)
	session.end()
	assert(session.game_key("Seed Quest: Level 3!") == "SEED-QUEST-LEVEL-3")
	print("PASS: session files like PLUTO (sessions.csv per game, raw files in mm, app log, numbering)")
	passed += 1

	# Data from before the new layout: the patient folder moves to data/, its assessments
	# into the new files (tries beside them), once.
	Store.write_csv("patients.csv", Patients.INDEX_FIELDS, Patients.patients() + [{"patient_id": "OLD1"}])
	Store.write_csv("OLD1/configdata.csv", ["patient_id"], [{"patient_id": "OLD1"}])
	Store.write_csv("OLD1/assessment/2026-12-01_101500_reach_map.csv", ["saved", "kind", "reach_90"],
		[{"saved": "2026-12-01 10:15:00", "kind": "reach_map", "reach_90": 300}])
	Store.write_csv("OLD1/assessment/2026-12-01_101500_reach_map_tries.csv", ["deg"], [{"deg": 90}])
	Patients._moved_root = ""
	Patients.patients()
	assert(not Store.dir_exists("OLD1") and Store.exists("data/OLD1/configdata.csv"), "moved to data/")
	var last := Patients.last_assessment("OLD1", "reach_map")
	assert(last.reach_90 == "300" and last.results_file == "reach_map.csv")
	assert(Store.exists("data/OLD1/assessment/tries/2026-12-01T10-15-00-reach_map-tries.csv"))
	assert(not Store.exists("data/OLD1/assessment/2026-12-01_101500_reach_map.csv"))
	print("PASS: older data moves to data/<ID> once")
	passed += 1


# ---------------------------------------------------------------- reach map scene

func touch(scene: Node, index: int, mm: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = Table.to_px(mm)
	e.pressed = down
	scene._input(e)


func drag(scene: Node, index: int, mm: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = Table.to_px(mm)
	scene._input(e)


## One try: hold home until the line lights, lift, touch `reach` mm out along the
## line (with an optional sideways offset) and hold it 1 s, lift, then wait for the next try.
func do_try(scene: Node, reach: float, lateral := 0.0) -> void:
	var deg: float = scene.current.deg
	var home: Vector2 = scene.home_mm
	var d := Logic.direction(deg)
	var n := Vector2(-d.y, d.x)
	next_index += 1
	touch(scene, next_index, home, true)
	scene._process(0.35)
	assert(scene.phase == "reach", "the line lights after holding home")
	scene._process(0.2)
	touch(scene, next_index, home, false)
	scene._process(0.4)
	next_index += 1
	var p := home + d * reach + n * lateral
	touch(scene, next_index, p, true)
	scene._process(1.05)
	assert(scene.phase == "pause", "held 1 s: the touch counts without lifting")
	touch(scene, next_index, p, false)
	scene._process(1.5)


## The reach part of a try only (the line is already lit): touch `reach` mm out and hold 1 s.
func do_try_reach(scene: Node, reach: float) -> void:
	var p: Vector2 = scene.home_mm + Logic.direction(scene.current.deg) * reach
	next_index += 1
	touch(scene, next_index, p, true)
	scene._process(1.05)
	assert(scene.phase == "pause", "held 1 s inside the beam: the touch counts")
	touch(scene, next_index, p, false)
	scene._process(1.5)


## Hand mode: the centre of the hand decides "in the beam"; bigger home and hold circle;
## the try number beyond the fingertips; and "Leaned" on the last-touch card.
func test_hand_mode() -> void:
	session.start("P001")
	change_scene_to_file("res://assessments/scenes/reach_map.tscn")
	for i in 3: await process_frame
	var scene = current_scene
	scene.set_process(false)
	scene._build_touch_mode()
	scene.choose_touch_mode("whole hand")
	scene.save_check_in()
	scene.start()
	await process_frame
	assert(scene.home_r() == 60.0 and scene.hold_r() == 240.0)
	# The hand rests near (not exactly on) the white circle.
	var home: Vector2 = scene.home_mm
	touch(scene, 1, home + Vector2(40, 0), true)
	scene._process(0.35)
	assert(scene.phase == "reach" and scene._prompt.text != "", "a hand 4 cm off the spot counts as on home")
	touch(scene, 1, home + Vector2(40, 0), false)
	var d := Logic.direction(90.0)
	var n := Vector2(-d.y, d.x)
	# Outside: the whole hand lands 25 deg off the line -> guided, counted once.
	var off: Vector2 = home + Logic.direction(115.0) * 220.0
	touch(scene, 2, off + n * 30.0, true)
	touch(scene, 3, off - n * 30.0, true)
	scene._process(0.2)
	assert(scene._guiding and scene._target.is_empty() and scene._outside == 1, "hand outside: one outside touch")
	touch(scene, 2, off + n * 30.0, false)
	touch(scene, 3, off - n * 30.0, false)
	# Inside: the hand is centred on the beam, its fingers reach beyond it on both sides.
	var c: Vector2 = home + d * 200.0
	touch(scene, 4, c + n * 50.0, true)
	assert(scene._hand_pending and scene._outside == 1, "one finger landing first is not judged yet")
	touch(scene, 5, c - n * 50.0, true)
	touch(scene, 6, c + d * 30.0, true)
	assert(not Logic.in_beam(c + n * 50.0, home, 90.0, 10.0), "a single finger is outside the beam")
	assert(not scene._target.is_empty() and not scene._guiding, "but the hand's centre is inside")
	scene._process(1.05)
	var t: Dictionary = scene.tries.back()
	# The centre over the hold: 200 mm while two fingers were down, 210 mm with all three.
	assert(scene.phase == "pause" and t.valid and t.reach_mm > 200.0 and t.reach_mm < 211.0, "reach = the hand's centre: %s" % t.reach_mm)
	assert(t.outside_touches == 1)
	for i in [4, 5, 6]: touch(scene, i, c, false)
	# Only one scored try left: then the last-touch card.
	scene.queue = [scene.queue[0]]
	scene._process(1.5)
	var deg: float = scene.current.deg
	touch(scene, 7, home, true)
	scene._process(0.35)
	touch(scene, 7, home, false)
	var spot: Vector2 = home + Logic.direction(deg) * 180.0
	touch(scene, 8, spot, true)
	scene._process(1.05)
	touch(scene, 8, spot, false)
	# The number shows beyond the fingertips, not under the hand.
	var last: Dictionary = scene.tries.back()
	assert(scene._badge_spot(last).distance_to(Table.to_px(Vector2(last.far_mm[0], last.far_mm[1]))) > 100.0)
	scene._process(1.5)
	assert(scene.phase == "last_check", "after the last touch: the therapist's card")
	scene.last_leaned()
	assert(scene.phase == "closing" and scene.tries.back().leaned and scene._notice.kind == "leaned")
	assert(scene._notice_label.visible and scene._notice_label.text.begins_with("Marked as leaned"))
	scene._process(1.3)
	assert(scene.phase == "results" and scene.record.directions.filter(func(x): return x.deg == deg)[0].farthest_leaned)
	session.end()
	print("PASS: hand mode (hand centre in the beam, bigger home and hold, badge beyond the hand, last-touch card)")
	passed += 1


func test_reach_map_scene() -> void:
	load("res://assessments/scripts/reach_map.gd").go_fullscreen = false
	session.start("P001")
	change_scene_to_file("res://assessments/scenes/reach_map.tscn")
	for i in 3: await process_frame
	var scene = current_scene
	scene.set_process(false)
	# Touch mode, then the check-in (arm, sitting or standing, trunk, seat, set-up), asked here at assessment time.
	scene._build_touch_mode()
	assert(scene.phase == "touch_mode")
	scene.choose_touch_mode("finger")
	assert(scene.phase == "check_in")
	assert(not scene._form.has("pain"), "no pain scale in the assessment")
	# No set-up checklist. Standing: the trunk strap and seat distance are hidden and saved empty.
	assert(not scene._form.has("setup"), "no set-up row in the check-in")
	assert(scene._seat_lines.size() == 2 and scene._seat_lines.all(func(l): return l.visible))
	for b in scene._form.position.get_children(): if b.text == "Standing": b.button_pressed = true
	assert(scene._seat_lines.all(func(l): return not l.visible), "standing: seat items hidden")
	scene.save_check_in()
	assert(session.check_in.position == "standing" and session.check_in.trunk == "" and session.check_in.seat_distance_cm == null)
	assert(not session.check_in.has("setup"))
	# Back, and sitting after all: everything shows again.
	scene._build_check_in()
	assert(scene._seat_lines.all(func(l): return l.visible) and scene._sitting(), "sitting is the default")
	scene.save_check_in()
	assert(session.check_in.position == "sitting" and session.check_in.trunk == "strapped" and session.check_in.seat_distance_cm == 15)
	assert(scene.phase == "setup" and not session.check_in.has("pain") and session.check_in.arm == "left" and session.check_in.touch_mode == "finger")
	scene.start()
	await process_frame          # the check-in buttons are freed at the end of the frame
	# The early touch below is not straight ahead: both 90 deg tries are needed further down.
	# Nor the very last try: "Leaned" is pressed after the 400 mm touch, before the results.
	var others: Array = scene.queue.filter(func(q): return q.deg != 90.0)
	var straight: Array = scene.queue.filter(func(q): return q.deg == 90.0)
	scene.queue = [others[0]] + straight + others.slice(1)
	# Practice try (not scored). A finger down beside the white circle: arrows lead to it,
	# its own crosshair follows it, and sliding onto the circle counts.
	assert(scene.current.practice)
	var beside: Vector2 = scene.home_mm + Vector2(120, -60)
	touch(scene, 40, beside, true)
	scene._update_prompt()
	assert(scene._off_home_point() != null and scene._prompt.text.begins_with("Move your finger"))
	assert((scene._crosshair_point() as Vector2).distance_to(beside) < 1.0, "the finger's crosshair follows it")
	scene._process(0.01)
	assert(scene._lock.x == scene.UNLOCKED and scene._lock.y == scene.UNLOCKED)
	drag(scene, 40, scene.home_mm + Vector2(120, 0))
	scene._process(0.01)
	assert(scene._tracked < 0, "lined up on one axis only: not on the circle yet")
	assert(scene._lock.y > 0.0 and scene._lock.x == scene.UNLOCKED, "its horizontal line locks (and ticks)")
	drag(scene, 40, scene.home_mm + Vector2(120, 30))
	scene._process(0.01)
	assert(scene._lock.y > 0.0, "a little off again: still locked, no flicker")
	drag(scene, 40, scene.home_mm)
	scene._process(0.1)
	assert(scene.phase == "home" and scene._tracked == 40 and scene._crosshair_point() == null, "sliding onto the circle counts")
	touch(scene, 40, scene.home_mm, false)
	assert(scene._tracked < 0 and scene._off_home_point() == null, "lifted before the hold: wait for a fresh one")
	next_index += 1
	touch(scene, next_index, scene.home_mm, true)
	scene._process(0.35)
	touch(scene, next_index, scene.home_mm, false)
	var out: Vector2 = scene.home_mm + Logic.direction(90.0) * 120.0
	touch(scene, 50, out, true)
	scene._process(0.02)
	touch(scene, 50, out, false)
	touch(scene, 51, scene.home_mm, true)
	scene._process(0.2)
	touch(scene, 51, scene.home_mm, false)
	assert(scene.phase == "reach" and scene.tries.is_empty(), "ghost and home touches ignored")
	touch(scene, 52, out, true)
	scene._process(0.5)
	assert(scene.phase == "reach", "still holding: not counted yet")
	scene._process(0.55)
	touch(scene, 52, out, false)
	assert(scene.tries.size() == 1 and is_equal_approx(scene.tries[0].reach_mm, 120.0))
	# No waiting: a finger back on the white circle right after the touch starts the next try.
	assert(scene.phase == "pause")
	touch(scene, 53, scene.home_mm, true)
	assert(scene.phase == "home" and scene._tracked == 53 and not scene.current.practice, "next try at once")
	scene._process(0.35)
	assert(scene.phase == "reach", "and its line lights after the usual hold")
	touch(scene, 53, scene.home_mm, false)
	var out2: Vector2 = scene.home_mm + Logic.direction(scene.current.deg) * 120.0
	touch(scene, 54, out2, true)
	scene._process(1.05)
	touch(scene, 54, out2, false)
	assert(scene.tries.size() == 2 and scene.tries[1].valid and not scene.tries[1].practice)
	assert(scene.tries[0].reaction_ms != null and scene.tries[0].touch_ms >= 1000.0)
	# The order is shuffled: all 14 scored tries (7 directions x 2) are queued.
	var degs: Array = scene.queue.map(func(q): return q.deg)
	assert(Logic.DIRECTIONS.size() == 7 and degs.size() == 13 and Logic.DIRECTIONS.all(func(d): return degs.count(d) >= 1))
	# The therapist's tools: one gear; they fan out and fold back.
	assert(not scene._tools[0].visible)
	scene.toggle_tools()
	assert(scene._tools_open and scene._tools.all(func(b): return b.visible) and scene._status.visible)
	scene.toggle_tools()
	assert(not scene._tools_open and not scene._status.visible)
	scene._process(1.5)
	# Scored: 250 mm everywhere; straight ahead one try first lands outside the beam (guided,
	# not wrong), the other goes 400 mm (the therapist presses "Leaned").
	var guard := 0
	var outside_done := false
	var trunk_done := false
	var timeout_done := false
	var short_done := false
	var redo_done := false
	while scene.phase != "results" and guard < 60:
		guard += 1
		if scene.phase == "last_check":
			# After the last touch the therapist's card waits. Redo first: the touch is
			# removed (feedback where it was) and that direction is done once more.
			scene._update_prompt()
			assert(scene._last_card != null and scene._prompt.text.begins_with("Well done"))
			if not redo_done:
				redo_done = true
				var redo_deg: float = scene.tries.back().deg
				scene.last_redo()
				assert(scene.tries.back().invalid_reason == "therapist" and scene.queue.size() == 1 and scene.queue[0].deg == redo_deg)
				assert(scene._notice.kind == "removed" and scene._notice_label.text.begins_with("Touch removed"))
				scene._process(1.6)
				assert(scene.phase == "home" and scene.current.deg == redo_deg, "the removed touch is done again")
			else:
				# No answer: the results come by themselves.
				scene._process(3.0)
				assert(scene.phase == "last_check" and scene._last_count.text == "Results in 3 s")
				scene._process(3.1)
				assert(scene.phase == "results" and scene._last_card == null)
			continue
		var deg: float = scene.current.deg
		if deg == 60.0 and not timeout_done:
			# Holds home, then never touches: "no touch" after 15 s, and the try is repeated.
			timeout_done = true
			next_index += 1
			touch(scene, next_index, scene.home_mm, true)
			scene._process(0.35)
			touch(scene, next_index, scene.home_mm, false)
			scene._process(15.1)
			assert(scene.tries.back().invalid_reason == "no touch" and scene.tries.back().reach_mm == 0.0)
			scene._process(1.5)
		elif deg == 120.0 and not short_done:
			# Lifts after 0.3 s at the reach point: a short tap, not a wrong try. The beam
			# breathes and the patient stays on this direction until a touch is held.
			short_done = true
			var n_before: int = scene.tries.size()
			next_index += 1
			touch(scene, next_index, scene.home_mm, true)
			scene._process(0.35)
			touch(scene, next_index, scene.home_mm, false)
			var spot: Vector2 = scene.home_mm + Logic.direction(120.0) * 250.0
			next_index += 1
			touch(scene, next_index, spot, true)
			scene._process(0.3)
			touch(scene, next_index, spot, false)
			scene._update_prompt()
			assert(scene.phase == "reach" and scene.tries.size() == n_before and scene._tapped, "a tap keeps the direction")
			assert(scene._prompt.text.begins_with("Touch the light again"))
			# The timeout counts from the tap, not from when the line lit.
			scene._process(14.9)
			assert(scene.phase == "reach", "no timeout yet: counted from the tap")
			next_index += 1
			touch(scene, next_index, spot, true)
			scene._process(1.05)
			touch(scene, next_index, spot, false)
			var tapped: Dictionary = scene.tries.back()
			assert(tapped.valid and tapped.short_taps == 1 and is_equal_approx(tapped.reach_mm, 250.0), "held after a tap: %s" % [tapped])
			scene._process(1.5)
		elif deg == 90.0 and not outside_done:
			outside_done = true
			var n_tries: int = scene.tries.size()
			next_index += 1
			touch(scene, next_index, scene.home_mm, true)
			scene._process(0.35)
			touch(scene, next_index, scene.home_mm, false)
			# Outside the beam (about 18 deg off): no try ends, the beam glows instead.
			var wide: Vector2 = scene.home_mm + Logic.direction(108.0) * 250.0
			next_index += 1
			touch(scene, next_index, wide, true)
			scene._process(1.5)
			assert(scene.phase == "reach" and scene.tries.size() == n_tries and scene._guiding, "outside the beam: guided, not wrong")
			assert(scene._prompt.text == "Touch inside the light")
			# Resting outside does not time out either.
			scene._process(16.0)
			assert(scene.phase == "reach" and scene.tries.size() == n_tries, "no timeout while touching outside")
			touch(scene, next_index, wide, false)
			# A tap outside again, then a slide into the beam: the hold starts there.
			next_index += 1
			touch(scene, next_index, wide, true)
			drag(scene, next_index, scene.home_mm + Logic.direction(95.0) * 250.0)
			assert(not scene._target.is_empty() and not scene._guiding, "slid into the beam: the reach touch")
			# Slides out while holding: the hold is cancelled and the guide comes back.
			drag(scene, next_index, wide)
			assert(scene._target.is_empty() and scene._guiding)
			touch(scene, next_index, wide, false)
			do_try_reach(scene, 250.0)
			var t: Dictionary = scene.tries.back()
			assert(t.valid and t.outside_touches == 3 and is_equal_approx(t.reach_mm, 250.0), "counts once inside: %s" % [t])
		elif deg == 90.0 and not trunk_done:
			trunk_done = true
			do_try(scene, 400.0)
			scene.mark_last_leaned()
			scene.mark_last_leaned()
			assert(not scene.tries.back().leaned, "pressing again undoes it")
			scene.mark_last_leaned()
		else:
			do_try(scene, 250.0)
	assert(scene.phase == "results", "the protocol finishes")
	var tries: Array = scene.tries
	var scored := tries.filter(func(t): return not t.practice)
	assert(scored.filter(func(t): return t.valid).size() == 14, "14 valid tries (7 directions x 2)")
	var off := scored.filter(func(t): return not t.valid)
	var reasons: Array = off.map(func(t): return t.invalid_reason)
	reasons.sort()
	assert(reasons == ["no touch", "therapist"], "invalid tries are repeated: %s" % [reasons])
	var big := scored.filter(func(t): return t.leaned)
	assert(big.size() == 1 and is_equal_approx(big[0].reach_mm, 400.0), "only the marked try is leaned")
	# Done: nothing is written until Save. "Don't save" asks once before leaving.
	assert(scene.saved_path == "" and Patients.assessments("P001").is_empty(), "not saved before Save")
	assert(scene._panel.find_children("*", "Button", true, false).any(func(b): return b.text == "Save"))
	scene.discard_results()
	assert(scene._discard_armed and current_scene == scene, "the first tap on Don't save only asks")
	var buttons: Array = scene._panel.find_children("*", "Button", true, false)
	assert(not buttons.any(func(b): return b.text.begins_with("Measurements")), "no measurements table on screen")
	# The results bar lies under the map: below the home spot, across the bottom.
	await process_frame          # the bar is laid out (and the old one freed) at the end of the frame
	var bar: Control = scene._panel.find_children("*", "PanelContainer", true, false)[0]
	assert(bar.get_global_rect().position.y > Table.to_px(scene.home_mm).y, "the bar does not cover the map")
	assert(scene._map_shift(Table.to_px(scene.home_mm), 20.0) == 0.0, "home at its usual place: the map stays put")
	scene._show_results()
	scene.save_results()
	assert(scene._panel.find_children("*", "Button", true, false).any(func(b): return b.text == "Done"), "after Save: Done")
	# Saved as its own files: the results (one row) and, beside it, every try.
	assert(scene.saved_path != "" and Store.exists(scene.saved_path))
	assert(scene.saved_path == "data/P001/assessment/reach_map.csv", "one file per kind, like PLUTO's rom files")
	assert(Store.read_csv(scene.saved_path).size() == 1, "one row per assessment")
	var saved_row: Dictionary = Store.read_csv(scene.saved_path)[0]
	var try_rows := Store.read_csv("data/P001/assessment/tries/" + saved_row.file)
	assert(saved_row.file.ends_with("-reach_map-tries.csv") and saved_row.raw_file.begins_with("assess-sess"))
	var raw_rows := Store.read_csv("data/P001/rawdata/" + saved_row.raw_file)
	assert(raw_rows.filter(func(x): return x.Event == "TRY").size() == tries.size(), "every try in the raw file")
	assert(try_rows.size() == tries.size() and try_rows[0].practice == "yes")
	assert(try_rows[1].movement_ms != "" and try_rows[1].touch_ms != "", "times in the tries file")
	var rows := Patients.assessments("P001")
	assert(rows.size() == 1)
	var rec: Dictionary = rows[0]
	assert(rec.kind == "reach_map" and rec.table == Table.id() and not rec.has("pain") and rec.trunk == "strapped" and rec.position == "sitting")
	assert(not rec.has("prompts") and not rec.has("arm_length_mm") and not rec.has("area_pct_half_disc"), "no arm length or prompt columns")
	assert(rec.results_file == "reach_map.csv" and rec.file == saved_row.file)
	assert(rec.directions_done == "7" and rec.not_yet == "")
	# Reach = the farthest valid touch (400 mm straight ahead, marked "Leaned"); arm only = 250 mm there.
	assert(absf(float(rec.reach_90) - 400.0) < 1.0 and absf(float(rec.arm_only_90) - 250.0) < 1.0)
	for key in ["reach_0", "reach_30", "reach_60", "reach_120", "reach_150", "reach_180"]:
		assert(absf(float(rec[key]) - 250.0) < 1.0, "%s = %s" % [key, rec[key]])
	assert(rec.leaned == "1" and not rec.has("shoulder_height_mm"))
	var ahead: Dictionary = scene.record.directions.filter(func(x): return x.deg == 90.0)[0]
	assert(is_equal_approx(ahead.reach_mm, 400.0) and ahead.farthest_leaned and ahead.leaned == 1)
	assert(is_equal_approx(ahead.reach_arm_only_mm, 250.0) and ahead.touches_mm.size() == 2)
	# The results panel: summary, the mm table, and hidden.
	assert(absf(float(rec.reach_area_cm2) - Logic.area_cm2(scene.home_mm, {0.0: 250.0, 30.0: 250.0, 60.0: 250.0, 90.0: 400.0, 120.0: 250.0, 150.0: 250.0, 180.0: 250.0})) < 0.5)
	# A second assessment is a second row; the newest one counts. A new column is added.
	var keep := Store.read_csv(scene.saved_path)
	Patients.add_assessment("P001", "reach_map", ["saved", "kind", "new_column"], {"saved": "2099-01-01 10:00:00", "kind": "reach_map", "new_column": 7})
	assert(Patients.assessments("P001").size() == 2 and Patients.last_assessment("P001").saved.begins_with("2099"))
	assert(Patients.last_assessment("P001").new_column == "7" and Store.read_csv(scene.saved_path)[0].reach_90 != "")
	Store.write_csv(scene.saved_path, keep[0].keys(), keep)
	assert(Patients.assessment_state("P001") == "ok", "assessment done: games open")
	assert(Patients.patients().filter(func(x): return x.patient_id == "P001")[0].last_assessment == rec.saved)
	# Eight days later it is due (optional).
	var old := rows.duplicate(true)
	old[0].saved = Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) - 8 * 86400)
	Store.write_csv(scene.saved_path, rows[0].keys(), old)
	assert(Patients.assessment_state("P001") == "due")
	Store.write_csv(scene.saved_path, rows[0].keys(), rows)
	# A finger on "Done" changes the scene while the touch is being handled:
	# this used to fail with "set_input_as_handled on a null value".
	TouchButtons.reset()
	session.return_scene = "res://scenes/ui/choose_game.tscn"
	for i in 2: await process_frame     # let the result buttons get their size and place
	var finish: Button = null
	for b in scene._panel.find_children("*", "Button", true, false):
		if b.text in ["Finish", "Done"]: finish = b
	assert(finish != null)
	var press := InputEventScreenTouch.new()
	press.index = 900
	press.pressed = true
	press.position = finish.get_global_rect().get_center()
	scene._input(press)
	for i in 3: await process_frame
	assert(current_scene.scene_file_path.ends_with("choose_game.tscn"), "Finish returns to where the assessment was opened")
	session.end()
	print("PASS: reach map (check-in, practice, 7 x 2 tries, outside-beam guide, Leaned button, CSV files, due after 7 days)")
	passed += 1
