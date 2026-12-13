extends Control
## Assessments: one picture card per assessment, three to a row on frosted glass.
## Visual search (C1) is no longer offered: selective attention (C2) records the same measures
## (it is built on visual_search.gd), plus the squares touched. Older C1 results are kept.
## Each card shows only its picture, its name and one status line:
##   "Last done 1 Dec 2026" / "Not done yet", with "· do this first" or "· due again"
##   in marigold when it matters (the words say it, not only the colour).
## Interaction: tap a card to start that assessment. The card that needs doing has a
## marigold edge (the one main action). Cards not built yet are dimmed and do nothing.
## A patient without an assessment arrives here first; Back goes to the patient's menu on Home.
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Art = preload("res://scripts/common/launcher_art.gd")

const HOME := "res://scenes/ui/launcher.tscn"
## The assessment pictures made earlier (docs/ASSESSMENT_ART_PROMPTS.md), one per task.
const PICTURES := "res://docs/images/assessment/"
## The battery (docs/SITAR_ASSESSMENT_AND_DATA_PLAN.md, section 2):
## kind (as saved), name, picture, scene ("" = not built yet).
const TASKS := [
	["reach_map", "Reach check", "as_reach_map", "res://assessments/scenes/reach_map.tscn"],
	["target_accuracy", "Target accuracy", "as_target_accuracy", "res://assessments/scenes/target_accuracy.tscn"],
	["timed_reach", "Timed reach", "as_timed_reach", "res://assessments/scenes/timed_reach.tscn"],
	["pick_place", "Pick and place", "as_pick_place", "res://assessments/scenes/pick_place.tscn"],
	["turn_board", "Turn the board", "as_turn_board", "res://assessments/scenes/turn_board.tscn"],
	["finger_control", "Finger control", "as_finger_control", ""],
	["selective_attention", "Selective attention", "as_selective_attention", "res://assessments/scenes/selective_attention.tscn"],
	["spatial_sequence", "Spatial sequence", "as_spatial_sequence", "res://assessments/scenes/spatial_sequence.tscn"],
]
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const CARD := Vector2(580, 290)
const PICTURE_SIZE := Vector2(548, 170)

## The cards, by kind (tests read them).
var cards := {}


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
	var back := UiKit.button("‹  back", go_back, 170, 68, 26)
	back.position = Vector2(24, 14)
	add_child(back)
	var who := Session.patient_code() if Session.recording() else "practice, not saved"
	var title := UiKit.label("Assessments   ·   %s" % who, 36)
	title.position = Vector2(220, 24)
	add_child(title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 24)
	grid.position = Vector2(60, 124)
	add_child(grid)
	for i in TASKS.size():
		var card := _card(TASKS[i])
		grid.add_child(card)
		UiKit.appear(card, 0.03 * i)


func _input(event: InputEvent) -> void:
	var viewport := get_viewport()
	if UiKit.handle_touch(self, event): viewport.set_input_as_handled()


## One card: picture, name, status line. A working button only when the assessment exists.
func _card(task: Array) -> Button:
	var kind: String = task[0]
	var built: bool = task[3] != ""
	var b := Button.new()
	b.custom_minimum_size = CARD
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not built
	if built: b.pressed.connect(open.bind(kind))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 16
	col.offset_top = 16
	col.offset_right = -16
	col.offset_bottom = -12
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	col.add_child(_picture(PICTURES + task[2] + ".png", PICTURE_SIZE))
	var title := UiKit.label(task[1], 30)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title)
	var status := _status(kind, built)
	var line := UiKit.label(status[0], 22, UiKit.ACCENT if status[1] else UiKit.MUTED)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(line)
	if not built:
		col.modulate = Color(1, 1, 1, 0.45)     # the card fades in, so dim its contents
	elif status[1]:
		_edge(b)
	cards[kind] = b
	return b


## [the status line, whether it needs attention]
func _status(kind: String, built: bool) -> Array:
	if not built: return ["Coming soon", false]
	if not Session.recording(): return ["Practice: not saved", false]
	var last := Patients.last_assessment(Session.patient_code(), kind)
	if last.is_empty(): return ["Not done yet  ·  do this first", true]
	var when := "Last done " + _date(str(last.get("saved", "")))
	if Patients.assessment_state(Session.patient_code(), kind) == "due": return [when + "  ·  due again", true]
	return [when, false]


## "2026-12-01 12:36:09" -> "1 Dec 2026"
func _date(saved: String) -> String:
	var parts := saved.substr(0, 10).split("-")
	if parts.size() != 3: return saved
	return "%d %s %s" % [parts[2].to_int(), MONTHS[clampi(parts[1].to_int() - 1, 0, 11)], parts[0]]


## A marigold edge around the card that needs doing.
func _edge(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var base := b.get_theme_stylebox(state) as StyleBoxFlat
		if base == null: continue
		var box := base.duplicate() as StyleBoxFlat
		box.border_color = UiKit.ACCENT
		box.set_border_width_all(4)
		b.add_theme_stylebox_override(state, box)


func _picture(path: String, frame_size: Vector2) -> Control:
	var frame := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE        # the clip mask: the picture shows where this is opaque
	style.set_corner_radius_all(18)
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


## Tap a card: that assessment starts, and comes back here when it is done.
func open(kind: String) -> void:
	for task in TASKS:
		if task[0] == kind and task[3] != "":
			Session.return_scene = scene_file_path
			get_tree().change_scene_to_file(task[3])


## Starts the reach check (used by tests and older callers).
func start_reach() -> void:
	open("reach_map")


func go_back() -> void:
	get_tree().change_scene_to_file(HOME)
