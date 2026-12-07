extends "res://assessments/scripts/timed_reach.gd"
## Target accuracy assessment (task M3): which circle size the patient can touch.
## Built on timed reach (home spot, reach line, target look, gear); no time pressure.
## Protocol and measures: accuracy_logic.gd.
##
## Finger only (no touch-mode choice) and no set-up screen: the check-in starts the test,
## with the home spot where it was last time (or from the reach check).
## One practice try (the largest circle), then five circles straight ahead at half the
## arm-only reach, largest to smallest: 60 40 25 15 10 mm, one touch each, all five always.
##
## One try:
##   home     the white circle waits (as in the reach check). Before each new circle the
##            prompt says it is smaller.
##   go       right after the hold, the target and its reach line appear (no waiting, no
##            hurry): "Touch the middle of the circle".
##   touch    the first touch is the result: where it lands (after GHOST_MS). A finger slid
##            out from home counts where it rests for SLIDE_REST_MS.
##   inside   the gold burst and chime, as in timed reach.
##   outside  the circle stays, a soft dot shows where the touch landed and arrows lead to
##            the circle, until it is touched or MISS_WAIT_MS after the miss (then it fades
##            gently and the next circle comes). Only the first touch counts.
## Top right: the size ladder, one circle per size, largest first: gold when hit, coral ring
## when missed, teal and glowing for the circle being tried, faint for those to come.
## Results: a bullseye with every touch around the centre (up = farther from the patient,
## right = the patient's right) and the size rings; beside it the size for the games and each
## circle's result.
## Invalid (repeated, at most MAX_REPEATS per circle): no touch within NO_TOUCH_MS, table
## busy, resting hand, the therapist's Invalid. Skip leaves a circle out.
const AL = preload("res://assessments/scripts/accuracy_logic.gd")

## A finger slid out from home lands where it rests this long (ms).
const SLIDE_REST_MS := 400.0
## After a miss the circle waits this long to be touched (ms). Only the first touch is
## scored, so a longer wait adds nothing.
const MISS_WAIT_MS := 5000.0
const BULLSEYE_AT := Vector2(600, 470)
const BULLSEYE_R := 300.0
const ACC_TRY_FIELDS := ["n", "key", "deg", "size_i", "size_mm", "dist_mm", "target_x_mm", "target_y_mm",
	"practice", "valid", "invalid_reason", "end", "inside", "land_x_mm", "land_y_mm", "error_mm",
	"along_mm", "across_mm", "time_ms", "reaction_ms", "movement_ms", "hit_ms", "first_contacts", "slid", "false_starts", "contacts_max"]

## Circles the therapist skipped (size index -> true).
var _skipped := {}
var _slide_idx := -1
var _slide_mm := Vector2.ZERO
var _slide_rest_at := 0.0


func _kind() -> String:
	return "target_accuracy"


func _title() -> String:
	return "target accuracy"


func _plan_keys() -> Array:
	return AL.keys()


func _from_reach(reach: Dictionary) -> Dictionary:
	return AL.from_reach(reach)


func _share_text() -> String:
	return "half the reach"


## The targets stay where they are when the circles get smaller: fitted for the largest.
func _fit_r() -> float:
	return sizes()[0] / 2.0


func _wait_ms() -> float:
	return 0.0


func _intro_info() -> Dictionary:
	return {"title": "Target accuracy", "length": "finger, 5 circles, about 1 minute",
		"home": "It starts where it was last time (first time: from the reach check). The circles are straight ahead, at half the reach.",
		"say": "“Keep your finger on the white circle. When a circle lights up, touch its middle. Take your time, there is no hurry. The circles get smaller.”"}


func sizes() -> Array:
	return AL.SIZES


# ---------------------------------------------------------------- finger only, no set-up

func _build_touch_mode() -> void:
	touch_mode = "finger"
	_build_check_in()


func _use_check_in(info: Dictionary) -> void:
	super(info)
	touch_mode = "finger"


func step_back() -> void:
	if phase == "check_in": _build_intro()
	else: super()


