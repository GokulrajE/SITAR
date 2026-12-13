extends RefCounted
## The cognitive assessments' fixed layouts and scores (tasks C1-C3). No scene code here.
##
## The field: one fixed rectangle on the table, the same for every patient and every time, so
## the results compare week to week (docs/SITAR_ASSESSMENT_AND_DATA_PLAN.md, "Fixed protocol").
## Table mm, x to the right, y towards the patient (the patient sits at the bottom edge).
## Zones: left / middle / right (thirds of the field) x far / near (halves). The patient's left
## is the screen's left.
##
## C1 visual search:      24 circles, 4 in each zone, on a jittered 6 x 4 grid (fixed seed).
## C2 selective attention: 12 circles and 12 squares on another jittered 6 x 4 grid, 2 + 2 in
##                         each zone (fixed seed).
## C3 spatial sequence:   9 stones (Corsi-style, irregular), sequences of 2 to 9 stones, two
##                         per length, fixed; the test stops after both tries at one length
##                         are wrong.

## The field (mm): centred across the screen, from FIELD_FAR to FIELD_NEAR from the top edge.
const FIELD_W := 640.0
const FIELD_FAR := 150.0
const FIELD_NEAR := 440.0
const COLS := 6
const ROWS := 4
## The items (mm across). Big enough for a finger or a hand, the same every time.
const ITEM_MM := 40.0
const STONE_MM := 56.0
const SEARCH_SEED := 20261209
const ATTENTION_SEED := 20261210
const SEQUENCE_SEED := 20261211
const ZONES := ["left_far", "middle_far", "right_far", "left_near", "middle_near", "right_near"]
## The stones (0..1 across the field, 0 = far, 1 = near): a loose, irregular pattern with no
## rows or columns, like the Corsi blocks.
const STONES := [Vector2(0.08, 0.20), Vector2(0.30, 0.05), Vector2(0.62, 0.16), Vector2(0.90, 0.08),
	Vector2(0.20, 0.55), Vector2(0.47, 0.45), Vector2(0.80, 0.50), Vector2(0.10, 0.92), Vector2(0.58, 0.88)]
const FIRST_LENGTH := 2
const LAST_LENGTH := 9
const TRIES_PER_LENGTH := 2


## The field's rectangle (mm) on a screen `screen_mm` wide.
static func field(screen_mm: Vector2) -> Rect2:
	var left := (screen_mm.x - FIELD_W) * 0.5
	return Rect2(left, FIELD_FAR, FIELD_W, minf(FIELD_NEAR, screen_mm.y - 60.0) - FIELD_FAR)


## The zone of a point: "left_far" ... "right_near".
static func zone(p: Vector2, f: Rect2) -> String:
	var u := clampf((p.x - f.position.x) / f.size.x, 0.0, 0.9999)
	var side: String = ["left", "middle", "right"][int(u * 3.0)]
	return side + ("_near" if p.y >= f.get_center().y else "_far")


## Items on a jittered grid: [{"id", "mm": Vector2, "zone", "shape"}], `shapes` per cell in
## grid order ("circle" for all when empty). Fixed by `seed`.
static func grid(f: Rect2, seed: int, shapes: Array = []) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var cell := Vector2(f.size.x / COLS, f.size.y / ROWS)
	var jitter := cell * 0.5 - Vector2.ONE * (ITEM_MM * 0.5 + 8.0)
	var items := []
	for r in ROWS:
		for c in COLS:
			var centre := f.position + cell * Vector2(c + 0.5, r + 0.5)
			var p := centre + Vector2(rng.randf_range(-jitter.x, jitter.x), rng.randf_range(-jitter.y, jitter.y))
			var id := items.size()
			items.append({"id": id, "mm": p, "zone": zone(p, f), "shape": shapes[id] if id < shapes.size() else "circle"})
	return items


## C1: 24 circles.
static func search_items(screen_mm: Vector2) -> Array:
	return grid(field(screen_mm), SEARCH_SEED)


