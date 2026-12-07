extends Control
## How SITAR turns screen pixels into table millimetres, shown as a grid.
##   * grid lines every 10 mm (faint), 50 mm and 100 mm (labelled), from the
##     top-left corner, the same origin as every saved position (x right, y down)
##   * a card with the numbers: measured screen width / pixels = mm per pixel
##   * touch the glass: the point in px and in mm; two fingers: the distance between them
## Lay a ruler on the glass to check that 100 mm on the grid is 100 mm on the ruler.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Table = preload("res://scripts/core/table.gd")
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")

const BG := Color("142129")
const FINE := Color(0.95, 0.93, 0.88, 0.07)
const MID := Color(0.95, 0.93, 0.88, 0.16)
const MAJOR := Color("3fa7a3")
const POINT := Color("f2a541")

var _points := {}               # contact index -> position (px)
var _last := Vector2(-1, -1)    # where the last touch lifted (px)
var _card: Control
var _hidden := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_card()


func _build_card() -> void:
	if _card: _card.queue_free()
	var size_px := get_viewport().get_visible_rect().size
	var mm := Table.to_mm(size_px)
	var per_px := Table.mm_per_px()
	_card = UiKit.card(Vector2(640, 0), Color(UiKit.SURFACE, 0.92), 22)
	_card.position = Vector2(size_px.x - 700, 150)
	add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_card.add_child(col)
	col.add_child(UiKit.label("Pixels to millimetres", 32))
	for line in [
			"Measured screen width  %.0f mm" % Table.WIDTH_MM,
			"Screen  %d × %d px  =  %.1f × %.1f mm" % [size_px.x, size_px.y, mm.x, mm.y],
			"%.0f mm ÷ %d px  =  %.4f mm per pixel" % [Table.WIDTH_MM, size_px.x, per_px],
			"1 mm  =  %.3f px      100 mm  =  %.1f px" % [1.0 / per_px, 100.0 / per_px],
			"Grid: 10 mm, 50 mm, 100 mm (numbered), from the top-left corner",
			"Touch the glass to see a point in px and mm. Two fingers: their distance.",
		]:
		col.add_child(UiKit.label(line, 22, UiKit.INK if line.contains("=") else UiKit.MUTED, 600))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(UiKit.primary(UiKit.button("‹  back", _leave, 200, 70, 24)))
	row.add_child(UiKit.button("Hide card", _toggle_card, 200, 70, 24))
	col.add_child(row)


func _toggle_card() -> void:
	_hidden = not _hidden
	_card.visible = not _hidden
	if _hidden:
		var b := UiKit.button("Show card", _toggle_card, 200, 64, 22)
		b.name = "ShowCard"
		b.position = get_viewport().get_visible_rect().size - Vector2(230, 90)
		add_child(b)
	elif has_node("ShowCard"):
		get_node("ShowCard").queue_free()


func _leave() -> void:
	get_tree().change_scene_to_file(Session.return_scene)


func _input(event: InputEvent) -> void:
	var viewport := get_viewport()
	if UiKit.handle_touch(self, event):
		viewport.set_input_as_handled()
		return
	if not is_inside_tree(): return
	if event is InputEventScreenTouch:
		if event.device == InputEvent.DEVICE_ID_EMULATION and DisplayServer.is_touchscreen_available(): return
		if TouchButtons.is_noise(event): return
		if event.pressed: _points[event.index] = event.position
		else:
			_points.erase(event.index)
			_last = event.position
	elif event is InputEventScreenDrag and _points.has(event.index):
		_points[event.index] = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed: _points[-1] = event.position
		else:
			_points.erase(-1)
			_last = event.position
	elif event is InputEventMouseMotion and _points.has(-1):
		_points[-1] = event.position
	queue_redraw()


func _draw() -> void:
	var size_px := get_viewport().get_visible_rect().size
	draw_rect(Rect2(Vector2.ZERO, size_px), BG)
	var font := get_theme_default_font()
	var mm := Table.to_mm(size_px)
	# Vertical lines (x) and horizontal lines (y), every 10 mm.
	for axis in 2:
		var extent: float = mm.x if axis == 0 else mm.y
		var v := 0
		while v <= extent:
			var p := Table.to_px(Vector2(v, v))
			var colour := FINE
			var width := 1.0
			if v % 100 == 0:
				colour = MAJOR
				width = 2.0
			elif v % 50 == 0:
				colour = MID
			if axis == 0:
				draw_line(Vector2(p.x, 0), Vector2(p.x, size_px.y), colour, width)
				if v % 100 == 0 and v > 0: draw_string(font, Vector2(p.x + 6, 24), "%d" % v, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, MAJOR)
			else:
				draw_line(Vector2(0, p.y), Vector2(size_px.x, p.y), colour, width)
				if v % 100 == 0 and v > 0: draw_string(font, Vector2(6, p.y - 6), "%d" % v, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, MAJOR)
			v += 10
	draw_string(font, Vector2(6, 24), "0 mm", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, MAJOR)
	# A 100 mm bar to hold a ruler against.
	var bar_from := Vector2(Table.to_px(Vector2(100, 0)).x, size_px.y - 60)
	var bar_to := bar_from + Vector2(100.0 / Table.mm_per_px(), 0)
	draw_line(bar_from, bar_to, POINT, 6.0)
	for end in [bar_from, bar_to]: draw_line(end + Vector2(0, -16), end + Vector2(0, 16), POINT, 4.0)
	draw_string(font, bar_from + Vector2(0, -24), "100 mm  =  %.1f px" % (100.0 / Table.mm_per_px()), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, POINT)
	# Touches: crosshair and the position in px and mm.
	var pts := _points.values()
	if pts.is_empty() and _last.x >= 0.0: _mark(_last, font, 0.5)
	for p in pts: _mark(p, font, 1.0)
	if pts.size() == 2:
		var a: Vector2 = pts[0]
		var b: Vector2 = pts[1]
		draw_line(a, b, POINT, 3.0, true)
		var dist := Table.to_mm(a).distance_to(Table.to_mm(b))
		draw_string(font, (a + b) * 0.5 + Vector2(12, -12), "%.1f mm  (%.0f px)" % [dist, a.distance_to(b)], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, POINT)


func _mark(p: Vector2, font: Font, alpha: float) -> void:
	var c := Color(POINT, alpha)
	draw_line(Vector2(p.x - 40, p.y), Vector2(p.x + 40, p.y), c, 2.0)
	draw_line(Vector2(p.x, p.y - 40), Vector2(p.x, p.y + 40), c, 2.0)
	draw_circle(p, 6.0, c)
	var mm := Table.to_mm(p)
	var text := "x %.1f mm   y %.1f mm\n(%.0f, %.0f px)" % [mm.x, mm.y, p.x, p.y]
	var at := p + Vector2(18, -54)
	if at.x > get_viewport().get_visible_rect().size.x - 320: at.x = p.x - 320
	if at.y < 40: at.y = p.y + 30
	draw_multiline_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, 300, 22, 2, c)
