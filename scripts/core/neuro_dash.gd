extends Node
## Autoload "NeuroDash": SITAR's link to the NeuroDash server, through the laptop agent
## (C:/agent.py, started by neurodash/run_agent.py with SITAR's sender, neurodash/sender_sitar.py).
##   login(id)        the patient tapped their tile: the agent claims them on the server.
##                    Refused when another laptop is training them. If the agent is not
##                    running SITAR starts it; if it or the server cannot be reached the
##                    session still starts (a network fault never stops therapy).
##   logout           Session ends (Done, another patient, app closed): the agent releases them
##                    and sends the assessment timepoints locked at the end of the session
##                    (fullassessment/<ID>/<limb>/A<n>, see timepoints.gd), MARS's way
##   after a trial    the agent renews the claim (and says if another laptop took the patient),
##                    and the patient's sessions.csv is uploaded (sender_sitar.py --upload)
##   server_list()    the patient list the agent keeps in C:/NeuroDash/patients.json
## The agent talks on 127.0.0.1 only. Its settings come from the developer settings
## (dev_settings.gd); it watches that file and stops when they change, and SITAR starts it again.
## Practice mode and tests (headless, `enabled` false) send nothing.
const DevSettings = preload("res://scripts/core/dev_settings.gd")
const Store = preload("res://scripts/core/store.gd")
const Timepoints = preload("res://scripts/core/timepoints.gd")

const LAUNCHER := "res://scenes/ui/launcher.tscn"
## How long a just-started agent is waited for.
const START_WAIT_S := 6.0
## /start and /stop wait up to 3 s for the server; a little more for the agent itself.
const CALL_TIMEOUT_S := 8.0
const STATUS_TIMEOUT_S := 1.0
const READOUT_SECONDS := 5.0

## The other laptop took the patient (only after this one was offline for a long time).
signal patient_lost(message: String)
signal status_changed

var enabled := DisplayServer.get_name() != "headless"
## Last known: the agent answers, the server answered the agent.
var agent_ok := false
var server_ok := false
var last_trial := ""
var last_upload := ""
var last_message := ""
## The agent process SITAR started in this run (-1: none, or started outside SITAR).
var agent_pid := -1
## A message for the Home screen (e.g. the session was ended because another laptop took the patient).
var notice := ""

var _readout: Label
var _readout_layer: CanvasLayer
var _readout_in := 0.0
var _busy := false
## Uploads still running: a logout waits for them, so the release is the server's last word.
var _uploads := 0
## Set while the agent is being started: a second caller waits for that start.
var _starting := false
## Longest a logout waits for an upload before releasing anyway.
const UPLOAD_WAIT_S := 30.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DevSettings.write()
	DevSettings.apply()
	Session.trial_saved.connect(_on_trial_saved)
	Session.session_ended.connect(_on_session_ended)
	_build_readout()
	if enabled: _start_up()


func _start_up() -> void:
	if await ensure_agent(): await refresh()


# ---------------------------------------------------------------- patients

## The patient tapped their tile. {"ok": true} to start the session ("offline": true when
## the server could not be asked), or {"ok": false, "message": "AG1 is being trained on ..."}.
func login(id: String) -> Dictionary:
	if not enabled: return {"ok": true, "offline": true}
	if not await ensure_agent():
		last_message = "Offline: the NeuroDash agent did not start"
		return {"ok": true, "offline": true, "message": last_message}
	var r: Dictionary = await _call("/start?patient=" + id.uri_encode(), CALL_TIMEOUT_S)
	if r.code == 409:
		var body: Dictionary = r.body
		last_message = str(body.get("message", "%s is training on another laptop." % id))
		return {"ok": false, "message": last_message, "in_use_by": body.get("in_use_by", {})}
	if r.code == 200:
		server_ok = bool(r.body.get("server_reachable", true))
		last_message = "" if server_ok else "Offline: the server did not answer"
		status_changed.emit()
		return {"ok": true, "offline": not server_ok}
	agent_ok = false
	status_changed.emit()
	return {"ok": true, "offline": true}


## Refreshes patients.json now (waits for the agent's sync).
func refresh() -> void:
	if not enabled: return
	var r: Dictionary = await _call("/refresh", CALL_TIMEOUT_S * 4)
	agent_ok = r.code == 200
	status_changed.emit()


