extends "res://games/journey/scripts/level.gd"
## The Giant Road. Boulders roll toward the hero; tap the glowing crack to break one.
## A boulder that is not tapped stops and waits, and Kili points: nothing is lost.
## Star rain: stars land along a lit path across the road; sweep a hand over them.
## Spark Stones (`spark`): big boulders need a spark stone, which is a board stood on
## the ring (or, with no boards recorded, a hand held on it).

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const Chase = preload("res://games/journey/scripts/chase_view.gd")

const RUN_SPEED := 3.2
const ROLL := 1.3
const SPAWN_Z := 17.0
const READY_Z := 10.0
const HINT_AFTER := 5.0
const HOLD_TIME := 1.2
const HERO_FOOT := Vector2(960, 1066)
const HERO_HEIGHT := 380.0
## Sideways positions on the road (world units); left, centre and right reach.
const LANES := [-1.7, -0.85, 0.0, 0.85, 1.7]
const RAIN_STARS := 8
const RAIN_TIME := 15.0
const PRAISE := ["Great!", "Well done!", "Wonderful!", "Yes! Again!", "So strong!"]

var spark := false
var plan: Array = []                 # "small" / "big" per boulder
var rain_after: Array = []           # a star rain after this many boulders
var boulders: Array = []
var spawned := 0
var broken := 0
var next_in := 1.6
var stars_got := 0
var stars_shown := 0
var rain: Dictionary = {}
var ending := -1.0
var _last_lane := 99.0
var _touches: Dictionary = {}        # id -> position
var _holds: Dictionary = {}          # id -> {pos, since}
var _boards: Dictionary = {}         # board -> {pos, moved_at}
var _told_big := false
var _rng := RandomNumberGenerator.new()


func uses_chase() -> bool:
	return true


func begin() -> void:
	_rng.randomize()
	if spark:
		plan = ["small", "big", "small", "big", "big", "small", "big", "small", "big"]
		rain_after = [5]
	else:
		plan = []
		for i in 10:
			plan.append("small")
		rain_after = [4, 8]
	game.chase.target_speed = RUN_SPEED
	game.hero.hold("run_back", 16.0)
	game.kili.say("Big rocks ahead. Spark stones!" if spark else "The Giant Road! Let's open it.")
	_status()


# ------------------------------------------------------------------ play ---

func step(delta: float) -> void:
	t += delta
	var waiting := boulders.any(func(b): return b.state == "wait")
	var chase = game.chase
	chase.target_speed = 0.0 if waiting or not rain.is_empty() or ending >= 0.0 else RUN_SPEED
	game.hero.run_rate = chase.speed / RUN_SPEED
	_track_boards()
	for b in boulders:
		_move(b, delta)
	boulders = boulders.filter(func(b): return not (b.state == "rubble" and (b.z < Chase.NEAR or t - b.hit_at > 4.0)))
	_check_holds()
	if not rain.is_empty():
		_step_rain()
	elif ending < 0.0:
		_maybe_spawn(delta)
	if ending >= 0.0 and t - ending > 2.8:
		ending = INF
		if spark:
			game.rest(_finish, "Your sling is off. Good!")
		else:
			_finish()


func _maybe_spawn(delta: float) -> void:
	if boulders.any(func(b): return b.state in ["roll", "wait"]):
		return
	if not rain_after.is_empty() and broken >= rain_after[0]:
		rain_after.pop_front()
		_start_rain()
		return
	if spawned >= plan.size():
		if not boulders.any(func(b): return b.state == "break"):
			_end()
		return
	next_in -= delta
	if next_in > 0.0:
		return
	var big: bool = plan[spawned] == "big"
	var lanes := LANES.filter(func(x): return absf(x - _last_lane) > 0.5)
	var x: float = lanes[_rng.randi() % lanes.size()]
	_last_lane = x
	var row := (2 + _rng.randi() % 2) if big else _rng.randi() % 2
	boulders.append({"x": x, "z": SPAWN_Z, "stop_z": _rng.randf_range(3.4, 5.4) if big else _rng.randf_range(2.8, 5.2),
		"cell": row * 4, "big": big, "size": (1.55 if row == 3 else 1.4) if big else (1.3 if row == 0 else 1.45),
		"state": "roll", "ready_at": -1.0, "stopped_at": -1.0, "hit_at": -1.0, "hinted": false, "spin": 0.0})
	spawned += 1
	if big and not _told_big:
		_told_big = true
		game.kili.say("Big one! Stand a board on it." if game.has_boards() else "Big one! Hold your hand on it.")


