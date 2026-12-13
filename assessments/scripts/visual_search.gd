extends "res://assessments/scripts/cognitive_task.gd"
## Visual search (task C1): scanning the whole workspace; a check for neglect.
## Practice: one circle in the middle of the field; touching it shows the patient can touch a
## single symbol reliably (no touch: the therapist marks "Not yet").
## Test: 24 cream circles over the field, always the same (cognitive_logic.gd): 4 in each
## zone (left / middle / right x far / near). "Touch every circle." A touched circle turns
## teal and stays so (no sound of right or wrong, only a soft mark).
## It ends when every circle is found, after TIME_LIMIT_MS, or when the therapist taps End
## (the patient says they are finished).
## Each touch is a row of the tries file: found, repeat (a circle already found) or
## stray (on no circle).
## Measures: found and missed per zone, left / middle / right, the right-minus-left difference,
## the centre of cancellation (about 0 = no side bias; positive = the left side missed),
## time to the last circle found, repeats, strays, the zone searched first.

const TIME_LIMIT_MS := 120000.0
## A short rest after the practice circle is found, and after the last one.
const BREAK_MS := 900.0

var items: Array = []           # everything on the field
var found := {}                 # target id -> ms (from the test start) when found
var touched := {}               # non-target id -> times touched (selective attention)
var strays: Array = []          # touches on nothing (mm), for the results picture
var practice_items: Array = []
var practice_touches := 0
var practice_errors := 0
var _practice_done_at := -1.0
var _all_done_at := -1.0
var _practice_wrong_at := -10.0


func _kind() -> String:
	return "visual_search"


func _intro_info() -> Dictionary:
	return {"title": "Visual search", "length": "24 circles, about 2 minutes",
		"what": "How the patient scans the whole table: circles missed on one side can be a sign of neglect.",
		"say": "“Touch every circle you can find, once each. Take your time. Tell me when you have finished.”"}


func _layout() -> Array:
	return CL.search_items(screen_mm())


func _practice_layout() -> Array:
	return [{"id": -1, "mm": field().get_center(), "zone": "middle_near", "shape": "circle"}]


func is_target(it: Dictionary) -> bool:
	return str(it.get("shape", "circle")) == "circle"


func targets() -> Array:
	return items.filter(func(it): return is_target(it))


func _say_practice() -> String:
	return "Touch the circle"


func _say_test() -> String:
	return "Touch every circle"


# ---------------------------------------------------------------- practice and test

func _begin_practice() -> void:
	items = _layout()
	found.clear()
	touched.clear()
	strays.clear()
	practice_items = _practice_layout()
	practice_touches = 0
	practice_errors = 0
	_practice_done_at = -1.0
	_all_done_at = -1.0
	say(_say_practice())


func begin_test() -> void:
	super()
	say(_say_test())


func _touched(mm: Vector2, info: Dictionary) -> void:
	if phase == "practice":
		_practice_touch(mm)
		return
	if _all_done_at >= 0.0: return
	var it := item_at(items, mm)
	var t := float(info.t) - _test_at
	var result := "stray"
	if it.is_empty():
		strays.append(mm)
	elif is_target(it):
		if found.has(it.id): result = "repeat"
		else:
			result = "found"
			found[it.id] = t
			_play("mark")
	else:
		result = "distractor" if not touched.has(it.id) else "repeat_distractor"
		touched[it.id] = int(touched.get(it.id, 0)) + 1
	var row := {"task": _kind(), "practice": false, "t_ms": snappedf(t, 0.1),
		"x_mm": snappedf(mm.x, 0.1), "y_mm": snappedf(mm.y, 0.1), "result": result,
		"item": it.get("id", ""), "shape": it.get("shape", ""),
		"zone": it.get("zone", CL.zone(mm, field())), "contacts": info.contacts}
	tries.append(row)
	Session.log_trial(row)
	if found.size() == targets().size(): _all_done_at = clock_ms


func _practice_touch(mm: Vector2) -> void:
	if _practice_done_at >= 0.0: return
	practice_touches += 1
	var it := item_at(practice_items, mm)
	var row := {"task": _kind(), "practice": true, "t_ms": null, "x_mm": snappedf(mm.x, 0.1),
		"y_mm": snappedf(mm.y, 0.1), "result": "stray", "item": "", "shape": it.get("shape", ""),
		"zone": CL.zone(mm, field()), "contacts": 1}
	if it.is_empty():
		pass
	elif is_target(it):
		row.result = "found"
		it["marked"] = true
		_practice_done_at = clock_ms
		_play("mark")
	else:
		row.result = "distractor"
		practice_errors += 1
		_practice_wrong_at = _anim
	tries.append(row)
	Session.log_trial(row)


