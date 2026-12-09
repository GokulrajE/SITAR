extends Node
## Autoload "Session": which patient is practising, and their data files, laid out like
## PLUTO and MARS (Documents/PLUTO/data/<ID>). In <data folder>/data/<ID>/:
##   configdata.csv                                   patient details (patient_store.gd)
##   sessions/sessions.csv                            one row per game played (a "trial")
##   rawdata/raw-sess03-trial002-DOSA-MASTER-RIGHT.csv   that game's raw data
##   rawdata/assess-sess03-reach_map-2026-12-07T10-30-15.csv   an assessment's raw data
##   assessment/<kind>.csv                            one row per assessment of that kind
##   assessment/tries/2026-12-07T10-30-15-<kind>-tries.csv     that assessment's tries
##   applog/2026-12-07T10-15-00-sess03-application.log         what happened, one line each
## and a copy of each saved assessment in <data folder>/fullassessment/<ID>/<limb>/A<n>/, one
## timepoint per login, locked when the session ends, for the NeuroDash server (timepoints.gd).
## A session starts when the patient taps their tile and ends with "done" (or when the app
## closes). Its number (sess03) counts the sessions in which games were played: a login
## with only an assessment (or nothing) does not use up a number, so the next one gets the
## same number. Practice mode ("try without saving") records nothing.
##
## Games are recorded by the shared game shell: begin_trial() when a level starts,
## end_trial() when it ends. The game itself only reports what happens in it:
## target_shown(), target_hit(), target_missed(), game_state(), set_player().
## Every row of a raw file is in table millimetres and seconds.
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
const Table = preload("res://scripts/core/table.gd")
const Profile = preload("res://scripts/core/profile.gd")
const Timepoints = preload("res://scripts/core/timepoints.gd")

signal changed
## A trial's row was written to the patient's sessions.csv (NeuroDash uploads it).
signal trial_saved(patient_id: String)
## A recorded session ended: the patient logged out, another one logged in, or the app closed.
signal session_ended(patient_id: String, ended_by: String)

const FLUSH_SECONDS := 1.0
## Moving games (a boat, a hero) get a STATE row this often, with the player's position.
const STATE_SECONDS := 0.05
## sessions.csv: PLUTO's columns, with SITAR's arm and touch mode in place of the robot's.
const SESSION_FIELDS := ["SessionNumber", "DateTime", "TrialNumberDay", "TrialNumberSession", "TrialType",
	"TrialStartTime", "TrialStopTime", "TrialRawDataFile", "Arm", "TouchMode", "GameName", "GameLevel",
	"GameParameter", "GameDuration", "ActiveSeconds", "EndedBy", "SuccessRate", "ReactionTime", "MoveTime",
	"CurrentTargets", "CurrentHits", "CurrentMisses", "CummulativeTargets", "CummulativeHits",
	"CummulativeMisses", "CurrentStar", "CummulativeStars", "Device", "AppVersion", "MmPerPx"]
## A raw file's columns. Event: TOUCH_DOWN / TOUCH_MOVE / TOUCH_UP, TARGET, HIT, MISS, STATE,
## PAUSE, RESUME, START, END, TRY (an assessment's try), EVENT (anything else).
const RAW_FIELDS := ["DeviceRunTime", "RowNumber", "Event", "TouchId", "TouchX", "TouchY", "Contacts",
	"GamePlayerX", "GamePlayerY", "GameTargetX", "GameTargetY", "GameTargetR", "GameState",
	"TargetNumber", "HitNumber", "MissNumber", "Annotation", "Misc"]
## The first columns of an assessment's results file; each kind adds its own after these.
const ASSESSMENT_FIELDS := ["saved", "kind", "session", "device", "arm", "touch_mode", "position", "trunk",
	"seat_distance_cm", "setup", "file", "raw_file", "table", "mm_per_px", "app_version"]