func _move(b: Dictionary, delta: float) -> void:
	var chase = game.chase
	var ground: float = chase.speed * delta
	match b.state:
		"roll":
			b.z -= ground + ROLL * delta
			b.spin += delta
			# Stop a little early: the road takes about a step to come to rest.
			if b.z <= b.stop_z + 1.0:
				b.state = "wait"
				b.stopped_at = t
		"wait":
			b.z = maxf(b.z - ground, 2.3)
			if t - b.stopped_at > HINT_AFTER and not b.hinted:
				b.hinted = true
				hint()
				if b.big:
					game.kili.point("Stand a board on the ring." if game.has_boards() else "Hold your hand on the ring.")
				else:
					game.kili.point("Tap the glowing crack!")
		_:
			b.z -= ground
			if b.state == "break" and t - b.hit_at > 0.35:
				b.state = "rubble"
	if b.ready_at < 0.0 and b.z < READY_Z and b.state in ["roll", "wait"]:
		b.ready_at = t


## Screen centre of a boulder and its size in px.
func _screen(b: Dictionary) -> Array:
	var s: Vector3 = game.chase.project(b.x, b.z)
	var px: float = b.size * s.z
	var bob := absf(sin(b.spin * 7.0)) * 0.05 * px if b.state == "roll" else 0.0
	return [Vector2(s.x, s.y - px * 0.5 - bob), px]


func _ready_boulders() -> Array:
	return boulders.filter(func(b): return b.ready_at >= 0.0 and b.state in ["roll", "wait"])


func _radius(b: Dictionary) -> float:
	return maxf(110.0, _screen(b)[1] * 0.62)


func tap(p: Vector2) -> void:
	if not rain.is_empty():
		return
	for b in _ready_boulders():
		if b.big:
			continue
		if p.distance_to(_screen(b)[0]) < _radius(b):
			_hit(b, p)
			return


func touch(id: int, p: Vector2, down: bool) -> void:
	if down:
		_touches[id] = p
		_holds[id] = {"pos": p, "since": t}
		_sweep(p)
	else:
		_touches.erase(id)
		_holds.erase(id)


func drag(id: int, p: Vector2) -> void:
	_touches[id] = p
	if _holds.has(id) and p.distance_to(_holds[id].pos) > 60.0:
		_holds[id] = {"pos": p, "since": t}
	_sweep(p)


func _check_holds() -> void:
	for id in _holds:
		var h: Dictionary = _holds[id]
		for b in _ready_boulders():
			if b.big and h.pos.distance_to(_screen(b)[0]) < _radius(b) and t - h.since >= HOLD_TIME and t - b.ready_at >= HOLD_TIME:
				_hit(b, h.pos)
				return


## A board counts when it was put down (or moved) onto a ready big boulder.
func _track_boards() -> void:
	var present: Dictionary = game.tracker.present
	for board in _boards.keys():
		if not present.has(board):
			_boards.erase(board)
	for board in present:
		var at: Vector2 = present[board].centre
		if not _boards.has(board) or at.distance_to(_boards[board].pos) > 25.0:
			_boards[board] = {"pos": at, "moved_at": t}
	for board in _boards:
		var bd: Dictionary = _boards[board]
		for b in _ready_boulders():
			if b.big and bd.moved_at >= b.ready_at and bd.pos.distance_to(_screen(b)[0]) < _radius(b) * 1.15:
				_hit(b, bd.pos)
				return


