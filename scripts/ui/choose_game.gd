extends Control
## Choose game: six skill cards, then the games of the chosen skill. Each game
## opens its own scene, and its Home button comes back here. The back arrow goes
## from a skill's games to the skill cards, and from there to the patient menu on Home.
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const HOME := "res://scenes/ui/launcher.tscn"
const ASSESSMENTS := "res://scenes/ui/assessments.tscn"

const GROUPS := ["Attention", "Memory", "Perception", "Movement", "Numbers", "Pegboard"]
## Short line under each skill's name on its page.
const LINES := ["Spot and focus", "Remember and match", "Listen, look and trace",
	"Reach and move", "Count and work out", "Place real objects on the table"]
## Which part of each skill picture stays in view when it is cropped (0 top, 1 bottom).
## Skills that need the reach check (their targets are placed in the patient's reach). The
## others are open to a patient who has not had one yet.
const NEED_REACH := ["Movement", "Pegboard"]
const FOCUS := {"Attention": 0.4, "Memory": 0.25, "Perception": 0.48, "Movement": 0.5, "Numbers": 0.42, "Pegboard": 0.38}

## Seconds until a chosen game opens. Tests set 0.
@export var transition := 0.4
var _leaving := false
## The skill whose games were last shown, so Home from a game comes back to it.
static var _last_group := -1


