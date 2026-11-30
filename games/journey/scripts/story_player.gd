extends Control
## Comic-panel story: one picture at a time with a short subtitle. A tap moves on;
## each page also moves on by itself after a reading pause. Pictures drift slowly.
## A page may wait for the game instead (`"wait": true`), e.g. for Kili's key.

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const FONT := preload("res://assets/fonts/Nunito-SemiBold.ttf")

signal page_shown(index: int)
signal done

## {picture, text, speaker?, wait?, time?}
var pages: Array = []
var index := -1
var age := 0.0
## Drawn over the page, e.g. the Kili wake-up.
var draw_extra: Callable
var dim := 0.0
var _fade_out := -1.0


func play(new_pages: Array) -> void:
	pages = new_pages
	index = -1
	_fade_out = -1.0
	show()
	next()


func stop() -> void:
	pages = []
	draw_extra = Callable()
	for c in done.get_connections():
		done.disconnect(c.callable)
	hide()


func page() -> Dictionary:
	return pages[index] if index >= 0 and index < pages.size() else {}


func next() -> void:
	index += 1
	age = 0.0
	dim = 0.0
	if index >= pages.size():
		_fade_out = 0.0
		return
	page_shown.emit(index)


func tap(_p: Vector2) -> void:
	if not visible or _fade_out >= 0.0 or page().get("wait", false):
		return
	if age > 0.6:
		next()


func step(delta: float) -> void:
	if not visible:
		return
	age += delta
	if _fade_out >= 0.0:
		_fade_out += delta
		if _fade_out > 0.5:
			hide()
			done.emit()
		queue_redraw()
		return
	var p := page()
	if not p.get("wait", false) and age > float(p.get("time", _reading_time(str(p.get("text", ""))))):
		next()
	queue_redraw()


func _reading_time(text: String) -> float:
	return clampf(3.0 + text.split(" ").size() * 0.4, 5.0, 10.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var p := page()
	if p.is_empty():
		return
	var fade_in := clampf(age / 0.5, 0.0, 1.0)
	var fade := fade_in * (1.0 - clampf(_fade_out / 0.5, 0.0, 1.0) if _fade_out >= 0.0 else 1.0)
	var zoom := 1.0 + 0.04 * clampf(age / 10.0, 0.0, 1.0)
	Sheet.draw_cover(self, Sheet.tex(p.picture), size, zoom, Vector2(-12.0 * age, 0).limit_length(60.0),
		Color(1, 1, 1, fade).darkened(dim))
	if draw_extra.is_valid():
		draw_extra.call(self)
	var text := str(p.get("text", ""))
	if text != "":
		# The bottom of every panel is kept calm for the subtitle.
		draw_rect(Rect2(0, size.y - 210, size.x, 210), Color(0, 0, 0, 0.45 * fade))
		var speaker := str(p.get("speaker", ""))
		var y := size.y - 120.0
		if speaker != "":
			draw_string(FONT, Vector2(0, size.y - 160), speaker, HORIZONTAL_ALIGNMENT_CENTER, size.x, 34, Color(Color("ffd27a"), fade))
			y = size.y - 95.0
		draw_string_outline(FONT, Vector2(160, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 320, 50, 10, Color(0, 0, 0, 0.6 * fade))
		draw_string(FONT, Vector2(160, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 320, 50, Color(1, 1, 1, fade))
	if not p.get("wait", false):
		# A small "tap to go on" mark that breathes.
		var k := 0.5 + 0.5 * sin(age * 3.0)
		var c := Vector2(size.x - 80, size.y - 70)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-14, -20), c + Vector2(16, 0), c + Vector2(-14, 20)]),
			Color(1, 1, 1, (0.45 + 0.4 * k) * fade))