func _hit(b: Dictionary, at: Vector2) -> void:
	var where: Vector2 = _screen(b)[0]
	var px: float = _screen(b)[1]
	b.state = "break"
	b.hit_at = t
	broken += 1
	record(at, t - b.ready_at)
	game.hero.play("place_back" if b.big else "strike_back", 22.0)
	if b.big:
		game.fx.burst("fx/fx_spark_pop_4x4", where, px * 1.5, 20.0)
		game.fx.burst("fx/fx_rock_break_4x4", where, px * 1.7, 18.0, 0.35)
		game.play_sound("pop")
	else:
		game.fx.burst("fx/fx_rock_break_4x4", where, px * 1.7, 20.0)
	game.play_sound("break")
	game.collect("coin", where, 5 if b.big else 3)
	game.shake(0.12)
	if broken % 3 == 0 or b.big:
		game.kili.cheer(PRAISE[int(broken / 3.0) % PRAISE.size()])
	next_in = 0.9
	_status()


func _end() -> void:
	ending = t
	game.hero.play("cheer_front", 14.0, "idle_front")
	game.kili.cheer("The road is open!" if spark else "You did it! Keep going!")
	game.fx.burst("fx/fx_confetti_4x4", Vector2(960, 560), 900.0, 16.0)
	game.play_sound("win")


# ------------------------------------------------------------- star rain ---

func _start_rain() -> void:
	var stars: Array = []
	var left := _rng.randf() < 0.5
	var wave := _rng.randf_range(0.0, TAU)
	for i in RAIN_STARS:
		var k := float(i) / (RAIN_STARS - 1)
		var x := lerpf(380.0, 1540.0, k if left else 1.0 - k)
		# A wavy path that rises over the hero's head in the middle.
		var y := 780.0 + sin(k * TAU * 0.9 + wave) * 70.0 - 190.0 * exp(-pow((x - 960.0) / 230.0, 2.0))
		stars.append({"pos": Vector2(x, y), "land": 0.4 + i * 0.12, "got": -1.0})
	rain = {"stars": stars, "start": t}
	stars_shown += RAIN_STARS
	game.kili.say("Star rain! Sweep them up!")
	game.play_sound("open")
	_status()


func _step_rain() -> void:
	var age: float = t - rain.start
	var left: Array = rain.stars.filter(func(s): return s.got < 0.0)
	if left.is_empty() and age > 1.0:
		game.kili.cheer("All the stars!")
		rain = {}
	elif age > RAIN_TIME + 2.0:
		if stars_got > 0:
			game.kili.say("Lovely! On we go.")
		rain = {}
	if rain.is_empty():
		next_in = 1.0
	_status()


func _sweep(p: Vector2) -> void:
	if rain.is_empty():
		return
	var age: float = t - rain.start
	for s in rain.stars:
		if s.got < 0.0 and age > s.land and age < RAIN_TIME and p.distance_to(s.pos) < 95.0:
			s.got = t
			stars_got += 1
			record(p)
			game.collect("star", s.pos)
			game.play_sound("pop")


# --------------------------------------------------------------- drawing ---

func draw(canvas: Control) -> void:
	boulders.sort_custom(func(a, b): return a.z > b.z)
	for b in boulders:
		if b.z >= Chase.HERO_Z:
			_draw_boulder(canvas, b)
	var flip := false
	var recent := boulders.filter(func(b): return b.hit_at >= 0.0)
	if not recent.is_empty():
		flip = recent.back().x < -0.3
	game.hero.draw(canvas, HERO_FOOT, HERO_HEIGHT, flip and game.hero.anim == "strike_back")
	for b in boulders:
		if b.z < Chase.HERO_Z:
			_draw_boulder(canvas, b)
	if not rain.is_empty():
		_draw_rain(canvas)
	_draw_holds(canvas)


