extends RefCounted
## Reach map measures, in table millimetres. Pure functions, so tests can check them.
##
## Directions: 0 deg = to the patient's right, 90 deg = straight ahead (away from
## the patient), 180 deg = to the left. The patient sits at the bottom of the screen,
## so "ahead" is towards smaller y.

const DIRECTIONS := [0.0, 30.0, 60.0, 90.0, 120.0, 150.0, 180.0]
## Test order: straight ahead first, then alternating outwards.
const ORDER := [90.0, 60.0, 120.0, 30.0, 150.0, 0.0, 180.0]
## The home spot is fixed (decided Dec 10, 2026): in the middle of the table, this far from
## the patient's edge (mm), the same in every assessment, so every result is measured from
## the same place. The patient sits centred in front of it.
const HOME_EDGE_MM := 90.0


static func fixed_home(screen_mm: Vector2) -> Vector2:
	return Vector2(screen_mm.x * 0.5, screen_mm.y - HOME_EDGE_MM)


static func direction(deg: float) -> Vector2:
	var r := deg_to_rad(deg)
	return Vector2(cos(r), -sin(r))


## Measures one try: the patient touched `point`. Reach is the distance along the
## line from home; lateral is how far beside the line the touch landed.
static func evaluate(point: Vector2, home: Vector2, deg: float) -> Dictionary:
	var d := direction(deg)
	var normal := Vector2(-d.y, d.x)
	return {
		"reach_mm": snappedf(maxf((point - home).dot(d), 0.0), 0.1),
		"lateral_mm": snappedf(absf((point - home).dot(normal)), 0.1),
		"far_mm": [snappedf(point.x, 0.1), snappedf(point.y, 0.1)],
	}


## True when `point` lies inside the light beam: within `half_deg` of the direction,
## seen from home. The beam is the region the patient has to touch in.
static func in_beam(point: Vector2, home: Vector2, deg: float, half_deg: float) -> bool:
	var v := point - home
	if v.length() < 1e-6: return false
	var angle := rad_to_deg(atan2(-v.y, v.x))
	return absf(wrapf(angle - deg, -180.0, 180.0)) <= half_deg


## Area of the reach map (cm2): the polygon from home through the farthest
## point of each direction, in order. Missing directions count as 0.
static func area_cm2(home: Vector2, reach_by_deg: Dictionary) -> float:
	var pts: Array = [home]
	for deg in DIRECTIONS:
		pts.append(home + direction(deg) * float(reach_by_deg.get(deg, 0.0)))
	var twice := 0.0
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		twice += a.x * b.y - b.x * a.y
	return snappedf(absf(twice) / 2.0 / 100.0, 0.1)


## How far the screen lets a line run from home before the edge (mm).
static func room(home: Vector2, deg: float, screen_mm: Vector2, margin := 10.0) -> float:
	var d := direction(deg)
	var best := INF
	if d.x > 1e-6: best = minf(best, (screen_mm.x - margin - home.x) / d.x)
	if d.x < -1e-6: best = minf(best, (margin - home.x) / d.x)
	if d.y < -1e-6: best = minf(best, (margin - home.y) / d.y)
	if d.y > 1e-6: best = minf(best, (screen_mm.y - margin - home.y) / d.y)
	return maxf(best, 0.0)
