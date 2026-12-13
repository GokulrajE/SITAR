extends Control
## NEURO TECH GYM welcome screen. Self-contained: this folder (neuro_gym.gd, neuro_gym.tscn,
## images/, fonts/) can be copied into any Godot 4 project and used as it is. See README.md.
##
##   var welcome = load("res://neuro_gym/neuro_gym.tscn").instantiate()
##   welcome.closed.connect(func(): print("tapped"))
##   add_child(welcome)            # it covers the screen until a tap
##
## Opening: the BioRehab logo appears in the middle and glides to the top left; NEURO TECH is
## uncovered from left to right, then GYM; the six stations fly out of the logo, one by one,
## into a ring on the floor. Then the ring turns one step every TURN_EVERY seconds: the front
## station is spotlit (a little larger, with a soft warm halo) and named; the others are smaller,
## paler and slightly blurred behind. The room drifts very slowly.
## A tap (touch, mouse or key) fades the screen out and emits `closed`.
## The devices are only shown, never chosen.

## Emitted when the screen has faded out after a tap (it then frees itself).
signal closed

## Station name, picture (images/<picture>.png) and how much of its card the picture fills
## (1.0 = as large as fits), in ring order.
const STATIONS := [["PLUTO", "station_pluto", 1.0], ["MARS", "station_mars", 1.0],
	["SITAR", "station_sitar", 1.0], ["NOARK", "station_noark", 0.8],
	["MOBBO", "station_mobbo", 1.0], ["HyperCube", "station_hypercube", 1.0]]
## Everything is laid out for this size and scaled to the window.
const DESIGN := Vector2(1920, 1080)
const RING_CENTRE := Vector2(960, 600)
const RING_RADIUS := Vector2(660, 140)
const CARD := Vector2(380, 380)
const TURN_EVERY := 4.0
const TURN_TIME := 1.2
const LOGO_SCALE := 0.8
## Spotlight on the front card: extra size, and the most blur (picture px) on the card furthest back.
const FRONT_GROW := 0.12
const BACK_BLUR := 7.0
const INK := Color("263642")
const MUTED := Color("5f6e78")
const ACCENT := Color("f2a541")

## Seconds before the screen can be tapped away (so the opening is not skipped by accident).
@export var tap_after := 0.6
## Motion off: everything is shown at once (tests, or calm-mode settings).
@export var instant := false
## Show the empty-gym picture (images/gym_empty.png) instead of the soft drawn background.
@export var room_picture := false

var turn := 0.0
var front := 0
var _dir := ""
var _font: Font
var _stage: Control
var _bg: Control
var _logo_card: Panel
var _wordmark_clip: Control
var _gym_clip: Control
var _tap: Label
var _name_pill: PanelContainer
var _name: Label
var _cards: Array = []
var _arrive: Array = []
var _time := 0.0
var _last_step := -1.0
var _ring_ready := false
var _closing := false


