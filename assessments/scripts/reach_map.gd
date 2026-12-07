extends Control
## Reach map assessment (task M1). Fixed protocol, no difficulty changes.
## A therapist is present and runs it:
##   intro       what the test is, what to say to the patient
##   touch_mode  single finger or whole hand
##   check_in    arm, sitting or standing; when sitting: trunk, seat distance
##   setup     therapist places the home spot in front of the shoulder
##   practice  one try straight ahead, shown and not scored
##   trials    7 directions (every 30 deg) x 2 valid tries, all 14 in a shuffled order (saved
##             with the results). For each try the patient holds the home spot until the line
##             and its light beam (+-10 deg) light up, lifts the finger, touches as far out as
##             is comfortable inside the beam and holds there for REACH_HOLD_MS. That touch is
##             the reach.
## Guide animations show what to do next, one at a time and never a target to chase:
##   waiting   only the white circle, with soft rings shrinking into it ("come here"), and
##             short, faint X and Y lines through its centre
##   missed    a finger (or hand) down but not on the white circle: soft arrows run from it to
##             the circle, the circle glows, and a second, dashed crosshair follows the finger
##             (for a hand: its centre). Its lines warm towards gold as they near the circle's;
##             each one that lines up closes into solid gold with a soft glow and a quiet tick,
##             so the patient can slide across until both match. Sliding onto the circle
##             counts, the same as lifting and placing it there. The crosshairs show only
##             while a touch is down off the circle (see _draw_crosshairs).
##   on home   the line and its light beam sweep out once to the edge, then stay still
##   practice  the first try is not scored; no demonstration point is shown, so the
##             patient is never drawn to one spot
##   outside   a touch outside the beam is not a wrong try and does not send the patient
##             home: the beam glows and its edges light up until a finger rests
##             inside the beam (sliding into it counts too)
##   tapped    lifted before the hold was done: not a wrong try and the patient is not sent
##             home. The line and beam breathe dim and bright until a touch inside the beam
##             is held for REACH_HOLD_MS. Counted per try as short_taps.
##   holding   a big circle fills around the finger (big enough to show around the hand)
##   after     the try number (1, 2) floats up and fades; arrows lead back home
##   last      after the last touch a small card asks the therapist: Leaned, Redo or Results.
##             Without an answer the results come by themselves after LAST_WAIT_S.
## Therapist marks give feedback where the touch was: "Invalid" (or Redo) shows the point
## being removed and says that direction will be done again; "Leaned" rings the point.
## Hand mode: the centre of the hand decides "inside the beam", the home spot
## and the hold circle are bigger, and the try number shows beyond the fingertips.
## Top right: a ring shows how many of the 14 touches are done.
## The therapist's tools sit behind one gear icon (top left) and fan out when tapped.
##   results   "Reach check done" in a slim bar under the map: Save (or Don't save). The touches
##             in mm are in the saved files, not on screen.
##             Nothing is written until Save.
## Feedback after each touch: the try number (1, 2) on a gold badge where it landed, and a
## soft chime, then "back to the white circle". The direction's angle is shown top right.
## At the end: a short jingle, the "Reach check done" bar slides up under the map (never over it) and one
## gold tick pops in once at its top, then stays still.
##
## Reach = distance from the home spot to the touch, measured along the direction's
## line, in table mm (Table: 920 mm screen width / screen pixels). This is the patient's
## workspace on the table; it is not scaled by arm length. Per direction the
## farthest valid touch counts; "arm only" is the farthest touch the therapist did not
## mark as "Leaned" (the trunk moved forward).
##
## Validity (see docs/SITAR_ASSESSMENT_AND_DATA_PLAN.md, section 5):
##   * a try starts only after the home spot is held for HOLD_MS
##   * a reach touch shorter than GHOST_MS is ignored (ghost); touches on home are ignored
##   * a touch outside the beam (+-BEAM_DEG) is ignored and guided, not invalid; leaving the
##     beam while holding cancels the hold. Counted per try as outside_touches.
##   * lifted before REACH_HOLD_MS: a short tap, not invalid; the try stays open on the same
##     direction (the beam pulses) and the timeout starts again from the tap
##   * no touch within TIMEOUT_MS: "no touch" -> invalid
##   * 8 or more contacts at once: "table busy" -> invalid
##   * finger mode, 3 or more contacts within 100 mm: "resting hand" -> invalid
##   Invalid tries are repeated (at most MAX_REPEATS extra per direction).
## Every try is logged with Session.log_trial; the result with Session.save_assessment:
## its own files in <ID>/assessment/: <date>_<time>_reach_map.csv (results) and ..._tries.csv.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Logic = preload("res://assessments/scripts/reach_logic.gd")
const Table = preload("res://scripts/core/table.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Store = preload("res://scripts/core/store.gd")
const Art = preload("res://scripts/common/launcher_art.gd")

const TRIES := 2
const MAX_REPEATS := 2
## A touch this close to the home spot counts as "on home" (mm). A hand needs more room.
const HOME_R_MM := 25.0
const HOME_R_HAND_MM := 60.0
## The home spot as drawn: about a fingertip (mm), or about a palm for a hand.
## Smaller than the touch area on purpose.
const HOME_DRAW_MM := 18.0
const HOME_DRAW_HAND_MM := 40.0
const HOLD_MS := 300.0
## How long the finger stays at the farthest point before the touch counts (ms).
const REACH_HOLD_MS := 1000.0
## Half-width of the light beam (degrees): the region the patient has to touch in.
const BEAM_DEG := 10.0
## The guide when a touch lands outside the beam: one glow cycle (s).
const GUIDE_PULSE_S := 1.4
## How long the line and beam take to sweep out from home to the edge (ms).
const BEAM_SWEEP_MS := 600.0
## The hold circle: big enough to show around a hand resting on the glass (px).
const HOLD_R := 120.0
## For a hand the circle is twice as big, so it shows around the hand.
const HOLD_R_HAND := 240.0
## A hand's try number shows this far beyond the hand's centre, past the fingertips (mm).
const BADGE_AHEAD_MM := 130.0
## A hand's contacts land a few ms apart: it is judged "outside" only once it has been
## down this long, so the first finger alone does not count as outside (ms).
const HAND_SETTLE_MS := 150.0
## After the last touch: how long the therapist's card waits before the results (s).
const LAST_WAIT_S := 6.0
## After "Leaned" on that card: a moment to see the mark before the results (ms).
const CLOSE_MS := 1200.0
## Feedback for a therapist mark (removed, leaned): how long it shows (s).
const NOTICE_S := 2.4
const REMOVED := Color("e5674f")
const GHOST_MS := 60.0
const TIMEOUT_MS := 15000.0
const BUSY := 8
const CLUSTER_MM := 100.0
## After a touch the next try starts as soon as the finger is back on the white circle;
## without that, it starts by itself after PAUSE_MS. The number stays visible for FEEDBACK_S.
const PAUSE_MS := 600.0
const FEEDBACK_S := 1.2
## Feedback art (docs/REACH_FEEDBACK_ART_PROMPTS.md) and sounds (Kenney, CC0).
const BADGES := "res://assets/images/assessment/try_badges_3x1.png"
## Therapist tools sheet, 3 x 2: settings, prompt (not used), leaned, invalid, skip, end.
const TOOLS := "res://assets/images/assessment/reach_tools_3x2.png"
## Home hold done (the line lights up): a confirmation blip. Each valid touch: a soft glass
## chime. The end: a short pizzicato jingle (Kenney, CC0; see assets/audio/assessment/License.txt).
const SOUND_HOME := "res://assets/audio/confirmation_001.ogg"
const SOUND_GOOD := "res://assets/audio/assessment/try_done.ogg"
const SOUND_AGAIN := "res://assets/audio/error_001.ogg"
const SOUND_DONE := "res://assets/audio/assessment/reach_done.ogg"
## One line of the finger's crosshair lines up with the white circle's: a quiet tick
## (Kenney Interface Sounds, CC0).
const SOUND_TICK := "res://assets/audio/select_001.ogg"
## Each arm of a crosshair, from the centre: about a hand span (mm). Shorter than the screen,
## and fading towards its end, so it reads as a sight, not a grid.
const CROSS_MM := 150.0
const CROSS_HAND_MM := 200.0
## The finger's lines warm from teal towards gold over this last stretch before they
## line up (px). A locked line stays locked until it is this much further out (x home_r).
const WARM_PX := 400.0
const UNLOCK_K := 1.4
## A line locking: its dashes close up (s), and one soft glow runs along it (s).
const LOCK_JOIN_S := 0.3
const LOCK_GLOW_S := 0.6
## The gold tick on the results card (px).
const TICK_SIZE := 84.0
## Columns this assessment adds to its results file (after Session.ASSESSMENT_FIELDS).
const SUMMARY_FIELDS := ["reach_area_cm2", "directions_done", "leaned",
	"tries_total", "home_x_mm", "home_y_mm",
	"reach_0", "reach_30", "reach_60", "reach_90", "reach_120", "reach_150", "reach_180",
	"arm_only_0", "arm_only_30", "arm_only_60", "arm_only_90", "arm_only_120", "arm_only_150", "arm_only_180",
	"not_yet", "order", "started", "finished"]
## Columns of the tries file: one row per try, practice and invalid tries included.
const TRY_FIELDS := ["n", "deg", "practice", "try", "valid", "invalid_reason", "end", "reach_mm",
	"lateral_mm", "far_x_mm", "far_y_mm", "reaction_ms", "movement_ms", "touch_ms",
	"leaned", "at_screen_edge", "room_mm", "contacts_max", "outside_touches", "short_taps"]

const BG := Color("142129")
const LINE := Color("3fa7a3")
const HOME := Color("f2ece1")
const GOLD := Color("f2a541")
const FAINT := Color(0.95, 0.93, 0.88, 0.18)
## Results: last time's outline, in its own colour and a lighter shade than this time's teal.
const PREVIOUS := Color("a99bd6")
## The results bar: one row along the bottom, under the reach map (which always lies above
## the home spot), this far from the screen edges (px), and this tall (px).
const BAR_MARGIN := 16.0
const BAR_H := 124.0

## Tests set this false so the window is not switched to full screen.
static var go_fullscreen := true

var phase := "intro"            # intro, touch_mode, check_in, setup, home, reach, pause, results
var home_mm := Vector2.ZERO
var arm := "left"
var touch_mode := "finger"
var tries: Array = []           # every try, including practice and invalid ones
var queue: Array = []           # {"deg", "practice"} still to do
var current := {}
var clock_ms := 0.0
var saved_path := ""
var record := {}

var _contacts := {}             # index -> {"mm": Vector2, "t0": float}
var _tracked := -1
## The reach touch: contacts that came down away from home, their summed positions.
var _target := {}               # {"ids": [], "sum": Vector2, "n": int, "t0": float}
var _lit_at := -1.0             # when the line lit up (hold done)
var _left_at := -1.0            # when the finger left home
var _home_since := -1.0
## Contacts down outside the beam during a reach (index -> true). They are not the reach.
var _strays := {}
## A touch landed outside the beam: the beam glows until a touch rests inside it.
var _guiding := false
var _guide_at := 0.0            # when the guide started (seconds, _anim)
var _last_stray_ms := -1.0      # the latest touch outside the beam (for the timeout)
var _outside := 0               # touches outside the beam this try
## Lifted before the hold was done: the beam breathes until a touch is held (see _short_tap).
var _tapped := false
var _tap_at := 0.0              # when the last short tap ended (seconds, _anim)
var _last_tap_ms := -1.0        # the latest short tap (for the timeout)
var _short_taps := 0            # short taps this try
## The finger's crosshair: when each line locked onto the white circle's (seconds, _anim).
## "x": its vertical line (left-right is right), "y": its horizontal line. UNLOCKED when not
## lined up; ALREADY when it was lined up as soon as the finger came down (no animation).
const UNLOCKED := -1.0
const ALREADY := -10.0
var _lock := {"x": UNLOCKED, "y": UNLOCKED}
var _cross_seen := false        # the finger's crosshair was already showing last frame
## Hand mode: contacts that came down off home during this reach.
var _reach_ids := {}
var _hand_pending := false      # a hand outside the beam, still settling
## The last-touch card, its countdown label and when it gives way to the results.
var _last_card: Control
var _last_count: Label
var _last_until := 0.0
var _close_at := 0.0
## Feedback for a therapist mark: {"text", "kind" (removed, leaned, plain), "mm", "at"}.
var _notice := {}
var _notice_label: Label
var _flags := {}
var _pause_until := 0.0
var _repeats := {}
var _started_at := ""
var _panel: Control
## The glass background of the steps before the test (hidden during the test itself).
var _glass: Control
var _status: Label
var _prompt: Label
var _dragging_home := false
var _anim := 0.0                # seconds, for the gentle animations
var _reward_at := -10.0         # when the last valid try ended (seconds)
var _badges: Texture2D
var _sounds := {}               # "home", "good", "again", "done" -> AudioStreamPlayer
## Results: saved yet, and a first tap on "Don't save" waiting for the second.
var _saved := false
var _discard_armed := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if go_fullscreen: get_window().mode = Window.MODE_FULLSCREEN
	_use_check_in(Session.check_in)
	var screen := screen_mm()
	home_mm = Vector2(screen.x * 0.5, screen.y - 90.0)
	_glass = Art.new()
	_glass.kind = "space"
	_glass.size = get_viewport().get_visible_rect().size
	add_child(_glass)
	_panel = Control.new()
	add_child(_panel)
	_prompt = UiKit.label("", 40, HOME)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# A dark rounded backing, so the sentence stays readable over the light beam.
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0.07, 0.12, 0.16, 0.85)
	backing.set_corner_radius_all(30)
	backing.content_margin_left = 30
	backing.content_margin_right = 30
	backing.content_margin_top = 8
	backing.content_margin_bottom = 10
	_prompt.add_theme_stylebox_override("normal", backing)
	add_child(_prompt)
	_notice_label = UiKit.label("", 28, HOME)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.add_theme_stylebox_override("normal", backing)
	_notice_label.visible = false
	add_child(_notice_label)
	if ResourceLoader.exists(BADGES): _badges = load(BADGES)
	var files := {"home": SOUND_HOME, "good": SOUND_GOOD, "again": SOUND_AGAIN, "done": SOUND_DONE, "tick": SOUND_TICK}
	for name in files:
		if ResourceLoader.exists(files[name]):
			var player := AudioStreamPlayer.new()
			player.stream = load(files[name])
			player.volume_db = {"again": -6.0, "tick": -16.0}.get(name, -2.0)
			add_child(player)
			_sounds[name] = player
	_build_intro()


