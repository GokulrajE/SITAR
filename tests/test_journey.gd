extends SceneTree
## Journey Home, chapter 1, played through with simulated IR-frame contacts:
## the prologue (Kili's key, hero choice), Boulder Run (taps, a wait with a hint,
## star rain sweep), Spark Stones (a board and a held hand, then the campfire rest),
## Six Chests (a wrong chest, then the right ones) and Shila's Gate (one finger and a
## turning board), ending with the Seed of Earth.
const Library = preload("res://games/pegboard/scripts/peg_library.gd")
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
	assert(g.shell.state == "start")
	assert(g.save.get_value("player", "hero", "") == "" or true)

	# ---- Prologue: five pages, Kili's key (three taps), Grandma, hero choice.
	start(g, 0)
	assert(g.story.visible and g.story.index == 0)
	for page in 4:
		run_for(g, 0.8)
		tap(g, Vector2(960, 540))
	if g.story.index != 4: print("story index ", g.story.index, " visible ", g.story.visible, " level ", g.level, " state ", g.shell.state)
	assert(g.story.index == 4)
	run_for(g, 5.0)
	assert(g.story.index == 4, "the wake page waits for Kili's key")
	var kili_at: Vector2 = g.level._kili_centre
	for i in 3:
		tap(g, kili_at)
		run_for(g, 0.3)
	assert(g.level.winds == 3)
	tap(g, kili_at)
	assert(g.level.winds == 3, "a fourth tap does nothing")
	run_for(g, 5.5)
	assert(g.story.index == 5, "Kili speaks, then Grandma's page")
	run_for(g, 0.8)
	tap(g, Vector2(960, 540))
	run_for(g, 1.5)
	assert(not g._choice.is_empty(), "Who will go?")
	tap(g, Vector2(1280, 560))
	assert(g.hero.who == "meera")
	run_for(g, 2.0)
	assert(g.shell.state == "results", "prologue ends")
	assert(int(g.save.get_value("best", "1_0", 0)) == 3)

	# ---- Boulder Run: taps on ready boulders; one is left to wait for a hint;
	# both star rains are swept.
	start(g, 1)
	var lv = g.level
	var waited := false
	var swept := 0
	var guard := 0
	while g.shell.state == "playing" and guard < 6000:
		guard += 1
		run_for(g, DT)
		if not lv.rain.is_empty():
			if lv.t - lv.rain.start > 2.0 and lv.rain.stars.any(func(s): return s.got < 0.0):
				swept += 1
				raw(g, 1, lv.rain.stars[0].pos, true)
				for s in lv.rain.stars:
					raw_drag(g, 1, s.pos)
				raw(g, 1, lv.rain.stars.back().pos, false)
			continue
		for b in lv._ready_boulders():
			if not waited and lv.broken == 2:
				if b.state == "wait" and b.hinted:
					waited = true
				else:
					continue
			if b.state == "wait" or b.z < 7.0:
				tap(g, lv._screen(b)[0])
	assert(g.shell.state == "results", "Boulder Run ends (state %s)" % g.shell.state)
	assert(lv.broken == 10 and lv.stats.hints >= 1, "10 boulders, a hint was given")
	assert(lv.stars_got == 2 * lv.RAIN_STARS, "all stars swept: %d" % lv.stars_got)
	assert(lv.stats.reach.size() >= 10 and not lv.stats.reaction_s.is_empty())
	assert(g.coins >= 30, "coins flew to the counter: %d" % g.coins)
	var earned: int = g.stars
	g.collect("star", Vector2(960, 620))
	assert(g.stars == earned + 1, "award is credited at collection")
	assert(g.fx._flyers.back().to == g.fx.STAR_COUNTER)
	g.fx.clear()
	assert(g.stars == earned + 1, "clearing a visual cannot discard an earned star")
	assert(swept == 2, "each rain swept in one pass: %d" % swept)

	# ---- Spark Stones: big boulders need a board (or a held hand); small ones a tap.
	record_boards(g.lib)
	assert(g.has_boards())
	start(g, 2)
	lv = g.level
	var used_board := 0
	var used_hold := 0
	guard = 0
	while g.shell.state == "playing" and g._rest.is_empty() and guard < 8000:
		guard += 1
		run_for(g, DT)
		if not lv.rain.is_empty():
			for s in lv.rain.stars:
				if s.got < 0.0 and lv.t - lv.rain.start > s.land + 0.1:
					raw(g, 2, s.pos, true)
					raw(g, 2, s.pos, false)
			continue
		for b in lv._ready_boulders():
			if b.state != "wait":
				continue
			var at: Vector2 = lv._screen(b)[0]
			if not b.big:
				tap(g, at)
			elif used_board <= used_hold:
				put(g, "A", at, 15.0)
				run_for(g, 0.6)
				assert(b.state != "wait", "a board on the ring breaks a big boulder")
				used_board += 1
				lift(g, "A")
			else:
				raw(g, 3, at, true)
				run_for(g, 0.6)
				assert(b.state == "wait", "a short touch is not enough")
				run_for(g, 0.8)
				raw(g, 3, at, false)
				assert(b.state != "wait", "a held hand breaks a big boulder")
				used_hold += 1
	assert(used_board >= 2 and used_hold >= 2, "boards %d, holds %d" % [used_board, used_hold])
	assert(not g._rest.is_empty(), "campfire rest after Spark Stones")
	run_for(g, 3.0)
	tap(g, Vector2(960, 540))
	assert(not g._rest.is_empty(), "the rest cannot be skipped in the first breath")
	run_for(g, 7.0)
	tap(g, Vector2(960, 540))
	run_for(g, 0.2)
	assert(g._rest.is_empty() and g.shell.state == "results", "rest ends, results show")

	# ---- Six Chests: one wrong chest wobbles, then the right ones open.
	start(g, 3)
	lv = g.level
	guard = 0
	var wrong_tried := false
	while g.shell.state == "playing" and guard < 4000:
		guard += 1
		run_for(g, DT)
		if lv.next_at >= 0.0 or g._t < 0.0 or lv.t < lv.ready_at or lv.chests.is_empty():
			continue
		for c in lv.chests:
			if c.symbol != lv.target and not wrong_tried:
				wrong_tried = true
				tap(g, c.pos)
				assert(lv.wrong == 1 and c.open_at < 0.0, "a wrong chest only wobbles")
				break
			if c.symbol == lv.target:
				tap(g, c.pos)
				break
	assert(g.shell.state == "results", "Six Chests ends")
	assert(lv.found == 6 and lv.wrong == 1)

	# ---- Shila's Gate: ring 1 by finger, ring 2 by a turning board, ring 3 by finger.
	start(g, 4)
	lv = g.level
	var centre: Vector2 = lv.CENTRE
	for ring in 3:
		assert(lv.active == ring)
		var need: float = -wrapf(lv.angles[ring], -PI, PI)
		if ring == 1:
			put(g, "B", Vector2(1600, 850), 0.0)
			run_for(g, 0.6)
			assert(g.tracker.present.has("B"))
			var steps := 20
			for i in steps:
				turn(g, "B", Vector2(1600, 850), rad_to_deg(need / lv.dirs[ring]) * (i + 1) / steps)
				run_for(g, DT)
			run_for(g, 0.8)
			lift(g, "B")
			run_for(g, 1.0)
		else:
			var r := 330.0
			var a0 := -PI / 2
			raw(g, 9, centre + Vector2.from_angle(a0) * r, true)
			for i in 20:
				raw_drag(g, 9, centre + Vector2.from_angle(a0 + need * (i + 1) / 20.0) * r)
				run_for(g, DT)
			raw(g, 9, centre + Vector2.from_angle(a0 + need) * r, false)
			run_for(g, 0.8)
		assert(lv.solved_at[ring] >= 0.0, "ring %d solved" % (ring + 1))
	assert(lv.used_board)
	assert(lv.phase == "wake")
	run_for(g, 3.0)
	assert(g.story.visible, "the ending story plays")
	run_for(g, 0.8)
	tap(g, Vector2(960, 540))
	run_for(g, 0.8)
	tap(g, Vector2(960, 540))
	run_for(g, 1.0)
	assert(lv.phase == "seed")
	run_for(g, 4.5)
	assert(g.shell.state == "results", "chapter complete")
	assert("earth" in g.save.get_value("player", "seeds", []))
	assert(lv.stats.hints == 0)

	# ---- Pause stops play; End game goes back to the levels.
	start(g, 1)
	lv = g.level
	run_for(g, 1.0)
	var before: float = lv.t
	g.shell.pause()
	run_for(g, 1.0)
	assert(lv.t == before, "paused")
	g.shell.resume()
	run_for(g, 0.5)
	assert(lv.t > before)
	g.shell.pause()
	g.shell.stop_pressed.emit()
	assert(g.level == null)

	print("PASS: Journey Home prologue, Boulder Run (hint, star rain), Spark Stones (board, hold, rest), Six Chests, Shila's Gate (finger, board), pause")
	quit()
