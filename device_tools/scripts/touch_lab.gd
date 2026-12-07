extends Control
## Touch lab: records raw IR-frame contacts for set scenarios, so the ghost-touch
## filter can be tuned from real numbers instead of guesses.
##
## Each scenario draws a fixed guide (targets, pads, rings) in millimetres, so
## recordings made on different days or tables can be compared. A recording
## saves every contact event (down, move, up) with its time and position in mm
## to user://touch_lab/<date>_<time>_<scenario>.jsonl:
##   line 1        {"type": "header", scenario, width_mm, mm_per_px, ...}
##   lines 2..n-1  {"t": ms, "i": contact index, "e": "d"|"m"|"u", "x": mm, "y": mm}
##   last line     {"type": "summary", ...}   (see summarise())
## tools/touch_lab_report.py turns a folder of recordings into a table.
## Keys: Esc = back, Space = record / stop, F11 = fullscreen.

const PegLibrary = preload("res://games/pegboard/scripts/peg_library.gd")

const PANEL_W := 460.0
const GHOST_MS := 50.0        # contacts shorter than this look like ghosts
const REST_MS := 2000.0       # contacts that stay longer than this look like a resting hand
const NEAR_MM := 60.0         # a new contact this close to another one joins a cluster
const FRAME_LIMIT := 10       # the frame reports at most this many contacts
const TRAIL := 40

const BG := Color("142129")
const PANEL := Color("1c2e3b")
const INK := Color("f2ece1")
const MUTED := Color("a9b6bf")
const ACCENT := Color("f2a541")
const GUIDE := Color(0.95, 0.92, 0.88, 0.22)
const LIVE := Color("3fa7a3")
const GHOST := Color("e5674f")

## Each scenario: id, button text, short instruction, guide kind.
const SCENARIOS := [
	["finger_taps", "Finger taps", "Tap each circle once with one fingertip.", "targets"],
	["palm_rest", "Resting palm", "Rest the whole hand flat in the box for 10 s, then lift it.", "palm"],
	["fist", "Fist / knuckles", "Touch each circle with a closed fist.", "targets"],
	["side_hand", "Side of hand", "Slide the side of the hand to each circle.", "targets"],
	["forearm", "Forearm resting", "Rest the forearm on the near edge and tap each circle.", "targets"],
	["sleeve", "Sleeve / cloth", "Drag a sleeve or dupatta slowly along the arrow.", "sleeve"],
	["five_line", "5 fingers: line", "Rest five fingertips on the pads; lift and tap each in turn.", "pads_line"],
	["five_arc", "5 fingers: arc", "Rest five fingertips on the pads; lift and tap each in turn.", "pads_arc"],
	["five_edge", "5 fingers: edge", "Palm on the table edge outside the frame; fingertips on the pads; lift and tap each.", "pads_edge"],
	["board_hand", "Board + hand", "Place a pegboard in the ring and keep holding it for 5 s.", "ring"],
	["slide", "Slide paths", "Slide one finger from home along each line.", "slides"],
	["free", "Free", "Anything else; describe it in the note.", "none"],
]

## Where recordings go. Tests point this somewhere else.
static var folder := "user://touch_lab"
## Tests set this false so the window is not switched to full screen.
static var go_fullscreen := true

var mm_per_px := 920.0 / 1920.0
var scenario := 0
var recording := false
var events: Array[Dictionary] = []

var _start_us := 0
var _live: Dictionary = {}      # index -> {"pos": Vector2 (px), "trail": Array[Vector2], "since": float ms}
var _marks: Array[Dictionary] = []   # recently ended contacts: {"pos", "ghost", "until"}
var _max_live := 0
var _last_summary := {}
var _last_path := ""

