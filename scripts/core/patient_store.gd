extends RefCounted
## Patients, known by an ID only (no names). The therapist types the ID when
## registering, for example the hospital or study number; it is also the folder name.
##   patients.csv                      one row per patient: the tiles on the start screen
##   data/<ID>/configdata.csv          the details the device uses. Editing adds a row,
##                                     so the last row is current and the rest is history.
##   data/<ID>/assessment/<kind>.csv   one row per assessment of that kind (like PLUTO's
##                                     rom/<mechanism>-rom.csv); read here to decide whether
##                                     one is needed
##   data/<ID>/assessment/tries/<date>T<time>-<kind>-tries.csv   each assessment's tries
## Sessions, games played and raw data: see session.gd.
const Store = preload("res://scripts/core/store.gd")

const INDEX := "patients.csv"
const INDEX_FIELDS := ["patient_id", "tile_colour", "affected_arm", "registered", "last_session", "last_assessment"]
const CONFIG_FIELDS := ["patient_id", "tile_colour", "affected_arm", "gender",
	"therapy_start", "therapy_end", "seat_distance_cm",
	"registered", "updated", "device"]
const NUMBERS := ["seat_distance_cm"]
## Calm tile colours, given in turn to new patients.
const COLOURS := ["3fa7a3", "f2a541", "e5674f", "5e9bda", "9b7fd1", "7cb36b", "d98bb0", "c9a25e"]
## Patient IDs: letters, numbers and "-", starting with a letter or number.
const ID_MAX := 20
## Names Windows does not allow for a folder.
const RESERVED := ["CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
	"LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9"]
## After this many days an assessment is shown as due (optional).
const DUE_DAYS := 7


## Every patient's files are in data/<ID>, as in PLUTO and MARS.
const DATA := "data"


static func folder(id: String) -> String:
	return DATA.path_join(id)


static func config_file(id: String) -> String:
	return folder(id).path_join("configdata.csv")


## The results file of one kind of assessment: data/<ID>/assessment/<kind>.csv, one row each.
static func assessment_file(id: String, kind: String) -> String:
	return folder(id).path_join("assessment/%s.csv" % kind)


## The tries of one assessment: data/<ID>/assessment/tries/<date>T<time>-<kind>-tries.csv
static func tries_file(id: String, saved: String, kind: String) -> String:
	var stamp := saved.replace(" ", "T").replace(":", "-")
	return folder(id).path_join("assessment/tries/%s-%s-tries.csv" % [stamp, kind])


## Adds one assessment's results row to its kind's file. A newer app version may bring
## new columns: then the file is rewritten with them added at the end.
static func add_assessment(id: String, kind: String, header: Array, row: Dictionary) -> void:
	var rel := assessment_file(id, kind)
	var rows := Store.read_csv(rel)
	if rows.is_empty():
		Store.write_csv(rel, header, [row])
		return
	var columns: Array = rows[0].keys()
	var missing := header.filter(func(k): return not k in columns)
	if missing.is_empty():
		Store.append_csv(rel, columns, [row])
	else:
		rows.append(row)
		Store.write_csv(rel, columns + missing, rows)


## The index rows, one per patient, in ID order.
static func patients() -> Array:
	_move_old_folders()
	var rows := Store.read_csv(INDEX)
	rows.sort_custom(func(a, b): return str(a.patient_id) < str(b.patient_id))
	return rows


## The ID as it is stored: trimmed and in capitals.
static func clean_id(text: String) -> String:
	return text.strip_edges().to_upper()


## Why an ID cannot be used ("" when it can).
static func id_problem(text: String) -> String:
	var id := clean_id(text)
	if id == "": return "Enter the patient ID."
	if id.length() > ID_MAX: return "The ID can be at most %d characters." % ID_MAX
	var rx := RegEx.create_from_string("^[A-Z0-9][A-Z0-9-]*$")
	if rx.search(id) == null: return "Use only letters, numbers and “-”."
	if id in RESERVED: return "%s cannot be used as an ID. Please choose another." % id
	for p in patients():
		if str(p.patient_id).to_upper() == id: return "%s is already registered." % id
	return ""


