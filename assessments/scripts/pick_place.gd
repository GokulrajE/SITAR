extends "res://assessments/scripts/timed_reach.gd"
## Pick and place assessment (task M4). Built on timed reach: same intro, touch mode
## (finger or whole hand, for the hand that rests on home), check-in, plan (set once from
## the reach check, then kept; Reset on the intro), gear and results. The patient moves ONE
## real pegboard; the pegboard tracker knows it by its recorded three-leg pattern
## (pegboard set-up), so a board must be recorded first. Only board legs count as the
## board: the hand on the glass is never a board.
##
## Layout (pick_place_logic.gd): one target in each of the 7 directions at 70% of the reach,
## measured from the fixed home spot in the middle. The therapist
## stands the board on the START spot once (set-up); after that the patient handles it.
## Each try the board is picked up from where it stands (the last target) and put on the
## next target, so the board's own start is measured, not assumed.
##
## One try (one practice, then the 7 targets):
##   home     the board stands on the table and the patient rests their finger (or hand)
##            on the white circle until the gold ring is full (HOLD_MS)...
##   ready    ...then a fixed but unpredictable wait (as the timed reach). Lifting the hand
##            early: a false start, the wait starts again.
##   go       the target appears (its circle, a line from the board to it, one flash ring
##            and a soft blip): "Pick up the board and put it on the circle".
##   slide    the board moved without being lifted: "Please lift the board" and the try is
##            done again later (invalid "slid"). No sliding.
##   placed   the board lands away from where it was: the first landing counts. Within
##            ON_TARGET_MM: the gold burst and chime; otherwise a soft arrow from the
##            board's centre to the target's. "Now back to the white circle"...
##   back     ...the try ends when the hand is back on the white circle (or BACK_LIMIT_MS).
##
## Times (ms). Board times come from the raw leg contacts, not the tracker's later events:
##   reaction_ms  cue -> the hand leaves the white circle
##   reach_ms     hand leaves home -> the board leaves the glass (reach and grasp: the glass
##                cannot see the moment the hand closes on the board)
##   carry_ms     board lifted -> its first leg touches the glass again
##   legs_ms      first leg -> third leg down: a level landing is short, a tilted one longer
##   back_ms      board down -> the hand back on the white circle
##   place_ms     cue -> board down;  total_ms  cue -> hand back home
## Distances (mm, straight lines: the glass does not see the hand in the air):
##   reach_dist_mm  home -> the board;  carry_dist_mm  the board -> where it landed;
##   back_dist_mm   where it landed -> home
## Placement: error_mm (centre to target centre), along/across (as in target accuracy),
## angle_deg (recorded only; turning is its own test).
const PL = preload("res://assessments/scripts/pick_place_logic.gd")
const AL = preload("res://assessments/scripts/accuracy_logic.gd")
const Library = preload("res://games/pegboard/scripts/peg_library.gd")
const Tracker = preload("res://games/pegboard/scripts/peg_tracker.gd")
const PegArt = preload("res://games/pegboard/scripts/peg_art.gd")

## The right board moved this far while still standing: a slide.
const SLIDE_MM := 20.0
## A board seen in a new place with all new legs, this far from before: it was lifted and
## placed between two frames of the tracker (it reported neither).
const JUMP_MM := 30.0
## Put down again this close to where it was picked up: not a placement (it goes on).
const SAME_PLACE_MM := 25.0
const PLACE_LIMIT_MS := 30000.0
const BACK_LIMIT_MS := 15000.0
const FEEDBACK_S2 := 1.4
## After the board lands: the landing plays first, then the call back home.
const BACK_CALL_S := 0.5
const BOARDS_TEXT := "Record a board in the pegboard set-up first."
const PP_TRY_FIELDS := ["n", "key", "deg", "board", "object", "dist_mm", "target_x_mm", "target_y_mm",
	"from_x_mm", "from_y_mm", "practice", "valid", "invalid_reason", "end", "on_target", "foreperiod_ms",
	"false_starts", "reaction_ms", "reach_ms", "carry_ms", "legs_ms", "back_ms", "place_ms", "total_ms",
	"reach_dist_mm", "carry_dist_mm", "back_dist_mm", "place_x_mm", "place_y_mm", "error_mm", "along_mm",
	"across_mm", "angle_deg"]
const PP_FIELDS := ["placed", "on_target", "place_median_ms", "reaction_median_ms", "reach_median_ms",
	"carry_median_ms", "legs_median_ms", "back_median_ms", "total_median_ms", "error_median_mm", "slides",
	"false_starts", "not_yet", "board", "board_object", "distance_source", "home_x_mm", "home_y_mm",
	"tries_total", "order", "layout", "started", "finished"]

var lib
var tracker: Node
var _down_at := {}              # contact index -> when it came down (ms)
var _up_at := {}                # contact index -> when it went up (ms)
var _pts := {}                  # contact index -> where it is (mm)
var _ids_of := {}               # board -> its leg contacts, last seen
var _centre_of := {}            # board -> its centre (mm), last seen
var _start_centre := Vector2.ZERO   # the board's centre at the cue
var _lift_t := -1.0
var _back_at := -1.0            # the hand back on the white circle (ms)
var _start_btn: Button
var _board_line: Label          # on the set-up card: is the board on the start spot
var _place := {}
## The board used in this test (a recorded slot), chosen when Start is pressed.
var board := ""


func _ready() -> void:
	lib = Library.new()
	tracker = Tracker.new()
	tracker.lib = lib
	add_child(tracker)
	tracker.set_process(false)          # fed and updated by this scene, so the times line up
	tracker.set_process_input(false)
	tracker.placed.connect(_on_placed)
	tracker.lifted.connect(_on_lifted)
	super()


