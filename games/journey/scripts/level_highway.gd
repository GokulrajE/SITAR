extends "res://games/journey/scripts/level.gd"

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const Chase = preload("res://games/journey/scripts/chase_view.gd")
const DesertPanel = preload("res://games/journey/scripts/desert_panel.gd")
const ROUTE := [-1, 1, 0, -1, 0, 1]
const LANE_WIDTH := 1.35
var checkpoint := 0
var offset := 0.0
var demand := 0.0
var board := ""
var neutral := 0.0
var warned := false
var waiting := false
var storm_until := 0.0
var cue_at := 0.0
var input_at := Vector2.ZERO
var voice := ""

func uses_chase() -> bool:
	return true

func begin() -> void:
	game.kili.say("Turn a board or touch a lane.")
	game.shell.set_status("Drive to the stepwell")
	stats["lanes"] = []
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH) and DisplayServer.get_name() != "headless":
		var voices := DisplayServer.tts_get_voices_for_language("en")
		if not voices.is_empty():
			voice = voices[0]

func _distance() -> float:
	return 24.0 + checkpoint * 20.0 - game.chase.scroll

func step(delta: float) -> void:
	t += delta
	var present: Dictionary = game.tracker.present
	if present.is_empty():
		board = ""
	else:
		var id: String = present.keys()[0]
		var angle: float = present[id].angle
		if board != id:
			board = id
			neutral = angle
		input_at = present[id].centre
		demand = clampf(angle_difference(neutral, angle) / deg_to_rad(30), -1, 1)
	offset = move_toward(offset, demand, delta * 1.6)
	var chase = game.chase
	var road: float = chase.road_x(chase.scroll + Chase.HERO_Z)
	chase.cam_x = lerpf(chase.cam_x, road + offset * LANE_WIDTH * 0.6, 1.0 - exp(-4.0 * delta))
	var z := _distance()
	if z <= 14.0 and not warned:
		warned = true
		cue_at = t
		var instruction := "Take the %s lane." % ["left", "middle", "right"][ROUTE[checkpoint] + 1]
		game.kili.point(instruction)
		if checkpoint % 2 == 1:
			storm_until = t + 2.8
			if voice != "" and not AudioServer.is_bus_mute(0):
				DisplayServer.tts_speak(instruction, voice)
	if z <= 4.0:
		if absf(offset - float(ROUTE[checkpoint])) < 0.4:
			stats.lanes.append({"lane": ROUTE[checkpoint], "waited": waiting, "cue_to_clear_s": snappedf(t - cue_at, 0.01)})
			if input_at != Vector2.ZERO:
				record(input_at)
			game.play_sound("chime")
			checkpoint += 1
			if checkpoint == ROUTE.size():
				chase.target_speed = 0
				finished.emit(maxi(1, 3 - int(stats.hints)), "Across the desert!", "The wind uncovered Sona's stepwell.")
				return
			warned = false
			waiting = false
		elif not waiting:
			waiting = true
			hint()
			game.kili.encourage("Take your time. Find the clear lane.")
	chase.target_speed = 0.0 if waiting else 4.0
	if waiting:
		chase.speed = 0.0

func touch(_id: int, p: Vector2, down: bool) -> void:
	if down:
		_finger(p)

func drag(_id: int, p: Vector2) -> void:
	_finger(p)

func _finger(p: Vector2) -> void:
	if game.tracker.present.is_empty() and p.y >= 640:
		demand = clampf((p.x - 960.0) / 430.0, -1, 1)
		input_at = p

func draw(canvas: Control) -> void:
	var chase = game.chase
	var z := _distance()
	var props := Sheet.tex("world/c3_desert_props_4x4")
	if z > Chase.NEAR and z < Chase.FAR:
		for lane in range(-1, 2):
			var at: Vector3 = chase.project(chase.road_x(chase.scroll + z) + lane * LANE_WIDTH, z)
			if lane != ROUTE[checkpoint]:
				Sheet.draw_foot(canvas, props, [0, 6, 4][(checkpoint + lane + 1) % 3], Vector2(at.x, at.y), at.z * 1.5)
	if t < storm_until:
		Sheet.draw_cover(canvas, Sheet.tex("fx/sandstorm_tile"), Chase.SCREEN, 1.05, Vector2(sin(t * 2) * 26, 0), Color(1, 1, 1, 0.58))
	var jeep: Vector3 = chase.project(chase.road_x(chase.scroll + Chase.HERO_Z) + offset * LANE_WIDTH, Chase.HERO_Z)
	Sheet.draw_foot(canvas, Sheet.tex("rides/jeep_steer_4x4"), clampi(roundi(7 + demand * 7), 0, 14), Vector2(jeep.x, 1025), 430)
	for lane in range(-1, 2):
		DesertPanel.pad(canvas, Vector2(960 + lane * 430, 929), 76, ["‹", "•", "›"][lane + 1], warned and lane == ROUTE[checkpoint])
