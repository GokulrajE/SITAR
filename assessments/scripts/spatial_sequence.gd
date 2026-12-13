extends "res://assessments/scripts/cognitive_task.gd"
## Spatial sequence (task C3): remembering an order of places (Corsi-style).
## Nine round stones over the field, always in the same places (cognitive_logic.gd).
## One try: "Watch the stones" for READY_MS, then the stones light up marigold one at a
## time (LIT_MS each, GAP_MS between); then "Your turn": the patient touches them in the
## same order. A touched stone glows teal briefly; there is no right or wrong signal. The
## try ends when as many stones are touched as were shown, or RESPONSE_WAIT_MS after the
## last touch (then it is incomplete). Touches while the stones light up are not counted
## (early_touches, "Watch first"); touches on no stone are strays.
## Practice: two stones, not scored, done again (at most PRACTICE_MAX) until right.
## Test: start with 2 stones, two tries per length (the fixed sequences), one more stone
## after each length; it stops when both tries at one length are wrong, or after 9.
## Measures: span (the longest length repeated right at least once), correct tries, total
## score (span x correct tries), order errors (places that differ), times.

const READY_MS := 1000.0
const LIT_MS := 1000.0
const GAP_MS := 500.0
const RESPONSE_WAIT_MS := 15000.0
const FLASH_MS := 350.0
const AFTER_MS := 900.0
const PRACTICE_MAX := 3

var stones: Array = []          # mm
var sequence: Array = []        # this try's stones
var response: Array = []
var current := {}               # {"length", "try", "practice"}
var step := ""                  # ready, show, respond, after
var _step_at := 0.0
var _last_touch_at := 0.0
var _first_touch_ms = null
var _early := 0
var _strays := 0
var _flash := {}                # stone -> when touched (ms)
var _sequences := {}


func _kind() -> String:
	return "spatial_sequence"


func _intro_info() -> Dictionary:
	return {"title": "Spatial sequence", "length": "until 2 misses at one length, about 3 minutes",
		"what": "Remembering an order of places. Starts with two stones and adds one each time.",
		"say": "“Watch the stones light up. When they stop, touch them in the same order.”"}


# ---------------------------------------------------------------- the protocol

func _begin_practice() -> void:
	stones = CL.stones(screen_mm())
	_sequences = CL.sequences()
	_start_try({"length": 2, "try": 1, "practice": true})


func _start_try(item: Dictionary) -> void:
	current = item
	sequence = CL.practice_sequence() if item.practice else _sequences[int(item.length)][int(item.try) - 1]
	response = []
	_first_touch_ms = null
	_early = 0
	_strays = 0
	_flash.clear()
	step = "ready"
	_step_at = clock_ms
	say("Watch the stones")


## Which stone is lit now (or -1).
func lit_stone() -> int:
	if step != "show": return -1
	var t := clock_ms - _step_at
	var i := int(t / (LIT_MS + GAP_MS))
	if i >= sequence.size() or fmod(t, LIT_MS + GAP_MS) >= LIT_MS: return -1
	return int(sequence[i])


func _show_ms() -> float:
	return sequence.size() * (LIT_MS + GAP_MS) - GAP_MS


func _tick() -> void:
	match step:
		"ready":
			if clock_ms - _step_at >= READY_MS:
				step = "show"
				_step_at = clock_ms
		"show":
			if clock_ms - _step_at >= _show_ms():
				step = "respond"
				_step_at = clock_ms
				_last_touch_at = clock_ms
				say("Your turn")
		"respond":
			if response.size() >= sequence.size() and clock_ms - _last_touch_at >= FLASH_MS:
				_end_try(true)
			elif clock_ms - _last_touch_at >= RESPONSE_WAIT_MS:
				_end_try(false)
		"after":
			if clock_ms - _step_at >= AFTER_MS: _next()


func _touched(mm: Vector2, info: Dictionary) -> void:
	if step in ["ready", "show"]:
		_early += 1
		say("Watch first")
		return
	if step != "respond" or response.size() >= sequence.size(): return
	var i := -1
	var best := INF
	for k in stones.size():
		var d: float = mm.distance_to(stones[k])
		if d <= CL.STONE_MM * 0.5 + slack_mm() and d < best:
			i = k
			best = d
	if i < 0:
		_strays += 1
		return
	if _first_touch_ms == null: _first_touch_ms = float(info.t) - _step_at
	response.append(i)
	_flash[i] = clock_ms
	_last_touch_at = clock_ms
	_play("mark")


func _end_try(complete: bool) -> void:
	var errors := CL.order_errors(sequence, response)
	var row := {"task": _kind(), "practice": current.practice, "length": current.length, "try": current.try,
		"sequence": " ".join(sequence.map(func(s): return str(int(s) + 1))),
		"response": " ".join(response.map(func(s): return str(int(s) + 1))),
		"correct": errors == 0, "order_errors": errors, "complete": complete,
		"first_touch_ms": snappedf(_first_touch_ms, 0.1) if _first_touch_ms != null else null,
		"response_ms": snappedf(_last_touch_at - _step_at, 0.1) if not response.is_empty() else null,
		"early_touches": _early, "strays": _strays}
	tries.append(row)
	Session.log_trial(row)
	step = "after"
	_step_at = clock_ms
	say("Well done" if not current.practice or row.correct else "Let’s watch again")