var patient := {}
var practice := false
## "sess03" while a session is recorded, "" otherwise.
var session_id := ""
var session_number := 0
## The therapist's check-in, asked at the start of an assessment.
var check_in := {}
## Scene to return to after an assessment.
var return_scene := "res://scenes/ui/choose_game.tscn"
## From the patient profile (finger / hand); written with every game played.
var touch_mode := ""

var _applog := ""
var _log_lines: PackedStringArray = []
var _flush_in := FLUSH_SECONDS
var _scene := ""
## The open raw file (a game played, or an assessment), or "".
var _raw := ""
var _raw_rows: Array = []
var _row_no := 0
var _contacts := {}
var _trial := {}
var _assessment_kind := ""
var _player := Vector2.INF
var _state := ""
var _state_in := 0.0
var _trial_in_session := 0
## This login's visit folder per limb (fullassessment/<ID>/<limb>/A<n>/<run>), made on the first save.
var _visits := {}
## The timepoints locked when the last session ended ("left A1", ...): sent to the server.
var last_locked: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# ---------------------------------------------------------------- state

## True while a patient session is being recorded (not practice mode).
func recording() -> bool:
	return session_id != ""


func patient_code() -> String:
	return str(patient.get("patient_id", ""))


## The patient's folder, data/<ID>.
func folder() -> String:
	return Patients.folder(patient_code())


## Practice: games work, nothing is saved.
func start_practice() -> void:
	if recording(): end("practice")
	patient = {}
	practice = true
	changed.emit()


## Starts a recorded session for a patient (they tapped their tile).
func start(id: String) -> void:
	if recording(): end("new session")
	patient = Patients.load_patient(id)
	practice = false
	check_in = {}
	session_number = next_session_number(id)
	session_id = "sess%02d" % session_number
	_trial_in_session = 0
	_visits = {}
	Store.ensure_dir(Patients.folder(id).path_join("sessions"))
	Store.ensure_dir(Patients.folder(id).path_join("rawdata"))
	_applog = Patients.folder(id).path_join("applog/%s-%s-application.log" % [_stamp(), session_id])
	var screen := get_viewport().get_visible_rect().size
	Store.write_device(Table.WIDTH_MM, screen)
	_log("session_start", {"session": session_id, "device": Store.device_name(), "table": Table.id(),
		"mm_per_px": snappedf(Table.mm_per_px(), 0.0001), "screen_px": "%dx%d" % [screen.x, screen.y],
		"app_version": _version()})
	Patients.update_index(id, {"last_session": Store.today()})
	changed.emit()


## Ends the session: closes a game or assessment still open and the app log.
func end(ended_by := "done") -> void:
	if not recording(): return
	if trial_open(): end_trial(-1, "session ended")
	_close_raw()
	# The visit is over: its assessments (and any left unlocked by a crash) are ready to send.
	last_locked = Timepoints.lock_all(patient_code())
	_log("session_end", {"ended_by": ended_by, "locked": last_locked})
	_flush()
	session_ended.emit(patient_code(), ended_by)
	session_id = ""
	session_number = 0
	check_in = {}
	_visits = {}
	_applog = ""
	changed.emit()


## Ends the session (or practice) and forgets the patient: back to the start screen.
func finish(ended_by := "done") -> void:
	end(ended_by)
	patient = {}
	practice = false
	changed.emit()


## The session number of the last row of sessions.csv + 1 (1 when there is none). Rows are
## only written for games played, so a session with only an assessment (or nothing) does
## not use up a number.
static func next_session_number(id: String) -> int:
	var rows := Store.read_csv(Patients.folder(id).path_join("sessions/sessions.csv"))
	return (str(rows[-1].get("SessionNumber", "0")).to_int() if not rows.is_empty() else 0) + 1


# ---------------------------------------------------------------- games played (trials)

func trial_open() -> bool:
	return not _trial.is_empty()