func _tick() -> void:
	if phase == "practice":
		if _practice_done_at >= 0.0 and clock_ms - _practice_done_at >= BREAK_MS: begin_test()
		elif _anim - _practice_wrong_at < 3.0: say("Only the circles")
		else: say(_say_practice())
		return
	if _all_done_at >= 0.0 and clock_ms - _all_done_at >= BREAK_MS: finish("all found")
	elif elapsed_ms() >= TIME_LIMIT_MS: finish("time")


# ---------------------------------------------------------------- results

func _make_record(_reason: String) -> Dictionary:
	var scored := tries.filter(func(t): return not t.practice)
	var s := CL.cancel_scores(targets(), found, field())
	var times: Array = found.values()
	var first_zone := ""
	for t in scored:
		if t.result == "found":
			first_zone = t.zone
			break
	var rec := {
		"targets": targets().size(), "found": found.size(), "missed": targets().size() - found.size(),
		"repeats": scored.filter(func(t): return t.result == "repeat").size(),
		"strays": scored.filter(func(t): return t.result == "stray").size(),
		"distractors": scored.filter(func(t): return t.result == "distractor").size(),
		"distractor_repeats": scored.filter(func(t): return t.result == "repeat_distractor").size(),
		"time_ms": snappedf(times.max(), 0.1) if not times.is_empty() else null,
		"duration_ms": snappedf(elapsed_ms(), 0.1) if test_started else null,
		"first_zone": first_zone, "practice_touches": practice_touches, "practice_errors": practice_errors,
		"hand": arm, "touch_mode": touch_mode,
	}
	rec.merge(s)
	return rec


func _summary_fields() -> Array:
	var f := ["targets", "found", "missed", "found_left", "found_middle", "found_right", "left_right_diff",
		"centre_of_cancellation", "repeats", "strays"]
	if _kind() == "selective_attention": f.append_array(["distractors", "distractor_repeats"])
	f.append_array(["time_ms", "duration_ms", "first_zone", "practice_touches", "practice_errors"])
	for z in CL.ZONES: f.append("found_" + z)
	return f


func _summary_row() -> Dictionary:
	var row := {}
	for f in _summary_fields():
		if f.begins_with("found_") and record.per_zone.has(f.trim_prefix("found_")):
			row[f] = record.per_zone[f.trim_prefix("found_")].found
		else:
			row[f] = record.get(f)
	return row


func _try_fields() -> Array:
	return ["n", "practice", "t_ms", "x_mm", "y_mm", "result", "item", "shape", "zone", "contacts"]


func _result_line() -> String:
	if record.status == "not yet": return "The practice circle was not touched. Saved as “not yet”, not as 0."
	return "%d of %d found  ·  left %d, middle %d, right %d  ·  %s  ·  %d repeated" % [
		record.found, record.targets, record.found_left, record.found_middle, record.found_right,
		_secs(record.time_ms), record.repeats]


func _previous_line(prev: Dictionary) -> String:
	if str(prev.get("status", "")) == "not yet": return "not yet"
	return "%s of %s found  ·  left %s, right %s  ·  %s" % [prev.get("found", "–"), prev.get("targets", "–"),
		prev.get("found_left", "–"), prev.get("found_right", "–"), _secs(prev.get("time_ms") if str(prev.get("time_ms", "")) != "" else null)]


# ---------------------------------------------------------------- drawing

func _draw_task() -> void:
	if phase == "practice":
		for it in practice_items:
			draw_item(it, FOUND if it.get("marked", false) else null)
		return
	for it in items:
		var fill = null
		if is_target(it) and found.has(it.id): fill = FOUND
		draw_item(it, fill)


func _draw_results() -> void:
	draw_zones(record.get("per_zone", {}))
	if record.status == "not yet": return
	for it in items:
		if is_target(it):
			if found.has(it.id): draw_item(it, FOUND)
			else: draw_item(it, Color(ITEM, 0.25), CL.ITEM_MM, SAND)
		else:
			draw_item(it, Color(ITEM, 0.25), CL.ITEM_MM, Color(ITEM, 0.8) if touched.has(it.id) else null)
	for p in strays:
		draw_circle(_px(p), 6.0, Color(ITEM, 0.5), true, -1.0, true)
	# The key, under the field.
	var font := get_theme_default_font()
	var y := _px(field().end).y + 80.0
	var x := _px(field().position).x
	draw_circle(Vector2(x + 10, y - 8), 10.0, FOUND, true, -1.0, true)
	draw_string(font, Vector2(x + 30, y), "found", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(ITEM, 0.75))
	draw_arc(Vector2(x + 140, y - 8), 12.0, 0, TAU, 32, SAND, 3.0, true)
	draw_string(font, Vector2(x + 160, y), "missed", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(ITEM, 0.75))
	draw_circle(Vector2(x + 280, y - 8), 6.0, Color(ITEM, 0.5), true, -1.0, true)
	draw_string(font, Vector2(x + 296, y), "touch on nothing", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(ITEM, 0.75))
