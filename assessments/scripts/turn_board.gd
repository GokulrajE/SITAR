extends "res://assessments/scripts/pick_place.gd"
## Turn the board assessment (task M5): how far the patient can turn a pegboard each way
## (comfortable range, deg) and how accurately to a set angle (angle error, deg).
## Built on pick and place: the pegboard tracker, raw contact times, check-in, gear,
## results bar. Any one recorded board is used; it stands on the turning spot in front of
## the patient's hand and stays on the glass the whole time.
##
## Angles: 0 = how the board stood when Start was pressed. + = clockwise seen from above
## ("to the right": the far side of the board moves right), - = anticlockwise ("to the left").
## The angle is followed continuously, so turns beyond 180 deg are not folded back.
##
## Part 1, range: one practice turn (right), then right, left, right, left. "Turn the board
## to the right as far as is comfortable, and hold it there." A turn ends when the board has
## turned at least MIN_TURN_DEG and is held still (within STILL_DEG) for HOLD_S; that held
## angle is the result. Best of the two per side counts.
## Part 2, aim: targets from AIM_TARGETS, only those within RANGE_SHARE of that side's range
## (the rest are "not yet"). The patient turns to the gold mark and holds; error = held angle
## minus target (+ = turned past it).
## Between turns: "Turn it back to the start" (within START_TOL_DEG, still for SETTLE_S).
## A lift during a turn: "Keep the board on the glass", that turn is done again (invalid).
##
## What the patient sees: a dial round the board. A white pointer shows where the board points;
## a teal band fills from the start mark to the pointer as it turns. Before moving, soft
## chevrons run round the dial the way to turn. Range: a gold tick marks the farthest point
## held, last time's in lavender. Aim: a gold wedge (+-WITHIN_DEG) on the dial; the pointer
## warms to gold as it nears. Holding still fills a ring; then a chime and a burst (aim:
## inside the wedge) or a soft tick. No numbers for the patient.
const STILL_DEG := 2.0
const HOLD_S := 1.0
const SETTLE_S := 0.6
const MIN_TURN_DEG := 8.0
const MOVE_DEG := 3.0
const START_TOL_DEG := 10.0
const WITHIN_DEG := 5.0
const TURN_LIMIT_S := 20.0
const AIM_TARGETS := [20.0, -40.0, 40.0, -20.0, 60.0, -60.0]
const RANGE_SHARE := 0.8
## The turning spot: this far in front of the home spot (mm); the board must stand within
## SPOT_R_MM of it.
const SPOT_AHEAD_MM := 60.0
const SPOT_R_MM := 60.0
const DIAL_R := 150.0
const TB_TRY_FIELDS := ["n", "part", "dir", "target_deg", "practice", "valid", "invalid_reason", "end",
	"held_deg", "peak_deg", "error_deg", "within", "reaction_ms", "settle_ms", "board", "object"]
const TB_FIELDS := ["cw_range_deg", "ccw_range_deg", "total_range_deg", "aim_tries", "within",
	"error_abs_mean_deg", "error_bias_deg", "reaction_median_ms", "settle_median_ms", "not_yet",
	"lifts", "board_object", "spot_x_mm", "spot_y_mm", "tries_total", "started", "finished"]

var _board := ""
var _board_lines := {}          # "status" -> Label on the set-up card
var _zero_deg := 0.0            # the board's own angle at Start (deg)
var turn := 0.0                 # the board's angle from the start (deg, continuous)
var _last_raw = null
var _steady_since := -1.0
var _steady_angle := 0.0
var _peak := 0.0
var _moved_at := -1.0
var _aim_added := false
var _lifts := 0


func _kind() -> String:
	return "turn_board"


func _title() -> String:
	return "turn the board"


## No targets on the table: only the reach check's home spot, if there is one.
## No touch mode to choose: the patient turns the board.
func _build_touch_mode() -> void:
	touch_mode = "board"
	_build_check_in()


func step_back() -> void:
	if phase == "check_in": _build_intro()
	else: super()