## A game level starts (the shell calls this): opens its raw file.
## `game` is the game's name, e.g. "Dosa Master" (written as DOSA-MASTER); `params` the
## settings it was played with (written to GameParameter).
func begin_trial(game: String, level: int, level_name := "", params := {}) -> void:
	if not recording(): return
	if trial_open(): end_trial(-1, "restarted")
	_close_raw()
	_trial_in_session += 1
	var key := game_key(game)
	# What the patient profile set for this game and level (reach share, smallest target, slowing).
	params = params.duplicate()
	params.merge(Profile.params(level, key), false)
	touch_mode = Profile.touch_mode()
	var today_rows := Store.read_csv(_sessions_file()).filter(
		func(r): return str(r.get("DateTime", "")).begins_with(Store.today()))
	var arm := str(patient.get("affected_arm", "")).to_upper()
	var name := "raw-%s-trial%03d-%s-%s.csv" % [session_id, _trial_in_session, key, arm if arm != "" else "ARM"]
	_trial = {"game": key, "level": level + 1, "level_name": level_name, "params": params,
		"file": name, "started": Store.now_iso(), "t0": _now_s(), "paused": 0.0, "pause_at": -1.0,
		"day": today_rows.size() + 1, "targets": 0, "hits": 0, "misses": 0, "reaction": [], "move": []}
	_open_raw(folder().path_join("rawdata").path_join(name), {
		"Game": key, "GameLevel": "%d %s" % [level + 1, level_name], "TrialType": "TRAIN",
		"TrialStartTime": _trial.started, "TrialNumberDay": _trial.day,
		"TrialNumberSession": _trial_in_session, "GameParameter": JSON.stringify(params)})
	_row("START", {"GameState": "level %d" % (level + 1)})
	# The trial belongs to the scene it starts in: a game that starts in the frame it opens
	# is not taken for "left" when the scene change is noticed a frame later.
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene: _scene = scene.scene_file_path
	_log("game_start", {"game": key, "level": level + 1, "file": name})


## A game level ends (the shell calls this). `stars` 0..3, or -1 when it was left early.
## Writes the row in sessions.csv.
func end_trial(stars := -1, ended_by := "finished", extra := {}) -> void:
	if not trial_open(): return
	if _trial.pause_at >= 0.0: pause_trial(false)
	_row("END", {"GameState": ended_by, "Misc": extra if not extra.is_empty() else null})
	var rows := Store.read_csv(_sessions_file())
	var mine := rows.filter(func(r): return str(r.get("SessionNumber", "")) == str(session_number) and r.get("GameName", "") == _trial.game)
	var sum := func(field: String) -> int:
		var total := 0
		for r in mine: total += str(r.get(field, "0")).to_int()
		return total
	var duration: float = _now_s() - float(_trial.t0)
	var tried: int = _trial.hits + _trial.misses
	var given_stars := maxi(stars, 0)
	var row := {"SessionNumber": session_number, "DateTime": Store.now_iso(), "TrialNumberDay": _trial.day,
		"TrialNumberSession": _trial_in_session, "TrialType": "TRAIN", "TrialStartTime": _trial.started,
		"TrialStopTime": Store.now_iso(), "TrialRawDataFile": _trial.file,
		"Arm": patient.get("affected_arm", ""), "TouchMode": touch_mode, "GameName": _trial.game,
		"GameLevel": _trial.level, "GameParameter": _trial.params, "GameDuration": snappedf(duration, 0.01),
		"ActiveSeconds": snappedf(duration - float(_trial.paused), 0.01), "EndedBy": ended_by,
		"SuccessRate": snappedf(100.0 * _trial.hits / tried, 0.1) if tried > 0 else null,
		"ReactionTime": _median(_trial.reaction), "MoveTime": _median(_trial.move),
		"CurrentTargets": _trial.targets, "CurrentHits": _trial.hits, "CurrentMisses": _trial.misses,
		"CummulativeTargets": sum.call("CurrentTargets") + _trial.targets,
		"CummulativeHits": sum.call("CurrentHits") + _trial.hits,
		"CummulativeMisses": sum.call("CurrentMisses") + _trial.misses,
		"CurrentStar": given_stars, "CummulativeStars": sum.call("CurrentStar") + given_stars,
		"Device": Store.device_name(), "AppVersion": _version(), "MmPerPx": snappedf(Table.mm_per_px(), 0.0001)}
	Store.append_csv(_sessions_file(), SESSION_FIELDS, [row], _preheader())
	_log("game_end", {"game": _trial.game, "level": _trial.level, "stars": stars, "ended_by": ended_by})
	_trial = {}
	_close_raw()
	trial_saved.emit(patient_code())


