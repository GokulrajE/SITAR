extends RefCounted
## The patient profile: what the latest assessments say, in a form the games can use.
## Games never read assessment files themselves; they ask here.
##   reach check      -> movement and pegboard games: targets inside the patient's reach
##                       (a share of it per level). Not the memory, attention, perception
##                       and number games: their layout is part of the task and stays as made.
##   target accuracy  -> tap games: no target smaller than the size they hit reliably
##   touch mode       -> whole hand: no tap target under HAND_MM
##   timed reach      -> movement games: longer windows and slower movers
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


## A single target (a spot, a dot): itself when reachable, else the reachable point on the
## line from home (kept on the screen).
static func fit_one(at_px: Vector2, level: int, radius_px := 0.0, screen := Vector2(1920, 1080)) -> Vector2:
	var p := fit_point(at_px, level)
	return p.clamp(Vector2(radius_px, radius_px), screen - Vector2(radius_px, radius_px))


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


## Which games use which part of the profile (GameName in sessions.csv).
const REACH_GAMES := ["OCEAN-RESCUE", "SEED-QUEST", "SHAPE-SPOTS"]
const SIZE_GAMES := ["MEMORY-MEADOW", "MELODY-STEPS", "FOCUS-FINDER", "QUICK-SUMS", "MARKET-BASKET"]
const SLOW_GAMES := ["DOSA-MASTER", "OCEAN-RESCUE", "SEED-QUEST"]


## What the profile set for this game and level, for GameParameter in sessions.csv: only
## what the game uses.
static func params(level: int, game := "") -> Dictionary:
	var p := current()
	if p.sources.is_empty(): return {}
	var out := {}
	if game in REACH_GAMES and has_reach(): out.reach_share = share(level)
	if game in SIZE_GAMES and min_target_px() > 0.0: out.min_target_mm = snappedf(min_target_px() * Table.mm_per_px(), 0.1)
	if game in SLOW_GAMES: out.slow = snappedf(float(p.slow), 0.01)
	if out.is_empty(): return {}
	out.hand = p.hand
	out.from = p.sources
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
