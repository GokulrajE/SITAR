extends RefCounted

const FONT := preload("res://assets/fonts/Nunito-SemiBold.ttf")
const INK := Color("30251c")

static func label(canvas: Control, centre: Vector2, words: String, width: float, size: int) -> void:
	var baseline := centre + Vector2(-width / 2, size * 0.34)
	canvas.draw_string_outline(FONT, baseline, words, HORIZONTAL_ALIGNMENT_CENTER, width, size, 10, INK)
	canvas.draw_string(FONT, baseline, words, HORIZONTAL_ALIGNMENT_CENTER, width, size, Color.WHITE)

static func pad(canvas: Control, centre: Vector2, radius: float, words: String, lit := false) -> void:
	canvas.draw_circle(centre, radius, Color("346758") if lit else INK)
	canvas.draw_arc(centre, radius, 0, TAU, 64, Color("ffda82") if lit else Color("e4bf83"), 7, true)
	label(canvas, centre, words, radius * 2, 48)