func _kind() -> String:
	return "pick_place"


func _title() -> String:
	return "pick and place"


func _plan_keys() -> Array:
	return PL.keys()


func _from_reach(reach: Dictionary) -> Dictionary:
	return PL.from_reach(reach)


func _share_text() -> String:
	return "one in each direction, 70%"


## The last pick and place with this same layout: an older layout's result is neither copied
## (its targets) nor compared with (its times).
func _previous() -> Dictionary:
	var prev := super()
	return prev if str(prev.get("layout", "")) == PL.LAYOUT else {}


func target_r() -> float:
	return PL.BOARD_R_MM


func dist_of(k: String):
	return PL.fit(plan.dist.get(k), Logic.room(home_mm, PL.deg_of(k), screen_mm()))


## The targets that can be tested (on the screen), in the fixed order.
func targets() -> Array:
	return PL.TARGETS.filter(func(k): return dist_of(k) != null)


func _intro_info() -> Dictionary:
	return {"title": "Pick and place", "length": "7 directions, about 5 minutes",
		"home": "Fixed in the middle, as in every assessment. The board goes on the marked spot once; after that the patient moves it from target to target, one in each direction.",
		"say": "“Rest your %s on the white circle. When a circle lights up, pick up the board, put it on the circle, then come back to the white circle.”" % _body_part()}


## The recorded boards (slots with an object).
func boards() -> Array:
	return Library.SLOTS.filter(func(s): return str(lib.assigned.get(s, "")) != "" and lib.legs.has(s))


func object_of(b: String) -> String:
	return str(lib.object_of(b))


func _name(b: String) -> String:
	return Library.name_of(object_of(b))


func _boards_text() -> String:
	return BOARDS_TEXT


func _build_intro() -> void:
	if boards().is_empty(): plan.blocked = BOARDS_TEXT
	elif plan.get("blocked", "") == BOARDS_TEXT: plan.erase("blocked")
	super()


func _mode_name(mode: String) -> String:
	return "Pegboard" if mode == "board" else super(mode)


# ---------------------------------------------------------------- set-up

## The therapist stands the board on the marked start spot; Start comes alive once a
## recorded board stands there.
func _build_setup() -> void:
	_clear_panel()
	phase = "setup"
	var card := UiKit.card(Vector2(760, 0), Color(UiKit.SURFACE, 0.9), 22)
	card.position = Vector2(30, 24)
	_panel.add_child(card)
	UiKit.appear(card)
	var col := _col(10)
	card.add_child(col)
	var head := _row(16)
	head.add_child(UiKit.icon(UiKit.REACH, 64))
	head.add_child(UiKit.label("Stand the board on the marked spot", 32))
	col.add_child(head)
	col.add_child(UiKit.label("Any recorded board. After this the patient moves it.", 22, UiKit.MUTED, 700))
	_board_line = UiKit.label("", 24)
	col.add_child(_board_line)
	var row := _row(14)
	_start_btn = UiKit.primary(UiKit.button("Start", start, 240, 80))
	row.add_child(_start_btn)
	row.add_child(UiKit.button("‹  back", _build_check_in, 200, 80))
	col.add_child(row)
	_update_setup()
	_prompt.text = ""
	queue_redraw()


func _update_setup() -> void:
	if _start_btn == null or not is_instance_valid(_start_btn): return
	var b := _board_on_start()
	_board_line.text = ("%s  ·  on the spot" % _name(b)) if b != "" else "No board on the spot yet"
	_board_line.add_theme_color_override("font_color", UiKit.TEAL if b != "" else UiKit.MUTED)
	_start_btn.disabled = b == ""


## A recorded board standing on the start spot, or "".
func _board_on_start() -> String:
	var spot := target_mm(PL.START)
	for b in boards():
		if tracker.present.has(b) and Table.to_mm(tracker.present[b].centre).distance_to(spot) <= PL.ON_SPOT_MM:
			return b
	return ""


# ---------------------------------------------------------------- the protocol

func start() -> void:
	board = _board_on_start()
	if board == "" and not boards().is_empty(): board = boards()[0]
	queue = [{"key": PL.PRACTICE, "practice": true}]
	for k in targets(): queue.append({"key": k, "practice": false})
	tries.clear()
	_repeats.clear()
	_n_try = 0
	_started_at = Store.now_iso()
	Session.log_event("assessment_start", {"kind": _kind(), "home_mm": [home_mm.x, home_mm.y],
		"board": board, "object": object_of(board), "touch_mode": touch_mode, "arm": arm,
		"order": targets(), "source": plan.source})
	_clear_panel()
	_build_tools()
	_next()


func _next() -> void:
	if queue.is_empty():
		if _last_scored_valid(): _ask_last()
		else: finish()
		return
	current = queue.pop_front()
	current.deg = PL.deg_of(current.key)
	phase = "home"
	_reset_try()
	_update_status()


func _reset_try() -> void:
	super()
	_lift_t = -1.0
	_back_at = -1.0
	_place = {}


func _cue() -> void:
	phase = "go"
	_cue_at = clock_ms
	_lit_at = clock_ms
	if not current.practice: _n_try += 1
	if tracker.present.has(board): _start_centre = Table.to_mm(tracker.present[board].centre)
	_play("home")
	Session.log_event("cue", {"key": current.key, "practice": current.practice, "foreperiod_ms": _fore})


# ---------------------------------------------------------------- input, the hand and the boards

