extends Node

## IR touch frame filter, autoloaded as "TouchGuard".
##
## Values measured on the SITAR table with the touch lab (Nov 30, 2026; see
## docs/SITAR_ASSESSMENT_AND_DATA_PLAN.md, section 5):
##   * the frame reports about 60 times a second (one report every ~17 ms)
##   * real finger taps last 68-102 ms; ghosts last 33-35 ms (2 reports)
##   * a ghost double starts one report after a real contact, 22-47 mm away
##   * a resting palm shows as up to 10 flickering contacts close together
##   * the frame reports at most 10 contacts at once
##
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")

## Rules:
##   0. Windows' mouse copies of touches are stopped before Godot's buttons see them.
##   1. Emulated touches that are Windows' copies of a finger are dropped; a real mouse
##      click (desk PC, therapist's mouse) is kept and confirmed at once.
##   2. A touch is confirmed after CONFIRM_MS; one that ends sooner is noise.
##   3. A touch that starts within GHOST_GAP_MS and GHOST_NEAR_MM of another is a
##      ghost double of that finger and is never confirmed.
##      (Distance alone is not used: finger pads are only 22 mm apart.)
##   4. HAND_CLUSTER or more raw contacts within CLUSTER_MM form a resting hand.
##   5. BUSY_CONTACTS or more raw contacts means the table is not clear.

## A touch must last this long to be confirmed (2 frame reports).
const CONFIRM_MS := 35
## Kept for older callers: touches shorter than this are noise.
const GHOST_MS := 50
const GHOST_GAP_MS := 40
const GHOST_NEAR_MM := 50.0
const CLUSTER_MM := 100.0
const HAND_CLUSTER := 3
const BUSY_CONTACTS := 8
## Table width used to turn pixels into millimetres.
const TABLE_WIDTH_MM := 920.0

## In use: the constants above, or the developer settings (dev_settings.gd apply()).
var confirm_ms := CONFIRM_MS
var ghost_gap_ms := GHOST_GAP_MS
var ghost_near_mm := GHOST_NEAR_MM

# --- internal state ---

# Raw touches straight from Godot: index -> {pos, began (ms)}
var _raw: Dictionary = {}

# Confirmed touches exposed to game code: logical_id -> Vector2
var touches: Dictionary = {}

var _next_id: int = 0

# Maps raw index -> logical_id (-1 = ghost, never confirmed)
var _raw_to_logical: Dictionary = {}

var _real_touch_seen := false
var _busy := false

signal touch_began(index: int, position: Vector2)
signal touch_moved(index: int, position: Vector2)
signal touch_ended(index: int, position: Vector2)
signal touch_count_changed(count: int)
## Emitted when the table becomes busy (BUSY_CONTACTS or more) and when it clears.
signal table_busy(busy: bool)


func _input(event: InputEvent) -> void:
	# Windows' mouse copy of a touch arrives after the finger lifts. By then a button may
	# have changed the screen, and the copy would click whatever is now under the finger
	# (e.g. "back" on a skill page, then the skill tile that sits in the same place on
	# the home screen). _input runs before Godot's buttons, so stop the copies here.
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and TouchButtons.is_noise(event):
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag): return
	var copy := TouchButtons.is_noise(event)    # also remembers when and where the last real touch was
	var mouse := event.device == InputEvent.DEVICE_ID_EMULATION
	if mouse:
		if copy: return
	else:
		_real_touch_seen = true
	var now := Time.get_ticks_msec()
	if event is InputEventScreenTouch:
		if event.pressed:
			press(event.index, event.position, now)
			if mouse: confirm(now + confirm_ms)     # a mouse click needs no noise filter
		else: release(event.index, now)
	else:
		move(event.index, event.position)


func _process(_delta: float) -> void:
	confirm(Time.get_ticks_msec())


# --- the filter, callable with any clock so tests can replay recordings ---

func press(idx: int, pos: Vector2, now: int) -> void:
	var near_px := ghost_near_mm / mm_per_px()
	var ghost := false
	for other in _raw.values():
		if now - int(other.began) <= ghost_gap_ms and pos.distance_to(other.pos) < near_px:
			ghost = true
			break
	_raw[idx] = {pos = pos, began = now}
	if ghost: _raw_to_logical[idx] = -1
	_update_busy()


func move(idx: int, pos: Vector2) -> void:
	if idx in _raw: _raw[idx].pos = pos
	var lid: int = _raw_to_logical.get(idx, -1)
	if lid >= 0:
		touches[lid] = pos
		touch_moved.emit(lid, pos)


func confirm(now: int) -> void:
	for idx in _raw.keys():
		if idx in _raw_to_logical: continue
		if now - int(_raw[idx].began) < confirm_ms: continue
		var lid := _next_id
		_next_id += 1
		_raw_to_logical[idx] = lid
		touches[lid] = _raw[idx].pos
		touch_began.emit(lid, _raw[idx].pos)
		touch_count_changed.emit(touches.size())


func release(idx: int, _now: int) -> void:
	var lid: int = _raw_to_logical.get(idx, -2)
	_raw_to_logical.erase(idx)
	if lid >= 0:
		touches.erase(lid)
		touch_ended.emit(lid, _raw[idx].pos if idx in _raw else Vector2.ZERO)
		touch_count_changed.emit(touches.size())
	# Unconfirmed (shorter than CONFIRM_MS) or ghost touches end silently.
	_raw.erase(idx)
	_update_busy()


func _update_busy() -> void:
	var busy := _raw.size() >= BUSY_CONTACTS
	if busy != _busy:
		_busy = busy
		table_busy.emit(busy)


# --- helpers for game scripts ---

func mm_per_px() -> float:
	var width := get_viewport().get_visible_rect().size.x if is_inside_tree() else 1920.0
	return TABLE_WIDTH_MM / maxf(width, 1.0)


func get_touch_count() -> int:
	return touches.size()


func get_touch_position(logical_id: int) -> Vector2:
	return touches.get(logical_id, Vector2.ZERO)


func get_all_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for v in touches.values():
		out.append(v)
	return out


## True while the table has too many contacts to trust (a forearm, a sleeve, objects).
func is_table_busy() -> bool:
	return _busy


## True when HAND_CLUSTER or more raw contacts lie within CLUSTER_MM of each other:
## a palm, fist or forearm resting on the glass.
func has_hand_cluster() -> bool:
	var near_px := CLUSTER_MM / mm_per_px()
	var points: Array = _raw.values().map(func(r): return r.pos)
	for p in points:
		var n := 0
		for q in points:
			if (p as Vector2).distance_to(q) < near_px: n += 1
		if n >= HAND_CLUSTER: return true
	return false


## Forgets all contacts (e.g. after the window lost focus and missed some lifts).
func reset() -> void:
	_raw.clear()
	_raw_to_logical.clear()
	touches.clear()
	_update_busy()
	touch_count_changed.emit(0)
