extends SceneTree
## Replays the touch lab recordings (tests/data/touch_lab, made on the SITAR table)
## through the shared touch filters and checks the double-tap and ghost fixes.
## Run:  godot --headless --path . --script tests/test_touch_filter.gd
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")
const TouchGuard = preload("res://scripts/common/touch_guard.gd")
const DATA := "res://tests/data/touch_lab/"
const MM_PER_PX := 920.0 / 1920.0


func _initialize() -> void:
	call_deferred("run")


## Recorded events; index 0 marks Godot's emulated copies in these recordings.
func load_events(file: String) -> Array:
	var events := []
	for line in FileAccess.get_file_as_string(DATA + file).split("\n", false):
		var row: Dictionary = JSON.parse_string(line)
		if row.has("e"): events.append(row)
	return events


func to_event(row: Dictionary) -> InputEvent:
	var e: InputEvent
	if row.e == "m":
		e = InputEventScreenDrag.new()
	else:
		e = InputEventScreenTouch.new()
		e.pressed = row.e == "d"
	e.index = int(row.i)
	e.position = Vector2(row.x, row.y) / MM_PER_PX
	e.device = InputEvent.DEVICE_ID_EMULATION if int(row.i) == 0 else 0
	return e


## Touch-downs that TouchButtons lets through.
func taps_through_buttons(file: String) -> int:
	TouchButtons.reset()
	var accepted := 0
	for row in load_events(file):
		TouchButtons.now_override = row.t
		if TouchButtons.is_finger_down(to_event(row)): accepted += 1
	TouchButtons.reset()
	return accepted


## Touches that TouchGuard confirms, and the most contacts it saw at once.
func touches_through_guard(file: String) -> Dictionary:
	var guard := TouchGuard.new()
	var confirmed := [0]
	guard.touch_began.connect(func(_i, _p): confirmed[0] += 1)
	var busy := [false]
	guard.table_busy.connect(func(b): if b: busy[0] = true)
	for row in load_events(file):
		if int(row.i) == 0: continue          # emulated copies never reach the filter
		var now := int(row.t)
		guard.confirm(now)
		var at := Vector2(row.x, row.y) / MM_PER_PX
		match row.e:
			"d": guard.press(int(row.i), at, now)
			"m": guard.move(int(row.i), at)
			"u": guard.release(int(row.i), now)
	guard.free()
	return {"confirmed": confirmed[0], "busy": busy[0]}


func file_for(scenario: String) -> String:
	var found := ""
	for f in DirAccess.get_files_at(DATA):
		if f.ends_with(scenario + ".jsonl"): found = f   # the last (longest) recording
	return found


func run() -> void:
	var taps := file_for("finger_taps")
	# 12 real taps, 2 of them followed by a ghost double, plus 10 emulated copies.
	var raw_downs := load_events(taps).filter(func(r): return r.e == "d").size()
	assert(raw_downs == 22, "the recording has 22 touch-downs (12 real + 10 copies)")
	assert(taps_through_buttons(taps) == 10, "only the 10 real taps count: no copies, no ghost doubles")
	assert(touches_through_guard(taps).confirmed == 10, "TouchGuard confirms the same 10 taps")
	print("PASS: finger taps: 22 touch-downs -> 10 taps")

	# A mouse click still works on a desk PC (no real touch seen yet) ...
	TouchButtons.reset()
	var click := InputEventMouseButton.new()
	click.pressed = true
	assert(not TouchButtons.is_noise(click), "mouse works before any real touch")
	# ... but once the frame is used, Windows' mouse copies are dropped.
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.index = 5
	assert(not TouchButtons.is_noise(touch))
	var copy := InputEventMouseButton.new()
	copy.pressed = true
	assert(TouchButtons.is_noise(copy), "mouse copy dropped after a real touch")
	# Asking twice about the same event gives the same answer.
	assert(not TouchButtons.is_noise(touch), "same event, same answer")
	# A therapist's mouse on the table: a click elsewhere, or later, still counts, also as the
	# touch Godot makes from it; the touch made from a copy does not.
	var emulated_copy := InputEventScreenTouch.new()
	emulated_copy.pressed = true
	emulated_copy.device = InputEvent.DEVICE_ID_EMULATION
	assert(TouchButtons.is_noise(emulated_copy), "the touch made from a copy is dropped")
	var elsewhere := InputEventMouseButton.new()
	elsewhere.pressed = true
	elsewhere.position = Vector2(900, 500)
	assert(not TouchButtons.is_noise(elsewhere), "a mouse click away from the finger works")
	var mouse_touch := InputEventScreenTouch.new()
	mouse_touch.pressed = true
	mouse_touch.device = InputEvent.DEVICE_ID_EMULATION
	mouse_touch.position = Vector2(900, 500)
	assert(TouchButtons.is_finger_down(mouse_touch), "and so does the touch made from it")
	TouchButtons.now_override = TouchButtons._now() + TouchButtons.COPY_WINDOW_MS + 100.0
	var later := InputEventScreenTouch.new()
	later.pressed = true
	later.device = InputEvent.DEVICE_ID_EMULATION
	assert(TouchButtons.is_finger_down(later), "a mouse click where the finger was, a second later, works")
	TouchButtons.reset()
	print("PASS: mouse copies dropped; a real mouse keeps working on the table")

	# The forearm and the sleeve fill the frame: the table is reported busy.
	assert(touches_through_guard(file_for("forearm")).busy, "forearm makes the table busy")
	assert(touches_through_guard(file_for("sleeve")).busy, "sleeve makes the table busy")
	assert(not touches_through_guard(taps).busy, "finger taps never make the table busy")
	print("PASS: forearm and sleeve make the table busy")

	# For the record: what each recording looks like through both filters.
	for f in DirAccess.get_files_at(DATA):
		var downs := load_events(f).filter(func(r): return r.e == "d" and int(r.i) != 0).size()
		var g := touches_through_guard(f)
		print("  %-36s real downs %3d   buttons %3d   guard %3d   busy %s" % [f, downs, taps_through_buttons(f), g.confirmed, g.busy])
	quit()
