extends Control
## The base of the cognitive assessments (tasks C1-C3): what they share.
## A therapist is present and runs it:
##   intro      what the test is and what to say to the patient
##   check_in   the hand used (the patient's better hand by default: these tasks measure
##              searching, attention and memory, not the arm), single finger or whole hand,
##              sitting or standing
##   practice   one practice, not scored, then the scored part (the task decides)
##   results    a picture of what was done, one line of numbers, Save / Don't save
## The layouts are fixed (cognitive_logic.gd), the same for every patient and every time.
## No time pressure is shown, no right/wrong sound: a touched item is marked, nothing more.
##
## A touch: the contacts that land within GATHER_MS of the first and within CLUSTER_MM of it
## are one touch. Single finger: where the first contact landed; whole hand: their centre.
## A contact shorter than GHOST_MS beside another one is a ghost and left out. Single finger
## with 3 or more contacts is a resting hand: not counted (resting_hand). Contacts that land
## beside a touch still held down belong to it (a hand settling), so they never count twice.
## 8 or more contacts at once: "Clear the table", touches are not counted meanwhile.
##
## The therapist's tools sit behind the gear (top left): Prompt (counts a repeated
## instruction, saved as prompts), Not yet (the patient cannot do the task: ends, saved as
## "not yet", not as a score of 0) and End (the patient says they are finished).
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Table = preload("res://scripts/core/table.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Store = preload("res://scripts/core/store.gd")
const Art = preload("res://scripts/common/launcher_art.gd")
const CL = preload("res://assessments/scripts/cognitive_logic.gd")

const GATHER_MS := 100.0
const GHOST_MS := 50.0
const CLUSTER_MM := 100.0
const BUSY := 8
const NOTICE_S := 2.4
## Extra room around an item that still counts as touching it (mm).
const SLACK_FINGER_MM := 10.0
const SLACK_HAND_MM := 25.0
const BAR_MARGIN := 16.0
const BAR_H := 124.0
const RESULTS_SHIFT := 130.0
const SOUND_MARK := "res://assets/audio/select_001.ogg"
const SOUND_DONE := "res://assets/audio/assessment/reach_done.ogg"

const BG := Color("142129")
const ITEM := Color("f2ece1")
const FOUND := Color("3fa7a3")
const GOLD := Color("f2a541")
const FAINT := Color(0.95, 0.93, 0.88, 0.18)
const SAND := Color("c9b48a")
const PREVIOUS := Color("a99bd6")

## Tests turn this off.
static var go_fullscreen := true

var phase := "intro"            # intro, check_in, practice, test, results
var arm := "right"              # the hand used
var touch_mode := "finger"
var clock_ms := 0.0
var tries: Array = []           # rows of the tries file (the task decides what one is)
var record := {}
var saved_path := ""
var prompts := 0
var resting_hand := 0           # touches not counted: a resting hand (single finger)
var busy_count := 0             # times the table was busy
var _started_at := ""
var _test_at := 0.0             # when the scored part began (ms)
var test_started := false
var _contacts := {}             # index -> {"mm": Vector2, "t0": float, "up": float}
var _gather := {}               # {"t0", "ids": []} while a touch is gathering
var _held := {}                 # index -> true: contacts of touches already counted
var _busy := false
var _form := {}
var _panel: Control
var _glass: Control
var _prompt: Label
var _notice_label: Label
var _notice_until := 0.0
var _gear: Button
var _tools: Array = []
var _status: Label
var _anim := 0.0
var _saved := false
var _discard_armed := false
var _sounds := {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if go_fullscreen: get_window().mode = Window.MODE_FULLSCREEN
	var side := str(Session.patient.get("affected_arm", "left"))
	arm = str(Session.check_in.get("hand", "right" if side == "left" else "left"))
	touch_mode = str(Session.check_in.get("touch_mode", "finger"))
	_glass = Art.new()
	_glass.kind = "space"
	_glass.size = get_viewport().get_visible_rect().size
	add_child(_glass)
	_panel = Control.new()
	add_child(_panel)
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0.07, 0.12, 0.16, 0.85)
	backing.set_corner_radius_all(30)
	backing.content_margin_left = 30
	backing.content_margin_right = 30
	backing.content_margin_top = 8
	backing.content_margin_bottom = 10
	_prompt = UiKit.label("", 40, ITEM)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_stylebox_override("normal", backing)
	_prompt.visible = false
	add_child(_prompt)
	_notice_label = UiKit.label("", 28, ITEM)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.add_theme_stylebox_override("normal", backing)
	_notice_label.visible = false
	add_child(_notice_label)
	for item in [["mark", SOUND_MARK, -14.0], ["done", SOUND_DONE, -2.0]]:
		if ResourceLoader.exists(item[1]):
			var player := AudioStreamPlayer.new()
			player.stream = load(item[1])
			player.volume_db = item[2]
			add_child(player)
			_sounds[item[0]] = player
	_build_intro()


# ---------------------------------------------------------------- what a task fills in

func _kind() -> String:
	return ""


## {"title", "length", "what", "say"} for the intro card.
func _intro_info() -> Dictionary:
	return {}


func _begin_practice() -> void:
	pass


## A counted touch at `mm` (table mm). info: {"t": ms, "contacts": n}.
func _touched(_mm: Vector2, _info: Dictionary) -> void:
	pass


## Every frame while practising or testing.
func _tick() -> void:
	pass


## The task's results (record), built when it ends.
func _make_record(_reason: String) -> Dictionary:
	return {}


## The results file's columns and row, the tries file's columns.
func _summary_fields() -> Array:
	return []


func _summary_row() -> Dictionary:
	return {}


func _try_fields() -> Array:
	return []


## One line under "... done" on the results bar, and last time's.
func _result_line() -> String:
	return ""


func _previous_line(_prev: Dictionary) -> String:
	return ""


func _draw_task() -> void:
	pass


func _draw_results() -> void:
	pass


# ---------------------------------------------------------------- shared helpers

func screen_mm() -> Vector2:
	return Table.to_mm(get_viewport().get_visible_rect().size)


func field() -> Rect2:
	return CL.field(screen_mm())


func _px(mm: Vector2) -> Vector2:
	return Table.to_px(mm)


func _r_px(mm: float) -> float:
	return mm / Table.mm_per_px()


func slack_mm() -> float:
	return SLACK_HAND_MM if touch_mode == "whole hand" else SLACK_FINGER_MM


## The item of `items` whose centre is nearest `mm`, if the touch is on it (its radius plus
## the slack), else {}.
func item_at(items: Array, mm: Vector2, size_mm := CL.ITEM_MM) -> Dictionary:
	var best := {}
	var best_d := INF
	for it in items:
		var d: float = mm.distance_to(it.mm)
		if d <= size_mm * 0.5 + slack_mm() and d < best_d:
			best = it
			best_d = d
	return best


func _play(sound: String) -> void:
	if _sounds.has(sound): _sounds[sound].play()


func _clear_panel() -> void:
	# Out of the tree at once: a touch in the same frame must not reach an old button.
	for c in _panel.get_children():
		_panel.remove_child(c)
		c.queue_free()
	_gear = null
	_status = null
	_tools.clear()


func _row(sep := 14) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", sep)
	return row


func _col(sep := 12) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", sep)
	return col


func say(text: String) -> void:
	if _prompt == null: return
	if text != _prompt.text:
		_prompt.text = text
		_prompt.reset_size()
	_prompt.visible = text != ""
	var width := get_viewport().get_visible_rect().size.x
	_prompt.position = Vector2((width - _prompt.size.x) * 0.5, 28.0)


func _show_notice(text: String) -> void:
	_notice_label.text = text
	_notice_label.reset_size()
	_notice_label.visible = true
	var view := get_viewport().get_visible_rect().size
	_notice_label.position = Vector2((view.x - _notice_label.size.x) * 0.5, view.y - 120.0)
	_notice_until = clock_ms + NOTICE_S * 1000.0


func elapsed_ms() -> float:
	return clock_ms - _test_at


# ---------------------------------------------------------------- intro and check-in

func _top_back(on_press: Callable) -> void:
	var b := UiKit.button("‹  back", on_press, 170, 64, 24)
	b.position = Vector2(24, 16)
	_panel.add_child(b)


func _build_intro() -> void:
	_clear_panel()
	phase = "intro"
	say("")
	_top_back(_leave)
	var info := _intro_info()
	var card := UiKit.card(Vector2(1200, 0))
	card.position = Vector2(360, 110)
	_panel.add_child(card)
	UiKit.appear(card)
	var col := _col(20)
	card.add_child(col)
	var head := _row(22)
	head.add_child(UiKit.icon(UiKit.ASSESS, 110))
	var words := _col(4)
	words.add_child(UiKit.label(info.get("title", ""), 46))
	var who := Session.patient_code() if Session.recording() else "practice, not saved"
	words.add_child(UiKit.label("%s  ·  %s" % [who, info.get("length", "")], 24, UiKit.MUTED))
	head.add_child(words)
	col.add_child(head)
	var steps := [
		[UiKit.PATIENT, "Seat the patient", "Facing the middle of the table. The patient uses their better hand, unless the team decides otherwise."],
		[UiKit.ASSESS, "What it shows", info.get("what", "")],
		[UiKit.CHECK_IN, "Say to the patient", info.get("say", "")],
	]
	for i in steps.size():
		var line := _row(20)
		line.add_child(UiKit.icon(steps[i][0], 70))
		var w := _col(2)
		w.add_child(UiKit.label("%d   %s" % [i + 1, steps[i][1]], 30))
		w.add_child(UiKit.label(steps[i][2], 22, UiKit.MUTED, 960))
		line.add_child(w)
		col.add_child(line)
		UiKit.appear(line, 0.15 + i * 0.1)
	col.add_child(UiKit.primary(UiKit.button("Next: check-in", _build_check_in, 340, 84)))
	queue_redraw()


func step_back() -> void:
	if phase == "check_in": _build_intro()
	else: _leave()


## The hand used, how it touches, sitting or standing; its button starts the practice.
func _build_check_in() -> void:
	_clear_panel()
	phase = "check_in"
	_top_back(step_back)
	var card := UiKit.card(Vector2(1300, 0))
	card.position = Vector2(310, 120)
	_panel.add_child(card)
	UiKit.appear(card)
	var col := _col(18)
	card.add_child(col)
	var head := _row(20)
	head.add_child(UiKit.icon(UiKit.CHECK_IN, 80))
	head.add_child(UiKit.label("Check-in  ·  %s" % (Session.patient_code() if Session.recording() else "practice"), 40))
	col.add_child(head)
	_form = {
		"hand": UiKit.choice(["Left", "Right"], arm.capitalize(), 170),
		"touch": UiKit.choice(["Single finger", "Whole hand"], "Whole hand" if touch_mode == "whole hand" else "Single finger", 240),
		"position": UiKit.choice(["Sitting", "Standing"], "Sitting", 190),
	}
	for q in [[UiKit.REACH, "Hand used", _form.hand], [UiKit.PATIENT, "Touches with", _form.touch],
			[UiKit.PATIENT, "Position", _form.position]]:
		var line := _row(20)
		var pic := UiKit.icon(q[0], 56)
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(pic)
		line.add_child(UiKit.field(q[1], q[2], 360))
		col.add_child(line)
	col.add_child(UiKit.label("Use the same hand and touch every time, so the results can be compared.", 22, UiKit.MUTED))
	col.add_child(UiKit.primary(UiKit.button("Start", save_check_in, 300, 84)))
	queue_redraw()


func save_check_in() -> void:
	arm = UiKit.chosen(_form.hand).to_lower()
	touch_mode = "whole hand" if UiKit.chosen(_form.touch) == "Whole hand" else "finger"
	Session.check_in = {"arm": arm, "hand": arm, "touch_mode": touch_mode,
		"position": UiKit.chosen(_form.position).to_lower(), "trunk": "", "seat_distance_cm": null}
	Session.log_event("check_in", Session.check_in)
	start()


func start() -> void:
	_clear_panel()
	tries.clear()
	prompts = 0
	resting_hand = 0
	busy_count = 0
	test_started = false
	_contacts.clear()
	_gather.clear()
	_held.clear()
	_started_at = Store.now_iso()
	Session.log_event("assessment_start", {"kind": _kind(), "touch_mode": touch_mode, "hand": arm})
	_build_tools()
	phase = "practice"
	_begin_practice()
	queue_redraw()


## The practice is over: the scored part starts now.
func begin_test() -> void:
	phase = "test"
	test_started = true
	_test_at = clock_ms
	Session.log_event("test_start", {"kind": _kind()})
	_update_status()


# ---------------------------------------------------------------- therapist tools (gear)

func _build_tools() -> void:
	_gear = UiKit.button("⚙", toggle_tools, 96, 96, 44)
	_gear.position = Vector2(24, 20)
	_panel.add_child(_gear)
	var items := [["Prompt given", add_prompt], ["Not yet", not_yet], ["End", end_now]]
	_tools.clear()
	for i in items.size():
		var b := UiKit.button(items[i][0], items[i][1], 230, 72, 24)
		b.position = Vector2(136, 20 + i * 86)
		b.visible = false
		_panel.add_child(b)
		_tools.append(b)
	_status = UiKit.label("", 20, UiKit.INK, 420)
	_status.position = Vector2(30, 290)
	_status.visible = false
	_panel.add_child(_status)


func toggle_tools() -> void:
	var open: bool = _tools.is_empty() or not _tools[0].visible
	for b in _tools:
		b.visible = open
		if open: UiKit.appear(b)
	if _status: _status.visible = open
	_update_status()


func _close_tools() -> void:
	for b in _tools: b.visible = false
	if _status: _status.visible = false


func _update_status() -> void:
	if _status == null: return
	_status.text = "%s  ·  prompts %d" % ["Practice" if phase == "practice" else "Scored", prompts]


## Therapist: the instruction was given again.
func add_prompt() -> void:
	if phase not in ["practice", "test"]: return
	prompts += 1
	Session.log_event("prompt", {"kind": _kind(), "n": prompts, "practice": phase == "practice"})
	_show_notice("Prompt counted  ·  %d" % prompts)
	_update_status()


## Therapist: the patient cannot do this task yet.
func not_yet() -> void:
	if phase in ["practice", "test"]: finish("not yet")


## Therapist: the patient says they are finished.
func end_now() -> void:
	if phase == "practice": finish("not yet")
	elif phase == "test": finish("ended")


# ---------------------------------------------------------------- touches

func _input(event: InputEvent) -> void:
	var viewport := get_viewport()
	if UiKit.handle_touch(self, event):
		viewport.set_input_as_handled()
		return
	if not is_inside_tree() or phase not in ["practice", "test"]: return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag): return
	# Windows' mouse copies are not frame contacts.
	if event.device == InputEvent.DEVICE_ID_EMULATION and DisplayServer.is_touchscreen_available(): return
	var mm := Table.to_mm(event.position)
	if event is InputEventScreenTouch:
		if event.pressed: _contact_down(event.index, mm)
		else: _contact_up(event.index)
	elif _contacts.has(event.index):
		_contacts[event.index].now = mm


