extends RefCounted
## Timed reach (task M2): the targets and measures, as pure functions so tests can check them.
##
## 14 targets: the reach map's 7 directions x near and far. Each target's distance is set ONCE,
## from the patient's reach map (near = NEAR_K, far = FAR_K of the arm-only reach in that
## direction), and then copied from the previous timed reach every later time, so the
## times stay comparable week to week. Directions and angles: see reach_logic.gd.
const Logic = preload("res://assessments/scripts/reach_logic.gd")

const BANDS := ["near", "far"]
const NEAR_K := 0.4
const FAR_K := 0.8
## A target closer than this to home is not tested ("not yet"): it would touch the home spot.
const MIN_DIST_MM := 70.0
## The fixed order and the waits before each cue come from these seeds, so every patient
## and every week gets the same sequence (fixed protocol).
const ORDER_SEED := 2026
const FORE_SEED := 7
## The wait on home before the target lights up (ms): unpredictable, so the patient cannot
## start early by guessing. Drawn from this range, in steps of 50 ms.
const FORE_MIN_MS := 800.0
const FORE_MAX_MS := 1600.0


## "60_far": the key of a target, used in column names.
static func key(deg: float, band: String) -> String:
	return "%d_%s" % [int(deg), band]


## Every target key, in direction order.
static func keys() -> Array:
	var out := []
	for deg in Logic.DIRECTIONS:
		for band in BANDS: out.append(key(deg, band))
	return out


static func deg_of(k: String) -> float:
	return float(k.get_slice("_", 0))


static func band_of(k: String) -> String:
	return k.get_slice("_", 1)


## Target distances (mm) from a reach map: key -> mm, or null when that target cannot be
## tested (no reach in that direction, or too close to home).
static func from_reach(reach_by_deg: Dictionary) -> Dictionary:
	var out := {}
	for deg in Logic.DIRECTIONS:
		var r := float(reach_by_deg.get(deg, 0.0))
		for band in BANDS:
			var d := snappedf(r * (NEAR_K if band == "near" else FAR_K), 1.0)
			out[key(deg, band)] = d if d >= MIN_DIST_MM else null
	return out


## A distance kept on the screen: the whole target circle must fit before the edge.
static func fit(dist, room_mm: float, target_r_mm: float):
	if dist == null: return null
	var d := minf(float(dist), room_mm - target_r_mm)
	return snappedf(d, 1.0) if d >= MIN_DIST_MM else null


## The tested keys in the fixed, shuffled order.
static func order(tested: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = ORDER_SEED
	var out := tested.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


## The wait before the cue of try `n` (ms), the same for try n every time.
static func foreperiod(n: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = FORE_SEED
	var v := 0.0
	for i in n + 1:
		v = FORE_MIN_MS + 50.0 * rng.randi_range(0, int((FORE_MAX_MS - FORE_MIN_MS) / 50.0))
	return v


## The median of the numbers in `values` (nulls skipped), or null when there are none.
static func median(values: Array):
	var v := values.filter(func(x): return x != null).map(func(x): return float(x))
	if v.is_empty(): return null
	v.sort()
	var m := v.size() / 2
	return snappedf(v[m] if v.size() % 2 == 1 else (v[m - 1] + v[m]) / 2.0, 0.1)