func _input(event: InputEvent) -> void:
	var viewport := get_viewport()
	if UiKit.handle_touch(self, event):
		viewport.set_input_as_handled()
		return
	if not is_inside_tree(): return
	if phase == "results":
		_results_tap(event)
		return
	if phase in ["intro", "touch_mode", "check_in"]: return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag): return
	if event.device == InputEvent.DEVICE_ID_EMULATION and DisplayServer.is_touchscreen_available(): return
	var now := _stamp()
	if event is InputEventScreenTouch:
		if event.pressed:
			_down_at[event.index] = now
			_pts[event.index] = Table.to_mm(event.position)
		else:
			_up_at[event.index] = now
			_pts.erase(event.index)
	else:
		_pts[event.index] = Table.to_mm(event.position)
	tracker._input(event)
	# The hand leaving the white circle: the moment its last contact there goes.
	if phase == "go" and _left_at < 0.0 and _home_contacts().is_empty(): _left_at = now
	elif phase == "ready" and _home_contacts().is_empty(): _false_start()


## The hand's contacts on the white circle: any contact there that is not a board's leg.
func _home_contacts() -> Array:
	var legs := {}
	for b in tracker.present:
		for id in tracker.present[b].ids: legs[id] = true
	return _pts.keys().filter(func(i): return not legs.has(i) and (_pts[i] as Vector2).distance_to(home_mm) <= home_r())


## Since when the hand has rested on the white circle (its earliest contact there), or -1.
func _on_home_since() -> float:
	var t := INF
	for i in _home_contacts(): t = minf(t, float(_down_at.get(i, clock_ms)))
	return t if t != INF else -1.0


## When a board's legs left the glass: the last of its contacts to go up.
func _lift_time(b: String) -> float:
	var t := -1.0
	for id in _ids_of.get(b, []):
		if _up_at.has(id) and float(_up_at[id]) >= float(_down_at.get(id, -INF)): t = maxf(t, _up_at[id])
	return t if t >= 0.0 else clock_ms - Tracker.HOLD_NO_LEGS * 1000.0


## When a board's legs came down: [first leg, last leg] (ms).
func _land_times(b: String) -> Array:
	var ts := []
	if tracker.present.has(b):
		for id in tracker.present[b].ids:
			if _down_at.has(id): ts.append(float(_down_at[id]))
	if ts.is_empty(): return [clock_ms, clock_ms]
	return [ts.min(), ts.max()]


## Only the test's board counts; any other board on the glass is left alone.
func _on_lifted(b: String) -> void:
	var t := _lift_time(b)
	_ids_of.erase(b)
	if b != board: return
	if phase == "go" and _lift_t < 0.0: _lift_t = t
	Session.log_event("board_lifted", {"board": b, "t_ms": snappedf(t, 0.1)})


func _on_placed(b: String, centre_px: Vector2) -> void:
	if b != board: return
	var c := Table.to_mm(centre_px)
	var land := _land_times(b)
	Session.log_event("board_placed", {"board": b, "x_mm": snappedf(c.x, 0.1), "y_mm": snappedf(c.y, 0.1),
		"t_ms": snappedf(land[0], 0.1)})
	if phase != "go": return
	if c.distance_to(_start_centre) <= SAME_PLACE_MM:
		if _lift_t < 0.0: return                # still standing where it was
		_lift_t = -1.0                          # put down again where it was: not placed yet
		return
	if _lift_t < 0.0:
		_end_try("slid")
		return
	_place = {"mm": c, "first": land[0], "last": land[1],
		"angle": rad_to_deg(float(tracker.present[board].get("angle", 0.0))) if tracker.present.has(board) else null}
	phase = "back"
	_reward_at = _anim
	_home_since = -1.0                          # the white circle calls the hand back
	if c.distance_to(target_mm(current.key)) <= PL.ON_TARGET_MM: _play("good")


## After the tracker's update: notes each board's legs and centre, and catches a board that
## was lifted and placed between two of its frames (all new legs, somewhere else).
func _snapshot() -> void:
	for b in tracker.present.keys():
		var p: Dictionary = tracker.present[b]
		var ids: Array = p.ids
		var c := Table.to_mm(p.centre)
		if _ids_of.has(b) and not ids.any(func(i): return i in _ids_of[b]) and c.distance_to(_centre_of[b]) > JUMP_MM:
			_on_lifted(b)
			_ids_of[b] = ids
			_centre_of[b] = c
			_on_placed(b, p.centre)
			continue
		_ids_of[b] = ids
		_centre_of[b] = c


# ---------------------------------------------------------------- the clock

func _process(delta: float) -> void:
	clock_ms += delta * 1000.0
	_proc_usec = Time.get_ticks_usec()
	_anim += delta
	tracker.update(delta)
	_snapshot()
	_update_prompt()
	match phase:
		"setup":
			_update_setup()
		"home":
			var since := _on_home_since()
			if tracker.present.has(board) and since >= 0.0:
				_home_since = since
				if clock_ms - since >= HOLD_MS:
					phase = "ready"
					_fore = _wait_ms()
					_cue_due = clock_ms + _fore
			else:
				_home_since = -1.0
		"ready":
			if not tracker.present.has(board): _false_start()
			elif clock_ms >= _cue_due: _cue()
		"go":
			if _lift_t < 0.0 and tracker.present.has(board) and _centre_of.has(board) \
					and _centre_of[board].distance_to(_start_centre) > SLIDE_MM:
				_end_try("slid")
			elif clock_ms - _cue_at > PLACE_LIMIT_MS:
				_end_try("no place")
		"back":
			var since := _on_home_since()
			_home_since = since
			if since >= 0.0 and clock_ms - since >= GHOST_MS:
				_back_at = since
				_end_try("placed")
			elif clock_ms - float(_place.first) > BACK_LIMIT_MS:
				_end_try("placed")
		"pause":
			if clock_ms >= _pause_until: _next()
		"last_check":
			var left := ceili((_last_until - clock_ms) / 1000.0)
			if _last_count: _last_count.text = "Results in %d s" % maxi(left, 0)
			if clock_ms >= _last_until: finish()
		"closing":
			if clock_ms >= _close_at: finish()
	_update_notice()
	queue_redraw()