func _play(sound: String) -> void:
	if _sounds.has(sound): _sounds[sound].play()


## Arm and touch mode from the check-in (or the patient's details before it).
func _use_check_in(info: Dictionary) -> void:
	var side := str(Session.patient.get("affected_arm", "left"))
	arm = str(info.get("arm", side if side in ["left", "right"] else "left"))
	touch_mode = str(info.get("touch_mode", touch_mode))


func screen_mm() -> Vector2:
	return Table.to_mm(get_viewport().get_visible_rect().size)


func _clear_panel() -> void:
	for c in _panel.get_children(): c.queue_free()


## The one "back" on the screens before the test, top left: one step back
## (touch mode -> intro, check-in -> touch mode); from the intro it leaves the reach check.
func _top_back() -> void:
	var b := UiKit.button("‹  back", step_back, 170, 64, 24)
	b.position = Vector2(24, 16)
	_panel.add_child(b)
	if _glass: _glass.visible = true


func step_back() -> void:
	match phase:
		"touch_mode": _build_intro()
		"check_in": _build_touch_mode()
		_: _leave()


func _row(sep := 14) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", sep)
	return row


func _col(sep := 12) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", sep)
	return col


# ---------------------------------------------------------------- intro and set-up

## What the test is, the therapist's three steps, and what to say to the patient.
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
	words.add_child(UiKit.label("Reach check", 46))
	var who := Session.patient_code() if Session.recording() else "practice, not saved"
	words.add_child(UiKit.label("%s  ·  %s arm  ·  about 5 minutes" % [who, arm], 24, UiKit.MUTED))
	head.add_child(words)
	col.add_child(head)
	var steps := [
		[UiKit.PATIENT, "Seat the patient", "Same chair and distance as always, trunk strap on, forearm on the rest."],
		[UiKit.REACH, "Place the home spot", "Next screen: drag the small circle in front of the shoulder."],
		[UiKit.CHECK_IN, "Say to the patient", "“Put your finger (or hand) on the white circle. When the line lights up, lift it and touch the line as far out as you comfortably can.”"],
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
	row.add_child(UiKit.primary(UiKit.button("Next: touch mode", _build_touch_mode, 340, 84)))
	col.add_child(row)
	_prompt.text = ""
	queue_redraw()


var _form := {}

## The touch modes the therapist can choose: [value, title, what is measured].
const TOUCH_MODES := [
	["finger", "Single finger", "One fingertip touches the line. The most precise."],
	["whole hand", "Whole hand", "Palm or several fingers. The centre of the hand is measured."],
]


## Before the check-in: how the patient will touch the glass during this assessment.
func _build_touch_mode() -> void:
	_clear_panel()
	phase = "touch_mode"
	_top_back()
	var card := UiKit.card(Vector2(1300, 0))
	card.position = Vector2(310, 150)
	_panel.add_child(card)
	UiKit.appear(card)
	var col := _col(22)
	card.add_child(col)
	col.add_child(UiKit.label("How will the patient touch?", 44))
	col.add_child(UiKit.label("Use the same touch mode every time, so the results can be compared.", 24, UiKit.MUTED))
	var row := _row(20)
	col.add_child(row)
	var icons := [UiKit.REACH, UiKit.PATIENT]
	for i in TOUCH_MODES.size():
		var m: Array = TOUCH_MODES[i]
		var why := _mode_blocked(m[0])
		var b := UiKit.tile(icons[i], m[1], m[2] if why == "" else why, choose_touch_mode.bind(m[0]), Vector2(400, 220))
		b.disabled = why != ""
		if m[0] == touch_mode and why == "": UiKit.primary(b)
		row.add_child(b)
		UiKit.appear(b, 0.1 + i * 0.08)
	queue_redraw()


func choose_touch_mode(mode: String) -> void:
	if _mode_blocked(mode) != "": return
	touch_mode = mode
	_build_check_in()


## A tap on the results screen (a test built on this one may show details).
func _results_tap(_event: InputEvent) -> void:
	pass


## Why a touch mode cannot be chosen yet ("" when it can). A test built on this one may
## need something done first.
func _mode_blocked(_mode: String) -> String:
	return ""


## Today's set-up, asked by the therapist (once per assessment, not every session).
func _build_check_in() -> void:
	_clear_panel()
	phase = "check_in"
	_top_back()
	var card := UiKit.card(Vector2(1500, 0))
	card.position = Vector2(210, 90)
	_panel.add_child(card)
	UiKit.appear(card)
	var col := _col(16)
	card.add_child(col)
	var head := _row(20)
	head.add_child(UiKit.icon(UiKit.CHECK_IN, 80))
	head.add_child(UiKit.label("Check-in  ·  %s" % (Session.patient_code() if Session.recording() else "practice"), 40))
	col.add_child(head)
	col.add_child(UiKit.label("Touch mode: " + _mode_name(touch_mode), 24, UiKit.ACCENT))
	var seat := float(Session.patient.get("seat_distance_cm", 15))
	_form = {
		"arm": UiKit.choice(["Left", "Right"], arm.capitalize(), 170),
		"position": UiKit.choice(["Sitting", "Standing"], "Sitting", 190),
		"trunk": UiKit.choice(["Strapped", "Strap free"], "Strapped", 190),
		"seat_distance_cm": UiKit.stepper(seat, 0, 60, 1, "cm"),
	}
	_seat_lines.clear()
	for q in [[UiKit.REACH, "Arm tested", _form.arm], [UiKit.PATIENT, "Position", _form.position],
			[UiKit.PATIENT, "Trunk", _form.trunk], [UiKit.CALIBRATE, "Seat: chest to table edge", _form.seat_distance_cm]]:
		var line := _row(20)
		var pic := UiKit.icon(q[0], 56)
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(pic)
		line.add_child(UiKit.field(q[1], q[2], 360))
		col.add_child(line)
		if q[2] in [_form.trunk, _form.seat_distance_cm]: _seat_lines.append(line)
	# Standing: the trunk strap and the seat distance do not apply.
	for b in _form.position.get_children():
		b.toggled.connect(func(_on): _show_seat_items())
	_show_seat_items()
	_info_line = UiKit.label("", 24, UiKit.ACCENT)
	col.add_child(_info_line)
	var row := _row(16)
	row.add_child(UiKit.primary(UiKit.button(_check_in_next(), save_check_in, 380, 84)))
	col.add_child(row)
	queue_redraw()


var _info_line: Label


## The check-in's button: what comes after it.
func _check_in_next() -> String:
	return "Next: place home spot"

## The check-in lines that only apply when sitting (trunk, seat distance).
var _seat_lines: Array = []


func _sitting() -> bool:
	return UiKit.chosen(_form.position) != "Standing"


## Shows the sitting-only items (trunk, seat distance) only when sitting.
func _show_seat_items() -> void:
	var sitting := _sitting()
	for line in _seat_lines: line.visible = sitting


func _mode_name(mode: String) -> String:
	for m in TOUCH_MODES:
		if m[0] == mode: return m[1]
	return mode.capitalize()


## Keeps the check-in for this assessment and goes on (the home spot, or the test itself).
func save_check_in() -> void:
	var sitting := _sitting()
	Session.check_in = {
		"arm": UiKit.chosen(_form.arm).to_lower(),
		"position": "sitting" if sitting else "standing",
		# Sitting only: empty when the patient stands.
		"trunk": ("strapped" if UiKit.chosen(_form.trunk) == "Strapped" else "free") if sitting else "",
		"touch_mode": touch_mode,
		"seat_distance_cm": int(UiKit.stepper_value(_form.seat_distance_cm)) if sitting else null,
	}
	_use_check_in(Session.check_in)
	Session.log_event("check_in", Session.check_in)
	_build_setup()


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
	head.add_child(UiKit.label("Place the home spot", 34))
	col.add_child(head)
	col.add_child(UiKit.label("Drag the small circle so it sits in front of the shoulder, where the fingertip rests.", 22, UiKit.MUTED, 760))
	var row := _row(14)
	row.add_child(UiKit.primary(UiKit.button("Start", start, 240, 80)))
	row.add_child(UiKit.button("‹  back", _build_check_in, 200, 80))
	col.add_child(row)
	_prompt.text = ""
	queue_redraw()


## Begins the protocol: one practice try straight ahead, then all 14 tries (7 directions
## x 2) in a shuffled order.
func start() -> void:
	queue = [{"deg": 90.0, "practice": true}]
	var scored := []
	for deg in Logic.ORDER:
		for i in TRIES: scored.append({"deg": deg, "practice": false})
	scored.shuffle()
	queue.append_array(scored)
	tries.clear()
	_repeats.clear()
	_started_at = Store.now_iso()
	Session.log_event("assessment_start", {"kind": "reach_map", "home_mm": [home_mm.x, home_mm.y],
		"touch_mode": touch_mode, "arm": arm, "order": scored.map(func(q): return q.deg)})
	_clear_panel()
	_build_tools()
	_next()


# ---------------------------------------------------------------- therapist tools (gear menu)

const GEAR_AT := Vector2(28, 24)
const GEAR_SIZE := 100.0
## The tools are round buttons (the label sits just under each circle).
const TOOL_SIZE := Vector2(104, 104)
## The open tools sit on a quarter arc around the gear, from its right to below it, as
## close as the big icons allow; each label sits on the outer side of its icon.
const FAN_RADIUS := 225.0
var _gear: Button
var _tools: Array = []          # the tool buttons, in fan order
var _tools_open := false
var _tools_tween: Tween


## One gear icon; its tools fan out around it when tapped, and fold back when tapped again.
func _build_tools() -> void:
	_gear = _icon_button(0, "", toggle_tools, Vector2(GEAR_SIZE, GEAR_SIZE))
	_gear.position = GEAR_AT
	_panel.add_child(_gear)
	var items := [[2, "Leaned", mark_last_leaned], [3, "Invalid", mark_last_invalid],
		[4, "Skip", skip_direction], [5, "End", finish]]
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


## A round glass button with an icon from the tools sheet (or the text when the sheet is
## missing). The label, if any, sits just under the circle.
func _icon_button(cell: int, text: String, on_press: Callable, box: Vector2) -> Button:
	var b := Button.new()
	b.custom_minimum_size = box
	b.size = box
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var base := b.get_theme_stylebox(state, "Button") as StyleBoxFlat
		var round := base.duplicate() as StyleBoxFlat if base else StyleBoxFlat.new()
		round.set_corner_radius_all(int(box.x / 2.0))
		# Frosted glass: a light translucent fill, a bright edge and a soft shadow, so the
		# icon stands out over the dark table and the light beam.
		round.bg_color = Color(0.82, 0.92, 0.96, 0.42 if state.begins_with("hover") else 0.34)
		round.corner_detail = 32
		round.border_color = Color(1, 1, 1, 0.5) if not state.ends_with("pressed") else UiKit.ACCENT
		round.set_border_width_all(2)
		round.shadow_color = Color(0, 0, 0, 0.35)
		round.shadow_size = 12
		round.shadow_offset = Vector2(0, 4)
		round.set_content_margin_all(0)
		round.expand_margin_right = 0
		round.expand_margin_bottom = 0
		b.add_theme_stylebox_override(state, round)
	# Glass sheen: light catching the top edge, and a faint glow inside the upper half.
	var sheen := Control.new()
	sheen.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheen.draw.connect(func():
		var c := box * 0.5
		var r := box.x * 0.5
		sheen.draw_arc(c, r - 5.0, deg_to_rad(205), deg_to_rad(335), 48, Color(1, 1, 1, 0.55), 3.0, true)
		sheen.draw_circle(c + Vector2(0, -r * 0.42), r * 0.5, Color(1, 1, 1, 0.07), true, -1.0, true))
	b.add_child(sheen)
	var col := _col(0)
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var side := box.x * 0.7
	if ResourceLoader.exists(TOOLS):
		var atlas := AtlasTexture.new()
		atlas.atlas = load(TOOLS)
		var c := atlas.atlas.get_width() / 3.0
		atlas.region = Rect2((cell % 3) * c, floorf(cell / 3.0) * c, c, c)
		var pic := TextureRect.new()
		pic.texture = atlas
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(side, side)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(pic)
	elif text == "":
		col.add_child(UiKit.label("⚙", 44))
	if text != "":
		var l := UiKit.label(text, 20)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size = Vector2(box.x + 28, 26)
		l.position = Vector2(-14, box.y + 4)
		b.set_meta("label", l)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
	return b


## The direction of tool `i` of `n` from the gear: 0 deg (right) to 90 deg (below).
func _tool_dir(i: int, n: int) -> Vector2:
	return Vector2.from_angle(deg_to_rad(90.0 * i / maxf(n - 1, 1)))


## Where tool `i` sits when open: on the quarter arc around the gear.
func _tool_spot(i: int) -> Vector2:
	var centre := GEAR_AT + Vector2(GEAR_SIZE, GEAR_SIZE) * 0.5
	return centre + _tool_dir(i, _tools.size()) * FAN_RADIUS - TOOL_SIZE * 0.5


## Moves a tool's label to the outer side of its icon (away from the gear), so the labels
## of neighbouring tools on the arc never run into the icons.
func _label_outside(b: Button, i: int, n: int) -> void:
	var l: Label = b.get_meta("label", null)
	if l == null: return
	l.size = l.get_minimum_size()
	var dir := _tool_dir(i, n)
	var at := TOOL_SIZE * 0.5 + dir * (TOOL_SIZE.x * 0.5 + 8.0) + dir * l.size * 0.5
	l.position = at - l.size * 0.5


## Tap the gear: the tools come out one by one; tap again: they go back one by one.
func toggle_tools() -> void:
	_tools_open = not _tools_open
	if _tools_tween: _tools_tween.kill()
	_tools_tween = create_tween().set_parallel()
	var centre := GEAR_AT + Vector2(GEAR_SIZE, GEAR_SIZE) * 0.5 - TOOL_SIZE * 0.5
	var n := _tools.size()
	for i in n:
		var b: Button = _tools[i]
		var order := i if _tools_open else n - 1 - i
		var delay := order * 0.07
		if _tools_open:
			b.visible = true
			b.position = centre
			b.scale = Vector2.ONE * 0.2
			b.modulate.a = 0.0
			_tools_tween.tween_property(b, "position", _tool_spot(i), 0.28).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_tools_tween.tween_property(b, "scale", Vector2.ONE, 0.28).set_delay(delay)
			_tools_tween.tween_property(b, "modulate:a", 1.0, 0.2).set_delay(delay)
		else:
			_tools_tween.tween_property(b, "position", centre, 0.22).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			_tools_tween.tween_property(b, "scale", Vector2.ONE * 0.2, 0.22).set_delay(delay)
			_tools_tween.tween_property(b, "modulate:a", 0.0, 0.22).set_delay(delay)
			_tools_tween.tween_callback(b.hide).set_delay(delay + 0.22)
	_status.visible = _tools_open
	_update_status()


func _next() -> void:
	if queue.is_empty():
		if _last_scored_valid(): _ask_last()
		else: finish()
		return
	current = queue.pop_front()
	phase = "home"
	_reset_try()
	_update_status()


func _reset_try() -> void:
	_tracked = -1
	_target = {}
	_lit_at = -1.0
	_left_at = -1.0
	_home_since = -1.0
	_strays.clear()
	_reach_ids.clear()
	_hand_pending = false
	_guiding = false
	_last_stray_ms = -1.0
	_outside = 0
	_tapped = false
	_last_tap_ms = -1.0
	_short_taps = 0
	_flags = {}


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	# Take the viewport first: a button may change the scene and take this node out of the tree.
	var viewport := get_viewport()
	if UiKit.handle_touch(self, event):
		viewport.set_input_as_handled()
		return
	if not is_inside_tree(): return
	if phase == "setup":
		_drag_home(event)
		return
	if phase == "results":
		_results_tap(event)
		return
	if phase in ["intro", "touch_mode", "check_in", "last_check", "closing"]: return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag): return
	# Windows' mouse copies are not frame contacts.
	if event.device == InputEvent.DEVICE_ID_EMULATION and DisplayServer.is_touchscreen_available(): return
	var mm := Table.to_mm(event.position)
	if event is InputEventScreenTouch:
		if event.pressed: _contact_down(event.index, mm)
		else: _contact_up(event.index, mm)
	else:
		_contact_move(event.index, mm)


