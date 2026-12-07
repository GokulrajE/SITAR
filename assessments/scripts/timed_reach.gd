extends "res://assessments/scripts/reach_map.gd"
## Timed reach assessment (task M2). Fixed protocol, no difficulty changes.
## It shares the reach check's steps and guides (intro, touch mode, check-in, home spot,
## the white circle's ripples and crosshairs, the therapist's gear) and adds its own tries.
##
## Targets: 7 directions x near and far = 14 targets, ONE try each, in a fixed shuffled
## order (timed_reach_logic.gd), after one practice try straight ahead (near). Distances
## come from the reach map once (near 40%, far 80% of the arm-only reach), then from the
## previous timed reach every later time, so the times stay comparable. Without a reach map
## a recorded patient is asked to do the reach check first. The target size:
##   hand    fixed, TARGET_R_HAND_MM (90 mm across); accuracy is not measured with a hand.
##   finger  set ONCE from target accuracy (M3, done first): its size for the games, kept
##           between FINGER_MIN_MM and FINGER_MAX_MM across, then copied from the previous
##           timed reach every later time (like the distances), so the times stay
##           comparable and a drop in time week to week is real progress. A recorded patient
##           without a target accuracy cannot choose finger yet.
##
## One try:
##   home     the white circle waits (rings shrink into it, as in the reach check)
##   ready    held HOLD_MS: the gold ring is full, the crosshair has drawn in, and the circle
##            rests with a still halo. After a fixed but unpredictable wait (800-1600 ms)...
##            Lifting early is a "false start": no sound, no error, the circle calls again.
##   go       the target appears at full brightness in one frame (the cue), with one bright
##            ring flashing outward and a soft blip. It then pulses slowly ("touch me").
##   miss     a first touch outside the target: a soft dot marks it, arrows run from it to the
##            target and the target glows brighter. The target STAYS until it is touched:
##            sliding onto it or lifting and touching it both count. No error sound.
##   hit      the target bursts into gold (a ring and sparks fly out) with the soft chime,
##            then arrows lead back to the white circle. No time is shown to the patient.
##   gave up  no hit within TRY_LIMIT_MS of the cue: the target fades gently ("That's fine").
## Top right: a ring shows how many of the targets are done.
##
## Measures (ms, table mm), per try:
##   reaction_ms   cue -> the finger leaves home (lifted, or slid out of the home circle)
##   movement_ms   leaves home -> first touch on the glass (wherever it lands)
##   hit_ms        cue -> the target is touched (includes any correction after a miss)
##   first_hit     the first touch landed inside the target
##   first_error_mm  first touch to the target's centre
##   extra_touches touches after the first one before the hit
##   false_starts  lifted from home before the cue (the wait starts again)
## The first touch with a finger: curled fingers or knuckles may land with (or just before)
## the fingertip. Every contact that lands within FINGER_GROUP_MS of the first one (and lasts
## GHOST_MS) is gathered; the one farthest forward along the line from home to the target
## is the fingertip and is scored. Its time is the first contact's. The number of contacts
## is saved (first_contacts), so touches with extra fingers can be seen. Three or more
## close together is still a resting hand (invalid).
## Times are stamped when Godot handles the touch, about one frame (16 ms) after the frame
## saw it, the same for every try.
## Validity: no touch within NO_TOUCH_MS -> "no touch"; reaction under MIN_RT_MS -> "too early"
## (a guess, not a reaction); table busy / resting hand as in the reach check; the therapist's
## Invalid. Invalid tries are done again at the end (at most MAX_REPEATS per target).
## A target never touched within TRY_LIMIT_MS is a valid try with end "not reached".
## Saved with Session.save_assessment("timed_reach", ...): one results row, one row per try.
const TR = preload("res://assessments/scripts/timed_reach_logic.gd")

## The target's radius (mm): 50 mm across for a fingertip (practice, without a target
## accuracy), 90 mm for a hand.
const TARGET_R_MM := 25.0
const TARGET_R_HAND_MM := 45.0
## The finger target's size from target accuracy is kept within these (mm across): smaller is
## mostly a precision task, larger is the practice size.
const FINGER_MIN_MM := 30.0
const FINGER_MAX_MM := 50.0
## A finger's first touch: contacts landing within this long of the first one are one touch
## (the fingertip and any curled fingers or knuckles) (ms).
const FINGER_GROUP_MS := 150.0
## Reactions faster than this are guesses, not reactions to the cue (ms).
const MIN_RT_MS := 100.0
## No touch at all this long after the cue: "no touch" (invalid, repeated).
const NO_TOUCH_MS := 10000.0
## Not touched this long after the cue: the try ends as "not reached" (valid).
const TRY_LIMIT_MS := 20000.0
## The cue's flash ring (s), the hit burst (s), the gentle fade of a target not reached (s).
const CUE_FLASH_S := 0.45
const BURST_S := 0.7
const FADE_S := 0.8
## Used when practising without a patient and no reach map (mm, every direction).
const PRACTICE_REACH_MM := 300.0
const MISS_DOT := Color("f2ece1")
## Results: a target faster / about the same / slower than last time (calm: the patient sees
## it too). "About the same": within CHANGE_K of last time, or CHANGE_MIN_MS.
const FASTER := Color("3fa7a3")
const SAME := Color("8c9aa3")
const SLOWER := Color("c99a6b")
const CHANGE_K := 0.10
const CHANGE_MIN_MS := 50.0
## Results: the summary panel on the right (px).
const PANEL_W := 650.0
const DONE_FIELDS := ["targets_done", "not_yet", "rt_median_ms", "mt_median_ms", "hit_median_ms",
	"rt_near_median_ms", "rt_far_median_ms", "mt_near_median_ms", "mt_far_median_ms",
	"hit_side_median_ms", "hit_ahead_median_ms", "hit_across_median_ms", "hit_near_median_ms", "hit_far_median_ms",
	"first_hits", "not_reached", "false_starts", "target_r_mm", "finger_target_r_mm", "size_source", "distance_source",
	"home_x_mm", "home_y_mm", "tries_total", "order", "started", "finished"]
const TR_TRY_FIELDS := ["n", "key", "deg", "band", "dist_mm", "target_x_mm", "target_y_mm", "target_r_mm",
	"practice", "valid", "invalid_reason", "end", "foreperiod_ms", "false_starts", "reaction_ms",
	"movement_ms", "hit_ms", "first_hit", "first_error_mm", "first_x_mm", "first_y_mm", "hit_x_mm",
	"hit_y_mm", "extra_touches", "first_contacts", "slid", "contacts_max"]

## The plan: {"dist": key -> mm or null, "source": text, "home": Vector2 (optional),
## "blocked": text when the test cannot start, "finger_r": the finger target's radius (mm)
## or null (no target accuracy yet), "size_source": text}.
var plan := {}
## The scored targets left in the protocol (keys), and the scored tries started so far.
var _n_try := 0
var _cue_due := -1.0            # when the target will light up (clock_ms)
var _cue_at := -1.0             # when it lit up
var _fore := 0.0
var _false_starts := 0
var _false_at := -10.0          # the last false start (seconds, _anim)
var _offs := {}                 # contacts that came down off home during "go" (index -> t0)
var _settled := {}              # of those, the ones past the ghost / settle time
var _first := {}                # the first touch: {"t", "mm", "err"}
var _extra := 0
var _miss_mm = null             # the latest touch outside the target (for the guide)
var _slid := false
var _end_mm = null              # where the try ended (hit point, or the target)
var _proc_usec := 0
## Contacts of the first touch already lifted (index -> {"t0", "mm"}), still part of it.
var _group_up := {}
## How many contacts made the first touch (0: not gathered, e.g. a slide or a hand).
var _first_n := 0
## Results: the target tapped for its details ("" = none).
var _picked := ""
## Set-up: the therapist can show where the targets will be (hidden at first, so only the
## home spot is on the table).
var _show_targets := false