## Why an ID from the NeuroDash server cannot be a folder here ("" when it can). Server IDs
## keep the server's spelling ("WhyNot"): the server matches them as written. They may also
## have "_" and small letters.
static func server_id_problem(text: String) -> String:
	var id := text.strip_edges()
	var rx := RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9_-]*$")
	if id == "" or id.length() > 40 or rx.search(id) == null or id.to_upper() in RESERVED: return "%s cannot be used here." % id
	for p in patients():
		if str(p.patient_id).to_upper() == id.to_upper(): return "%s is already registered." % id
	return ""


## Registers a patient with the ID the therapist entered: creates the folder,
## configdata.csv and the index row. Returns {} when the ID cannot be used (see id_problem).
## from_server: a patient on the NeuroDash list, logging in here for the first time.
static func create_patient(patient_id: String, info: Dictionary, from_server := false) -> Dictionary:
	if (server_id_problem(patient_id) if from_server else id_problem(patient_id)) != "": return {}
	var id := patient_id.strip_edges() if from_server else clean_id(patient_id)
	var p := info.duplicate(true)
	p.patient_id = id
	p.tile_colour = COLOURS[patients().size() % COLOURS.size()]
	p.registered = Store.now_iso()
	p.updated = p.registered
	p.device = Store.device_name()
	Store.ensure_dir(folder(id).path_join("assessment"))
	Store.ensure_dir(folder(id).path_join("sessions"))
	Store.append_csv(config_file(id), CONFIG_FIELDS, [p])
	var index := patients()
	index.append({"patient_id": id, "tile_colour": p.tile_colour, "affected_arm": p.get("affected_arm", ""),
		"registered": p.registered, "last_session": "", "last_assessment": ""})
	Store.write_csv(INDEX, INDEX_FIELDS, index)
	return load_patient(id)


## The current details (the last row of configdata.csv), numbers as numbers.
static func load_patient(id: String) -> Dictionary:
	var rows := Store.read_csv(config_file(id))
	if rows.is_empty(): return {}
	var p: Dictionary = rows[-1]
	for key in NUMBERS:
		if str(p.get(key, "")) != "": p[key] = str(p[key]).to_int()
	return p


## Saves edited details as a new row, and keeps the index in step.
static func save_patient(p: Dictionary) -> void:
	var row := p.duplicate()
	row.updated = Store.now_iso()
	row.device = Store.device_name()
	var rel := config_file(p.patient_id)
	var rows := Store.read_csv(rel)
	var columns: Array = rows[0].keys() if not rows.is_empty() else CONFIG_FIELDS
	var missing := CONFIG_FIELDS.filter(func(k): return not k in columns)
	if missing.is_empty():
		Store.append_csv(rel, columns, [row])
	else:
		# An older file without the newer columns: rewrite it with them, keeping every row.
		rows.append(row)
		Store.write_csv(rel, columns + missing, rows)
	update_index(p.patient_id, {"affected_arm": p.get("affected_arm", "")})


## A patient registered here as "WHYNOT" is "WhyNot" on the NeuroDash server, which matches IDs
## exactly: takes the server's spelling for the folder, configdata.csv and the index.
## Only the capitals may differ. Returns whether the record now has `new_id`.
static func respell(old_id: String, new_id: String) -> bool:
	if old_id == new_id: return true
	if old_id.to_upper() != new_id.to_upper() or load_patient(old_id).is_empty(): return false
	var rows := Store.read_csv(config_file(old_id))
	for r in rows: r.patient_id = new_id
	# The folder: through a temporary name, as Windows ignores a change of capitals only.
	var old_dir := Store.path(folder(old_id))
	var tmp_dir := old_dir + "~respell"
	if DirAccess.rename_absolute(old_dir, tmp_dir) != OK: return false
	if DirAccess.rename_absolute(tmp_dir, Store.path(folder(new_id))) != OK:
		DirAccess.rename_absolute(tmp_dir, old_dir)
		return false
	Store.write_csv(config_file(new_id), CONFIG_FIELDS, rows)
	# The assessment copies for the server (timepoints.gd) take the same spelling.
	var visits := Store.path("fullassessment".path_join(old_id))
	if DirAccess.dir_exists_absolute(visits) and DirAccess.rename_absolute(visits, visits + "~respell") == OK:
		DirAccess.rename_absolute(visits + "~respell", Store.path("fullassessment".path_join(new_id)))
	var index := patients()
	for entry in index:
		if entry.patient_id == old_id: entry.patient_id = new_id
	Store.write_csv(INDEX, INDEX_FIELDS, index)
	return true


