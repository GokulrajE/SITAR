extends "res://tests/test_journey_ch2.gd"
## Use real chapter buttons, shell, recognizer, raw touch events, story and saves
## for every activity from the harbour to the post-festival practice session.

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
	record_boards(g.lib)
	for chapter in range(3, 8):
		g.shell.extra_pressed.emit()
		var card = g.shell._game_panel.get_node("Chapter%d" % (chapter + 1))
		assert(not card.disabled)
		card.pressed.emit()
		await process_frame
		assert(g.chapter == chapter)
		for index in g.CHAPTERS[chapter].levels.size():
			start(g, index)
			var lv = g.level
			assert(g.soundscape.music.playing and g.soundscape.environment.playing)
			assert(g.soundscape.music.stream.loop and g.soundscape.environment.stream.loop)
			if chapter == 3 and index == 1:
				run_for(g, 3.1)
				var float_at: Vector2 = lv.target()
				raw(g, 91, float_at, true)
				run_for(g, 1.4)
				g.shell.pause()
				assert(g.soundscape.music.stream_paused and g.soundscape.environment.stream_paused)
				raw(g, 91, float_at, false)
				g.shell.resume()
				assert(not g.soundscape.environment.stream_paused)
				run_for(g, 0.3)
				assert(lv.cursor == 0 and lv.holder == "", "pausing cancels the bite")
				raw(g, 92, float_at, true)
				raw(g, 92, float_at, false)
				assert(lv.cursor == 0 and lv.mistakes == 1, "an early lift retries the fish")
			var iterations := 0
			while g.level != null and iterations < 200:
				iterations += 1
				await process_frame
				if g.story.visible:
					run_for(g, 30)
				elif not g._rest.is_empty():
					run_for(g, 27)
				elif lv.phase == "plan":
					assert(lv.selected == [0, 2, 4])
					tap(g, lv.SLOTS[5])
					tap(g, Vector2(960, 995))
				elif lv.phase == "show":
					run_for(g, 9)
				elif lv.phase == "active":
					run_for(g, 0.4)
					play_gesture(g, lv)
				else:
					run_for(g, 0.65)
			assert(g.shell.state == "results", "Failed to finish %s" % g.level_name())
			assert(not g.soundscape.music.playing and not g.soundscape.environment.playing)
			assert(g._best(chapter, index) > 0 and not lv.stats.actions.is_empty())
			if index == g.CHAPTERS[chapter].levels.size() - 1 and chapter < 7:
				assert(g.shell._next.text == "Next chapter" and g.shell._next.visible)
				g.shell._next.pressed.emit()
				assert(g.chapter == chapter + 1 and g.level_index == 0 and g.level != null)
				g._stop()
			g.shell._show("start")
			await process_frame
		print("PASS: complete chapter ", chapter + 1)
	for item in ["foam_cannon", "kestrel", "memory_chip_4", "memory_chip_5", "memory_chip_6", "memory_chip_7", "village_well", "festival_complete"]:
		assert(item in g.save.get_value("player", "items"))
	for seed_name in ["water","air","forest"]:
		assert(seed_name in g.save.get_value("player", "seeds"))
	assert(g.save.get_value("farm","families") == 2)
	assert(g.save.get_value("practice","tasks") == [0,2,4,5])
	assert(g.save.get_value("practice","last_day") == Time.get_date_string_from_system())
	print("PASS: story endings, chapter rewards, home practice and returning families")
	quit()

func play_gesture(g, lv) -> void:
	if lv.phase != "active":
		return
	var at: Vector2 = lv.target()
	var mode: String = lv.task.kind
	match mode:
		"islands":
			var desired: int = lv.task.route[lv.cursor] - 1
			while roundi(lv.vehicle_lane) != desired:
				tap(g, lv.SLOTS[3 if desired < lv.vehicle_lane else 5])
			tap(g, lv.SLOTS[4])
		"turn":
			var deg: float = lv.task.route[lv.cursor]
			if lv.cursor == 0:
				put(g, "A", lv.DIAL)
				run_for(g, 0.7)
				turn(g, "A", lv.DIAL, deg)
				run_for(g, 0.3)
				lift(g, "A")
				run_for(g, 0.7)
			else:
				var start_arm := Vector2.UP.rotated(lv.aim_angle) * 155
				raw(g, 77, lv.DIAL + start_arm, true)
				raw_drag(g, 77, lv.DIAL + Vector2.UP.rotated(deg_to_rad(deg)) * 155)
				run_for(g, 0.4)
				raw(g, 77, lv.DIAL, false)
		"steer", "aim":
			var x := 960 + 420 * (int(lv.task.route[lv.cursor]) - 1)
			raw(g, 77, Vector2(x, 965), true)
			run_for(g, 0.4)
			if mode == "aim":
				tap(g, at)
			raw(g, 77, Vector2(x, 965), false)
		"place","lift","hold","fish":
			if lv.cursor == 0:
				put(g, "A", at)
				run_for(g, 2.0)
				lift(g, "A")
				run_for(g, 0.7)
			else:
				raw(g, 77, at, true)
				run_for(g, 1.6)
				raw(g, 77, at, false)
		"shield":
			if lv.task.route[lv.cursor] == 1:
				g.tracker._down(77, at)
			run_for(g, 2.5)
			g.tracker._up(77)
		"sweep":
			raw(g, 77, at, true)
			while lv.phase == "active" and lv.cursor > 0:
				raw_drag(g, 77, lv.target())
			raw(g, 77, at, false)
		_:
			tap(g, at)
