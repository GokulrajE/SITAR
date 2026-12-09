extends SceneTree
## A full run against the real NeuroDash server, in a visible window (not a test: it uses the
## real data folder and the real server). Logs PATIENT in through Home, plays one real
## one-minute Quick Sums trial (answers by itself), waits for the upload, logs out.
##   Godot --path D:/sitar --script tools/live_run.gd -- <patient ID>
const Store = preload("res://scripts/core/store.gd")
const DevSettings = preload("res://scripts/core/dev_settings.gd")

var nd: Node
var session: Node


func _initialize() -> void:
	call_deferred("run")


func say(text: String) -> void:
	print("[live] " + text)


func wait_for(test: Callable, limit: float) -> bool:
	var until := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < until:
		if test.call(): return true
		await process_frame
	return test.call()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var patient := args[0] if args.size() > 0 else "WhyNot"
	nd = root.get_node("NeuroDash")
	session = root.get_node("Session")
	say("data folder %s, server %s:%s, laptop %s" % [ProjectSettings.globalize_path(Store.root),
		DevSettings.value("server_ip"), DevSettings.value("server_port"), DevSettings.client_id()])
	if not await nd.ensure_agent(): return finish("FAIL: the agent did not start")
	await nd.refresh()
	say("server list for SITAR: %s" % [nd.server_list().get("active", {})])

	# Home: tap the patient's tile.
	change_scene_to_file("res://scenes/ui/launcher.tscn")
	await wait_for(func(): return current_scene != null and current_scene.has_method("choose_patient"), 10.0)
	var home := current_scene
	var ids: Array = home.tile_entries().map(func(e): return str(e.patient_id))
	say("tiles: %s" % [ids])
	if patient not in ids: return finish("FAIL: %s is not on the tiles" % patient)
	await home.choose_patient(patient)
	if not session.recording(): return finish("FAIL: login refused: %s" % home._message.text)
	var status: Dictionary = nd.http_get(int(DevSettings.value("agent_port")), "/status", 3.0).body
	say("logged in: session %s, agent holds %s, server reachable %s" % [session.session_id, status.get("patient"), status.get("server_reachable")])

	# One real trial: Quick Sums, one minute.
	change_scene_to_file("res://games/numbers/scenes/quick_sums.tscn")
	await wait_for(func(): return current_scene != null and current_scene.has_method("choose"), 10.0)
	var game := current_scene
	game.shell.choose_level(0)
	game.shell.begin()
	say("trial started; playing for one minute")
	var wrong_once := false
	while game.shell.state == "playing":
		if game.playing and not game.solved and not game.paused:
			var right := -1
			var wrong := -1
			for i in game._buttons.size():
				if not game._buttons[i].visible: continue
				if int(game._buttons[i].get_meta("value")) == game.answer: right = i
				else: wrong = i
			if not wrong_once and wrong >= 0:
				game.choose(wrong)
				wrong_once = true
			elif right >= 0:
				game.choose(right)
		var pause_until := Time.get_ticks_msec() + 700
		while Time.get_ticks_msec() < pause_until: await process_frame
	say("trial over: %s right, %s wrong; results: %s" % [game.right, game.mistakes, game.shell._result_line.text])
	var sent := await wait_for(func(): return nd.last_upload != "", 40.0)
	say("upload: %s %s" % [nd.last_upload if sent else "no result", nd.last_message])
	var rows := Store.read_csv("data/%s/sessions/sessions.csv" % patient)
	if not rows.is_empty():
		var r: Dictionary = rows[-1]
		say("sessions.csv row: %s level %s, %s s, ended by %s, hits %s misses %s, stars %s, file %s" % [r.GameName,
			r.GameLevel, r.GameDuration, r.EndedBy, r.CurrentHits, r.CurrentMisses, r.CurrentStar, r.TrialRawDataFile])

	# Back to Home and Done: released.
	change_scene_to_file("res://scenes/ui/launcher.tscn")
	await wait_for(func(): return current_scene != null and current_scene.has_method("end_session"), 10.0)
	current_scene.end_session()
	var released := await wait_for(func():
		return nd.http_get(int(DevSettings.value("agent_port")), "/status", 3.0).body.get("patient") == null, 15.0)
	say("logged out; agent holds no patient: %s" % released)
	finish("DONE" if sent and nd.last_upload.ends_with(" sent") and released else "FAIL: see above")


func finish(text: String) -> void:
	say(text)
	create_timer(2.0).timeout.connect(quit.bind(0 if text == "DONE" else 1))
