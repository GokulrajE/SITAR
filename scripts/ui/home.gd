extends Control
## SITAR Home, the start screen (scenes/ui/launcher.tscn). Frosted glass over a calm
## gradient. States:
##   patients   welcome card + one tile per patient (tap = log in, no PIN) + Register
##   menu       the patient's menu: Play games or Assessments, and Done.
##              A patient without an assessment may play the thinking games (Attention, Memory,
##              Perception, Numbers); Movement and Pegboard wait for the reach check.
##   new_id     register, step 1: the therapist types the patient ID on the on-screen
##              keyboard (hospital or study number; no automatic numbers, no names)
##   form       register, step 2 (details), or edit a patient (configdata.csv)
##   therapist  hold the SITAR logo for HOLD_SECONDS: edit patients, practice, mm grid, developer
##   developer  developer settings (dev_settings.gd): server, agent, laptop ID, touch filter
## The tiles are the patients registered here and the NeuroDash server's patients for this
## device (neuro_dash.gd); a tap asks the server first, so one patient trains on one laptop.
## The gear at the top right (every state) opens Settings: record the boards, touch
## tools, mm grid, full screen, sound and credits. Left of it, on the patients screen only,
## the power button closes SITAR (after "Close SITAR?").
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Store = preload("res://scripts/core/store.gd")
const Table = preload("res://scripts/core/table.gd")
const Art = preload("res://scripts/common/launcher_art.gd")
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")
const DevSettings = preload("res://scripts/core/dev_settings.gd")

const CHOOSE_GAME := "res://scenes/ui/choose_game.tscn"
const ASSESSMENTS := "res://scenes/ui/assessments.tscn"
const MM_GRID := "res://device_tools/scenes/mm_grid.tscn"
const PEG_SETUP := "res://games/pegboard/scenes/peg_setup.tscn"
const TOUCH_TEST := "res://device_tools/scenes/peg_test.tscn"
const TOUCH_LAB := "res://device_tools/scenes/touch_lab.tscn"
const CREDITS := "Original 3D assets: Nova, drones, golden seeds and night courtyards.
Ocean boat: Kenney Watercraft Kit · Dolphin: Quaternius Fish Pack — CC0
Garden models: Kenney Nature Kit — CC0 (kenney.nl/assets/nature-kit)

Sound effects: Kenney Interface Sounds — CC0
Typeface: Nunito — SIL Open Font License 1.1
Sensory sounds: alex36917, Luftrum (CC BY 4.0), SDLx (CC BY 3.0)
CC0 sounds: kvgarlic, AntumDeluge, Tozan, Joseph SARDIN
Audio edits: Porrumentzio; full sources in docs/SENSORY_GAMES.md

Cognitive games are practice, not a validated medical treatment.
Source links and licenses: docs/ASSET_CREDITS.md"
const HERO := "res://assets/images/launcher/home_hero.png"
const ASSESS_PICTURE := "res://docs/images/assessment/as_reach_map.png"
const HOLD_SECONDS := 1.5
## Where a long press opens therapist mode: the logo and the word SITAR.
const HOLD_AREA := Rect2(0, 0, 330, 96)

