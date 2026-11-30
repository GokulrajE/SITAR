extends RefCounted
## Kili, the robot sparrow: always near the top left during play. Speaks in short
## lines (8 words or fewer) in a bubble, cheers, points and encourages.

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const FONT := preload("res://assets/fonts/Nunito-SemiBold.ttf")
const INK := Color("1d2b33")

var home := Vector2(215, 250)
var pos := home
var side := 190.0
var visible := true
var mood := "fly"
var age := 0.0
var line := ""
var line_age := 0.0
var line_time := 0.0
var _t := 0.0


func say(text: String, then_mood := "talk") -> void:
	line = text
	line_age = 0.0
	line_time = clampf(1.6 + text.split(" ").size() * 0.35, 2.6, 5.0)
	if then_mood != "talk" or mood == "fly":
		_set_mood(then_mood)


func cheer(text := "") -> void:
	_set_mood("cheer")
	if text != "":
		say(text, "cheer")


func point(text := "") -> void:
	_set_mood("point")
	if text != "":
		say(text, "point")


func encourage(text := "") -> void:
	_set_mood("encourage")
	if text != "":
		say(text, "encourage")


func quiet() -> void:
	line = ""
	_set_mood("fly")


func talking() -> bool:
	return line != "" and line_age < line_time


func _set_mood(m: String) -> void:
	mood = m
	age = 0.0


func step(delta: float) -> void:
	_t += delta
	age += delta
	line_age += delta
	if line != "" and line_age > line_time:
		line = ""
	var one_shot := mood in ["cheer", "point", "encourage"]
	if one_shot and age * 14.0 >= 16.0:
		_set_mood("talk" if talking() else "fly")
	elif mood == "talk" and not talking():
		_set_mood("fly")
	pos = home + Vector2(sin(_t * 0.9) * 10.0, sin(_t * 1.7) * 8.0)


func draw(canvas: CanvasItem) -> void:
	if not visible:
		return
	var frame := Sheet.once(age, 14.0) if mood in ["cheer", "point", "encourage"] else Sheet.loop(age, 10.0)
	Sheet.draw_centre(canvas, Sheet.tex("cast/kili_%s_4x4" % mood), frame, pos, side)
	if talking():
		_draw_bubble(canvas)


func _draw_bubble(canvas: CanvasItem) -> void:
	var size := 38
	var width := 520.0
	var text_size := FONT.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, width, size)
	var box := Rect2(pos + Vector2(side * 0.42, -text_size.y * 0.5 - 22), text_size + Vector2(48, 44))
	var pop := clampf(line_age * 6.0, 0.0, 1.0)
	var fade := clampf((line_time - line_age) * 3.0, 0.0, 1.0)
	var a := pop * fade
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 0.99, 0.95, 0.96 * a)
	style.set_corner_radius_all(28)
	style.border_color = Color(Color("2f8f83"), a)
	style.set_border_width_all(4)
	style.shadow_color = Color(0, 0, 0, 0.2 * a)
	style.shadow_size = 8
	canvas.draw_style_box(style, box)
	# The little tail toward Kili.
	var tip := box.position + Vector2(-16, box.size.y * 0.5)
	canvas.draw_colored_polygon(PackedVector2Array([tip, box.position + Vector2(4, box.size.y * 0.5 - 16),
		box.position + Vector2(4, box.size.y * 0.5 + 16)]), Color(1, 0.99, 0.95, 0.96 * a))
	canvas.draw_multiline_string(FONT, box.position + Vector2(24, 22 + size * 0.95), line, HORIZONTAL_ALIGNMENT_LEFT,
		width, size, -1, Color(INK, a))