func _check_in_next() -> String:
	return "Start"


## No set-up screen: the check-in starts the test.
func _build_setup() -> void:
	start()


func target_r() -> float:
	return sizes()[int(current.get("size_i", 0))] / 2.0


# ---------------------------------------------------------------- the protocol

func start() -> void:
	tries.clear()
	_repeats.clear()
	_skipped.clear()
	_n_try = 0
	_started_at = Store.now_iso()
	Session.log_event("assessment_start", {"kind": _kind(), "home_mm": [home_mm.x, home_mm.y],
		"touch_mode": touch_mode, "arm": arm, "sizes": sizes(), "source": plan.source})
	_clear_panel()
	_build_tools()
	_next()


func _next() -> void:
	var item = _peek()
	queue = [item] if item != null else []
	super()


## The scored, valid try at circle `i`, or {}.
func _at_size(i: int) -> Dictionary:
	for x in tries:
		if not x.practice and x.valid and x.size_i == i: return x
	return {}


## What comes next, worked out from the tries so far, or null when the test is over:
## the practice try, else the first circle without a valid touch (not skipped, not given up).
func _peek():
	var k: String = AL.keys()[0]
	if dist_of(k) == null: return null
	if not tries.any(func(x): return x.practice):
		return {"key": k, "size_i": 0, "practice": true}
	for i in sizes().size():
		if _skipped.has(i) or not _at_size(i).is_empty(): continue
		var bad := tries.filter(func(x): return not x.practice and not x.valid and x.size_i == i).size()
		if bad > MAX_REPEATS: continue
		return {"key": k, "size_i": i, "practice": false}
	return null


## Therapist: leave this circle out.
func skip_direction() -> void:
	if current.is_empty() or current.practice or phase in ["last_check", "closing", "results"]: return
	_skipped[int(current.size_i)] = true
	Session.log_event("size_skipped", {"size_mm": sizes()[int(current.size_i)]})
	_next()


# ---------------------------------------------------------------- a touch

func _reset_try() -> void:
	super()
	_slide_idx = -1


## The first touch is the result; a miss leaves the circle there until it is touched.
func _landed(index: int, t: float, p: Vector2, err: float) -> void:
	if phase != "go": return
	super(index, t, p, err)


## A finger slid out from home: remember where it rests.
func _check_on_target(index: int, now: float) -> void:
	var p := _touch_point(index, Vector2.ZERO)
	if not _first.is_empty():
		super(index, now)                  # after the first touch: slid onto the circle ends it
		return
	if index != _slide_idx or p.distance_to(_slide_mm) > 4.0:
		_slide_idx = index
		_slide_mm = p
		_slide_rest_at = now


func _process(delta: float) -> void:
	super(delta)
	if phase == "go" and _first.is_empty() and _slide_idx >= 0 and _contacts.has(_slide_idx) \
			and clock_ms - _slide_rest_at >= SLIDE_REST_MS and _slide_mm.distance_to(home_mm) > home_r():
		var err := _slide_mm.distance_to(target_mm(current.key))
		_first = {"t": _slide_rest_at, "mm": _slide_mm, "err": err}
		if err <= target_r(): _hit(_slide_rest_at, _slide_mm)
		else: _miss_mm = _slide_mm
	# Missed and not touched since: after MISS_WAIT_MS the circle goes ("That's fine").
	if phase == "go" and not _first.is_empty() and clock_ms - float(_first.t) >= MISS_WAIT_MS:
		_end_try("not reached", clock_ms)