var state := ""
var _page: Control
var _message: Label
var _logo: Control
var _title: Label
## Top-left "back" on every screen except the patient tiles.
var _back: Button
var _form := {}
## The patient being edited ("" while registering a new one), and where the form goes back to.
var _editing := ""
var _form_back := "patients"
## Registering: the patient ID typed in step 1, its field and the hint under it.
var _new_id := ""
var id_field: LineEdit
var _id_hint: Label
var _hold_index := -2           # -2 nothing held, -1 mouse, else a touch index
var _held := 0.0
## Settings: the gear in the top bar and the panel it opens ("" closed, "main", "credits").
var settings := ""
## Set by a tool opened from settings (the touch test) on its way back: settings open again.
static var reopen_settings := false
var _gear: Button
## The power button left of the gear (patients screen only) and its "Close SITAR?" card.
var _power: Button
var _quit_layer: Control
var _settings_layer: Control
## Logging in: waiting for the server's answer.
var _logging_in := false
## patients.json as last drawn, and when to look at it again.
var _list_stamp := 0
var _list_check_in := 0.0
## Developer screen: its fields, the one the keyboard types into, and its status line.
var _dev_fields := {}
var _dev_target: LineEdit
var _dev_status: Label
var _dev_readout: Control
var _dev_float: Control
const LIST_CHECK_SECONDS := 2.0
## The NEURO TECH GYM welcome screen (a self-contained module in res://neuro_gym/): over Home
## when the app starts, and again after IDLE_SECONDS untouched on the patient tiles.
const WELCOME := "res://neuro_gym/neuro_gym.tscn"
const IDLE_SECONDS := 180.0
## Off in headless runs (tests), so it never covers what they check.
static var welcome_enabled := DisplayServer.get_name() != "headless"
static var _welcomed := false
var _welcome: Control
var _idle := 0.0
const DEV_FIELDS := [["server_ip", "Server address"], ["server_port", "Server port"],
	["agent_port", "Agent port (this laptop)"], ["device_id", "Device ID"], ["client_id", "Laptop ID (empty = computer name)"],
	["ghost_gap_ms", "Ghost touch gap (ms)"], ["ghost_near_mm", "Ghost touch distance (mm)"],
	["copy_window_ms", "Mouse copy window (ms)"], ["confirm_ms", "Touch confirm time (ms)"],
	["agent_script", "Agent (agent.py)"], ["sender_script", "Sender (sender.py)"], ["patients_file", "Patient list (empty = per device)"]]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := Art.new()
	bg.kind = "space"
	bg.size = Vector2(1920, 1080)
	add_child(bg)
	var bar := Art.new()
	bar.kind = "bar"
	bar.size = Vector2(1920, 96)
	add_child(bar)
	_logo = Art.new()
	_logo.kind = "logo"
	_logo.position = Vector2(24, 0)
	_logo.size = Vector2(90, 96)
	_logo.pivot_offset = Vector2(45, 48)
	add_child(_logo)
	_title = UiKit.label("SITAR", 40)
	_title.position = Vector2(128, 22)
	add_child(_title)
	_back = UiKit.button("‹  back", go_back, 170, 68, 26)
	_back.position = Vector2(24, 14)
	add_child(_back)
	# The same soft-3D glass gear as in the assessments (reach tools sheet, cell 0).
	_gear = UiKit.round_icon(UiKit.sheet_cell(GEAR_SHEET, 3, 2, 0), "", open_settings, 84.0)
	_gear.tooltip_text = "Settings"
	_gear.position = Vector2(1812, 6)
	add_child(_gear)
	_power = UiKit.round_icon(null, "", ask_quit, 84.0)
	_power.text = ""
	_power.tooltip_text = "Close SITAR"
	_power.position = Vector2(1708, 6)
	var glyph := PowerGlyph.new()
	glyph.size = _power.size
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power.add_child(glyph)
	add_child(_power)
	_message = UiKit.label("", 24, UiKit.ACCENT)
	_message.position = Vector2(60, 1030)
	add_child(_message)
	_page = Control.new()
	_page.position = Vector2(60, 126)
	_page.size = Vector2(1800, 890)
	add_child(_page)
	Store.write_device(Table.WIDTH_MM, get_viewport().get_visible_rect().size)
	# Back from the games or the assessments: the patient's menu. Practice ends here.
	if Session.recording(): show_state("menu")
	else:
		if Session.practice: Session.finish()
		show_state("patients")
	if NeuroDash.notice != "":
		_say(NeuroDash.notice)
		NeuroDash.notice = ""
	if reopen_settings:
		reopen_settings = false
		open_settings.call_deferred()
	elif not _welcomed and state == "patients":
		_welcomed = true
		show_welcome()


## The welcome screen over Home, until a tap.
func show_welcome() -> void:
	if not welcome_enabled or is_instance_valid(_welcome): return
	_welcome = load(WELCOME).instantiate()
	_welcome.closed.connect(func():
		_welcome = null
		_idle = 0.0)
	add_child(_welcome)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey:
		_idle = 0.0
	# The welcome screen takes every touch: a tap closes it, nothing behind it is pressed.
	if is_instance_valid(_welcome):
		if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
			_welcome.dismiss()
		if not event is InputEventKey: get_viewport().set_input_as_handled()
		return
	# The "Close SITAR?" card takes every touch: its buttons, or anywhere else = stay.
	if is_instance_valid(_quit_layer):
		if TouchButtons.is_finger_down(event):
			get_viewport().set_input_as_handled()
			var choice := TouchButtons.button_at(_quit_layer, event.position)
			if choice: TouchButtons.press(choice)
			else: cancel_quit()
		elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE: cancel_quit()
		return
	_watch_hold(event)
	# Take the viewport first: a button may change the scene and take this node out of the tree.
	var viewport := get_viewport()
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11: toggle_fullscreen()
		elif event.keycode == KEY_ESCAPE and settings != "": close_settings()
		return
	# Open settings keep touches away from the screen behind: the icons, the gear, or
	# anywhere else folds the fan back (the credits card stays until its back button).
	if settings == "":
		if UiKit.handle_touch(self, event): viewport.set_input_as_handled()
		return
	if not TouchButtons.is_finger_down(event): return
	viewport.set_input_as_handled()
	# The gear first: the icons start under it and slide out.
	var hit: BaseButton = _gear if _gear.get_global_rect().has_point(event.position) else TouchButtons.button_at(_settings_layer, event.position)
	if hit: TouchButtons.press(hit)
	elif settings == "main" and not (_box and _box.get_global_rect().has_point(event.position)): close_settings()


