extends "res://games/journey/scripts/level.gd"

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const DesertPanel = preload("res://games/journey/scripts/desert_panel.gd")
const STONES := [Vector2(545, 615), Vector2(815, 720), Vector2(1085, 810), Vector2(1355, 895)]
const ROUTES := [[0, 1], [1, 3, 2], [0, 2, 1, 3]]
const BEAT := 1.0
var flight := 0
var cursor := 0
var since := 0.0
var phase := "show"
var retries := 0

func begin() -> void:
	stats["replays"] = 0
	game.kili.say("Sona found steps beneath the sand!")
	_show()

func _show() -> void:
	cursor = 0
	since = t + 0.6
	phase = "show"
	game.shell.set_status("Watch Sona's steps")

func step(delta: float) -> void:
	t += delta
	if phase == "show" and t - since >= ROUTES[flight].size() * BEAT:
		phase = "repeat"
		since = t
		game.shell.set_status("Touch the stones in the same order")
		game.kili.say("Your turn. Follow the same steps.")

func tap(p: Vector2) -> void:
	if phase != "repeat":
		return
	for i in STONES.size():
		if p.distance_to(STONES[i]) > 100:
			continue
		if i != ROUTES[flight][cursor]:
			stats.replays += 1
			retries += 1
			hint()
			game.kili.encourage("Watch Sona show you again.")
			_show()
			return
		record(p, t - since)
		since = t
		cursor += 1
		game.play_sound("pop")
		if cursor == ROUTES[flight].size():
			flight += 1
			retries = 0
			if flight == ROUTES.size():
				phase = "rest"
				game.rest(_ending, "Raman fixed this jeep thirty years ago.")
			else:
				_show()
		return

func _ending() -> void:
	phase = "story"
	game.story.done.connect(_reward, CONNECT_ONE_SHOT)
	game.story.play([
		{"picture": "story/p3_end", "text": "Deep in the stepwell, Sona guards a seed as bright as the sun."},
		{"picture": "story/p3_end", "speaker": "Rao Uncle", "text": "Gold for a boat! And look, another piece of Kili's memory."}
	])

func _reward() -> void:
	game.save_seed("sun")
	game.save_item("memory_chip_3")
	if "stepwell_gold" not in game.save.get_value("player", "items", []):
		game.save_item("stepwell_gold")
		game.coins += 10
	game.play_sound("win")
	finished.emit(maxi(1, 3 - int(stats.hints)), "Chapter 3 complete!", "Seed of Sun earned · treasure recovered · memory chip 3")

func draw(canvas: Control) -> void:
	Sheet.draw_cover(canvas, Sheet.tex("world/c3_stepwell"), Vector2(1920, 1080))
	if phase not in ["show", "repeat"]:
		return
	var lit := -1
	var elapsed := t - since
	if phase == "show" and elapsed >= 0 and int(elapsed / BEAT) < ROUTES[flight].size() and fmod(elapsed, BEAT) < 0.72:
		lit = ROUTES[flight][int(elapsed / BEAT)]
	elif phase == "repeat" and retries >= 2:
		lit = ROUTES[flight][cursor]
	for i in STONES.size():
		DesertPanel.pad(canvas, STONES[i], 100, str(i + 1), i == lit)
	if lit >= 0:
		# Sona is the second guardian on the five-guardian strip.
		var guardians := Sheet.tex("cast/guardians_gift")
		var cell := Vector2(guardians.get_width() / 5.0, guardians.get_height())
		canvas.draw_texture_rect_region(guardians, Rect2(STONES[lit] - Vector2(85, 230), Vector2(170, 170)), Rect2(Vector2(cell.x, 0), cell))
