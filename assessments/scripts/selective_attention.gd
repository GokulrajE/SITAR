extends "res://assessments/scripts/visual_search.gd"
## Selective attention (task C2): choosing the right items and ignoring the rest.
## Practice (the rule shown and checked before scoring): one circle and one square in the
## middle. Touching the circle ends the practice; touching the square shows "Only the
## circles" and it is tried again (practice_errors). The therapist may demonstrate and
## count a prompt, or mark "Not yet".
## Test: 12 cream circles and 12 marigold squares over the field, always the same
## (cognitive_logic.gd), two of each in every zone. "Touch only the circles." A touched
## circle turns teal; a touched square shows nothing (no sound of right or wrong).
## Ends as visual search: every circle found, TIME_LIMIT_MS, or the therapist's End.
## Measures: correct (circles found), omissions (circles missed), distractors (squares
## touched, each square once) and their repeats, per zone and side, the centre of
## cancellation, time to the last circle, prompts (counted separately, by the therapist).

const SQUARE := Color("f2a541")


func _kind() -> String:
	return "selective_attention"


func _intro_info() -> Dictionary:
	return {"title": "Selective attention", "length": "12 circles among squares, about 2 minutes",
		"what": "Choosing the right items and ignoring the rest. Show the rule first and check it is understood.",
		"say": "“Touch only the circles, not the squares. Touch each circle once. Tell me when you have finished.”"}


func _layout() -> Array:
	return CL.attention_items(screen_mm())


func _practice_layout() -> Array:
	var c := field().get_center()
	return [{"id": -1, "mm": c + Vector2(-90, 0), "zone": "middle_near", "shape": "circle"},
		{"id": -2, "mm": c + Vector2(90, 0), "zone": "middle_near", "shape": "square"}]


func _say_practice() -> String:
	return "Touch the circle"


func _say_test() -> String:
	return "Touch only the circles"


func _result_line() -> String:
	if record.status == "not yet": return "The rule was not shown to be understood. Saved as “not yet”, not as 0."
	return "%d of %d circles  ·  %d squares touched  ·  left %d, right %d  ·  %s  ·  prompts %d" % [
		record.found, record.targets, record.distractors, record.found_left, record.found_right,
		_secs(record.time_ms), record.prompts]


func _previous_line(prev: Dictionary) -> String:
	if str(prev.get("status", "")) == "not yet": return "not yet"
	return "%s of %s circles  ·  %s squares touched  ·  prompts %s" % [prev.get("found", "–"),
		prev.get("targets", "–"), prev.get("distractors", "–"), prev.get("prompts", "–")]


## Squares are marigold (the circles cream), so the shapes differ in colour too, as in the
## assessment picture.
func draw_item(it: Dictionary, fill = null, size_mm := CL.ITEM_MM, ring = null) -> void:
	if str(it.get("shape", "")) == "square" and fill == null: fill = SQUARE
	elif str(it.get("shape", "")) == "square" and phase == "results": fill = Color(SQUARE, 0.3)
	super(it, fill, size_mm, ring)