## Updates fields of one patient's index row (last session, last assessment).
static func update_index(id: String, fields: Dictionary) -> void:
	var index := patients()
	for entry in index:
		if entry.patient_id == id:
			for k in fields: entry[k] = fields[k]
	Store.write_csv(INDEX, INDEX_FIELDS, index)


# ---------------------------------------------------------------- assessments

## Every assessment of a patient (each results row, with "results_file"), oldest first.
static func assessments(id: String) -> Array:
	var rows := []
	var dir := folder(id).path_join("assessment")
	for name in Store.list_files(dir):
		if not name.ends_with(".csv"): continue
		for row in Store.read_csv(dir.path_join(name)):
			row["results_file"] = name
			rows.append(row)
	rows.sort_custom(func(a, b): return str(a.get("saved", "")) < str(b.get("saved", "")))
	return rows


## The newest assessment of one kind, or {}.
static func last_assessment(id: String, kind := "reach_map") -> Dictionary:
	var rows := assessments(id).filter(func(r): return r.get("kind", "") == kind)
	return rows[-1] if not rows.is_empty() else {}


## "needed": no assessment yet, the games stay closed until it is done.
## "due":    the last one is DUE_DAYS or more old; shown, but optional.
## "ok":     recent enough.
static func assessment_state(id: String, kind := "reach_map") -> String:
	var last := last_assessment(id, kind)
	if last.is_empty(): return "needed"
	var then := Time.get_unix_time_from_datetime_string(str(last.get("saved", "")))
	return "due" if Time.get_unix_time_from_system() - then >= DUE_DAYS * 86400 else "ok"


# ---------------------------------------------------------------- older layout

static var _moved_root := ""


## Data saved before the PLUTO-style layout (Dec 2026): <ID>/ beside patients.csv, one
## results file per assessment (<date>_<time>_<kind>.csv beside <...>_tries.csv). Once per
## data folder, each such patient folder moves to data/<ID> and its assessments go into
## the new files, so earlier assessments still count. Old session files (trials.csv,
## events.csv) are kept as they are.
static func _move_old_folders() -> void:
	if _moved_root == Store.root: return
	_moved_root = Store.root
	for entry in Store.read_csv(INDEX):
		var id := str(entry.get("patient_id", ""))
		if id == "" or not Store.dir_exists(id) or Store.dir_exists(folder(id)): continue
		Store.ensure_dir(DATA)
		if DirAccess.rename_absolute(Store.path(id), Store.path(folder(id))) != OK:
			push_error("Could not move %s to %s" % [id, folder(id)])
			continue
		var dir := folder(id).path_join("assessment")
		for name in Store.list_files(dir):
			var m := RegEx.create_from_string("^(\\d{4}-\\d{2}-\\d{2})_(\\d{6})_(.+)\\.csv$").search(name)
			if m == null or name.ends_with("_tries.csv"): continue
			var found := Store.read_csv(dir.path_join(name))
			if found.is_empty(): continue
			var row: Dictionary = found[0]
			var kind := str(row.get("kind", m.get_string(3)))
			var old_tries := dir.path_join(name.trim_suffix(".csv") + "_tries.csv")
			var t := m.get_string(2)
			var saved := "%s %s:%s:%s" % [m.get_string(1), t.substr(0, 2), t.substr(2, 2), t.substr(4, 2)]
			var new_tries := tries_file(id, str(row.get("saved", saved)), kind)
			if Store.exists(old_tries):
				Store.ensure_dir(new_tries.get_base_dir())
				DirAccess.rename_absolute(Store.path(old_tries), Store.path(new_tries))
				row["file"] = new_tries.get_file()
			add_assessment(id, kind, row.keys(), row)
			DirAccess.remove_absolute(Store.path(dir.path_join(name)))
