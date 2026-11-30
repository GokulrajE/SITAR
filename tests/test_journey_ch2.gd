extends SceneTree
## Journey Home, chapter 2 (Hill Trail), played through with simulated IR-frame
## contacts: the chapter picker, Chain Repair (a wrong part, then the orders),
## Tea-Hill Ride (finger steering, logs, a stop with a hint), Race the Sunset (board
## steering, the pedal pad held uphill, lanterns, the rest) and Firefly Bridge
## (a board and a held hand), ending with the map piece and memory chip.
const Library = preload("res://games/pegboard/scripts/peg_library.gd")
const Chase = preload("res://games/journey/scripts/chase_view.gd")
const BOARDS := {
	"A": [Vector2(-18.5, -19.5), Vector2(-2.5, 22.5), Vector2(15.0, -2.5)],
	"B": [Vector2(22.5, 20.0), Vector2(-30.0, -3.0), Vector2(16.5, -22.5)],
}
const DT := 0.05
var ids := 500
var down: Dictionary = {}


func _initialize() -> void:
	call_deferred("run")


func run_for(g, secs: float) -> void:
	var t := 0.0
	while t < secs:
		g.tracker.update(DT)
		g._process(DT)
		t += DT


func tap(g, at: Vector2) -> void:
	ids += 1
	g.tracker._down(ids, at)
	g.tracker.update(DT)
	g.tracker._up(ids)


