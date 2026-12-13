extends RefCounted
## Big, touch-friendly frosted-glass controls for the SITAR screens (home, forms, assessments).
## Every screen that uses them calls UiKit.handle_touch(self, event) from _input,
## because a finger on the IR frame does not press Godot buttons by itself.
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")

const INK := Color("f2ece1")
const MUTED := Color("a9b6bf")
const ACCENT := Color("f2a541")
const SURFACE := Color("25394a")
## Frosted glass: translucent white over the glass background, with a light edge.
const GLASS := Color(1, 1, 1, 0.08)
const GLASS_DEEP := Color(0, 0, 0, 0.18)
const GLASS_EDGE := Color(1, 1, 1, 0.16)
const BG := Color("17262f")
const DANGER := Color("e5674f")


## Presses the button under a finger, or focuses the text field under it.
## Returns true when the touch was used.
static func handle_touch(root: Node, event: InputEvent) -> bool:
	if not TouchButtons.is_finger_down(event): return false
	var hit := TouchButtons.button_at(root, event.position)
	if hit:
		TouchButtons.press(hit)
		return true
	var text_box := _field_at(root, event.position)
	if text_box:
		text_box.grab_focus()
		return true
	return false


static func _field_at(node: Node, point: Vector2) -> LineEdit:
	for child in node.get_children():
		if child is CanvasItem and not child.visible: continue
		var found := _field_at(child, point)
		if found: return found
		if child is LineEdit and child.get_global_rect().has_point(point): return child
	return null


