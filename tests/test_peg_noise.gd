extends SceneTree
## Touch test's noise check: one board put down ten times, driven by simulated contacts.
## Never writes the real files (persist = false).
var PegTest  # loaded in run(): its script needs the app autoloads, which exist by then
## Board A of the 70v2 set (mm from the board centre).
const LEGS := [Vector2(15.6, 13.3), Vector2(-20.3, 2.7), Vector2(18.2, -17.4)]
const SPOT := Vector2(600, 500)
var failed := false


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, what: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", what)


## The board's legs on screen: turned by deg, each leg moved by its own offset (mm), plus
## frame jitter of up to jitter mm every frame.
func legs(s, deg: float, offsets: Array, jitter: float) -> Array:
	var k: float = 1.0 / s._mm()
	var out := []
	for i in 3:
		var p: Vector2 = LEGS[i] + offsets[i] + Vector2(randf_range(-jitter, jitter), randf_range(-jitter, jitter))
		out.append(SPOT + (p * k).rotated(deg_to_rad(deg)))
	return out


func frames(s, secs: float, deg := 0.0, offsets := [], jitter := 0.0) -> void:
	var t := 0.0
	while t < secs:
		if offsets.is_empty():
			s._pts.clear()
		else:
			var l := legs(s, deg, offsets, jitter)
			for i in 3:
				s._pts[i] = l[i]
		s._process(0.05)
		t += 0.05


func place_times(s, n: int, wander: float, jitter: float) -> void:
	for p in n:
		var off := []
		for i in 3:
			off.append(Vector2(randf_range(-wander, wander), randf_range(-wander, wander)))
		frames(s, 1.3, p * 31.0, off, jitter)
		frames(s, 0.2)


func run() -> void:
	PegTest = load("res://device_tools/scripts/peg_test.gd")
	seed(11)
	# the summary on its own
	var r: Dictionary = PegTest.noise_summary([[30.0, 37.0, 43.0], [31.0, 37.0, 44.0], [32.0, 37.0, 42.0]], 5.0)
	check(r.mean == [31.0, 37.0, 43.0], "mean %s" % [r.mean])
	check(r.worst == [1.0, 0.0, 1.0] and r.spread == [2.0, 0.0, 2.0], "worst/spread %s %s" % [r.worst, r.spread])
	check(r.verdict.begins_with("GOOD"), "1 mm is good")
	check(PegTest.noise_summary([[30.0, 37, 43], [36.0, 37, 43]], 5.0).verdict.begins_with("OK"), "3 mm (of 5) is OK")
	check(PegTest.noise_summary([[30.0, 37, 43], [40.0, 37, 43]], 5.0).verdict.begins_with("NOISY"), "5 mm is noisy")

	var s = load("res://device_tools/scenes/peg_test.tscn").instantiate()
	s.persist = false
	get_root().add_child(s)
	await process_frame
	s._patterns = {}

	# a steady frame: ten placements, each read only once and only after a lift
	s._toggle_noise()
	check(s._noise_on, "check started")
	place_times(s, 10, 0.3, 0.3)
	check(not s._noise_on, "stops after ten")
	check(s._noise_runs.size() == 10, "ten placements: %d" % s._noise_runs.size())
	var g = PegTest.noise_summary(s._noise_runs, 5.0)
	check(g.verdict.begins_with("GOOD"), "steady frame is GOOD: %s %s" % [g.worst, g.verdict])
	check(absf(g.mean[0] - 30.9) < 1.0 and absf(g.mean[2] - 43.4) < 1.0, "sides read right: %s" % [g.mean])
	check(s._info.text.contains("noise check: 10 of 10"), "panel shows the result")

	# a board already on the glass when it starts: it must be lifted first
	frames(s, 0.5, 0.0, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	s._toggle_noise()
	check(s._noise_runs.is_empty() and s._noise_wait_lift, "waits for a lift")
	frames(s, 1.5, 0.0, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	check(s._noise_runs.is_empty(), "the board already down does not count")
	frames(s, 0.2)
	frames(s, 1.3, 0.0, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	check(s._noise_runs.size() == 1, "counts after the lift: %d" % s._noise_runs.size())

	# a second board on the glass pauses it
	var two := legs(s, 0.0, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], 0.0)
	frames(s, 0.2)
	for t in 30:
		for i in 3:
			s._pts[i] = two[i]
			s._pts[10 + i] = two[i] + Vector2(300, 0)
		s._process(0.05)
	check(s._noise_runs.size() == 1, "two boards: nothing counted")
	s._toggle_noise()
	check(not s._noise_on, "stop")

	# a noisy frame: legs land up to 4 mm from where they should
	frames(s, 0.2)
	s._toggle_noise()
	place_times(s, 10, 4.0, 0.5)
	var n = PegTest.noise_summary(s._noise_runs, 5.0)
	check(s._noise_runs.size() == 10 and n.verdict.begins_with("NOISY"), "noisy frame is NOISY: %d runs %s %s" % [s._noise_runs.size(), n.worst, n.verdict])

	s.queue_free()
	print("FAIL: noise check" if failed else "PASS: touch test noise check (summary, ten placements, lift first, one board only, noisy frame)")
	quit(1 if failed else 0)