func _ready() -> void:
	plan = _make_plan()
	if _kind() == "timed_reach": _plan_finger_size(plan)
	super()
	if plan.has("home"): home_mm = plan.home
	_proc_usec = Time.get_ticks_usec()


# ---------------------------------------------------------------- the plan

## Where the 14 targets are: from the previous timed reach (kept the same), else from the
## latest reach map, else (practice only) a default reach. `reset`: the therapist chose to
## set them again from the latest reach map (the previous timed reach is not used).
## "reach" (deg -> mm) is the latest reach map, drawn as a faint outline.
func _make_plan(reset := false) -> Dictionary:
	var out := {"dist": {}, "source": "", "reach": _reach_map_reach()}
	var prev := _previous()
	if not reset and not prev.is_empty() and prev.has("dist_" + _plan_keys()[0]):
		for k in _plan_keys():
			var v := str(prev.get("dist_" + k, ""))
			out.dist[k] = float(v) if v != "" else null
		out.source = _title() + " " + str(prev.get("saved", ""))
		out.home = Vector2(float(prev.get("home_x_mm", 0)), float(prev.get("home_y_mm", 0)))
		return out
	var reach_map := _reach_map()
	if not reach_map.is_empty():
		out.dist = _from_reach(out.reach)
		out.source = ("reset from " if reset else "") + "reach map " + str(reach_map.get("saved", ""))
		out.home = Vector2(float(reach_map.get("home_x_mm", 0)), float(reach_map.get("home_y_mm", 0)))
		return out
	if Session.recording():
		out.blocked = "Do the reach check first: the targets are set from it."
		return out
	var reach := {}
	for deg in Logic.DIRECTIONS: reach[deg] = PRACTICE_REACH_MM
	out.dist = _from_reach(reach)
	out.source = "practice default"
	return out


# Hooks a test built on this one (target accuracy) changes.

## The name, as saved ("timed_reach") and as read ("timed reach").
func _kind() -> String:
	return "timed_reach"


func _title() -> String:
	return "timed reach"


## The target keys, and their distances from a reach map.
func _plan_keys() -> Array:
	return TR.keys()


func _from_reach(reach: Dictionary) -> Dictionary:
	return TR.from_reach(reach)


## The radius used to keep the targets on the screen.
func _fit_r() -> float:
	return target_r()


## The wait on home before the target lights up (ms).
func _wait_ms() -> float:
	return TR.foreperiod(_n_try)


func _reach_map() -> Dictionary:
	return Patients.last_assessment(Session.patient_code(), "reach_map") if Session.recording() else {}


## The latest reach map's reach per direction (deg -> mm; arm-only where there is one), or {}.
func _reach_map_reach() -> Dictionary:
	var reach_map := _reach_map()
	if reach_map.is_empty(): return {}
	var reach := {}
	for deg in Logic.DIRECTIONS:
		var k := str(int(deg))
		var v := str(reach_map.get("arm_only_" + k, ""))
		if v == "": v = str(reach_map.get("reach_" + k, ""))
		reach[deg] = float(v) if v != "" else 0.0
	return reach


## Therapist: set the targets again from the latest reach check (e.g. after the reach grew a
## lot). The first tap asks, the second resets. From then on the new targets are kept.
var _reset_armed := false

func reset_targets() -> void:
	if not _reset_armed:
		_reset_armed = true
		_build_intro()
		return
	_reset_armed = false
	plan = _make_plan(true)
	if _kind() == "timed_reach": _plan_finger_size(plan, true)
	if plan.has("home"): home_mm = plan.home
	Session.log_event("timed_reach_targets_reset", {"source": plan.source, "size_source": plan.get("size_source", "")})
	_build_intro()


func target_r() -> float:
	if _hand(): return TARGET_R_HAND_MM
	var r = plan.get("finger_r")
	return float(r) if r != null else TARGET_R_MM


## The finger target's size: from the previous timed reach (kept the same), else from the
## latest target accuracy, else (practice only) TARGET_R_MM. `reset`: from the latest target
## accuracy again. A recorded patient with neither: finger_r is null (finger not offered).
func _plan_finger_size(p: Dictionary, reset := false) -> void:
	var prev := _previous()
	var kept := str(prev.get("finger_target_r_mm", ""))
	if not reset and kept != "":
		p.finger_r = float(kept)
		p.size_source = "kept " + str(prev.get("saved", ""))
		return
	var acc := Patients.last_assessment(Session.patient_code(), "target_accuracy") if Session.recording() else {}
	var size := str(acc.get("game_size_mm", ""))
	if size != "":
		p.finger_r = finger_r_from(float(size))
		p.size_source = "target accuracy " + str(acc.get("saved", ""))
	elif Session.recording():
		p.finger_r = null
		p.size_source = ""
	else:
		p.finger_r = TARGET_R_MM
		p.size_source = "practice default"


## The finger target's radius (mm) from target accuracy's size for the games (mm across).
static func finger_r_from(game_size_mm: float) -> float:
	return clampf(game_size_mm, FINGER_MIN_MM, FINGER_MAX_MM) / 2.0


func _mode_blocked(mode: String) -> String:
	if mode == "finger" and plan.has("finger_r") and plan.finger_r == null:
		return "Do target accuracy first: the finger target's size is set from it."
	return ""


## A target's distance on this screen from this home spot (mm), or null ("not yet").
func dist_of(k: String):
	var deg := TR.deg_of(k)
	return TR.fit(plan.dist.get(k), Logic.room(home_mm, deg, screen_mm()), _fit_r())


func target_mm(k: String) -> Vector2:
	var d = dist_of(k)
	return home_mm + Logic.direction(TR.deg_of(k)) * (float(d) if d != null else 0.0)


## The targets that can be tested.
func tested_keys() -> Array:
	return _plan_keys().filter(func(k): return dist_of(k) != null)