## Lifted from the white circle (or the board taken away) before the target lit up: the
## wait starts again. Not an error.
func _false_start() -> void:
	_false_starts += 1
	_false_at = _anim
	_home_since = -1.0
	_cue_due = -1.0
	phase = "home"
	Session.log_event("false_start", {"key": current.key})


# ---------------------------------------------------------------- tries

func _end_try(reason: String, _t_end: float = -1.0) -> void:
	var k: String = current.key
	var target := target_mm(k)
	var placed := reason == "placed"
	var invalid := "" if placed else reason
	var c: Dictionary = AL.components(_place.mm, target, PL.deg_of(k)) if placed else {}
	var at: Vector2 = _place.mm if placed else target
	var from := _start_centre
	var ms := func(a: float, b: float): return snappedf(b - a, 0.1) if a >= 0.0 and b >= 0.0 else null
	var down: float = float(_place.first) if placed else -1.0
	var t := {
		"task": _kind(), "key": k, "deg": PL.deg_of(k), "board": board, "object": object_of(board),
		"dist_mm": dist_of(k), "target_x_mm": snappedf(target.x, 0.1), "target_y_mm": snappedf(target.y, 0.1),
		"from_x_mm": snappedf(from.x, 0.1), "from_y_mm": snappedf(from.y, 0.1),
		"practice": current.practice, "valid": invalid == "", "invalid_reason": invalid, "end": reason,
		"on_target": placed and float(c.error_mm) <= PL.ON_TARGET_MM,
		"foreperiod_ms": _fore, "false_starts": _false_starts,
		"reaction_ms": ms.call(_cue_at, _left_at),
		"reach_ms": ms.call(_left_at, _lift_t),
		"carry_ms": ms.call(_lift_t, down),
		"legs_ms": snappedf(float(_place.last) - float(_place.first), 0.1) if placed else null,
		"back_ms": ms.call(down, _back_at),
		"place_ms": ms.call(_cue_at, down),
		"total_ms": ms.call(_cue_at, _back_at),
		"reach_dist_mm": snappedf(home_mm.distance_to(from), 1.0),
		"carry_dist_mm": snappedf(from.distance_to(at), 1.0) if placed else null,
		"back_dist_mm": snappedf(at.distance_to(home_mm), 1.0) if placed else null,
		"place_x_mm": snappedf(at.x, 0.1) if placed else null, "place_y_mm": snappedf(at.y, 0.1) if placed else null,
		"error_mm": c.get("error_mm"), "along_mm": c.get("along_mm"), "across_mm": c.get("across_mm"),
		"angle_deg": snappedf(float(_place.angle), 0.1) if placed and _place.angle != null else null,
		"touch_mode": touch_mode, "arm": arm, "try": 1,
		"far_mm": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)],
	}
	tries.append(t)
	Session.log_trial(t)
	if not current.practice and invalid != "":
		var used: int = _repeats.get(k, 0)
		if used < MAX_REPEATS:
			_repeats[k] = used + 1
			queue.push_back({"key": k, "practice": false})
	phase = "pause"
	_pause_until = clock_ms + (PAUSE_MS if placed else FEEDBACK_S2 * 1000.0)
	if not placed: _reward_at = _anim
	_update_status()


func _update_prompt() -> void:
	if _prompt == null: return
	var text := ""
	match phase:
		"home":
			if not tracker.present.has(board): text = "Stand the board on the table"
			elif _anim - _false_at < 3.0: text = "Wait for the circle to light up"
			elif _home_since >= 0.0: text = "Hold still…"
			else: text = "Rest your %s on the white circle" % _body_part()
		"ready":
			text = "Get ready…"
		"go":
			text = "Pick up the board and put it on the circle"
		"back":
			text = "Now back to the white circle" if _home_since < 0.0 else "Well done!"
		"pause":
			var last: Dictionary = tries.back() if not tries.is_empty() else {}
			if last.get("end", "") == "slid": text = "Please lift the board, don’t slide it"
			elif last.get("end", "") == "no place": text = "That’s fine  ·  let’s do it later"
			else: text = "Well done!"
		"last_check", "closing":
			text = "Well done  ·  rest for a moment"
	if text != _prompt.text:
		_prompt.text = text
		_prompt.reset_size()
	_prompt.visible = text != ""
	var width := get_viewport().get_visible_rect().size.x
	_prompt.position = Vector2((width - _prompt.size.x) * 0.5, 28.0)


func _target_text(k: String) -> String:
	return "%s° %d%%" % [_deg_text(PL.deg_of(k)), roundi(PL.share_of(k) * 100.0)]


func _times_text(t: Dictionary) -> String:
	if t.get("place_ms") == null: return str(t.get("end", ""))
	return "placed in %.2f s" % (float(t.place_ms) / 1000.0)


func mark_last_invalid() -> bool:
	if phase == "last_check":
		last_redo()
		return true
	for i in range(tries.size() - 1, -1, -1):
		var t: Dictionary = tries[i]
		if t.practice: break
		if t.valid:
			t.valid = false
			t.invalid_reason = "therapist"
			Session.log_event("try_invalid", {"key": t.key, "reason": "therapist"})
			queue.push_front({"key": t.key, "practice": false})
			_show_notice("Try removed  ·  %s will be done again" % _target_text(t.key), "removed", t.far_mm)
			_update_status()
			return true
	_show_notice("No try to remove", "plain", [])
	_update_status()
	return false


func skip_direction() -> void:
	if current.is_empty() or phase in ["last_check", "closing", "results"]: return
	var k: String = current.key
	queue = queue.filter(func(q): return q.key != k)
	Session.log_event("target_skipped", {"key": k})
	_next()