func _contact_down(index: int, mm: Vector2) -> void:
	_contacts[index] = {"mm": mm, "now": mm, "t0": clock_ms, "up": -1.0}
	if _contacts.size() >= BUSY:
		if not _busy:
			_busy = true
			busy_count += 1
			Session.log_event("table_busy", {"contacts": _contacts.size()})
		_show_notice("Please clear the table")
		_gather.clear()
		for i in _contacts: _held[i] = true
		return
	if _busy:
		_held[index] = true
		return
	# Beside a touch still held down (a hand settling): part of it, never a new touch.
	for i in _held:
		if _contacts.has(i) and _contacts[i].now.distance_to(mm) <= CLUSTER_MM:
			_held[index] = true
			return
	if not _gather.is_empty():
		var first: Dictionary = _contacts.get(_gather.ids[0], {"mm": mm})
		if clock_ms - float(_gather.t0) <= GATHER_MS and first.mm.distance_to(mm) <= CLUSTER_MM:
			_gather.ids.append(index)
			return
		_resolve()
	_gather = {"t0": clock_ms, "ids": [index]}


func _contact_up(index: int) -> void:
	if not _contacts.has(index): return
	_contacts[index].up = clock_ms
	_held.erase(index)
	# A contact still gathering stays known until the touch is resolved.
	if _gather.is_empty() or not _gather.ids.has(index): _contacts.erase(index)
	if _contacts.size() < BUSY - 2: _busy = false