func _make_plan(_reset := false) -> Dictionary:
	var out := {"dist": {}, "source": "", "reach": {}}
	var reach_map := _reach_map()
	if not reach_map.is_empty():
		out.home = Vector2(float(reach_map.get("home_x_mm", 0)), float(reach_map.get("home_y_mm", 0)))
	return out


func spot_mm() -> Vector2:
	return home_mm + Vector2(0, -SPOT_AHEAD_MM)


func _build_intro() -> void:
	_clear_panel()
	phase = "intro"
	_top_back()
	var card := UiKit.card(Vector2(1200, 0))
	card.position = Vector2(360, 110)
	_panel.add_child(card)
	UiKit.appear(card)
	var col := _col(20)
	card.add_child(col)
	var head := _row(22)
	head.add_child(UiKit.icon(UiKit.ASSESS, 110))
	var words := _col(4)
	words.add_child(UiKit.label("Turn the board", 46))
	var who := Session.patient_code() if Session.recording() else "practice, not saved"
	words.add_child(UiKit.label("%s  ·  %s arm  ·  about 4 minutes" % [who, arm], 24, UiKit.MUTED))
	head.add_child(words)
	col.add_child(head)
	var steps := [
		[UiKit.PATIENT, "Seat the patient", "Same chair and distance as always, forearm on the rest, the hand just behind the board."],
		[UiKit.REACH, "Stand one board on the circle", "Any recorded board. It stays on the glass the whole time: turning only, no lifting."],
		[UiKit.CHECK_IN, "Say to the patient", "“Turn the board to the right as far as is comfortable, and hold it there. Then to the left. Then turn it to the gold mark.”"],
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
	var next := UiKit.primary(UiKit.button("Next: check-in", _build_touch_mode, 340, 84))
	if boards().is_empty():
		next.disabled = true
		col.add_child(UiKit.label("Record a board (with its object) in the pegboard set-up first.", 26, UiKit.ACCENT))
	var row := _row(16)
	row.add_child(next)
	if boards().is_empty(): row.add_child(UiKit.primary(UiKit.button("Record the boards", record_boards, 380, 84)))
	col.add_child(row)
	_prompt.text = ""
	queue_redraw()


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
	head.add_child(UiKit.label("Stand one board on the circle", 32))
	col.add_child(head)
	col.add_child(UiKit.label("Turn it so it sits comfortably in the hand: that is the start (0°).", 22, UiKit.MUTED, 700))
	_board_lines.clear()
	var l := UiKit.label("", 24)
	col.add_child(l)
	_board_lines["status"] = l
	var row := _row(14)
	_start_btn = UiKit.primary(UiKit.button("Start", start, 240, 80))
	row.add_child(_start_btn)
	row.add_child(UiKit.button("‹  back", _build_check_in, 200, 80))
	col.add_child(row)
	_update_setup()
	_prompt.text = ""
	queue_redraw()


## The recorded board standing on the turning spot, or "".
func board_on_spot() -> String:
	var best := ""
	var near := SPOT_R_MM
	for b in tracker.present:
		var d := Table.to_mm(tracker.present[b].centre).distance_to(spot_mm())
		if d <= near:
			near = d
			best = b
	return best


func _update_setup() -> void:
	if _start_btn == null or not is_instance_valid(_start_btn): return
	var b := board_on_spot()
	var l: Label = _board_lines.get("status")
	if l:
		l.text = (_name(b) + "  ·  on the circle") if b != "" else "No board on the circle yet"
		l.add_theme_color_override("font_color", UiKit.TEAL if b != "" else UiKit.MUTED)
	_start_btn.disabled = b == ""


# ---------------------------------------------------------------- the protocol

func start() -> void:
	_board = board_on_spot()
	board = _board
	if _board == "": return
	_zero_deg = rad_to_deg(float(tracker.present[_board].angle))
	turn = 0.0
	_last_raw = _zero_deg
	queue = [{"key": "range_cw", "part": "range", "dir": "cw", "practice": true}]
	for d in ["cw", "ccw", "cw", "ccw"]:
		queue.append({"key": "range_" + d, "part": "range", "dir": d, "practice": false})
	tries.clear()
	_repeats.clear()
	_aim_added = false
	_lifts = 0
	_started_at = Store.now_iso()
	Session.log_event("assessment_start", {"kind": _kind(), "board": _board, "object": object_of(_board),
		"spot_mm": [spot_mm().x, spot_mm().y], "zero_deg": snappedf(_zero_deg, 0.1)})
	_clear_panel()
	_build_tools()
	_next()


## The best held turn each way so far (deg, positive), from the scored range turns.
func best_range(dir: String) -> float:
	var best := 0.0
	for t in tries:
		if t.part == "range" and t.dir == dir and not t.practice and t.valid and t.held_deg != null:
			best = maxf(best, absf(float(t.held_deg)) if signf(float(t.held_deg)) == (1.0 if dir == "cw" else -1.0) else 0.0)
	return best


## The aim targets that fit inside the measured range (the rest are "not yet").
func aim_targets() -> Array:
	return AIM_TARGETS.filter(func(a): return absf(a) <= RANGE_SHARE * best_range("cw" if a > 0 else "ccw"))


func _next() -> void:
	if queue.is_empty() and not _aim_added:
		_aim_added = true
		for a in aim_targets():
			queue.append({"key": "aim_%d" % int(a), "part": "aim", "dir": "cw" if a > 0 else "ccw",
				"target": a, "practice": false})
	if queue.is_empty():
		if _last_scored_valid(): _ask_last()
		else: finish()
		return
	current = queue.pop_front()
	current.deg = 90.0
	phase = "settle"
	_reset_try()
	_update_status()


func _reset_try() -> void:
	super()
	_steady_since = -1.0
	_peak = 0.0
	_moved_at = -1.0


func _cue() -> void:
	phase = "go"
	_cue_at = clock_ms
	_peak = 0.0
	_moved_at = -1.0
	_steady_since = -1.0
	_play("home")
	Session.log_event("cue", {"key": current.key, "practice": current.practice})


# ---------------------------------------------------------------- the board

func _on_lifted(b: String) -> void:
	_ids_of.erase(b)
	if b != _board: return
	_last_raw = null
	Session.log_event("board_lifted", {"board": b, "phase": phase})
	if phase == "go":
		_lifts += 1
		_end_try("lifted")


func _on_placed(b: String, _centre_px: Vector2) -> void:
	if b == _board: Session.log_event("board_placed", {"board": b})


## Follows the board's angle from the start, unfolded, and whether it is being held still.
func _follow() -> void:
	if _board == "" or not tracker.present.has(_board):
		_last_raw = null
		_steady_since = -1.0
		return
	var raw := rad_to_deg(float(tracker.present[_board].angle))
	if _last_raw == null: turn = wrapf(raw - _zero_deg, -180.0, 180.0)
	else: turn += wrapf(raw - float(_last_raw), -180.0, 180.0)
	_last_raw = raw
	if _steady_since < 0.0 or absf(turn - _steady_angle) > STILL_DEG:
		_steady_since = clock_ms
		_steady_angle = turn


## The turn so far in the asked direction (deg, positive that way).
func _toward() -> float:
	return turn if current.get("dir", "cw") == "cw" else -turn


func _held() -> float:
	return (clock_ms - _steady_since) / 1000.0 if _steady_since >= 0.0 else 0.0


func _process(delta: float) -> void:
	clock_ms += delta * 1000.0
	_proc_usec = Time.get_ticks_usec()
	_anim += delta
	tracker.update(delta)
	_snapshot()
	_follow()
	_update_prompt()
	match phase:
		"setup":
			_update_setup()
		"settle":
			if tracker.present.has(_board) and absf(turn) <= START_TOL_DEG and _held() >= SETTLE_S: _cue()
		"go":
			if _moved_at < 0.0 and absf(turn) > MOVE_DEG: _moved_at = clock_ms
			_peak = maxf(_peak, _toward())
			var turned := absf(turn) >= MIN_TURN_DEG if current.part == "aim" else _toward() >= MIN_TURN_DEG
			if turned and _held() >= HOLD_S: _end_try("held")
			elif clock_ms - _cue_at > TURN_LIMIT_S * 1000.0: _end_try("time")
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


func _end_try(reason: String, _t_end: float = -1.0) -> void:
	var invalid := "lifted" if reason == "lifted" else ""
	var held = snappedf(_steady_angle, 0.1) if reason == "held" else (snappedf(turn, 0.1) if reason == "time" else null)
	# Never turned that way at all: the range that way is 0 (a result, not an error).
	if current.part == "range" and reason == "time" and _peak < MIN_TURN_DEG: held = 0.0
	var target = current.get("target")
	var err = snappedf(float(held) - float(target), 0.1) if target != null and held != null else null
	var c: Vector2 = Table.to_mm(tracker.present[_board].centre) if tracker.present.has(_board) else spot_mm()
	var t := {
		"task": _kind(), "key": current.key, "part": current.part, "dir": current.dir, "target_deg": target,
		"practice": current.practice, "valid": invalid == "", "invalid_reason": invalid, "end": reason,
		"held_deg": held, "peak_deg": snappedf(_peak * (1.0 if current.dir == "cw" else -1.0), 0.1),
		"error_deg": err, "within": err != null and absf(float(err)) <= WITHIN_DEG,
		"reaction_ms": snappedf(_moved_at - _cue_at, 0.1) if _moved_at >= 0.0 else null,
		"settle_ms": snappedf(_steady_since - _cue_at, 0.1) if reason == "held" else null,
		"board": _board, "object": object_of(_board), "try": 1, "deg": 90.0,
		"far_mm": [snappedf(c.x, 0.1), snappedf(c.y, 0.1)],
	}
	tries.append(t)
	Session.log_trial(t)
	if not current.practice and invalid != "":
		var used: int = _repeats.get(current.key, 0)
		if used < MAX_REPEATS:
			_repeats[current.key] = used + 1
			queue.push_front(current.duplicate())
	phase = "pause"
	_pause_until = clock_ms + FEEDBACK_S2 * 1000.0
	_reward_at = _anim
	if reason == "held" and (current.part == "range" or t.within): _play("good")
	_update_status()


func _turn_words(dir: String) -> String:
	return "to the right" if dir == "cw" else "to the left"


func _update_prompt() -> void:
	if _prompt == null: return
	var text := ""
	match phase:
		"settle":
			if not tracker.present.has(_board): text = "Put the board back on the circle"
			elif absf(turn) > START_TOL_DEG: text = "Turn it back to the start"
			else: text = "Hold it still…"
		"go":
			if current.part == "range":
				text = ("Hold it there…" if _toward() >= MIN_TURN_DEG and _held() > 0.3
					else "Turn it %s as far as is comfortable" % _turn_words(current.dir))
			else:
				text = "Hold it there…" if absf(turn) >= MIN_TURN_DEG and _held() > 0.3 else "Turn it to the gold mark"
		"pause":
			var last: Dictionary = tries.back() if not tries.is_empty() else {}
			if last.get("end", "") == "lifted": text = "Keep the board on the glass  ·  let’s do that one again"
			else: text = "Well done  ·  turn it back to the start"
		"last_check", "closing":
			text = "Well done  ·  rest for a moment"
	if text != _prompt.text:
		_prompt.text = text
		_prompt.reset_size()
	_prompt.visible = text != ""
	var width := get_viewport().get_visible_rect().size.x
	_prompt.position = Vector2((width - _prompt.size.x) * 0.5, 28.0)


func _try_text(t: Dictionary) -> String:
	if t.part == "range": return "%s  ·  %s" % [_turn_words(t.dir), _deg(t.held_deg)]
	return "aim %s  ·  held %s" % [_deg(t.target_deg), _deg(t.held_deg)]


func _deg(v) -> String:
	if v == null or str(v) == "": return "–"
	var a := float(v)
	return "%d° %s" % [roundi(absf(a)), "right" if a > 0 else ("left" if a < 0 else "")]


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
			var item := {"key": t.key, "part": t.part, "dir": t.dir, "practice": false}
			if t.target_deg != null: item.target = t.target_deg
			queue.push_front(item)
			_show_notice("Turn removed  ·  it will be done again", "removed", [])
			_update_status()
			return true
	_show_notice("No turn to remove", "plain", [])
	_update_status()
	return false


func skip_direction() -> void:
	if current.is_empty() or phase in ["last_check", "closing", "results"]: return
	var k: String = current.key
	queue = queue.filter(func(q): return q.key != k)
	Session.log_event("turn_skipped", {"key": k})
	_next()


func _ask_last() -> void:
	phase = "last_check"
	_last_until = clock_ms + LAST_WAIT_S * 1000.0
	var t: Dictionary = tries.back()
	var width := 820.0
	var card := UiKit.card(Vector2(width, 0), Color(UiKit.SURFACE, 0.94), 24)
	card.position = Vector2((get_viewport().get_visible_rect().size.x - width) * 0.5, 170.0)
	_panel.add_child(card)
	UiKit.appear(card)
	_last_card = card
	var col := _col(14)
	card.add_child(col)
	col.add_child(UiKit.label("Last turn  ·  " + _try_text(t), 30))
	col.add_child(UiKit.label("Was it right? Do it again, or see the results.", 22, UiKit.MUTED, 760))
	var row := _row(14)
	row.add_child(UiKit.button("Redo", last_redo, 200, 80, 26))
	row.add_child(UiKit.primary(UiKit.button("Results", finish, 240, 80, 26)))
	col.add_child(row)
	_last_count = UiKit.label("Results in %d s" % int(LAST_WAIT_S), 20, UiKit.MUTED)
	col.add_child(_last_count)


func _update_status() -> void:
	if _status == null: return
	if current.is_empty():
		_status.text = ""
		return
	var what := ("turn %s" % _turn_words(current.dir)) if current.part == "range" else "aim at %s" % _deg(current.target)
	_status.text = "%s  ·  %s\nturns done %d" % ["Practice" if current.practice else "Scored", what,
		tries.filter(func(x): return not x.practice and x.valid).size()]


# ---------------------------------------------------------------- results

func finish() -> void:
	if phase == "results": return
	_close_last_card()
	phase = "results"
	queue.clear()
	var aims := tries.filter(func(x): return x.part == "aim" and not x.practice and x.valid and x.error_deg != null)
	var abs_err := 0.0
	var bias := 0.0
	for t in aims:
		abs_err += absf(float(t.error_deg))
		bias += float(t.error_deg) * signf(float(t.target_deg))      # + = turned past the mark
	var cw := best_range("cw")
	var ccw := best_range("ccw")
	var tested := aims.map(func(x): return x.target_deg)
	record = {
		"board": _board, "object": object_of(_board), "cw_range_deg": cw, "ccw_range_deg": ccw,
		"total_range_deg": cw + ccw, "aims": aims, "aim_tries": aims.size(),
		"within": aims.filter(func(x): return x.within).size(),
		"error_abs_mean_deg": snappedf(abs_err / aims.size(), 0.1) if not aims.is_empty() else null,
		"error_bias_deg": snappedf(bias / aims.size(), 0.1) if not aims.is_empty() else null,
		"reaction_median_ms": TR.median(tries.filter(func(x): return not x.practice and x.valid).map(func(x): return x.reaction_ms)),
		"settle_median_ms": TR.median(aims.map(func(x): return x.settle_ms)),
		"not_yet": AIM_TARGETS.filter(func(a): return not a in tested),
		"lifts": _lifts, "started": _started_at, "finished": Store.now_iso(),
	}
	record["previous"] = _previous()
	_saved = false
	_discard_armed = false
	_play("done")
	Session.log_event("assessment_done", {"kind": _kind()})
	_show_results(true)
	queue_redraw()


func save_results() -> void:
	if _saved: return
	saved_path = Session.save_assessment(_kind(), _summary_row(), TB_FIELDS, _try_rows(), TB_TRY_FIELDS)
	_saved = true
	_show_results()


func _summary_row() -> Dictionary:
	var row := {}
	for f in ["cw_range_deg", "ccw_range_deg", "total_range_deg", "aim_tries", "within", "error_abs_mean_deg",
			"error_bias_deg", "reaction_median_ms", "settle_median_ms", "lifts", "started", "finished"]:
		row[f] = record[f]
	row.not_yet = " ".join(record.not_yet.map(func(a): return str(int(a))))
	row.board_object = record.object
	row.spot_x_mm = snappedf(spot_mm().x, 0.1)
	row.spot_y_mm = snappedf(spot_mm().y, 0.1)
	row.tries_total = tries.size()
	return row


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
	words.add_child(UiKit.label("Saved" if _saved else "Turn the board done", 34, UiKit.TEAL if _saved else UiKit.INK))
	words.add_child(UiKit.label("Right %d°  ·  left %d°  ·  total %d°  ·  aim within %d° on %d of %d" % [
		roundi(record.cw_range_deg), roundi(record.ccw_range_deg), roundi(record.total_range_deg),
		int(WITHIN_DEG), record.within, record.aim_tries], 22, UiKit.MUTED))
	var prev: Dictionary = record.get("previous", {})
	if not prev.is_empty():
		words.add_child(UiKit.label("Last time (%s)  right %s°  ·  left %s°  ·  aim off by %s°" % [str(prev.get("saved", "")).substr(0, 10),
			str(prev.get("cw_range_deg", "–")), str(prev.get("ccw_range_deg", "–")), str(prev.get("error_abs_mean_deg", "–"))], 20, PREVIOUS))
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


# ---------------------------------------------------------------- drawing

## The screen angle (radians) of a board turn: 0 = pointing away from the patient (up).
func _ray(deg: float) -> float:
	return -PI / 2.0 + deg_to_rad(deg)


func _draw() -> void:
	var before_test: bool = phase in ["intro", "touch_mode", "check_in"]
	if _glass: _glass.visible = before_test
	if before_test: return
	draw_rect(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size), BG)
	if phase == "results":
		_draw_turn_results()
		return
	var spot := _px(spot_mm())
	var r_px := PL.BOARD_R_MM / Table.mm_per_px()
	draw_arc(spot, r_px + 6.0, 0, TAU, 64, Color(HOME, 0.3), 2.0, true)
	_draw_boards(r_px)
	if phase in ["settle", "go", "pause", "last_check", "closing"] and tracker.present.has(_board):
		_draw_dial(tracker.present[_board].centre)
	_draw_notice()