func _update_status() -> void:
	if _status == null: return
	if current.is_empty():
		_status.text = ""
		return
	_status.text = "%s  ·  %s\nplaced %d of %d" % ["Practice try" if current.practice else "Scored",
		_target_text(current.key), _done_count(), targets().size()]


func _draw_touch_progress() -> void:
	var done := _done_count()
	var total := maxi(targets().size(), 1)
	var at := Vector2(get_viewport().get_visible_rect().size.x - 92.0, 92.0)
	draw_circle(at, 62.0, Color(0.07, 0.12, 0.16, 0.85), true, -1.0, true)
	draw_arc(at, 50.0, 0, TAU, 96, Color(HOME, 0.15), 10.0, true)
	if done > 0: draw_arc(at, 50.0, -PI / 2, -PI / 2 + TAU * float(done) / total, 96, GOLD, 10.0, true)
	draw_string(get_theme_default_font(), at + Vector2(-60, 10), "%d/%d" % [done, total], HORIZONTAL_ALIGNMENT_CENTER, 120, 28, HOME)


# ---------------------------------------------------------------- results

func finish() -> void:
	if phase == "results": return
	_close_last_card()
	phase = "results"
	queue.clear()
	var prev := _previous()
	var list := []
	for k in PL.TARGETS:
		var mine := tries.filter(func(x): return x.key == k and not x.practice and x.valid)
		var t: Dictionary = mine.back() if not mine.is_empty() else {}
		var at := target_mm(k)
		var before := str(prev.get("place_" + k, ""))
		var item := {"key": k, "deg": PL.deg_of(k), "dist_mm": dist_of(k), "x_mm": at.x, "y_mm": at.y,
			"status": "done" if not t.is_empty() else "not yet", "on_target": t.get("on_target", false),
			"place": [t.place_x_mm, t.place_y_mm] if not t.is_empty() else [],
			"from": [t.from_x_mm, t.from_y_mm] if not t.is_empty() else [],
			"prev_place_ms": float(before) if before != "" else null}
		for f in ["reaction_ms", "reach_ms", "carry_ms", "back_ms", "place_ms", "total_ms", "error_mm",
				"angle_deg", "reach_dist_mm", "carry_dist_mm", "back_dist_mm"]:
			item[f] = t.get(f)
		item.change = change_of(item.place_ms, item.prev_place_ms)
		list.append(item)
	var scored := tries.filter(func(x): return not x.practice and x.valid)
	var all_scored := tries.filter(func(x): return not x.practice)
	var med := func(f: String): return TR.median(scored.map(func(x): return x[f]))
	record = {
		"arm": arm, "touch_mode": touch_mode, "targets": list,
		"home_mm": [snappedf(home_mm.x, 0.1), snappedf(home_mm.y, 0.1)],
		"placed": scored.size(), "on_target": scored.filter(func(x): return x.on_target).size(),
		"place_median_ms": med.call("place_ms"), "reaction_median_ms": med.call("reaction_ms"),
		"reach_median_ms": med.call("reach_ms"), "carry_median_ms": med.call("carry_ms"),
		"legs_median_ms": med.call("legs_ms"), "back_median_ms": med.call("back_ms"),
		"total_median_ms": med.call("total_ms"), "error_median_mm": med.call("error_mm"),
		"slides": all_scored.filter(func(x): return x.end == "slid").size(),
		"false_starts": tries.reduce(func(s, x): return s + int(x.false_starts), 0),
		"not_yet": list.filter(func(x): return x.status == "not yet").map(func(x): return x.key),
		"started": _started_at, "finished": Store.now_iso(),
	}
	record["previous"] = prev
	_picked = ""
	_saved = false
	_discard_armed = false
	_play("done")
	Session.log_event("assessment_done", {"kind": _kind()})
	_show_results(true)
	queue_redraw()


func save_results() -> void:
	if _saved: return
	var fields: Array = PP_FIELDS.duplicate()
	for k in PL.keys(): fields.append("dist_" + k)
	for k in PL.TARGETS: fields.append_array(["place_" + k, "reach_" + k, "carry_" + k, "error_" + k])
	saved_path = Session.save_assessment(_kind(), _summary_row(), fields, _try_rows(), PP_TRY_FIELDS)
	_saved = true
	_show_results()


func _summary_row() -> Dictionary:
	var row := {}
	for f in ["placed", "on_target", "place_median_ms", "reaction_median_ms", "reach_median_ms", "carry_median_ms",
			"legs_median_ms", "back_median_ms", "total_median_ms", "error_median_mm", "slides", "false_starts",
			"started", "finished"]:
		row[f] = record[f]
	row.not_yet = " ".join(record.not_yet)
	row.board = board
	row.board_object = object_of(board)
	row.distance_source = plan.source
	row.home_x_mm = record.home_mm[0]
	row.home_y_mm = record.home_mm[1]
	row.tries_total = tries.size()
	row.layout = PL.LAYOUT
	row.order = " ".join(tries.filter(func(x): return not x.practice).map(func(x): return str(x.key)))
	# Every spot's distance is kept, so next time uses the same ones.
	for k in PL.keys(): row["dist_" + k] = plan.dist.get(k)
	for t in record.targets:
		row["place_" + t.key] = t.place_ms
		row["reach_" + t.key] = t.reach_ms
		row["carry_" + t.key] = t.carry_ms
		row["error_" + t.key] = t.error_mm
	return row


func _taps_results() -> bool:
	return _kind() == "pick_place"