## A long press on the logo opens therapist mode.
func _watch_hold(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and HOLD_AREA.has_point(event.position) and _hold_index == -2:
			_hold_index = event.index
			_held = 0.0
		elif not event.pressed and event.index == _hold_index:
			_hold_index = -2
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed and HOLD_AREA.has_point(event.position) and _hold_index == -2:
			_hold_index = -1
			_held = 0.0
		elif not event.pressed and _hold_index == -1:
			_hold_index = -2


func _process(delta: float) -> void:
	_watch_list(delta)
	if state == "patients" and settings == "" and not is_instance_valid(_welcome):
		_idle += delta
		if _idle >= IDLE_SECONDS: show_welcome()
	if _hold_index == -2 or state != "patients":
		_logo.scale = Vector2.ONE
		return
	_held += delta
	_logo.scale = Vector2.ONE * (1.0 + 0.15 * minf(_held / HOLD_SECONDS, 1.0))
	if _held >= HOLD_SECONDS:
		_hold_index = -2
		show_state("therapist")


func show_state(next: String) -> void:
	state = next
	_message.text = ""
	for child in _page.get_children(): child.queue_free()
	var root := next == "patients"
	# The patient's menu has no back button: its Done button goes back to the patients.
	_back.visible = not root and next != "menu"
	_logo.visible = root
	_power.visible = root
	_title.position.x = 128 if root else (220 if _back.visible else 40)
	_title.text = {"menu": "SITAR   ·   " + Session.patient_code(), "form": "SITAR   ·   patient details",
		"new_id": "SITAR   ·   register a patient", "therapist": "SITAR   ·   therapist",
		"developer": "SITAR   ·   developer"}.get(next, "SITAR")
	call("_build_" + next)


## Back: from the menu (ends the session), the form or therapist mode to the patient tiles.
func go_back() -> void:
	match state:
		"menu": end_session()
		"new_id": show_state(_form_back)
		"form": show_state("new_id" if _editing == "" else _form_back)
		"developer": show_state("therapist")
		_: show_state("patients")


func _say(text: String) -> void:
	_message.text = text
	_message.modulate.a = 0.0
	create_tween().tween_property(_message, "modulate:a", 1.0, 0.25)


# ---------------------------------------------------------------- closing the app

## The power button: a card asks before SITAR closes.
func ask_quit() -> void:
	if is_instance_valid(_quit_layer): return
	_quit_layer = ColorRect.new()
	(_quit_layer as ColorRect).color = Color(0.02, 0.06, 0.09, 0.6)
	_quit_layer.size = Vector2(1920, 1080)
	_quit_layer.z_index = 50
	add_child(_quit_layer)
	var box := UiKit.card(Vector2(760, 0), UiKit.SURFACE, 40)
	_quit_layer.add_child(box)
	var col := _vbox(26)
	box.add_child(col)
	col.add_child(UiKit.label("Close SITAR?", 48))
	col.add_child(UiKit.label("Patients' work is already saved.", 26, UiKit.MUTED, 680))
	var row := _hbox(24)
	col.add_child(row)
	row.add_child(UiKit.button("Stay", cancel_quit, 320, 96, 32))
	row.add_child(UiKit.primary(UiKit.button("Close SITAR", quit_app, 320, 96, 32)))
	box.reset_size()
	box.position = (Vector2(1920, 1080) - box.size) * 0.5
	UiKit.appear(box)


func cancel_quit() -> void:
	if is_instance_valid(_quit_layer): _quit_layer.queue_free()
	_quit_layer = null


## Ends any session as when the window is closed, then quits.
func quit_app() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()


## A power symbol (an open ring and a bar) for the close button.
class PowerGlyph extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.22
		var ink := Color("f2ece1")
		draw_arc(c + Vector2(0, 2), r, deg_to_rad(-60), deg_to_rad(240), 40, ink, 5.0, true)
		draw_line(c + Vector2(0, -r - 6), c + Vector2(0, -2), ink, 5.0, true)


# ---------------------------------------------------------------- small helpers

func _vbox(sep := 20) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", sep)
	return box


func _hbox(sep := 20) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", sep)
	return row


func _heading(parent: Control, text: String, line := "", width := 1400.0) -> void:
	parent.add_child(UiKit.label(text, 44))
	if line != "": parent.add_child(UiKit.label(line, 24, UiKit.MUTED, width))


## A picture in a rounded frame, cropped to fill it.
func _picture(path: String, frame_size: Vector2, radius := 22) -> Control:
	var frame := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE        # the clip mask: children show where this is opaque
	style.set_corner_radius_all(radius)
	frame.add_theme_stylebox_override("panel", style)
	frame.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	frame.custom_minimum_size = frame_size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(path):
		var pic := TextureRect.new()
		pic.texture = load(path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(pic)
	return frame


## The patient's own colour, as a dot.
func _dot(colour: Color, side := 32.0) -> Panel:
	var dot := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.set_corner_radius_all(int(side / 2.0))
	dot.add_theme_stylebox_override("panel", style)
	dot.custom_minimum_size = Vector2(side, side)
	dot.size = Vector2(side, side)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return dot


## A small marigold pill ("Due", "First step").
func _pill(text: String) -> Control:
	var pill := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = UiKit.ACCENT
	style.set_corner_radius_all(18)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", style)
	pill.add_child(UiKit.label(text, 22, Color("1b2a35")))
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return pill


## The patients on the tiles: those registered here and the server's active patients for this
## device, without the ones the server has discharged. `with_server` false: only those here.
func tile_entries(with_server := true) -> Array:
	var server: Dictionary = NeuroDash.server_list() if with_server else {}
	var active: Dictionary = server.get("active", {})
	var gone: Array = server.get("discharged", []).map(func(g): return str(g).to_upper())
	var out := []
	var seen := {}
	var spelled := {}   # "WHYNOT" -> "WhyNot": the server's spelling of a patient registered here
	for id in active: spelled[str(id).to_upper()] = str(id)
	for entry in Patients.patients():
		var id := str(entry.patient_id).to_upper()
		seen[id] = true
		if id in gone: continue
		if spelled.has(id) and spelled[id] != str(entry.patient_id):
			entry = entry.duplicate()
			entry["local_id"] = entry.patient_id
			entry.patient_id = spelled[id]
		out.append(entry)
	for id in active:
		if seen.has(str(id).to_upper()) or Patients.server_id_problem(id) != "": continue
		out.append({"patient_id": id, "affected_arm": str(active[id]).to_lower(),
			"tile_colour": Patients.COLOURS[absi(hash(id)) % Patients.COLOURS.size()], "from_server": true})
	out.sort_custom(func(a, b): return str(a.patient_id) < str(b.patient_id))
	return out


## A grid of patient tiles; `on_tap` gets the patient ID.
func _patient_grid(parent: Control, on_tap: Callable, with_status: bool, columns := 3, tile_size := Vector2(330, 130)) -> int:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 20)
	parent.add_child(grid)
	var i := 0
	for entry in tile_entries(with_status):
		var id := str(entry.patient_id)
		var line := "%s arm" % str(entry.affected_arm).capitalize()
		if with_status:
			match Patients.assessment_state(id):
				"needed": line = "First: reach check"
				"due": line = "Reach check due"
		var b := UiKit.tile(UiKit.PATIENT, id, line, on_tap.bind(id), tile_size)
		var dot := _dot(Color(str(entry.tile_colour)), 26)
		dot.position = Vector2(tile_size.x - 44, 18)
		b.add_child(dot)
		grid.add_child(b)
		UiKit.appear(b, 0.05 + i * 0.03)
		i += 1
	return i


# ---------------------------------------------------------------- patients (log in, register)

func _build_patients() -> void:
	# Left: a welcome card with the picture and the way to register.
	var welcome := UiKit.card(Vector2(640, 890), UiKit.GLASS, 22)
	_page.add_child(welcome)
	UiKit.appear(welcome)
	var w := _vbox(18)
	welcome.add_child(w)
	w.add_child(_picture(HERO, Vector2(596, 330)))
	w.add_child(UiKit.label("Welcome to SITAR", 44))
	w.add_child(UiKit.label("Practice at the table, a little every day.", 26, UiKit.MUTED, 580))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	w.add_child(spacer)
	w.add_child(UiKit.tile(UiKit.NEW_PATIENT, "Register a patient", "New here? Sign up with a number", start_new, Vector2(596, 140)))
	w.add_child(UiKit.tile(UiKit.PRACTICE, "Practice", "Try the games, nothing saved", _practice, Vector2(596, 140)))
	# Right: who is practising today.
	var people := UiKit.card(Vector2(1120, 890), UiKit.GLASS, 28)
	people.position = Vector2(680, 0)
	_page.add_child(people)
	UiKit.appear(people, 0.08)
	var p := _vbox(14)
	people.add_child(p)
	_heading(p, "Who is practising today?", "Tap your number.", 1000)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1064, 700)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(scroll)
	_list_stamp = NeuroDash.list_stamp()
	if _patient_grid(scroll, choose_patient, true) == 0:
		scroll.queue_free()
		p.add_child(UiKit.label("No patients yet. Tap “Register a patient” to add the first one.", 28, UiKit.MUTED, 1000))


