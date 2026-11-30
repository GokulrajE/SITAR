extends "res://games/journey/scripts/level.gd"
## Chain Repair: Kili lights bike parts one at a time; tap them in the same order
## (sequence memory). Orders grow from 3 to 5 parts. A wrong part only wobbles and
## Kili shows the order again; after two tries the next part glows.

const Sheet = preload("res://games/journey/scripts/sheet.gd")

const ROUNDS := [3, 3, 4, 4, 5]
## Parts on the bench: chain link, chain, gear ring, small gear, pedal, bell,
## spanner, oil can, bolt, nut (cells of c2_bike_parts_4x4).
const POOL := [0, 1, 2, 3, 4, 5, 7, 8, 10, 11]
const ON_BENCH := 6
const SIDE := 200.0
const ROW_Y := 850.0
const CHAIN_RING := Vector2(930, 430)
const STEP := 0.9                    # seconds per part while Kili shows the order
const LIT := 0.65

var round_index := -1
var parts: Array = []                # {cell, pos, shake, done_at}
var order: Array = []                # indices into parts
var pos := 0                         # how many of the order are done
var phase := "wait"                  # wait, show, input, between, end
var phase_at := 0.0
var wrong := 0
var wrong_this_round := 0
var _flying: Array = []              # {cell, from, at}
var _rng := RandomNumberGenerator.new()


func begin() -> void:
	_rng.randomize()
	game.kili.say("A rusty old bike! Let's fix it.")
	phase = "between"
	phase_at = 0.6
	_status()


func step(delta: float) -> void:
	t += delta
	for p in parts:
		p.shake = maxf(0.0, p.shake - delta)
	_flying = _flying.filter(func(f): return t - f.at < 0.7)
	match phase:
		"between":
			if t >= phase_at:
				if round_index + 1 >= ROUNDS.size():
					_end()
				else:
					_new_round()
		"show":
			if t - phase_at > order.size() * STEP + 0.2:
				phase = "input"
				phase_at = t
				if round_index == 0 and wrong_this_round == 0:
					game.kili.say("Your turn! Same order.")
		"end":
			if t - phase_at > 2.8:
				phase = "done"
				finished.emit(_stars(), "The bike is fixed!", "%d orders  •  %s" % [ROUNDS.size(),
					"no repeats needed" if wrong == 0 else "%d repeat%s" % [wrong, "" if wrong == 1 else "s"]])


func _new_round() -> void:
	round_index += 1
	wrong_this_round = 0
	var cells := POOL.duplicate()
	cells.shuffle()
	parts.clear()
	for i in ON_BENCH:
		parts.append({"cell": cells[i], "pos": Vector2(960 + (i - 2.5) * 180.0, ROW_Y), "shake": 0.0, "done_at": -1.0})
	var picks := range(ON_BENCH)
	picks.shuffle()
	order = picks.slice(0, ROUNDS[round_index])
	if round_index == 0:
		game.kili.say("Watch the order.")
	elif ROUNDS[round_index] > ROUNDS[round_index - 1]:
		game.kili.say("%d parts now. Watch!" % ROUNDS[round_index])
	_show_order()
	_status()


func _show_order() -> void:
	pos = 0
	for p in parts:
		p.done_at = -1.0
	phase = "show"
	phase_at = t + 0.6


## Which part Kili is lighting now, or -1.
func lit_part() -> int:
	if phase != "show":
		return -1
	var k := t - phase_at
	if k < 0.0:
		return -1
	var i := int(k / STEP)
	if i >= order.size() or fmod(k, STEP) > LIT:
		return -1
	return order[i]


func tap(p: Vector2) -> void:
	if phase != "input":
		return
	for i in parts.size():
		if p.distance_to(parts[i].pos) > SIDE * 0.5 or parts[i].done_at >= 0.0:
			continue
		if i == order[pos]:
			parts[i].done_at = t
			_flying.append({"cell": parts[i].cell, "from": parts[i].pos, "at": t})
			pos += 1
			record(p, t - phase_at)
			game.play_sound("metal")
			if pos >= order.size():
				game.play_sound("chime")
				game.collect("coin", CHAIN_RING, 3)
				game.fx.burst("fx/fx_spark_pop_4x4", CHAIN_RING, 320.0, 20.0, 0.5)
				game.kili.cheer(["Good memory!", "Perfect order!", "Well done!", "Yes!", "Brilliant!"][round_index % 5])
				phase = "between"
				phase_at = t + 1.6
				_status()
		else:
			parts[i].shake = 0.5
			wrong += 1
			wrong_this_round += 1
			game.play_sound("soft")
			if wrong_this_round >= 2:
				hint()
				game.kili.encourage("Watch again. The next one glows.")
			else:
				game.kili.encourage("Watch again.")
			_show_order()
		return


func _end() -> void:
	phase = "end"
	phase_at = t
	parts.clear()
	game.kili.cheer("The bike is ready! Let's ride.")
	game.fx.burst("fx/fx_confetti_4x4", Vector2(960, 540), 900.0, 16.0)
	game.play_sound("win")


func _stars() -> int:
	return 3 if wrong <= 1 else (2 if wrong <= 3 else 1)


func _status() -> void:
	game.shell.set_status("Repair %d of %d" % [mini(round_index + 1, ROUNDS.size()), ROUNDS.size()] if round_index >= 0 else "")


func draw(canvas: Control) -> void:
	Sheet.draw_cover(canvas, Sheet.tex("world/c2_repair_bench"), Vector2(1920, 1080))
	var sheet := Sheet.tex("world/c2_bike_parts_4x4")
	if not parts.is_empty():
		var cloth := StyleBoxFlat.new()
		cloth.bg_color = Color(1, 0.97, 0.9, 0.85)
		cloth.set_corner_radius_all(36)
		cloth.shadow_color = Color(0, 0, 0, 0.25)
		cloth.shadow_size = 12
		canvas.draw_style_box(cloth, Rect2(960 - 560, ROW_Y - 130, 1120, 260))
	var lit := lit_part()
	for i in parts.size():
		var p: Dictionary = parts[i]
		var at: Vector2 = p.pos + Vector2(sin(p.shake * 40.0) * 30.0 * p.shake, 0)
		var side := SIDE
		var tint := Color.WHITE
		if i == lit:
			side *= 1.18
			canvas.draw_circle(at, SIDE * 0.55, Color(1, 0.85, 0.35, 0.55))
		elif phase == "input" and wrong_this_round >= 2 and pos < order.size() and i == order[pos]:
			canvas.draw_circle(at, SIDE * (0.5 + 0.04 * sin(t * 6.0)), Color(1, 0.85, 0.35, 0.35))
		if p.done_at >= 0.0:
			tint = Color(1, 1, 1, 0.3)
		Sheet.draw_centre(canvas, sheet, p.cell, at, side, tint)
	for f in _flying:
		var k: float = clampf((t - f.at) / 0.6, 0.0, 1.0)
		Sheet.draw_centre(canvas, sheet, f.cell, f.from.lerp(CHAIN_RING, k * k), SIDE * (1.0 - 0.5 * k), Color(1, 1, 1, 1.0 - k * 0.6))
	if phase == "input":
		# Dots: how far along the order the player is.
		for i in order.size():
			var c := Vector2(960 + (i - (order.size() - 1) * 0.5) * 46.0, ROW_Y - 160)
			canvas.draw_circle(c, 15, Color("ffd27a") if i < pos else Color(1, 1, 1, 0.8))
			canvas.draw_arc(c, 15, 0, TAU, 24, Color(0.3, 0.2, 0.1, 0.6), 3, true)