func raw(g, id: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = at
	e.pressed = pressed
	g._input(e)


func raw_drag(g, id: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = id
	e.position = at
	g._input(e)


func legs(board: String, centre: Vector2, deg: float) -> Array:
	var k := 1920.0 / Library.DEFAULT_WIDTH_MM
	var out := []
	for p: Vector2 in BOARDS[board]:
		out.append(centre + (Vector2(p.x, -p.y) * k).rotated(deg_to_rad(deg)))
	return out


func put(g, board: String, centre: Vector2, deg := 0.0) -> void:
	down[board] = []
	for p in legs(board, centre, deg):
		ids += 1
		g.tracker._down(ids, p)
		down[board].append(ids)


func turn(g, board: String, centre: Vector2, deg: float) -> void:
	var pts := legs(board, centre, deg)
	for i in 3:
		g.tracker._contacts[down[board][i]].pos = pts[i]


func lift(g, board: String) -> void:
	for i in down.get(board, []):
		g.tracker._up(i)
	down.erase(board)


func record_boards(lib) -> void:
	lib.clear()
	var k := 1920.0 / Library.DEFAULT_WIDTH_MM
	for i in 2:
		var pts: Array[Vector2] = []
		for p: Vector2 in BOARDS[["A", "B"][i]]:
			pts.append(Vector2(900, 500) + Vector2(p.x, -p.y) * k)
		var r: Dictionary = lib.record(["cup", "cone"][i], pts, 1.0 / k)
		assert(r.get("slot", "") == ["A", "B"][i], str(r))


func start(g, index: int) -> void:
	g.shell.choose_level(index)
	g.shell.begin()
	run_for(g, 0.2)
	assert(g.level != null and g.level_index == index, "level %d started" % index)


## How far to steer (-1..1) to meet the next coin, or the trail ahead.
func steer_goal(g, lv) -> float:
	var chase = g.chase
	var aim: float = chase.road_x(chase.scroll + Chase.HERO_Z + 1.5)
	for c in lv.coins:
		if c.state == "" and c.s - chase.scroll > Chase.HERO_Z:
			aim = c.x
			break
	return clampf((aim - lv.bike_x) * 2.0, -1.0, 1.0)


func run() -> void:
	Library.persist = false
	root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://games/journey/scenes/journey.tscn")
	for i in 3:
		await process_frame
	var g = current_scene
	g.set_process(false)
	g.tracker.set_process(false)
	g.shell.auto_fullscreen = false
	g.save.set_value("player", "hero", "meera")
	assert(g.chapter == 0)

	# ---- The chapter picker: all chapters remain available for direct practice.
	g.shell.extra_pressed.emit()
	var panel: Control = g.shell._game_panel
	assert(panel != null and not g.shell._start.visible)
	assert(not panel.get_node("Chapter8").disabled and not panel.get_node("Chapter2").disabled)
	panel.get_node("Chapter2").pressed.emit()
	await process_frame
	assert(g.chapter == 1 and g.shell._start.visible and g.shell._game_panel == null)
	assert(g.shell.levels[0] == "Chain Repair" and g.shell._cards.size() == 4)
	assert(g.shell.title.begins_with("Chapter 2"))

	# ---- Chain Repair: one wrong part, then every order right.
	start(g, 0)
	var lv = g.level
	var wrong_done := false
	var guard := 0
	while g.shell.state == "playing" and guard < 4000:
		guard += 1
		run_for(g, DT)
		if lv.phase != "input":
			continue
		var want: int = lv.order[lv.pos]
		if not wrong_done:
			wrong_done = true
			var other: int = (want + 1) % lv.parts.size()
			tap(g, lv.parts[other].pos)
			assert(lv.wrong == 1 and lv.phase == "show", "a wrong part shows the order again")
			continue
		tap(g, lv.parts[want].pos)
	assert(g.shell.state == "results", "Chain Repair ends")
	assert(lv.wrong == 1 and lv.round_index == 4)
	assert(int(g.save.get_value("best", "2_0", 0)) == 3)

	# ---- Tea-Hill Ride: steer with one finger; leave the first log until the hint.
	start(g, 1)
	lv = g.level
	assert(g.chase.curve_amp > 0.0, "the trail winds")
	raw(g, 17, Vector2(1270, 850), true)
	raw(g, 17, Vector2(1270, 65), false)
	assert(lv._touches.is_empty(), "releasing over the HUD must end steering")
	g.shell.pause()
	var paused_at: float = g._t
	run_for(g, 3.0)
	assert(g._t == paused_at, "pause does not consume play or rest time")
	g.shell.resume()
	raw(g, 5, Vector2(960, 900), true)
	guard = 0
	while g.shell.state == "playing" and guard < 6000:
		guard += 1
		raw_drag(g, 5, Vector2(960 + steer_goal(g, lv) * 420.0, 900))
		run_for(g, DT)
		for l in lv.logs:
			if l.state == "wait" and (l.hinted or l != lv.logs[0]):
				if l == lv.logs[0]:
					var stopped_x: float = lv.bike_x
					raw_drag(g, 5, Vector2(1450, 900))
					run_for(g, 0.4)
					assert(is_equal_approx(stopped_x, lv.bike_x), "stationary wheels cannot slide sideways")
				tap(g, lv._log_centre(l))
			elif l.state == "" and l != lv.logs[0] and l.s - g.chase.scroll < 7.0:
				tap(g, lv._log_centre(l))
	raw(g, 5, Vector2(960, 900), false)
	assert(g.shell.state == "results", "the ride ends")
	assert(lv.logs.all(func(l): return l.state == "passed"), "every log hopped")
	assert(lv.stats.hints >= 1, "the waiting log gave a hint")
	assert(float(lv.got) / lv.coins.size() > 0.7, "steering follows the coins: %d of %d" % [lv.got, lv.coins.size()])

	# ---- Race the Sunset: steer with a turning board; hold the pedal pad uphill.
	record_boards(g.lib)
	start(g, 2)
	lv = g.level
	var board_at := Vector2(1500, 650)
	put(g, "A", board_at, 0.0)
	run_for(g, 0.6)
	assert(g.tracker.present.has("A"))
	var holding := false
	guard = 0
	while g.shell.state == "playing" and g._rest.is_empty() and guard < 8000:
		guard += 1
		turn(g, "A", board_at, steer_goal(g, lv) * 35.0)
		var hill: Dictionary = lv._hill(g.chase.scroll + Chase.HERO_Z)
		if not hill.is_empty() and not holding:
			holding = true
			raw(g, 7, lv._pad_pos(hill), true)
		elif hill.is_empty() and holding:
			holding = false
			raw(g, 7, Vector2.ZERO, false)
		run_for(g, DT)
		for l in lv.logs:
			if l.state in ["", "wait"] and l.ready_at >= 0.0 and l.s - g.chase.scroll < 7.0:
				tap(g, lv._log_centre(l))
	lift(g, "A")
	assert(not g._rest.is_empty(), "chai rest after the sunset ride")
	assert(lv.hills.all(func(h): return h.held_s > 0.0), "every hill was pedalled")
	assert(lv.lanterns.filter(func(l): return l.lit).size() >= lv.lanterns.size() / 2, "lanterns lit")
	assert(g.chase.modulate.b > g.chase.modulate.r * 0.9 or g.chase.modulate != Color.WHITE, "the sky changed")
	run_for(g, 10.0)
	tap(g, Vector2(960, 540))
	run_for(g, 0.2)
	assert(g.shell.state == "results")
	assert(lv.stats.has("board_turn_deg") and lv.stats.has("uphill_hold_s"), "steering range and uphill hold are logged")

	# ---- Firefly Bridge: a board on one gap, a held hand on the next, and so on.
	start(g, 3)
	lv = g.level
	assert(g.chase.curve_amp == 0.0, "the bridge is straight")
	var by_board := 0
	var by_hand := 0
	guard = 0
	while lv.phase == "fix" and guard < 400:
		guard += 1
		run_for(g, 0.7)
		var at: Vector2 = lv._gap_centre(lv.active)
		var before: int = lv.fixed
		if by_board <= by_hand:
			put(g, "B", at, 20.0)
			run_for(g, 0.6)
			lift(g, "B")
			by_board += 1
		else:
			raw(g, 3, at, true)
			run_for(g, 0.5)
			assert(lv.fixed == before, "a short touch is not enough")
			run_for(g, 1.0)
			raw(g, 3, at, false)
			by_hand += 1
		assert(lv.fixed == before + 1, "a plank drops in")
	assert(lv.fixed == lv.GAPS and lv.phase == "ride")
	assert(lv.stats.get("boards", 0) >= 2 and lv.stats.get("holds", 0) >= 2)
	run_for(g, 8.0)
	assert(g.story.visible, "the chapter ending plays")
	for i in 2:
		run_for(g, 0.8)
		tap(g, Vector2(960, 540))
	run_for(g, 1.0)
	assert(lv.phase == "reward")
	run_for(g, 5.0)
	assert(g.shell.state == "results", "chapter 2 complete")
	assert(g.save.get_value("player", "chapter") == 2, "continue into Desert Highway")
	assert("map_piece_desert" in g.save.get_value("player", "items", []))

	print("PASS: Journey Home chapter 2: picker, Chain Repair, Tea-Hill Ride (finger, logs, hint), Race the Sunset (board, pedal, lanterns, rest), Firefly Bridge (board, hold), ending")
	quit()
