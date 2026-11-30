extends "res://games/journey/scripts/level.gd"
## Six Chests: Kili shows a key; tap the chest with the same carving (visual search).
## Rounds grow from three chests to six. A wrong chest only wobbles; after two looks
## the right chest glows. The last chest holds the gate key.

const Sheet = preload("res://games/journey/scripts/sheet.gd")

const ROUNDS := [3, 3, 4, 4, 6, 6]
const LAYOUT := {
	3: [[560, 820, 1.0], [960, 820, 1.0], [1360, 820, 1.0]],
	4: [[420, 820, 1.0], [780, 820, 1.0], [1140, 820, 1.0], [1500, 820, 1.0]],
	6: [[560, 610, 0.85], [960, 610, 0.85], [1360, 610, 0.85], [560, 860, 1.0], [960, 860, 1.0], [1360, 860, 1.0]],
}
const SIDE := 330.0
const KEY_AT := Vector2(960, 300)
const SYMBOLS := ["leaf", "sun", "wave", "feather", "seed", "flower"]

var round_index := -1
var chests: Array = []        # {symbol, pos, scale, born, shake, open_at}
var target := -1
var found := 0
var wrong := 0
var wrong_this_round := 0
var ready_at := 0.0
var next_at := -1.0
var ending := -1.0
var _rng := RandomNumberGenerator.new()


func uses_chase() -> bool:
	return true


func begin() -> void:
	_rng.randomize()
	game.chase.target_speed = 0.0
	game.chase.speed = 0.0
	game.kili.say("The gate key is in a chest.")
	next_at = 1.2
	_status()


func step(delta: float) -> void:
	t += delta
	for c in chests:
		c.shake = maxf(0.0, c.shake - delta)
	if next_at >= 0.0 and t >= next_at:
		next_at = -1.0
		if round_index + 1 >= ROUNDS.size():
			_end()
		else:
			_new_round()
	if ending >= 0.0 and t - ending > 3.0:
		ending = INF
		finished.emit(_stars(), "Gate key found!", "%d chests  •  %s" % [found,
			"no extra looks" if wrong == 0 else "%d extra look%s" % [wrong, "" if wrong == 1 else "s"]])


func _new_round() -> void:
	round_index += 1
	wrong_this_round = 0
	var n: int = ROUNDS[round_index]
	var last := target
	var options := range(6).filter(func(s): return s != last)
	target = options[_rng.randi() % options.size()]
	var symbols := [target]
	var rest := range(6).filter(func(s): return s != target)
	rest.shuffle()
	symbols.append_array(rest.slice(0, n - 1))
	symbols.shuffle()
	chests.clear()
	var spots: Array = LAYOUT[n]
	for i in n:
		chests.append({"symbol": symbols[i], "pos": Vector2(spots[i][0], spots[i][1]), "scale": spots[i][2],
			"born": t + i * 0.08, "shake": 0.0, "open_at": -1.0})
	ready_at = t + 0.5
	if round_index == 1:
		game.kili.say("And this one?")
	elif round_index == 4:
		game.kili.say("Six chests now. Look closely.")
	_status()


func tap(p: Vector2) -> void:
	if next_at >= 0.0 or t < ready_at or ending >= 0.0:
		return
	for c in chests:
		if c.open_at >= 0.0:
			continue
		if p.distance_to(_centre(c)) < SIDE * c.scale * 0.42:
			if c.symbol == target:
				_open(c, p)
			else:
				_wrong(c)
			return


func _open(c: Dictionary, p: Vector2) -> void:
	c.open_at = t
	found += 1
	record(p, t - ready_at)
	game.play_sound("latch")
	game.collect("coin", _centre(c), 4)
	game.fx.burst("fx/fx_spark_pop_4x4", _centre(c) + Vector2(0, -60), 300.0, 20.0)
	if round_index < ROUNDS.size() - 1:
		game.kili.cheer(["Found it!", "Yes!", "Good eyes!", "Well done!", "Great!"][round_index % 5])
	next_at = t + 1.6
	_status()


func _wrong(c: Dictionary) -> void:
	c.shake = 0.5
	wrong += 1
	wrong_this_round += 1
	game.fx.burst("fx/fx_dust_4x4", _centre(c) + Vector2(0, 60), 260.0, 20.0)
	game.play_sound("soft")
	if wrong_this_round == 1:
		game.kili.encourage("Look at the key's shape.")
	elif wrong_this_round == 2:
		hint()
		game.kili.point("This one glows. Try it!")


func _end() -> void:
	ending = t
	chests.clear()
	game.kili.cheer("The gate key! To the gate!")
	game.fx.burst("fx/fx_confetti_4x4", Vector2(960, 540), 900.0, 16.0)
	game.play_sound("win")


func _centre(c: Dictionary) -> Vector2:
	var wobble: float = sin(c.shake * 40.0) * 16.0 * c.shake * 2.0
	return c.pos + Vector2(wobble, 0)


func _stars() -> int:
	return 3 if wrong <= 1 else (2 if wrong <= 4 else 1)


func _status() -> void:
	game.shell.set_status("Chest %d of %d" % [mini(found + 1, ROUNDS.size()), ROUNDS.size()])


func draw(canvas: Control) -> void:
	var sheet := Sheet.tex("world/c1_chests_4x4")
	for c in chests:
		var pop := clampf((t - c.born) / 0.3, 0.0, 1.0)
		if pop <= 0.0:
			continue
		var side: float = SIDE * c.scale * (0.6 + 0.4 * pop)
		var at := _centre(c)
		var opened: bool = c.open_at >= 0.0
		# Others fade once the right chest is open.
		var fade := pop
		if next_at >= 0.0 and not opened:
			fade *= clampf(1.0 - (t - (next_at - 1.6)) / 0.6, 0.0, 1.0)
		canvas.draw_set_transform(at + Vector2(0, side * 0.33), 0.0, Vector2(1.0, 0.22))
		canvas.draw_circle(Vector2.ZERO, side * 0.36, Color(0, 0, 0, 0.3 * fade))
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if wrong_this_round >= 2 and c.symbol == target and not opened:
			var k := 0.5 + 0.5 * sin(t * 5.0)
			canvas.draw_circle(at, side * (0.42 + 0.04 * k), Color(1, 0.85, 0.35, 0.35))
		Sheet.draw_centre(canvas, sheet, 13 if opened else c.symbol, at, side, Color(1, 1, 1, fade))
	if target >= 0 and ending < 0.0:
		_draw_key(canvas, sheet)


func _draw_key(canvas: Control, sheet: Texture2D) -> void:
	var a := clampf((t - ready_at + 0.5) / 0.4, 0.0, 1.0)
	var bob := sin(t * 2.0) * 6.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 0.98, 0.92, 0.95 * a)
	style.set_corner_radius_all(120)
	style.border_color = Color(Color("c8902a"), a)
	style.set_border_width_all(6)
	style.shadow_color = Color(0, 0, 0, 0.25 * a)
	style.shadow_size = 12
	canvas.draw_style_box(style, Rect2(KEY_AT - Vector2(120, 120), Vector2(240, 240)))
	var pulse := 1.0 + (0.06 * sin(t * 6.0) if wrong_this_round > 0 else 0.0)
	Sheet.draw_centre(canvas, sheet, 6 + target, KEY_AT + Vector2(0, bob), 270.0 * pulse, Color(1, 1, 1, a))
