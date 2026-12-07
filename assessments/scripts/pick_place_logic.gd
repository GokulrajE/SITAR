extends RefCounted
## Pick and place (task M4): the layout and measures, as pure functions for tests. Table mm.
##
## The board travels from spot to spot around the workspace. The therapist stands it on the
## START spot once; after that the patient handles it: each target, once the board is
## placed on it, is where the next try starts. A spot is a direction (deg) and a share of
## the arm-only reach in that direction (the reach check), spread right and left, near and
## far, so every move goes a different way and the whole workspace is used:
##   start     90 deg 45%
##   practice  120 deg 65%
##   targets   30 deg 55%, 150 deg 50%, 60 deg 75%, 120 deg 35%, 90 deg 75%
## A spot never comes closer to home than CLEAR_MM (the resting hand and the board) and
## stays on the screen. Set once from the reach check, then kept (as the timed reach).
const Logic = preload("res://assessments/scripts/reach_logic.gd")

const START := "90_45"
const PRACTICE := "120_65"
const TARGETS := ["30_55", "150_50", "60_75", "120_35", "90_75"]
## A board is 70 mm across; its footprint on screen.
const BOARD_R_MM := 35.0
## No spot closer to home than this: the hand's home area (60 mm) and the board, with a gap.
const CLEAR_MM := 110.0
## "On target": the board's centre within this of the target's centre.
const ON_TARGET_MM := 20.0
## The board stands on the start spot when its centre is this close (set-up).
const ON_SPOT_MM := 30.0


## Every spot, in order: start, practice, the targets.
static func keys() -> Array:
	return [START, PRACTICE] + TARGETS


static func deg_of(k: String) -> float:
	return float(k.get_slice("_", 0))


## The share of the reach (0..1).
static func share_of(k: String) -> float:
	return float(k.get_slice("_", 1)) / 100.0


## Spot distances (mm) from a reach map (deg -> mm): key -> mm, or null (no reach there).
static func from_reach(reach_by_deg: Dictionary) -> Dictionary:
	var out := {}
	for k in keys():
		var d := snappedf(float(reach_by_deg.get(deg_of(k), 0.0)) * share_of(k), 1.0)
		out[k] = d if d > 0.0 else null
	return out


## A spot's distance on this screen: at least CLEAR_MM from home, the whole board on the
## screen (null when it does not fit).
static func fit(dist, room_mm: float):
	if dist == null: return null
	var d := maxf(float(dist), CLEAR_MM)
	return snappedf(d, 1.0) if d <= room_mm - BOARD_R_MM else null
