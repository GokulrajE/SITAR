extends RefCounted
## Assessments for the NeuroDash server, laid out as MARS does (HomerMARSData/fullassessment), so
## the laptop agent sends them as it sends MARS's:
##   fullassessment/<ID>/<limb>/A0/r_A0_20261208_101500/   one visit's files
##   fullassessment/<ID>/<limb>/A0.locked                  the visit is finished ("Locked on ...")
## A visit (timepoint) is the assessments of one arm saved during one login; the cognitive
## tasks (C1-C3) are not about one arm and go under "both". Timepoints are numbered A0, A1, ...
## per patient and limb. When the session ends they are locked, and the agent sends every
## locked timepoint that is new or changed (raw files only when NEURODASH_SEND_RAW=1).
## In a visit folder, per assessment kind:
##   <kind>.csv                  its results row(s), the same columns as data/<ID>/assessment/<kind>.csv
##   <date>T<time>-<kind>-tries.csv   its tries
##   raw-<kind>-<date>T<time>.csv     its raw data (the name marks it as raw for the sender)
## data/<ID>/assessment stays the patient's full record; these are copies for the server.
const Store = preload("res://scripts/core/store.gd")

const ROOT := "fullassessment"
const BOTH_KINDS := ["visual_search", "selective_attention", "spatial_sequence"]
const LIMBS := ["left", "right", "both"]


## The folder the agent is given (absolute).
static func root_abs() -> String:
	Store.ensure_dir(ROOT)
	return ProjectSettings.globalize_path(Store.path(ROOT))


## "left" / "right" for a motor assessment of that arm; "both" for the cognitive tasks (or no arm).
static func limb_for(kind: String, arm: String) -> String:
	if kind in BOTH_KINDS: return "both"
	var a := arm.strip_edges().to_lower()
	return a if a in ["left", "right"] else "both"


static func limb_dir(id: String, limb: String) -> String:
	return ROOT.path_join(id).path_join(limb)


## The timepoints of a patient and limb, in order: ["A0", "A1", ...].
static func timepoints(id: String, limb: String) -> Array:
	var rx := RegEx.create_from_string("^A(\\d{1,2})$")
	var found := []
	for name in Store.list_dirs(limb_dir(id, limb)):
		var m := rx.search(name)
		if m: found.append(m.get_string(1).to_int())
	found.sort()
	return found.map(func(n): return "A%d" % n)


static func is_locked(id: String, limb: String, tp: String) -> bool:
	return Store.exists(limb_dir(id, limb).path_join(tp + ".locked"))


## Starts a new visit: the next timepoint A<n> and its run folder. Returns the run folder.
static func open_visit(id: String, limb: String) -> String:
	var tps := timepoints(id, limb)
	var tp := "A%d" % (str(tps[-1]).substr(1).to_int() + 1 if not tps.is_empty() else 0)
	var stamp := Time.get_datetime_string_from_system(false, false).replace("-", "").replace(":", "").replace("T", "_")
	var run := limb_dir(id, limb).path_join(tp).path_join("%s_%s_%s" % [limb.substr(0, 1), tp, stamp])
	Store.ensure_dir(run)
	return run


## Adds one saved assessment to a visit: its results row, a copy of its tries, a copy of its raw file.
static func add(run: String, kind: String, header: Array, row: Dictionary, tries_rel: String, raw_rel: String) -> void:
	Store.append_csv(run.path_join("%s.csv" % kind), header, [row])
	if tries_rel != "" and Store.exists(tries_rel):
		DirAccess.copy_absolute(Store.path(tries_rel), Store.path(run.path_join(tries_rel.get_file())))
	if raw_rel != "" and Store.exists(raw_rel):
		var when := raw_rel.get_file().get_basename().right(19)        # 2026-12-08T16-48-28
		DirAccess.copy_absolute(Store.path(raw_rel), Store.path(run.path_join("raw-%s-%s.csv" % [kind, when])))


## Locks every unlocked timepoint of a patient (the visit is over). Returns the ones locked, "limb TP".
static func lock_all(id: String) -> Array:
	var locked := []
	for limb in LIMBS:
		for tp in timepoints(id, limb):
			if is_locked(id, limb, tp): continue
			var f := FileAccess.open(Store.path(limb_dir(id, limb).path_join(tp + ".locked")), FileAccess.WRITE)
			if f == null: continue
			f.store_string("Locked on %s\n" % Store.now_iso())
			f.close()
			locked.append("%s %s" % [limb, tp])
	return locked