## The patient tapped their tile: start the session and show the patient's menu (without an
## assessment the menu marks Assessments as the first step).
## The NeuroDash server is asked first: a patient training on another laptop is not started.
func choose_patient(id: String) -> void:
	if _logging_in: return
	_logging_in = true
	_say("One moment …")
	var reply: Dictionary = await NeuroDash.login(id)
	_logging_in = false
	if not is_inside_tree() or state != "patients": return
	if not reply.ok:
		_say(str(reply.get("message", "%s is training on another laptop." % id)))
		return
	# Registered here with other capitals than on the server: take the server's spelling.
	for entry in tile_entries():
		if str(entry.patient_id) == id and entry.has("local_id"): Patients.respell(str(entry.local_id), id)
	# A patient from the server list logs in here for the first time: their folder.
	if Patients.load_patient(id).is_empty():
		var arm := ""
		for entry in tile_entries():
			if str(entry.patient_id) == id: arm = str(entry.affected_arm)
		Patients.create_patient(id, {"affected_arm": arm}, true)
	Session.start(id)
	show_state("menu")


# ---------------------------------------------------------------- the patient's menu

func _build_menu() -> void:
	var id := Session.patient_code()
	var status := Patients.assessment_state(id)
	var head := _hbox(20)
	_page.add_child(head)
	var dot := _dot(Color(str(Session.patient.get("tile_colour", "3fa7a3"))), 44)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(dot)
	var words := _vbox(2)
	words.add_child(UiKit.label("Hello, %s" % id, 52))
	var line: String = {"needed": "Thinking games are open. Movement and Pegboard open after the reach check.",
		"due": "A new reach check is due. Ask your therapist when you can."}.get(status, "What would you like to do today?")
	words.add_child(UiKit.label(line, 26, UiKit.MUTED, 1400))
	head.add_child(words)
	var cards := _hbox(40)
	cards.position = Vector2(0, 150)
	_page.add_child(cards)
	var games := _menu_card(HERO, "Play games", "Attention, memory, perception and numbers" if status == "needed" else "Attention, memory, movement and more", open_games)
	var assess := _menu_card(ASSESS_PICTURE, "Assessments", "The reach check, with your therapist", open_assessments,
		{"needed": "First step", "due": "Due"}.get(status, ""), true)
	cards.add_child(games)
	cards.add_child(assess)
	UiKit.appear(games, 0.05)
	UiKit.appear(assess, 0.12)
	var done := UiKit.button("Done  ·  back to the patients", end_session, 460, 84, 28)
	done.position = Vector2(0, 790)
	_page.add_child(done)


