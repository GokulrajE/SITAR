extends SceneTree
## SITAR with NeuroDash, end to end: the real laptop agent (C:/agent.py, started by SITAR
## through neurodash/run_agent.py) talks to a stand-in server (tests/neurodash/fake_server.py)
## on this computer. Covers: SITAR starts the agent, the patient list (device, discharged),
## Home tiles, login, a patient held by another laptop, a trial uploading sessions.csv,
## logout releasing the patient, and a developer settings change restarting the agent.
const Store = preload("res://scripts/core/store.gd")
const DevSettings = preload("res://scripts/core/dev_settings.gd")
const Patients = preload("res://scripts/core/patient_store.gd")

const SERVER_PORT := 5099
const AGENT_PORT := 5098
const NEW_AGENT_PORT := 5097

var failures := 0
var server_pid := -1
var state_dir := ""
var nd: Node
var session: Node


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: " + what)


func frames(n: int) -> void:
	for i in n: await process_frame


## Waits until `test` is true (up to `limit` seconds). Returns whether it became true.
func wait_for(test: Callable, limit := 10.0) -> bool:
	var until := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < until:
		if test.call(): return true
		await process_frame
	return test.call()


func events() -> Array:
	var out := []
	var path := state_dir.path_join("events.jsonl")
	if not FileAccess.file_exists(path): return out
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var e = JSON.parse_string(line)
		if e is Dictionary: out.append(e)
	return out


func happened(action: String, user := "") -> Array:
	return events().filter(func(e): return e.get("action") == action and (user == "" or e.get("user") == user))


func uploads() -> PackedStringArray:
	return DirAccess.get_files_at(state_dir.path_join("uploads"))