func _drag_home(event: InputEvent) -> void:
	var at := Vector2.ZERO
	var pressed := false
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		at = Table.to_mm(event.position)
		pressed = event.pressed
		if pressed and at.distance_to(home_mm) < 60.0: _dragging_home = true
		if not pressed: _dragging_home = false
	elif (event is InputEventScreenDrag or event is InputEventMouseMotion) and _dragging_home:
		var screen := screen_mm()
		home_mm = Table.to_mm(event.position).clamp(Vector2(40, 40), screen - Vector2(40, 40))
		queue_redraw()


func _contact_down(index: int, mm: Vector2) -> void:
	_contacts[index] = {"mm": mm, "t0": clock_ms}
	if _contacts.size() >= BUSY: _flags.busy = true
	var on_home := mm.distance_to(home_mm) <= home_r()
	# Back on the white circle during the short pause: no waiting, the next try starts now.
	if phase == "pause" and on_home and not queue.is_empty():
		_next()
	if phase == "home" and _tracked < 0 and on_home:
		_tracked = index
		_home_since = clock_ms
	elif phase == "reach" and not on_home:
		if _hand():
			_reach_ids[index] = true
			_hand_update()
			return
		if _cluster(): _flags.resting_hand = true
		if _in_beam(mm): _join_target(index, mm)
		else: _stray(index, mm)