## The results: the bar along the bottom (the gold tick, "Pick and place done", the median
## time to place and last time's, Save / Don't save), the panel on the right (the times,
## today and last time; the legend, or the tapped target's details) and the map on the left.
func _show_results(arrive := false) -> void:
	_clear_panel()
	_prompt.text = ""
	_prompt.visible = false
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
	if arrive:
		holder.position.y = 60.0
		holder.create_tween().tween_property(holder, "position:y", 0.0, 0.7).set_delay(0.2) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var row := _row(24)
	bar.add_child(row)
	row.add_child(_gold_tick(arrive))
	var words := _col(2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(UiKit.label("Saved" if _saved else "Pick and place done", 34, UiKit.TEAL if _saved else UiKit.INK))
	var prev: Dictionary = record.get("previous", {})
	var line := "Time to place (median)  %s" % _secs(record.place_median_ms)
	if str(prev.get("place_median_ms", "")) != "":
		line += "   ·   last time (%s)  %s" % [_date(str(prev.get("saved", "")).substr(0, 10)), _secs(prev.get("place_median_ms", ""))]
	words.add_child(UiKit.label(line, 24, UiKit.MUTED))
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
	holder.add_child(_pp_panel(arrive))
	queue_redraw()


## The panel on the right: the median times of each part (today, last time, the change),
## the placements, then the tapped target's details or the legend.
func _pp_panel(arrive: bool) -> Control:
	var view := get_viewport().get_visible_rect().size
	var card := UiKit.card(Vector2(PANEL_W, 0), Color(UiKit.SURFACE, 0.88), 24)
	card.position = Vector2(view.x - PANEL_W - BAR_MARGIN, BAR_MARGIN)
	card.custom_minimum_size.y = view.y - BAR_H - BAR_MARGIN * 3.0
	UiKit.appear(card, 0.3 if arrive else 0.0)
	var col := _col(10)
	card.add_child(col)
	var prev: Dictionary = record.get("previous", {})
	var compared := str(prev.get("place_median_ms", "")) != ""
	col.add_child(UiKit.label("Pick and place", 32))
	col.add_child(UiKit.label("median, seconds  ·  %s arm  ·  %s" % [str(record.arm).capitalize(), _body_part()], 20, UiKit.MUTED))
	var grid := GridContainer.new()
	grid.columns = 4 if compared else 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	var head := ["", "Today"]
	if compared: head.append_array(["Last time", ""])
	for h in head: grid.add_child(UiKit.label(h, 20, UiKit.MUTED))
	var rows := [["Start", "reaction_median_ms"], ["Reach and pick up", "reach_median_ms"],
		["Carry", "carry_median_ms"], ["Back to the circle", "back_median_ms"],
		["Time to place", "place_median_ms"], ["All, back home", "total_median_ms"]]
	for r in rows:
		grid.add_child(UiKit.label(r[0], 24))
		grid.add_child(UiKit.label(_secs(record[r[1]]), 24))
		if not compared: continue
		var before := str(prev.get(r[1], ""))
		grid.add_child(UiKit.label(_secs(before), 24, UiKit.MUTED))
		var change := change_of(record[r[1]], float(before) if before != "" else null)
		grid.add_child(UiKit.label(_change_text(change), 22, _change_colour(change)))
	col.add_child(UiKit.label("On target %d of %d  ·  off centre %s (median)  ·  slid %d" % [
		record.on_target, record.placed, _mm(record.error_median_mm), record.slides], 20, UiKit.MUTED, PANEL_W - 48.0))
	var rule := ColorRect.new()
	rule.color = Color(UiKit.INK, 0.12)
	rule.custom_minimum_size = Vector2(PANEL_W - 48.0, 2)
	col.add_child(rule)
	var picked: Array = record.targets.filter(func(x): return x.key == _picked)
	if not picked.is_empty(): _pp_details(col, picked[0])
	else:
		if compared:
			for item in [[FASTER, "Placed faster than last time"], [SAME, "About the same"], [SLOWER, "Slower than last time"]]:
				col.add_child(UiKit.label("●  " + item[1], 22, item[0]))
		else:
			col.add_child(UiKit.label("The first time: next time each circle shows if it got faster.", 22, UiKit.MUTED, PANEL_W - 48.0))
		col.add_child(UiKit.label("In each circle: the time to place (s). The dashed line is the board's way.", 22, UiKit.MUTED, PANEL_W - 48.0))
		col.add_child(UiKit.label("Tap a circle to see its details.", 22, UiKit.INK))
	return card


## The tapped target: where the board came from, its times and distances, where it landed.
func _pp_details(col: VBoxContainer, t: Dictionary) -> void:
	col.add_child(UiKit.label(_target_text(t.key), 28, GOLD))
	if t.status != "done":
		col.add_child(UiKit.label("Not done: skipped, or off the screen.", 22, UiKit.MUTED, PANEL_W - 48.0))
		return
	var text := "Time to place  %s" % _secs(t.place_ms)
	if t.prev_place_ms != null: text += "   (last time %s)" % _secs(t.prev_place_ms)
	col.add_child(UiKit.label(text, 24))
	if t.change != "": col.add_child(UiKit.label(_change_text(t.change, true), 22, _change_colour(t.change)))
	col.add_child(UiKit.label("Start %s  ·  reach and pick up %s  ·  carry %s  ·  back %s" % [_secs(t.reaction_ms),
		_secs(t.reach_ms), _secs(t.carry_ms), _secs(t.back_ms)], 22, UiKit.MUTED, PANEL_W - 48.0))
	col.add_child(UiKit.label("Straight lines: home to board %s  ·  carried %s  ·  back home %s" % [_mm(t.reach_dist_mm),
		_mm(t.carry_dist_mm), _mm(t.back_dist_mm)], 22, UiKit.MUTED, PANEL_W - 48.0))
	col.add_child(UiKit.label(("On target" if t.on_target else "Landed off target") + ", %s from the centre%s." % [_mm(t.error_mm),
		"" if t.angle_deg == null else ", turned %d°" % roundi(float(t.angle_deg))], 22, UiKit.MUTED, PANEL_W - 48.0))
	col.add_child(UiKit.label("Tap it again to close.", 20, UiKit.MUTED))


func _mm(v) -> String:
	return "–" if v == null or str(v) == "" else "%d mm" % roundi(float(v))


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var before_test: bool = phase in ["intro", "touch_mode", "check_in"]
	if _glass: _glass.visible = before_test
	if before_test: return
	draw_rect(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size), BG)
	var home := _px(home_mm)
	var r_px := PL.BOARD_R_MM / Table.mm_per_px()
	if phase == "results":
		_draw_pp_results(r_px)
		return
	if phase == "setup": _draw_start_mark(r_px)
	_draw_home(home)
	if phase == "go": _draw_cue(r_px)
	if phase in ["back", "pause"] and not _place.is_empty(): _draw_placed_now(r_px)
	if phase == "back": _draw_call_home(home)
	if phase == "pause" and not tries.is_empty(): _draw_placed(tries.back(), r_px)
	_draw_boards(r_px)
	if phase == "last_check" and not tries.is_empty():
		var asked: Dictionary = tries.back()
		var pulse := 0.5 + 0.5 * sin(_anim * TAU / 1.6)
		draw_arc(_px(Vector2(asked.target_x_mm, asked.target_y_mm)), r_px + 8.0 * pulse, 0, TAU, 64, Color(GOLD, 0.35 + 0.35 * pulse), 4.0, true)
	_draw_notice()
	if phase in ["home", "ready", "go", "back", "pause", "last_check", "closing"]: _draw_touch_progress()


