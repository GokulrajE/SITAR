extends Control
## Picture panel: a heading on the left, and a picture of someone practising
## at SITAR on the right, fading softly into the panel. Used on the home
## screen (welcome) and at the top of each skill page.

const SURFACE := Color("25394a")
const INK := Color("f2ece1")
const MUTED := Color("a9b6bf")
const ACCENT := Color("f2a541")
const RADIUS := 28.0
## Width of the picture area, measured from the right edge.
@export var picture_width := 900.0
const FADE := 260.0

var heading := ""
var subline := ""
var picture: Texture2D
## Which part of the picture to keep when it is cropped: 0 top, 1 bottom.
var focus_y := 0.35
var _box := StyleBoxFlat.new()
var _shown := 1.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_box.bg_color = SURFACE
	_box.set_corner_radius_all(int(RADIUS))
	_box.border_color = Color(1, 1, 1, 0.08)
	_box.set_border_width_all(2)
	_box.shadow_color = Color(0, 0, 0, 0.25)
	_box.shadow_size = 12
	_box.shadow_offset = Vector2(0, 5)
	_box.anti_aliasing_size = 1.2
	set_process(false)


## Shows a skill; the picture fades in.
func show_skill(name_: String, line: String, texture: Texture2D, focus := 0.35) -> void:
	heading = name_
	subline = line
	picture = texture
	focus_y = focus
	_shown = 0.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_shown = minf(1.0, _shown + delta / 0.5)
	if _shown >= 1.0: set_process(false)
	queue_redraw()


func _draw() -> void:
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	if picture: _draw_picture()
	# Gold mark, the skill name and how many games it has.
	var font := get_theme_font("font")
	draw_rect(Rect2(56, size.y * 0.5 - 70, 8, 140), ACCENT)
	draw_string(font, Vector2(92, size.y * 0.5 + 6), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 72, INK)
	draw_string(font, Vector2(96, size.y * 0.5 + 60), subline, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, MUTED)


## The picture covers the right part, cropped without stretching,
## with rounded right corners and a soft fade on its left edge.
func _draw_picture() -> void:
	var area := Rect2(size.x - picture_width - 2.0, 2.0, picture_width, size.y - 4.0)
	var tex_size := Vector2(picture.get_size())
	var part := Vector2(area.size.x, area.size.y) / (tex_size * maxf(area.size.x / tex_size.x, area.size.y / tex_size.y))
	var start := Vector2((1.0 - part.x) * 0.5, (1.0 - part.y) * focus_y)
	var points := PackedVector2Array([area.position, area.position + Vector2(area.size.x - RADIUS, 0)])
	for i in range(1, 8): points.append(area.position + Vector2(area.size.x - RADIUS, RADIUS) + Vector2.from_angle(-PI * 0.5 + i * PI / 16.0) * RADIUS)
	for i in range(0, 8): points.append(area.position + Vector2(area.size.x - RADIUS, area.size.y - RADIUS) + Vector2.from_angle(i * PI / 16.0) * RADIUS)
	points.append(area.position + Vector2(area.size.x - RADIUS, area.size.y))
	points.append(area.position + Vector2(0, area.size.y))
	var uvs := PackedVector2Array()
	for point in points: uvs.append(start + (point - area.position) / area.size * part)
	draw_polygon(points, PackedColorArray([Color(1, 1, 1, _shown)]), uvs, picture)
	# Fade the left edge of the picture into the panel.
	var steps := 12
	for i in steps:
		var x0 := area.position.x + FADE * i / steps
		var x1 := area.position.x + FADE * (i + 1) / steps
		var a0 := 1.0 - float(i) / steps
		var a1 := 1.0 - float(i + 1) / steps
		draw_polygon(PackedVector2Array([Vector2(x0, area.position.y), Vector2(x1, area.position.y), Vector2(x1, area.end.y), Vector2(x0, area.end.y)]),
			PackedColorArray([Color(SURFACE, a0 * a0), Color(SURFACE, a1 * a1), Color(SURFACE, a1 * a1), Color(SURFACE, a0 * a0)]))