## The dial round the board: start mark, the teal band from it to the pointer, the pointer,
## direction chevrons before moving, the farthest tick (range) or the gold wedge (aim), the
## hold ring, and the feedback after a turn.
func _draw_dial(c: Vector2) -> void:
	var r := DIAL_R
	draw_arc(c, r, 0, TAU, 96, Color(HOME, 0.12), 26.0, true)
	draw_line(c + Vector2.from_angle(_ray(0)) * (r - 18), c + Vector2.from_angle(_ray(0)) * (r + 18), Color(HOME, 0.8), 4.0, true)
	var part: String = current.get("part", "range")
	var last: Dictionary = tries.back() if not tries.is_empty() else {}
	if phase == "go" and part == "aim":
		var a: float = current.target
		draw_arc(c, r, _ray(a - WITHIN_DEG), _ray(a + WITHIN_DEG), 24, Color(GOLD, 0.55), 26.0, true)
		draw_line(c + Vector2.from_angle(_ray(a)) * (r - 22), c + Vector2.from_angle(_ray(a)) * (r + 26), GOLD, 5.0, true)
	if phase == "go" and part == "range":
		var prev := _previous_range(current.dir)
		if prev > 0.0:
			var pa := prev if current.dir == "cw" else -prev
			draw_line(c + Vector2.from_angle(_ray(pa)) * (r - 16), c + Vector2.from_angle(_ray(pa)) * (r + 22), Color(PREVIOUS, 0.8), 4.0, true)
		if _peak >= MIN_TURN_DEG:
			var pk := _peak if current.dir == "cw" else -_peak
			draw_line(c + Vector2.from_angle(_ray(pk)) * (r - 18), c + Vector2.from_angle(_ray(pk)) * (r + 22), GOLD, 5.0, true)
	# The band from the start to where the board points now.
	if absf(turn) > 0.5:
		draw_arc(c, r, _ray(minf(0.0, turn)), _ray(maxf(0.0, turn)), 64, Color(LINE, 0.65), 26.0, true)
	var colour := HOME
	if phase == "go" and part == "aim":
		colour = LINE.lerp(GOLD, clampf(1.0 - (absf(turn - float(current.target)) - WITHIN_DEG) / 25.0, 0.0, 1.0))
	var dir := Vector2.from_angle(_ray(turn))
	draw_line(c + dir * (PL.BOARD_R_MM / Table.mm_per_px() + 10.0), c + dir * (r + 30.0), colour, 6.0, true)
	draw_circle(c + dir * (r + 30.0), 9.0, colour, true, -1.0, true)
	# Before moving: chevrons run round the dial the way to turn.
	if phase == "go" and absf(turn) < MOVE_DEG * 2.0:
		var way := 1.0
		if part == "range": way = 1.0 if current.dir == "cw" else -1.0
		else: way = signf(float(current.target))
		for i in 3:
			var k := fmod(_anim * 0.6 + i / 3.0, 1.0)
			var ang := _ray(way * (10.0 + 50.0 * k))
			var p := c + Vector2.from_angle(ang) * (r + 52.0)
			var t := Vector2.from_angle(ang + way * PI / 2.0)
			var n := Vector2.from_angle(ang)
			var al := sin(k * PI) * 0.8
			draw_polyline(PackedVector2Array([p - t * 14.0 + n * 12.0, p, p - t * 14.0 - n * 12.0]), Color(HOME, al), 5.0, true)
	# Back to the start between turns: chevrons towards the start mark.
	if phase == "settle" and absf(turn) > START_TOL_DEG:
		var way := -signf(turn)
		for i in 3:
			var k := fmod(_anim * 0.6 + i / 3.0, 1.0)
			var ang := _ray(turn + way * absf(turn) * k)
			var p := c + Vector2.from_angle(ang) * (r + 52.0)
			var t := Vector2.from_angle(ang + way * PI / 2.0)
			var n := Vector2.from_angle(ang)
			draw_polyline(PackedVector2Array([p - t * 14.0 + n * 12.0, p, p - t * 14.0 - n * 12.0]), Color(HOME, sin(k * PI) * 0.7), 5.0, true)
	# Holding still: a ring fills.
	var turned := phase == "go" and ((absf(turn) >= MIN_TURN_DEG) if part == "aim" else _toward() >= MIN_TURN_DEG)
	if turned and _held() > 0.15:
		var k := clampf(_held() / HOLD_S, 0.0, 1.0)
		draw_arc(c, r + 26.0, -PI / 2, -PI / 2 + TAU * k, 96, GOLD, 5.0, true)
	if phase == "settle" and absf(turn) <= START_TOL_DEG and _held() > 0.1:
		var k := clampf(_held() / SETTLE_S, 0.0, 1.0)
		draw_arc(c, r + 26.0, -PI / 2, -PI / 2 + TAU * k, 96, Color(HOME, 0.6), 4.0, true)
	# Just after a turn: where it was held. A gold burst there (range, or aim inside the
	# wedge), a soft white tick otherwise.
	if phase == "pause" and last.get("held_deg") != null:
		var age := _anim - _reward_at
		var h := float(last.held_deg)
		var at := c + Vector2.from_angle(_ray(h)) * r
		var good: bool = last.end == "held" and (last.part == "range" or last.within)
		var k := clampf(age / BURST_S, 0.0, 1.0)
		if good and k < 1.0:
			draw_arc(at, 20.0 + 60.0 * k, 0, TAU, 48, Color(GOLD, 0.8 * (1.0 - k)), 4.0, true)
			for i in 6:
				draw_circle(at + Vector2.from_angle(TAU * i / 6.0) * (24.0 + 50.0 * k), 5.0 * (1.0 - k) + 1.0, Color(GOLD, 1.0 - k), true, -1.0, true)
		draw_line(c + Vector2.from_angle(_ray(h)) * (r - 20), c + Vector2.from_angle(_ray(h)) * (r + 24), GOLD if good else HOME, 5.0, true)


