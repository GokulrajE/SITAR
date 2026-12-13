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
const DevSettings = preload("res://scripts/core/dev_settings.gd")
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


## Where a game puts its targets (centres, screen px) and how big they are, at a level.
func layout_of(path: String, level: int) -> Dictionary:
	var scene := await open(path)
	var shell := find_shell(scene)
	shell.choose_level(level)
	shell.begin()
	await frames(3)
	var out := {"centres": [], "size": 0.0}
	if "_buttons" in scene:
		for b in scene._buttons.filter(func(x): return x.visible):
			out.centres.append((b.position + b.size * 0.5).round())
			out.size = minf(b.size.x, b.size.y)
	elif "_cards" in scene:
		for c in scene._cards.filter(func(x): return x.visible):
			out.centres.append((c.position + c.size * 0.5).round())
			out.size = minf(c.size.x, c.size.y)
	else:
		for t in scene.buttons:
			out.centres.append((scene.board.global_position + t.position).round())
			out.size = t.side
	return out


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

	# Target accuracy and timed reach.
	add_row("R001", "target_accuracy", {"game_size_mm": "40"})
	check(near(Profile.min_target_px() * mm, 40.0, 0.01), "smallest target from target accuracy")
	add_row("R001", "timed_reach", {"hit_median_ms": "1500"})
	check(near(Profile.slow(), 1.5, 0.001), "timed reach 1.5 s: windows 1.5 times longer")
	check(Profile.slow_factor(400) == 1.0 and Profile.slow_factor(9000) == 2.0 and Profile.slow_factor(0) == 1.0, "slow factor between 1 and 2")
	# Each game records only what it uses.
	var p_sums := Profile.params(1, "QUICK-SUMS")
	check(p_sums.get("min_target_mm") == 40.0 and p_sums.get("reach_share") == 0.8 and p_sums.get("reach_near") == 0.4 and not p_sums.has("slow"), "number game: target size and 40-80%% of the reach %s" % p_sums)
	var p_ocean := Profile.params(1, "OCEAN-RESCUE")
	check(p_ocean.get("reach_share") == 0.75 and p_ocean.get("slow") == 1.5 and not p_ocean.has("min_target_mm"), "movement game: reach and slowing %s" % p_ocean)
	var p_dosa := Profile.params(1, "DOSA-MASTER")
	check(p_dosa.has("slow") and not p_dosa.has("reach_share") and not p_dosa.has("min_target_mm"), "Dosa: slowing only %s" % p_dosa)
	check(Profile.params(1, "SHAPE-SPOTS").has("reach_share"), "Shape Spots: reach")
	check(Profile.params(1, "LISTEN-DISCOVER").is_empty() and Profile.params(1).is_empty(), "perception game: nothing")
	check(p_ocean.get("from", {}).size() == 3 and Profile.touch_mode() == "finger", "params name the assessments")

	# Perception games: the layout is the game's, whatever the reach (this patient's is
	# small); only too-small targets grow.
	var smallest := Profile.min_target_px()
	for game in [["res://games/sensory/scenes/sounds.tscn", 0]]:
		Profile.enabled = false
		var plain := await layout_of(game[0], game[1])
		Profile.enabled = true
		var fitted := await layout_of(game[0], game[1])
		check(plain.centres == fitted.centres, "%s: layout unchanged by the reach %s / %s" % [game[0].get_file(), plain.centres, fitted.centres])
		check(fitted.size >= minf(smallest, plain.size + 999.0) - 0.5 and fitted.size >= plain.size - 0.5, "%s: targets no smaller (%s, was %s)" % [game[0].get_file(), fitted.size, plain.size])
	# Number games: the answers are bubbles at 40-80% of the reach (every level), apart,
	# off the question, and the right answer comes from every side over a game.
	for game in [["res://games/numbers/scenes/quick_sums.tscn", 0], ["res://games/numbers/scenes/quick_sums.tscn", 2],
			["res://games/numbers/scenes/market_basket.tscn", 1], ["res://games/numbers/scenes/market_basket.tscn", 2]]:
		var scene := await open(game[0])
		var gs := find_shell(scene)
		gs.choose_level(game[1])
		gs.begin()
		await frames(2)
		var sectors := {}
		for q in 15:
			if q > 0: scene.next_question()
			var shown: Array = scene._buttons.filter(func(b): return b.visible)
			var centres: Array = shown.map(func(b): return b.position + b.size * 0.5)
			var name_ := "%s %d" % [game[0].get_file(), game[1]]
			check(shown.size() == (3 if game[1] == 0 else 4) and shown.all(func(b): return b.get_meta("bubble", false)), "%s: answers are bubbles" % name_)
			for c in centres:
				var v: Vector2 = (c - home) * mm
				var share: float = v.length() / Profile.reach_toward(rad_to_deg(atan2(-v.y, v.x)))
				check(share <= 0.801 and share >= 0.199, "%s: answer at %.2f of the reach" % [name_, share])
			check(shown.all(func(b): return b.size.x >= maxf(smallest, Profile.BUBBLE_MM / mm) - 0.5), "%s: bubbles big enough" % name_)
			for i in centres.size():
				for j in range(i + 1, centres.size()):
					check(centres[i].distance_to(centres[j]) >= shown[0].size.x, "%s: bubbles apart" % name_)
			for rect in scene._keep_clear():
				check(shown.all(func(b): var c: Vector2 = b.position + b.size * 0.5; return c.clamp(rect.position, rect.end).distance_to(c) >= b.size.x * 0.5), "%s: question not covered" % name_)
			for b in shown:
				if int(b.get_meta("value")) == scene.answer:
					var v: Vector2 = (b.position + b.size * 0.5 - home) * mm
					sectors[int(rad_to_deg(atan2(-v.y, v.x)) / 36.0)] = true
		check(sectors.size() >= 4, "%s %d: right answers from every side %s" % [game[0].get_file(), game[1], sectors.keys()])

	# Floating bubbles: never more than FLOAT_MM from their place, so still inside 40-80%
	# of the reach (near limit as placed), apart and off the question; paused, they stop;
	# the developer setting turns floating off.
	var sums := await open("res://games/numbers/scenes/quick_sums.tscn")
	var sums_shell := find_shell(sums)
	sums_shell.choose_level(2)
	sums_shell.begin()
	await frames(2)
	check(sums.floating, "bubbles float by default")
	for q in 6:
		if q > 0: sums.next_question()
		var start: Array = sums._buttons.filter(func(b): return b.visible).map(func(b): return b.position)
		var moved := false
		for step in 60:
			if sums._still: break
			sums.drift(0.25)
			var shown: Array = sums._buttons.filter(func(b): return b.visible)
			for i in shown.size():
				var c: Vector2 = shown[i].position + shown[i].size * 0.5
				check(c.distance_to(sums._rest[i]) * mm <= Profile.FLOAT_MM + 0.01, "float: near its place")
				var v: Vector2 = (c - home) * mm
				check(v.length() / Profile.reach_toward(rad_to_deg(atan2(-v.y, v.x))) <= 0.801, "float: inside 80% of the reach")
				for j in range(i + 1, shown.size()):
					check(c.distance_to(shown[j].position + shown[j].size * 0.5) >= shown[0].size.x, "float: bubbles apart")
				for rect in sums._keep_clear():
					check(c.clamp(rect.position, rect.end).distance_to(c) >= shown[i].size.x * 0.5, "float: question not covered")
			if shown[0].position != start[0]: moved = true
		check(moved or sums._still, "the bubbles move")
	var still: Vector2 = sums._buttons[0].position
	sums_shell.pause()
	sums._process(1.0)
	check(sums._buttons[0].position == still, "paused: the bubbles stop")
	sums_shell.resume()
	DevSettings.save({"bubble_float": false})
	sums = await open("res://games/numbers/scenes/quick_sums.tscn")
	sums_shell = find_shell(sums)
	sums_shell.begin()
	await frames(2)
	still = sums._buttons[0].position
	sums._process(1.0)
	check(not sums.floating and sums._buttons[0].position == still, "setting off: bubbles stay still")
	DevSettings.save({"bubble_float": true})

	# Cognitive games: every card inside 80% of the reach, no smaller than the target size;
	# Memory Meadow's levels open with the reach ahead (300 mm: 8 and 12 cards, not 16).
	check(Profile.params(1, "MEMORY-MEADOW").get("reach_share") == 0.8, "cognitive: 80% of the reach recorded")
	for game in [["res://games/cognitive/scenes/memory_meadow.tscn", 0], ["res://games/cognitive/scenes/memory_meadow.tscn", 1],
			["res://games/cognitive/scenes/melody_steps.tscn", 0], ["res://games/cognitive/scenes/focus_finder.tscn", 1]]:
		var fitted := await layout_of(game[0], game[1])
		check(fitted.centres.size() > 0 and fitted.centres.all(func(c): return Profile.cog_reachable(c)), "%s %d: cards inside reach %s" % [game[0].get_file(), game[1], fitted.centres])
		check(fitted.size >= smallest - 0.5 and fitted.size * mm >= Profile.COG_MIN_CARD_MM - 0.5, "%s %d: cards no smaller (%s)" % [game[0].get_file(), game[1], fitted.size])
	var meadow := await open("res://games/cognitive/scenes/memory_meadow.tscn")
	var meadow_shell := find_shell(meadow)
	check(meadow_shell.locked == [false, false, true], "300 mm ahead: Memory Meadow 8 and 12 cards %s" % [meadow_shell.locked])
	meadow_shell.choose_level(2)
	check(meadow_shell.level == 1 and meadow_shell._cards[2].disabled, "a locked level cannot be chosen")
	check(Profile.cog_level_block("MEMORY-MEADOW", 2, true) == "reach" and Profile.cog_level_block("FOCUS-FINDER", 2, true) == "", "bands are Memory Meadow's; other games: does the board fit")
	Profile.enabled = false
	meadow = await open("res://games/cognitive/scenes/memory_meadow.tscn")
	check(find_shell(meadow).locked == [false, false, false], "no profile: every level open")
	Profile.enabled = true
	var patterns := await open("res://games/sensory/scenes/patterns.tscn")
	var shell := find_shell(patterns)
	shell.choose_level(0)
	shell.begin()
	await frames(2)
	check(patterns.targets == patterns._place(patterns.pattern.grid, patterns.FULL), "Connect: dots where the pattern puts them")

	# Movement and pegboard games: targets inside the reach (a longer reach, so they fit).
	var reach_row := {"kind": "reach_map", "saved": "2026-12-01T12:00:00", "touch_mode": "finger", "home_x_mm": "460", "home_y_mm": "480"}
	for deg in Profile.DIRECTIONS: reach_row["arm_only_%d" % int(deg)] = "450"
	Patients.add_assessment("R001", "reach_map", reach_row.keys(), reach_row)
	var ocean := await open("res://games/ocean_rescue/scenes/ocean_rescue.tscn")
	check(ocean.goal() == roundi(ocean.GOALS[0] / 1.5), "Ocean Rescue: a smaller catch for three stars when 1.5 times slower")
	var spots := []
	for i in 12: spots.append(ocean._on_screen(ocean.free_position(2.5, true)))
	check(spots.all(func(p): return Profile.reachable(p, 0)), "Ocean Rescue: litter inside reach %s" % [spots])
	shell = find_shell(ocean)
	shell.choose_level(0)
	shell.begin()
	await frames(2)
	var quest := await open("res://games/adventure/scenes/adventure.tscn")
	spots.clear()
	for i in 12: spots.append(quest._on_screen(quest.safe_position(1.8, [], true)))
	check(spots.all(func(p): return Profile.reachable(p, 0)), "Seed Quest: seeds inside reach %s" % [spots])
	var shape := await open("res://games/pegboard/scenes/shape_spots.tscn")
	spots.clear()
	for i in 12: spots.append(shape._free_spot())
	check(spots.all(func(p): return Profile.reachable(p, 0)), "Shape Spots: spots inside reach %s" % [spots])

	change_scene_to_file("res://scenes/ui/choose_game.tscn")
	await frames(3)
	var rows := Store.read_csv("data/R001/sessions/sessions.csv")
	var by_game := {}
	for r in rows: by_game[r.GameName] = str(r.get("GameParameter", ""))
	check(by_game.get("QUICK-SUMS", "").contains("min_target_mm") and by_game.get("QUICK-SUMS", "").contains("reach_near"), "sessions.csv: Quick Sums records the target size and the reach %s" % by_game.get("QUICK-SUMS", ""))
	check(by_game.get("OCEAN-RESCUE", "").contains("reach_share"), "sessions.csv: Ocean Rescue records the reach share")
	check(rows[-1].get("TouchMode", "") == "finger", "sessions.csv: touch mode")

	# 450 mm all round: every Memory Meadow level, 16 cards inside reach.
	meadow = await open("res://games/cognitive/scenes/memory_meadow.tscn")
	check(find_shell(meadow).locked == [false, false, false], "450 mm: all levels open %s" % [find_shell(meadow).locked])
	var sixteen := await layout_of("res://games/cognitive/scenes/memory_meadow.tscn", 2)
	check(sixteen.centres.size() == 16 and sixteen.centres.all(func(c): return Profile.cog_reachable(c)), "450 mm: 16 cards inside reach")
	# Under 200 mm ahead: no cognitive board by arm; the start screen says so.
	var short_row := {"kind": "reach_map", "saved": "2026-12-01T13:00:00", "touch_mode": "finger", "home_x_mm": "460", "home_y_mm": "450"}
	for deg in Profile.DIRECTIONS: short_row["arm_only_%d" % int(deg)] = "180"
	Patients.add_assessment("R001", "reach_map", short_row.keys(), short_row)
	for path in ["memory_meadow", "melody_steps", "focus_finder"]:
		var game := await open("res://games/cognitive/scenes/%s.tscn" % path)
		var gs := find_shell(game)
		check(gs.locked == [true, true, true] and gs._start_button.disabled and gs._locked_line.visible, "%s: under 200 mm all locked" % path)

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
	print("FAIL: profile" if failed else "PASS: profile (reach, target size, hand mode, timed reach, cognitive boards and locks) and which games use them")
	quit(1 if failed else 0)