## The gathered contacts become one touch (or none: ghosts, a resting hand).
func _resolve() -> void:
	var ids: Array = _gather.ids
	var t0: float = _gather.t0
	_gather = {}
	var real := ids.filter(func(i):
		var c: Dictionary = _contacts.get(i, {})
		if c.is_empty(): return false
		return c.up < 0.0 or c.up - c.t0 >= GHOST_MS or ids.size() == 1)
	for i in ids:
		if _contacts.has(i) and _contacts[i].up >= 0.0: _contacts.erase(i)
		elif _contacts.has(i): _held[i] = true
	if real.is_empty(): return
	if touch_mode == "finger" and real.size() >= 3:
		resting_hand += 1
		Session.log_event("resting_hand", {"contacts": real.size()})
		_show_notice("Touch with one finger")
		return
	var at: Vector2 = _contacts_mm(real)
	_touched(at, {"t": t0, "contacts": real.size()})


func _contacts_mm(ids: Array) -> Vector2:
	if touch_mode == "finger":
		var c: Dictionary = _contacts.get(ids[0], {})
		return c.get("mm", Vector2.ZERO) if not c.is_empty() else _last_mm
	var sum := Vector2.ZERO
	var n := 0
	for i in ids:
		if _contacts.has(i):
			sum += _contacts[i].mm
			n += 1
	return sum / n if n > 0 else _last_mm