## One big glass card of the menu: a picture, a title and a line. `note` is a pill
## (badge=true) or, for a closed card, the reason it is closed.
func _menu_card(picture: String, title: String, line: String, on_press: Callable, note := "", badge := false) -> Button:
	var closed := note != "" and not badge
	var b := Button.new()
	b.custom_minimum_size = Vector2(880, 600)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	b.disabled = closed
	var col := _vbox(14)
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 24
	col.offset_top = 24
	col.offset_right = -24
	col.offset_bottom = -24
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	col.add_child(_picture(picture, Vector2(832, 400)))
	var row := _hbox(16)
	var t := UiKit.label(title, 44)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(t)
	if badge and note != "": row.add_child(_pill(note))
	col.add_child(row)
	var l := UiKit.label(note if closed else line, 26, UiKit.MUTED, 820)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(l)
	if closed: b.modulate = Color(1, 1, 1, 0.55)
	return b


func open_games() -> void:
	get_tree().change_scene_to_file(CHOOSE_GAME)


func open_assessments() -> void:
	get_tree().change_scene_to_file(ASSESSMENTS)


func end_session() -> void:
	Session.finish()
	show_state("patients")


# ---------------------------------------------------------------- therapist mode

func _build_therapist() -> void:
	var box := _vbox(22)
	box.size = _page.size
	_page.add_child(box)
	_heading(box, "Therapist", "Tap a patient to change their details.")
	var actions := _hbox(20)
	box.add_child(actions)
	actions.add_child(UiKit.tile(UiKit.PRACTICE, "Practice", "Try games, nothing saved", _practice, Vector2(420, 130)))
	actions.add_child(UiKit.tile(UiKit.CALIBRATE, "mm grid", "How pixels become mm", _open_grid, Vector2(420, 130)))
	actions.add_child(UiKit.tile(UiKit.CALIBRATE, "Developer", "Server, laptop, touch filter", show_state.bind("developer"), Vector2(420, 130)))
	actions.add_child(UiKit.primary(UiKit.tile(UiKit.PATIENT, "Done", "Back to the patients", show_state.bind("patients"), Vector2(420, 130))))
	for a in actions.get_children(): UiKit.appear(a, 0.05)
	_patient_grid(box, start_edit, false, 4, Vector2(420, 130))


## patients.json changed (the server's list): draw the tiles again.
func _watch_list(delta: float) -> void:
	if state != "patients" or _logging_in: return
	_list_check_in -= delta
	if _list_check_in > 0.0: return
	_list_check_in = LIST_CHECK_SECONDS
	if NeuroDash.list_stamp() != _list_stamp:
		var said := _message.text
		show_state("patients")
		_message.text = said


# ---------------------------------------------------------------- developer settings

func _build_developer() -> void:
	_dev_fields.clear()
	var values := DevSettings.all()
	var row := _hbox(30)
	_page.add_child(row)
	var left := UiKit.card(Vector2(860, 890), UiKit.GLASS, 26)
	var right := UiKit.card(Vector2(910, 890), UiKit.GLASS, 26)
	row.add_child(left)
	row.add_child(right)
	UiKit.appear(left)
	UiKit.appear(right, 0.08)
	var l := _vbox(6)
	left.add_child(l)
	l.add_child(UiKit.label("Developer settings", 36))
	l.add_child(UiKit.label("Saved on this laptop. Network changes restart the agent.", 22, UiKit.MUTED, 800))
	for item in DEV_FIELDS:
		var key: String = item[0]
		var field := LineEdit.new()
		field.name = key
		field.text = str(values[key]) if key not in DevSettings.FLOATS else str(snappedf(float(values[key]), 0.1))
		if key == "patients_file": field.placeholder_text = "empty = " + DevSettings.patients_file()
		field.custom_minimum_size = Vector2(390, 52)
		field.add_theme_font_size_override("font_size", 24 if key in DevSettings.PATHS else 28)
		field.focus_entered.connect(func(): _dev_target = field)
		_dev_fields[key] = field
		l.add_child(UiKit.field(item[1], field, 410))
	_dev_readout = UiKit.choice(["Show", "Hide"], "Show" if values.debug_readout else "Hide", 160, 24)
	l.add_child(UiKit.field("Status line at the bottom", _dev_readout, 410))
	_dev_float = UiKit.choice(["On", "Off"], "On" if values.bubble_float else "Off", 160, 24)
	l.add_child(UiKit.field("Number games: bubbles float", _dev_float, 410))
	_dev_target = _dev_fields.server_ip
	var r := _vbox(16)
	right.add_child(r)
	r.add_child(UiKit.label("Keyboard  ·  tap a field first", 26, UiKit.MUTED))
	r.add_child(UiKit.keyboard(func(): return _dev_target, 66.0, ".:/_"))
	var actions := _hbox(16)
	actions.add_child(UiKit.primary(UiKit.button("Save", save_developer, 200, 80)))
	actions.add_child(UiKit.button("Restart agent", restart_agent, 250, 80, 26))
	actions.add_child(UiKit.button("Refresh patients", refresh_patients, 280, 80, 26))
	r.add_child(actions)
	_dev_status = UiKit.label(NeuroDash.readout_text(), 22, UiKit.MUTED, 850)
	r.add_child(_dev_status)
	r.add_child(UiKit.label("Agent log: %s" % ProjectSettings.globalize_path(Store.path("neurodash/agent.log")), 18, UiKit.MUTED, 850))


