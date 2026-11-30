extends "res://games/journey/scripts/level.gd"
## The Hill Trail on the old bicycle. Turn a standing board to steer (its angle is
## read), or, with no board, slide one finger left and right. Coins lie along the
## winding trail, so smooth steering collects them. Tap a log's ring to hop it; a
## log that is not tapped stops the bike until it is.
## Race the Sunset (`sunset`): the sky turns gold, pink and dusk; uphill stretches
## need the pedal pad held; each group of coins collected lights a lantern.

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const Chase = preload("res://games/journey/scripts/chase_view.gd")

const SPEED := 4.2
const LATERAL := 2.4                 # world units per second at full steer
const FULL_TURN := deg_to_rad(35.0)  # a board turned this far steers fully
const FINGER_FULL := 420.0           # px from the middle for full steer by finger
const BIKE_FOOT := Vector2(960, 1070)
const BIKE_HEIGHT := 420.0
const GROUP := 5                     # coins per group
const GROUP_GAP := 16.0
const COIN_GAP := 1.6
const LOG_EVERY := 42.0
const LOG_READY := 10.0
const LOG_STOP := 3.2
const LOG_HALF_WIDTH := 1.05
const LOG_HEIGHT := 0.15
const WHEEL_CLEARANCE := 0.16
const HINT_AFTER := 4.0
const PAD_RADIUS := 130.0
const SKY := [Color(1, 1, 1), Color(1, 0.9, 0.74), Color(1, 0.76, 0.78), Color(0.55, 0.52, 0.82)]

var sunset := false
var length := 230.0
var bike_x := 0.0
var steer := 0.0
var coins: Array = []                # {s, x, group, state: "", "got", "missed"}
var logs: Array = []                 # {s, state: "", "hop", "passed", ready_at, stopped_at, hinted}
var hills: Array = []                # {s, len, side, held_s, told}
var lanterns: Array = []             # {s, group, lit}
var got := 0
var hop_log_s := -INF
const HOP_HALF_SPAN := 1.1
const HOP_HEIGHT := 95.0
var ending := -1.0
var _baseline: Dictionary = {}       # board -> angle when it was put down
var _touches: Dictionary = {}        # id -> position
var _angles_seen := Vector2(INF, -INF)
var _hill_hold_s := 0.0
var _rng := RandomNumberGenerator.new()


func uses_chase() -> bool:
	return true


func begin() -> void:
	_rng.randomize()
	length = 260.0 if sunset else 230.0
	var chase = game.chase
	chase.target_speed = SPEED
	bike_x = chase.road_x(chase.scroll + Chase.HERO_Z)
	chase.cam_x = bike_x
	var group := 0
	var s := 14.0
	while s < length - 10.0:
		for k in GROUP:
			var cs := s + k * COIN_GAP
			coins.append({"s": cs, "x": chase.road_x(cs), "group": group, "state": ""})
		if sunset:
			lanterns.append({"s": s + GROUP * COIN_GAP + 3.0, "group": group, "lit": false})
		group += 1
		s += GROUP_GAP
	var ls := 32.0
	while ls < length - 12.0:
		logs.append({"s": ls, "state": "", "ready_at": -1.0, "stopped_at": -1.0, "hinted": false})
		ls += LOG_EVERY
	# No coins right on a log.
	coins = coins.filter(func(c): return logs.all(func(l): return absf(c.s - l.s) > 2.0))
	if sunset:
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		for h in [[58.0, 10.0], [128.0, 15.0], [196.0, 20.0]]:
			hills.append({"s": h[0], "len": h[1], "side": side, "held_s": 0.0, "told": false})
			side = -side
		game.kili.say("Race the sunset! Light the lanterns.")
	else:
		game.kili.say("Turn the board to steer." if game.has_boards() else "Slide your hand to steer.")
	_status()


# ------------------------------------------------------------------ play ---

func step(delta: float) -> void:
	t += delta
	var chase = game.chase
	var at: float = chase.scroll + Chase.HERO_Z
	_read_steer(delta)
	var hill := _hill(at)
	var target := SPEED
	if ending >= 0.0:
		target = 0.0
	elif not hill.is_empty():
		var held := _pad_held(hill)
		target = SPEED * 0.85 if held else 0.7
		if held:
			hill.held_s += delta
			_hill_hold_s += delta
		if not hill.told:
			hill.told = true
			game.kili.say("Uphill! Hold the pedal pad.")
	for l in logs:
		_step_log(l, chase)
		if l.state == "wait":
			target = 0.0
	chase.target_speed = target
	# Steering moves the bike sideways; the camera follows gently.
	var road: float = chase.road_x(at)
	bike_x = clampf(bike_x + steer * LATERAL * delta * clampf(chase.speed / SPEED, 0.0, 1.0), road - 2.2, road + 2.2)
	chase.cam_x = lerpf(chase.cam_x, bike_x, 1.0 - exp(-2.5 * delta))
	_collect(chase)
	if sunset:
		game.chase.modulate = _sky(clampf(chase.scroll / length, 0.0, 1.0))
	if ending < 0.0 and chase.scroll >= length:
		_end()
	if ending >= 0.0 and t - ending > 2.6:
		ending = INF
		if sunset:
			game.rest(_finish, "Chai with the tea pickers. Rest.")
		else:
			_finish()
	_status()


