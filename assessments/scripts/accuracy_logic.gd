extends RefCounted
## Target accuracy (task M3): the protocol and measures, as pure functions for tests.
##
## Five circles, largest to smallest, one touch each, all straight ahead (90 deg) at half the
## arm-only reach, every touch from the home spot. Finger only: a hand's or object's centre is
## not a precise point, so accuracy is not measured with them. All five are always done.
##
## The first touch is the result: inside or not, and how far from the centre it landed.
## The size for the games = the larger of
##   * the smallest circle hit (the largest circle when none was hit), and
##   * twice the average distance from the centre (ERROR_K), rounded up to a whole mm,
## so one lucky touch on a small circle does not set a size the patient cannot manage.
##
## Where a touch landed, seen from home along the direction of the target:
##   along_mm   + farther than the centre (overshoot), - short of it (undershoot)
##   across_mm  + to the patient's right of the line, - to the left
## Error = distance to the centre. Bias = the mean of along and across (aim). Spread = how
## far the touches lie from their own mean (consistency).
const Logic = preload("res://assessments/scripts/reach_logic.gd")

const DIRECTION := 90.0
## Circle diameters (mm), largest first.
const SIZES := [60.0, 40.0, 25.0, 15.0, 10.0]
const DIST_K := 0.5
const MIN_DIST_MM := 90.0
## The games' size is at least this many times the average distance from the centre.
const ERROR_K := 2.0


static func keys() -> Array:
	return [str(int(DIRECTION))]


## The distance (mm) from a reach map: "90" -> half the reach straight ahead, or null.
static func from_reach(reach_by_deg: Dictionary) -> Dictionary:
	var d := snappedf(float(reach_by_deg.get(DIRECTION, 0.0)) * DIST_K, 1.0)
	return {keys()[0]: d if d >= MIN_DIST_MM else null}


## The size for the games (mm) from the smallest circle hit (null: none) and the average
## distance from the centre (null: no touches).
static func game_size(smallest_hit, error_mean) -> float:
	var base: float = float(smallest_hit) if smallest_hit != null else SIZES[0]
	var from_error := ceilf(float(error_mean) * ERROR_K) if error_mean != null else 0.0
	return maxf(base, from_error)


## Where `land` lies from `target`, along and across the line from home in direction `deg`.
static func components(land: Vector2, target: Vector2, deg: float) -> Dictionary:
	var d := Logic.direction(deg)
	var right := Vector2(-d.y, d.x)
	var v := land - target
	return {"along_mm": snappedf(v.dot(d), 0.1), "across_mm": snappedf(v.dot(right), 0.1),
		"error_mm": snappedf(v.length(), 0.1)}


## From the touches' {"along_mm", "across_mm", "error_mm"}: mean and median error, bias
## (mean along and across) and spread (root mean square distance from their own mean).
static func summary(points: Array) -> Dictionary:
	if points.is_empty():
		return {"error_mean_mm": null, "error_median_mm": null, "along_mean_mm": null,
			"across_mean_mm": null, "spread_mm": null}
	var n := float(points.size())
	var mean := Vector2.ZERO
	var err := 0.0
	var errs := []
	for p in points:
		mean += Vector2(p.along_mm, p.across_mm)
		err += float(p.error_mm)
		errs.append(float(p.error_mm))
	mean /= n
	var sq := 0.0
	for p in points: sq += (Vector2(p.along_mm, p.across_mm) - mean).length_squared()
	errs.sort()
	var m := errs.size() / 2
	return {"error_mean_mm": snappedf(err / n, 0.1),
		"error_median_mm": snappedf(errs[m] if errs.size() % 2 == 1 else (errs[m - 1] + errs[m]) / 2.0, 0.1),
		"along_mean_mm": snappedf(mean.x, 0.1), "across_mean_mm": snappedf(mean.y, 0.1),
		"spread_mm": snappedf(sqrt(sq / n), 0.1)}
