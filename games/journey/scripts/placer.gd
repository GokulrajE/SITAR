extends RefCounted
## "Put something on the target": a board stood (or moved) onto it, or a hand held
## on it for HOLD seconds when no board is used. Levels feed it raw contacts and ask
## each frame which target, if any, was just filled.

const HOLD := 1.2

var holds: Dictionary = {}       # contact id -> {pos, since}
var _boards: Dictionary = {}     # board -> {pos, moved_at}


func touch(id: int, p: Vector2, down: bool, t: float) -> void:
	if down:
		holds[id] = {"pos": p, "since": t}
	else:
		holds.erase(id)


func drag(id: int, p: Vector2, t: float) -> void:
	if holds.has(id) and p.distance_to(holds[id].pos) > 60.0:
		holds[id] = {"pos": p, "since": t}


## Call once per frame with the tracker's standing boards.
func track(present: Dictionary, t: float) -> void:
	for board in _boards.keys():
		if not present.has(board):
			_boards.erase(board)
	for board in present:
		var at: Vector2 = present[board].centre
		if not _boards.has(board) or at.distance_to(_boards[board].pos) > 25.0:
			_boards[board] = {"pos": at, "moved_at": t}


## The first target filled: each target is {pos, radius, ready_at}. Returns
## [index, where, "board" or "hold"], or [] when none.
func check(targets: Array, t: float) -> Array:
	for i in targets.size():
		var target: Dictionary = targets[i]
		if target.ready_at < 0.0 or t < target.ready_at:
			continue
		for board in _boards:
			var b: Dictionary = _boards[board]
			if b.moved_at >= target.ready_at and b.pos.distance_to(target.pos) < target.radius:
				return [i, b.pos, "board"]
		for id in holds:
			var h: Dictionary = holds[id]
			if h.pos.distance_to(target.pos) < target.radius and t - h.since >= HOLD and t - target.ready_at >= HOLD:
				return [i, h.pos, "hold"]
	return []


## 0..1 progress of a hand held on a target, for drawing a hold ring.
func hold_progress(target: Dictionary, t: float) -> Array:
	var out := []
	for id in holds:
		var h: Dictionary = holds[id]
		if h.pos.distance_to(target.pos) < target.radius:
			out.append([h.pos, clampf((t - maxf(h.since, target.ready_at)) / HOLD, 0.0, 1.0)])
	return out