## The server's patient list for this device: {"active": {ID: arm}, "discharged": [IDs],
## "version": n}, or {} when there is none (no agent yet, practice, tests).
func server_list() -> Dictionary:
	if not enabled: return {}
	var path := DevSettings.patients_file()
	if not FileAccess.file_exists(path): return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary: return {}
	var device := str(DevSettings.value("device_id")).to_upper()
	var active := {}
	var discharged := []
	for p in data.get("patients", []):
		if not p is Dictionary: continue
		var id := str(p.get("user_id", "")).strip_edges()   # as the server writes it
		if id == "": continue
		var devices: Array = p.get("devices", [])
		if not devices.is_empty() and not devices.any(func(d): return str(d).to_upper() == device): continue
		if str(p.get("status", "active")).to_lower() == "active": active[id] = str(p.get("side", ""))
		else: discharged.append(id)
	return {"active": active, "discharged": discharged, "version": data.get("version", 0)}


## When patients.json last changed (0 when there is none): Home redraws the tiles on a change.
func list_stamp() -> int:
	if not enabled: return 0
	var path := DevSettings.patients_file()
	return FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0


# ---------------------------------------------------------------- Session events

func _on_session_ended(id: String, ended_by: String) -> void:
	if not enabled: return
	# Moving straight on to another patient: the agent lets go of this one when it claims the
	# next; this visit's assessments (Session.last_locked) are sent now, without a release.
	if ended_by == "new session":
		if not Session.last_locked.is_empty():
			var refresh := "/refresh?root=" + Timepoints.root_abs().uri_encode()
			_background(func(): return http_get(_port(), refresh, CALL_TIMEOUT_S))
		return
	if ended_by == "app closed":
		http_get(_port(), done_path(), 3.5)       # the app is closing: wait for it here
		return
	# An upload reaching the server after the release would mark the patient active again
	# (for the server's window, 15 minutes): release only once the uploads are done.
	var waited := 0.0
	while _uploads > 0 and waited < UPLOAD_WAIT_S:
		await get_tree().create_timer(0.2, true).timeout
		waited += 0.2
	var path := done_path()
	_background(func(): return http_get(_port(), path, CALL_TIMEOUT_S))


## The agent's "finished" call: releases the patient, then sends the locked assessment
## timepoints that are new or changed (timepoints.gd), in the background.
static func done_path() -> String:
	return "/assessment-done?root=" + Timepoints.root_abs().uri_encode()


func _on_trial_saved(id: String) -> void:
	if not enabled or id == "": return
	last_trial = Time.get_time_string_from_system().left(5)
	var settings := DevSettings.file_path()
	var python := str(DevSettings.value("python"))
	var script := script_path("sender_sitar.py")
	var port := _port()
	_uploads += 1
	var result: Dictionary = await _background(func():
		var renew := http_get(port, "/trial-ended", CALL_TIMEOUT_S)
		var out := []
		var code := OS.execute(python, [script, "--upload", id, "--settings", settings], out, true)
		return {"renew": renew, "code": code, "out": "".join(out).strip_edges()})
	_uploads -= 1
	var renew: Dictionary = result.renew
	agent_ok = renew.code == 200
	if agent_ok: server_ok = bool(renew.body.get("server_reachable", server_ok))
	var when := Time.get_time_string_from_system().left(5)
	last_upload = "%s sent" % when if result.code == 0 else "%s not sent" % when
	if result.code != 0:
		last_message = str(result.out).get_slice("\n", 0) if result.code > 0 else "Python could not be started (%s)" % python
	status_changed.emit()
	var lost = renew.body.get("lost") if agent_ok else null
	if lost is Dictionary and Session.recording() and Session.patient_code() == id:
		_lose_patient(id, lost)


## Another laptop took the patient: this session ends.
func _lose_patient(id: String, holder: Dictionary) -> void:
	var where := str(holder.get("client", holder.get("device", "another laptop")))
	notice = "%s is now training on %s. This session was ended." % [id, where]
	patient_lost.emit(notice)
	Session.finish("taken by another laptop")
	get_tree().change_scene_to_file(LAUNCHER)


# ---------------------------------------------------------------- the agent

## True when the agent answers; starts it (and waits for it) when it does not.
## Only one start at a time: a second caller waits for the first (two agents would both run).
func ensure_agent() -> bool:
	while _starting:
		await get_tree().process_frame
	if await _agent_answers(): return true
	_starting = true
	var ok := _launch()
	var waited := 0.0
	while ok and waited < START_WAIT_S:
		await get_tree().create_timer(0.5, true).timeout
		waited += 0.5
		if await _agent_answers(): break
	_starting = false
	return agent_ok


## After a settings change: the agent sees the file change and stops; wait for that, then
## start it again. An agent started outside SITAR does not stop and is used as it is.
func restart_agent() -> bool:
	var waited := 0.0
	while waited < 5.0 and await _agent_answers():
		await get_tree().create_timer(0.5, true).timeout
		waited += 0.5
	var ok := await ensure_agent()
	if ok: await refresh()
	return ok