func _read_steer(delta: float) -> void:
	var goal := 0.0
	var present: Dictionary = game.tracker.present
	for board in _baseline.keys():
		if not present.has(board):
			_baseline.erase(board)
	if not present.is_empty():
		var board: String = present.keys()[0]
		var a: float = present[board].angle
		if not _baseline.has(board):
			_baseline[board] = a
		var turned := wrapf(a - float(_baseline[board]), -PI, PI)
		_angles_seen = Vector2(minf(_angles_seen.x, turned), maxf(_angles_seen.y, turned))
		goal = clampf(turned / FULL_TURN, -1.0, 1.0)
	else:
		# The steering finger is any contact that is not on the pedal pad.
		var hill := _hill(game.chase.scroll + Chase.HERO_Z)
		for id in _touches:
			var p: Vector2 = _touches[id]
			if not hill.is_empty() and p.distance_to(_pad_pos(hill)) < PAD_RADIUS * 1.3:
				continue
			goal = clampf((p.x - 960.0) / FINGER_FULL, -1.0, 1.0)
	steer = move_toward(steer, goal, delta * 4.0)


func _step_log(l: Dictionary, chase) -> void:
	var z: float = l.s - chase.scroll
	if l.state == "" and z < LOG_READY and l.ready_at < 0.0:
		l.ready_at = t
	var blocked := absf(bike_x - chase.road_x(l.s)) < LOG_HALF_WIDTH + WHEEL_CLEARANCE
	if l.state == "" and z <= Chase.HERO_Z and not blocked:
		l.state = "passed"
		stats["logs_steered_around"] = int(stats.get("logs_steered_around", 0)) + 1
		return
	if l.state == "" and z <= LOG_STOP + 1.2 and blocked:
		l.state = "wait"
		l.stopped_at = t
	if l.state == "wait" and t - l.stopped_at > HINT_AFTER and not l.hinted:
		l.hinted = true
		hint()
		game.kili.point("Tap the log to hop!")
	if l.state == "wait" and z <= LOG_STOP:
		chase.speed = 0.0
	# A log tapped early is cleared; the bike hops when it gets there.
	if l.state == "hop" and not l.get("hopped", false) and z <= Chase.HERO_Z + HOP_HALF_SPAN:
		l.hopped = true
		hop_log_s = l.s
		game.play_sound("open")
	if l.state == "hop" and z <= Chase.HERO_Z - HOP_HALF_SPAN:
		l.state = "passed"
		game.fx.burst("fx/fx_dust_4x4", Vector2(_bike_screen_x(), BIKE_FOOT.y - 24), 180, 20.0)


func _collect(chase) -> void:
	for c in coins:
		if c.state != "":
			continue
		var z: float = c.s - chase.scroll
		if z < Chase.HERO_Z + 0.25:
			if absf(c.x - bike_x) < 0.6:
				c.state = "got"
				got += 1
				game.collect("coin", _screen(c.x, maxf(z, Chase.HERO_Z)) + Vector2(0, -60))
				game.play_sound("pop")
			else:
				c.state = "missed"
			_check_lantern(c.group)


func _check_lantern(group: int) -> void:
	if not sunset:
		return
	var mine := coins.filter(func(c): return c.group == group)
	if mine.any(func(c): return c.state == ""):
		return
	var share := float(mine.filter(func(c): return c.state == "got").size()) / maxf(1.0, mine.size())
	for l in lanterns:
		if l.group == group and share >= 0.6 and not l.lit:
			l.lit = true
			game.play_sound("chime")


func _hill(at: float) -> Dictionary:
	for h in hills:
		if at >= h.s and at <= h.s + h.len:
			return h
	return {}


func _pad_pos(h: Dictionary) -> Vector2:
	return Vector2(960 + h.side * 640.0, 860)


func _pad_held(h: Dictionary) -> bool:
	var pad := _pad_pos(h)
	for id in _touches:
		if _touches[id].distance_to(pad) < PAD_RADIUS:
			return true
	for board in game.tracker.present:
		if game.tracker.present[board].centre.distance_to(pad) < PAD_RADIUS:
			return true
	return false