func run() -> void:
	root.size = Vector2i(1920, 1080)
	Store.root = "user://test_neurodash"
	Store.wipe()
	Store.ensure_dir("neurodash")
	state_dir = ProjectSettings.globalize_path(Store.path("server"))
	DirAccess.make_dir_recursive_absolute(state_dir)
	nd = root.get_node("NeuroDash")
	session = root.get_node("Session")
	DevSettings.reload()
	# "Automatic" settings stay automatic: one patient list per device, the computer's name.
	DevSettings.save({"patients_file": "", "client_id": ""})
	DevSettings.reload()
	check(DevSettings.value("patients_file") == "" and DevSettings.patients_file() == "C:/NeuroDash/SITAR/patients.json", "patient list per device by default")
	check(DevSettings.value("client_id") == "" and DevSettings.client_id() == Store.device_name(), "laptop ID is the computer's name by default")
	DevSettings.save({"server_ip": "127.0.0.1", "server_port": SERVER_PORT, "agent_port": AGENT_PORT,
		"client_id": "TEST-LAPTOP", "patients_file": ProjectSettings.globalize_path(Store.path("neurodash/patients.json"))})
	check(DevSettings.value("server_port") == SERVER_PORT and DevSettings.client_id() == "TEST-LAPTOP", "settings saved")
	var written = JSON.parse_string(FileAccess.get_file_as_string(Store.path(DevSettings.FILE)))
	check(written is Dictionary and written.get("data_root", "") == ProjectSettings.globalize_path(Store.root), "settings file for the Python side")
	server_pid = OS.create_process("python", [ProjectSettings.globalize_path("res://tests/neurodash/fake_server.py"),
		"--port", str(SERVER_PORT), "--state", state_dir, "--busy", "BUSY01"])
	check(server_pid > 0, "fake server started")
	check(await wait_for(func(): return not happened("listening").is_empty(), 10.0), "fake server listening")
	nd.enabled = true

	# SITAR starts the agent; the agent's first sync writes patients.json.
	check(not await nd._agent_answers(), "no agent before the test")
	check(await nd.ensure_agent(), "SITAR started the agent")
	check(nd.agent_pid > 0, "agent process id kept")
	await nd.refresh()
	check(await wait_for(func(): return not nd.server_list().is_empty(), 10.0), "patients.json written by the agent")
	var list: Dictionary = nd.server_list()
	check(list.get("active", {}).keys().size() == 3, "active SITAR patients: %s" % [list.get("active", {}).keys()])
	check(list.active.get("SIT001") == "left" and list.active.has("Sit_002") and not list.active.has("MARS01"), "device filter")
	check("SIT003" in list.get("discharged", []), "discharged patient known")
	check(happened("sync").any(func(e): return e.get("device") == "SITAR" and e.get("client") == "TEST-LAPTOP"), "sync as SITAR, this laptop")

	# Home: the tiles are the server's patients plus those registered here, minus discharged ones.
	Patients.create_patient("LOCAL1", {"affected_arm": "right"})
	Patients.create_patient("SIT003", {"affected_arm": "left"})
	# Registered here in capitals; the server writes it "Sit_002" and matches IDs exactly.
	Patients.create_patient("SIT_002", {"affected_arm": "right"}, true)
	var home: Node = load("res://scenes/ui/launcher.tscn").instantiate()
	root.add_child(home)
	await frames(3)
	var ids: Array = home.tile_entries().map(func(e): return str(e.patient_id))
	check(ids == ["BUSY01", "LOCAL1", "SIT001", "Sit_002"], "home tiles %s" % [ids])
	check(home.tile_entries().any(func(e): return e.patient_id == "Sit_002" and e.get("local_id") == "SIT_002"), "the server's spelling on the tile")

	# A patient held by another laptop is not started.
	await home.choose_patient("BUSY01")
	check(not session.recording() and home.state == "patients", "BUSY01 not started")
	check("OTHER-LAPTOP" in home._message.text, "says where BUSY01 is training: %s" % home._message.text)

	# Log in a server patient for the first time: their folder is made and the server holds them for this laptop.
	await home.choose_patient("SIT001")
	check(session.recording() and session.patient_code() == "SIT001", "SIT001 logged in")
	check(Patients.load_patient("SIT001").get("affected_arm", "") == "left", "SIT001's folder made, arm from the server")
	check(happened("claim_user", "SIT001").any(func(e): return e.get("claimed") and e.get("client") == "TEST-LAPTOP"), "claimed on the server")

	# One trial: its sessions.csv is uploaded.
	session.begin_trial("Quick Sums", 0, "Simple")
	session.target_shown(1, Vector2(500, 500))
	session.target_hit(1, Vector2(500, 500))
	session.end_trial(2, "time up")
	check(await wait_for(func(): return uploads().size() >= 1, 20.0), "sessions.csv uploaded after the trial")
	var up := happened("upload")
	check(not up.is_empty() and up[-1].get("device") == "SITAR" and up[-1].get("filename") == "sessions.csv", "uploaded as SITAR's sessions.csv")
	if uploads().size() >= 1:
		var sent := FileAccess.get_file_as_string(state_dir.path_join("uploads").path_join(uploads()[0]))
		check(":User: SIT001" in sent or "User" in sent and "SIT001" in sent, "the file says whose it is")
		check("QUICK-SUMS" in sent, "the trial row is in it")
	check(await wait_for(func(): return nd.last_upload.ends_with("sent") and not nd.last_upload.ends_with("not sent"), 10.0), "upload result kept: %s" % nd.last_upload)

	# An assessment in the same login: copied into this visit's timepoint, as MARS lays them out.
	session.check_in = {"arm": "left", "touch_mode": "finger"}
	session.log_event("assessment_start", {"kind": "reach_map"})
	session.log_trial({"task": "reach", "n": 1})
	session.save_assessment("reach_map", {"area_cm2": 812.0}, ["area_cm2"], [{"n": 1}], ["n"])
	var tp_dir := "fullassessment/SIT001/left/A0"
	var runs := Store.list_dirs(tp_dir)
	check(runs.size() == 1 and runs[0].begins_with("l_A0_"), "visit folder fullassessment/SIT001/left/A0/l_A0_...: %s" % [runs])
	if runs.size() == 1:
		var files := Array(Store.list_files(tp_dir.path_join(runs[0])))
		check("reach_map.csv" in files and files.any(func(f): return f.ends_with("-reach_map-tries.csv"))
			and files.any(func(f): return f.begins_with("raw-reach_map-")), "results, tries and raw in the visit: %s" % [files])
	check(not Store.exists("fullassessment/SIT001/left/A0.locked"), "not locked while the session runs")

	# Done: the patient is released, the visit locked and sent.
	home.end_session()
	check(await wait_for(func(): return not happened("release", "SIT001").is_empty(), 10.0), "SIT001 released on logout")
	check(happened("release", "SIT001").any(func(e): return e.get("released")), "release accepted")
	check(Store.exists("fullassessment/SIT001/left/A0.locked"), "visit locked at logout")
	check(await wait_for(func(): return not happened("assessment", "SIT001").is_empty(), 15.0), "assessment sent at logout")
	var sent_tp := happened("assessment", "SIT001")
	check(not sent_tp.is_empty() and sent_tp[-1].get("limb") == "left" and sent_tp[-1].get("timepoint") == "A0"
		and sent_tp[-1].get("device") == "SITAR", "sent as SITAR, SIT001 left A0: %s" % [sent_tp])
	var zip_path := state_dir.path_join("uploads/assessment-SIT001-left-A0.zip")
	if FileAccess.file_exists(zip_path):
		var zip := ZIPReader.new()
		zip.open(zip_path)
		var inside := Array(zip.get_files())
		zip.close()
		check(inside.has("A0.locked") and inside.any(func(f): return f.ends_with("reach_map.csv"))
			and not inside.any(func(f): return "raw-" in f), "the zip: results, tries and lock, no raw data: %s" % [inside])
	else:
		check(false, "assessment zip on the server")

	# The patient registered as SIT_002 logs in as the server's Sit_002: the record takes that spelling.
	await home.choose_patient("Sit_002")
	check(session.recording() and session.patient_code() == "Sit_002", "logged in with the server's spelling: %s" % session.patient_code())
	check(Patients.patients().any(func(p): return p.patient_id == "Sit_002") and not Patients.patients().any(func(p): return p.patient_id == "SIT_002"), "index respelled")
	check(DirAccess.get_directories_at(Store.path("data")).has("Sit_002"), "folder respelled")
	check(happened("claim_user", "SIT_002").any(func(e): return e.get("claimed")), "claimed on the server")
	home.end_session()
	check(await wait_for(func(): return not happened("release", "SIT_002").is_empty(), 10.0), "released")

	# Developer settings: a new agent port; the agent stops, SITAR starts it on the new port.
	home.show_state("developer")
	await frames(2)
	check(home._dev_fields.has("agent_script") and home._dev_fields.has("patients_file"), "paths on the developer screen")
	home._dev_fields.agent_port.text = "abc"
	await home.save_developer()
	check(DevSettings.value("agent_port") == AGENT_PORT and "port" in home._message.text, "a wrong port is refused")
	home._dev_fields.agent_port.text = str(NEW_AGENT_PORT)
	await home.save_developer()
	check(DevSettings.value("agent_port") == NEW_AGENT_PORT, "new port saved")
	check(nd.http_get(NEW_AGENT_PORT, "/status", 2.0).code == 200, "agent running on the new port")
	check(nd.http_get(AGENT_PORT, "/status", 1.0).code == 0, "the old agent stopped")

	# Clean up: the agent and the fake server.
	home.queue_free()
	await frames(2)
	if nd.agent_pid > 0: OS.kill(nd.agent_pid)
	if server_pid > 0: OS.kill(server_pid)
	nd.enabled = false
	if failures == 0:
		print("PASS: NeuroDash end to end: agent started by SITAR, patient list, tiles, in use elsewhere, login, trial upload, logout release, developer settings")
	quit(1 if failures > 0 else 0)