## While waiting for the white circle: where a finger (or hand) is down but not on it,
## or null. A finger: the newest such contact; a hand: their centre.
func _off_home_point():
	if phase != "home" or _tracked >= 0: return null
	var off := []
	for c in _contacts.values():
		if (c.mm as Vector2).distance_to(home_mm) > home_r(): off.append(c)
	if off.is_empty(): return null
	return _guide_point(off)


## A finger: the newest of these contacts; a hand: their centre.
func _guide_point(contacts: Array) -> Vector2:
	if not _hand():
		var newest: Dictionary = contacts[0]
		for c in contacts:
			if float(c.t0) >= float(newest.t0): newest = c
		return newest.mm
	var centre := Vector2.ZERO
	for c in contacts: centre += c.mm
	return centre / contacts.size()


## The patient's own crosshair (and its lock ticks): where the finger (or hand) is while
## the white circle waits for it and it is down off the circle, or null.
func _crosshair_point():
	return _off_home_point()


## Whole-hand mode (anything but a single finger).
func _hand() -> bool:
	return touch_mode != "finger"


func home_r() -> float:
	return HOME_R_HAND_MM if _hand() else HOME_R_MM


func hold_r() -> float:
	return HOLD_R_HAND if _hand() else HOLD_R


func _body_part() -> String:
	match touch_mode:
		"whole hand": return "hand"
	return "finger"


## A hand: every contact that came down off home in this reach is part of the hand,
## and the hand's centre (the mean of those still down) decides whether it is in the beam.
## A hand often spans more than the beam near home, so single contacts are not judged.
func _hand_update() -> void:
	var ids := []
	var centre := Vector2.ZERO
	for i in _reach_ids:
		if not _contacts.has(i): continue
		ids.append(i)
		centre += _contacts[i].mm
	if ids.is_empty(): return
	centre /= ids.size()
	if _in_beam(centre):
		if _target.is_empty(): _target = {"ids": [], "sum": Vector2.ZERO, "n": 0, "t0": clock_ms}
		for i in ids:
			if i not in _target.ids: _target.ids.append(i)
		_target.sum += centre
		_target.n += 1
		_strays.clear()
		_guiding = false
		_hand_pending = false
		return
	# Just landed: wait until the hand has settled before calling it outside.
	var newest := 0.0
	for i in ids: newest = maxf(newest, float(_contacts[i].t0))
	if _target.is_empty() and _strays.is_empty() and clock_ms - newest < HAND_SETTLE_MS:
		_hand_pending = true
		return
	_hand_pending = false
	# Outside: a new "outside" only when the hand was inside, or nothing was down yet.
	var fresh := not _target.is_empty() or _strays.is_empty()
	_target = {}
	_strays.clear()
	for i in ids: _strays[i] = true
	if fresh: _stray(ids[0], centre)
	else: _last_stray_ms = clock_ms


func _in_beam(mm: Vector2) -> bool:
	return Logic.in_beam(mm, home_mm, current.deg, BEAM_DEG)


## A contact in the beam becomes (part of) the reach touch. A finger counts on its own;
## a whole hand is every contact that lands in the beam.
func _join_target(index: int, mm: Vector2) -> void:
	if not _target.is_empty() and touch_mode == "finger": return
	if _target.is_empty(): _target = {"ids": [], "sum": Vector2.ZERO, "n": 0, "t0": clock_ms}
	_target.ids.append(index)
	_target.sum += mm
	_target.n += 1
	_guiding = false


## A contact outside the beam: not the reach and not a wrong try. The beam glows to show
## where to touch, until a touch rests inside it.
func _stray(index: int, mm: Vector2) -> void:
	_strays[index] = true
	_last_stray_ms = clock_ms
	_outside += 1
	if not _guiding:
		_guiding = true
		_guide_at = _anim
	Session.log_event("touch_outside_beam", {"deg": current.deg, "x_mm": snappedf(mm.x, 0.1), "y_mm": snappedf(mm.y, 0.1)})


func _contact_move(index: int, mm: Vector2) -> void:
	if not _contacts.has(index): return
	_contacts[index].mm = mm
	var near_home := mm.distance_to(home_mm) <= home_r()
	# Slid onto the white circle (the crosshairs met): it counts like a finger placed there.
	if phase == "pause" and near_home and not queue.is_empty(): _next()
	if phase == "home" and _tracked < 0 and near_home:
		_tracked = index
		_home_since = clock_ms
	elif phase == "home" and index == _tracked and not near_home:
		# Left home before the hold was complete: wait for a fresh hold.
		if clock_ms - _home_since < HOLD_MS:
			_tracked = -1
			_home_since = -1.0
	if phase == "reach":
		if index == _tracked and _left_at < 0.0 and mm.distance_to(home_mm) > home_r(): _left_at = clock_ms
		if _hand():
			if _reach_ids.has(index): _hand_update()
			return
		var on_home := mm.distance_to(home_mm) <= home_r()
		if _strays.has(index):
			# Slid from outside into the beam: from here it is the reach touch.
			if not on_home and _in_beam(mm) and (_target.is_empty() or touch_mode != "finger"):
				_strays.erase(index)
				_join_target(index, mm)
			else:
				_last_stray_ms = clock_ms
		elif not _target.is_empty() and index in _target.ids:
			if not on_home and not _in_beam(mm):
				# Slid out of the beam while holding: the hold starts again once back inside.
				for i in _target.ids:
					if i != index and _contacts.has(i): _strays[i] = true
				_target = {}
				_stray(index, mm)
				return
			_target.sum += mm
			_target.n += 1


func _contact_up(index: int, mm: Vector2) -> void:
	if not _contacts.has(index): return
	_contacts.erase(index)
	if phase == "home" and index == _tracked:
		_tracked = -1
		_home_since = -1.0
	elif phase == "reach":
		if index == _tracked and _left_at < 0.0: _left_at = clock_ms
		_strays.erase(index)
		if _target.is_empty() or index not in _target.ids: return
		# Lifted before the hold was complete (for a hand: the last contact).
		var still_down: bool = _target.ids.any(func(i): return _contacts.has(i))
		if _hand() and still_down:
			_hand_update()          # the rest of the hand: still inside the beam?
			return
		if not _hand():
			_target.sum += mm
			_target.n += 1
		if clock_ms - float(_target.t0) < GHOST_MS:
			_target = {}             # a ghost, not a touch: keep waiting
		else:
			_short_tap()


## Lifted before the hold was done: not a wrong try. The patient stays on this direction,
## the beam breathes dim and bright, and the timeout starts again from here.
func _short_tap() -> void:
	Session.log_event("short_tap", {"deg": current.deg, "touch_ms": snappedf(clock_ms - float(_target.t0), 0.1)})
	_target = {}
	_short_taps += 1
	_last_tap_ms = clock_ms
	if not _tapped or _guiding:
		_tap_at = _anim
	_tapped = true
	_guiding = false


## Where the reach touch landed: the mean of its positions while it was down.
func _point() -> Vector2:
	return _target.sum / maxf(_target.n, 1) if not _target.is_empty() else home_mm


func _cluster() -> bool:
	var pts := _contacts.values().map(func(c): return c.mm)
	for p in pts:
		var n := 0
		for q in pts:
			if (p as Vector2).distance_to(q) < CLUSTER_MM: n += 1
		if n >= 3: return true
	return false


func _process(delta: float) -> void:
	clock_ms += delta * 1000.0
	_anim += delta
	_update_locks()
	_update_prompt()
	match phase:
		"home":
			if _tracked >= 0 and _home_since >= 0.0 and clock_ms - _home_since >= HOLD_MS:
				phase = "reach"
				_lit_at = clock_ms
				_play("home")
				Session.log_event("try_start", {"deg": current.deg, "practice": current.practice})
		"reach":
			if _hand_pending: _hand_update()
			# Touches outside the beam keep the try open: the patient is still trying.
			var since := maxf(_lit_at, maxf(_last_stray_ms, _last_tap_ms))
			if _target.is_empty() and _strays.is_empty() and clock_ms - since > TIMEOUT_MS: _end_try("no touch")
			elif not _target.is_empty() and clock_ms - float(_target.t0) >= REACH_HOLD_MS: _end_try("held")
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