func tap(p: Vector2) -> void:
	for l in logs:
		if l.state in ["", "wait"] and l.ready_at >= 0.0 and p.distance_to(_log_centre(l)) < _log_radius(l):
			var reaction: float = t - l.ready_at
			l.state = "hop"
			record(p, reaction)
			game.play_sound("click")
			if l.hinted or l.stopped_at >= 0.0:
				game.kili.cheer("Hop! Well done.")
			return


func touch(id: int, p: Vector2, down: bool) -> void:
	if down:
		_touches[id] = p
	else:
		_touches.erase(id)


func drag(id: int, p: Vector2) -> void:
	_touches[id] = p


func _end() -> void:
	ending = t
	game.kili.cheer("Over the hills before dark!" if sunset else "What a ride!")
	game.fx.burst("fx/fx_confetti_4x4", Vector2(960, 560), 900.0, 16.0)
	game.play_sound("win")


func _sky(k: float) -> Color:
	var f := k * (SKY.size() - 1)
	var i := mini(int(f), SKY.size() - 2)
	return SKY[i].lerp(SKY[i + 1], f - i)


# ---------------------------------------------------------------- screen ---

func _screen(x: float, z: float) -> Vector2:
	var s: Vector3 = game.chase.project(x, z)
	return Vector2(s.x, s.y)


func _log_centre(l: Dictionary) -> Vector2:
	var chase = game.chase
	var z: float = l.s - chase.scroll
	var s: Vector3 = chase.project(chase.road_x(l.s), z)
	return Vector2(s.x, s.y - 0.5 * LOG_HEIGHT * s.z)


func _log_radius(l: Dictionary) -> float:
	var s: Vector3 = game.chase.project(0, l.s - game.chase.scroll)
	return maxf(140.0, 1.3 * s.z)


# --------------------------------------------------------------- drawing ---

func draw(canvas: Control) -> void:
	var chase = game.chase
	var props := Sheet.tex("world/c2_hills_props_4x4")
	var coin := Sheet.tex("rewards/coin_spin_4x4")
	# Far to near: lanterns, logs and coins.
	var things: Array = []
	for l in lanterns:
		things.append(["lantern", l, l.s])
	for l in logs:
		if l.state != "passed":
			things.append(["log", l, l.s])
	for c in coins:
		if c.state == "":
			things.append(["coin", c, c.s])
	things.sort_custom(func(a, b): return a[2] > b[2])
	for th in things:
		var z: float = th[2] - chase.scroll
		if z > Chase.FAR or z < Chase.NEAR:
			continue
		var fade := clampf((Chase.FAR - z) / 5.0, 0.0, 1.0)
		match th[0]:
			"coin":
				var s: Vector3 = chase.project(th[1].x, z)
				Sheet.draw_centre(canvas, coin, Sheet.loop(t + th[1].s, 12.0), Vector2(s.x, s.y - 0.3 * s.z), 0.5 * s.z, Color(1, 1, 1, fade))
			"log":
				_draw_log(canvas, th[1], props, fade)
			"lantern":
				_draw_lantern(canvas, th[1], props, z, fade)
	_draw_bike(canvas)
	var hill := _hill(chase.scroll + Chase.HERO_Z)
	if not hill.is_empty():
		_draw_pad(canvas, hill)


func _draw_log(canvas: Control, l: Dictionary, props: Texture2D, fade: float) -> void:
	var chase = game.chase
	var z: float = l.s - chase.scroll
	var s: Vector3 = chase.project(chase.road_x(l.s), z)
	# The trunk occupies the middle third of a transparent atlas cell.
	# Project its physical footprint rather than scaling the whole square.
	var cell := Sheet.cell(props, 5)
	var source := Rect2(cell.position + cell.size * Vector2(0.025, 0.34), cell.size * Vector2(0.94, 0.36))
	var extent := Vector2(2.0 * LOG_HALF_WIDTH, LOG_HEIGHT) * s.z
	canvas.draw_texture_rect_region(props, Rect2(Vector2(s.x - extent.x / 2, s.y - extent.y), extent), source, Color(1, 1, 1, fade))
	if l.ready_at >= 0.0 and l.state in ["", "wait"]:
		var c := _log_centre(l)
		var pulse := 1.0 + (0.08 * sin(t * 6.0) if l.state == "wait" else 0.0)
		var ring := clampf(1.6 * s.z, 150.0, 320.0) * pulse
		Sheet.draw_centre(canvas, Sheet.tex("ui/target_ring_4x4"), Sheet.loop(t, 10.0), c, ring, Color(1, 1, 1, clampf((t - l.ready_at) * 3.0, 0.0, 1.0)))