var _last_mm := Vector2.ZERO


func _process(delta: float) -> void:
	clock_ms += delta * 1000.0
	_anim += delta
	if _notice_label.visible and clock_ms >= _notice_until: _notice_label.visible = false
	if phase in ["practice", "test"]:
		if not _gather.is_empty() and clock_ms - float(_gather.t0) >= GATHER_MS:
			# Remember the first contact's spot even if it has gone up.
			var c: Dictionary = _contacts.get(_gather.ids[0], {})
			if not c.is_empty(): _last_mm = c.mm
			_resolve()
		_tick()
	queue_redraw()


# ---------------------------------------------------------------- results

func finish(reason := "done") -> void:
	if phase == "results": return
	_close_tools()
	phase = "results"
	say("")
	record = _make_record(reason)
	record["status"] = "not yet" if reason == "not yet" else "done"
	record["end_reason"] = reason
	record["prompts"] = prompts
	record["resting_hand"] = resting_hand
	record["table_busy"] = busy_count
	record["started"] = _started_at
	record["finished"] = Store.now_iso()
	record["previous"] = Patients.last_assessment(Session.patient_code(), _kind()) if Session.recording() else {}
	_saved = false
	_discard_armed = false
	_play("done")
	Session.log_event("assessment_done", {"kind": _kind(), "reason": reason})
	_show_results(true)
	queue_redraw()