var _record_button: Button
var _status: Label
var _summary_label: Label
var _hint: Label
var _note: LineEdit
var _scenario_buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mm_per_px = PegLibrary.new().width_mm / get_viewport().get_visible_rect().size.x
	_build_panel()
	_choose(0)
	# Millimetres are only true when the canvas fills the whole screen.
	if go_fullscreen: get_window().mode = Window.MODE_FULLSCREEN


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	# Windows also sends every touch as a mouse click, which Godot turns back into
	# a touch (emulate_touch_from_mouse). Those copies are not frame contacts.
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) 			and event.device == InputEvent.DEVICE_ID_EMULATION and DisplayServer.is_touchscreen_available():
		return
	if event is InputEventScreenTouch:
		var now := _now_ms()
		if event.pressed:
			_live[event.index] = {"pos": event.position, "trail": [event.position], "since": now}
			_max_live = maxi(_max_live, _live.size())
			_add_event(event.index, "d", event.position)
		else:
			_end_contact(event.index, event.position, now)
			_add_event(event.index, "u", event.position)
		# Touches in the drawing area never reach the panel buttons behind them.
		if event.position.x < _play_width(): get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index in _live:
			var c: Dictionary = _live[event.index]
			c.pos = event.position
			c.trail.append(event.position)
			if c.trail.size() > TRAIL: c.trail.pop_front()
		_add_event(event.index, "m", event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE: _back()
			KEY_SPACE: toggle_recording()
			KEY_F11: get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


func _end_contact(index: int, position: Vector2, now: float) -> void:
	if index not in _live: return
	var held: float = now - float(_live[index].since)
	_marks.append({"pos": position, "ghost": held < GHOST_MS, "until": now + 1500.0})
	_live.erase(index)


func _add_event(index: int, kind: String, position: Vector2) -> void:
	if not recording: return
	events.append({"t": snappedf(_now_ms(), 0.01), "i": index, "e": kind,
		"x": snappedf(position.x * mm_per_px, 0.1), "y": snappedf(position.y * mm_per_px, 0.1)})


func _now_ms() -> float:
	return (Time.get_ticks_usec() - _start_us) / 1000.0


# ---------------------------------------------------------------- recording

func toggle_recording() -> void:
	if recording: stop_recording()
	else: start_recording()


func start_recording() -> void:
	events.clear()
	_max_live = _live.size()
	_start_us = Time.get_ticks_usec()
	recording = true
	_record_button.text = "■  Stop"
	_summary_label.text = ""


## Stops, summarises and saves. Returns the saved file path ("" if nothing was recorded).
func stop_recording() -> String:
	recording = false
	_record_button.text = "●  Record"
	var duration := _now_ms()
	_last_summary = summarise(events, duration)
	_summary_label.text = _describe(_last_summary)
	_last_path = _save(duration) if events.size() > 0 else ""
	if _last_path != "": _summary_label.text += "\nSaved " + _last_path.get_file()
	return _last_path


func _save(duration: float) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var id: String = SCENARIOS[scenario][0]
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("T", "_")
	var path := "%s/%s_%s.jsonl" % [folder, stamp, id]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return ""
	var size := get_viewport().get_visible_rect().size
	file.store_line(JSON.stringify({"type": "header", "scenario": id, "note": _note.text,
		"started": Time.get_datetime_string_from_system(), "duration_ms": snappedf(duration, 0.1),
		"width_mm": snappedf(mm_per_px * size.x, 0.1), "mm_per_px": mm_per_px,
		"screen_px": [size.x, size.y], "fullscreen": get_window().mode == Window.MODE_FULLSCREEN,
		"guide_mm": guide_points_mm(), "app_version": ProjectSettings.get_setting("application/config/version", "")}))
	for e in events: file.store_line(JSON.stringify(e))
	file.store_line(JSON.stringify(_last_summary.merged({"type": "summary"})))
	return path


## Numbers that describe one recording. Pure function, so tests can check it.
##   contacts          contacts that started (down events)
##   ghost_contacts    contacts shorter than GHOST_MS
##   resting_contacts  contacts longer than REST_MS
##   open_contacts     contacts that never ended (no "up" seen)
##   max_simultaneous  most contacts down at once; frame_limit_hit if it reached FRAME_LIMIT
##   median_contact_ms median contact duration
##   report_hz         median rate of move events of one contact
##   cluster_starts    contacts that started within NEAR_MM of another live contact
##   still_jitter_mm   median spread of contacts held over 300 ms (stationary noise)
static func summarise(list: Array[Dictionary], duration_ms: float) -> Dictionary:
	var live := {}                 # index -> {"t0", "pts": Array[Vector2], "times": Array[float]}
	var durations: Array[float] = []
	var intervals: Array[float] = []
	var jitters: Array[float] = []
	var ghosts := 0
	var resting := 0
	var clusters := 0
	var most := 0
	var contacts := 0
	for e in list:
		var at := Vector2(e.x, e.y)
		match e.e:
			"d":
				contacts += 1
				for other in live.values():
					if (other.pts.back() as Vector2).distance_to(at) < NEAR_MM:
						clusters += 1
						break
				live[e.i] = {"t0": e.t, "pts": [at], "times": [e.t]}
				most = maxi(most, live.size())
			"m":
				if e.i in live:
					var c: Dictionary = live[e.i]
					intervals.append(e.t - float(c.times.back()))
					c.pts.append(at)
					c.times.append(e.t)
			"u":
				if e.i in live:
					var c: Dictionary = live[e.i]
					var held: float = e.t - float(c.t0)
					durations.append(held)
					if held < GHOST_MS: ghosts += 1
					if held > REST_MS: resting += 1
					if held > 300.0: jitters.append(_spread(c.pts))
					live.erase(e.i)
	var positive := intervals.filter(func(v): return v > 0.0)
	var step := _median(positive)
	return {
		"duration_ms": snappedf(duration_ms, 0.1),
		"events": list.size(),
		"contacts": contacts,
		"ghost_contacts": ghosts,
		"resting_contacts": resting,
		"open_contacts": live.size(),
		"max_simultaneous": most,
		"frame_limit_hit": most >= FRAME_LIMIT,
		"median_contact_ms": snappedf(_median(durations), 0.1),
		"report_hz": snappedf(1000.0 / step, 0.1) if step > 0.0 else 0.0,
		"cluster_starts": clusters,
		"still_jitter_mm": snappedf(_median(jitters), 0.01),
	}


static func _median(values: Array) -> float:
	if values.is_empty(): return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var mid := sorted.size() / 2
	return float(sorted[mid]) if sorted.size() % 2 == 1 else (float(sorted[mid - 1]) + float(sorted[mid])) * 0.5


## Largest distance of a contact's positions from their average (mm).
static func _spread(points: Array) -> float:
	var centre := Vector2.ZERO
	for p in points: centre += p
	centre /= points.size()
	var far := 0.0
	for p in points: far = maxf(far, (p as Vector2).distance_to(centre))
	return far


func _describe(s: Dictionary) -> String:
	return "\n".join([
		"Contacts %d   ghosts (<%d ms) %d   resting (>%d s) %d" % [s.contacts, GHOST_MS, s.ghost_contacts, REST_MS / 1000, s.resting_contacts],
		"Most at once %d%s   never ended %d" % [s.max_simultaneous, "  (FRAME LIMIT)" if s.frame_limit_hit else "", s.open_contacts],
		"Median contact %d ms   report rate %.0f Hz" % [s.median_contact_ms, s.report_hz],
		"Started in a cluster %d   still jitter %.1f mm" % [s.cluster_starts, s.still_jitter_mm],
	])


# ---------------------------------------------------------------- guides

## The guide of the current scenario as points in mm (also saved in the header).
func guide_points_mm() -> Array:
	var w := _play_width() * mm_per_px
	var h := get_viewport().get_visible_rect().size.y * mm_per_px
	var points: Array = []
	match SCENARIOS[scenario][3]:
		"targets":
			for row in 3:
				for col in 3: points.append([w * (0.2 + 0.3 * col), h * (0.22 + 0.28 * row)])
		"palm": points.append([w * 0.5, h * 0.55])
		"pads_line":
			for i in 5: points.append([w * 0.5 + (i - 2) * 22.0, h * 0.55])
		"pads_arc", "pads_edge":
			var base := Vector2(w * 0.5, h * 0.55 if SCENARIOS[scenario][3] == "pads_arc" else h - 30.0)
			for p in [Vector2(-55, 18), Vector2(-26, -24), Vector2(0, -32), Vector2(23, -26), Vector2(43, -12)]:
				var q: Vector2 = base + p
				points.append([q.x, q.y])
		"ring": points.append([w * 0.5, h * 0.5])
		"slides":
			points.append([w * 0.5, h - 60.0])
			for a in [-40.0, 0.0, 40.0]:
				var q := Vector2(w * 0.5, h - 60.0) + Vector2.from_angle(deg_to_rad(-90.0 + a)) * 320.0
				points.append([q.x, q.y])
		"sleeve": points.append_array([[w * 0.15, h * 0.5], [w * 0.85, h * 0.5]])
	return points


func _draw() -> void:
	var size_ := get_viewport().get_visible_rect().size
	draw_rect(Rect2(Vector2.ZERO, size_), BG)
	_draw_guide()
	_marks = _marks.filter(func(m): return m.until > _now_ms())
	for m in _marks:
		var colour: Color = GHOST if m.ghost else MUTED
		if m.ghost:
			draw_line(m.pos + Vector2(-10, -10), m.pos + Vector2(10, 10), colour, 3.0, true)
			draw_line(m.pos + Vector2(-10, 10), m.pos + Vector2(10, -10), colour, 3.0, true)
		else:
			draw_arc(m.pos, 14.0, 0, TAU, 24, Color(colour, 0.6), 2.0, true)
	var font := get_theme_default_font()
	for index in _live:
		var c: Dictionary = _live[index]
		if c.trail.size() > 1: draw_polyline(PackedVector2Array(c.trail), Color(LIVE, 0.5), 3.0, true)
		draw_circle(c.pos, 22.0, Color(LIVE, 0.35), true, -1.0, true)
		draw_arc(c.pos, 22.0, 0, TAU, 32, LIVE, 3.0, true)
		draw_string(font, c.pos + Vector2(26, -20), str(index), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	if recording:
		draw_circle(Vector2(30, 30), 10.0, GHOST, true, -1.0, true)


func _draw_guide() -> void:
	var px := 1.0 / mm_per_px
	var kind: String = SCENARIOS[scenario][3]
	var pts := guide_points_mm().map(func(p): return Vector2(p[0], p[1]) * px)
	match kind:
		"targets":
			for p in pts: draw_arc(p, 20.0 * px, 0, TAU, 48, GUIDE, 3.0, true)
		"palm":
			var box := Rect2(pts[0] - Vector2(50, 90) * px, Vector2(100, 180) * px)
			draw_rect(box, GUIDE, false, 3.0)
		"pads_line", "pads_arc", "pads_edge":
			for p in pts: draw_circle(p, 11.0 * px, GUIDE, true, -1.0, true)
			if kind == "pads_edge":
				draw_string(get_theme_default_font(), Vector2(pts[0].x - 60, get_viewport().get_visible_rect().size.y - 6), "palm rests outside the frame  ↓", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MUTED)
		"ring":
			draw_arc(pts[0], 45.0 * px, 0, TAU, 64, GUIDE, 4.0, true)
		"slides":
			draw_circle(pts[0], 15.0 * px, GUIDE, true, -1.0, true)
			for i in range(1, pts.size()):
				draw_line(pts[0], pts[i], GUIDE, 4.0, true)
				draw_arc(pts[i], 20.0 * px, 0, TAU, 48, GUIDE, 3.0, true)
		"sleeve":
			draw_line(pts[0], pts[1], GUIDE, 6.0, true)
			draw_colored_polygon(PackedVector2Array([pts[1], pts[1] + Vector2(-30, -18), pts[1] + Vector2(-30, 18)]), GUIDE)


func _process(_delta: float) -> void:
	if recording:
		_status.text = "Recording  %.1f s   events %d   now %d   most %d" % [_now_ms() / 1000.0, events.size(), _live.size(), _max_live]
	else:
		_status.text = "Ready   contacts now %d" % _live.size()
	queue_redraw()


# ---------------------------------------------------------------- panel

func _play_width() -> float:
	return get_viewport().get_visible_rect().size.x - PANEL_W


func _build_panel() -> void:
	var size_ := get_viewport().get_visible_rect().size
	var bg := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	bg.add_theme_stylebox_override("panel", style)
	bg.position = Vector2(size_.x - PANEL_W, 0)
	bg.size = Vector2(PANEL_W, size_.y)
	add_child(bg)
	var box := VBoxContainer.new()
	box.position = Vector2(18, 16)
	box.size = Vector2(PANEL_W - 36, size_.y - 32)
	box.add_theme_constant_override("separation", 8)
	bg.add_child(box)

	var title := Label.new()
	title.text = "TOUCH LAB"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", INK)
	box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for i in SCENARIOS.size():
		var b := Button.new()
		b.text = SCENARIOS[i][1]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2((PANEL_W - 44) / 2.0, 52)
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_constant_override("h_separation", 0)
		b.pressed.connect(_choose.bind(i))
		grid.add_child(b)
		_scenario_buttons.append(b)

	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(PANEL_W - 36, 70)
	_hint.add_theme_font_size_override("font_size", 20)
	_hint.add_theme_color_override("font_color", ACCENT)
	box.add_child(_hint)

	_note = LineEdit.new()
	_note.placeholder_text = "note: who, which hand, setup…"
	_note.add_theme_font_size_override("font_size", 20)
	box.add_child(_note)

	_record_button = Button.new()
	_record_button.text = "●  Record"
	_record_button.custom_minimum_size = Vector2(0, 72)
	_record_button.add_theme_font_size_override("font_size", 30)
	_record_button.pressed.connect(toggle_recording)
	box.add_child(_record_button)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 18)
	_status.add_theme_color_override("font_color", MUTED)
	box.add_child(_status)

	_summary_label = Label.new()
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.custom_minimum_size = Vector2(PANEL_W - 36, 0)
	_summary_label.add_theme_font_size_override("font_size", 18)
	_summary_label.add_theme_color_override("font_color", INK)
	box.add_child(_summary_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for item in [["Folder", _open_folder], ["Back", _back]]:
		var b := Button.new()
		b.text = item[0]
		b.custom_minimum_size = Vector2((PANEL_W - 44) / 2.0, 56)
		b.clip_text = true
		b.pressed.connect(item[1])
		row.add_child(b)


func _choose(index: int) -> void:
	if recording: return
	scenario = index
	for i in _scenario_buttons.size(): _scenario_buttons[i].button_pressed = i == index
	_hint.text = SCENARIOS[index][2]


func _open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	OS.shell_open(ProjectSettings.globalize_path(folder))


func _back() -> void:
	if recording: stop_recording()
	get_tree().change_scene_to_file("res://scenes/ui/launcher.tscn")
