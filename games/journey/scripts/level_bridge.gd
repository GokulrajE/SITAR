extends "res://games/journey/scripts/level.gd"
## Firefly Bridge: the last bridge before night has missing planks. Fireflies light
## one gap at a time; stand a board on it (or hold a hand on it) and a plank drops in.
## Then ride across, the chapter ending plays, and Kili finds a map piece and a
## memory chip.

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const Chase = preload("res://games/journey/scripts/chase_view.gd")
const Placer = preload("res://games/journey/scripts/placer.gd")

const NEAR_EDGE := 2.5               # where the ravine starts, ahead of the bike
const FAR_EDGE := 13.0
const PLANK_GAP := 0.85
const HALF := 1.7                    # half the bridge width
const GAP_SIDE := 0.85               # a gap's light sits left or right of the middle
const GAPS := 5
const HINT_AFTER := 8.0
const DUSK := Color(0.6, 0.58, 0.85)
const BIKE_FOOT := Vector2(960, 1070)

var s0 := 0.0                        # where the ravine starts along the road
var planks: Array = []               # {s, state: "ok", "gap", "fixed"}, fixed_at
var order: Array = []                # gap plank indices, in the order they light
var active := -1
var active_at := 0.0
var hinted := false
var fixed := 0
var phase := "fix"                   # fix, ride, story, reward
var phase_at := 0.0
var placer := Placer.new()
var _flies: Array = []
var _rng := RandomNumberGenerator.new()


func uses_chase() -> bool:
	return true


func begin() -> void:
	_rng.randomize()
	var chase = game.chase
	chase.target_speed = 0.0
	chase.speed = 0.0
	chase.modulate = DUSK
	s0 = chase.scroll + NEAR_EDGE
	chase.clear_props(NEAR_EDGE - 0.6, FAR_EDGE + 0.8)
	var s := s0 + 0.35
	while s < s0 + (FAR_EDGE - NEAR_EDGE) - 0.3:
		planks.append({"s": s, "state": "ok", "fixed_at": -1.0, "side": 0.0})
		s += PLANK_GAP
	# Gaps only where they are big enough to aim at (the near part of the bridge),
	# lit on the left or the right so they are not behind the rider.
	var near: Array = []
	for i in planks.size():
		if planks[i].s - s0 < 5.4 and i > 0:
			near.append(i)
	near.shuffle()
	order = near.slice(0, GAPS)
	order.shuffle()
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	for i in order:
		planks[i].state = "gap"
		planks[i].side = side * GAP_SIDE
		side = -side
	for i in 46:
		_flies.append(Vector3(_rng.randf_range(0, 1920), _rng.randf_range(420, 1000), _rng.randf() * TAU))
	game.kili.say("Missing planks! Fill the glowing gaps.")
	_next_gap()


func _next_gap() -> void:
	active = order[fixed] if fixed < order.size() else -1
	active_at = t + 0.6
	hinted = false
	_status()


func step(delta: float) -> void:
	t += delta
	var chase = game.chase
	placer.track(game.tracker.present, t)
	match phase:
		"fix":
			if active >= 0:
				var hit := placer.check([_target()], t)
				if not hit.is_empty():
					_fix(hit[1], hit[2])
				elif t - active_at > HINT_AFTER and not hinted:
					hinted = true
					hint()
					game.kili.point("Stand a board on the light." if game.has_boards() else "Hold your hand on the light.")
		"ride":
			chase.target_speed = 3.0
			if chase.scroll > s0 + FAR_EDGE - NEAR_EDGE + 1.0:
				chase.target_speed = 0.0
				phase = "story"
				game.story.done.connect(_on_story_done, CONNECT_ONE_SHOT)
				game.story.play([
					{"picture": "story/p2_end", "text": "Over the firefly bridge, just as night falls."},
					{"picture": "story/p2_end", "speaker": "Kili", "text": "Look! A town, and an old jeep!"},
				])
		"reward":
			if t - phase_at > 4.5:
				phase = "done"
				finished.emit(_stars(), "Chapter 2 complete!", "A map piece to the desert  •  memory chip 2")


func _target() -> Dictionary:
	return {"pos": _gap_centre(active), "radius": _radius(active), "ready_at": active_at}