const COMMON_FIELDS := ["status", "end_reason", "prompts", "resting_hand", "table_busy", "started", "finished"]


func save_results() -> void:
	if _saved: return
	var row := _summary_row()
	for f in COMMON_FIELDS: row[f] = record.get(f)
	var rows := []
	for i in tries.size():
		var t: Dictionary = tries[i].duplicate()
		t.n = i + 1
		rows.append(t)
	saved_path = Session.save_assessment(_kind(), row, _summary_fields() + COMMON_FIELDS, rows, _try_fields())
	_saved = true
	_show_results()


func discard_results() -> void:
	if not _discard_armed:
		_discard_armed = true
		_show_results()
		return
	Session.log_event("assessment_discarded", {"kind": _kind()})
	_leave()


func _show_results(arrive := false) -> void:
	_clear_panel()
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size = get_viewport().get_visible_rect().size
	_panel.add_child(holder)
	var bar := UiKit.card(Vector2(0, BAR_H), Color(UiKit.SURFACE, 0.92), 20)
	holder.add_child(bar)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = BAR_MARGIN
	bar.offset_right = -BAR_MARGIN
	bar.offset_bottom = -BAR_MARGIN
	bar.offset_top = -BAR_MARGIN - BAR_H
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	UiKit.appear(bar, 0.2 if arrive else 0.0)
	var row := _row(24)
	bar.add_child(row)
	var words := _col(2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	var title: String = _intro_info().get("title", "")
	var head := "Saved" if _saved else ("%s: not yet" % title if record.status == "not yet" else "%s done" % title)
	words.add_child(UiKit.label(head, 34, UiKit.TEAL if _saved else UiKit.INK))
	words.add_child(UiKit.label(_result_line(), 22, UiKit.MUTED))
	var prev: Dictionary = record.get("previous", {})
	if not prev.is_empty():
		words.add_child(UiKit.label("Last time (%s)  %s" % [str(prev.get("saved", "")).substr(0, 10), _previous_line(prev)], 20, PREVIOUS))
	row.add_child(words)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(space)
	if _saved or not Session.recording():
		row.add_child(UiKit.primary(UiKit.button("Done", _leave, 240, 84)))
	else:
		row.add_child(UiKit.primary(UiKit.button("Save", save_results, 240, 84)))
		row.add_child(UiKit.button("Tap again to discard" if _discard_armed else "Don’t save", discard_results,
			300 if _discard_armed else 230, 84, 26))
	queue_redraw()


func _leave() -> void:
	get_tree().change_scene_to_file(Session.return_scene)


func _secs(ms) -> String:
	return "–" if ms == null else "%.1f s" % (float(ms) / 1000.0)


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var before := phase in ["intro", "check_in"]
	if _glass: _glass.visible = before
	if before: return
	draw_rect(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size), BG)
	if phase == "results":
		# Up a little, so the field stays clear of the results bar.
		draw_set_transform(Vector2(0, -RESULTS_SHIFT))
		_draw_results()
		draw_set_transform(Vector2.ZERO)
	else: _draw_task()