func save_developer() -> void:
	var values := {}
	for key in _dev_fields:
		var text: String = _dev_fields[key].text
		var problem := DevSettings.problem(key, text)
		if problem != "":
			_say("%s: %s" % [key.replace("_", " ").capitalize(), problem])
			_dev_fields[key].grab_focus()
			return
		values[key] = text
	values["debug_readout"] = UiKit.chosen(_dev_readout) == "Show"
	values["bubble_float"] = UiKit.chosen(_dev_float) == "On"
	var changed := DevSettings.save(values)
	NeuroDash.status_changed.emit()
	if changed.any(func(k): return k in DevSettings.AGENT_KEYS):
		await restart_agent()
	else:
		_say("Saved.")
		_update_dev_status()


func restart_agent() -> void:
	_say("Starting the agent again …")
	var ok: bool = await NeuroDash.restart_agent()
	if not is_inside_tree(): return
	_say("Saved. The agent is running." if ok else "Saved, but the agent did not start. See the agent log.")
	_update_dev_status()


func refresh_patients() -> void:
	_say("Asking the server for the patient list …")
	if not await NeuroDash.ensure_agent():
		if is_inside_tree(): _say("The agent did not start. See the agent log.")
		return
	await NeuroDash.refresh()
	if not is_inside_tree(): return
	var server: Dictionary = NeuroDash.server_list()
	_say("%d patients for %s on the server list." % [server.get("active", {}).size(), DevSettings.value("device_id")])
	_update_dev_status()


func _update_dev_status() -> void:
	if state == "developer" and _dev_status and is_instance_valid(_dev_status):
		_dev_status.text = NeuroDash.readout_text()


func _open_grid() -> void:
	Session.return_scene = scene_file_path
	get_tree().change_scene_to_file(MM_GRID)


func _practice() -> void:
	Session.start_practice()
	get_tree().change_scene_to_file(CHOOSE_GAME)


## Register, step 1: the therapist types the patient's ID (no automatic numbers).
func start_new() -> void:
	_editing = ""
	_new_id = ""
	_form_back = state if state in ["patients", "therapist"] else "patients"
	show_state("new_id")


