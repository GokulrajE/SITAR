extends SceneTree
## The patient profile: the latest assessments turned into game settings.
##   no patient or no assessment -> no change
##   reach check      -> targets inside the reach share of the level
##   target accuracy  -> no tap target smaller than that size (hand mode: 90 mm)
##   timed reach      -> slower windows, never more than twice as long
## Then real games in a recorded session: their targets are inside the reach.
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")
const Profile = preload("res://scripts/core/profile.gd")
var session: Node
var failed := false


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, what: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", what)


func frames(n: int) -> void:
	for i in n: await process_frame


func find_shell(node: Node) -> Node:
	for child in node.get_children():
		if child.has_signal("start_pressed"): return child
		var found := find_shell(child)
		if found: return found
	return null


func open(path: String) -> Node:
	change_scene_to_file(path)
	await frames(3)
	var shell := find_shell(current_scene)
	if shell: shell.auto_fullscreen = false
	return current_scene


## A reach check: home near the patient's edge, 300 mm ahead, 250 mm to the sides.
func add_reach(id: String, mode := "finger") -> void:
	var row := {"kind": "reach_map", "saved": "2026-12-01T10:00:00", "touch_mode": mode,
		"home_x_mm": "460", "home_y_mm": "450"}
	var reach := {0: 250, 30: 270, 60: 290, 90: 300, 120: 290, 150: 270, 180: 250}
	for deg in reach: row["arm_only_%d" % deg] = str(reach[deg])
	Patients.add_assessment(id, "reach_map", row.keys(), row)


func add_row(id: String, kind: String, fields: Dictionary, saved := "2026-12-01T11:00:00") -> void:
	var row := {"kind": kind, "saved": saved}
	row.merge(fields)
	Patients.add_assessment(id, kind, row.keys(), row)


func near(a: float, b: float, by := 0.5) -> bool:
	return absf(a - b) <= by


