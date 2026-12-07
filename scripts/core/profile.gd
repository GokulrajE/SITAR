extends RefCounted
## The patient profile: what the latest assessments say, in a form the games can use.
## Games never read assessment files themselves; they ask here.
##   reach check      -> targets stay inside the patient's reach (a share of it per level)
##   target accuracy  -> no tap target smaller than the size they hit reliably
##   touch mode       -> whole hand: no tap target under HAND_MM
##   timed reach      -> slower patients get longer windows and slower movers
## With no patient (practice mode) or no assessment yet, every answer is "no change",
## so the games play exactly as before.
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")

## Share of the reach in each direction that targets may use, per level (Easy, Medium, Hard).
## Levels beyond the third use the last share.
const SHARES := [0.6, 0.75, 0.9]
## Reach directions of the reach check (degrees; 0 = to the right, 90 = straight ahead).
const DIRECTIONS := [0.0, 30.0, 60.0, 90.0, 120.0, 150.0, 180.0]
## Smallest tap target in whole-hand mode (mm across).
const HAND_MM := 90.0
## Time to touch (cue to touch, timed reach median) that needs no slowing down. A patient
## who takes twice as long gets windows twice as long (never more than SLOWEST times).
const REF_HIT_MS := 1000.0
const SLOWEST := 2.0

## Tests (and a therapist's "play without the profile") switch it off.
static var enabled := true
static var _cache := {}
static var _cache_key := ""


## Everything at once (cached until the patient or their assessments change):
##   home      the home spot (screen px), or null
##   reach     deg -> arm-only reach (mm), empty without a reach check
##   size_mm   the target accuracy size (mm across), or 0
##   hand      true when the last assessment was done with the whole hand
##   slow      1.0 (as fast as the reference) up to SLOWEST
##   sources   which assessments, and when, for the data files
static func current() -> Dictionary:
	var id := _patient_id()
	if not enabled or id == "": return _empty()
	var reach_row := Patients.last_assessment(id, "reach_map")
	var acc_row := Patients.last_assessment(id, "target_accuracy")
	var timed_row := Patients.last_assessment(id, "timed_reach")
	var key := "%s|%s|%s|%s" % [id, reach_row.get("saved", ""), acc_row.get("saved", ""), timed_row.get("saved", "")]
	if key == _cache_key: return _cache
	var p := _empty()
	if not reach_row.is_empty() and str(reach_row.get("home_x_mm", "")) != "":
		p.home = Table.to_px(Vector2(float(reach_row.home_x_mm), float(reach_row.home_y_mm)))
		for deg in DIRECTIONS:
			var arm := str(reach_row.get("arm_only_%d" % int(deg), ""))
			var full := str(reach_row.get("reach_%d" % int(deg), ""))
			var mm := float(arm) if arm != "" else (float(full) if full != "" else 0.0)
			if mm > 0.0: p.reach[deg] = mm
		p.hand = str(reach_row.get("touch_mode", "")) == "hand"
		p.sources["reach_map"] = str(reach_row.saved)
	if str(acc_row.get("game_size_mm", "")) != "":
		p.size_mm = float(acc_row.game_size_mm)
		p.sources["target_accuracy"] = str(acc_row.saved)
	if str(timed_row.get("hit_median_ms", "")) != "":
		p.slow = slow_factor(float(timed_row.hit_median_ms))
		p.sources["timed_reach"] = str(timed_row.saved)
	_cache = p
	_cache_key = key
	return p


## True when targets can be kept inside a measured reach.
static func has_reach() -> bool:
	var p := current()
	return p.home != null and not p.reach.is_empty()


static func share(level: int) -> float:
	return SHARES[clampi(level, 0, SHARES.size() - 1)]


## The reach (mm) from home in a screen direction: the measured directions joined by
## straight lines; below the home spot the nearer side's reach is used.
static func reach_toward(deg: float) -> float:
	var reach: Dictionary = current().reach
	if reach.is_empty(): return INF
	var degs := reach.keys()
	degs.sort()
	deg = clampf(deg, 0.0, 180.0)
	if deg <= degs[0]: return reach[degs[0]]
	if deg >= degs[-1]: return reach[degs[-1]]
	for i in degs.size() - 1:
		var a: float = degs[i]
		var b: float = degs[i + 1]
		if deg >= a and deg <= b:
			return lerpf(reach[a], reach[b], (deg - a) / (b - a))
	return reach[degs[-1]]


## Whether a screen point is inside the reach share for a level.
static func reachable(at_px: Vector2, level: int) -> bool:
	if not has_reach(): return true
	var home: Vector2 = current().home
	var v := (at_px - home) * Table.mm_per_px()
	if v.length() < 1.0: return true
	var deg := rad_to_deg(atan2(-v.y, v.x))
	return v.length() <= reach_toward(deg) * share(level)


## The point itself when reachable, else the point on the same line from home at the edge
## of the reach share.
static func fit_point(at_px: Vector2, level: int) -> Vector2:
	if reachable(at_px, level): return at_px
	var home: Vector2 = current().home
	var v := (at_px - home) * Table.mm_per_px()
	var deg := rad_to_deg(atan2(-v.y, v.x))
	var limit := reach_toward(deg) * share(level)
	return home + v.normalized() * limit / Table.mm_per_px()