func _end_try(reason: String, t_end: float = -1.0) -> void:
	var k: String = current.key
	var deg := TR.deg_of(k)
	var target := target_mm(k)
	var landed := not _first.is_empty()
	var land: Vector2 = _first.get("mm", Vector2.ZERO)
	var invalid := ""
	if not landed: invalid = "no touch"
	elif _flags.get("busy", false): invalid = "table busy"
	elif _flags.get("resting_hand", false): invalid = "resting hand"
	var c := AL.components(land, target, deg) if landed else {}
	var inside := landed and float(_first.err) <= target_r()
	var end_mm: Vector2 = land if landed else target
	var t := {
		"task": _kind(), "key": k, "deg": deg, "size_i": int(current.size_i),
		"size_mm": sizes()[int(current.size_i)], "dist_mm": dist_of(k),
		"target_x_mm": snappedf(target.x, 0.1), "target_y_mm": snappedf(target.y, 0.1),
		"practice": current.practice, "valid": invalid == "", "invalid_reason": invalid,
		"end": ("hit" if inside else "miss") if landed else "no touch", "inside": inside,
		"land_x_mm": snappedf(land.x, 0.1) if landed else null,
		"land_y_mm": snappedf(land.y, 0.1) if landed else null,
		"error_mm": c.get("error_mm"), "along_mm": c.get("along_mm"), "across_mm": c.get("across_mm"),
		"time_ms": snappedf(float(_first.t) - _cue_at, 0.1) if landed else null,
		"reaction_ms": snappedf(_left_at - _cue_at, 0.1) if _left_at >= 0.0 else null,
		"movement_ms": snappedf(float(_first.t) - _left_at, 0.1) if landed and _left_at >= 0.0 else null,
		# A miss: when the circle was touched in the end (null: not reached).
		"hit_ms": snappedf(t_end - _cue_at, 0.1) if reason == "hit" else null,
		"first_contacts": maxi(_first_n, 1) if landed else null,
		"slid": _slid, "false_starts": _false_starts, "contacts_max": _contacts.size(),
		"touch_mode": touch_mode, "arm": arm, "try": 1,
		"far_mm": [snappedf(end_mm.x, 0.1), snappedf(end_mm.y, 0.1)],
	}
	tries.append(t)
	Session.log_trial(t)
	phase = "pause"
	_pause_until = clock_ms + PAUSE_MS
	_reward_at = _anim
	if reason == "hit": _play("good")
	_reset_try()
	var item = _peek()
	queue = [item] if item != null else []
	_update_status()


func _size_text(i: int) -> String:
	return "%d mm" % int(sizes()[i])


func _target_text(_k: String) -> String:
	return "%s circle" % _size_text(int(current.get("size_i", 0)))


## A new, smaller size is about to start (its first scored try).
func _new_size() -> bool:
	if current.is_empty() or current.practice: return false
	var i := int(current.size_i)
	return i > 0 and tries.filter(func(x): return not x.practice and x.size_i == i).is_empty()


func _update_prompt() -> void:
	if _prompt == null: return
	var text := ""
	match phase:
		"home", "ready":
			if _anim - _false_at < 3.0: text = "Wait for the circle to light up"
			elif _tracked >= 0: text = "Hold still…"
			elif _new_size(): text = "The next circle is smaller"
			elif _off_home_point() != null: text = "Move your %s to the white circle" % _body_part()
			else: text = "Put your %s on the white circle" % _body_part()
		"go":
			text = "Touch the middle of the circle" if _first.is_empty() else "Now touch the circle"
		"last_check", "closing":
			text = "Well done  ·  rest for a moment"
		"pause":
			var last: Dictionary = tries.back() if not tries.is_empty() else {}
			if not last.get("valid", false): text = "Let’s try that one again  ·  back to the white circle"
			elif last.get("inside", false): text = "Well done  ·  back to the white circle"
			else: text = "Good try  ·  back to the white circle"
	if text != _prompt.text:
		_prompt.text = text
		_prompt.reset_size()
	_prompt.visible = text != ""
	var width := get_viewport().get_visible_rect().size.x
	_prompt.position = Vector2((width - _prompt.size.x) * 0.5, 28.0)


