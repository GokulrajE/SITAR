extends Button
## Launcher home tile: a soft 3D icon, the skill name and how many games it has.
## Tapping it shows that skill's games. A locked tile (locked_note set) is dimmed, cannot be
## tapped and shows the note in place of the game count.

const ICONS_3D := "res://assets/images/launcher/home_icons_3x2.png"
const ICONS := preload("res://assets/images/cognitive/shared/ui_icons_4x4.png")
const SURFACE := Color(1, 1, 1, 0.08)        # frosted glass
const SURFACE_HOVER := Color(1, 1, 1, 0.13)
const SURFACE_DOWN := Color(1, 1, 1, 0.05)
const INK := Color("f2ece1")
const MUTED := Color("a9b6bf")
const ACCENT := Color("f2a541")
const RADIUS := 28

@export var heading := ""
## Cell in the soft 3D icon sheet (3 columns x 2 rows).
@export var cell := -1
## Fallbacks when the 3D sheet is missing.
@export var icon_index := 0
@export var glyph := ""
@export var picture: Texture2D
@export var count := 3
## Why the skill is closed (for example "After the reach check"); "" = open.
@export var locked_note := "":
	set(v):
		locked_note = v
		disabled = v != ""
		queue_redraw()
var _hover := 0.0
var _press := 0.0
var _appear := 1.0
var _home_y := 0.0
var _box := StyleBoxFlat.new()
static var _sheet: Texture2D


func _ready() -> void:
	flat = true
	focus_mode = FOCUS_NONE
	_home_y = position.y
	if _sheet == null and ResourceLoader.exists(ICONS_3D): _sheet = load(ICONS_3D)
	_box.set_corner_radius_all(RADIUS)
	_box.set_border_width_all(2)
	_box.shadow_color = Color(0, 0, 0, 0.22)
	_box.shadow_size = 12
	_box.shadow_offset = Vector2(0, 5)
	_box.anti_aliasing_size = 1.2


## Fades in and rises a little after a moment.
func appear(delay: float) -> void:
	_appear = -delay / 0.35
	modulate.a = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_appear = minf(1.0, _appear + delta / 0.35)
	var shown := clampf(_appear, 0.0, 1.0)
	var hover_goal := 1.0 if is_hovered() or is_pressed() else 0.0
	var press_goal := 1.0 if is_pressed() else 0.0
	_hover = move_toward(_hover, hover_goal, delta * 6.0)
	_press = move_toward(_press, press_goal, delta * 10.0)
	modulate.a = shown
	position.y = _home_y + (1.0 - _ease(shown)) * 20.0 - 6.0 * _hover
	queue_redraw()
	# Rest once nothing is changing.
	if shown >= 1.0 and _hover == hover_goal and _press == press_goal and not is_hovered():
		set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT:
		set_process(true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch: set_process(true)


func _draw() -> void:
	# A gentle press: the tile sinks a touch towards its centre.
	var squeeze := 1.0 - 0.03 * _press
	self_modulate = Color(1, 1, 1, 0.45) if locked_note != "" else Color.WHITE
	draw_set_transform(size * 0.5 * (1.0 - squeeze), 0.0, Vector2.ONE * squeeze)
	_box.bg_color = SURFACE.lerp(SURFACE_HOVER, _hover).lerp(SURFACE_DOWN, _press)
	_box.border_color = Color(1, 1, 1, 0.08).lerp(Color(ACCENT, 0.8), _hover)
	_box.shadow_size = int(12 + 8 * _hover)
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	var font := get_theme_font("font")
	# Icon in the upper part.
	var side := minf(size.x - 40.0, size.y * 0.56)
	var top := (size.y - side - 110.0) * 0.5
	var centre := Vector2(size.x * 0.5, top + side * 0.5)
	var rect := Rect2(centre - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	if _sheet and cell >= 0:
		var c := float(_sheet.get_width()) / 3.0
		draw_texture_rect_region(_sheet, rect, Rect2((cell % 3) * c, floorf(cell / 3.0) * c, c, c))
	elif picture:
		draw_texture_rect(picture, rect.grow(-side * 0.15), false)
	elif glyph != "":
		draw_string(font, centre + Vector2(-side * 0.5, side * 0.12), glyph, HORIZONTAL_ALIGNMENT_CENTER, side, int(side * 0.3), ACCENT)
	else:
		draw_texture_rect_region(ICONS, rect.grow(-side * 0.1), Rect2((icon_index % 4) * 256, floorf(icon_index / 4.0) * 256, 256, 256))
	# Name and game count below.
	var text_y := top + side + 56.0
	draw_string(font, Vector2(0, text_y), heading, HORIZONTAL_ALIGNMENT_CENTER, size.x, 42, INK)
	if locked_note != "":
		draw_string(font, Vector2(0, text_y + 44), locked_note, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, MUTED)
	else:
		draw_string(font, Vector2(0, text_y + 44), "%d games  ›" % count, HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, MUTED.lerp(ACCENT, _hover))
	draw_set_transform(Vector2.ZERO)


func _ease(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)
