extends "res://tests/test_journey_ch2.gd"
## Uses the same simulated IR contacts and board templates as the Hill Trail test.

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
	g.save.set_value("player", "hero", "arun")
	g.shell.extra_pressed.emit()
	var button = g.shell._game_panel.get_node("Chapter3")
	assert(not button.disabled)
	button.pressed.emit()
	await process_frame
	assert(g.chapter == 2 and g.shell.levels.size() == 4)
	record_boards(g.lib)
	start(g, 0)
	await process_frame
	await process_frame
	var lv = g.level
	tap(g, lv.choice_pos(0))
	assert(lv.stats.wrong_answers == 1)
	for i in 2:
		put(g, "A", lv.TRAY)
		run_for(g, 0.7)
		lift(g, "A")
		run_for(g, 0.7)
	assert(lv.paid == 2)
	tap(g, lv.PAY)
	assert(lv.pump == 1)
	for answer in [0, 2, 1]:
		run_for(g, 0.6)
		tap(g, lv.choice_pos(answer))
	assert(g.shell.state == "results")
	start(g, 1)
	await process_frame
	await process_frame
	lv = g.level
	g.tracker._down(22, lv.PAD)
	run_for(g, 0.4)
	g.tracker._up(22)
	run_for(g, DT)
	assert(lv.stats.hints == 1 and lv.tank == 0)
	for target in lv.TARGETS:
		g.tracker._down(22, lv.PAD)
		run_for(g, (target + 0.1) * lv.FILL_SECONDS)
		g.tracker._up(22)
		run_for(g, DT)
	assert(g.shell.state == "results")
	start(g, 2)
	lv = g.level
	run_for(g, 8.0)
	await process_frame
	await process_frame
	assert(lv.waiting and lv.checkpoint == 0)
	put(g, "A", Vector2(960, 770))
	run_for(g, 0.7)
	turn(g, "A", Vector2(960, 770), -31)
	run_for(g, 1.0)
	assert(lv.checkpoint == 1)
	lift(g, "A")
	run_for(g, 0.8)
	var guard := 0
	while g.level != null and guard < 2000:
		guard += 1
		var at := Vector2(960 + 430 * int(lv.ROUTE[lv.checkpoint]), 929)
		raw(g, 91, at, true)
		raw(g, 91, at, false)
		run_for(g, DT)
	assert(g.shell.state == "results" and lv.stats.lanes.size() == 6)
	start(g, 3)
	lv = g.level
	run_for(g, 0.7)
	await process_frame
	await process_frame
	run_for(g, 3.0)
	tap(g, lv.STONES[3])
	assert(lv.stats.replays == 1)
	for route in lv.ROUTES:
		run_for(g, 5.0)
		for stone in route:
			tap(g, lv.STONES[stone])
	assert(not g._rest.is_empty())
	run_for(g, 10)
	tap(g, Vector2(960, 540))
	assert(g.story.visible)
	run_for(g, 24)
	assert(g.shell.state == "results")
	assert("sun" in g.save.get_value("player", "seeds", []))
	assert("memory_chip_3" in g.save.get_value("player", "items", []))
	assert("stepwell_gold" in g.save.get_value("player", "items", []))
	print("PASS: Journey Home chapter 3: board counting, arithmetic, fuel release, both steering inputs, stepwell, rest and rewards")
	quit()