# ---------------------------------------------------------------- intro and set-up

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
	var info := _intro_info()
	words.add_child(UiKit.label(info.title, 46))
	var who := Session.patient_code() if Session.recording() else "practice, not saved"
	words.add_child(UiKit.label("%s  ·  %s arm  ·  %s" % [who, arm, info.length], 24, UiKit.MUTED))
	head.add_child(words)
	col.add_child(head)
	var steps := [
		[UiKit.PATIENT, "Seat the patient", "Same chair and distance as in the reach check, trunk strap on, forearm on the rest."],
		[UiKit.REACH, "Check the home spot", info.get("home", "It starts where it was last time. The targets are set from the reach check and stay the same every week.")],
		[UiKit.CHECK_IN, "Say to the patient", info.say],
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
	var row := _row(16)
	var next := UiKit.primary(UiKit.button("Next: touch mode", _build_touch_mode, 340, 84))
	if plan.has("blocked"):
		next.disabled = true
		col.add_child(UiKit.label(plan.blocked, 26, UiKit.ACCENT))
	else:
		col.add_child(UiKit.label("Targets set from: " + _source_text(), 22, UiKit.MUTED))
		if plan.has("finger_r"): col.add_child(UiKit.label(_finger_size_text(), 22, UiKit.MUTED))
	row.add_child(next)
	if _boards_text() != "" and plan.get("blocked", "") == _boards_text(): row.add_child(UiKit.primary(UiKit.button("Record the boards", record_boards, 380, 84)))
	# Only when the targets are kept from an earlier timed reach and a reach check exists.
	if str(plan.source).begins_with(_title()) and not plan.reach.is_empty():
		row.add_child(UiKit.button("Tap again to reset" if _reset_armed else ("Reset from latest reach check and accuracy" if _kind() == "timed_reach" else "Reset targets from latest reach check"),
			reset_targets, 520, 84, 24))
	col.add_child(row)
	_prompt.text = ""
	queue_redraw()


## The intro's title, length and what to say to the patient.
func _intro_info() -> Dictionary:
	return {"title": "Timed reach", "length": "14 targets, about 4 minutes",
		"say": "“Keep your finger (or hand) on the white circle. When a circle lights up, touch it as quickly as you can. If you miss, slide onto it.”"}


## "the timed reach of 6 Dec 2026" etc.
func _source_text() -> String:
	var src := str(plan.source)
	var stamp := src.get_slice(" ", src.get_slice_count(" ") - 2) if src.get_slice_count(" ") >= 2 else ""
	var when := " of " + _date(stamp) if stamp.length() == 10 else ""
	if src.begins_with(_title()): return "the " + _title() + when + " (kept the same every week)"
	if src.begins_with("reset from"): return "the reach check" + when + " (reset; kept from now on)"
	if src.begins_with("reach map"): return "the reach check" + when + " (" + _share_text() + ")"
	return "a practice reach of %d mm" % int(PRACTICE_REACH_MM)


func _share_text() -> String:
	return "near 40%, far 80%"


## "Finger target 30 mm across, from the target accuracy of 6 Dec 2026 (kept the same)" etc.
func _finger_size_text() -> String:
	if plan.get("finger_r") == null:
		return "Finger target: do target accuracy first (a hand target is %d mm)." % int(TARGET_R_HAND_MM * 2.0)
	var src := str(plan.get("size_source", ""))
	var found := RegEx.create_from_string("[0-9]{4}-[0-9]{2}-[0-9]{2}").search(src)
	var when := " of " + _date(found.get_string()) if found else ""
	var text := "Finger target %d mm across" % int(float(plan.finger_r) * 2.0)
	if src.begins_with("kept"): text += ", kept from the timed reach" + when
	elif src.begins_with("target accuracy"): text += ", from the target accuracy" + when
	else: text += " (practice)"
	return text + "  ·  hand target %d mm" % int(TARGET_R_HAND_MM * 2.0)


func _date(day: String) -> String:
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var parts := day.split("-")
	if parts.size() != 3: return day
	return "%d %s %s" % [parts[2].to_int(), months[clampi(parts[1].to_int() - 1, 0, 11)], parts[0]]


func _build_setup() -> void:
	_clear_panel()
	phase = "setup"
	var card := UiKit.card(Vector2(820, 0), Color(UiKit.SURFACE, 0.9), 22)
	card.position = Vector2(30, 24)
	_panel.add_child(card)
	UiKit.appear(card)
	var col := _col(12)
	card.add_child(col)
	var head := _row(16)
	head.add_child(UiKit.icon(UiKit.REACH, 64))
	head.add_child(UiKit.label("Check the home spot", 34))
	col.add_child(head)
	col.add_child(UiKit.label("It is where it was last time. Move it only if the patient sits differently." +
		(" The faint circles are the targets." if _show_targets else ""), 22, UiKit.MUTED, 760))
	var row := _row(14)
	row.add_child(UiKit.primary(UiKit.button("Start", start, 240, 80)))
	row.add_child(UiKit.button("‹  back", _build_check_in, 200, 80))
	row.add_child(UiKit.button("Hide targets" if _show_targets else "Show targets", toggle_targets, 240, 80, 24))
	col.add_child(row)
	_prompt.text = ""
	queue_redraw()


## Set-up: show or hide the faint targets and the reach outline (therapist only).
func toggle_targets() -> void:
	_show_targets = not _show_targets
	_build_setup()


## Begins the protocol: one practice try (straight ahead, near), then every testable
## target once, in the fixed order.
func start() -> void:
	var order := TR.order(tested_keys())
	queue = [{"key": TR.key(90.0, "near"), "practice": true}]
	if dist_of(queue[0].key) == null and not order.is_empty(): queue[0].key = order[0]
	for k in order: queue.append({"key": k, "practice": false})
	tries.clear()
	_repeats.clear()
	_n_try = 0
	_started_at = Store.now_iso()
	Session.log_event("assessment_start", {"kind": "timed_reach", "home_mm": [home_mm.x, home_mm.y],
		"touch_mode": touch_mode, "arm": arm, "order": order, "source": plan.source})
	_clear_panel()
	_build_tools()
	_next()


## The gear's tools: Invalid (the last try), Skip (this target), End.
func _build_tools() -> void:
	_gear = _icon_button(0, "", toggle_tools, Vector2(GEAR_SIZE, GEAR_SIZE))
	_gear.position = GEAR_AT
	_panel.add_child(_gear)
	var items := [[3, "Invalid", mark_last_invalid], [4, "Skip", skip_direction], [5, "End", finish]]
	_tools.clear()
	for item in items:
		var b := _icon_button(item[0], item[1], item[2], TOOL_SIZE)
		_label_outside(b, _tools.size(), items.size())
		b.visible = false
		b.pivot_offset = TOOL_SIZE * 0.5
		_panel.add_child(b)
		_tools.append(b)
	_status = UiKit.label("", 20, UiKit.INK, 420)
	_status.position = Vector2(GEAR_AT.x, GEAR_AT.y + GEAR_SIZE * 0.5 + FAN_RADIUS + TOOL_SIZE.y * 0.5 + 50.0)
	_status.visible = false
	_panel.add_child(_status)
	_tools_open = false


func _next() -> void:
	super()
	if phase == "home" and not current.has("deg"):
		current.deg = TR.deg_of(current.key)       # the reach check's guides read current.deg


func _reset_try() -> void:
	super()
	_cue_due = -1.0
	_cue_at = -1.0
	_false_starts = 0
	_offs.clear()
	_settled.clear()
	_group_up.clear()
	_first_n = 0
	_first = {}
	_extra = 0
	_miss_mm = null
	_slid = false


# ---------------------------------------------------------------- input

## Input time with the part of the frame since _process (ms), at most one frame's worth.
func _stamp() -> float:
	return clock_ms + clampf((Time.get_ticks_usec() - _proc_usec) / 1000.0, 0.0, 20.0)


func _contact_down(index: int, mm: Vector2) -> void:
	var now := _stamp()
	_contacts[index] = {"mm": mm, "t0": now}
	if _contacts.size() >= BUSY: _flags.busy = true
	var on_home := mm.distance_to(home_mm) <= home_r()
	if phase == "pause" and on_home and not queue.is_empty(): _next()
	if phase == "home" and _tracked < 0 and on_home:
		_tracked = index
		_home_since = now
	elif phase == "go" and not on_home:
		if not _hand() and _cluster(): _flags.resting_hand = true
		_offs[index] = now


func _contact_move(index: int, mm: Vector2) -> void:
	if not _contacts.has(index): return
	var now := _stamp()
	_contacts[index].mm = mm
	var near_home := mm.distance_to(home_mm) <= home_r()
	if phase == "pause" and near_home and not queue.is_empty(): _next()
	match phase:
		"home":
			if _tracked < 0 and near_home:
				_tracked = index
				_home_since = now
			elif index == _tracked and not near_home:
				_tracked = -1
				_home_since = -1.0
		"ready":
			if index == _tracked and not near_home: _false_start()
		"go":
			if index == _tracked and _left_at < 0.0 and not near_home:
				# Slid off home: it is on its way, and counts as touching the glass.
				_left_at = now
				_slid = true
				_offs[index] = now
				_settled[index] = true
			if _settled.has(index): _check_on_target(index, now)


func _contact_up(index: int, mm: Vector2) -> void:
	if not _contacts.has(index): return
	var now := _stamp()
	_contacts.erase(index)
	match phase:
		"home":
			if index == _tracked:
				_tracked = -1
				_home_since = -1.0
		"ready":
			if index == _tracked: _false_start()
		"go":
			if index == _tracked and _left_at < 0.0: _left_at = now
			if _offs.has(index) and not _settled.has(index) and now - float(_offs[index]) >= _settle_ms():
				if _grouping():
					_group_up[index] = {"t0": float(_offs[index]), "mm": mm}   # still part of the first touch
				else:
					_settle(index, mm)  # a quick tap: it was long enough to count
			_offs.erase(index)
			_settled.erase(index)


## Lifted (or slid off) home before the target lit up: the wait starts again. Not an error.
func _false_start() -> void:
	_false_starts += 1
	_false_at = _anim
	_tracked = -1
	_home_since = -1.0
	_cue_due = -1.0
	phase = "home"
	Session.log_event("false_start", {"key": current.key})


## A contact must stay down this long to be a touch (ghosts are shorter). A hand needs a
## little longer, so all its contacts have landed before its centre is judged.
func _settle_ms() -> float:
	return HAND_SETTLE_MS if _hand() else GHOST_MS


## Where a touch is: a finger's own point; a hand's centre (every contact off home).
func _touch_point(index: int, fallback: Vector2) -> Vector2:
	if not _hand(): return _contacts[index].mm if _contacts.has(index) else fallback
	var c := Vector2.ZERO
	var n := 0
	for i in _offs:
		if _contacts.has(i):
			c += _contacts[i].mm
			n += 1
	return c / n if n > 0 else fallback


## A finger's first touch is still being gathered (see FINGER_GROUP_MS).
func _grouping() -> bool:
	return not _hand() and _first.is_empty() and _settled.is_empty()


## The first touch with a finger: once FINGER_GROUP_MS has passed since the first contact
## (and every contact in that time has lasted GHOST_MS), the forward-most one is scored.
func _update_group() -> void:
	var t0 := INF
	for i in _offs:
		if _contacts.has(i) and not _settled.has(i): t0 = minf(t0, float(_offs[i]))
	for i in _group_up: t0 = minf(t0, float(_group_up[i].t0))
	if t0 == INF or clock_ms - t0 < FINGER_GROUP_MS: return
	var group := {}                     # index -> point
	for i in _offs:
		if not _contacts.has(i) or _settled.has(i) or float(_offs[i]) > t0 + FINGER_GROUP_MS: continue
		if clock_ms - float(_offs[i]) < GHOST_MS: return    # not judged yet: wait for it
		group[i] = _contacts[i].mm
	for i in _group_up:
		if float(_group_up[i].t0) <= t0 + FINGER_GROUP_MS: group[i] = _group_up[i].mm
	if group.is_empty(): return
	var target := target_mm(current.key)
	var tip := fingertip(group.values(), home_mm, target)
	var chosen: int = group.keys()[group.values().find(tip)]
	for i in group:
		if _contacts.has(i): _settled[i] = true
	_group_up.clear()
	_first_n = group.size()
	_landed(chosen, t0, tip, tip.distance_to(target))


## Of the contacts of one touch, the fingertip: the one farthest forward along the line
## from home to the target (curled fingers and knuckles trail behind it).
static func fingertip(points: Array, from: Vector2, to: Vector2) -> Vector2:
	var dir := (to - from).normalized()
	var best: Vector2 = points[0]
	for p in points:
		if (p - from).dot(dir) > (best - from).dot(dir): best = p
	return best


## A touch has settled: its landing time is when it came down.
func _settle(index: int, mm: Vector2) -> void:
	_settled[index] = true
	var t := float(_offs[index])
	var p := _touch_point(index, mm)
	_landed(index, t, p, p.distance_to(target_mm(current.key)))


## A touch has landed at `p` (time `t`, `err` mm from the target's centre). Timed reach:
## a hit ends the try; a miss is guided, and the target waits.
func _landed(_index: int, t: float, p: Vector2, err: float) -> void:
	if _first.is_empty():
		_first = {"t": t, "mm": p, "err": err}
	elif _hand() and _settled.size() > 1:
		pass                          # another finger of the same hand
	else:
		_extra += 1
	if err <= target_r(): _hit(t, p)
	else: _miss_mm = p


func _check_on_target(index: int, now: float) -> void:
	var p := _touch_point(index, Vector2.ZERO)
	if p.distance_to(target_mm(current.key)) <= target_r():
		if _first.is_empty(): _first = {"t": now, "mm": p, "err": p.distance_to(target_mm(current.key))}
		_hit(now, p)
	else:
		_miss_mm = p


func _hit(t: float, p: Vector2) -> void:
	if phase != "go": return
	_end_mm = p
	_end_try("hit", t)


# ---------------------------------------------------------------- the clock

func _process(delta: float) -> void:
	clock_ms += delta * 1000.0
	_proc_usec = Time.get_ticks_usec()
	_anim += delta
	_update_locks()
	_update_prompt()
	match phase:
		"home":
			if _tracked >= 0 and _home_since >= 0.0 and clock_ms - _home_since >= HOLD_MS:
				phase = "ready"
				_fore = _wait_ms()
				_cue_due = clock_ms + _fore
		"ready":
			if clock_ms >= _cue_due:
				phase = "go"
				_cue_at = clock_ms
				_lit_at = clock_ms
				if not current.practice: _n_try += 1
				_play("home")
				Session.log_event("cue", {"key": current.key, "practice": current.practice, "foreperiod_ms": _fore})
		"go":
			if _grouping(): _update_group()
			else:
				for i in _offs.keys():
					if not _settled.has(i) and _contacts.has(i) and clock_ms - float(_offs[i]) >= _settle_ms():
						_settle(i, _contacts[i].mm)
						if phase != "go": break
			if phase == "go":
				var since := clock_ms - _cue_at
				if _first.is_empty() and _settled.is_empty() and since > NO_TOUCH_MS: _end_try("no touch", clock_ms)
				elif since > TRY_LIMIT_MS: _end_try("not reached", clock_ms)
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


# ---------------------------------------------------------------- tries

func _end_try(reason: String, t_end: float = -1.0) -> void:
	var k: String = current.key
	var target := target_mm(k)
	var reaction = snappedf(_left_at - _cue_at, 0.1) if _left_at >= 0.0 else null
	var invalid := ""
	if reason == "no touch": invalid = "no touch"
	elif reaction != null and reaction < MIN_RT_MS: invalid = "too early"
	elif _flags.get("busy", false): invalid = "table busy"
	elif _flags.get("resting_hand", false): invalid = "resting hand"
	var hit := reason == "hit"
	if not hit: _end_mm = _miss_mm if _miss_mm != null else target
	var first_mm: Vector2 = _first.get("mm", Vector2.ZERO)
	var end_mm: Vector2 = _end_mm
	var t := {
		"task": "timed_reach", "key": k, "deg": TR.deg_of(k), "band": TR.band_of(k),
		"dist_mm": dist_of(k), "target_x_mm": snappedf(target.x, 0.1), "target_y_mm": snappedf(target.y, 0.1),
		"target_r_mm": target_r(), "practice": current.practice, "valid": invalid == "",
		"invalid_reason": invalid, "end": reason, "touch_mode": touch_mode, "arm": arm,
		"foreperiod_ms": _fore, "false_starts": _false_starts,
		"reaction_ms": reaction,
		"movement_ms": snappedf(float(_first.t) - _left_at, 0.1) if not _first.is_empty() and _left_at >= 0.0 else null,
		"hit_ms": snappedf(t_end - _cue_at, 0.1) if hit else null,
		"first_hit": not _first.is_empty() and float(_first.err) <= target_r(),
		"first_error_mm": snappedf(float(_first.err), 0.1) if not _first.is_empty() else null,
		"first_x_mm": snappedf(first_mm.x, 0.1) if not _first.is_empty() else null,
		"first_y_mm": snappedf(first_mm.y, 0.1) if not _first.is_empty() else null,
		"hit_x_mm": snappedf(end_mm.x, 0.1) if hit else null,
		"hit_y_mm": snappedf(end_mm.y, 0.1) if hit else null,
		"far_mm": [snappedf(end_mm.x, 0.1), snappedf(end_mm.y, 0.1)],
		"extra_touches": _extra, "first_contacts": maxi(_first_n, 1) if not _first.is_empty() else null,
		"slid": _slid, "contacts_max": _contacts.size(),
		"try": 1,
	}
	tries.append(t)
	Session.log_trial(t)
	if not current.practice and invalid != "":
		var used: int = _repeats.get(k, 0)
		if used < MAX_REPEATS:
			_repeats[k] = used + 1
			queue.push_back({"key": k, "practice": false})
	phase = "pause"
	_pause_until = clock_ms + PAUSE_MS
	_reward_at = _anim
	if hit: _play("good")
	_reset_try()
	_update_status()


## One short sentence for the patient, at the top of the screen (away from the hand).
func _update_prompt() -> void:
	if _prompt == null: return
	var text := ""
	match phase:
		"home":
			if _anim - _false_at < 3.0: text = "Wait for the circle to light up"
			elif _tracked >= 0: text = "Hold still…"
			elif _off_home_point() != null: text = "Move your %s to the white circle" % _body_part()
			else: text = "Put your %s on the white circle" % _body_part()
		"ready":
			text = "Get ready…"
		"go":
			if _first.is_empty() and _settled.is_empty(): text = "Touch the circle!"
			else: text = "Slide onto the circle"
		"last_check", "closing":
			text = "Well done  ·  rest for a moment"
		"pause":
			var last: Dictionary = tries.back() if not tries.is_empty() else {}
			if not last.get("valid", false): text = "Let’s try that one again later  ·  back to the white circle"
			elif last.get("end", "") != "hit": text = "That’s fine  ·  back to the white circle"
			else: text = "Well done  ·  back to the white circle"
	if text != _prompt.text:
		_prompt.text = text
		_prompt.reset_size()
	_prompt.visible = text != ""
	var width := get_viewport().get_visible_rect().size.x
	_prompt.position = Vector2((width - _prompt.size.x) * 0.5, 28.0)


func _target_text(k: String) -> String:
	return "%s° %s" % [_deg_text(TR.deg_of(k)), TR.band_of(k)]


## Therapist: the last try did not count (e.g. the patient was distracted). That target is
## done once more, right away.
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
			_repeats[t.key] = int(_repeats.get(t.key, 0)) + 1
			queue.push_front({"key": t.key, "practice": false})
			_show_notice("Try removed  ·  %s will be done again" % _target_text(t.key), "removed", t.far_mm)
			_update_status()
			return true
	_show_notice("No try to remove", "plain", [])
	_update_status()
	return false


func mark_last_leaned() -> void:
	pass                              # not part of timed reach


## After the last target: a small card for the therapist (Redo or Results); without an
## answer the results come after LAST_WAIT_S.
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
	col.add_child(UiKit.label("Last target  ·  %s  ·  %s" % [_target_text(t.key), _times_text(t)], 32))
	col.add_child(UiKit.label("Was it right? Do it again, or see the results.", 22, UiKit.MUTED, 760))
	var row := _row(14)
	row.add_child(UiKit.button("Redo", last_redo, 200, 80, 26))
	row.add_child(UiKit.primary(UiKit.button("Results", finish, 240, 80, 26)))
	col.add_child(row)
	_last_count = UiKit.label("Results in %d s" % int(LAST_WAIT_S), 20, UiKit.MUTED)
	col.add_child(_last_count)


## "0.41 + 0.62 s": start (reaction) + move (movement), or what happened instead.
func _times_text(t: Dictionary) -> String:
	if t.get("reaction_ms") == null or t.get("movement_ms") == null: return str(t.get("end", ""))
	return "%.2f + %.2f s" % [float(t.reaction_ms) / 1000.0, float(t.movement_ms) / 1000.0]


## Therapist: this target cannot be done now; it is marked "not yet".
func skip_direction() -> void:
	if current.is_empty() or phase in ["last_check", "closing", "results"]: return
	var k: String = current.key
	queue = queue.filter(func(q): return q.key != k)
	Session.log_event("target_skipped", {"key": k})
	_next()


func _done_count() -> int:
	var keys := {}
	for t in tries:
		if not t.practice and t.valid: keys[t.key] = true
	return keys.size()


func _update_status() -> void:
	if _status == null: return
	if current.is_empty():
		_status.text = ""
		return
	_status.text = "%s  ·  %s\ntargets done %d of %d" % [
		"Practice try" if current.practice else "Scored", _target_text(current.key), _done_count(), tested_keys().size()]


# ---------------------------------------------------------------- results

func finish() -> void:
	if phase == "results": return
	_close_last_card()
	phase = "results"
	queue.clear()
	var targets := []
	for k in TR.keys():
		var mine := tries.filter(func(x): return x.key == k and not x.practice and x.valid)
		var t: Dictionary = mine.back() if not mine.is_empty() else {}
		var at := target_mm(k)
		targets.append({"key": k, "deg": TR.deg_of(k), "band": TR.band_of(k), "dist_mm": dist_of(k),
			"x_mm": at.x, "y_mm": at.y, "status": "done" if not t.is_empty() else "not yet",
			"end": t.get("end", ""), "reaction_ms": t.get("reaction_ms"), "movement_ms": t.get("movement_ms"),
			"hit_ms": t.get("hit_ms"), "first_hit": t.get("first_hit", false),
			"first_error_mm": t.get("first_error_mm"), "slid": t.get("slid", false),
			"extra_touches": t.get("extra_touches", 0), "side": side_of(TR.deg_of(k), arm),
			"first_mm": [t.first_x_mm, t.first_y_mm] if not t.is_empty() and t.first_x_mm != null else []})
	var prev := _previous()
	for t in targets:
		var before := str(prev.get("hit_" + t.key, ""))
		t.prev_hit_ms = float(before) if before != "" else null
		t.change = change_of(t.hit_ms if t.end == "hit" else null, t.prev_hit_ms)
	var done := targets.filter(func(x): return x.status == "done")
	var hits := func(f: Callable): return TR.median(done.filter(f).filter(func(x): return x.end == "hit").map(func(x): return x.hit_ms))
	var band := func(b: String, field: String): return TR.median(done.filter(func(x): return x.band == b).map(func(x): return x[field]))
	record = {
		"arm": arm, "touch_mode": touch_mode, "targets": targets,
		"home_mm": [snappedf(home_mm.x, 0.1), snappedf(home_mm.y, 0.1)],
		"rt_median_ms": TR.median(done.map(func(x): return x.reaction_ms)),
		"mt_median_ms": TR.median(done.map(func(x): return x.movement_ms)),
		"hit_median_ms": TR.median(done.map(func(x): return x.hit_ms)),
		"hit_side_median_ms": hits.call(func(x): return x.side == "side"),
		"hit_ahead_median_ms": hits.call(func(x): return x.side == "ahead"),
		"hit_across_median_ms": hits.call(func(x): return x.side == "across"),
		"hit_near_median_ms": hits.call(func(x): return x.band == "near"),
		"hit_far_median_ms": hits.call(func(x): return x.band == "far"),
		"rt_near_median_ms": band.call("near", "reaction_ms"), "rt_far_median_ms": band.call("far", "reaction_ms"),
		"mt_near_median_ms": band.call("near", "movement_ms"), "mt_far_median_ms": band.call("far", "movement_ms"),
		"first_hits": done.filter(func(x): return x.first_hit).size(),
		"not_reached": done.filter(func(x): return x.end == "not reached").size(),
		"false_starts": tries.reduce(func(s, x): return s + int(x.false_starts), 0),
		"not_yet": targets.filter(func(x): return x.status == "not yet").map(func(x): return x.key),
		"started": _started_at, "finished": Store.now_iso(),
		"protocol": {"near_k": TR.NEAR_K, "far_k": TR.FAR_K, "target_r_mm": target_r(), "hold_ms": HOLD_MS,
			"foreperiod_ms": [TR.FORE_MIN_MS, TR.FORE_MAX_MS], "source": plan.source},
	}
	record["previous"] = prev
	_picked = ""
	_saved = false
	_discard_armed = false
	_play("done")
	Session.log_event("assessment_done", {"kind": "timed_reach"})
	_show_results(true)
	queue_redraw()


func save_results() -> void:
	if _saved: return
	var fields: Array = DONE_FIELDS.duplicate()
	for k in TR.keys(): fields.append_array(["dist_" + k, "rt_" + k, "mt_" + k, "hit_" + k, "first_hit_" + k])
	saved_path = Session.save_assessment("timed_reach", _summary_row(), fields, _try_rows(), TR_TRY_FIELDS)
	_saved = true
	_show_results()


func discard_results() -> void:
	if not _discard_armed:
		_discard_armed = true
		_show_results()
		return
	Session.log_event("assessment_discarded", {"kind": _kind()})
	_leave()


## The results: the bar along the bottom (the gold tick, "Timed reach done", the median time
## to touch and last time's, Save / Don't save), the panel on the right (the times by side
## and distance, today and last time; the legend, or the tapped target's details) and the
## map on the left (_draw_timed_results).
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
	words.add_child(UiKit.label("Saved" if _saved else "Timed reach done", 34, UiKit.TEAL if _saved else UiKit.INK))
	var prev: Dictionary = record.get("previous", {})
	var line := "Time to touch (median)  %s" % _secs(record.hit_median_ms)
	if not prev.is_empty():
		line += "   ·   last time (%s)  %s" % [_date(str(prev.get("saved", "")).substr(0, 10)), _secs(prev.get("hit_median_ms", ""))]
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
	holder.add_child(_results_panel(arrive))
	queue_redraw()


## The panel on the right: time to touch by side and distance (today, last time, the
## change), start / move / first touches, then the tapped target's details or the legend.
func _results_panel(arrive: bool) -> Control:
	var view := get_viewport().get_visible_rect().size
	var card := UiKit.card(Vector2(PANEL_W, 0), Color(UiKit.SURFACE, 0.88), 24)
	card.position = Vector2(view.x - PANEL_W - BAR_MARGIN, BAR_MARGIN)
	card.custom_minimum_size.y = view.y - BAR_H - BAR_MARGIN * 3.0
	UiKit.appear(card, 0.3 if arrive else 0.0)
	var col := _col(10)
	card.add_child(col)
	var prev: Dictionary = record.get("previous", {})
	col.add_child(UiKit.label("Time to touch", 32))
	col.add_child(UiKit.label("median, seconds  ·  %s arm" % str(record.arm).capitalize(), 20, UiKit.MUTED))
	var grid := GridContainer.new()
	grid.columns = 4 if not prev.is_empty() else 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	var head := ["", "Today"]
	if not prev.is_empty(): head.append_array(["Last time", ""])
	for h in head: grid.add_child(UiKit.label(h, 20, UiKit.MUTED))
	var rows := [["All targets", "hit_median_ms"], ["%s side" % str(record.arm).capitalize(), "hit_side_median_ms"],
		["Straight ahead", "hit_ahead_median_ms"], ["Across the body", "hit_across_median_ms"],
		["Near", "hit_near_median_ms"], ["Far", "hit_far_median_ms"]]
	for r in rows:
		grid.add_child(UiKit.label(r[0], 24))
		grid.add_child(UiKit.label(_secs(record[r[1]]), 24))
		if prev.is_empty(): continue
		var before := str(prev.get(r[1], ""))
		grid.add_child(UiKit.label(_secs(before), 24, UiKit.MUTED))
		var change := change_of(record[r[1]], float(before) if before != "" else null)
		grid.add_child(UiKit.label(_change_text(change), 22, _change_colour(change)))
	var done: int = record.targets.filter(func(x): return x.status == "done").size()
	col.add_child(UiKit.label("Start %s  ·  move %s  ·  first touch on target %d of %d" % [
		_secs(record.rt_median_ms), _secs(record.mt_median_ms), record.first_hits, done], 20, UiKit.MUTED, PANEL_W - 48.0))
	var rule := ColorRect.new()
	rule.color = Color(UiKit.INK, 0.12)
	rule.custom_minimum_size = Vector2(PANEL_W - 48.0, 2)
	col.add_child(rule)
	var picked: Array = record.targets.filter(func(x): return x.key == _picked)
	if not picked.is_empty(): _target_details(col, picked[0])
	else: _results_legend(col, not prev.is_empty())
	return card


## The tapped target: where it is, its times, today and last time, and its first touch.
func _target_details(col: VBoxContainer, t: Dictionary) -> void:
	var where := {"side": "%s side" % str(record.arm).capitalize(), "ahead": "straight ahead", "across": "across the body"}
	col.add_child(UiKit.label("%s°  %s  ·  %s" % [_deg_text(t.deg), t.band, where[t.side]], 28, GOLD))
	if t.status != "done":
		col.add_child(UiKit.label("Not tested: too close to home or off the screen.", 22, UiKit.MUTED, PANEL_W - 48.0))
		return
	if t.end == "not reached":
		col.add_child(UiKit.label("Not reached within %d s." % int(TRY_LIMIT_MS / 1000.0), 24))
	else:
		var text := "Time to touch  %s" % _secs(t.hit_ms)
		if t.prev_hit_ms != null: text += "   (last time %s)" % _secs(t.prev_hit_ms)
		col.add_child(UiKit.label(text, 24))
		if t.change != "": col.add_child(UiKit.label(_change_text(t.change, true), 22, _change_colour(t.change)))
	col.add_child(UiKit.label("Start %s  ·  move %s" % [_secs(t.reaction_ms), _secs(t.movement_ms)], 22, UiKit.MUTED))
	if t.first_hit:
		col.add_child(UiKit.label("First touch on the target (%d mm from its centre)." % roundi(float(t.first_error_mm)), 22, UiKit.MUTED, PANEL_W - 48.0))
	elif t.first_error_mm != null:
		var then := "slid onto it" if t.slid else "touched it again"
		if t.end == "not reached": then = "did not reach it"
		col.add_child(UiKit.label("First touch missed by %d mm (the small dot), then %s." % [roundi(float(t.first_error_mm)), then], 22, UiKit.MUTED, PANEL_W - 48.0))
	col.add_child(UiKit.label("Tap it again to close.", 20, UiKit.MUTED))


## What the circles mean.
func _results_legend(col: VBoxContainer, compared: bool) -> void:
	if compared:
		for item in [[FASTER, "Faster than last time"], [SAME, "About the same"], [SLOWER, "Slower than last time"]]:
			col.add_child(UiKit.label("●  " + item[1], 22, item[0]))
	else:
		col.add_child(UiKit.label("The first time: next time each circle shows if it got faster.", 22, UiKit.MUTED, PANEL_W - 48.0))
	col.add_child(UiKit.label("–  not reached        ◌  not tested", 22, UiKit.MUTED))
	col.add_child(UiKit.label("·  the small dot: where a missed first touch landed", 22, UiKit.MUTED, PANEL_W - 48.0))
	col.add_child(UiKit.label("Tap a circle to see its details.", 22, UiKit.INK))


## "faster 0.07 s", "about the same", "slower 0.12 s" (`long`: "than last time" added).
func _change_text(change: String, long := false) -> String:
	var tail := " than last time" if long else ""
	match change:
		"faster": return "faster" + tail
		"slower": return "slower" + tail
		"same": return "about the same" if not long else "about the same as last time"
	return ""


func _change_colour(change: String) -> Color:
	match change:
		"faster": return FASTER
		"slower": return SLOWER
	return SAME


## "faster", "same" or "slower" (today `now` ms against `before` ms), or "" when either is
## missing. Within CHANGE_K (or CHANGE_MIN_MS) of last time is "same".
static func change_of(now, before) -> String:
	if now == null or before == null or str(now) == "" or str(before) == "": return ""
	var d := float(now) - float(before)
	if absf(d) < maxf(float(before) * CHANGE_K, CHANGE_MIN_MS): return "same"
	return "faster" if d < 0.0 else "slower"


## Which side a direction is on for this arm: "side" (towards the arm's own side),
## "ahead" (90 deg) or "across" (across the body). 0 deg is the patient's right.
static func side_of(deg: float, which_arm: String) -> String:
	if is_equal_approx(deg, 90.0): return "ahead"
	var right := deg < 90.0
	return "side" if right == (which_arm == "right") else "across"


## Whether this test's results screen has targets to tap (a test built on this one says).
func _taps_results() -> bool:
	return _kind() == "timed_reach"


## Results: a tap on a target shows its details in the panel; another tap closes them.
func _results_tap(event: InputEvent) -> void:
	if not _taps_results() or not record.has("targets"): return
	# A touch screen also sends a mouse copy of each tap: take the touch only.
	if event is InputEventMouseButton:
		if DisplayServer.is_touchscreen_available() or event.button_index != MOUSE_BUTTON_LEFT: return
	elif not event is InputEventScreenTouch: return
	if not event.pressed: return
	var xf := _map_xf()
	var r_px := maxf(target_r() / Table.mm_per_px() * xf.get_scale().x, 36.0)
	var best := ""
	var best_d := INF
	for t in record.targets:
		if t.dist_mm == null: continue
		var d: float = (xf * _px(Vector2(t.x_mm, t.y_mm))).distance_to(event.position)
		if d <= r_px * 1.3 and d < best_d:
			best = t.key
			best_d = d
	if best == "": return
	_picked = "" if best == _picked else best
	_show_results()


## The map's place on the screen: the targets, home and the reach outline, fitted into the
## space left of the panel and above the bar (never enlarged more than 1.4x).
func _map_xf() -> Transform2D:
	var view := get_viewport().get_visible_rect().size
	var room := Rect2(BAR_MARGIN, BAR_MARGIN, view.x - PANEL_W - BAR_MARGIN * 3.0, view.y - BAR_H - BAR_MARGIN * 3.0)
	var r_px := target_r() / Table.mm_per_px()
	var box := Rect2(_px(home_mm), Vector2.ZERO)
	for t in record.get("targets", []):
		if t.dist_mm == null: continue
		box = box.expand(_px(Vector2(t.x_mm, t.y_mm)) + Vector2(r_px, r_px))
		box = box.expand(_px(Vector2(t.x_mm, t.y_mm)) - Vector2(r_px, r_px))
	var reach: Dictionary = plan.get("reach", {})
	for deg in reach: box = box.expand(_px(home_mm + Logic.direction(deg) * float(reach[deg])))
	box = box.grow(30.0)
	var k := minf(minf(room.size.x / maxf(box.size.x, 1.0), room.size.y / maxf(box.size.y, 1.0)), 1.4)
	var origin := room.get_center() - box.get_center() * k
	return Transform2D(0.0, Vector2(k, k), 0.0, origin)


func _secs(ms) -> String:
	if ms == null or str(ms) == "": return "–"
	return "%.2f s" % (float(ms) / 1000.0)


func _previous() -> Dictionary:
	if not Session.recording(): return {}
	return Patients.last_assessment(Session.patient_code(), _kind())


func _summary_row() -> Dictionary:
	var row := {}
	for f in ["rt_median_ms", "mt_median_ms", "hit_median_ms", "rt_near_median_ms", "rt_far_median_ms",
			"mt_near_median_ms", "mt_far_median_ms", "hit_side_median_ms", "hit_ahead_median_ms",
			"hit_across_median_ms", "hit_near_median_ms", "hit_far_median_ms", "first_hits", "not_reached", "false_starts", "started", "finished"]:
		row[f] = record[f]
	row.targets_done = record.targets.filter(func(x): return x.status == "done").size()
	row.not_yet = " ".join(record.not_yet)
	row.target_r_mm = target_r()
	row.finger_target_r_mm = plan.get("finger_r") if plan.get("finger_r") != null else ""
	row.size_source = plan.get("size_source", "")
	row.distance_source = plan.source
	row.home_x_mm = record.home_mm[0]
	row.home_y_mm = record.home_mm[1]
	row.tries_total = tries.size()
	row.order = " ".join(tries.filter(func(x): return not x.practice).map(func(x): return x.key))
	for t in record.targets:
		# The distance is kept even for a target not done, so next time uses the same one.
		row["dist_" + t.key] = plan.dist.get(t.key)
		row["rt_" + t.key] = t.reaction_ms
		row["mt_" + t.key] = t.movement_ms
		row["hit_" + t.key] = t.hit_ms if t.end == "hit" else null
		row["first_hit_" + t.key] = t.first_hit if t.status == "done" else null
	return row


func _try_rows() -> Array:
	var rows := []
	for i in tries.size():
		var t: Dictionary = tries[i].duplicate()
		t.n = i + 1
		rows.append(t)
	return rows


# ---------------------------------------------------------------- drawing

func _draw_touch_progress() -> void:
	var done := _done_count()
	var total := maxi(tested_keys().size(), 1)
	var at := Vector2(get_viewport().get_visible_rect().size.x - 92.0, 92.0)
	draw_circle(at, 62.0, Color(0.07, 0.12, 0.16, 0.85), true, -1.0, true)
	draw_arc(at, 50.0, 0, TAU, 96, Color(HOME, 0.15), 10.0, true)
	if done > 0: draw_arc(at, 50.0, -PI / 2, -PI / 2 + TAU * float(done) / total, 96, GOLD, 10.0, true)
	draw_string(get_theme_default_font(), at + Vector2(-60, 10), "%d/%d" % [done, total], HORIZONTAL_ALIGNMENT_CENTER, 120, 28, HOME)


func _draw() -> void:
	var before_test: bool = phase in ["intro", "touch_mode", "check_in"]
	if _glass: _glass.visible = before_test
	if before_test: return
	draw_rect(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size), BG)
	var home := _px(home_mm)
	if phase == "results":
		_draw_timed_results(home)
		return
	var dot := (HOME_DRAW_HAND_MM if _hand() else HOME_DRAW_MM) / Table.mm_per_px()
	var r_px := target_r() / Table.mm_per_px()
	if phase == "setup" and _show_targets:
		# Where the targets will be, faint, so the therapist can check they fit, over the
		# patient's reach check outline. Hidden until the therapist asks for them.
		_draw_reach_outline(home)
		for k in tested_keys():
			draw_arc(_px(target_mm(k)), r_px, 0, TAU, 48, FAINT, 2.0, true)
	# Crosshairs only while the white circle waits and a finger (or hand) is down somewhere
	# else: they guide it home. Not while holding home, not in the pause after a try.
	if _off_home_point() != null: _draw_crosshairs(home, dot)
	if (phase == "home" and _tracked < 0) or phase == "pause": _draw_ripples_in(home, dot)
	var missed = _off_home_point()
	if missed != null:
		var glow := 0.5 + 0.5 * sin(_anim * TAU / 1.4)
		draw_circle(home, dot + 14.0 + 6.0 * glow, Color(HOME, 0.12 + 0.12 * glow), true, -1.0, true)
		_draw_way_back(_px(missed), home)
	# Ready: a still halo, so nothing on screen hints when or where the target comes.
	if phase == "ready": draw_circle(home, dot + 18.0, Color(GOLD, 0.18), true, -1.0, true)
	draw_circle(home, dot, Color(HOME, 0.95 if phase != "go" else 0.5), true, -1.0, true)
	if phase == "home" and _tracked >= 0:
		var held := clampf((clock_ms - _home_since) / HOLD_MS, 0.0, 1.0)
		draw_arc(home, dot + 10.0, -PI / 2, -PI / 2 + TAU * held, 48, GOLD, 6.0, true)
	if phase == "ready": draw_arc(home, dot + 10.0, 0, TAU, 48, GOLD, 6.0, true)
	if phase == "setup":
		draw_arc(home, dot + 22.0, 0, TAU, 48, Color(GOLD, 0.7), 3.0, true)
		draw_string(get_theme_default_font(), home + Vector2(-80, -dot - 36), "drag me", HORIZONTAL_ALIGNMENT_CENTER, 160, 22, GOLD)
	if phase == "go": _draw_target_live(r_px)
	# The burst (or fade) plays to its end even when the finger is already back home.
	if not tries.is_empty() and (phase == "pause" or (phase in ["home", "ready"] and _anim - _reward_at < maxf(BURST_S, FADE_S))):
		_draw_try_end(tries.back(), r_px, home, phase == "pause")
	if phase == "last_check" and not tries.is_empty():
		var asked: Dictionary = tries.back()
		var at := _px(Vector2(asked.target_x_mm, asked.target_y_mm))
		var pulse := 0.5 + 0.5 * sin(_anim * TAU / 1.6)
		draw_arc(at, r_px + 8.0 * pulse, 0, TAU, 64, Color(GOLD, 0.35 + 0.35 * pulse), 4.0, true)
	_draw_notice()
	if phase in ["home", "ready", "go", "pause", "last_check", "closing"]: _draw_touch_progress()