## Therapist: the last touch did not count; that circle is done again.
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
			Session.log_event("try_invalid", {"key": t.key, "size_mm": t.size_mm, "reason": "therapist"})
			var item = _peek()
			queue = [item] if item != null else []
			_show_notice("Touch removed  ·  the %d mm circle will be done again" % int(t.size_mm), "removed", t.far_mm)
			_update_status()
			return true
	_show_notice("No touch to remove", "plain", [])
	_update_status()
	return false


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
	col.add_child(UiKit.label("Last touch  ·  %d mm circle  ·  %s" % [int(t.size_mm),
		"inside" if t.inside else "%d mm off" % roundi(float(t.error_mm))], 30))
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
	var i := int(current.get("size_i", 0))
	_status.text = "%s  ·  %s\ncircle %d of %d" % [
		"Practice try" if current.practice else "Scored", _target_text(current.key), i + 1, sizes().size()]


# ---------------------------------------------------------------- results

## Per circle: {"size_mm", "state": inside / outside / skipped / not done, "error_mm"}.
func _size_rows() -> Array:
	var rows := []
	for i in sizes().size():
		var t := _at_size(i)
		var state := "not done"
		if not t.is_empty(): state = "inside" if t.inside else "outside"
		elif _skipped.has(i): state = "skipped"
		rows.append({"size_mm": sizes()[i], "state": state, "error_mm": t.get("error_mm")})
	return rows


func finish() -> void:
	if phase == "results": return
	_close_last_card()
	phase = "results"
	queue.clear()
	var rows := _size_rows()
	var smallest = null
	for r in rows:
		if r.state == "inside": smallest = r.size_mm
	var scored := tries.filter(func(x): return not x.practice and x.valid)
	record = {
		"arm": arm, "touch_mode": touch_mode, "sizes": rows, "smallest_hit_mm": smallest,
		"home_mm": [snappedf(home_mm.x, 0.1), snappedf(home_mm.y, 0.1)],
		"touches": scored.size(), "inside": scored.filter(func(x): return x.inside).size(),
		"time_median_ms": TR.median(scored.map(func(x): return x.time_ms)),
		"skipped": _skipped.keys().map(func(i): return int(sizes()[i])),
		"started": _started_at, "finished": Store.now_iso(),
	}
	record.merge(AL.summary(scored))
	record["game_size_mm"] = AL.game_size(smallest, record.error_mean_mm) if not scored.is_empty() else null
	record["previous"] = _previous()
	_saved = false
	_discard_armed = false
	_play("done")
	Session.log_event("assessment_done", {"kind": _kind()})
	_show_results(true)
	queue_redraw()


const ACC_FIELDS := ["game_size_mm", "smallest_hit_mm", "touches", "inside", "error_mean_mm", "error_median_mm",
	"along_mean_mm", "across_mean_mm", "spread_mm", "time_median_ms", "skipped", "distance_source",
	"home_x_mm", "home_y_mm", "tries_total", "started", "finished"]


func save_results() -> void:
	if _saved: return
	var fields: Array = ACC_FIELDS.duplicate()
	for i in sizes().size(): fields.append_array(["size_%d_mm" % (i + 1), "inside_%d" % (i + 1), "error_%d_mm" % (i + 1)])
	for k in AL.keys(): fields.append("dist_" + k)
	saved_path = Session.save_assessment(_kind(), _summary_row(), fields, _try_rows(), ACC_TRY_FIELDS)
	_saved = true
	_show_results()


func _summary_row() -> Dictionary:
	var row := {}
	for f in ["game_size_mm", "smallest_hit_mm", "touches", "inside", "error_mean_mm", "error_median_mm",
			"along_mean_mm", "across_mean_mm", "spread_mm", "time_median_ms", "started", "finished"]:
		row[f] = record[f]
	row.skipped = " ".join(record.skipped.map(func(v): return str(v)))
	row.distance_source = plan.source
	row.home_x_mm = record.home_mm[0]
	row.home_y_mm = record.home_mm[1]
	row.tries_total = tries.size()
	for i in record.sizes.size():
		var r: Dictionary = record.sizes[i]
		row["size_%d_mm" % (i + 1)] = r.size_mm
		row["inside_%d" % (i + 1)] = (r.state == "inside") if r.state in ["inside", "outside"] else null
		row["error_%d_mm" % (i + 1)] = r.error_mm
	# The distance is kept, so next time uses the same one.
	for k in AL.keys(): row["dist_" + k] = plan.dist.get(k)
	return row