## A label. Text only wraps when `wrap_width` is given (a wrapping label with no
## width collapses to one letter per line).
static func label(text: String, size := 28, colour := INK, wrap_width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	if wrap_width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = wrap_width
	return l


static func button(text: String, on_press: Callable, width := 320.0, height := 84.0, size := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, height)
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(on_press)
	return b


## One choice out of several. Returns the row; read the choice with chosen(row).
static func choice(options: Array, selected: String, width := 190.0, size := 26) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var group := ButtonGroup.new()
	for o in options:
		var b := Button.new()
		b.text = str(o)
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(width, 72)
		b.add_theme_font_size_override("font_size", size)
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = str(o) == selected
		row.add_child(b)
	return row


static func chosen(row: HBoxContainer) -> String:
	for b in row.get_children():
		if b is Button and b.button_pressed: return b.text
	return ""


## A number with big minus / plus buttons. Read it with stepper_value(row).
static func stepper(value: float, lo: float, hi: float, step: float, unit := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.set_meta("value", value)
	var shown := label("", 30)
	shown.custom_minimum_size = Vector2(190, 72)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var refresh := func():
		var v: float = row.get_meta("value")
		shown.text = (str(int(v)) if is_equal_approx(v, roundf(v)) else str(v)) + ((" " + unit) if unit != "" else "")
	var change := func(by: float):
		row.set_meta("value", clampf(float(row.get_meta("value")) + by, lo, hi))
		refresh.call()
	var down := func(): change.call(-step)
	var up := func(): change.call(step)
	var minus := button("−", down, 80, 72, 34)
	var plus := button("+", up, 80, 72, 34)
	row.add_child(minus)
	row.add_child(shown)
	row.add_child(plus)
	refresh.call()
	return row


static func stepper_value(row: HBoxContainer) -> float:
	return float(row.get_meta("value"))


const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


## A date as day, month and year, each with big minus / plus buttons. `iso` is
## "YYYY-MM-DD" ("" = today). Read it with date_value(row).
static func date_picker(iso: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var d := Time.get_date_dict_from_system()
	var parts := iso.split("-")
	if parts.size() == 3 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[2].is_valid_int():
		d = {"year": parts[0].to_int(), "month": clampi(parts[1].to_int(), 1, 12), "day": parts[2].to_int()}
	d.day = clampi(d.day, 1, _days_in(d.year, d.month))
	row.set_meta("date", {"year": d.year, "month": d.month, "day": d.day})
	var shown := {}
	var refresh := func():
		var v: Dictionary = row.get_meta("date")
		shown.day.text = str(v.day)
		shown.month.text = MONTHS[v.month - 1]
		shown.year.text = str(v.year)
	var change := func(unit: String, by: int):
		var v: Dictionary = row.get_meta("date")
		match unit:
			"day": v.day = wrapi(v.day - 1 + by, 0, _days_in(v.year, v.month)) + 1
			"month": v.month = wrapi(v.month - 1 + by, 0, 12) + 1
			"year": v.year = clampi(v.year + by, 2020, 2045)
		v.day = mini(v.day, _days_in(v.year, v.month))
		row.set_meta("date", v)
		refresh.call()
	for unit in ["day", "month", "year"]:
		var part := HBoxContainer.new()
		part.add_theme_constant_override("separation", 4)
		var l := label("", 30)
		l.custom_minimum_size = Vector2(96 if unit == "year" else 72, 72)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		shown[unit] = l
		part.add_child(button("−", change.bind(unit, -1), 64, 72, 34))
		part.add_child(l)
		part.add_child(button("+", change.bind(unit, 1), 64, 72, 34))
		row.add_child(part)
	refresh.call()
	return row


## The picked date as "YYYY-MM-DD".
static func date_value(row: HBoxContainer) -> String:
	var v: Dictionary = row.get_meta("date")
	return "%04d-%02d-%02d" % [v.year, v.month, v.day]


static func _days_in(year: int, month: int) -> int:
	if month == 2: return 29 if (year % 4 == 0 and year % 100 != 0) or year % 400 == 0 else 28
	return 30 if month in [4, 6, 9, 11] else 31


## --------------------------------------------------------------- cards, icons, motion

const ICON_SHEET := "res://assets/images/launcher/ui_icons_3x3.png"
## Cells of the icon sheet (docs/UI_ICON_PROMPTS.md).
const THERAPIST := 0
const PATIENT := 1
const NEW_PATIENT := 2
const CALIBRATE := 3
const ASSESS := 4
const REACH := 5
const PRACTICE := 6
const CHECK_IN := 7
const SIGN_OUT := 8
const TEAL := Color("3fa7a3")


## A rounded frosted-glass card with a soft shadow. Put content inside with add_child.
static func card(min_size := Vector2.ZERO, fill := GLASS, pad := 28) -> PanelContainer:
	var c := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(28)
	box.set_border_width_all(2)
	box.border_color = GLASS_EDGE
	box.shadow_color = Color(0, 0, 0, 0.16)
	box.shadow_size = 18
	box.shadow_offset = Vector2(0, 6)
	box.set_content_margin_all(pad)
	box.anti_aliasing_size = 1.2
	c.add_theme_stylebox_override("panel", box)
	c.custom_minimum_size = min_size
	return c


## One icon of the therapist-screen sheet, or a plain coloured disc if the sheet is missing.
static func icon(cell: int, side := 96.0) -> Control:
	if ResourceLoader.exists(ICON_SHEET):
		var atlas := AtlasTexture.new()
		atlas.atlas = load(ICON_SHEET)
		var c := float(atlas.atlas.get_width()) / 3.0
		atlas.region = Rect2((cell % 3) * c, floorf(cell / 3.0) * c, c, c)
		var t := TextureRect.new()
		t.texture = atlas
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2(side, side)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return t
	var disc := ColorRect.new()
	disc.color = Color(TEAL, 0.4)
	disc.custom_minimum_size = Vector2(side, side)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return disc


## One cell of an icon sheet with `cols` x `rows` equal square cells, or null if missing.
static func sheet_cell(sheet: String, cols: int, rows: int, cell: int) -> Texture2D:
	if not ResourceLoader.exists(sheet): return null
	var atlas := AtlasTexture.new()
	atlas.atlas = load(sheet)
	var w := float(atlas.atlas.get_width()) / cols
	var h := float(atlas.atlas.get_height()) / rows
	atlas.region = Rect2((cell % cols) * w, floorf(float(cell) / cols) * h, w, h)
	return atlas


## A round frosted-glass button with an icon (as the gear menus use), its label just under
## the circle. `icon` null: the label's first letter stands in for the picture.
static func round_icon(icon_tex: Texture2D, text: String, on_press: Callable, side := 110.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(side, side)
	b.size = Vector2(side, side)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var round := StyleBoxFlat.new()
		round.set_corner_radius_all(int(side / 2.0))
		round.corner_detail = 32
		round.bg_color = Color(0.82, 0.92, 0.96, 0.42 if state.begins_with("hover") else 0.34)
		round.border_color = Color(1, 1, 1, 0.5) if not state.ends_with("pressed") else ACCENT
		round.set_border_width_all(2)
		round.shadow_color = Color(0, 0, 0, 0.35)
		round.shadow_size = 12
		round.shadow_offset = Vector2(0, 4)
		b.add_theme_stylebox_override(state, round)
	var pic := TextureRect.new()
	pic.name = "Icon"
	pic.texture = icon_tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.position = Vector2(side, side) * 0.15
	pic.size = Vector2(side, side) * 0.7
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pic)
	if icon_tex == null:
		b.text = text.substr(0, 1)
		b.add_theme_font_size_override("font_size", 40)
	var l := label(text, 22)
	l.name = "Label"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(side + 80, 30)
	l.position = Vector2(-40, side + 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


## A big tile button: icon, title and a short line under it.
static func tile(cell: int, title: String, line: String, on_press: Callable, size := Vector2(360, 140)) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(on_press)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 18
	row.offset_right = -14
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var pic := icon(cell, minf(size.y - 30.0, 110.0))
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 2)
	row.add_child(words)
	var t := label(title, 28, INK, size.x - pic.custom_minimum_size.x - 60)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(t)
	if line != "":
		var l := label(line, 20, MUTED, size.x - pic.custom_minimum_size.x - 60)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		words.add_child(l)
	return b


## Marks a button as the main action: marigold, so the next step is obvious.
static func primary(b: Button) -> Button:
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = ACCENT if state == "normal" else ACCENT.lightened(0.12 if state == "hover" else -0.1)
		box.set_corner_radius_all(22)
		box.shadow_color = Color(0, 0, 0, 0.25)
		box.shadow_size = 10
		box.shadow_offset = Vector2(0, 4)
		box.anti_aliasing_size = 1.2
		b.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, Color("1b2a35"))
	# Text inside a tile is in its own labels: dark too, readable on marigold.
	for l in b.find_children("*", "Label", true, false):
		l.add_theme_color_override("font_color", Color("1b2a35") if l.get_index() == 0 else Color("1b2a35", 0.75))
	return b


## Fades a control in with a small rise (scale), after `delay` seconds.
static func appear(node: Control, delay := 0.0) -> void:
	node.modulate.a = 0.0
	node.pivot_offset = node.custom_minimum_size * 0.5
	node.scale = Vector2.ONE * 0.97
	var tw := node.create_tween().set_parallel()
	tw.tween_property(node, "modulate:a", 1.0, 0.35).set_delay(delay)
	tw.tween_property(node, "scale", Vector2.ONE, 0.45).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## A labelled form line: name on the left, control on the right.
static func field(title: String, control: Control, title_width := 420.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var l := label(title, 26, MUTED, title_width)
	l.custom_minimum_size = Vector2(title_width, 72)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	row.add_child(control)
	return row


## A large on-screen keyboard for the touch table (it has no keyboard): digits,
## letters A-Z and "-", with delete and clear. Each key types into `target`: a text field,
## or a Callable that returns the field to type into (one keyboard for several fields).
## `extra` adds a row of keys, e.g. ".:/_" for an address or a file path.
static func keyboard(target: Variant, key := 92.0, extra := "") -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	var rows := ["1234567890", "QWERTYUIOP", "ASDFGHJKL-", "ZXCVBNM"]
	if extra != "": rows.append(extra)
	for keys in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		for k in keys:
			var letter: String = k
			row.add_child(button(letter, func(): _type(target, letter), key, key * 0.86, 32))
		if keys == "ZXCVBNM":
			row.add_child(button("⌫  delete", func(): _type(target, "BACK"), key * 2.2, key * 0.86, 26))
			row.add_child(button("clear", func(): _type(target, "CLEAR"), key * 1.6, key * 0.86, 26))
		col.add_child(row)
	return col


static func _type(target_or_finder: Variant, k: String) -> void:
	var target: LineEdit = target_or_finder.call() if target_or_finder is Callable else target_or_finder
	if target == null: return
	match k:
		"BACK": target.text = target.text.left(maxi(target.text.length() - 1, 0))
		"CLEAR": target.text = ""
		_:
			if target.max_length > 0 and target.text.length() >= target.max_length: return
			target.text += k
	target.caret_column = target.text.length()
	target.text_changed.emit(target.text)