## An item: a cream circle or square; `fill` when marked.
func draw_item(it: Dictionary, fill = null, size_mm := CL.ITEM_MM, ring = null) -> void:
	var c := _px(it.mm)
	var r := _r_px(size_mm * 0.5)
	if str(it.get("shape", "circle")) == "square":
		var rect := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
		draw_rect(rect, fill if fill != null else ITEM)
		if ring != null: draw_rect(rect.grow(6.0), ring, false, 3.0)
	else:
		draw_circle(c, r, fill if fill != null else ITEM, true, -1.0, true)
		if ring != null: draw_arc(c, r + 6.0, 0, TAU, 48, ring, 3.0, true)


## The field's zones on the results: faint lines, and "found / total" in each.
func draw_zones(per_zone: Dictionary) -> void:
	var f := field()
	var a := _px(f.position)
	var b := _px(f.end)
	var font := get_theme_default_font()
	draw_rect(Rect2(a, b - a), FAINT, false, 2.0)
	for k in [1, 2]:
		var x := lerpf(a.x, b.x, k / 3.0)
		draw_line(Vector2(x, a.y), Vector2(x, b.y), FAINT, 1.5)
	var mid := (a.y + b.y) * 0.5
	draw_line(Vector2(a.x, mid), Vector2(b.x, mid), FAINT, 1.5)
	for z in CL.ZONES:
		var col: int = ["left", "middle", "right"].find(z.split("_")[0])
		var near: bool = z.ends_with("near")
		# Far zones' counts just above the field, near zones' just below it.
		var at := Vector2(lerpf(a.x, b.x, (col + 0.5) / 3.0), b.y + 34.0 if near else a.y - 14.0)
		var v: Dictionary = per_zone.get(z, {"found": 0, "total": 0})
		draw_string(font, at - Vector2(60, 0), "%d / %d" % [v.found, v.total], HORIZONTAL_ALIGNMENT_CENTER, 120, 22, Color(ITEM, 0.7))