func scored() -> Array:
	return tries.filter(func(t): return not t.practice)


func _next() -> void:
	if phase == "practice":
		var done := tries.filter(func(t): return t.practice)
		if done.back().correct or done.size() >= PRACTICE_MAX:
			begin_test()
			_start_try({"length": CL.FIRST_LENGTH, "try": 1, "practice": false})
		else:
			_start_try({"length": 2, "try": 1, "practice": true})
		return
	var s := scored()
	if CL.span_over(s):
		finish("stopped")
		return
	var last: Dictionary = s.back()
	if int(last.try) < CL.TRIES_PER_LENGTH:
		_start_try({"length": last.length, "try": int(last.try) + 1, "practice": false})
	else:
		_start_try({"length": int(last.length) + 1, "try": 1, "practice": false})


func _update_status() -> void:
	if _status == null: return
	_status.text = "%s  ·  %d stones, try %d  ·  prompts %d" % ["Practice" if current.get("practice", true) else "Scored",
		int(current.get("length", 2)), int(current.get("try", 1)), prompts]


# ---------------------------------------------------------------- results

func _make_record(_reason: String) -> Dictionary:
	var s := scored()
	var rec := CL.span_scores(s)
	var times := s.filter(func(t): return t.response_ms != null).map(func(t): return float(t.response_ms) / maxf(1.0, float(t.length)))
	times.sort()
	rec.merge({
		"tries_scored": s.size(),
		"longest_tried": s.map(func(t): return int(t.length)).max() if not s.is_empty() else null,
		"order_errors": s.reduce(func(a, t): return a + int(t.order_errors), 0),
		"incomplete": s.filter(func(t): return not t.complete).size(),
		"early_touches": tries.reduce(func(a, t): return a + int(t.early_touches), 0),
		"ms_per_stone_median": snappedf(times[times.size() / 2], 0.1) if not times.is_empty() else null,
		"practice_tries": tries.size() - s.size(),
		"hand": arm, "touch_mode": touch_mode,
	})
	return rec


func _summary_fields() -> Array:
	return ["span", "correct_tries", "total_score", "tries_scored", "longest_tried", "order_errors",
		"incomplete", "early_touches", "ms_per_stone_median", "practice_tries"]


func _summary_row() -> Dictionary:
	var row := {}
	for f in _summary_fields(): row[f] = record.get(f)
	return row


func _try_fields() -> Array:
	return ["n", "practice", "length", "try", "sequence", "response", "correct", "order_errors", "complete",
		"first_touch_ms", "response_ms", "early_touches", "strays"]


func _result_line() -> String:
	if record.status == "not yet": return "Saved as “not yet”, not as 0."
	return "Span %d  ·  %d tries right of %d  ·  total score %d  ·  %d order errors" % [
		record.span, record.correct_tries, record.tries_scored, record.total_score, record.order_errors]


func _previous_line(prev: Dictionary) -> String:
	if str(prev.get("status", "")) == "not yet": return "not yet"
	return "span %s  ·  total score %s" % [prev.get("span", "–"), prev.get("total_score", "–")]


# ---------------------------------------------------------------- drawing

func _draw_task() -> void:
	var lit := lit_stone()
	var r := _r_px(CL.STONE_MM * 0.5)
	for i in stones.size():
		var c := _px(stones[i])
		draw_circle(c + Vector2(0, 4), r, Color(0, 0, 0, 0.25), true, -1.0, true)
		var colour := ITEM
		if i == lit:
			colour = GOLD
			draw_circle(c, r + 14.0, Color(GOLD, 0.25), true, -1.0, true)
		elif _flash.has(i) and clock_ms - float(_flash[i]) < FLASH_MS:
			colour = FOUND
		draw_circle(c, r, colour, true, -1.0, true)


func _draw_results() -> void:
	var font := get_theme_default_font()
	var view := get_viewport().get_visible_rect().size
	var x := view.x * 0.5 - 420.0
	var y := 330.0 + RESULTS_SHIFT * 0.6
	draw_string(font, Vector2(x, y), "Span", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(ITEM, 0.7))
	draw_string(font, Vector2(x, y + 110), str(record.get("span", 0)) if record.status != "not yet" else "–",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 110, GOLD)
	draw_string(font, Vector2(x, y + 160), "the most stones repeated in order", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(ITEM, 0.6))
	# Each length tried: its two tries, teal = right, sand ring = not right.
	var lx := x + 480.0
	var ly := y - 30.0
	for n in range(CL.FIRST_LENGTH, CL.LAST_LENGTH + 1):
		var at := scored().filter(func(t): return int(t.length) == n)
		if at.is_empty(): continue
		draw_string(font, Vector2(lx, ly + 10), "%d stones" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ITEM)
		for k in at.size():
			var c := Vector2(lx + 170 + k * 50, ly)
			if at[k].correct: draw_circle(c, 15.0, FOUND, true, -1.0, true)
			else: draw_arc(c, 15.0, 0, TAU, 32, SAND, 3.0, true)
		ly += 52.0