## The shell's pause screen: paused time is not active time.
func pause_trial(paused: bool) -> void:
	if not trial_open(): return
	if paused and _trial.pause_at < 0.0:
		_trial.pause_at = _now_s()
		_row("PAUSE")
	elif not paused and _trial.pause_at >= 0.0:
		_trial.paused = float(_trial.paused) + _now_s() - float(_trial.pause_at)
		_trial.pause_at = -1.0
		_row("RESUME")


## A target appears: its number, centre and radius in screen pixels.
func target_shown(number: int, at_px: Vector2, r_px := 0.0, info := {}) -> void:
	if not trial_open(): return
	_trial.targets += 1
	_row("TARGET", _target_cols(number, at_px, r_px, info))


## A target is reached. `info` may carry reaction_ms (cue to leaving) and move_ms
## (leaving to arriving), which become the row's ReactionTime and MoveTime medians.
func target_hit(number: int, at_px := Vector2.INF, info := {}) -> void:
	if not trial_open(): return
	_trial.hits += 1
	if info.has("reaction_ms"): _trial.reaction.append(float(info.reaction_ms))
	if info.has("move_ms"): _trial.move.append(float(info.move_ms))
	_row("HIT", _target_cols(number, at_px, 0.0, info))


## A wrong answer, a missed target, a target that went away untouched.
func target_missed(number: int, at_px := Vector2.INF, info := {}) -> void:
	if not trial_open(): return
	_trial.misses += 1
	_row("MISS", _target_cols(number, at_px, 0.0, info))


## Anything else worth a row: "pan 2 burning", "wave 3", ... Also sets GameState for
## the rows that follow.
func game_state(state_name: String, info := {}) -> void:
	_state = state_name
	if _raw != "": _row("STATE", {"Misc": info if not info.is_empty() else null})


## Moving games: where the player is (screen pixels). Written 20 times a second.
func set_player(at_px: Vector2) -> void:
	_player = at_px


func _target_cols(number: int, at_px: Vector2, r_px: float, info: Dictionary) -> Dictionary:
	var cols := {"TargetNumber": number, "Misc": info if not info.is_empty() else null}
	if at_px.is_finite():
		var mm := Table.to_mm(at_px)
		cols.GameTargetX = snappedf(mm.x, 0.1)
		cols.GameTargetY = snappedf(mm.y, 0.1)
	if r_px > 0.0: cols.GameTargetR = snappedf(r_px * Table.mm_per_px(), 0.1)
	return cols


## "Dosa Master" -> "DOSA-MASTER" (as PLUTO's "HAT-TRICK").
static func game_key(game: String) -> String:
	var rx := RegEx.create_from_string("[^A-Z0-9]+")
	return rx.sub(game.to_upper(), "-", true).trim_prefix("-").trim_suffix("-")


func _sessions_file() -> String:
	return folder().path_join("sessions/sessions.csv")


# ---------------------------------------------------------------- assessments

## Any other event worth keeping (pause, prompt, invalid trial, ...): a line in the app
## log, and a row in the open raw file. "assessment_start" opens the assessment's raw file;
## "assessment_discarded" deletes it ("Don't save").
func log_event(kind: String, data: Dictionary = {}) -> void:
	if not recording(): return
	if kind == "assessment_start":
		_start_assessment(str(data.get("kind", "assessment")))
	_log(kind, data)
	if _raw != "": _row("EVENT", {"GameState": kind, "Misc": data if not data.is_empty() else null})
	if kind == "assessment_discarded" and _assessment_kind != "":
		var rel := _raw
		_raw_rows.clear()
		_raw = ""
		_assessment_kind = ""
		DirAccess.remove_absolute(Store.path(rel))