func _end_try(reason: String) -> void:
	var deg: float = current.deg
	var touched := reason == "held"
	var m := Logic.evaluate(_point(), home_mm, deg)
	var invalid := ""
	if not touched: invalid = "no touch"
	elif _flags.get("busy", false): invalid = "table busy"
	elif _flags.get("resting_hand", false): invalid = "resting hand"
	var room := Logic.room(home_mm, deg, screen_mm())
	var t := {
		"task": "reach_map", "deg": deg, "practice": current.practice,
		"try": _try_number(deg) + 1, "valid": invalid == "", "invalid_reason": invalid, "end": reason,
		"touch_mode": touch_mode, "arm": arm, "home_mm": [snappedf(home_mm.x, 0.1), snappedf(home_mm.y, 0.1)],
		"leaned": false,         # set by the therapist's "Leaned" button
		"at_screen_edge": m.reach_mm >= room - 15.0, "room_mm": snappedf(room, 0.1),
		"contacts_max": _contacts.size(), "outside_touches": _outside, "short_taps": _short_taps,
		# Line lit -> finger off home (planning), off home -> touch (moving), touch length.
		"reaction_ms": snappedf(_left_at - _lit_at, 0.1) if _left_at >= 0.0 else null,
		"movement_ms": snappedf(float(_target.t0) - _left_at, 0.1) if touched and _left_at >= 0.0 else null,
		"touch_ms": snappedf(clock_ms - float(_target.t0), 0.1) if touched else null,
	}
	t.merge(m)
	tries.append(t)
	Session.log_trial(t)
	if not current.practice and invalid != "":
		var used: int = _repeats.get(deg, 0)
		if used < MAX_REPEATS:
			_repeats[deg] = used + 1
			queue.push_front({"deg": deg, "practice": false})
	phase = "pause"
	_pause_until = clock_ms + PAUSE_MS
	if invalid == "":
		_reward_at = _anim
		_play("good")
	else:
		_play("again")
	_reset_try()
	_update_status()


## One short sentence for the patient, at the top of the screen (away from the hand).
func _update_prompt() -> void:
	if _prompt == null: return
	var text := ""
	match phase:
		"home":
			if _tracked >= 0: text = "Hold still…"
			elif _off_home_point() != null: text = "Move your %s to the white circle" % _body_part()
			else: text = "Put your %s on the white circle" % _body_part()
		"reach":
			if not _target.is_empty(): text = "Hold it there…"
			elif _guiding: text = "Touch inside the light"
			elif _tapped: text = "Touch the light again and hold it there"
			else: text = "Reach along the light, as far as you can"
		"last_check", "closing":
			text = "Well done  ·  rest for a moment"
		"pause":
			var last: Dictionary = tries.back() if not tries.is_empty() else {}
			if not last.get("valid", false): text = "Let’s try that one again  ·  back to the white circle"
			elif last.get("practice", false): text = "Well done  ·  now back to the white circle"
			else: text = "Touch %d  ·  now back to the white circle" % int(last.get("try", 1))
	if text != _prompt.text:
		_prompt.text = text
		_prompt.reset_size()
	_prompt.visible = text != ""
	var width := get_viewport().get_visible_rect().size.x
	_prompt.position = Vector2((width - _prompt.size.x) * 0.5, 28.0)


func _try_number(deg: float) -> int:
	return tries.filter(func(x): return x.deg == deg and not x.practice and x.valid).size()


## Therapist: the patient's trunk moved forward on the last touch. The touch still
## counts (red on the map) but is left out of "arm only". Pressing again undoes it.
func mark_last_leaned() -> void:
	if phase == "last_check":
		last_leaned()
		return
	for i in range(tries.size() - 1, -1, -1):
		var t: Dictionary = tries[i]
		if t.practice: break
		if t.valid:
			t.leaned = not t.leaned
			Session.log_event("try_leaned", {"deg": t.deg, "try": t.try, "leaned": t.leaned})
			_show_notice(("Marked as leaned  ·  %s°" if t.leaned else "Leaned taken off  ·  %s°") % _deg_text(t.deg),
				"leaned" if t.leaned else "plain", t.far_mm)
			break
	_update_status()


## Therapist: the last try did not count (e.g. the patient was distracted). The touch is
## removed and that direction is done once more, right away. Returns false when there
## was no touch to remove.
func mark_last_invalid() -> bool:
	# The gear's "Invalid" while the last-touch card is up does what its "Redo" does.
	if phase == "last_check":
		last_redo()
		return true
	for i in range(tries.size() - 1, -1, -1):
		var t: Dictionary = tries[i]
		if t.practice: break
		if t.valid:
			t.valid = false
			t.invalid_reason = "therapist"
			Session.log_event("try_invalid", {"deg": t.deg, "reason": "therapist"})
			# The therapist decides, so no repeat limit here (it only stops automatic repeats).
			_repeats[t.deg] = int(_repeats.get(t.deg, 0)) + 1
			queue.push_front({"deg": t.deg, "practice": false})
			_show_notice("Touch removed  ·  %s° will be done again" % _deg_text(t.deg), "removed", t.far_mm)
			_update_status()
			return true
	_show_notice("No touch to remove", "plain", [])
	_update_status()
	return false


# ---------------------------------------------------------------- the last touch

## True when the last try was a valid scored touch (so there is something to check).
func _last_scored_valid() -> bool:
	if tries.is_empty(): return false
	var t: Dictionary = tries.back()
	return not t.practice and t.valid


## After the last touch: a small card for the therapist, so a leaned or wrong last touch
## can still be marked. Leaned, Redo or Results; without an answer the results come
## after LAST_WAIT_S.
func _ask_last() -> void:
	phase = "last_check"
	_last_until = clock_ms + LAST_WAIT_S * 1000.0
	var t: Dictionary = tries.back()
	var width := 820.0
	var card := UiKit.card(Vector2(width, 0), Color(UiKit.SURFACE, 0.94), 24)
	# Below the patient's line and the feedback line.
	card.position = Vector2((get_viewport().get_visible_rect().size.x - width) * 0.5, 170.0)
	_panel.add_child(card)
	UiKit.appear(card)
	_last_card = card
	var col := _col(14)
	card.add_child(col)
	col.add_child(UiKit.label("Last touch  ·  %s°  ·  %d mm" % [_deg_text(t.deg), roundi(t.reach_mm)], 32))
	col.add_child(UiKit.label("Was it right? Mark it as leaned, do it again, or see the results.", 22, UiKit.MUTED, 760))
	var row := _row(14)
	row.add_child(UiKit.button("Leaned", last_leaned, 220, 80, 26))
	row.add_child(UiKit.button("Redo", last_redo, 200, 80, 26))
	row.add_child(UiKit.primary(UiKit.button("Results", finish, 240, 80, 26)))
	col.add_child(row)
	_last_count = UiKit.label("Results in %d s" % int(LAST_WAIT_S), 20, UiKit.MUTED)
	col.add_child(_last_count)


func _close_last_card() -> void:
	if _last_card: _last_card.queue_free()
	_last_card = null
	_last_count = null


## Card: the last touch was leaned. The mark shows for a moment, then the results.
func last_leaned() -> void:
	if phase != "last_check": return
	phase = "closing"
	_close_last_card()
	var t: Dictionary = tries.back()
	if not t.leaned: mark_last_leaned()
	_close_at = clock_ms + CLOSE_MS


## Card: the last touch is removed and done once more; then the card asks again.
func last_redo() -> void:
	if phase != "last_check": return
	phase = "pause"
	_close_last_card()
	mark_last_invalid()
	_pause_until = clock_ms + PAUSE_MS + 900.0


# ---------------------------------------------------------------- mark feedback

## Shows what a therapist mark did: a short sentence under the patient's line, and an
## animation where the touch was (`far_mm`, may be empty).
func _show_notice(text: String, kind: String, far_mm: Array) -> void:
	_notice = {"text": text, "kind": kind, "at": _anim,
		"mm": Vector2(far_mm[0], far_mm[1]) if far_mm.size() == 2 else null}
	_notice_label.text = text
	_notice_label.reset_size()
	_notice_label.add_theme_color_override("font_color", REMOVED if kind == "removed" else (GOLD if kind == "leaned" else HOME))
	_notice_label.visible = true


func _update_notice() -> void:
	if _notice_label == null: return
	if _notice.is_empty() or phase == "results":
		_notice_label.visible = false
		return
	var age := _anim - float(_notice.at)
	if age > NOTICE_S:
		_notice = {}
		_notice_label.visible = false
		return
	_notice_label.modulate.a = 1.0 - clampf((age - (NOTICE_S - 0.5)) / 0.5, 0.0, 1.0)
	var width := get_viewport().get_visible_rect().size.x
	_notice_label.position = Vector2((width - _notice_label.size.x) * 0.5, 104.0)


## Where the marked touch was: "removed" - the point shrinks away inside a ring that
## opens and fades, with a small cross; "leaned" - a gold ring pulses out twice.
func _draw_notice() -> void:
	if _notice.is_empty() or _notice.mm == null: return
	var age := _anim - float(_notice.at)
	if age > NOTICE_S: return
	var at := _px(_notice.mm)
	var fade := 1.0 - clampf((age - (NOTICE_S - 0.6)) / 0.6, 0.0, 1.0)
	match _notice.kind:
		"removed":
			var k := clampf(age / 0.8, 0.0, 1.0)
			draw_circle(at, 14.0 * (1.0 - k), Color(GOLD, 1.0 - k), true, -1.0, true)
			draw_arc(at, 20.0 + 40.0 * k, 0, TAU, 64, Color(REMOVED, 0.9 * fade), 4.0, true)
			var c := 12.0
			draw_line(at + Vector2(-c, -c), at + Vector2(c, c), Color(REMOVED, fade), 5.0, true)
			draw_line(at + Vector2(-c, c), at + Vector2(c, -c), Color(REMOVED, fade), 5.0, true)
		"leaned":
			for i in 2:
				var k := clampf((age - i * 0.45) / 0.9, 0.0, 1.0)
				if k <= 0.0 or k >= 1.0: continue
				draw_arc(at, 18.0 + 50.0 * k, 0, TAU, 64, Color(GOLD, 0.9 * (1.0 - k)), 4.0, true)
			draw_circle(at, 12.0, Color(REMOVED, fade), true, -1.0, true)


