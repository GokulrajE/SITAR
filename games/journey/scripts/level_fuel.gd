extends "res://games/journey/scripts/level.gd"

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const DesertPanel = preload("res://games/journey/scripts/desert_panel.gd")
const PAD := Vector2(960, 825)
const RADIUS := 127.0
const TARGETS := [0.35, 0.48, 0.60]
const BAND := 0.24
const FILL_SECONDS := 4.0
var tank := 0
var held := false
var duration := 0.0
var wait_clear := true
var contact_at := Vector2.ZERO

func begin() -> void:
	game.shell.pause_changed.connect(_on_pause)
	game.kili.say("Hold the pump. Release on green.")
	stats["releases"] = []
	_status()

func _on_pause(paused: bool) -> void:
	if paused:
		held = false
		duration = 0.0
		wait_clear = true

func _status() -> void:
	game.shell.set_status("Fuel can %d of %d" % [tank + 1, TARGETS.size()])

func step(delta: float) -> void:
	t += delta
	# Read live contacts so a release during pause or outside the pad cannot
	# leave a latched pump. Three board feet still operate one pump.
	var points: Array = game.tracker.points()
	var on_pad := false
	for p: Vector2 in points:
		if p.distance_to(PAD) <= RADIUS:
			on_pad = true
			contact_at = p
			break
	if wait_clear:
		wait_clear = on_pad
		return
	if on_pad:
		held = true
		duration += delta
	elif held:
		held = false
		if not points.is_empty():
			duration = 0.0
			game.kili.say("Lift from the pump to release.")
			return
		var fill := minf(duration / FILL_SECONDS, 1.0)
		var ok := fill >= float(TARGETS[tank]) and fill <= float(TARGETS[tank]) + BAND
		stats.releases.append({"hold_s": snappedf(duration, 0.01), "fill": snappedf(fill, 0.01), "on_green": ok})
		duration = 0.0
		record(contact_at)
		if not ok:
			hint()
			game.kili.encourage("Hold a little longer." if fill < float(TARGETS[tank]) else "Release a little sooner.")
			return
		game.play_sound("chime")
		tank += 1
		if tank == TARGETS.size():
			finished.emit(maxi(1, 3 - int(stats.hints)), "Old Ganga is ready!", "Three fuel cans filled.")
		else:
			_status()

func draw(canvas: Control) -> void:
	Sheet.draw_cover(canvas, Sheet.tex("world/c3_fuel_station"), Vector2(1920, 1080))
	var bar := Rect2(480, 482, 960, 122)
	canvas.draw_rect(bar.grow(8), Color.WHITE)
	canvas.draw_rect(bar, Color("483d32"))
	canvas.draw_rect(Rect2(bar.position + Vector2(bar.size.x * TARGETS[tank], 0), Vector2(bar.size.x * BAND, bar.size.y)), Color("438656"))
	var x := bar.position.x + bar.size.x * minf(duration / FILL_SECONDS, 1.0)
	canvas.draw_line(Vector2(x, 465), Vector2(x, 622), Color("ffda82"), 15)
	DesertPanel.label(canvas, Vector2(bar.position.x + bar.size.x * (TARGETS[tank] + BAND / 2), 542), "Lift", 190, 48)
	DesertPanel.pad(canvas, PAD, RADIUS, "Hold", held)
