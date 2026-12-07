extends Control
## Quiet decorations of the SITAR screens, one kind per node.
## Calm slate colours, frosted glass, and nothing moves unless it has to.

@export_enum("space", "bar", "logo", "gear", "speaker", "clipboard", "curtain") var kind := "space"
## curtain: 0 open, 1 closed
var cover := 0.0:
	set(value):
		cover = value
		queue_redraw()
var centre := Vector2.ZERO
## speaker: sound off shows a cross instead of sound waves.
var muted := false:
	set(value):
		muted = value
		queue_redraw()

const SKY_TOP := Color("1c2e3b")
const SKY_BOTTOM := Color("142129")
const GLASS_SHADER := "res://assets/shaders/glass_bg.gdshader"
## The top bar: a strip of frosted glass with a light hairline under it.
const BAR := Color(1, 1, 1, 0.05)
const LINE := Color(1, 1, 1, 0.12)
const INK := Color("e8e2d6")


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	if kind == "space" and ResourceLoader.exists(GLASS_SHADER):
		var m := ShaderMaterial.new()
		m.shader = load(GLASS_SHADER)
		material = m
		resized.connect(func(): m.set_shader_parameter("size", size))
		m.set_shader_parameter("size", size if size.x > 0.0 else Vector2(1920, 1080))


func _draw() -> void:
	match kind:
		"space": _draw_space()
		"bar": _draw_bar()
		"logo": _draw_logo()
		"gear": _draw_gear()
		"speaker": _draw_speaker()
		"clipboard": _draw_clipboard()
		"curtain": if cover > 0.005: _draw_curtain()


func _draw_curtain() -> void:
	var points := PackedVector2Array()
	for i in 180: points.append(centre + Vector2.from_angle(i * TAU / 180.0) * cover * 2300.0)
	draw_colored_polygon(points, SKY_BOTTOM)


## The glass background: a still slate-to-teal gradient with soft colour glows,
## drawn by the shader (a plain gradient when the shader is missing).
func _draw_space() -> void:
	var w := size.x
	var h := size.y
	var uvs := PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([SKY_TOP, SKY_TOP, SKY_BOTTOM, SKY_BOTTOM]), uvs)


## Plain header strip with a hairline underneath.
func _draw_bar() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BAR)
	draw_line(Vector2(0, size.y), Vector2(size.x, size.y), LINE, 2.0)


## Three touch points in an uneven triangle, like the legs of a pegboard.
func _draw_logo() -> void:
	var middle := size * 0.5
	var points := [Vector2(-18, -15), Vector2(20, -6), Vector2(-3, 20)]
	var colors := [Color("f2a541"), Color("e5674f"), Color("3fa7a3")]
	for i in 3:
		draw_arc(middle + points[i], 15.0, 0, TAU, 32, Color(colors[i], 0.25), 2.0, true)
		draw_circle(middle + points[i], 10.0, colors[i], true, -1.0, true)


func _draw_gear() -> void:
	var middle := size * 0.5
	for i in 8:
		draw_set_transform(middle, i * TAU / 8.0)
		draw_rect(Rect2(-5, -24, 10, 12), INK)
	draw_set_transform(Vector2.ZERO)
	draw_arc(middle, 13.5, 0, TAU, 40, INK, 9.0, true)


## A speaker, with two sound waves, or a cross when the sound is off.
func _draw_speaker() -> void:
	var m := size * 0.5 + Vector2(-8, 0)
	draw_colored_polygon(PackedVector2Array([m + Vector2(-16, -8), m + Vector2(-6, -8), m + Vector2(6, -19),
		m + Vector2(6, 19), m + Vector2(-6, 8), m + Vector2(-16, 8)]), INK)
	if muted:
		var c := m + Vector2(22, 0)
		draw_line(c + Vector2(-8, -8), c + Vector2(8, 8), INK, 4.5, true)
		draw_line(c + Vector2(-8, 8), c + Vector2(8, -8), INK, 4.5, true)
	else:
		draw_arc(m + Vector2(6, 0), 11.0, -0.9, 0.9, 16, INK, 4.0, true)
		draw_arc(m + Vector2(6, 0), 20.0, -0.9, 0.9, 20, INK, 4.0, true)


## A clipboard with two lines and a tick: the assessment.
func _draw_clipboard() -> void:
	var m := size * 0.5
	var board := Rect2(m + Vector2(-15, -19), Vector2(30, 40))
	draw_rect(board, INK, false, 4.0)
	draw_rect(Rect2(m + Vector2(-8, -24), Vector2(16, 9)), INK)
	draw_line(m + Vector2(-8, -4), m + Vector2(8, -4), INK, 3.0, true)
	draw_line(m + Vector2(-8, 4), m + Vector2(3, 4), INK, 3.0, true)
	draw_polyline(PackedVector2Array([m + Vector2(-7, 12), m + Vector2(-3, 16), m + Vector2(6, 8)]), INK, 3.0, true)