func _draw_lantern(canvas: Control, l: Dictionary, props: Texture2D, z: float, fade: float) -> void:
	var chase = game.chase
	var side: float = chase.road_half + 0.5
	var s: Vector3 = chase.project(chase.road_x(l.s) + side, z)
	var height: float = 2.2 / 0.7 * s.z
	if l.lit:
		var glow := Vector2(s.x, s.y - 2.0 * s.z)
		for i in 3:
			canvas.draw_circle(glow, (0.35 + 0.25 * i) * s.z * (1.0 + 0.05 * sin(t * 4.0 + i)), Color(1, 0.8, 0.4, 0.22 * fade))
	Sheet.draw_foot(canvas, props, 14, Vector2(s.x, s.y), height, Color(1, 1, 1, fade), false, 0.15)
	if l.lit:
		canvas.draw_circle(Vector2(s.x, s.y - 1.95 * s.z), 0.12 * s.z, Color(1, 0.92, 0.6, fade))


func _bike_screen_x() -> float:
	return BIKE_FOOT.x + Chase.FOCAL * (bike_x - game.chase.cam_x) / Chase.HERO_Z


func _draw_bike(canvas: Control) -> void:
	var chase = game.chase
	var foot := Vector2(_bike_screen_x(), BIKE_FOOT.y)
	var travel := clampf((chase.scroll + Chase.HERO_Z - hop_log_s + HOP_HALF_SPAN) / (2.0 * HOP_HALF_SPAN), 0.0, 1.0)
	var lift := 4.0 * travel * (1.0 - travel)
	var hill := _hill(chase.scroll + Chase.HERO_Z)
	var sheet: Texture2D
	var frame: int
	if lift > 0.0:
		sheet = Sheet.tex("rides/bike_hop_4x4")
		frame = roundi(travel * 15.0)
	elif not hill.is_empty() and _pad_held(hill):
		sheet = Sheet.tex("rides/bike_pedal_4x4")
		frame = Sheet.loop(t, 14.0)
	else:
		sheet = Sheet.tex("rides/bike_steer_4x4")
		frame = clampi(roundi(7.0 + steer * 7.0), 0, 14)
		var road: float = chase.road_x(chase.scroll + Chase.HERO_Z)
		if absf(bike_x - road) > chase.road_half and chase.speed > 0.5 and int(t * 8.0) % 2 == 0:
			frame = 15                     # bumpy off the trail
	canvas.draw_set_transform(foot + Vector2(0, -6), 0.0, Vector2(1.0, 0.25))
	canvas.draw_circle(Vector2.ZERO, 90 - 20 * lift, Color(0, 0, 0, 0.25 - 0.1 * lift))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	Sheet.draw_foot(canvas, sheet, frame, foot - Vector2(0, lift * HOP_HEIGHT), BIKE_HEIGHT, Color.WHITE, false, 40.0 / 512.0)


func _draw_pad(canvas: Control, h: Dictionary) -> void:
	var pad := _pad_pos(h)
	var meter := Sheet.tex("ui/hold_meter")
	var held := _pad_held(h)
	var k := 1.0 + (0.0 if held else 0.06 * sin(t * 5.0))
	var side := PAD_RADIUS * 2.2 * k
	canvas.draw_circle(pad, PAD_RADIUS * 0.95, Color(1, 0.97, 0.88, 0.85))
	canvas.draw_texture_rect_region(meter, Rect2(pad - Vector2.ONE * side * 0.5, Vector2.ONE * side), Rect2(0, 0, 512, 512))
	var climb := clampf((game.chase.scroll + Chase.HERO_Z - h.s) / h.len, 0.0, 1.0)
	canvas.draw_arc(pad, side * 0.4, -PI / 2, -PI / 2 + TAU * climb, 64, Color("ffb347"), side * 0.08, true)
	Sheet.draw_centre(canvas, Sheet.tex("world/c2_bike_parts_4x4"), 4, pad, PAD_RADIUS * 1.2)


# ---------------------------------------------------------------- ending ---

func _status() -> void:
	game.shell.set_status("Coins %d of %d" % [got, coins.size()])


func stars() -> int:
	var share := float(got) / maxf(1.0, coins.size())
	if share >= 0.65 and stats.hints <= 1:
		return 3
	if share >= 0.35:
		return 2
	return 1


func _finish() -> void:
	if _angles_seen.x < INF:
		stats["board_turn_deg"] = [roundi(rad_to_deg(_angles_seen.x)), roundi(rad_to_deg(_angles_seen.y))]
	if sunset:
		stats["uphill_hold_s"] = snappedf(_hill_hold_s, 0.1)
	var line := "%d of %d coins" % [got, coins.size()]
	if sunset:
		line += "  •  %d of %d lanterns lit" % [lanterns.filter(func(l): return l.lit).size(), lanterns.size()]
	else:
		line += "  •  %d logs cleared" % logs.size()
	finished.emit(stars(), "Before sunset!" if sunset else "Tea hills crossed!", line)