## The target while it waits: it appears at full brightness at once (the cue) with one ring
## flashing outward, then breathes slowly. After a miss it glows brighter and arrows run
## from the touch to it.
func _draw_target_live(r_px: float) -> void:
	var at := _px(target_mm(current.key))
	var age := (clock_ms - _cue_at) / 1000.0
	# The reach line, as in the reach check: from home to the target, there at once with
	# it, and one light running along it towards the target ("go this way").
	var home := _px(home_mm)
	var dir := (at - home).normalized()
	draw_line(home, at - dir * r_px, Color(LINE, 0.75), 6.0, true)
	var run := clampf(age / 0.6, 0.0, 1.0)
	if run < 1.0:
		var p := home.lerp(at - dir * r_px, 1.0 - pow(1.0 - run, 2.0))
		draw_circle(p, 16.0, Color(HOME, 0.25 * (1.0 - run)), true, -1.0, true)
		draw_circle(p, 8.0, Color(HOME, 0.9 * (1.0 - run * 0.5)), true, -1.0, true)
	var missed := not _first.is_empty() or not _settled.is_empty()
	var glow := 0.5 + 0.5 * sin(age * TAU / (0.9 if missed else 1.4))
	draw_circle(at, r_px + 14.0 + 8.0 * glow, Color(LINE, (0.22 if missed else 0.12) + 0.12 * glow), true, -1.0, true)
	draw_circle(at, r_px, Color(LINE, 0.92), true, -1.0, true)
	draw_arc(at, r_px - 3.0, 0, TAU, 64, HOME, 4.0, true)
	draw_circle(at, 7.0, HOME, true, -1.0, true)
	var k := clampf(age / CUE_FLASH_S, 0.0, 1.0)
	if k < 1.0: draw_arc(at, r_px + 70.0 * k, 0, TAU, 64, Color(HOME, 0.85 * (1.0 - k)), 6.0 * (1.0 - k) + 1.0, true)
	if _miss_mm != null:
		var from := _px(_miss_mm)
		draw_circle(from, 10.0, Color(MISS_DOT, 0.7), true, -1.0, true)
		draw_arc(from, 18.0, 0, TAU, 32, Color(MISS_DOT, 0.35), 2.0, true)
		_draw_way_back(from, at)