func _fix(at: Vector2, how: String) -> void:
	var p: Dictionary = planks[active]
	p.state = "fixed"
	p.fixed_at = t
	fixed += 1
	record(at, t - active_at)
	stats[how + "s"] = int(stats.get(how + "s", 0)) + 1
	game.fx.burst("fx/fx_dust_4x4", _gap_centre(active), 300.0, 20.0, 0.2)
	game.collect("coin", _gap_centre(active), 2)
	game.play_sound("wood")
	game.shake(0.08)
	if fixed >= order.size():
		game.kili.cheer("The bridge holds! Ride on!")
		game.play_sound("win")
		phase = "ride"
		active = -1
		game.shell.set_status("")
	else:
		if fixed % 2 == 0:
			game.kili.cheer(["Good!", "Steady hands!", "Nearly there!"][fixed % 3])
		_next_gap()


func touch(id: int, p: Vector2, down: bool) -> void:
	placer.touch(id, p, down, t)


func drag(id: int, p: Vector2) -> void:
	placer.drag(id, p, t)


func _on_story_done() -> void:
	phase = "reward"
	phase_at = t
	game.save_item("map_piece_desert")
	game.save_item("memory_chip_2")
	game.play_sound("chime")


func _status() -> void:
	game.shell.set_status("Planks %d of %d" % [fixed, order.size()])


func _stars() -> int:
	return 3 if stats.hints == 0 else (2 if stats.hints <= 2 else 1)


# ---------------------------------------------------------------- screen ---

func _z(s: float) -> float:
	return s - game.chase.scroll


func _gap_centre(i: int) -> Vector2:
	var s: Vector3 = game.chase.project(planks[i].side, _z(planks[i].s))
	return Vector2(s.x, s.y)


func _radius(i: int) -> float:
	var s: Vector3 = game.chase.project(0.0, _z(planks[i].s))
	return maxf(120.0, HALF * s.z * 0.9)


# --------------------------------------------------------------- drawing ---

func draw(canvas: Control) -> void:
	var chase = game.chase
	var z_near := _z(s0)
	var z_far := _z(s0) + FAR_EDGE - NEAR_EDGE
	_draw_ravine(canvas, maxf(z_near, Chase.NEAR), z_far)
	for i in range(planks.size() - 1, -1, -1):
		_draw_plank(canvas, i)
	_draw_rails(canvas, z_near, z_far)
	if phase == "fix" and active >= 0 and t >= active_at:
		var c := _gap_centre(active)
		var pulse := 1.0 + 0.07 * sin(t * 5.0)
		var r := _radius(active)
		canvas.draw_circle(c, r * 0.8, Color(1, 0.9, 0.4, 0.18))
		Sheet.draw_centre(canvas, Sheet.tex("ui/target_ring_4x4"), Sheet.loop(t, 10.0), c, r * 1.9 * pulse)
		for h in placer.hold_progress(_target(), t):
			canvas.draw_arc(h[0], 90, -PI / 2, -PI / 2 + TAU * h[1], 48, Color("ffd27a"), 16, true)
	_draw_flies(canvas)
	Sheet.draw_foot(canvas, Sheet.tex("rides/bike_steer_4x4"), 7 if chase.speed < 0.2 else (7 + int(t * 6.0) % 2 * 8), BIKE_FOOT, 420.0,
		Color.WHITE, false, 40.0 / 512.0)
	if phase == "reward":
		_draw_reward(canvas)


func _draw_ravine(canvas: Control, z_near: float, z_far: float) -> void:
	if z_far <= Chase.NEAR:
		return
	var chase = game.chase
	var y_far: float = chase.project(0, z_far).y
	var y_near: float = chase.project(0, z_near).y
	var top := Color("5d6b45")              # the sunlit far wall
	var bottom := Color("0e2226")
	canvas.draw_polygon(PackedVector2Array([Vector2(-60, y_far), Vector2(1980, y_far), Vector2(1980, y_near), Vector2(-60, y_near)]),
		PackedColorArray([top, top, bottom, bottom]))
	# A river far below.
	var river := PackedVector2Array()
	var mid := lerpf(y_far, y_near, 0.55)
	for i in 33:
		var x := i * 60.0
		river.append(Vector2(x, mid + sin(x * 0.006 + t * 0.6) * 10.0))
	canvas.draw_polyline(river, Color(0.45, 0.7, 0.85, 0.45), 18.0, true)
	canvas.draw_polyline(river, Color(0.8, 0.92, 1.0, 0.35), 4.0, true)
	# Cliff edges.
	canvas.draw_rect(Rect2(-60, y_far - 3, 2040, 8), Color("5a3b22"))
	canvas.draw_rect(Rect2(-60, y_near - 10, 2040, 14), Color("6b4526"))


func _plank_quad(s: float, depth: float) -> PackedVector2Array:
	var chase = game.chase
	var z := _z(s)
	var a: Vector3 = chase.project(-HALF, z + depth)
	var b: Vector3 = chase.project(HALF, z + depth)
	var c: Vector3 = chase.project(HALF, z - depth)
	var d: Vector3 = chase.project(-HALF, z - depth)
	return PackedVector2Array([Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(c.x, c.y), Vector2(d.x, d.y)])


