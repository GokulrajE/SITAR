extends Node
## One level of Journey Home. The main scene (`game`) owns the view, the hero, Kili,
## effects and input, and calls these hooks. A level ends with `finished`.

signal finished(stars: int, headline: String, line: String)

var game                     # journey.gd
var t := 0.0
## Filled while playing, written to the therapist log at the end.
var stats := {"reps": 0, "hints": 0, "reaction_s": [], "reach": []}


## True when the level runs on the chase view (road, horizon, roadside).
func uses_chase() -> bool:
	return false


func begin() -> void:
	pass


func step(_delta: float) -> void:
	pass


## Drawn above the chase view (or the empty stage) and below Kili.
func draw(_canvas: Control) -> void:
	pass


## A short single-finger tap.
func tap(_p: Vector2) -> void:
	pass


## Raw contacts, for sweeping, holding and turning by hand.
func touch(_id: int, _p: Vector2, _down: bool) -> void:
	pass


func drag(_id: int, _p: Vector2) -> void:
	pass


func board_placed(_board: String, _centre: Vector2) -> void:
	pass


## Records one movement for the therapist: where on the table and how long it took.
func record(at: Vector2, reaction := -1.0) -> void:
	stats.reps += 1
	stats.reach.append([roundi(at.x), roundi(at.y)])
	if reaction >= 0.0:
		stats.reaction_s.append(snappedf(reaction, 0.01))


func hint() -> void:
	stats.hints += 1