## Just after a try: a hit bursts into gold (ring and sparks), anything else fades gently.
## Then arrows lead back to the white circle.
func _draw_try_end(t: Dictionary, r_px: float, home: Vector2, arrows := true) -> void:
	var at := _px(Vector2(t.target_x_mm, t.target_y_mm))
	var age := _anim - _reward_at
	if t.end == "hit":
		var k := clampf(age / BURST_S, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)
		if k < 1.0:
			draw_circle(at, r_px * (1.0 + 0.2 * e), Color(GOLD, 1.0 - k), true, -1.0, true)
			draw_arc(at, r_px + 90.0 * e, 0, TAU, 64, Color(GOLD, 0.8 * (1.0 - k)), 5.0, true)
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0 + 0.2)
				draw_circle(at + d * (r_px + 20.0 + 80.0 * e), 6.0 * (1.0 - k) + 1.0, Color(GOLD, 1.0 - k), true, -1.0, true)
	else:
		var k := clampf(age / FADE_S, 0.0, 1.0)
		if k < 1.0:
			draw_circle(at, r_px * (1.0 - 0.3 * k), Color(LINE, 0.5 * (1.0 - k)), true, -1.0, true)
	if arrows and age > 0.3: _draw_way_back(_px(Vector2(t.far_mm[0], t.far_mm[1])), home)