## Therapist: this direction cannot be done now; it is marked "not yet".
func skip_direction() -> void:
	if current.is_empty() or phase in ["last_check", "closing", "results"]: return
	var deg: float = current.deg
	queue = queue.filter(func(q): return q.deg != deg)
	Session.log_event("direction_skipped", {"deg": deg})
	_next()


func _update_status() -> void:
	if _status == null: return
	if current.is_empty():
		_status.text = ""
		return
	var done := tries.filter(func(x): return not x.practice and x.valid).size()
	var last: Dictionary = tries.back() if not tries.is_empty() else {}
	_status.text = "%s  ·  %s°\nvalid tries %d of %d%s" % [
		"Practice try" if current.practice else "Scored", _deg_text(current.deg), done, Logic.DIRECTIONS.size() * TRIES,
		"\nlast touch: leaned" if last.get("leaned", false) else ""]


# ---------------------------------------------------------------- results

## Builds the result and shows "Reach check done" with Save. Nothing is saved yet.
func finish() -> void:
	if phase == "results": return
	_close_last_card()
	phase = "results"
	queue.clear()
	var per_dir := []
	var best := {}
	for deg in Logic.DIRECTIONS:
		var mine := tries.filter(func(x): return x.deg == deg and not x.practice)
		var valid := mine.filter(func(x): return x.valid)
		var arm_only := valid.filter(func(x): return not x.leaned)
		# The farthest valid touch, and the farthest one not marked "Leaned".
		var far_try := {}
		for x in valid:
			if far_try.is_empty() or x.reach_mm > far_try.reach_mm: far_try = x
		var top_arm := 0.0
		for x in arm_only: top_arm = maxf(top_arm, x.reach_mm)
		var top: float = far_try.get("reach_mm", 0.0)
		if not valid.is_empty(): best[deg] = top
		per_dir.append({"deg": deg, "reach_mm": top if not valid.is_empty() else null,
			"reach_arm_only_mm": top_arm if not arm_only.is_empty() else null,
			"farthest_leaned": far_try.get("leaned", false),
			"touches_mm": valid.map(func(x): return x.reach_mm),
			"valid_tries": valid.size(), "invalid_tries": mine.size() - valid.size(),
			"leaned": valid.filter(func(x): return x.leaned).size(),
			"at_screen_edge": valid.any(func(x): return x.at_screen_edge),
			"status": "done" if valid.size() >= 1 else "not yet"})
	var area := Logic.area_cm2(home_mm, best)
	record = {
		"arm": arm, "touch_mode": touch_mode, "position": Session.check_in.get("position", ""),
		"trunk": Session.check_in.get("trunk", ""),
		"home_mm": [snappedf(home_mm.x, 0.1), snappedf(home_mm.y, 0.1)],
		"screen_mm": [snappedf(screen_mm().x, 0.1), snappedf(screen_mm().y, 0.1)],
		"directions": per_dir,
		"reach_area_cm2": area,
		"started": _started_at, "finished": Store.now_iso(),
		"tries_total": tries.size(),
		"not_yet": per_dir.filter(func(x): return x.status == "not yet").map(func(x): return x.deg),
		"protocol": {"tries_per_direction": TRIES, "directions": Logic.DIRECTIONS, "hold_ms": HOLD_MS,
			"home_radius_mm": home_r(), "beam_deg": BEAM_DEG, "max_repeats": MAX_REPEATS},
	}
	record["previous"] = _previous()
	_saved = false
	_discard_armed = false
	_play("done")
	Session.log_event("assessment_done", {"kind": "reach_map"})
	_show_results(true)
	queue_redraw()


## Save: writes the results file and the tries file for this assessment.
func save_results() -> void:
	if _saved: return
	saved_path = Session.save_assessment("reach_map", _summary_row(), SUMMARY_FIELDS, _try_rows(), TRY_FIELDS)
	_saved = true
	_show_results()


## Don't save: the first tap asks, the second leaves without writing anything.
func discard_results() -> void:
	if not _discard_armed:
		_discard_armed = true
		_show_results()
		return
	Session.log_event("assessment_discarded", {"kind": "reach_map"})
	_leave()


## The results bar: one slim row along the bottom of the screen, under the reach map, so it
## never covers it: the gold tick, "Reach check done", the key (this time, last time) and
## Save / Don't save. `arrive`: the first time, it slides gently up into place.
## (Every touch in mm is in the saved files; it is not shown here.)
func _show_results(arrive := false) -> void:
	_clear_panel()
	_prompt.text = ""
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
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	bar.add_child(row)
	row.add_child(_gold_tick(arrive))
	var words := _col(2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(UiKit.label("Saved" if _saved else "Reach check done", 34, UiKit.TEAL if _saved else UiKit.INK))
	var who := Session.patient_code() if Session.recording() else "practice"
	var note := "Saved to %s’s record." % who if _saved else (
		"Save the results to %s’s record?" % who if Session.recording() else "Practice: results are not saved.")
	words.add_child(UiKit.label(note, 22, UiKit.MUTED))
	row.add_child(words)
	if not _previous_reach().is_empty():
		var key := _legend()
		key.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(key)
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


## How far the reach map moves up so it stays clear of the results bar (px). Only when the
## therapist placed the home spot very low; otherwise 0 and the map is at its real place.
func _map_shift(home: Vector2, dot: float) -> float:
	var bar_top := get_viewport().get_visible_rect().size.y - BAR_MARGIN - BAR_H
	return maxf(0.0, home.y + dot + 14.0 - bar_top)


func _deg_text(deg: float) -> String:
	return ("%.1f" % deg) if not is_equal_approx(deg, roundf(deg)) else str(int(deg))


## The patient's last reach map (its results row), or {}.
## Last time's reach per direction (deg -> mm, 0 for "not yet"), or {} when there is
## none or it used other lines (older results had 9 directions).
func _previous_reach() -> Dictionary:
	var prev: Dictionary = record.get("previous", {})
	var reach := {}
	for deg in Logic.DIRECTIONS:
		var key := "reach_" + _deg_text(deg).replace(".", "_")
		if not prev.has(key): return {}
		var r := str(prev[key])
		reach[deg] = float(r) if r != "" else 0.0
	return reach


## The key on the results card: this time (teal) and last time (lavender, dashed) with its date.
func _legend() -> VBoxContainer:
	var row := _col(6)
	var saved := str(record.get("previous", {}).get("saved", ""))
	for item in [["This time", LINE, false], ["Last time" + ("  ·  " + saved.substr(0, 10) if saved != "" else ""), PREVIOUS, true]]:
		var pair := _row(10)
		var swatch := Control.new()
		swatch.custom_minimum_size = Vector2(44, 28)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var colour: Color = item[1]
		var dashed: bool = item[2]
		swatch.draw.connect(func():
			swatch.draw_rect(Rect2(2, 4, 40, 20), Color(colour, 0.12 if dashed else 0.25))
			if dashed: swatch.draw_dashed_line(Vector2(2, 14), Vector2(42, 14), colour, 3.0, 8.0, true, true)
			else: swatch.draw_line(Vector2(2, 14), Vector2(42, 14), colour, 4.0, true))
		pair.add_child(swatch)
		pair.add_child(UiKit.label(item[0], 22, UiKit.MUTED))
		row.add_child(pair)
	return row


func _previous() -> Dictionary:
	if not Session.recording(): return {}
	return Patients.last_assessment(Session.patient_code(), "reach_map")


## This assessment's results row (flat: one column per direction).
func _summary_row() -> Dictionary:
	var row := {"reach_area_cm2": record.reach_area_cm2,
		"directions_done": Logic.DIRECTIONS.size() - record.not_yet.size(),
		"leaned": record.directions.reduce(func(s, x): return s + x.leaned, 0),
		"tries_total": tries.size(),
		"home_x_mm": record.home_mm[0], "home_y_mm": record.home_mm[1],
		"not_yet": " ".join(record.not_yet.map(func(d): return str(d))),
		"order": " ".join(tries.filter(func(x): return not x.practice).map(func(x): return _deg_text(x.deg))),
		"started": _started_at, "finished": record.finished}
	for d in record.directions:
		var key := _deg_text(d.deg).replace(".", "_")
		row["reach_" + key] = d.reach_mm
		row["arm_only_" + key] = d.reach_arm_only_mm
	return row


## Every try as a row of the tries file.
func _try_rows() -> Array:
	var rows := []
	for i in tries.size():
		var t: Dictionary = tries[i].duplicate()
		t.n = i + 1
		t.far_x_mm = t.far_mm[0]
		t.far_y_mm = t.far_mm[1]
		rows.append(t)
	return rows


func _leave() -> void:
	get_tree().change_scene_to_file(Session.return_scene)


# ---------------------------------------------------------------- drawing

func _px(mm: Vector2) -> Vector2:
	return Table.to_px(mm)


func _draw() -> void:
	var before_test: bool = phase in ["intro", "touch_mode", "check_in"]
	if _glass: _glass.visible = before_test
	if before_test: return
	draw_rect(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size), BG)
	var home := _px(home_mm)
	var screen := screen_mm()
	if phase == "results":
		_draw_results(home, screen)
		return
	if phase in ["intro", "touch_mode", "check_in"]: return
	var dot := (HOME_DRAW_HAND_MM if _hand() else HOME_DRAW_MM) / Table.mm_per_px()
	# Set-up: all the lines, faint.
	if phase == "setup":
		for deg in Logic.DIRECTIONS:
			draw_line(home, _px(home_mm + Logic.direction(deg) * Logic.room(home_mm, deg, screen)), FAINT, 2.0, true)
	# The line and its light beam appear only once the finger rests on home, and sweep out
	# once from home to the edge ("go out along here, all the way"); then nothing moves.
	if phase == "reach" and not current.is_empty():
		var sweep := 1.0 - pow(1.0 - clampf((clock_ms - _lit_at) / BEAM_SWEEP_MS, 0.0, 1.0), 3.0)
		var waiting := _target.is_empty()
		_draw_beam(home, screen, sweep, _guiding and waiting, _tapped and waiting and not _guiding)
		var end := _px(home_mm + Logic.direction(current.deg) * Logic.room(home_mm, current.deg, screen) * sweep)
		var line := LINE
		if _tapped and waiting and not _guiding: line = Color(LINE, 0.35 + 0.65 * _breath())
		draw_line(home, end, line, 6.0, true)
		if sweep >= 1.0: draw_circle(end, 10.0, line, true, -1.0, true)
	# The crosshairs: only while the white circle waits and a finger (or hand) is down
	# somewhere else. Not while holding home, not in the pause after a try.
	if _off_home_point() != null: _draw_crosshairs(home, dot)
	# The reach touch while it is down: a big circle fills during the 1 s hold.
	if phase == "reach" and not _target.is_empty():
		_draw_hold(_px(_point()), clampf((clock_ms - float(_target.t0)) / REACH_HOLD_MS, 0.0, 1.0), GOLD)
	# The home spot. While it waits for the finger, soft rings shrink into it ("come here").
	if (phase == "home" and _tracked < 0) or phase == "pause":
		_draw_ripples_in(home, dot)
	# A finger or hand down but not on the circle: arrows lead it there, the circle glows.
	var missed = _off_home_point()
	if missed != null:
		var glow := 0.5 + 0.5 * sin(_anim * TAU / 1.4)
		draw_circle(home, dot + 14.0 + 6.0 * glow, Color(HOME, 0.12 + 0.12 * glow), true, -1.0, true)
		_draw_way_back(_px(missed), home)
	draw_circle(home, dot, Color(HOME, 0.95 if phase != "reach" else 0.5), true, -1.0, true)
	if phase == "home" and _tracked >= 0:
		var held := clampf((clock_ms - _home_since) / HOLD_MS, 0.0, 1.0)
		draw_arc(home, dot + 10.0, -PI / 2, -PI / 2 + TAU * held, 48, GOLD, 6.0, true)
	if phase == "setup":
		draw_arc(home, dot + 22.0, 0, TAU, 48, Color(GOLD, 0.7), 3.0, true)
		draw_string(get_theme_default_font(), home + Vector2(-80, -dot - 36), "drag me", HORIZONTAL_ALIGNMENT_CENTER, 160, 22, GOLD)
	# Feedback after a try: its number (1, 2, 3) on a gold badge where it landed. It stays
	# for FEEDBACK_S (fading at the end) even when the next try has already started.
	if not tries.is_empty():
		var last: Dictionary = tries.back()
		var far := _px(Vector2(last.far_mm[0], last.far_mm[1]))
		var age := _anim - _reward_at
		if last.valid and age < FEEDBACK_S:
			var fade := clampf((FEEDBACK_S - age) / 0.3, 0.0, 1.0)
			if last.practice: draw_circle(far, 12.0, Color(GOLD, fade), true, -1.0, true)
			else: _draw_badge(_badge_spot(last), int(last.get("try", 1)), age)
		elif not last.valid and phase == "pause":
			draw_circle(far, 12.0, Color("e5674f", 0.8), true, -1.0, true)
	# The card asks about the last touch: show where it was, with a soft pulse.
	if phase == "last_check" and not tries.is_empty():
		var asked: Dictionary = tries.back()
		var at := _px(Vector2(asked.far_mm[0], asked.far_mm[1]))
		var pulse := 0.5 + 0.5 * sin(_anim * TAU / 1.6)
		draw_arc(at, 26.0 + 8.0 * pulse, 0, TAU, 64, Color(GOLD, 0.35 + 0.35 * pulse), 4.0, true)
		draw_circle(at, 12.0, GOLD, true, -1.0, true)
	_draw_notice()
	if phase in ["home", "reach", "pause", "last_check", "closing"]:
		_draw_touch_progress()
	if phase == "pause" and not tries.is_empty():
		# Guide back: arrows run from the touch to the white circle.
		var back: Dictionary = tries.back()
		_draw_way_back(_px(Vector2(back.far_mm[0], back.far_mm[1])), home)