## "3 mm farther, 2 mm to the left" (the aim), or "on centre".
func _aim_text(along, across) -> String:
	if along == null: return "–"
	var parts := []
	if absf(float(along)) >= 1.0: parts.append("%d mm %s" % [roundi(absf(float(along))), "farther" if float(along) > 0 else "short"])
	if absf(float(across)) >= 1.0: parts.append("%d mm to the %s" % [roundi(absf(float(across))), "right" if float(across) > 0 else "left"])
	return ", ".join(parts) if not parts.is_empty() else "on centre"


func _mm(v) -> String:
	return "–" if v == null or str(v) == "" else "%d mm" % roundi(float(v))


## The bar along the bottom: the tick, "Target accuracy done", the smallest circle and the
## aim, last time's smallest circle, and Save / Don't save.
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
	words.add_child(UiKit.label("Saved" if _saved else "Target accuracy done", 34, UiKit.TEAL if _saved else UiKit.INK))
	words.add_child(UiKit.label("Size for the games %s  ·  %d of %d circles hit  ·  aim %s" % [
		_mm(record.game_size_mm), record.inside, record.touches,
		_aim_text(record.along_mean_mm, record.across_mean_mm)], 22, UiKit.MUTED))
	var prev: Dictionary = record.get("previous", {})
	if not prev.is_empty():
		words.add_child(UiKit.label("Last time (%s)  size for the games %s  ·  off centre %s" % [str(prev.get("saved", "")).substr(0, 10),
			_mm(prev.get("game_size_mm", "")), _mm(prev.get("error_mean_mm", ""))], 20, PREVIOUS))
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


func _try_rows() -> Array:
	var rows := []
	for i in tries.size():
		var t: Dictionary = tries[i].duplicate()
		t.n = i + 1
		rows.append(t)
	return rows


# ---------------------------------------------------------------- drawing

## Top right: the size ladder, largest first. Gold = hit, coral ring = missed, teal and
## glowing = now, faint = still to come.
func _draw_touch_progress() -> void:
	var rows := _size_rows()
	var scale: float = 34.0 / sizes()[0]               # the largest circle is 34 px across
	var gap := 18.0
	var width := 0.0
	for r in rows: width += r.size_mm * scale + gap
	var right := get_viewport().get_visible_rect().size.x - 40.0
	var y := 92.0
	draw_rect(Rect2(right - width - 18.0, y - 40.0, width + 36.0, 80.0), Color(0.07, 0.12, 0.16, 0.85))
	var x := right - width + gap * 0.5
	var now := int(current.get("size_i", -1)) if phase != "last_check" and not current.get("practice", true) else -1
	for i in rows.size():
		var r: Dictionary = rows[i]
		var rad: float = r.size_mm * scale * 0.5
		var c := Vector2(x + rad, y)
		match r.state:
			"inside": draw_circle(c, rad, GOLD, true, -1.0, true)
			"outside": draw_arc(c, rad, 0, TAU, 32, REMOVED, 3.0, true)
			_:
				if i == now:
					var glow := 0.5 + 0.5 * sin(_anim * TAU / 1.4)
					draw_circle(c, rad + 5.0 + 3.0 * glow, Color(LINE, 0.25), true, -1.0, true)
					draw_circle(c, rad, LINE, true, -1.0, true)
				else:
					draw_arc(c, rad, 0, TAU, 32, Color(HOME, 0.3), 2.0, true)
		x += rad * 2.0 + gap


## After a touch outside: the target fades and a soft dot shows where the touch landed.
func _draw_try_end(t: Dictionary, r_px: float, home: Vector2, arrows := true) -> void:
	var size_r: float = float(t.size_mm) / 2.0 / Table.mm_per_px()
	super(t, size_r, home, arrows)
	if t.get("end", "") == "miss":
		var age := _anim - _reward_at
		var fade := 1.0 - clampf((age - 0.6) / 0.6, 0.0, 1.0)
		var at := _px(Vector2(t.land_x_mm, t.land_y_mm))
		draw_circle(at, 10.0, Color(MISS_DOT, 0.75 * fade), true, -1.0, true)
		draw_arc(at, 18.0, 0, TAU, 32, Color(MISS_DOT, 0.35 * fade), 2.0, true)