## The white circle: soft rings flow in while it waits for the hand, the gold ring fills
## while the hand rests, then stays full (and a still halo) while the target is due.
func _draw_home(home: Vector2) -> void:
	var dot := (HOME_DRAW_HAND_MM if _hand() else HOME_DRAW_MM) / Table.mm_per_px()
	if phase in ["home", "back"] and _home_since < 0.0: _draw_ripples_in(home, dot)
	if phase == "ready": draw_circle(home, dot + 18.0, Color(GOLD, 0.18), true, -1.0, true)
	draw_circle(home, dot, Color(HOME, 0.95 if phase != "go" else 0.5), true, -1.0, true)
	if phase == "home" and _home_since >= 0.0:
		var held := clampf((clock_ms - _home_since) / HOLD_MS, 0.0, 1.0)
		draw_arc(home, dot + 10.0, -PI / 2, -PI / 2 + TAU * held, 48, GOLD, 6.0, true)
	if phase == "ready": draw_arc(home, dot + 10.0, 0, TAU, 48, GOLD, 6.0, true)


## Board down: once the landing has played, soft arrows run from the board to the white
## circle and a halo breathes around it until the hand rests there (then a gold ring).
func _draw_call_home(home: Vector2) -> void:
	if _place.is_empty() or _anim - _reward_at < BACK_CALL_S: return
	var dot := (HOME_DRAW_HAND_MM if _hand() else HOME_DRAW_MM) / Table.mm_per_px()
	if _home_since >= 0.0:
		draw_arc(home, dot + 10.0, 0, TAU, 48, GOLD, 6.0, true)
		return
	var fade_in := clampf((_anim - _reward_at - BACK_CALL_S) / 0.4, 0.0, 1.0)
	var breathe := 0.5 + 0.5 * sin((_anim - _reward_at) * TAU / 1.6)
	draw_circle(home, dot + 14.0 + 10.0 * breathe, Color(HOME, (0.10 + 0.10 * breathe) * fade_in), true, -1.0, true)
	# The arrows start at the board's edge, not under it.
	var board_at := _px(_place.mm)
	var edge := PL.BOARD_R_MM / Table.mm_per_px() + 20.0 - 50.0
	_draw_way_back(board_at + (home - board_at).normalized() * edge, home)


## Set-up: where the therapist stands the board, a dashed board-sized circle.
func _draw_start_mark(r_px: float) -> void:
	var at := _px(target_mm(PL.START))
	var pulse := 0.5 + 0.5 * sin(_anim * TAU / 1.6)
	draw_circle(at, r_px + 12.0, Color(GOLD, 0.08 + 0.08 * pulse), true, -1.0, true)
	var n := 24
	for i in n:
		if i % 2 == 0: draw_arc(at, r_px, TAU * i / n, TAU * (i + 1) / n, 6, Color(GOLD, 0.85), 4.0, true)
	draw_string(get_theme_default_font(), at + Vector2(-120, -r_px - 22), "board here", HORIZONTAL_ALIGNMENT_CENTER, 240, 24, GOLD)


## The test's board on the glass (before Start: every board): a soft teal light under it.
func _draw_boards(r_px: float) -> void:
	for b in tracker.present:
		if board != "" and b != board: continue
		var at: Vector2 = tracker.present[b].centre
		draw_circle(at, r_px + 10.0, Color(LINE, 0.22), true, -1.0, true)
		draw_arc(at, r_px + 10.0, 0, TAU, 48, Color(LINE, 0.6), 3.0, true)