## C2: 12 circles and 12 squares, two of each in every zone. Each zone is a 2 x 2 block of
## cells; its two circles are picked by the seed.
static func attention_items(screen_mm: Vector2) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = ATTENTION_SEED
	var shapes := []
	shapes.resize(COLS * ROWS)
	for zr in 2:
		for zc in 3:
			var cells := []
			for dr in 2:
				for dc in 2: cells.append((zr * 2 + dr) * COLS + zc * 2 + dc)
			# A fixed shuffle (Fisher-Yates on the seeded generator).
			for i in range(cells.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp = cells[i]
				cells[i] = cells[j]
				cells[j] = tmp
			for k in cells.size(): shapes[cells[k]] = "circle" if k < 2 else "square"
	return grid(field(screen_mm), ATTENTION_SEED + 1, shapes)


## C3: the nine stones (mm).
static func stones(screen_mm: Vector2) -> Array:
	var f := field(screen_mm)
	var pad := STONE_MM * 0.5
	var inner := Rect2(f.position + Vector2.ONE * pad, f.size - Vector2.ONE * pad * 2.0)
	return STONES.map(func(s): return inner.position + inner.size * s)


## C3: the fixed sequences, {length: [[stone, ...], [stone, ...]]}. No stone twice in one
## sequence, and no two stones in a row that are next to each other in the list.
static func sequences() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEQUENCE_SEED
	var out := {}
	for n in range(FIRST_LENGTH, LAST_LENGTH + 1):
		out[n] = []
		for t in TRIES_PER_LENGTH:
			var pool := range(STONES.size())
			for i in range(pool.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp = pool[i]
				pool[i] = pool[j]
				pool[j] = tmp
			out[n].append(pool.slice(0, n))
	return out


## The practice sequence (two stones, not one of the scored ones).
static func practice_sequence() -> Array:
	return [4, 2]


## How many places of `response` differ from `sequence` (a missing touch counts too).
static func order_errors(sequence: Array, response: Array) -> int:
	var errors := 0
	for i in sequence.size():
		if i >= response.size() or int(response[i]) != int(sequence[i]): errors += 1
	return errors + maxi(0, response.size() - sequence.size())


## C3 scores from the scored tries [{"length", "correct"}]:
##   span         the longest length with at least one correct try (0: none)
##   correct      correct tries
##   total_score  span x correct (the Corsi "total score")
static func span_scores(tries: Array) -> Dictionary:
	var span := 0
	var correct := 0
	for t in tries:
		if t.correct:
			correct += 1
			span = maxi(span, int(t.length))
	return {"span": span, "correct_tries": correct, "total_score": span * correct}


## True when the test is over: both tries at the latest length were wrong, or the longest
## length is done.
static func span_over(tries: Array) -> bool:
	if tries.is_empty(): return false
	var n := int(tries.back().length)
	var at := tries.filter(func(t): return int(t.length) == n)
	if at.size() < TRIES_PER_LENGTH: return false
	return at.all(func(t): return not t.correct) or n >= LAST_LENGTH


## C1/C2: found per zone and the centre of cancellation (Rorden and Karnath 2010): the mean
## across-position of the found targets, -1 (field's left edge) to +1 (right edge), minus that
## of all targets. About 0 with no side bias; positive when targets on the left are missed
## (the found ones lie to the right), negative when the right side is missed.
static func cancel_scores(targets: Array, found_ids: Dictionary, f: Rect2) -> Dictionary:
	var per_zone := {}
	for z in ZONES: per_zone[z] = {"found": 0, "total": 0}
	var all_u := 0.0
	var found_u := 0.0
	for t in targets:
		var u: float = (t.mm.x - f.get_center().x) / (f.size.x * 0.5)
		all_u += u
		per_zone[t.zone].total += 1
		if found_ids.has(t.id):
			per_zone[t.zone].found += 1
			found_u += u
	var n := found_ids.size()
	var coc = null
	if n > 0 and not targets.is_empty(): coc = snappedf(found_u / n - all_u / targets.size(), 0.01)
	var side := {}
	for s in ["left", "middle", "right"]:
		side[s] = per_zone[s + "_far"].found + per_zone[s + "_near"].found
	return {"per_zone": per_zone, "found_left": side.left, "found_middle": side.middle,
		"found_right": side.right, "left_right_diff": side.right - side.left, "centre_of_cancellation": coc}