func _agent_answers() -> bool:
	var r: Dictionary = await _call("/status", STATUS_TIMEOUT_S)
	agent_ok = r.code == 200
	if agent_ok: server_ok = bool(r.body.get("server_reachable", server_ok))
	status_changed.emit()
	return agent_ok


## Starts run_agent.py in its own process (it keeps running when SITAR closes).
func _launch() -> bool:
	var script := script_path("run_agent.py")
	if not FileAccess.file_exists(script) or not FileAccess.file_exists(str(DevSettings.value("agent_script"))):
		last_message = "Agent not found (%s)" % DevSettings.value("agent_script")
		return false
	DevSettings.write()
	var pid := OS.create_process(str(DevSettings.value("python")), [script, "--settings", DevSettings.file_path()])
	if pid <= 0:
		last_message = "Python could not be started (%s)" % DevSettings.value("python")
		return false
	agent_pid = pid
	return true


## neurodash/<name>: beside the project while developing, beside the program once exported.
static func script_path(name: String) -> String:
	var dev := ProjectSettings.globalize_path("res://neurodash")
	var folder := dev if DirAccess.dir_exists_absolute(dev) else OS.get_executable_path().get_base_dir().path_join("neurodash")
	return folder.path_join(name)


func _port() -> int:
	return int(DevSettings.value("agent_port"))


func _call(path: String, timeout_s: float) -> Dictionary:
	var port := _port()
	return await _background(func(): return http_get(port, path, timeout_s))


## Runs `work` on a worker thread and waits for its result without stopping the screen.
func _background(work: Callable) -> Variant:
	var box := [false, null]
	var task := WorkerThreadPool.add_task(func():
		box[1] = work.call()
		box[0] = true)
	while not box[0]:
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return box[1]


## One GET to the agent on this computer: {"code": HTTP status (0 = no answer), "body": {...}}.
static func http_get(port: int, path: String, timeout_s: float) -> Dictionary:
	var none := {"code": 0, "body": {}}
	var client := HTTPClient.new()
	if client.connect_to_host("127.0.0.1", port) != OK: return none
	var deadline := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while client.get_status() in [HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]:
		client.poll()
		if Time.get_ticks_msec() > deadline: return none
		OS.delay_msec(5)
	if client.get_status() != HTTPClient.STATUS_CONNECTED: return none
	if client.request(HTTPClient.METHOD_GET, path, ["Connection: close"]) != OK: return none
	while client.get_status() == HTTPClient.STATUS_REQUESTING:
		client.poll()
		if Time.get_ticks_msec() > deadline: return none
		OS.delay_msec(5)
	if not client.has_response(): return none
	var body := PackedByteArray()
	while client.get_status() == HTTPClient.STATUS_BODY:
		client.poll()
		var chunk := client.read_response_body_chunk()
		if chunk.is_empty(): OS.delay_msec(5)
		else: body.append_array(chunk)
		if Time.get_ticks_msec() > deadline: break
	var code := client.get_response_code()
	client.close()
	var data = JSON.parse_string(body.get_string_from_utf8())
	return {"code": code, "body": data if data is Dictionary else {}}


# ---------------------------------------------------------------- debug readout

func _build_readout() -> void:
	_readout_layer = CanvasLayer.new()
	_readout_layer.layer = 120
	add_child(_readout_layer)
	_readout = Label.new()
	# Bottom right, clear of Home's messages at the bottom left.
	_readout.position = Vector2(0, 1048)
	_readout.size = Vector2(1908, 28)
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_readout.add_theme_font_size_override("font_size", 18)
	_readout.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_readout.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_readout.add_theme_constant_override("outline_size", 4)
	_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readout_layer.add_child(_readout)
	status_changed.connect(_show_readout)
	_show_readout()


func readout_text() -> String:
	var parts := ["NeuroDash", "agent %s" % ("ok" if agent_ok else "off"), "server %s" % ("ok" if server_ok else "off"),
		"laptop %s" % DevSettings.client_id()]
	if Session.recording(): parts.append("patient %s" % Session.patient_code())
	if last_trial != "": parts.append("last trial %s" % last_trial)
	if last_upload != "": parts.append("upload %s" % last_upload)
	if last_message != "": parts.append(last_message)
	if not enabled: parts.append("(off in this run)")
	return "   ·   ".join(parts)


func _show_readout() -> void:
	_readout.visible = bool(DevSettings.value("debug_readout"))
	if _readout.visible: _readout.text = readout_text()


func _process(delta: float) -> void:
	if not enabled or not _readout.visible: return
	_readout_in -= delta
	if _readout_in > 0.0 or _busy: return
	_readout_in = READOUT_SECONDS
	_busy = true
	await _agent_answers()
	_busy = false
