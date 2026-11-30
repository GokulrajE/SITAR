extends "res://games/journey/scripts/level.gd"
## Shila's Gate: three stone rings on the tortoise's shell. Turn each ring until its
## arrow points up to the gold notch. Turn a standing board (its angle is read) or move
## one finger round the shell. With a board, the last ring turns the other way.
## Then Shila wakes and gives the Seed of Earth.

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const FONT := preload("res://assets/fonts/Nunito-SemiBold.ttf")

const CENTRE := Vector2(960, 560)
const OUTER := 820.0                 # the shell's outer track, px across
## Each ring in c1_gate_rings: centre and diameter in the picture.
const RINGS := [
	{"c": Vector2(450.5, 496), "d": 859.0},
	{"c": Vector2(1221.0, 507), "d": 631.0},
	{"c": Vector2(1795.0, 522), "d": 465.0},
]
const SNAP := deg_to_rad(6.0)
const SETTLE := 0.5
const HINT_AFTER := 15.0

var angles := [0.0, 0.0, 0.0]
var dirs := [1.0, 1.0, -1.0]         # how a turning board moves each ring
var active := 0
var active_since := 0.0
var settle := 0.0
var hinted := false
var solved_at := [-1.0, -1.0, -1.0]
var phase := "turn"                  # turn, wake, story, seed
var phase_at := 0.0
var used_board := false
var _board_angle: Dictionary = {}    # board -> last angle
var _finger := -1
var _finger_angle := 0.0
var _touch_count := 0
var _rng := RandomNumberGenerator.new()


func begin() -> void:
	_rng.randomize()
	var side_sign := 1.0 if _rng.randf() < 0.5 else -1.0
	angles[0] = side_sign * deg_to_rad(_rng.randf_range(55, 85))
	angles[1] = -side_sign * deg_to_rad(_rng.randf_range(60, 95))
	angles[2] = side_sign * deg_to_rad(_rng.randf_range(60, 100))
	game.kili.say("Turn my rings, little one. Slowly.")
	active_since = 0.0
	_status()


func step(delta: float) -> void:
	t += delta
	match phase:
		"turn":
			_read_boards()
			_check_ring(delta)
		"wake":
			game.shake(0.04)
			if t - phase_at > 2.6:
				phase = "story"
				game.story.done.connect(_on_story_done, CONNECT_ONE_SHOT)
				game.story.play([
					{"picture": "story/p1_end", "text": "Shila the tortoise gives you the Seed of Earth."},
					{"picture": "story/p1_end", "speaker": "Kili", "text": "I remember! Raman carved these rings."},
				])
		"seed":
			if t - phase_at > 4.0:
				phase = "done"
				game.save_seed("earth")
				finished.emit(_stars(), "Chapter 1 complete!", "Seed of Earth  •  the old bicycle waits in the gatehouse")


func _check_ring(delta: float) -> void:
	var off := absf(wrapf(angles[active], -PI, PI))
	if off < SNAP:
		settle += delta
		if settle >= SETTLE:
			_solve()
	else:
		settle = 0.0
	if not hinted and t - active_since > HINT_AFTER:
		hinted = true
		hint()
		game.kili.point("Turn it slowly. Follow the arrow.")


func _solve() -> void:
	angles[active] = 0.0
	solved_at[active] = t
	record(CENTRE, t - active_since)
	game.play_sound("chime")
	game.shake(0.15)
	game.fx.burst("fx/fx_dust_4x4", CENTRE + Vector2(0, -_size(active) * 0.5), 300.0, 18.0)
	active += 1
	settle = 0.0
	hinted = false
	active_since = t
	if active >= 3:
		phase = "wake"
		phase_at = t
		game.kili.cheer("She's waking up!")
		game.play_sound("win")
		game.shell.set_status("")
		return
	if active == 1:
		game.kili.cheer("One ring! Now the next.")
	else:
		game.kili.cheer("Last ring turns the other way!" if used_board else "Last ring! Slowly.")
	_status()


## A standing board turns the active ring by as much as the board turns.
func _read_boards() -> void:
	var present: Dictionary = game.tracker.present
	for board in _board_angle.keys():
		if not present.has(board):
			_board_angle.erase(board)
	for board in present:
		var a: float = present[board].angle
		if _board_angle.has(board):
			var d := wrapf(a - float(_board_angle[board]), -PI, PI)
			if absf(d) > deg_to_rad(0.4):          # ignore frame noise
				angles[active] += d * dirs[active]
				used_board = true
				_board_angle[board] = a
		else:
			_board_angle[board] = a
		break                                      # one board turns the ring


func touch(id: int, p: Vector2, down: bool) -> void:
	_touch_count = maxi(0, _touch_count + (1 if down else -1))
	if down and _finger < 0 and game.tracker.present.is_empty() and p.distance_to(CENTRE) > 70.0:
		_finger = id
		_finger_angle = (p - CENTRE).angle()
	elif not down and id == _finger:
		_finger = -1


func drag(id: int, p: Vector2) -> void:
	if phase != "turn" or id != _finger or _touch_count > 1 or not game.tracker.present.is_empty():
		return
	if p.distance_to(CENTRE) < 70.0:
		return
	var a := (p - CENTRE).angle()
	angles[active] += wrapf(a - _finger_angle, -PI, PI)
	_finger_angle = a


func _on_story_done() -> void:
	phase = "seed"
	phase_at = t
	game.play_sound("chime")


func _size(i: int) -> float:
	return OUTER * RINGS[i].d / RINGS[0].d