func _ready() -> void:
	# Attention
	_route(%FocusFinder, "res://games/cognitive/scenes/focus_finder.tscn")
	_route(%DosaMaster, "res://games/dosa/scenes/dosa_game.tscn")
	# Memory
	_route(%MemoryMeadow, "res://games/cognitive/scenes/memory_meadow.tscn")
	_route(%MelodySteps, "res://games/cognitive/scenes/melody_steps.tscn")
	# Perception
	_route(%Sounds, "res://games/sensory/scenes/sounds.tscn")
	_route(%Patterns, "res://games/sensory/scenes/patterns.tscn")
	# Planning & movement
	# Journey Home (res://games/journey/scenes/journey.tscn): coming soon
	%JourneyHome.coming_soon = true
	_route(%Ocean, "res://games/ocean_rescue/scenes/ocean_rescue.tscn")
	_route(%SeedQuest, "res://games/adventure/scenes/adventure.tscn")
	# Numbers
	_route(%QuickSums, "res://games/numbers/scenes/quick_sums.tscn")
	_route(%MarketBasket, "res://games/numbers/scenes/market_basket.tscn")
	# Pegboard: the physical boards on the screen
	_route(%ShapeMatch, "res://games/pegboard/scenes/peg_match.tscn")
	_route(%ShapeSpots, "res://games/pegboard/scenes/shape_spots.tscn")
	# Hand & Shape (res://games/pegboard/scenes/hand_and_shape.tscn): coming soon
	%HandShape.coming_soon = true

	for index in GROUPS.size():
		get_node("%" + GROUPS[index] + "Tile").pressed.connect(func(): show_group(index))
	%Back.pressed.connect(show_home)
	%BackArrow.pressed.connect(_back)
	var top: Control = %TopBar
	top.position.y = -140.0
	create_tween().tween_property(top, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _last_group >= 0 and gate() == "" and not group_locked(_last_group): show_group(_last_group)
	else: show_home()


## The skill rows.
func show_home() -> void:
	_last_group = -1
	%Shelf.hide()
	%Home.show()
	%BackArrow.show()
	%Logo.hide()
	%Title.text = _title()
	var hero := "res://assets/images/launcher/home_hero.png"
	var tiles := %Home.get_children().filter(func(item): return item is BaseButton and item.has_method("appear"))
	var why := gate()
	var heading: String = "Welcome" if why == "sign_in" else "Choose a game"
	var line: String = "Choose your number to start." if why == "sign_in" else "What would you like to practise today?"
	var state := Patients.assessment_state(Session.patient_code()) if Session.recording() else ""
	if why == "" and state == "needed":
		line = "Movement and Pegboard open after the reach check."
	elif why == "" and state == "due":
		heading = "Reach check due"
		line = "Ask your therapist when you can."
	%Hero.show_skill(heading, line, load(hero) if ResourceLoader.exists(hero) else null, 0.3)
	for index in GROUPS.size():
		get_node("%" + GROUPS[index] + "Tile").locked_note = "After the reach check" if group_locked(index) else ""
	for tile in tiles: tile.visible = why == ""
	_show_gate(why)
	if why == "":
		for index in tiles.size(): tiles[index].appear(0.1 + index * 0.08)


## True when a skill needs the reach check and this patient has not had one yet.
func group_locked(index: int) -> bool:
	if Session.practice or not Session.recording(): return false
	return GROUPS[index] in NEED_REACH and Patients.assessment_state(Session.patient_code()) == "needed"


## Why the games are closed: "sign_in" (no patient) or "" (open). Without an assessment only
## the skills that need the reach check are closed (group_locked). Practice shows every game.
func gate() -> String:
	if Session.practice or Session.recording(): return ""
	return "sign_in"


var _gate_button: Button


## One big button in place of the game tiles when no patient is chosen.
func _show_gate(why: String) -> void:
	if _gate_button:
		_gate_button.queue_free()
		_gate_button = null
	if why == "": return
	_gate_button = UiKit.tile(UiKit.PATIENT, "Choose your number", "Tap your tile to start", _go.bind(HOME), Vector2(760, 200))
	_gate_button.position = Vector2(580, 680)
	%Home.add_child(_gate_button)
	UiKit.primary(_gate_button)
	UiKit.appear(_gate_button, 0.2)


func _go(scene: String) -> void:
	get_tree().change_scene_to_file(scene)


## Back: from a skill's games to the skill cards; from the skill cards to Home.
func _back() -> void:
	if %Shelf.visible: show_home()
	else: _go(HOME)


## Only the games of one skill, with a way back.
func show_group(index: int) -> void:
	_last_group = index
	%Home.hide()
	%Shelf.show()
	%BackArrow.show()
	%Logo.hide()
	%Title.text = _title() + "   ›   " + GROUPS[index].to_upper()
	var skill: String = GROUPS[index]
	var path := "res://assets/images/launcher/skill_%s.png" % skill.to_lower()
	var games: int = get_node("%" + skill + "Tile").count
	%ShelfTitle.show_skill(skill, "%s  ·  %d games" % [LINES[index], games],
		load(path) if ResourceLoader.exists(path) else null, FOCUS[skill])
	for group in GROUPS.size():
		var shelf: Control = %Shelf.get_node(GROUPS[group])
		shelf.visible = group == index
		if group == index:
			var cards := shelf.get_children()
			for card in cards.size(): cards[card].appear(0.05 + card * 0.08)


## "SITAR", with the patient's code while a session is recorded.
func _title() -> String:
	if Session.recording(): return "SITAR   ·   " + Session.patient_code()
	if Session.practice: return "SITAR   ·   practice"
	return "SITAR"


func _route(button: Button, scene: String) -> void:
	button.pressed.connect(func(): _open(button, scene))


func _open(button: Button, scene: String) -> void:
	if _leaving: return
	_leaving = true
	if transition <= 0.0:
		get_tree().change_scene_to_file(scene)
		return
	%ClickSound.play()
	# A cream circle grows out of the chosen card.
	%Curtain.mouse_filter = MOUSE_FILTER_STOP
	%Curtain.centre = button.get_global_rect().get_center()
	var tween := create_tween()
	tween.tween_interval(transition * 0.3)
	tween.tween_property(%Curtain, "cover", 1.0, transition * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func(): get_tree().change_scene_to_file(scene))


func _toggle_fullscreen() -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and %Shelf.visible: show_home()
	elif TouchButtons.is_finger_down(event):
		get_viewport().set_input_as_handled()
		if _leaving: return
		var button := TouchButtons.button_at(self, event.position)
		if button: TouchButtons.press(button)
