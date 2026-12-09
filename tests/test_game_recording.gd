extends SceneTree
## Every open game, played in a recorded session: the shell opens a trial when a level
## starts and closes it when the player leaves; the game reports its targets, hits and
## misses. Checks sessions.csv (one row per game played) and the raw file of each.
## Journey Home and Hand & Shape are "coming soon" and not checked.
const Store = preload("res://scripts/core/store.gd")
const Patients = preload("res://scripts/core/patient_store.gd")
## scene, GameName, whether a target shows within a second and a half
const GAMES := [
	["res://games/dosa/scenes/dosa_game.tscn", "DOSA-MASTER", false],
	["res://games/cognitive/scenes/memory_meadow.tscn", "MEMORY-MEADOW", true],
	["res://games/cognitive/scenes/melody_steps.tscn", "MELODY-STEPS", true],
	["res://games/cognitive/scenes/focus_finder.tscn", "FOCUS-FINDER", true],
	["res://games/sensory/scenes/sounds.tscn", "LISTEN-DISCOVER", true],
	["res://games/sensory/scenes/patterns.tscn", "CONNECT-DRAW", true],
	["res://games/ocean_rescue/scenes/ocean_rescue.tscn", "OCEAN-RESCUE", true],
	["res://games/adventure/scenes/adventure.tscn", "SEED-QUEST", true],
	["res://games/numbers/scenes/quick_sums.tscn", "QUICK-SUMS", true],
	["res://games/numbers/scenes/market_basket.tscn", "MARKET-BASKET", true],
	["res://games/pegboard/scenes/shape_spots.tscn", "SHAPE-SPOTS", true],
	["res://games/pegboard/scenes/peg_match.tscn", "SHAPE-MATCH", false],
]
var session: Node
var failed := false


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, what: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", what)


func find_shell(node: Node) -> Node:
	for child in node.get_children():
		if child.has_signal("start_pressed"): return child
		var found := find_shell(child)
		if found: return found
	return null


func frames(n: int) -> void:
	for i in n: await process_frame


func seconds(s: float) -> void:
	var until := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < until: await process_frame


func open(path: String) -> Node:
	change_scene_to_file(path)
	await frames(3)
	var shell := find_shell(current_scene)
	if shell: shell.auto_fullscreen = false
	return current_scene


func last_row() -> Dictionary:
	var rows := Store.read_csv("data/G001/sessions/sessions.csv")
	return rows[-1] if not rows.is_empty() else {}


func raw_of(row: Dictionary) -> Array:
	return Store.read_csv("data/G001/rawdata/" + str(row.get("TrialRawDataFile", "")))


