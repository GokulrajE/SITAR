extends RefCounted
## Shared touch helpers. Scenes call these from _input.
##
## is_noise() drops what the SITAR IR frame and Windows add to real touches,
## measured with the touch lab (docs/SITAR_ASSESSMENT_AND_DATA_PLAN.md, section 5):
##   * copies: Windows also sends every touch as a mouse click, and Godot turns
##     that back into a touch (emulate_touch_from_mouse). Mouse events, and the
##     touches made from them, that come within COPY_WINDOW_MS and COPY_NEAR_PX of
##     the last real touch are copies and dropped. A real mouse (a desk PC, or a
##     therapist's mouse on the table) keeps working, also after finger touches.
##     The TouchGuard autoload also stops these copies before Godot's buttons.
##   * ghost doubles: the frame sometimes reports one finger twice, a second
##     contact one frame (17 ms) later and 22-47 mm away. A touch that starts
##     within GHOST_GAP_MS and GHOST_NEAR_MM of another one is dropped, with its
##     moves and its lift.
## Do NOT use is_noise() for pegboards (legs land together) or finger-pad tasks
## (neighbouring fingers are 22 mm apart and may land together).

## A second contact this soon after another is a ghost double (ms). Frame: ~17 ms per report.
## The three filter values below can be changed in the developer settings (dev_settings.gd).
static var GHOST_GAP_MS := 40.0
## ... and this close to it (mm on the table).
static var GHOST_NEAR_MM := 50.0
## Table width the pixel distances are measured against (see PegLibrary.width_mm).
const TABLE_WIDTH_MM := 920.0

## Windows sends its mouse copy of a touch within a few ms of the finger
## lifting, at the finger's place. A mouse event this soon and this close
## to a real touch is a copy; a real mouse used later or elsewhere still works.
static var COPY_WINDOW_MS := 800.0
const COPY_NEAR_PX := 80.0

## True once a real (not emulated) touch has arrived.
static var real_touch_seen := false
static var _recent: Array[Dictionary] = []    # real touch events of the last COPY_WINDOW_MS: {"t", "pos"}
## Tests set this to replay recordings with their own clock (ms); -1 = real clock.
static var now_override := -1.0

static var _downs: Array[Dictionary] = []       # recent accepted touch-downs: {"t", "pos"}
static var _dropped: Dictionary = {}            # touch index -> true while its contact is a ghost


## True when a finger (not a copy, not a ghost double) goes down.
static func is_finger_down(event: InputEvent) -> bool:
	return event is InputEventScreenTouch and event.pressed and not is_noise(event)


## True when the event should be ignored. Safe to call several times for the same event.
static func is_noise(event: InputEvent) -> bool:
	# Several nodes may ask about the same event; decide it only once.
	if event.has_meta(&"sitar_noise"): return event.get_meta(&"sitar_noise")
	var answer := _decide(event)
	event.set_meta(&"sitar_noise", answer)
	return answer


## Forgets everything (tests, or a new scene that wants a clean start).
static func reset() -> void:
	real_touch_seen = false
	now_override = -1.0
	_recent.clear()
	_downs.clear()
	_dropped.clear()


static func _decide(event: InputEvent) -> bool:
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch:
		# Mouse clicks and moves right after a touch, where the finger was, are Windows' copies.
		if not (event is InputEventMouseButton or event is InputEventMouseMotion): return false
		return _is_copy(event.position)
	# A touch made from a mouse click: dropped only when it is a copy of a finger touch.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return _is_copy(event.position)
	real_touch_seen = true
	_recent = _recent.filter(func(r): return _now() - float(r.t) <= COPY_WINDOW_MS)
	_recent.append({"t": _now(), "pos": event.position})
	if event is InputEventScreenDrag:
		return _dropped.has(event.index)
	if not event.pressed:
		return _dropped.erase(event.index)
	var now := _now()
	_downs = _downs.filter(func(d): return now - float(d.t) <= GHOST_GAP_MS)
	var near_px := GHOST_NEAR_MM / _mm_per_px()
	for d in _downs:
		if (d.pos as Vector2).distance_to(event.position) < near_px:
			_dropped[event.index] = true
			return true
	_dropped.erase(event.index)
	_downs.append({"t": now, "pos": event.position})
	return false


## A mouse event (or a touch made from one) soon after a real touch and where one was
## (Windows puts its copy where the finger went down, also when another touch came since).
static func _is_copy(at: Vector2) -> bool:
	if not real_touch_seen: return false
	var now := _now()
	for r in _recent:
		if now - float(r.t) <= COPY_WINDOW_MS and at.distance_to(r.pos) <= COPY_NEAR_PX: return true
	return false


static func _now() -> float:
	return now_override if now_override >= 0.0 else Time.get_ticks_usec() / 1000.0


static func _mm_per_px() -> float:
	var tree := Engine.get_main_loop() as SceneTree
	var width := tree.root.get_visible_rect().size.x if tree else 1920.0
	return TABLE_WIDTH_MM / maxf(width, 1.0)


## The visible, enabled button under a point, topmost first.
static func button_at(node: Node, point: Vector2) -> BaseButton:
	var children := node.get_children()
	children.reverse()
	for child in children:
		if child is CanvasItem and not child.visible: continue
		var found := button_at(child, point)
		if found: return found
		if child is BaseButton and not child.disabled and child.get_global_rect().has_point(point): return child
	return null


static func press(button: BaseButton) -> void:
	if button.toggle_mode: button.button_pressed = not button.button_pressed
	else: button.pressed.emit()