## Where a try's number shows: on the touch for a finger; for a hand, beyond the
## fingertips along the line (a hand would cover it), kept on screen.
func _badge_spot(t: Dictionary) -> Vector2:
	var far := Vector2(t.far_mm[0], t.far_mm[1])
	if not _hand(): return _px(far)
	var at := _px(far + Logic.direction(t.deg) * BADGE_AHEAD_MM)
	var size := get_viewport().get_visible_rect().size
	return at.clamp(Vector2(80, 230), size - Vector2(80, 80))


## Three soft rings that start wide and shrink into the white circle, again and again.
func _draw_ripples_in(home: Vector2, dot: float) -> void:
	for i in 3:
		var k := fmod(_anim / 1.5 + i / 3.0, 1.0)          # 0 = wide and faint, 1 = at the circle
		var r := dot + 8.0 + 90.0 * (1.0 - k)
		var alpha := 0.55 * sin(k * PI * 0.5) * (1.0 - k * 0.3)
		draw_arc(home, r, 0, TAU, 64, Color(HOME, alpha), 3.0, true)


## The hold: a big circle around the point that fills like a clock as the hold goes on.
func _draw_hold(at: Vector2, k: float, colour: Color, alpha := 1.0) -> void:
	var hold := hold_r()
	draw_circle(at, hold, Color(HOME, 0.06 * alpha), true, -1.0, true)
	draw_arc(at, hold, 0, TAU, 96, Color(HOME, 0.22 * alpha), 4.0, true)
	if k > 0.0:
		var pts := PackedVector2Array([at])
		var steps := maxi(int(64 * k), 2)
		for i in steps + 1:
			pts.append(at + Vector2.from_angle(-PI / 2 + TAU * k * i / steps) * hold)
		draw_colored_polygon(pts, Color(colour, colour.a * 0.28))
		draw_arc(at, hold, -PI / 2, -PI / 2 + TAU * k, 96, colour, 8.0, true)
	draw_circle(at, 12.0, Color(colour, colour.a * alpha), true, -1.0, true)


## Top right: how many of the 14 touches are done, as a ring with the count inside.
func _draw_touch_progress() -> void:
	var done := tries.filter(func(x): return not x.practice and x.valid).size()
	var total := Logic.DIRECTIONS.size() * TRIES
	var at := Vector2(get_viewport().get_visible_rect().size.x - 92.0, 92.0)
	var k := float(done) / total
	draw_circle(at, 62.0, Color(0.07, 0.12, 0.16, 0.85), true, -1.0, true)
	draw_arc(at, 50.0, 0, TAU, 96, Color(HOME, 0.15), 10.0, true)
	if k > 0.0: draw_arc(at, 50.0, -PI / 2, -PI / 2 + TAU * k, 96, GOLD, 10.0, true)
	var font := get_theme_default_font()
	draw_string(font, at + Vector2(-60, 10), "%d/%d" % [done, total], HORIZONTAL_ALIGNMENT_CENTER, 120, 28, HOME)


## One gold tick, beside the results card's title. `pop`: it pops in once
## (after the card has risen), then stays still.
func _gold_tick(pop: bool) -> Control:
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tick := Control.new()
	tick.custom_minimum_size = Vector2(TICK_SIZE, TICK_SIZE)
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tick.pivot_offset = tick.custom_minimum_size * 0.5
	tick.draw.connect(func():
		var c := tick.custom_minimum_size * 0.5
		var r := TICK_SIZE * 0.5
		tick.draw_circle(c, r, GOLD, true, -1.0, true)
		tick.draw_arc(c, r - 5.0, 0, TAU, 64, Color(1, 1, 1, 0.35), 3.0, true)
		tick.draw_polyline(PackedVector2Array([c + Vector2(-0.42, 0.02) * r, c + Vector2(-0.12, 0.32) * r,
			c + Vector2(0.44, -0.28) * r]), Color("1b2a35"), r * 0.17, true))
	holder.add_child(tick)
	if pop:
		tick.scale = Vector2.ZERO
		tick.create_tween().tween_property(tick, "scale", Vector2.ONE, 0.45).set_delay(0.75) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return holder


## The try number on a gold badge: it pops in where the touch was, floats up and fades.
func _draw_badge(at: Vector2, number: int, age: float) -> void:
	var pop := clampf(age / 0.25, 0.0, 1.0)
	var k := clampf(age / FEEDBACK_S, 0.0, 1.0)
	var fade := 1.0 - clampf((k - 0.45) / 0.55, 0.0, 1.0)
	at += Vector2(0, -150.0 * (1.0 - pow(1.0 - k, 2.0)))
	var side := 112.0 * (0.6 + 0.4 * pop + 0.12 * sin(pop * PI))
	var box := Rect2(at - Vector2(side, side) * 0.5, Vector2(side, side))
	if _badges:
		var cell := _badges.get_width() / 3.0
		draw_texture_rect_region(_badges, box, Rect2((clampi(number, 1, 3) - 1) * cell, 0, cell, _badges.get_height()), Color(1, 1, 1, fade))
		return
	draw_circle(at, side * 0.5, Color(GOLD, fade), true, -1.0, true)
	draw_string(get_theme_default_font(), at + Vector2(-side * 0.5, side * 0.2), str(number),
		HORIZONTAL_ALIGNMENT_CENTER, side, int(side * 0.6), Color("1b2a35", fade))