## Results: the bullseye, and beside it the size for the games and each circle.
func _draw_timed_results(_home: Vector2) -> void:
	var font := get_theme_default_font()
	var c := BULLSEYE_AT
	var scale: float = BULLSEYE_R / (sizes()[0] / 2.0)        # px per mm on the bullseye
	var rows: Array = record.sizes
	# The circles' rings, and the size for the games as a gold ring.
	for r in rows:
		draw_arc(c, r.size_mm / 2.0 * scale, 0, TAU, 96, Color(LINE, 0.6) if r.state == "inside" else FAINT, 2.0, true)
	if record.game_size_mm != null:
		var g: float = minf(float(record.game_size_mm) / 2.0 * scale, BULLSEYE_R + 60.0)
		draw_circle(c, g, Color(GOLD, 0.08), true, -1.0, true)
		draw_arc(c, g, 0, TAU, 96, GOLD, 4.0, true)
	var reach := BULLSEYE_R + 70.0
	draw_line(c + Vector2(0, -reach), c + Vector2(0, reach), FAINT, 1.5, true)
	draw_line(c + Vector2(-reach, 0), c + Vector2(reach, 0), FAINT, 1.5, true)
	for lbl in [["farther", Vector2(0, -reach - 16)], ["short", Vector2(0, reach + 30)],
			["left", Vector2(-reach - 50, 8)], ["right", Vector2(reach + 50, 8)]]:
		draw_string(font, c + lbl[1] + Vector2(-60, 0), lbl[0], HORIZONTAL_ALIGNMENT_CENTER, 120, 22, Color(HOME, 0.55))
	# Every touch, with its circle's size: gold inside, a light ring outside.
	for t in tries.filter(func(x): return not x.practice and x.valid):
		var p: Vector2 = Vector2(float(t.across_mm), -float(t.along_mm)) * scale
		if p.length() > reach: p = p.normalized() * reach
		if t.inside: draw_circle(c + p, 9.0, GOLD, true, -1.0, true)
		else: draw_arc(c + p, 9.0, 0, TAU, 24, HOME, 2.5, true)
		draw_string(font, c + p + Vector2(14, -10), "%d" % int(t.size_mm), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(HOME, 0.75))
	# Beside it: the result and the circles.
	var x := 1080.0
	var y := 150.0
	draw_string(font, Vector2(x, y), "Size for the games", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(HOME, 0.7))
	draw_string(font, Vector2(x, y + 76), _mm(record.game_size_mm), HORIZONTAL_ALIGNMENT_LEFT, -1, 72, GOLD)
	var why: String = ("smallest circle hit %s" % _mm(record.smallest_hit_mm)) if record.smallest_hit_mm != null else "no circle hit"
	draw_string(font, Vector2(x, y + 122), "%s  ·  off centre %s on average" % [why, _mm(record.error_mean_mm)],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(HOME, 0.7))
	y += 190.0
	for r in rows:
		var colour := HOME if r.state in ["inside", "outside"] else Color(HOME, 0.35)
		var state: String = {"inside": "inside", "outside": "%s off centre" % _mm(r.error_mm), "skipped": "skipped", "not done": "–"}[r.state]
		draw_string(font, Vector2(x, y), "%d mm" % int(r.size_mm), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, colour)
		draw_string(font, Vector2(x + 150, y), state, HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
			GOLD if r.state == "inside" else colour)
		y += 46.0
	y += 20.0
	draw_string(font, Vector2(x, y), "Aim  %s  ·  spread %s  ·  time %s" % [_aim_text(record.along_mean_mm, record.across_mean_mm),
		_mm(record.spread_mm), _secs(record.time_median_ms)], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(HOME, 0.8))