func _build_new_id() -> void:
	var card := UiKit.card(Vector2(1800, 0), UiKit.GLASS, 32)
	_page.add_child(card)
	UiKit.appear(card)
	var col := _vbox(18)
	card.add_child(col)
	var head := _hbox(20)
	head.add_child(UiKit.icon(UiKit.NEW_PATIENT, 84))
	var words := _vbox(4)
	words.add_child(UiKit.label("Register a patient  ·  step 1 of 2", 44))
	words.add_child(UiKit.label("Enter the patient ID, for example the hospital or study number. Letters, numbers and “-”. No names.", 24, UiKit.MUTED, 1400))
	head.add_child(words)
	col.add_child(head)
	var row := _hbox(20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	row.add_child(UiKit.label("Patient ID", 30, UiKit.MUTED))
	id_field = LineEdit.new()
	id_field.max_length = Patients.ID_MAX
	id_field.placeholder_text = "e.g. MRN-20413"
	id_field.custom_minimum_size = Vector2(620, 92)
	id_field.add_theme_font_size_override("font_size", 44)
	id_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	id_field.text = _new_id
	id_field.text_changed.connect(_on_id_changed)
	id_field.text_submitted.connect(func(_t): confirm_id())
	row.add_child(id_field)
	_id_hint = UiKit.label("", 24, UiKit.ACCENT)
	_id_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_id_hint.custom_minimum_size.y = 34
	col.add_child(_id_hint)
	col.add_child(UiKit.keyboard(id_field))
	var actions := _hbox(20)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_child(UiKit.primary(UiKit.button("Next: details  ›", confirm_id, 340, 84)))
	actions.add_child(UiKit.button("Cancel", show_state.bind(_form_back), 220, 84))
	col.add_child(actions)


## Typed letters become capitals; the problem with the ID, if any, shows as you type.
func _on_id_changed(text: String) -> void:
	var up := Patients.clean_id(text)
	if up != text:
		id_field.text = up
		id_field.caret_column = up.length()
	_new_id = up
	var problem := Patients.id_problem(up) if up != "" else ""
	_id_hint.text = problem
	_id_hint.add_theme_color_override("font_color", UiKit.DANGER if problem != "" else UiKit.ACCENT)


## Register, step 2: the details form, once the ID can be used.
func confirm_id() -> void:
	var problem := Patients.id_problem(id_field.text)
	if problem != "":
		_id_hint.text = problem
		_id_hint.add_theme_color_override("font_color", UiKit.DANGER)
		return
	_new_id = Patients.clean_id(id_field.text)
	show_state("form")


func start_edit(id: String) -> void:
	_editing = id
	_form_back = "therapist"
	show_state("form")


# ---------------------------------------------------------------- patient details

func _build_form() -> void:
	var p := Patients.load_patient(_editing) if _editing != "" else {}
	var box := _vbox(18)
	box.size = _page.size
	_page.add_child(box)
	if _editing == "":
		_heading(box, "Register a patient  ·  step 2 of 2  ·  %s" % _new_id, "Affected side, gender and the therapy dates.")
	else:
		_heading(box, "Patient  %s" % _editing, "Changes are saved as a new row; earlier details are kept.")
	var cards := _hbox(30)
	box.add_child(cards)
	var arm_card := UiKit.card(Vector2(885, 420))
	var dates_card := UiKit.card(Vector2(885, 420))
	cards.add_child(arm_card)
	cards.add_child(dates_card)
	UiKit.appear(arm_card, 0.05)
	UiKit.appear(dates_card, 0.15)
	var a := _vbox(12)
	arm_card.add_child(a)
	var b := _vbox(12)
	dates_card.add_child(b)
	var a_head := _hbox(16)
	a_head.add_child(UiKit.icon(UiKit.PATIENT, 64))
	a_head.add_child(UiKit.label("About the patient", 30))
	a.add_child(a_head)
	var b_head := _hbox(16)
	b_head.add_child(UiKit.icon(UiKit.CALIBRATE, 64))
	b_head.add_child(UiKit.label("Therapy", 30))
	b.add_child(b_head)
	# Older patients have "sex" instead of "gender".
	var gender := str(p.get("gender", p.get("sex", ""))).capitalize()
	var four_weeks := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + 28 * 86400)
	_form = {
		"affected_arm": UiKit.choice(["Left", "Right", "Both"], str(p.get("affected_arm", "")).capitalize(), 160),
		"gender": UiKit.choice(["Female", "Male", "Other"], gender, 160),
		"therapy_start": UiKit.date_picker(str(p.get("therapy_start", ""))),
		"therapy_end": UiKit.date_picker(str(p.get("therapy_end", four_weeks))),
	}
	for item in [["Affected side", _form.affected_arm], ["Gender", _form.gender]]:
		a.add_child(UiKit.label(item[0], 26, UiKit.MUTED))
		a.add_child(item[1])
	for item in [["Therapy start date", _form.therapy_start], ["Therapy end date", _form.therapy_end]]:
		b.add_child(UiKit.label(item[0], 26, UiKit.MUTED))
		b.add_child(item[1])
	var actions := _hbox(20)
	box.add_child(actions)
	actions.add_child(UiKit.primary(UiKit.button("Save patient" if _editing == "" else "Save changes", save_form, 320, 84)))
	actions.add_child(UiKit.button("Cancel", show_state.bind(_form_back), 220, 84))


func save_form() -> void:
	var missing := []
	if UiKit.chosen(_form.affected_arm) == "": missing.append("affected side")
	if UiKit.chosen(_form.gender) == "": missing.append("gender")
	if not missing.is_empty():
		_say("Please fill in: " + ", ".join(missing))
		return
	var start := UiKit.date_value(_form.therapy_start)
	var end := UiKit.date_value(_form.therapy_end)
	if end < start:
		_say("The therapy end date is before the start date.")
		return
	var p := Patients.load_patient(_editing) if _editing != "" else {}
	p.merge({
		"affected_arm": UiKit.chosen(_form.affected_arm).to_lower(),
		"gender": UiKit.chosen(_form.gender).to_lower(),
		"therapy_start": start,
		"therapy_end": end,
	}, true)
	var said := ""
	if _editing == "":
		var made := Patients.create_patient(_new_id, p)
		if made.is_empty():
			# The ID was taken in the meantime (or is not valid): back to step 1.
			show_state("new_id")
			_on_id_changed(_new_id)
			return
		said = "%s registered. The patient can now tap their tile." % made.patient_id
	else:
		Patients.save_patient(p)
		said = "%s saved." % _editing
	show_state(_form_back)
	_say(said)


# ---------------------------------------------------------------- settings

## The gear's icons (docs/SETTINGS_ICON_PROMPTS.md): a 4 x 2 sheet.
const SETTINGS_ICONS := "res://assets/images/launcher/settings_icons_4x2.png"
const GEAR_SHEET := "res://assets/images/assessment/reach_tools_3x2.png"
const ICON_BOARDS := 0
const ICON_TOUCH_TEST := 1
const ICON_TOUCH_LAB := 2
const ICON_GRID := 3
const ICON_FULLSCREEN := 4
const ICON_SOUND_ON := 5
const ICON_SOUND_OFF := 6
const ICON_CREDITS := 7
## The icons sit in one glass box under the gear, FAN_COLS to a row, each in a cell of
## FAN_CELL px (the icon and its label under it).
const FAN_ICON := 104.0
const FAN_COLS := 4
const FAN_CELL := Vector2(170, 168)
const FAN_PAD := 28.0
var _fan: Array = []
var _box: Control
var _sound_btn: Button