func _draw_plank(canvas: Control, i: int) -> void:
	var p: Dictionary = planks[i]
	var z := _z(p.s)
	if z < Chase.NEAR + 0.1 or p.state == "gap":
		return
	var drop := 0.0
	if p.state == "fixed":
		var k := clampf((t - p.fixed_at) / 0.35, 0.0, 1.0)
		drop = (1.0 - k * k) * -260.0
	var quad := _plank_quad(p.s, PLANK_GAP * 0.38)
	for j in 4:
		quad[j].y += drop
	var shade := 0.9 + 0.1 * sin(i * 2.7)
	canvas.draw_colored_polygon(quad, Color(0.72 * shade, 0.5 * shade, 0.28 * shade))
	canvas.draw_polyline(PackedVector2Array([quad[0], quad[1], quad[2], quad[3], quad[0]]), Color(0.25, 0.15, 0.08), 2.0, true)
	if p.state == "fixed" and t - p.fixed_at < 1.2:
		canvas.draw_colored_polygon(quad, Color(1, 0.9, 0.5, 0.5 * (1.0 - (t - p.fixed_at) / 1.2)))


func _draw_rails(canvas: Control, z_near: float, z_far: float) -> void:
	var chase = game.chase
	for side in [-1.0, 1.0]:
		var rope := PackedVector2Array()
		var z := maxf(z_near, Chase.NEAR + 0.1)
		while z <= z_far:
			var foot: Vector3 = chase.project(side * (HALF + 0.05), z)
			var top := Vector2(foot.x, foot.y - 0.7 * foot.z)
			canvas.draw_line(Vector2(foot.x, foot.y), top, Color("4a2f1a"), maxf(3.0, 0.09 * foot.z), true)
			rope.append(top + Vector2(0, 0.1 * foot.z))
			z += 1.4
		if rope.size() > 1:
			canvas.draw_polyline(rope, Color("c8a46a"), 4.0, true)


func _draw_flies(canvas: Control) -> void:
	for f in _flies:
		var p := Vector2(f.x + sin(t * 0.7 + f.z) * 30.0, f.y + cos(t * 0.9 + f.z * 1.3) * 20.0)
		var a := 0.5 + 0.5 * sin(t * 2.5 + f.z * 3.0)
		canvas.draw_circle(p, 9.0, Color(1, 0.95, 0.5, 0.18 * a))
		canvas.draw_circle(p, 3.5, Color(1, 0.98, 0.7, 0.9 * a))
	if phase == "fix" and active >= 0:
		# A cloud of fireflies over the gap that needs a plank.
		var c := _gap_centre(active)
		for i in 10:
			var a := t * 1.5 + i * 0.63
			var p := c + Vector2(cos(a) * 70.0 + sin(a * 2.3) * 20.0, sin(a * 1.4) * 34.0 - 20.0)
			canvas.draw_circle(p, 10.0, Color(1, 0.95, 0.5, 0.25))
			canvas.draw_circle(p, 4.0, Color(1, 1, 0.75, 0.95))


func _draw_reward(canvas: Control) -> void:
	var k := clampf((t - phase_at) / 0.8, 0.0, 1.0)
	canvas.draw_rect(Rect2(0, 0, 1920, 1080), Color(0.02, 0.03, 0.06, 0.6 * k))
	var items := Sheet.tex("rewards/collectibles_4x4")
	var bob := sin((t - phase_at) * 1.6) * 14.0
	for i in 2:
		var at := Vector2(760 + i * 400, 470 + bob * (1 if i == 0 else -1))
		canvas.draw_circle(at, 190.0 * k, Color(1, 0.9, 0.5, 0.12 * k))
		Sheet.draw_centre(canvas, items, [5, 6][i], at, 330.0 * (0.6 + 0.4 * k), Color(1, 1, 1, k))
	var font: Font = preload("res://assets/fonts/Nunito-SemiBold.ttf")
	for line in [["A map piece and a memory chip!", 760.0, 62], ["Kili remembers: \"Raman fixed this bell.\"", 850.0, 40]]:
		canvas.draw_string_outline(font, Vector2(0, line[1]), line[0], HORIZONTAL_ALIGNMENT_CENTER, 1920, line[2], 12, Color(0, 0, 0, 0.6 * k))
		canvas.draw_string(font, Vector2(0, line[1]), line[0], HORIZONTAL_ALIGNMENT_CENTER, 1920, line[2], Color(Color("ffe08a"), k))