func _ready() -> void:
	_dir = (get_script() as Script).resource_path.get_base_dir()
	_font = load(_dir.path_join("fonts/Nunito-SemiBold.ttf"))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100
	# Plain backing so nothing behind shows through the edges while it scales.
	var back := ColorRect.new()
	back.color = Color("e9eeea")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	# Everything else sits on a 1920 x 1080 stage scaled to the window.
	_stage = Control.new()
	_stage.size = DESIGN
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	if room_picture:
		var room := TextureRect.new()
		room.texture = _image("gym_empty")
		room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_bg = room
	else:
		var soft := Backdrop.new()
		soft.floor_centre = RING_CENTRE + Vector2(0, CARD.y * 0.36)
		soft.floor_radius = RING_RADIUS + Vector2(CARD.x * 0.55, CARD.y * 0.22)
		_stage.add_child(soft)
		_bg = HexNet.new()
	_bg.size = DESIGN * 1.06
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_bg)
	for item in STATIONS:
		var card := StationCard.new()
		card.texture = _image(item[1])
		card.fill = item[2]
		card.size = CARD
		card.pivot_offset = CARD * 0.5
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = StationCard.BLUR
		card.material = mat
		_stage.add_child(card)
		_cards.append(card)
		_arrive.append(0.0)
	_name_pill = PanelContainer.new()
	var pill := StyleBoxFlat.new()
	pill.bg_color = ACCENT
	pill.set_corner_radius_all(34)
	pill.content_margin_left = 34
	pill.content_margin_right = 34
	pill.content_margin_top = 4
	pill.content_margin_bottom = 8
	_name_pill.add_theme_stylebox_override("panel", pill)
	_name_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_pill.z_index = 200
	_name = _label("", 44, INK)
	_name_pill.add_child(_name)
	_name_pill.modulate.a = 0.0
	_stage.add_child(_name_pill)
	_wordmark_clip = _clipped(_image("wordmark"), 860.0, Vector2(530, 108))
	_gym_clip = _clipped(_image("wordmark_gym"), 480.0, Vector2(720, 240))
	_logo_card = _make_logo_card()
	_stage.add_child(_logo_card)
	_tap = _label("Tap anywhere to start", 32, MUTED)
	_tap.position = Vector2(DESIGN.x - 420, DESIGN.y - 76)
	_tap.modulate.a = 0.0
	_stage.add_child(_tap)
	_fit()
	get_viewport().size_changed.connect(_fit)
	_play_opening()


func _image(name: String) -> Texture2D:
	return load(_dir.path_join("images/%s.png" % name))


func _label(text: String, font_size: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The stage fills the window, centred, keeping 16:9.
func _fit() -> void:
	var view := get_viewport_rect().size
	var k := minf(view.x / DESIGN.x, view.y / DESIGN.y)
	_stage.scale = Vector2.ONE * k
	_stage.position = (view - DESIGN * k) * 0.5


## A picture inside a box that clips it, so it can be uncovered from left to right.
func _clipped(tex: Texture2D, width: float, at: Vector2) -> Control:
	var clip := Control.new()
	clip.clip_contents = true
	clip.position = at
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.size = Vector2(width, width * tex.get_height() / tex.get_width())
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(pic)
	clip.size = Vector2(0, pic.size.y)
	clip.set_meta("width", width)
	_stage.add_child(clip)
	return clip


func _make_logo_card() -> Panel:
	var tex := _image("logo")
	var card := Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.92)
	box.set_corner_radius_all(22)
	box.shadow_color = Color(0.15, 0.2, 0.25, 0.12)
	box.shadow_size = 14
	card.add_theme_stylebox_override("panel", box)
	var logo_size := tex.get_size() * LOGO_SCALE
	card.size = logo_size + Vector2(48, 36)
	card.pivot_offset = card.size * 0.5
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.size = logo_size
	pic.position = Vector2(24, 18)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(pic)
	return card


const LOGO_HOME := Vector2(36, 30)