## Last time's best turn that way (deg, positive), or 0.
func _previous_range(dir: String) -> float:
	var prev: Dictionary = _previous()
	var v := str(prev.get("cw_range_deg" if dir == "cw" else "ccw_range_deg", ""))
	return float(v) if v != "" else 0.0


## Results: a big dial. Teal: the range each way (right = clockwise); last time's in lavender
## dashes; the aim targets (gold ticks) with where the board was held (white dots).
## Beside it the numbers.
func _draw_turn_results() -> void:
	var font := get_theme_default_font()
	var c := Vector2(600, 480)
	var r := 300.0
	draw_arc(c, r, 0, TAU, 128, Color(HOME, 0.1), 40.0, true)
	var cw: float = record.cw_range_deg
	var ccw: float = record.ccw_range_deg
	if cw > 0.0: draw_arc(c, r, _ray(0), _ray(cw), 64, Color(LINE, 0.7), 40.0, true)
	if ccw > 0.0: draw_arc(c, r, _ray(-ccw), _ray(0), 64, Color(LINE, 0.45), 40.0, true)
	draw_line(c + Vector2.from_angle(_ray(0)) * (r - 34), c + Vector2.from_angle(_ray(0)) * (r + 34), HOME, 4.0, true)
	for side in [["cw", cw, 1.0], ["ccw", ccw, -1.0]]:
		var prev := _previous_range(side[0])
		if prev > 0.0:
			var pa: float = prev * side[2]
			draw_dashed_line(c, c + Vector2.from_angle(_ray(pa)) * (r + 40), PREVIOUS, 3.0, 10.0, true, true)
		var a: float = side[1] * side[2]
		var tip := c + Vector2.from_angle(_ray(a)) * (r + 70)
		draw_string(font, tip + Vector2(-60, 10), "%d°" % roundi(side[1]), HORIZONTAL_ALIGNMENT_CENTER, 120, 30, HOME)
	for t in record.aims:
		var ta := float(t.target_deg)
		draw_line(c + Vector2.from_angle(_ray(ta)) * (r - 30), c + Vector2.from_angle(_ray(ta)) * (r + 30), GOLD, 5.0, true)
		draw_circle(c + Vector2.from_angle(_ray(float(t.held_deg))) * (r - 60), 9.0, HOME if not t.within else GOLD, true, -1.0, true)
	draw_string(font, c + Vector2(-200, -r - 60), "left", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(HOME, 0.5))
	draw_string(font, c + Vector2(150, -r - 60), "right", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(HOME, 0.5))
	var x := 1080.0
	var y := 150.0
	draw_string(font, Vector2(x, y), "Comfortable turn", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(HOME, 0.7))
	draw_string(font, Vector2(x, y + 70), "%d°" % roundi(record.total_range_deg), HORIZONTAL_ALIGNMENT_LEFT, -1, 72, GOLD)
	draw_string(font, Vector2(x + 200, y + 50), "right %d°  ·  left %d°" % [roundi(cw), roundi(ccw)], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, HOME)
	y += 140.0
	draw_string(font, Vector2(x, y), "Aim", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(HOME, 0.7))
	y += 44.0
	for t in record.aims:
		var e := float(t.error_deg)
		var line := "%s   held %s   %s" % [_deg(t.target_deg), _deg(t.held_deg),
			"on the mark" if absf(e) < 1.0 else "%d° %s" % [roundi(absf(e)), "past" if e * signf(float(t.target_deg)) > 0 else "short"]]
		draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, GOLD if t.within else HOME)
		y += 40.0
	for a in record.not_yet:
		draw_string(font, Vector2(x, y), "%s   not yet (beyond the range)" % _deg(a), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(HOME, 0.4))
		y += 36.0
	if record.error_abs_mean_deg != null:
		draw_string(font, Vector2(x, y + 20), "Off by %s° on average" % str(record.error_abs_mean_deg), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(HOME, 0.8))