## Results: every target where it was (fitted left of the panel), coloured against last time:
##   teal / grey / sand   faster / about the same / slower than last time (grey the first time)
##   dash inside          not reached;  faint ring: not tested
##   small dot            where a missed first touch landed (a thin line to the target)
##   gold ring            the target tapped for its details
## Inside each circle: the time to touch (s).
func _draw_timed_results(_home: Vector2) -> void:
	var font := get_theme_default_font()
	var xf := _map_xf()
	var k := xf.get_scale().x
	var home := _px(home_mm)
	var r_px := target_r() / Table.mm_per_px()
	draw_set_transform_matrix(xf)
	_draw_reach_outline(home)
	for t in record.targets:
		if t.dist_mm != null and t.band == "far":
			draw_line(home, _px(Vector2(t.x_mm, t.y_mm)), FAINT, 2.0 / k, true)
	for t in record.targets:
		var at := _px(Vector2(t.x_mm, t.y_mm))
		if t.status != "done":
			if t.dist_mm != null: draw_arc(at, r_px, 0, TAU, 48, FAINT, 2.0 / k, true)
			continue
		if t.end == "not reached":
			draw_circle(at, r_px, Color(SAME, 0.18), true, -1.0, true)
			draw_arc(at, r_px, 0, TAU, 48, Color(SAME, 0.7), 3.0 / k, true)
		else:
			var c := _change_colour(t.change)
			draw_circle(at, r_px, Color(c, 0.85 if t.change != "" else 0.45), true, -1.0, true)
			draw_arc(at, r_px, 0, TAU, 48, Color(c.lightened(0.25), 0.9), 2.5 / k, true)
		if t.first_mm.size() == 2 and not t.first_hit:
			var f := _px(Vector2(t.first_mm[0], t.first_mm[1]))
			draw_line(f, at, Color(HOME, 0.35), 2.0 / k, true)
			draw_circle(f, 6.0 / k, Color(HOME, 0.75), true, -1.0, true)
		if t.key == _picked:
			draw_arc(at, r_px + 10.0 / k, 0, TAU, 64, GOLD, 4.0 / k, true)
	draw_circle(home, HOME_DRAW_MM / Table.mm_per_px(), HOME, true, -1.0, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# The times, the same size whatever the map's scale, with a dark edge to stay readable.
	for t in record.targets:
		if t.status != "done": continue
		var at: Vector2 = xf * _px(Vector2(t.x_mm, t.y_mm))
		var text := "–" if t.end == "not reached" or t.hit_ms == null else "%.2f" % (float(t.hit_ms) / 1000.0)
		var size := 24
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var p := at + Vector2(-w * 0.5, size * 0.35)
		draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(BG, 0.8))
		draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, HOME)


## The latest reach check's outline (its arm-only reach in each direction): a faint teal
## area with a dashed edge, so the targets can be seen against the patient's reach.
func _draw_reach_outline(home: Vector2) -> void:
	var reach: Dictionary = plan.get("reach", {})
	if reach.is_empty(): return
	var pts := PackedVector2Array([home])
	for deg in Logic.DIRECTIONS:
		pts.append(_px(home_mm + Logic.direction(deg) * float(reach.get(deg, 0.0))))
	draw_colored_polygon(pts, Color(LINE, 0.08))
	pts.append(home)
	for i in pts.size() - 1:
		draw_dashed_line(pts[i], pts[i + 1], Color(LINE, 0.55), 2.5, 10.0, true, true)


## The text shown when the boards are not recorded yet ("" for tests without boards).
func _boards_text() -> String:
	return ""


## Opens the pegboard set-up to record the boards; its Done comes back here.
func record_boards() -> void:
	preload("res://games/pegboard/scripts/peg_setup.gd").back_to = scene_file_path
	get_tree().change_scene_to_file("res://games/pegboard/scenes/peg_setup.tscn")