func _draw_boulder(canvas: Control, b: Dictionary) -> void:
	var sc: Array = _screen(b)
	var c: Vector2 = sc[0]
	var px: float = sc[1]
	var cell: int = b.cell
	var fade := 1.0
	match b.state:
		"break":
			cell += 1 if t - b.hit_at < 0.15 else 2
		"rubble":
			cell += 3
			fade = clampf((4.0 - (t - b.hit_at)) / 1.0, 0.0, 1.0)
	var far := clampf((SPAWN_Z - b.z) / 3.0, 0.0, 1.0)
	var angle := sin(b.spin * 5.0) * 0.06 if b.state == "roll" else 0.0
	# A soft shadow on the road.
	var s: Vector3 = game.chase.project(b.x, b.z)
	canvas.draw_set_transform(Vector2(s.x, s.y), 0.0, Vector2(1.0, 0.28))
	canvas.draw_circle(Vector2.ZERO, px * 0.48, Color(0, 0, 0, 0.25 * far * fade))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	Sheet.draw_centre(canvas, Sheet.tex("world/c1_boulders_4x4"), cell, c, px / 0.7, Color(1, 1, 1, far * fade), angle)
	if b.ready_at >= 0.0 and b.state in ["roll", "wait"]:
		var pulse := 1.0 + (0.08 * sin(t * 6.0) if b.state == "wait" else 0.0)
		var ring := clampf(px * 0.95, 130.0, 320.0) * pulse
		var show := clampf((t - b.ready_at) * 3.0, 0.0, 1.0)
		if b.big:                                   # an orange spark-stone ring behind
			canvas.draw_arc(c, ring * 0.47, 0, TAU, 64, Color(Color("ff8a3d"), show), ring * 0.09, true)
		Sheet.draw_centre(canvas, Sheet.tex("ui/target_ring_4x4"), Sheet.loop(t, 10.0), c, ring, Color(1, 1, 1, show))
		if b.big:                                   # the spark stone itself in the middle
			canvas.draw_circle(c, ring * 0.12, Color(Color("ff8a3d"), show))
			canvas.draw_arc(c, ring * 0.12, 0, TAU, 32, Color(Color("fff1c9"), show), 4, true)


func _draw_rain(canvas: Control) -> void:
	var age: float = t - rain.start
	var star := Sheet.tex("rewards/star_spin_4x4")
	var path := PackedVector2Array()
	for s in rain.stars:
		path.append(s.pos)
	var path_fade := clampf(age * 2.0, 0.0, 1.0) * clampf((RAIN_TIME + 1.0 - age), 0.0, 1.0)
	canvas.draw_polyline(path, Color(1, 0.86, 0.4, 0.35 * path_fade), 46.0, true)
	canvas.draw_polyline(path, Color(1, 0.95, 0.75, 0.5 * path_fade), 10.0, true)
	for s in rain.stars:
		if s.got >= 0.0:
			continue
		var land: float = clampf((age - s.land + 0.5) / 0.5, 0.0, 1.0)
		if land <= 0.0:
			continue
		var p: Vector2 = s.pos
		p.y = lerpf(-80.0, s.pos.y, land * land)
		var fade := clampf(RAIN_TIME + 1.0 - age, 0.0, 1.0)
		Sheet.draw_centre(canvas, star, Sheet.loop(t + s.land, 12.0), p, 120.0, Color(1, 1, 1, fade))


func _draw_holds(canvas: Control) -> void:
	for id in _holds:
		var h: Dictionary = _holds[id]
		for b in _ready_boulders():
			if b.big and h.pos.distance_to(_screen(b)[0]) < _radius(b):
				var k := clampf((t - h.since) / HOLD_TIME, 0.0, 1.0)
				canvas.draw_arc(h.pos, 90, -PI / 2, -PI / 2 + TAU * k, 48, Color("ffb347"), 16, true)
				canvas.draw_arc(h.pos, 90, 0, TAU, 48, Color(0, 0, 0, 0.25), 4, true)


# ---------------------------------------------------------------- ending ---

func _status() -> void:
	if not rain.is_empty():
		var got: int = rain.stars.filter(func(s): return s.got >= 0.0).size()
		game.shell.set_status("Stars %d of %d" % [got, RAIN_STARS])
	else:
		game.shell.set_status("Boulders %d of %d" % [broken, plan.size()])


func stars() -> int:
	var share := float(stars_got) / maxf(1.0, stars_shown)
	if stats.hints <= 1 and share >= 0.75:
		return 3
	if stats.hints <= 3 and share >= 0.4:
		return 2
	return 1


func _finish() -> void:
	var quick: Array = stats.reaction_s.duplicate()
	quick.sort()
	var line := "%d boulders  •  %d stars" % [broken, stars_got]
	if not quick.is_empty():
		line += "  •  quickest %.1f s" % quick[0]
	finished.emit(stars(), "Road cleared!" if not spark else "Spark stones done!", line)