## One try of an assessment: a TRY row in its raw file (the tries file is written on save).
func log_trial(row: Dictionary) -> void:
	if not recording(): return
	if _raw != "": _row("TRY", {"GameState": str(row.get("task", "")), "Misc": row})


func _start_assessment(kind: String) -> void:
	if trial_open(): end_trial(-1, "assessment")
	_close_raw()
	_assessment_kind = kind
	_open_raw(folder().path_join("rawdata/assess-%s-%s-%s.csv" % [session_id, kind, _stamp()]), {
		"Game": kind, "TrialType": "ASSESS", "TrialStartTime": Store.now_iso(),
		"Arm": check_in.get("arm", patient.get("affected_arm", "")), "TouchMode": check_in.get("touch_mode", "")})


## Saves one assessment, like PLUTO's rom/<mechanism>-rom.csv:
##   assessment/<kind>.csv                          one row per assessment (the common
##                                                  columns, then `fields`), added at the end
##   assessment/tries/<date>T<time>-<kind>-tries.csv  every try
## and closes its raw file. Returns the results file (relative to the data folder), or ""
## when not recording.
func save_assessment(kind: String, summary: Dictionary, fields: Array, tries: Array, try_fields: Array) -> String:
	if not recording(): return ""
	var now := Store.now_iso()
	var results := Patients.assessment_file(patient_code(), kind)
	var tries_rel := Patients.tries_file(patient_code(), now, kind)
	var n := 2
	while Store.exists(tries_rel):            # two saves in the same second: keep both
		tries_rel = Patients.tries_file(patient_code(), now, "%s_%d" % [kind, n])
		n += 1
	Store.write_csv(tries_rel, try_fields, tries)
	var raw_name := _raw.get_file() if _assessment_kind == kind else ""
	var row := {"saved": now, "kind": kind, "session": session_id, "device": Store.device_name(),
		"arm": check_in.get("arm", ""), "touch_mode": check_in.get("touch_mode", ""),
		"position": check_in.get("position", ""), "trunk": check_in.get("trunk", ""),
		"seat_distance_cm": check_in.get("seat_distance_cm", null), "setup": check_in.get("setup", null),
		"file": tries_rel.get_file(), "raw_file": raw_name, "table": Table.id(),
		"mm_per_px": snappedf(Table.mm_per_px(), 0.0001), "app_version": _version()}
	row.merge(summary, false)
	Patients.add_assessment(patient_code(), kind, ASSESSMENT_FIELDS + fields, row)
	Patients.update_index(patient_code(), {"last_assessment": now})
	_log("assessment_saved", {"kind": kind, "tries": tries_rel.get_file(), "raw": raw_name})
	var raw_rel := _raw if _assessment_kind == kind else ""
	if _assessment_kind == kind:
		_row("END", {"GameState": "saved"})
		_close_raw()
	# A copy in this login's visit for the NeuroDash server (timepoints.gd).
	var limb := Timepoints.limb_for(kind, str(row.arm if str(row.arm) != "" else patient.get("affected_arm", "")))
	if not _visits.has(limb): _visits[limb] = Timepoints.open_visit(patient_code(), limb)
	Timepoints.add(_visits[limb], kind, ASSESSMENT_FIELDS + fields, row, tries_rel, raw_rel)
	return results


# ---------------------------------------------------------------- raw files

