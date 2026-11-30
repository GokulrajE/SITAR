extends SceneTree
## Saves screenshots of Journey Home to user://shots/journey_*.png:
## the start screen, prologue, Kili's key, hero choice, Boulder Run, star rain,
## Spark Stones, the campfire rest, Six Chests and Shila's Gate.
## Run windowed (not headless):  godot --path . --script tests/capture_journey.gd
const Library = preload("res://games/pegboard/scripts/peg_library.gd")
const DT := 0.05


func _initialize() -> void:
	call_deferred("run")


func shot(name_: String) -> void:
	for i in 3:
		await process_frame
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/shots")
	var path := OS.get_user_data_dir() + "/shots/journey_" + name_ + ".png"
	root.get_texture().get_image().save_png(path)
	print("SAVED ", path)


func run_for(g, secs: float) -> void:
	var t := 0.0
	while t < secs:
		g.tracker.update(DT)
		g._process(DT)
		t += DT


func tap(g, at: Vector2) -> void:
	g.tracker._down(900, at)
	g.tracker.update(DT)
	g.tracker._up(900)


func start(g, index: int) -> void:
	g.shell.choose_level(index)
	g.shell.begin()
	run_for(g, 0.2)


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
	await shot("start")

	start(g, 0)
	run_for(g, 1.5)
	await shot("prologue")
	for i in 4:
		run_for(g, 0.8)
		tap(g, Vector2(960, 540))
	run_for(g, 2.2)
	await shot("wake")
	for i in 3:
		tap(g, g.level._kili_centre)
		run_for(g, 0.3)
	run_for(g, 1.2)
	await shot("wake_done")
	run_for(g, 4.5)
	run_for(g, 0.8)
	tap(g, Vector2(960, 540))
	run_for(g, 1.6)
	await shot("choice")
	tap(g, Vector2(640, 560))
	run_for(g, 2.0)

	start(g, 1)
	var lv = g.level
	var guard := 0
	while guard < 400 and not lv.boulders.any(func(b): return b.state == "wait"):
		run_for(g, DT)
		guard += 1
	run_for(g, 0.5)
	await shot("boulder_wait")
	tap(g, lv._screen(lv.boulders[0])[0])
	run_for(g, 0.25)
	await shot("boulder_hit")
	# Skip ahead to the star rain.
	guard = 0
	while guard < 4000 and lv.rain.is_empty():
		run_for(g, DT)
		guard += 1
		for b in lv._ready_boulders():
			if b.state == "wait":
				tap(g, lv._screen(b)[0])
	run_for(g, 2.0)
	await shot("star_rain")
	run_for(g, 1.5)
	await shot("running")

	start(g, 2)
	lv = g.level
	guard = 0
	while guard < 4000 and not lv.boulders.any(func(b): return b.big and b.state == "wait"):
		run_for(g, DT)
		guard += 1
		for b in lv._ready_boulders():
			if not b.big and b.state == "wait":
				tap(g, lv._screen(b)[0])
	run_for(g, 0.5)
	await shot("spark_big")
	g.rest(func(): pass, "Your sling is off. Good!")
	run_for(g, 4.0)
	await shot("rest")
	g._rest = {}

	start(g, 3)
	lv = g.level
	run_for(g, 2.0)
	await shot("chests_3")
	lv.round_index = 3
	lv.next_at = lv.t
	run_for(g, 1.0)
	await shot("chests_6")

	start(g, 4)
	lv = g.level
	run_for(g, 1.0)
	await shot("gate")
	lv.angles[0] = deg_to_rad(4.0)
	lv.hinted = true
	lv.angles[1] = deg_to_rad(50.0)
	run_for(g, 1.0)
	await shot("gate_ring2")
	lv.phase = "seed"
	lv.phase_at = lv.t
	run_for(g, 1.5)
	await shot("seed")

	# ---- Chapter 2
	g._open_chapters()
	await shot("chapters")
	g._pick_chapter(1)
	await shot("start_ch2")
	start(g, 0)
	lv = g.level
	guard = 0
	while guard < 200 and lv.lit_part() < 0:
		run_for(g, DT)
		guard += 1
	await shot("chain_show")
	run_for(g, 4.0)
	tap(g, lv.parts[lv.order[0]].pos)
	run_for(g, 0.2)
	await shot("chain_input")

	start(g, 1)
	lv = g.level
	run_for(g, 3.0)
	lv.steer = 0.6
	await shot("ride")
	guard = 0
	while guard < 2000 and not lv.logs.any(func(l): return l.state == "wait"):
		run_for(g, DT)
		guard += 1
	run_for(g, 0.6)
	await shot("ride_log")

	start(g, 2)
	lv = g.level
	guard = 0
	while guard < 3000 and lv._hill(g.chase.scroll + 1.3).is_empty():
		run_for(g, DT)
		guard += 1
		for l in lv.logs:
			if l.state == "wait": tap(g, lv._log_centre(l))
	run_for(g, 1.0)
	await shot("sunset_hill")
	g.chase.scroll = 200.0
	for l in lv.logs: l.state = "passed"
	for c in lv.coins: if c.s < 200.0: c.state = "got"
	for l in lv.lanterns: l.lit = true
	run_for(g, 1.0)
	await shot("sunset_dusk")

	start(g, 3)
	lv = g.level
	run_for(g, 1.5)
	await shot("bridge")
	lv.phase = "reward"
	lv.phase_at = lv.t
	run_for(g, 1.5)
	await shot("reward_ch2")
	quit()