func run() -> void:
	root.size = Vector2i(1920, 1080)
	Store.root = "user://test_profile"
	Store.wipe()
	session = root.get_node("Session")
	var mm := Table.mm_per_px()

	# No patient (practice): no change.
	check(Profile.current().sources.is_empty(), "practice: no profile")
	check(Profile.reachable(Vector2(10, 10), 0), "practice: everything is reachable")
	check(Profile.min_target_px() == 0.0 and Profile.slow() == 1.0 and Profile.params(0).is_empty(), "practice: no limits")

	# A patient with no assessment yet: no change either.
	Patients.create_patient("R001", {"affected_arm": "right", "consent": "yes"})
	session.start("R001")
	check(Profile.current().sources.is_empty() and not Profile.has_reach(), "no assessment: no profile")
	var row := [Vector2(300, 200), Vector2(700, 200), Vector2(1100, 200)]
	check(Profile.fit_layout(row, Vector2(200, 200), 0) == row, "no assessment: layout unchanged")

	# The reach check.
	add_reach("R001")
	check(Profile.has_reach(), "reach check read")
	var home: Vector2 = Profile.current().home
	check(home.is_equal_approx(Vector2(460, 450) / mm), "home spot in px %s" % home)
	check(near(Profile.reach_toward(90), 300) and near(Profile.reach_toward(45), 280), "reach between directions")
	check(near(Profile.reach_toward(-40), 250) and near(Profile.reach_toward(200), 250), "below home: the side's reach")
	var ahead := func(mm_ahead: float) -> Vector2: return home + Vector2(0, -mm_ahead / mm)
	check(Profile.reachable(ahead.call(170), 0) and not Profile.reachable(ahead.call(190), 0), "Easy: 60% of 300 mm ahead")
	check(Profile.reachable(ahead.call(260), 2) and not Profile.reachable(ahead.call(280), 2), "Hard: 90% of 300 mm ahead")
	check(Profile.reachable(ahead.call(220), 1) and Profile.share(7) == 0.9, "Medium 75%; later levels use the last share")
	var far := Vector2(1800, 80)
	var fitted_one := Profile.fit_one(far, 0, 50)
	check(Profile.reachable(fitted_one, 0) or near(fitted_one.distance_to(home) * mm, Profile.reach_toward(rad_to_deg(atan2(-(fitted_one - home).y, (fitted_one - home).x))) * 0.6, 2.0), "one target pulled into reach")

	# A group: all inside reach, no two overlapping, layout kept (same order left to right).
	for level in 3:
		var group := [Vector2(300, 150), Vector2(700, 150), Vector2(1100, 150), Vector2(1500, 150)]
		var item := Vector2(150, 150)
		var out := Profile.fit_layout(group, item, level)
		var all_in := out.all(func(c): return Profile.reachable(c, level))
		var apart := true
		for a in out.size():
			for b in range(a + 1, out.size()):
				var d: Vector2 = (out[a] - out[b]).abs()
				if d.x < item.x and d.y < item.y: apart = false
		var order_kept := true
		for i in out.size() - 1:
			if out[i].x >= out[i + 1].x: order_kept = false
		check(apart and order_kept, "level %d: group kept apart and in order" % level)
		check(all_in or level == 0, "level %d: group inside reach" % level)
	# Already reachable: untouched.
	var close := [home + Vector2(-100, -150), home + Vector2(100, -150)]
	check(Profile.fit_layout(close, Vector2(80, 80), 0) == close, "reachable group unchanged")

	# Target accuracy and timed reach.
	add_row("R001", "target_accuracy", {"game_size_mm": "40"})
	check(near(Profile.min_target_px() * mm, 40.0, 0.01), "smallest target from target accuracy")
	add_row("R001", "timed_reach", {"hit_median_ms": "1500"})
	check(near(Profile.slow(), 1.5, 0.001), "timed reach 1.5 s: windows 1.5 times longer")
	check(Profile.slow_factor(400) == 1.0 and Profile.slow_factor(9000) == 2.0 and Profile.slow_factor(0) == 1.0, "slow factor between 1 and 2")
	var params := Profile.params(1)
	check(params.get("reach_share") == 0.75 and params.get("min_target_mm") == 40.0 and params.get("slow") == 1.5, "params for the data files %s" % params)
	check(params.get("from", {}).size() == 3 and Profile.touch_mode() == "finger", "params name the assessments")
	# Real games, recorded: targets inside the reach of the level.
	var sums := await open("res://games/numbers/scenes/quick_sums.tscn")
	var shell := find_shell(sums)
	shell.choose_level(0)
	shell.begin()
	await frames(2)
	# Each group: inside the reach, or already as small as allowed (the closest it can get).
	var smallest := Profile.min_target_px()
	var answers: Array = sums._buttons.filter(func(x): return x.visible)
	var centres: Array = answers.map(func(x): return x.position + x.size * 0.5)
	var floor_y := maxf(smallest, 170.0 * Profile.SMALLEST_SHARE)
	check(Profile.out_of_reach(centres, 0) == 0 or answers[0].size.y <= floor_y / 0.9, "Quick Sums: answers inside reach %s size %s" % [centres, answers[0].size])
	check(answers.all(func(x): return x.size.y >= smallest - 0.5 and x.size.x >= smallest - 0.5), "Quick Sums: answers at least 40 mm")
	check(answers.all(func(x): return x.get_combined_minimum_size().y <= x.size.y + 0.5), "Quick Sums: the number fits its button")

	var meadow := await open("res://games/cognitive/scenes/memory_meadow.tscn")
	shell = find_shell(meadow)
	shell.choose_level(0)
	shell.begin()
	await frames(3)
	var cards: Array = meadow.buttons.map(func(t): return meadow.board.global_position + t.position)
	var side: float = meadow.buttons[0].side
	check(Profile.out_of_reach(cards, meadow.difficulty) == 0 or side <= 333.2 * Profile.SMALLEST_SHARE / 0.9, "Memory Meadow: cards inside reach %s side %s" % [cards, side])
	check(side >= smallest - 0.5, "Memory Meadow: cards at least 40 mm")
	# A bigger reach: the same game fits wholly, at full size.
	var reach_row := {"kind": "reach_map", "saved": "2026-12-01T12:00:00", "touch_mode": "finger", "home_x_mm": "460", "home_y_mm": "480"}
	for deg in Profile.DIRECTIONS: reach_row["arm_only_%d" % int(deg)] = "520"
	Patients.add_assessment("R001", "reach_map", reach_row.keys(), reach_row)
	meadow = await open("res://games/cognitive/scenes/memory_meadow.tscn")
	shell = find_shell(meadow)
	shell.choose_level(2)
	shell.begin()
	await frames(3)
	cards = meadow.buttons.map(func(t): return meadow.board.global_position + t.position)
	check(Profile.out_of_reach(cards, meadow.difficulty) == 0, "Memory Meadow Hard, long reach: all cards inside reach %s" % [cards])

	var patterns := await open("res://games/sensory/scenes/patterns.tscn")
	shell = find_shell(patterns)
	shell.choose_level(0)
	shell.begin()
	await frames(2)
	check(patterns.targets.all(func(p): return Profile.reachable(p, 0)), "Connect: dots inside reach")

	var ocean := await open("res://games/ocean_rescue/scenes/ocean_rescue.tscn")
	check(near(ocean.duration(), 90.0 * 1.5, 0.01), "Ocean Rescue: time limit 1.5 times longer")

	change_scene_to_file("res://scenes/ui/choose_game.tscn")
	await frames(3)
	var rows := Store.read_csv("data/R001/sessions/sessions.csv")
	var first: Dictionary = rows[0] if not rows.is_empty() else {}
	check(str(first.get("GameParameter", "")).contains("reach_share") and first.get("TouchMode", "") == "finger", "sessions.csv records the profile")

	# A newer reach check in whole-hand mode.
	var hand_row := {"kind": "reach_map", "saved": "2026-12-02T10:00:00", "touch_mode": "hand", "home_x_mm": "460", "home_y_mm": "450", "arm_only_90": "300"}
	Patients.add_assessment("R001", "reach_map", hand_row.keys(), hand_row)
	check(Profile.touch_mode() == "hand" and near(Profile.min_target_px() * mm, 90.0, 0.01), "hand mode: targets at least 90 mm")
	check(near(Profile.reach_toward(10), 300) and near(Profile.reach_toward(170), 300), "one direction: used all round")
	Profile.enabled = false
	check(Profile.current().sources.is_empty(), "switched off: no profile")
	Profile.enabled = true

	session.end()
	Store.wipe()
	print("FAIL: profile" if failed else "PASS: profile (reach, target size, hand mode, timed reach) and games fitted to it")
	quit(1 if failed else 0)