## A group of targets that belong together (a row of answers, a grid of cards), as their
## centres (screen px) and the size of one target. Returns the new centres: unchanged when
## all are reachable (or there is no reach check); otherwise, step by step and keeping the
## layout, the group is
##   1 moved sideways so it is centred over the home spot,
##   2 moved toward the home spot (staying on the screen),
##   3 drawn together toward the home spot, but never so far that two targets overlap.
## If it still does not fit, the closest arrangement is returned.
static func fit_layout(centres: Array, item: Vector2, level: int, screen := Vector2(1920, 1080)) -> Array:
	var pts: Array = centres.map(func(c): return Vector2(c))
	if not has_reach() or pts.is_empty() or _all_reachable(pts, level): return pts
	var home: Vector2 = current().home
	var half := item * 0.5 + Vector2(8, 8)
	pts = _moved(pts, Vector2(home.x - _box(pts).get_center().x, 0.0))
	pts = _on_screen(pts, half, screen)
	for step in 80:
		if _all_reachable(pts, level): return pts
		var box := _box(pts)
		var toward := (home - box.get_center())
		if toward.length() < 10.0: break
		var next := _on_screen(_moved(pts, toward.normalized() * 10.0), half, screen)
		if _box(next).position.is_equal_approx(box.position): break
		pts = next
	var tightest := _tightest(pts, item + Vector2(16, 16))
	var scale := 1.0
	while scale - 0.05 >= tightest and not _all_reachable(pts, level):
		scale -= 0.05
		pts = pts.map(func(c): return home + (c - home) * (scale / (scale + 0.05)))
		pts = _on_screen(pts, half, screen)
	return pts


## Like fit_layout, but when the group does not fit at full size its targets may also get
## smaller, step by step, down to the patient's smallest target (target accuracy) and never
## below SMALLEST_SHARE of the design size. Returns {centres, item}.
const SMALLEST_SHARE := 0.5
static func fit_sized(centres: Array, item: Vector2, level: int, screen := Vector2(1920, 1080)) -> Dictionary:
	var out := fit_layout(centres, item, level, screen)
	if _all_reachable(out, level): return {"centres": out, "item": item}
	var floor_px := maxf(min_target_px(), minf(item.x, item.y) * SMALLEST_SHARE)
	var size := item
	while minf(size.x, size.y) * 0.9 >= floor_px - 0.01:
		size *= 0.9
		# Smaller targets: the same layout drawn together around its centre.
		var box := _box(centres)
		var pts := centres.map(func(c): return box.get_center() + (Vector2(c) - box.get_center()) * (size.x / item.x))
		out = fit_layout(pts, size, level, screen)
		if _all_reachable(out, level): break
	return {"centres": out, "item": size}


## How many of a group's targets are outside the reach share.
static func out_of_reach(centres: Array, level: int) -> int:
	return centres.filter(func(c): return not reachable(c, level)).size()


## A single target (a spot, a dot): itself when reachable, else the reachable point on the
## line from home (kept on the screen).
static func fit_one(at_px: Vector2, level: int, radius_px := 0.0, screen := Vector2(1920, 1080)) -> Vector2:
	var p := fit_point(at_px, level)
	return p.clamp(Vector2(radius_px, radius_px), screen - Vector2(radius_px, radius_px))


static func _all_reachable(pts: Array, level: int) -> bool:
	for c in pts:
		if not reachable(c, level): return false
	return true


static func _box(pts: Array) -> Rect2:
	var box := Rect2(pts[0], Vector2.ZERO)
	for c in pts: box = box.expand(c)
	return box


static func _moved(pts: Array, by: Vector2) -> Array:
	return pts.map(func(c): return c + by)


## Moved (not squeezed) so every target is wholly on the screen.
static func _on_screen(pts: Array, half: Vector2, screen: Vector2) -> Array:
	var box := _box(pts)
	var shift := Vector2.ZERO
	if box.position.x - half.x < 0.0: shift.x = half.x - box.position.x
	elif box.end.x + half.x > screen.x: shift.x = screen.x - half.x - box.end.x
	if box.position.y - half.y < 0.0: shift.y = half.y - box.position.y
	elif box.end.y + half.y > screen.y: shift.y = screen.y - half.y - box.end.y
	return _moved(pts, shift)


## The smallest scale (toward any point) that keeps every pair of targets apart.
static func _tightest(pts: Array, room: Vector2) -> float:
	var need := 0.0
	for a in pts.size():
		for b in range(a + 1, pts.size()):
			var d: Vector2 = (pts[a] - pts[b]).abs()
			var sx := room.x / d.x if d.x > 0.5 else INF
			var sy := room.y / d.y if d.y > 0.5 else INF
			need = maxf(need, minf(sx, sy))
	return clampf(need, 0.0, 1.0)


## The smallest tap target (px across) the patient should get, or 0 for no limit.
static func min_target_px() -> float:
	var p := current()
	var mm: float = HAND_MM if p.hand else float(p.size_mm)
	return mm / Table.mm_per_px() if mm > 0.0 else 0.0


## How much longer windows and time limits should be (1 = unchanged, up to SLOWEST).
static func slow() -> float:
	return float(current().slow)


static func slow_factor(hit_median_ms: float) -> float:
	if hit_median_ms <= 0.0: return 1.0
	return clampf(hit_median_ms / REF_HIT_MS, 1.0, SLOWEST)


## What the profile set for this level, for GameParameter in sessions.csv.
static func params(level: int) -> Dictionary:
	var p := current()
	if p.sources.is_empty(): return {}
	var out := {"reach_share": share(level) if has_reach() else null,
		"min_target_mm": snappedf(min_target_px() * Table.mm_per_px(), 0.1),
		"slow": snappedf(float(p.slow), 0.01), "hand": p.hand, "from": p.sources}
	return out


static func touch_mode() -> String:
	var p := current()
	if p.sources.is_empty(): return ""
	return "hand" if p.hand else "finger"


static func _empty() -> Dictionary:
	return {"home": null, "reach": {}, "size_mm": 0.0, "hand": false, "slow": 1.0, "sources": {}}


static func _patient_id() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or not tree.root.has_node("Session"): return ""
	var session := tree.root.get_node("Session")
	return session.patient_code() if session.recording() else ""
