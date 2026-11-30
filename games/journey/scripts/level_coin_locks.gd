extends "res://games/journey/scripts/level.gd"

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const DesertPanel = preload("res://games/journey/scripts/desert_panel.gd")
const QUESTIONS := [
	["How many coins?", 2, [1, 2, 3]],
	["1 + 2 coins", 3, [3, 1, 2]],
	["4 − 3 coins", 1, [2, 3, 1]],
	["Fuel costs 5 coins. Rao has 3. How many more?", 2, [3, 2, 1]],
]
const TRAY := Vector2(920, 595)
const PAY := Vector2(1230, 595)
var pump := 0
var paid := 0
var ready_at := 0.0

func begin() -> void:
	stats["board_placements"] = 0
	stats["wrong_answers"] = 0
	game.kili.say("Old Ganga needs fuel. Unlock Rao's pump!")
	_status()

func step(delta: float) -> void:
	t += delta

func _status() -> void:
	game.shell.set_status("Pump lock %d of %d" % [pump + 1, QUESTIONS.size()])

func choice_pos(i: int) -> Vector2:
	return Vector2(650 + i * 310, 875)

func board_placed(_board: String, centre: Vector2) -> void:
	if t < ready_at or centre.distance_to(TRAY) > 125:
		return
	paid += 1
	stats.board_placements += 1
	record(centre)
	game.play_sound("click")

func tap(p: Vector2) -> void:
	if t < ready_at:
		return
	if paid > 0 and p.distance_to(PAY) <= 90:
		_answer(paid, p)
		return
	for i in 3:
		if p.distance_to(choice_pos(i)) <= 92:
			_answer(QUESTIONS[pump][2][i], p)
			return

func _answer(value: int, p: Vector2) -> void:
	var correct: bool = value == QUESTIONS[pump][1]
	record(p, t - ready_at)
	paid = 0
	if not correct:
		stats.wrong_answers += 1
		hint()
		game.kili.encourage("Let's count again.")
		return
	game.play_sound("chime")
	pump += 1
	if pump == QUESTIONS.size():
		finished.emit(maxi(1, 3 - int(stats.wrong_answers)), "Pumps unlocked!", "Rao can draw fuel for Old Ganga.")
		return
	ready_at = t + 0.45
	_status()

func draw(canvas: Control) -> void:
	Sheet.draw_cover(canvas, Sheet.tex("world/c3_fuel_station"), Vector2(1920, 1080))
	DesertPanel.label(canvas, Vector2(960, 365), QUESTIONS[pump][0], 1800, 54)
	if pump == 0:
		for i in 2:
			Sheet.draw_centre(canvas, Sheet.tex("rewards/coin_spin_4x4"), 0, Vector2(910 + i * 100, 442), 90)
	for i in 3:
		DesertPanel.pad(canvas, choice_pos(i), 92, str(QUESTIONS[pump][2][i]))
	if game.has_boards():
		DesertPanel.label(canvas, Vector2(960, 752), "Tap an answer, or place a board per coin and tap Pay", 1650, 40)
		DesertPanel.pad(canvas, TRAY, 125, str(paid))
		DesertPanel.pad(canvas, PAY, 90, "Pay", paid > 0)
	else:
		DesertPanel.label(canvas, Vector2(960, 735), "Tap the answer", 900, 44)