func _play_opening() -> void:
	if instant:
		_logo_card.position = LOGO_HOME
		_wordmark_clip.size.x = _wordmark_clip.get_meta("width")
		_gym_clip.size.x = _gym_clip.get_meta("width")
		for i in _arrive.size(): _arrive[i] = 1.0
		_tap.modulate.a = 1.0
		_ring_ready = true
		_show_name(true)
		return
	# 1. The logo appears in the middle, then glides to the top left.
	_logo_card.position = DESIGN * 0.5 - _logo_card.size * 0.5 - Vector2(0, 60)
	_logo_card.scale = Vector2.ONE * 1.25
	_logo_card.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(_logo_card, "modulate:a", 1.0, 0.7)
	t.tween_interval(0.6)
	t.tween_property(_logo_card, "position", LOGO_HOME, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(_logo_card, "scale", Vector2.ONE, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	# 2. NEURO TECH, then GYM, uncovered from left to right.
	t.tween_property(_wordmark_clip, "size:x", _wordmark_clip.get_meta("width"), 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(_gym_clip, "size:x", _gym_clip.get_meta("width"), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 3. The stations come out of the logo, one after another (overlapping a little).
	t.tween_callback(_fly_out)


func _fly_out() -> void:
	var t := create_tween().set_parallel()
	for i in _cards.size():
		t.tween_method(_set_arrive.bind(i), 0.0, 1.0, 0.9).set_delay(i * 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.chain().tween_callback(func():
		_ring_ready = true
		_last_step = floorf(_time / TURN_EVERY)
		_show_name(true))
	t.tween_property(_tap, "modulate:a", 1.0, 0.6)


func _set_arrive(value: float, index: int) -> void:
	_arrive[index] = value


func _process(delta: float) -> void:
	_time += delta
	# The room (or the hexagon net) drifts very slowly (about 1% of the screen, 30-40 s loops).
	_bg.position = -DESIGN * 0.03 + Vector2(sin(_time * TAU / 30.0), cos(_time * TAU / 40.0)) * DESIGN * 0.012
	if _ring_ready and not _closing and not instant:
		_tap.modulate.a = 0.55 + 0.45 * (0.5 + 0.5 * cos(_time * TAU / 3.0))
		var step := floorf(_time / TURN_EVERY)
		if step > _last_step:
			_last_step = step
			_turn_once()
	_layout()


func _turn_once() -> void:
	_show_name(false)
	var t := create_tween()
	t.tween_property(self, "turn", turn + 1.0, TURN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(_show_name.bind(true))


func _show_name(show_it: bool) -> void:
	if show_it:
		front = posmod(roundi(turn), _cards.size())
		_name.text = STATIONS[front][0]
		_name_pill.reset_size()
		_name_pill.position = Vector2(RING_CENTRE.x - _name_pill.size.x * 0.5, RING_CENTRE.y + RING_RADIUS.y + CARD.y * 0.5 * (1.0 + FRONT_GROW) + 10)
	if instant:
		_name_pill.modulate.a = 1.0 if show_it else 0.0
		return
	create_tween().tween_property(_name_pill, "modulate:a", 1.0 if show_it else 0.0, 0.35)


## A station's place in the ring: station i sits (i - turn) steps from the front.
func ring_place(index: int) -> Dictionary:
	var a := PI * 0.5 + (index - turn) * TAU / _cards.size()
	var depth := (sin(a) + 1.0) * 0.5          # 1 at the front, 0 at the back
	var centre := RING_CENTRE + Vector2(cos(a) * RING_RADIUS.x, sin(a) * RING_RADIUS.y)
	var spot := smoothstep(0.8, 1.0, depth)    # 1 only for the card at the front
	return {"centre": centre, "depth": depth, "spot": spot, "scale": (0.5 + 0.5 * depth) * (1.0 + FRONT_GROW * spot)}


func _layout() -> void:
	var from := _logo_card.position + _logo_card.size * 0.5
	for i in _cards.size():
		var card: StationCard = _cards[i]
		var place := ring_place(i)
		var k: float = _arrive[i]
		card.scale = Vector2.ONE * lerpf(0.12, place.scale, k)
		card.position = from.lerp(place.centre, k) - CARD * 0.5
		card.z_index = int(place.depth * 100.0)
		card.modulate.a = clampf(k * 3.0, 0.0, 1.0)
		if not is_equal_approx(card.depth, place.depth):
			card.depth = place.depth
			card.spot = place.spot
			(card.material as ShaderMaterial).set_shader_parameter("blur", BACK_BLUR * (1.0 - place.depth) * k)
			card.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _is_tap(event):
		accept_event()
		dismiss()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		dismiss()


static func _is_tap(event: InputEvent) -> bool:
	return (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)


## Fade out, emit `closed`, then leave. Ignored during the first `tap_after` seconds.
func dismiss() -> void:
	if _closing or _time < tap_after: return
	_closing = true
	if instant:
		_leave()
		return
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.45)
	t.tween_callback(_leave)


## Run on its own (it is the main scene): a tap closes the app. Inside another app: it frees
## itself and that app carries on.
func _leave() -> void:
	closed.emit()
	if get_tree().current_scene == self: get_tree().quit()
	else: queue_free()


## One station on a frosted white card; cards further back are paler and blurred, the front one
## has a warm halo.
class StationCard extends Control:
	const BLUR := preload("card_blur.gdshader")
	var texture: Texture2D
	var depth := 1.0
	var spot := 0.0
	var fill := 1.0

	func _draw() -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1, 1, 1, 0.55 + 0.37 * depth)
		box.set_corner_radius_all(30)
		box.border_color = Color(1, 1, 1, 0.9)
		box.set_border_width_all(2)
		box.shadow_color = Color(0.12, 0.17, 0.2, 0.08 + 0.14 * depth)
		box.shadow_size = 22
		box.shadow_offset = Vector2(0, 10)
		if spot > 0.01:
			var halo := StyleBoxFlat.new()
			halo.bg_color = Color(1, 1, 1, 0)
			halo.set_corner_radius_all(30)
			halo.shadow_color = Color(1.0, 0.8, 0.45, 0.45 * spot)
			halo.shadow_size = int(46 * spot)
			draw_style_box(halo, Rect2(Vector2.ZERO, size))
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		if texture == null: return
		var room := size - Vector2(36, 36)
		var k := minf(room.x / texture.get_width(), room.y / texture.get_height()) * fill
		var pic := texture.get_size() * k
		var tint := Color.WHITE.lerp(Color(0.86, 0.87, 0.88, 0.8), 1.0 - depth)
		draw_texture_rect(texture, Rect2((size - pic) * 0.5, pic), false, tint)


## The soft background: a light cream-to-teal wash and a pale disc on the "floor" under the ring.
class Backdrop extends Control:
	const TOP := Color("f7f3ec")
	const BOTTOM := Color("d6ebe7")
	var floor_centre := Vector2.ZERO
	var floor_radius := Vector2.ONE

	func _ready() -> void:
		size = DESIGN
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([TOP, TOP.lerp(BOTTOM, 0.25), BOTTOM, BOTTOM.lerp(TOP, 0.2)]))
		# A soft glow behind the title, and the floor disc (stacked pale ellipses = soft edge).
		_ellipse(Vector2(w * 0.5, 190), Vector2(620, 200), Color(1, 1, 1, 0.05), 10)
		_ellipse(floor_centre, floor_radius, Color(1, 1, 1, 0.07), 12)

	func _ellipse(centre: Vector2, radius: Vector2, colour: Color, layers: int) -> void:
		for layer in layers:
			var k := 1.0 - float(layer) / layers * 0.5
			var points := PackedVector2Array()
			for i in 64:
				var a := TAU * i / 64.0
				points.append(centre + Vector2(cos(a) * radius.x, sin(a) * radius.y) * k)
			draw_colored_polygon(points, colour)


## A faint net of hexagons with dots at the corners, like the "O" in NEURO TECH. It is
## strongest at the edges of the screen and fades out towards the middle, where the cards are.
class HexNet extends Control:
	const SIDE := 74.0
	const LINE := Color("3aa6a0")
	const DOT := Color("2f8f9a")

	func _draw() -> void:
		var middle := DESIGN * 0.5 + DESIGN * 0.03
		var step := Vector2(SIDE * 1.5, SIDE * sqrt(3.0))
		var cols := int(size.x / step.x) + 2
		var rows := int(size.y / step.y) + 2
		for c in cols:
			for r in rows:
				var centre := Vector2(c * step.x, r * step.y + (step.y * 0.5 if c % 2 else 0.0))
				var d := ((centre - middle) / (DESIGN * 0.5)).length()
				var fade := clampf((d - 0.45) / 0.75, 0.0, 1.0)
				if fade <= 0.0: continue
				var corners := PackedVector2Array()
				for i in 7:
					corners.append(centre + Vector2.from_angle(TAU * i / 6.0) * SIDE)
				draw_polyline(corners, Color(LINE, 0.10 * fade), 1.6, true)
				for i in 6:
					draw_circle(corners[i], 4.0, Color(DOT, 0.16 * fade))
