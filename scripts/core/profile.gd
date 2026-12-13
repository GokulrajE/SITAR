extends RefCounted
## The patient profile: what the latest assessments say, in a form the games can use.
## Games never read assessment files themselves; they ask here.
##   reach check      -> movement and pegboard games: targets inside the patient's reach
##                       (a share of it per level). Memory Meadow, Melody Steps, Focus
##                       Finder: cards on curved rows over 30-78% of the reach, levels
##                       locked by reach (cog_fan, cog_level_block). Quick Sums, Market Basket: answer
##                       bubbles at 40-80% of the reach (scatter). Not the perception
##                       games: their layout stays as made.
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


## ---------------------------------------------------------------- cognitive boards
## Memory Meadow, Melody Steps and Focus Finder: every card inside COG_SHARE of the reach in
## its direction (one share for all levels: a level there is harder thinking, not a longer
## reach). Below COG_MIN_REACH_MM straight ahead (arm only) no board is played by arm: the
## therapist decides. Memory Meadow's levels open with the reach ahead (8, 12, 16 cards);
## the other games' levels open when their board fits.
const COG_GAMES := ["MEMORY-MEADOW", "MELODY-STEPS", "FOCUS-FINDER"]
const COG_SHARE := 0.8
const COG_MIN_REACH_MM := 200.0
const MEMORY_REACH_MM := [200.0, 300.0, 385.0]
## Cards no smaller than this (or the target accuracy size), centres at least GAP x their
## size apart.
const COG_MIN_CARD_MM := 50.0
const COG_GAP := 1.2


## Arm-only reach straight ahead (mm), or INF without a reach check.
static func reach_ahead() -> float:
	return reach_toward(90.0) if has_reach() else INF


## Whether a screen point is inside the cognitive share of the reach.
static func cog_reachable(at_px: Vector2) -> bool:
	if not has_reach(): return true
	var home: Vector2 = current().home
	var v := (at_px - home) * Table.mm_per_px()
	if v.length() < 1.0: return true
	return v.length() <= reach_toward(rad_to_deg(atan2(-v.y, v.x))) * COG_SHARE


## The fan: cards on curved rows round the home spot, from FAN_NEAR to FAN_FAR of the reach
## in each direction (never nearer than FAN_NEAR_MM), across FAN_FROM..FAN_TO degrees, skipping
## what must stay clear. Outer rows are longer, so they hold more cards. The number of rows
## (2-5) is the one that gives the biggest cards. Positions stay the same for a level.
const FAN_NEAR := 0.3
const FAN_FAR := 0.78
const FAN_NEAR_MM := 80.0
const FAN_FROM := 15.0
const FAN_TO := 165.0


## A board of `count` cards spread over the patient's reach (the fan): {"centres" (screen px,
## far row first, each row left to right), "side" (px)}. Cards keep `own_side` when there is
## room, else they shrink (never below the smallest card or the target accuracy size). Every
## card stays inside `bounds` and off the `keep_clear` rects (the host, the HUD). {} when the
## cards do not fit. Without a reach check: the game's own layout.
static func cog_fan(count: int, own_centres: Array, own_side: float, bounds: Rect2, keep_clear := []) -> Dictionary:
	if not has_reach(): return {"centres": own_centres, "side": own_side}
	var smallest := maxf(COG_MIN_CARD_MM / Table.mm_per_px(), min_target_px())
	# The reach (mm) at every whole degree, read once (current() reads the files).
	var reach := {}
	for deg in range(int(FAN_FROM), int(FAN_TO) + 1): reach[float(deg)] = reach_toward(deg)
	var home: Vector2 = current().home
	var best := {}
	for rows in range(2, mini(5, count) + 1):
		var fan := _fan(count, rows, own_side, smallest, bounds, keep_clear, home, reach)
		if not fan.is_empty() and fan.side >= smallest - 0.01 and fan.side > best.get("side", 0.0) + 0.5:
			best = fan
	return best


## The fan with `rows` rows: the biggest cards (from `own_side` down to `smallest`) whose
## centres stay COG_GAP x their size apart. {} when even the smallest do not fit.
static func _fan(count: int, rows: int, own_side: float, smallest: float, bounds: Rect2, keep_clear: Array, home: Vector2, reach: Dictionary) -> Dictionary:
	var side := own_side
	while side >= smallest - 0.01:
		var centres := _fan_centres(count, rows, side, bounds, keep_clear, home, reach)
		if not centres.is_empty():
			var gap := INF
			for i in centres.size():
				for k in range(i + 1, centres.size()):
					gap = minf(gap, centres[i].distance_to(centres[k]))
			if gap >= side * COG_GAP - 0.5: return {"centres": centres, "side": side}
		if side <= smallest: break
		side = maxf(side * 0.95, smallest)
	return {}