## The light beam: a soft wedge +-BEAM_DEG around the current direction, bright at home
## and fading out towards the edge. `sweep` (0..1) is how far out it has grown.
## `guide`: a touch landed outside it. The beam then breathes brighter and its edges
## light up ("touch in here"), until a touch is inside.
func _draw_beam(home: Vector2, screen: Vector2, sweep := 1.0, guide := false, tapped := false) -> void:
	if sweep <= 0.01: return
	var glow := 0.0
	if guide:
		glow = 0.5 - 0.5 * cos((_anim - _guide_at) / GUIDE_PULSE_S * TAU)   # 0 -> 1 -> 0, starting soft
	# After a short tap the whole beam breathes, from dim to bright and back.
	var dim := 1.0
	if tapped:
		glow = _breath()
		dim = 0.35 + 0.65 * glow
	var pts := PackedVector2Array([home])
	var cols := PackedColorArray([Color(LINE, (0.32 + 0.3 * glow) * dim)])
	for i in 13:
		var a: float = current.deg - BEAM_DEG + 2.0 * BEAM_DEG * i / 12.0
		pts.append(_px(home_mm + Logic.direction(a) * Logic.room(home_mm, a, screen) * sweep))
		cols.append(Color(LINE, (0.03 + 0.1 * (1.0 - sweep) + 0.14 * glow) * dim))
	draw_polygon(pts, cols)
	if not guide: return
	# The beam's two edges, so its border is easy to see.
	var edge := Color(LINE, 0.25 + 0.55 * glow)
	draw_line(home, pts[1], edge, 3.0, true)
	draw_line(home, pts[pts.size() - 1], edge, 3.0, true)


## After a short tap: 0 (dim) -> 1 (bright) -> 0, one cycle per GUIDE_PULSE_S, starting dim.
func _breath() -> float:
	return 0.5 - 0.5 * cos((_anim - _tap_at) / GUIDE_PULSE_S * TAU)


## Which of the finger's crosshair lines are lined up with the white circle's. A line that
## locks ticks once (at most one tick a frame) and starts its lock animation; it unlocks only
## once it is clearly off again, so it does not flicker at the edge.
func _update_locks() -> void:
	var at = _crosshair_point()
	if at == null:
		_lock = {"x": UNLOCKED, "y": UNLOCKED}
		_cross_seen = false
		return
	var off := {"x": absf(at.x - home_mm.x), "y": absf(at.y - home_mm.y)}
	var ticked := false
	for axis in ["x", "y"]:
		var locked: bool = _lock[axis] != UNLOCKED
		if not locked and off[axis] <= home_r():
			if not _cross_seen:
				_lock[axis] = ALREADY
			else:
				_lock[axis] = _anim
				if not ticked: _play("tick")
				ticked = true
		elif locked and off[axis] > home_r() * UNLOCK_K:
			_lock[axis] = UNLOCKED
	_cross_seen = true


## The crosshairs, short (CROSS_MM each way) and fading towards their ends, drawn only
## while a finger (or hand) is down off the white circle that waits for it:
##   white circle  faint X and Y lines through its centre
##   on its way    a dashed crosshair follows the finger (a hand: its centre). Each line warms
##                 from teal towards gold as it nears the circle's line; when it lines up, its
##                 dashes close into a solid gold line and one soft glow runs along it
## Once the finger is on the circle both go: the gold hold ring alone shows the hold.
func _draw_crosshairs(home: Vector2, dot: float) -> void:
	var arm := (CROSS_HAND_MM if _hand() else CROSS_MM) / Table.mm_per_px()
	var gap := dot + 16.0
	var rest := {"colour": Color(HOME, 0.3), "width": 2.0, "fill": 1.0, "glow": 0.0}
	_draw_cross(home, gap, arm, rest, rest)
	var at = _crosshair_point()
	if at == null: return
	var p := _px(at)
	# Its horizontal line matches when up-down is right ("y"), its vertical one on "x".
	_draw_cross(p, hold_r() * 0.5, arm, _line_style("y", absf(p.y - home.y)), _line_style("x", absf(p.x - home.x)))


## How one of the finger's lines looks, `off` px from the circle's matching line.
func _line_style(axis: String, off: float) -> Dictionary:
	var at: float = _lock[axis]
	if at != UNLOCKED:
		var t := 10.0 if at == ALREADY else _anim - at
		return {"colour": GOLD, "width": 4.0, "fill": 0.5 + 0.5 * clampf(t / LOCK_JOIN_S, 0.0, 1.0),
			"glow": sin(clampf(t / LOCK_GLOW_S, 0.0, 1.0) * PI)}
	var near := home_r() / Table.mm_per_px()
	var w := clampf(1.0 - (off - near) / WARM_PX, 0.0, 1.0)
	var colour := LINE.lerp(GOLD, 0.6 * w)
	colour.a = 0.45 + 0.4 * w
	return {"colour": colour, "width": 2.5 + 1.5 * w, "fill": 0.5, "glow": 0.0}


## One crosshair through `at`: four arms `length` long, starting `gap` from the centre.
func _draw_cross(at: Vector2, gap: float, length: float, across: Dictionary, up: Dictionary) -> void:
	if length < 1.0: return
	for d in [Vector2.LEFT, Vector2.RIGHT]: _draw_arm(at, d, gap, length, across)
	for d in [Vector2.UP, Vector2.DOWN]: _draw_arm(at, d, gap, length, up)


## One arm, fading out towards its end. `fill`: the part of each dash period that is drawn
## (0.5 dashed .. 1 solid). `glow`: a soft wide light along it (0..1).
func _draw_arm(at: Vector2, dir: Vector2, gap: float, length: float, style: Dictionary) -> void:
	const PERIOD := 24.0
	var c: Color = style.colour
	var fill: float = style.fill
	var glow: float = style.glow
	# Solid lines (and the glow) as one polyline whose colour fades along it: no seams.
	var pts := PackedVector2Array()
	var fades := PackedFloat32Array()
	var s := 0.0
	while true:
		pts.append(at + dir * (gap + minf(s, length)))
		fades.append(1.0 - 0.85 * minf(s, length) / length)
		if s >= length: break
		s += PERIOD
	if glow > 0.01:
		var halo := PackedColorArray()
		for f in fades: halo.append(Color(c, 0.25 * glow * f))
		draw_polyline_colors(pts, halo, style.width + 10.0, true)
	if fill >= 0.99:
		var cols := PackedColorArray()
		for f in fades: cols.append(Color(c, c.a * f))
		draw_polyline_colors(pts, cols, style.width, true)
		return
	s = 0.0
	while s < length:
		draw_line(at + dir * (gap + s), at + dir * (gap + minf(s + PERIOD * fill, length)),
			Color(c, c.a * (1.0 - 0.85 * s / length)), style.width, true)
		s += PERIOD


## Guide back home: three soft chevrons running from the touch to the white circle.
func _draw_way_back(from: Vector2, home: Vector2) -> void:
	var dir := (home - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	var length := from.distance_to(home)
	if length < 80.0: return
	for i in 3:
		var k := fmod(_anim * 0.8 + i / 3.0, 1.0)
		var at := from + dir * (50.0 + (length - 100.0) * k)
		var alpha := sin(k * PI) * 0.8
		draw_polyline(PackedVector2Array([at - dir * 16.0 + side * 16.0, at, at - dir * 16.0 - side * 16.0]), Color(HOME, alpha), 5.0, true)


func _draw_results(home: Vector2, screen: Vector2) -> void:
	var font := get_theme_default_font()
	var shift := _map_shift(home, HOME_DRAW_MM / Table.mm_per_px())
	draw_set_transform(Vector2(0.0, -shift))
	for deg in Logic.DIRECTIONS:
		draw_line(home, _px(home_mm + Logic.direction(deg) * Logic.room(home_mm, deg, screen)), FAINT, 2.0, true)
	# This time: a teal area. Last time's outline goes over it (from its results file, drawn
	# from the same home spot): its own lavender shade, a dashed line and hollow dots. This
	# time's outline and dots stay on top of everything.
	var pts := PackedVector2Array([home])
	for d in record.directions:
		var r: float = d.reach_mm if d.reach_mm != null else 0.0
		pts.append(_px(home_mm + Logic.direction(d.deg) * r))
	if pts.size() >= 3: draw_colored_polygon(pts, Color(LINE, 0.22))
	var prev_reach := _previous_reach()
	if not prev_reach.is_empty():
		var old := PackedVector2Array([home])
		for deg in Logic.DIRECTIONS:
			old.append(_px(home_mm + Logic.direction(deg) * float(prev_reach[deg])))
		draw_colored_polygon(old, Color(PREVIOUS, 0.16))
		old.append(home)
		for i in old.size() - 1:
			draw_dashed_line(old[i], old[i + 1], PREVIOUS, 3.0, 12.0, true, true)
		for i in range(1, old.size() - 1):
			if prev_reach[Logic.DIRECTIONS[i - 1]] > 0.0:
				draw_circle(old[i], 7.0, BG, true, -1.0, true)
				draw_arc(old[i], 7.0, 0, TAU, 24, PREVIOUS, 2.5, true)
	if pts.size() >= 3:
		var outline := pts.duplicate()
		outline.append(home)
		draw_polyline(outline, LINE, 4.0, true)
	for i in record.directions.size():
		var d: Dictionary = record.directions[i]
		var p: Vector2 = pts[i + 1]
		draw_circle(p, 9.0, Color("e5674f") if d.farthest_leaned else GOLD, true, -1.0, true)
		var label := ("%d mm" % d.reach_mm) if d.reach_mm != null else "not yet"
		# Keep the label on screen: inside the line's end when the touch is near the edge.
		var at := p + Logic.direction(d.deg) * 46.0
		if not Rect2(Vector2(70, 20), get_viewport().get_visible_rect().size - Vector2(140, 40)).has_point(at - Vector2(0, shift)):
			at = p - Logic.direction(d.deg) * 46.0
		if absf(Logic.direction(d.deg).y) < 0.2: at.y -= 30.0     # sideways lines: label above the dot
		draw_string(font, at + Vector2(-60, 8), label, HORIZONTAL_ALIGNMENT_CENTER, 120, 22, HOME)
	draw_circle(home, HOME_DRAW_MM / Table.mm_per_px(), HOME, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
