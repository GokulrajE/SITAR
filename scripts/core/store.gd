extends RefCounted
## CSV files under one root folder: the local Documents/SITAR (never the OneDrive
## Documents folder, which Windows may sync to the cloud). Tests point `root`
## somewhere else. Paths passed in are relative to the root.
##
## Layout, like PLUTO and MARS (see docs/SITAR_ASSESSMENT_AND_DATA_PLAN.md):
##   device.csv                  this table: device name, screen size, app version
##   patients.csv                one row per patient (the start screen's tiles)
##   data/<PatientID>/...        everything of one patient (patient_store.gd, session.gd)
##
## Every file has one header row. Like PLUTO's files, a file may start with "preheader"
## lines such as ":Device: SITAR" before it; read_csv skips them. Lists and dictionaries
## are written as JSON text.

static var root := default_root()


## <user profile>/Documents/SITAR on this PC. On Windows the system "Documents"
## folder is often redirected into OneDrive, so the profile folder is used instead.
static func default_root() -> String:
	var profile := OS.get_environment("USERPROFILE")
	if profile == "": profile = OS.get_environment("HOME")
	if profile != "" and DirAccess.dir_exists_absolute(profile.path_join("Documents")):
		return profile.path_join("Documents").path_join("SITAR")
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	return docs.path_join("SITAR") if docs != "" else "user://SITAR"


static func path(rel: String) -> String:
	return root.path_join(rel)


static func ensure_dir(rel: String) -> void:
	DirAccess.make_dir_recursive_absolute(path(rel))


static func exists(rel: String) -> bool:
	return FileAccess.file_exists(path(rel))


static func dir_exists(rel: String) -> bool:
	return DirAccess.dir_exists_absolute(path(rel))


# ---------------------------------------------------------------- CSV

## All rows as dictionaries (header -> text).
static func read_csv(rel: String) -> Array:
	var rows := []
	var f := FileAccess.open(path(rel), FileAccess.READ) if exists(rel) else null
	if f == null: return rows
	var header := _header(f)
	while not f.eof_reached():
		var cells := f.get_csv_line()
		if cells.size() == 1 and cells[0] == "": continue
		var row := {}
		for i in header.size(): row[header[i]] = cells[i] if i < cells.size() else ""
		rows.append(row)
	f.close()
	return rows


## A file's ":Key: value" lines (PLUTO's preheader), as a dictionary.
static func read_preheader(rel: String) -> Dictionary:
	var out := {}
	var f := FileAccess.open(path(rel), FileAccess.READ) if exists(rel) else null
	if f == null: return out
	while not f.eof_reached():
		var line := f.get_line()
		if not line.begins_with(":"): break
		var at := line.find(":", 1)
		if at > 0: out[line.substr(1, at - 1)] = line.substr(at + 1).strip_edges()
	return out


## Writes the whole file through a temporary file, so a crash never leaves half a file.
## `preheader` (key -> value) is written first, one ":Key: value" line each.
static func write_csv(rel: String, header: Array, rows: Array, preheader := {}) -> bool:
	ensure_dir(rel.get_base_dir())
	var target := path(rel)
	var tmp := target + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Cannot write " + tmp)
		return false
	_store_preheader(f, preheader)
	f.store_csv_line(PackedStringArray(header))
	for row in rows: f.store_csv_line(_cells(header, row))
	f.close()
	if FileAccess.file_exists(target): DirAccess.remove_absolute(target)
	return DirAccess.rename_absolute(tmp, target) == OK


## Appends rows. A new file gets `preheader` and `header`; an existing file keeps its own.
static func append_csv(rel: String, header: Array, rows: Array, preheader := {}) -> bool:
	if rows.is_empty(): return true
	ensure_dir(rel.get_base_dir())
	var p := path(rel)
	var columns := header
	var f: FileAccess
	if FileAccess.file_exists(p):
		f = FileAccess.open(p, FileAccess.READ_WRITE)
		if f: columns = Array(_header(f))
	else:
		f = FileAccess.open(p, FileAccess.WRITE)
		if f:
			_store_preheader(f, preheader)
			f.store_csv_line(PackedStringArray(header))
	if f == null:
		push_error("Cannot append to " + p)
		return false
	f.seek_end()
	for row in rows: f.store_csv_line(_cells(columns, row))
	f.close()
	return true


## Lines of plain text added at the end (the app log).
static func append_text(rel: String, lines: PackedStringArray) -> bool:
	ensure_dir(rel.get_base_dir())
	var p := path(rel)
	var f := FileAccess.open(p, FileAccess.READ_WRITE) if FileAccess.file_exists(p) else FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		push_error("Cannot append to " + p)
		return false
	f.seek_end()
	for line in lines: f.store_line(line)
	f.close()
	return true


## The header row, after any ":Key: value" lines.
static func _header(f: FileAccess) -> PackedStringArray:
	while not f.eof_reached():
		var at := f.get_position()
		var line := f.get_line()
		if not line.begins_with(":"):
			f.seek(at)
			return f.get_csv_line()
	return PackedStringArray()


static func _store_preheader(f: FileAccess, preheader: Dictionary) -> void:
	for key in preheader: f.store_line(":%s: %s" % [key, cell(preheader[key])])


static func _cells(header: Array, row: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for key in header: out.append(cell(row.get(key, null)))
	return out


## One value as CSV text.
static func cell(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL: return ""
		TYPE_BOOL: return "yes" if v else "no"
		TYPE_FLOAT: return str(snappedf(v, 0.01))
		TYPE_ARRAY, TYPE_DICTIONARY: return JSON.stringify(v)
		TYPE_VECTOR2: return "%.1f;%.1f" % [v.x, v.y]
	return str(v)


# ---------------------------------------------------------------- device

const DEVICE_FIELDS := ["device", "screen_width_mm", "screen_px", "app_version", "updated"]


## The name of this table (the Windows computer name).
static func device_name() -> String:
	for key in ["COMPUTERNAME", "HOSTNAME"]:
		var v := OS.get_environment(key)
		if v != "": return v
	return "SITAR"


## Writes device.csv: which table this data folder belongs to.
static func write_device(screen_width_mm: float, screen_px: Vector2) -> void:
	write_csv("device.csv", DEVICE_FIELDS, [{"device": device_name(), "screen_width_mm": screen_width_mm,
		"screen_px": "%dx%d" % [screen_px.x, screen_px.y],
		"app_version": ProjectSettings.get_setting("application/config/version", ""), "updated": now_iso()}])


# ---------------------------------------------------------------- misc

static func list_files(rel: String) -> PackedStringArray:
	return DirAccess.get_files_at(path(rel)) if dir_exists(rel) else PackedStringArray()


static func list_dirs(rel: String) -> PackedStringArray:
	return DirAccess.get_directories_at(path(rel)) if dir_exists(rel) else PackedStringArray()


## Deletes the whole root folder. Only for tests.
static func wipe() -> void:
	_remove_tree(ProjectSettings.globalize_path(root))


static func _remove_tree(abs_path: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_path): return
	for f in DirAccess.get_files_at(abs_path): DirAccess.remove_absolute(abs_path.path_join(f))
	for d in DirAccess.get_directories_at(abs_path): _remove_tree(abs_path.path_join(d))
	DirAccess.remove_absolute(abs_path)


static func now_iso() -> String:
	return Time.get_datetime_string_from_system(false, true)


static func today() -> String:
	return Time.get_date_string_from_system()