func _open_raw(rel: String, header: Dictionary) -> void:
	_raw = rel
	_raw_rows.clear()
	_row_no = 0
	_state = ""
	_player = Vector2.INF
	var pre := {"Device": "SITAR", "Location": "", "User": patient_code(), "DeviceName": Store.device_name(),
		"Session": session_id, "Arm": str(patient.get("affected_arm", "")), "TouchMode": touch_mode}
	pre.merge(header, true)
	pre["Table"] = "%s, %.4f mm per px, %dx%d px" % [Table.id(), Table.mm_per_px(),
		get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y]
	pre["Units"] = "mm, s"
	pre["AppVersion"] = _version()
	Store.write_csv(rel, RAW_FIELDS, [], pre)


func _close_raw() -> void:
	_flush()
	_raw = ""
	_assessment_kind = ""
	_contacts.clear()


func _row(event: String, cols := {}) -> void:
	if _raw == "": return
	_row_no += 1
	var row := {"DeviceRunTime": snappedf(_now_s(), 0.001), "RowNumber": _row_no, "Event": event,
		"Contacts": _contacts.size(), "GameState": _state}
	if _player.is_finite():
		var mm := Table.to_mm(_player)
		row.GamePlayerX = snappedf(mm.x, 0.1)
		row.GamePlayerY = snappedf(mm.y, 0.1)
	if trial_open():
		row.HitNumber = _trial.hits
		row.MissNumber = _trial.misses
	row.merge(cols, true)
	_raw_rows.append(row)


func _input(event: InputEvent) -> void:
	if _raw == "": return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		var kind := "TOUCH_MOVE"
		if event is InputEventScreenTouch:
			kind = "TOUCH_DOWN" if event.pressed else "TOUCH_UP"
			if event.pressed: _contacts[event.index] = true
			else: _contacts.erase(event.index)
		var mm := Table.to_mm(event.position)
		_row(kind, {"TouchId": event.index, "TouchX": snappedf(mm.x, 0.1), "TouchY": snappedf(mm.y, 0.1),
			"Annotation": "emulated" if event.device == InputEvent.DEVICE_ID_EMULATION else null})


func _process(delta: float) -> void:
	if not recording(): return
	var scene := get_tree().current_scene
	var path := scene.scene_file_path if scene else ""
	if path != _scene:
		# Leaving a game or an assessment closes its recording.
		if trial_open(): end_trial(-1, "left")
		if _assessment_kind != "": _close_raw()
		_scene = path
		_log("scene", {"scene": path.get_file().get_basename()})
	if trial_open() and _player.is_finite() and _trial.pause_at < 0.0:
		_state_in -= delta
		if _state_in <= 0.0:
			_state_in = STATE_SECONDS
			_row("STATE")
	_flush_in -= delta
	if _flush_in <= 0.0:
		_flush_in = FLUSH_SECONDS
		_flush()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and recording():
		end("app closed")


func _flush() -> void:
	if _raw != "" and not _raw_rows.is_empty():
		Store.append_csv(_raw, RAW_FIELDS, _raw_rows)
		_raw_rows.clear()
	if _applog != "" and not _log_lines.is_empty():
		Store.append_text(_applog, _log_lines)
		_log_lines.clear()


# ---------------------------------------------------------------- helpers

## One line of the app log: time, what, details as JSON.
func _log(kind: String, data := {}) -> void:
	if _applog == "": return
	_log_lines.append("%s\t%s\t%s" % [Store.now_iso(), kind, JSON.stringify(data) if not data.is_empty() else ""])


func _preheader() -> Dictionary:
	return {"Location": "", "Device": "SITAR", "User": patient_code()}


static func _median(values: Array):
	if values.is_empty(): return null
	var v := values.duplicate()
	v.sort()
	var mid := v.size() / 2
	return snappedf(v[mid] if v.size() % 2 == 1 else (float(v[mid - 1]) + float(v[mid])) / 2.0, 0.1)


## "2026-12-07T10-30-15", for file names (as PLUTO's app logs).
static func _stamp() -> String:
	return Time.get_datetime_string_from_system(false, false).replace(":", "-")


func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


func _now_s() -> float:
	return Time.get_ticks_usec() / 1000000.0