## The cue: a board-sized circle with its on-target ring and centre dot, a line from the
## board to it ("carry it here") and one flash ring.
func _draw_cue(r_px: float) -> void:
	var at := _px(target_mm(current.key))
	var from := _px(_start_centre)
	var age := (clock_ms - _cue_at) / 1000.0
	if from.distance_to(at) > r_px * 2.0:
		var dir := (at - from).normalized()
		draw_dashed_line(from + dir * (r_px + 12.0), at - dir * (r_px + 12.0), Color(LINE, 0.6), 4.0, 12.0, true, true)
	var glow := 0.5 + 0.5 * sin(age * TAU / 1.4)
	draw_circle(at, r_px + 14.0 + 8.0 * glow, Color(LINE, 0.12 + 0.12 * glow), true, -1.0, true)
	draw_circle(at, r_px, Color(LINE, 0.35), true, -1.0, true)
	draw_arc(at, r_px, 0, TAU, 64, HOME, 4.0, true)
	draw_arc(at, PL.ON_TARGET_MM / Table.mm_per_px(), 0, TAU, 48, Color(HOME, 0.5), 2.0, true)
	draw_circle(at, 7.0, HOME, true, -1.0, true)
	var k := clampf(age / CUE_FLASH_S, 0.0, 1.0)
	if k < 1.0: draw_arc(at, r_px + 70.0 * k, 0, TAU, 64, Color(HOME, 0.85 * (1.0 - k)), 6.0 * (1.0 - k) + 1.0, true)


## Right after the board lands (while the hand goes back): the burst on target, otherwise
## a soft arrow from the board's centre to the target's.
func _draw_placed_now(r_px: float) -> void:
	var target: Vector2 = target_mm(current.key) if not current.is_empty() else _place.mm
	_draw_landing(_px(target), _px(_place.mm), r_px, (_place.mm as Vector2).distance_to(target) <= PL.ON_TARGET_MM)


func _draw_placed(t: Dictionary, r_px: float) -> void:
	if t.place_x_mm == null:
		var fade := 1.0 - clampf((_anim - _reward_at) / FEEDBACK_S2, 0.0, 1.0)
		draw_arc(_px(Vector2(t.target_x_mm, t.target_y_mm)), r_px, 0, TAU, 64, Color(HOME, 0.5 * fade), 3.0, true)


func _draw_landing(at: Vector2, from: Vector2, r_px: float, on_target: bool) -> void:
	var age := _anim - _reward_at
	if on_target:
		var k := clampf(age / BURST_S, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)
		if k < 1.0:
			draw_arc(at, r_px + 90.0 * e, 0, TAU, 64, Color(GOLD, 0.8 * (1.0 - k)), 5.0, true)
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0 + 0.2)
				draw_circle(at + d * (r_px + 20.0 + 80.0 * e), 6.0 * (1.0 - k) + 1.0, Color(GOLD, 1.0 - k), true, -1.0, true)
		return
	var fade := 1.0 - clampf(age / (FEEDBACK_S2 * 2.0), 0.0, 1.0)
	draw_arc(at, r_px, 0, TAU, 64, Color(HOME, 0.5 * fade), 3.0, true)
	if from.distance_to(at) > 12.0:
		draw_dashed_line(from, at, Color(HOME, 0.7 * fade), 3.0, 8.0, true, true)
		draw_circle(at, 6.0, Color(HOME, 0.8 * fade), true, -1.0, true)


## Results (fitted left of the panel): the reach outline, the white circle, the start spot,
## the board's way (dashed, spot to spot), and each target coloured against last time with
## its time to place inside (s). A small dot: where the board's centre landed when off the
## target. Gold ring: the target tapped for its details.
func _draw_pp_results(r_px: float) -> void:
	var font := get_theme_default_font()
	var xf := _map_xf()
	var k := xf.get_scale().x
	var home := _px(home_mm)
	draw_set_transform_matrix(xf)
	_draw_reach_outline(home)
	# The start spot and the practice target (where the first target's board came from).
	var n := 24
	for spot in [PL.START, PL.PRACTICE]:
		if dist_of(spot) == null: continue
		var at := _px(target_mm(spot))
		for i in n:
			if i % 2 == 0: draw_arc(at, r_px, TAU * i / n, TAU * (i + 1) / n, 6, Color(HOME, 0.4), 2.0 / k, true)
	for t in record.targets:
		if t.status != "done" or t.from.size() != 2: continue
		var a := _px(Vector2(t.from[0], t.from[1]))
		var b := _px(Vector2(t.x_mm, t.y_mm))
		if a.distance_to(b) > r_px * 2.0:
			var dir := (b - a).normalized()
			draw_dashed_line(a + dir * r_px, b - dir * r_px, Color(HOME, 0.3), 2.0 / k, 10.0 / k, true, true)
	for t in record.targets:
		var at := _px(Vector2(t.x_mm, t.y_mm))
		if t.status != "done":
			if t.dist_mm != null: draw_arc(at, r_px, 0, TAU, 48, FAINT, 2.0 / k, true)
			continue
		var c := _change_colour(t.change)
		draw_circle(at, r_px, Color(c, 0.85 if t.change != "" else 0.45), true, -1.0, true)
		draw_arc(at, r_px, 0, TAU, 48, Color(c.lightened(0.25), 0.9), 2.5 / k, true)
		if t.place.size() == 2 and not t.on_target:
			draw_circle(_px(Vector2(t.place[0], t.place[1])), 6.0 / k, Color(HOME, 0.75), true, -1.0, true)
		if t.key == _picked: draw_arc(at, r_px + 10.0 / k, 0, TAU, 64, GOLD, 4.0 / k, true)
	draw_circle(home, HOME_DRAW_MM / Table.mm_per_px(), HOME, true, -1.0, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for t in record.targets:
		if t.status != "done": continue
		var at: Vector2 = xf * _px(Vector2(t.x_mm, t.y_mm))
		var text := "–" if t.place_ms == null else "%.2f" % (float(t.place_ms) / 1000.0)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var p := at + Vector2(-w * 0.5, 24 * 0.35)
		draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(BG, 0.8))
		draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, HOME)