## The centres for cards of `side`. In each direction the outer row lies at FAN_FAR of the
## reach, or nearer where the screen edge, the host or the HUD is in the way; the inner row
## at FAN_NEAR (at least FAN_NEAR_MM); the rows between evenly spaced. Directions without
## room for every row are skipped. Cards are spread evenly along each row, left to right.
static func _fan_centres(count: int, rows: int, side: float, bounds: Rect2, keep_clear: Array, home: Vector2, reach: Dictionary) -> Array:
	var mm := Table.mm_per_px()
	var inside := bounds.grow(-side * 0.5)
	var fits := func(p: Vector2) -> bool:
		var card := Rect2(p - Vector2.ONE * side * 0.5, Vector2.ONE * side)
		return inside.has_point(p) and not keep_clear.any(func(r): return r.intersects(card))
	# Per direction: the unit vector, the inner and the outer distance (px).
	var lanes := []
	var deg := FAN_TO
	while deg >= FAN_FROM:
		var dir := Vector2(cos(deg_to_rad(deg)), -sin(deg_to_rad(deg)))
		var near := maxf(reach[deg] * FAN_NEAR, FAN_NEAR_MM) / mm
		var far := maxf(reach[deg] * FAN_FAR / mm, near)
		while far > near and not fits.call(home + dir * far): far -= 4.0
		var room := far - near >= (rows - 1) * side * COG_GAP - 0.5
		if room and fits.call(home + dir * near) and fits.call(home + dir * far): lanes.append([dir, near, far])
		deg -= 1.0
	if lanes.is_empty(): return []
	# Each row's points along the lanes; a jump over skipped directions adds no length.
	var lines := []
	var alongs := []
	var lengths := []
	for r in rows:
		var t := 1.0 - float(r) / (rows - 1)
		var line := []
		for lane in lanes: line.append(home + lane[0] * lerpf(lane[1], lane[2], t))
		var along := [0.0]
		for i in range(1, line.size()):
			var step: float = line[i].distance_to(line[i - 1])
			along.append(along[-1] + (step if step < side * 0.5 else 0.0))
		lines.append(line)
		alongs.append(along)
		lengths.append(along[-1])
	var counts := _split(count, lengths)
	var out := []
	for r in rows:
		var line: Array = lines[r]
		var along: Array = alongs[r]
		var n: int = counts[r]
		var i := 0
		for j in n:
			var want: float = along[-1] * (j + 0.5) / n
			while i < line.size() - 1 and along[i + 1] <= want: i += 1
			out.append(line[i])
	return out


## Cards per row, in proportion to each row's length, at least one.
static func _split(count: int, fractions: Array) -> Array:
	var total := 0.0
	for f in fractions: total += f
	var counts := []
	var rests := []
	var given := 0
	for f in fractions:
		var exact: float = count * f / total
		counts.append(maxi(1, floori(exact)))
		rests.append(exact - floorf(exact))
		given += counts[-1]
	while given < count:
		var best := rests.find(rests.max())
		counts[best] += 1
		rests[best] = -1.0
		given += 1
	while given > count:
		var biggest := counts.find(counts.max())
		counts[biggest] -= 1
		given -= 1
	return counts


## Why a cognitive level cannot be played by arm: "" (it can), "short" (under the minimum
## reach) or "reach" (this level needs more reach). `fits`: whether its board fits.
static func cog_level_block(game: String, level: int, fits: bool) -> String:
	if not has_reach(): return ""
	var ahead := reach_ahead()
	if ahead < COG_MIN_REACH_MM: return "short"
	if game == "MEMORY-MEADOW" and ahead < MEMORY_REACH_MM[clampi(level, 0, 2)]: return "reach"
	return "" if fits else "reach"


## ---------------------------------------------------------------- number games
## Quick Sums and Market Basket: with a reach check the answers are bubbles at random places
## between NUM_NEAR and NUM_FAR of the reach in their direction (every level: the level is
## the sum, not the arm), so each answer is also a reach. No reach check: the answer row.
const NUM_GAMES := ["QUICK-SUMS", "MARKET-BASKET"]
const NUM_NEAR := 0.4
const NUM_FAR := 0.8
## A bubble's size (mm across), unless the target accuracy size or whole hand needs more.
const BUBBLE_MM := 75.0
## How far a floating bubble drifts from its place (mm), at most.
const FLOAT_MM := 12.0


## The bubble size (px across) for this patient.
static func bubble_px() -> float:
	return maxf(BUBBLE_MM / Table.mm_per_px(), min_target_px())


## `count` bubble centres (screen px) of `diameter` px at random inside the reach, between
## NUM_NEAR and NUM_FAR of it, not touching each other or the `keep_clear` rects, on the
## screen below `top`. The first one (the right answer) lies in the directions `first`
## (degrees, from..to), so that over a game the answers come from every side. When they do
## not fit, the near limit is halved once; [] when they still do not (or no reach check).
## `wiggle` (px): room for a bubble floating that far from its place, which then still keeps
## every rule above.
static func scatter(count: int, diameter: float, keep_clear: Array, first := Vector2(0, 180), top := 130.0,
		screen := Vector2(1920, 1080), wiggle := 0.0) -> Array:
	if not has_reach(): return []
	var mm := Table.mm_per_px()
	var home: Vector2 = current().home
	var r := diameter * 0.5 + wiggle
	for near in [NUM_NEAR, NUM_NEAR * 0.5]:
		var out := []
		var tries := 0
		while out.size() < count and tries < 600:
			tries += 1
			var sector := first if out.is_empty() and tries < 200 else Vector2(0, 180)
			var deg := randf_range(sector.x, sector.y)
			var reach := reach_toward(deg) / mm
			if NUM_FAR * reach - near * reach <= 2.0 * wiggle: continue
			var dist := randf_range(near * reach + wiggle, NUM_FAR * reach - wiggle)
			var p := home + Vector2(cos(deg_to_rad(deg)), -sin(deg_to_rad(deg))) * dist
			if p.x < r or p.x > screen.x - r or p.y < top + r or p.y > screen.y - r: continue
			if keep_clear.any(func(rect: Rect2): return p.clamp(rect.position, rect.end).distance_to(p) < r + 12.0): continue
			if out.any(func(q: Vector2): return q.distance_to(p) < diameter * 1.15 + 2.0 * wiggle): continue
			out.append(p)
		if out.size() == count: return out
	return []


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
	if game in COG_GAMES and has_reach(): out.reach_share = COG_SHARE
	if game in NUM_GAMES and has_reach():
		out.reach_share = NUM_FAR
		out.reach_near = NUM_NEAR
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