func _status() -> void:
	game.shell.set_status("Ring %d of 3" % (active + 1))


func _stars() -> int:
	return 3 if stats.hints == 0 else (2 if stats.hints <= 2 else 1)


# --------------------------------------------------------------- drawing ---

func draw(canvas: Control) -> void:
	Sheet.draw_cover(canvas, Sheet.tex("world/c1_gate_lock"), Vector2(1920, 1080))
	var rings := Sheet.tex("world/c1_gate_rings")
	for i in 3:
		var side := _size(i) * 1.12
		var src_side: float = RINGS[i].d * 1.12
		var src := Rect2(RINGS[i].c - Vector2.ONE * src_side * 0.5, Vector2.ONE * src_side)
		var tint := Color.WHITE
		if phase == "turn" and i > active:
			tint = Color(0.82, 0.82, 0.82)
		if phase in ["wake", "story", "seed"]:
			var k := 0.5 + 0.5 * sin((t - phase_at) * 5.0 - i)
			tint = Color(1.0 + 0.25 * k, 1.0 + 0.2 * k, 1.0)
		canvas.draw_set_transform(CENTRE, angles[i], Vector2.ONE)
		canvas.draw_texture_rect_region(rings, Rect2(-Vector2.ONE * side * 0.5, Vector2.ONE * side), src, tint)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if phase == "turn":
		_draw_active(canvas)
		_draw_notch(canvas)
		_draw_boards(canvas)
	if phase == "seed":
		_draw_seed(canvas)


func _draw_active(canvas: Control) -> void:
	# A teal outline on the ring being turned.
	var r := _size(active) * 0.5
	var k := 0.5 + 0.5 * sin(t * 3.0)
	canvas.draw_arc(CENTRE, r + 6, 0, TAU, 128, Color(0.3, 0.85, 0.8, 0.45 + 0.3 * k), 8, true)
	if hinted:
		# An arrow along the ring showing which way to turn.
		var a: float = wrapf(angles[active], -PI, PI)
		var way := -signf(a)
		var start := -PI / 2 + a
		var end := start + way * minf(absf(a), 1.2)
		canvas.draw_arc(CENTRE, r - 40, minf(start, end), maxf(start, end), 48, Color("ffd27a"), 14, true)
		var tip := CENTRE + Vector2.from_angle(end) * (r - 40)
		var dir := Vector2.from_angle(end + way * PI / 2)
		canvas.draw_colored_polygon(PackedVector2Array([tip + dir * 34, tip - dir.orthogonal() * 22, tip + dir.orthogonal() * 22]), Color("ffd27a"))


func _draw_notch(canvas: Control) -> void:
	# The gold notch above the shell: each ring's arrow turns to meet it.
	var off := absf(wrapf(angles[active], -PI, PI))
	var near := clampf(1.0 - off / deg_to_rad(25.0), 0.0, 1.0)
	# It sits just below the status pill, pointing down at the rings.
	var tip := CENTRE + Vector2(0, -OUTER * 0.5 + 4)
	var c := Color("ffd27a").lerp(Color("7dffb0"), near)
	if near > 0.0:
		canvas.draw_circle(tip + Vector2(0, -16), 34 + 10 * near, Color(0.5, 1.0, 0.7, 0.3 * near))
	canvas.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-24, -38), tip + Vector2(24, -38)]), c)
	canvas.draw_polyline(PackedVector2Array([tip, tip + Vector2(-24, -38), tip + Vector2(24, -38), tip]), Color(0.25, 0.15, 0.05), 4, true)


func _draw_boards(canvas: Control) -> void:
	for board in game.tracker.present:
		var b: Dictionary = game.tracker.present[board]
		var dial := Sheet.tex("ui/turn_dial")
		canvas.draw_texture_rect(dial, Rect2(b.centre - Vector2(150, 150), Vector2(300, 300)), false, Color(1, 1, 1, 0.9))
		var tip: Vector2 = b.centre + Vector2.from_angle(b.angle - PI / 2) * 110
		canvas.draw_line(b.centre, tip, Color("c0392b"), 10, true)
		canvas.draw_circle(b.centre, 14, Color("c0392b"))


func _draw_seed(canvas: Control) -> void:
	var k := clampf((t - phase_at) / 0.8, 0.0, 1.0)
	canvas.draw_rect(Rect2(0, 0, 1920, 1080), Color(0.02, 0.04, 0.03, 0.55 * k))
	var seeds := Sheet.tex("rewards/seeds_of_life")
	var cell := seeds.get_width() / 5.0
	var side := 380.0 * (0.6 + 0.4 * k)
	var at := Vector2(960, 470 - 30 * sin((t - phase_at) * 1.5))
	for i in 3:
		canvas.draw_circle(at, side * (0.45 + 0.12 * i) * (1.0 + 0.04 * sin(t * 3.0 + i)), Color(1, 0.9, 0.5, 0.12 * k))
	canvas.draw_texture_rect_region(seeds, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), Rect2(0, 0, cell, seeds.get_height() * 0.5),
		Color(1, 1, 1, k))
	var font := FONT
	canvas.draw_string_outline(font, Vector2(0, 780), "Seed of Earth", HORIZONTAL_ALIGNMENT_CENTER, 1920, 72, 12, Color(0, 0, 0, 0.6 * k))
	canvas.draw_string(font, Vector2(0, 780), "Seed of Earth", HORIZONTAL_ALIGNMENT_CENTER, 1920, 72, Color(Color("ffe08a"), k))