func run() -> void:
	root.size = Vector2i(1920, 1080)
	Store.root = "user://test_game_recording"
	Store.wipe()
	session = root.get_node("Session")
	Patients.create_patient("G001", {"affected_arm": "right", "consent": "yes"})
	session.start("G001")
	var count := 0
	for g in GAMES:
		var scene := await open(g[0])
		var shell := find_shell(scene)
		check(shell != null, g[1] + " has the shell")
		if shell == null: continue
		shell.choose_level(0)
		shell.begin()
		check(session.trial_open() or g[1] == "SHAPE-MATCH", g[1] + ": playing opens a trial")
		await seconds(1.5)
		# Pause and continue: paused time is not active time.
		if shell.state == "playing":
			shell.pause()
			shell.resume()
		change_scene_to_file("res://scenes/ui/choose_game.tscn")
		await frames(3)
		check(not session.trial_open(), g[1] + ": leaving closes the trial")
		count += 1
		var row := last_row()
		check(row.get("GameName", "") == g[1], "%s: sessions.csv row (got %s)" % [g[1], row.get("GameName", "none")])
		check(row.get("TrialNumberSession", "") == str(count), "%s: trial %d of the session" % [g[1], count])
		check(row.get("Arm", "") == "right" and row.get("TrialType", "") == "TRAIN", g[1] + ": arm and trial type")
		var raw := raw_of(row)
		var events := raw.map(func(x): return x.Event)
		check(events.size() >= 2 and events[0] == "START" and events[-1] == "END", "%s: raw file starts and ends (%s)" % [g[1], events.slice(0, 3)])
		var pre := Store.read_preheader("data/G001/rawdata/" + str(row.get("TrialRawDataFile", "")))
		check(pre.get("Game", "") == g[1] and pre.get("User", "") == "G001", g[1] + ": raw preheader")
		if g[2]:
			check("TARGET" in events, g[1] + ": its targets are in the raw file")
			check(int(row.get("CurrentTargets", "0")) >= 1, g[1] + ": targets counted")
		if g[1] in ["OCEAN-RESCUE", "SEED-QUEST"]:
			check(raw.any(func(x): return x.Event == "STATE" and x.GamePlayerX != ""), g[1] + ": the player 20 times a second")
		if g[1] != "SHAPE-MATCH":
			check("PAUSE" in events and "RESUME" in events, g[1] + ": pause in the raw file")
			check(float(row.get("ActiveSeconds", "0")) > 1.0, g[1] + ": active time")

	# A right and a wrong answer, and finishing: Quick Sums. Started in the frame the scene
	# opens: the trial still belongs to it (not ended as "left" a frame later).
	change_scene_to_file("res://games/numbers/scenes/quick_sums.tscn")
	await process_frame
	await process_frame
	var sums: Node = current_scene
	var shell := find_shell(sums)
	shell.auto_fullscreen = false
	shell.choose_level(0)
	shell.begin()
	await frames(2)
	check(session.trial_open(), "Quick Sums: a trial started as the scene opens stays open")
	var right := -1
	var wrong := -1
	for i in sums._buttons.size():
		if not sums._buttons[i].visible: continue
		if int(sums._buttons[i].get_meta("value")) == sums.answer: right = i
		else: wrong = i
	sums.choose(wrong)
	sums.choose(right)
	# The trial is exactly one minute: the shell's clock ends it.
	shell.advance(shell.TRIAL_SECONDS - 1.0)
	check(session.trial_open(), "Quick Sums: still playing before the minute is over")
	shell.advance(1.1)
	check(not session.trial_open() and shell.state == "results", "Quick Sums: the minute ends the trial")
	var row := last_row()
	check(row.CurrentHits == "1" and row.CurrentMisses == "1" and row.SuccessRate == "50.0", "Quick Sums: a hit and a miss %s/%s" % [row.CurrentHits, row.CurrentMisses])
	check(row.EndedBy == "time up" and row.CurrentStar == "1", "Quick Sums: ended by the clock, 1 star (got %s, %s)" % [row.EndedBy, row.CurrentStar])
	check("trial_seconds" in str(row.GameParameter), "Quick Sums: the trial length is in GameParameter")
	var hit: Dictionary = raw_of(row).filter(func(x): return x.Event == "HIT")[0]
	check(hit.GameTargetX != "" and hit.TargetNumber == "1", "Quick Sums: where the answer was, in mm")

	# Focus Finder: tapping the tile to find.
	var focus := await open("res://games/cognitive/scenes/focus_finder.tscn")
	shell = find_shell(focus)
	shell.choose_level(0)
	shell.begin()
	await frames(5)
	focus.on_tile(focus.cards.find(focus.target))
	change_scene_to_file("res://scenes/ui/choose_game.tscn")
	await frames(3)
	check(last_row().GameName == "FOCUS-FINDER" and last_row().CurrentHits == "1", "Focus Finder: the found tile is a hit")

	session.end()
	check(Store.list_files("data/G001/rawdata").size() == GAMES.size() + 2, "one raw file per game played")
	Store.wipe()
	print("FAIL: game recording" if failed else "PASS: %d games recorded like PLUTO (sessions.csv row, raw file, targets, pause), hits and misses" % GAMES.size())
	quit(1 if failed else 0)