## Tap the gear: the box of settings icons opens under it; tap it (or anywhere else) again:
## it closes.
func open_settings() -> void:
	if settings != "":
		close_settings()
		return
	_show_settings("main")


func close_settings() -> void:
	settings = ""
	_fan.clear()
	_box = null
	_sound_btn = null
	if _settings_layer:
		_settings_layer.queue_free()
		_settings_layer = null


func _show_settings(page: String) -> void:
	close_settings()
	settings = page
	_settings_layer = Control.new()
	_settings_layer.size = Vector2(1920, 1080)
	_settings_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_settings_layer)
	move_child(_gear, -1)                # the gear stays on top, to fold the icons back
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.08, 0.1, 0.72 if page == "credits" else 0.66)
	shade.size = _settings_layer.size
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_layer.add_child(shade)
	if page == "credits":
		var card := UiKit.card(Vector2(980, 0), UiKit.SURFACE, 36)
		_settings_layer.add_child(card)
		var col := _vbox(18)
		card.add_child(col)
		col.add_child(UiKit.label("Credits", 44))
		col.add_child(UiKit.label(CREDITS, 24, UiKit.MUTED, 900))
		col.add_child(UiKit.label("Practice activities, not a medical treatment. A therapist can help choose games and levels.", 22, UiKit.MUTED, 900))
		col.add_child(UiKit.button("‹  back", _show_settings.bind("main"), 260, 84))
		card.reset_size()
		card.position = (_settings_layer.size - card.size) * 0.5
		UiKit.appear(card)
		return
	var muted := AudioServer.is_bus_mute(0)
	var items := [
		[ICON_BOARDS, "Record boards", record_boards],
		[ICON_TOUCH_TEST, "Touch test", _open_tool.bind(TOUCH_TEST)],
		[ICON_TOUCH_LAB, "Touch lab", _open_tool.bind(TOUCH_LAB)],
		[ICON_GRID, "mm grid", _open_grid],
		[ICON_FULLSCREEN, "Full screen", toggle_fullscreen],
		[ICON_SOUND_OFF if muted else ICON_SOUND_ON, "Sound off" if muted else "Sound on", toggle_sound],
		[ICON_CREDITS, "Credits", _show_settings.bind("credits")],
	]
	# The box: right-aligned under the gear, growing out of the gear's corner.
	var rows := ceili(float(items.size()) / FAN_COLS)
	var box_size := Vector2(FAN_COLS * FAN_CELL.x, rows * FAN_CELL.y) + Vector2(FAN_PAD, FAN_PAD) * 2.0 + Vector2(0, 50)
	var box := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiKit.SURFACE, 0.96)
	style.set_corner_radius_all(28)
	style.border_color = UiKit.GLASS_EDGE
	style.set_border_width_all(2)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 18
	box.add_theme_stylebox_override("panel", style)
	box.size = box_size
	box.position = Vector2(_gear.position.x + _gear.size.x - box_size.x, _gear.position.y + _gear.size.y + 14.0)
	box.pivot_offset = Vector2(box_size.x - _gear.size.x * 0.5, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_layer.add_child(box)
	_box = box
	var title := UiKit.label("Settings", 28, UiKit.MUTED)
	title.position = Vector2(FAN_PAD + 6, FAN_PAD - 8)
	box.add_child(title)
	box.scale = Vector2.ONE * 0.9
	box.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(box, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(box, "modulate:a", 1.0, 0.15)
	for i in items.size():
		var item: Array = items[i]
		var b := UiKit.round_icon(UiKit.sheet_cell(SETTINGS_ICONS, 4, 2, item[0]), item[1], item[2], FAN_ICON)
		var cell := Vector2(i % FAN_COLS, i / FAN_COLS)
		b.position = Vector2(FAN_PAD, FAN_PAD + 50) + cell * FAN_CELL + Vector2((FAN_CELL.x - FAN_ICON) * 0.5, 0)
		box.add_child(b)
		_fan.append(b)
		if item[2] == toggle_sound: _sound_btn = b
		b.pivot_offset = Vector2(FAN_ICON, FAN_ICON) * 0.5
		b.scale = Vector2.ONE * 0.6
		b.modulate.a = 0.0
		var delay := 0.08 + i * 0.03
		tween.tween_property(b, "scale", Vector2.ONE, 0.25).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(b, "modulate:a", 1.0, 0.18).set_delay(delay)


## The pegboard set-up: record each board with its object; Done comes back to Home.
func record_boards() -> void:
	preload("res://games/pegboard/scripts/peg_setup.gd").back_to = scene_file_path
	get_tree().change_scene_to_file(PEG_SETUP)


func _open_tool(scene: String) -> void:
	get_tree().change_scene_to_file(scene)


func toggle_fullscreen() -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


## Sound on or off; the fan stays open and its icon changes.
func toggle_sound() -> void:
	var muted := not AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, muted)
	if _sound_btn and is_instance_valid(_sound_btn):
		(_sound_btn.get_node("Icon") as TextureRect).texture = UiKit.sheet_cell(SETTINGS_ICONS, 4, 2, ICON_SOUND_OFF if muted else ICON_SOUND_ON)
		(_sound_btn.get_node("Label") as Label).text = "Sound off" if muted else "Sound on"
