extends "res://games/journey/scripts/level.gd"
## Harbour to Home. A level plays its ordered interactions, optionally followed
## by a campfire and story panel. Only the active interaction owns input.

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const Ink = preload("res://games/journey/scripts/desert_panel.gd")
const Chapters = preload("res://games/journey/scripts/coastal_chapters.gd")
const View = preload("res://games/journey/scripts/coastal_view.gd")
const SLOTS := [Vector2(555, 510), Vector2(960, 470), Vector2(1365, 510),
	Vector2(520, 790), Vector2(960, 820), Vector2(1400, 790)]
const RADIUS := 104.0
const DIAL := Vector2(960, 710)
const BEAT := 0.95
const PRACTICE := ["Plough", "Sow", "Water", "Protect", "Harvest", "Market"]
const SEASONS := ["Sowing", "Rain", "Harvest", "Festival"]
const GUARDIANS := ["Shila", "Sona", "Neela", "Vayu", "Minmini"]

var activity: Dictionary
var steps: Array
var task: Dictionary
var index := 0
var cursor := 0
var phase := "opening"
var since := 0.0
var last_hit := -2.0
var shown_hint := false
var mistakes := 0
var vehicle_lane := 0.0
var hull_lane := 0.0
var aim_angle := 0.0
var input_source := ""
var steering_at := Vector2.ZERO
var board_angles := {}
var holder := ""
var held_at := Vector2.ZERO
var held_since := 0.0
var fingers := {}
var sweep_id := -1
var selected: Array = []
var season := 0
var guardian := 0
var return_caption := ""
var reset_contacts := false
var shield_hold := 0.0
var turn_finger := -1
var last_bearing := 0.0
var on_course := 0.0

func uses_chase() -> bool:
	return activity.get("bg", "") == ""

func begin() -> void:
	steps = activity.steps
	game.shell.pause_changed.connect(_pause_changed)
	game.tracker.lifted.connect(_lift_board)
	stats["actions"] = []
	game.kili.say(activity.intro)
	if activity.get("practice", false):
		var date := Time.get_datetime_dict_from_system()
		date.hour = 0
		date.minute = 0
		date.second = 0
		var day := floori(Time.get_unix_time_from_datetime_dict(date) / 86400.0)
		season = posmod(floori(day / 7.0), 4)
		guardian = posmod(floori(day / 7.0), 5)
		selected = game.save.get_value("practice", "tasks", [0, 2, 4]).duplicate()
		phase = "plan"
		game.shell.set_status("Home practice")
	elif activity.has("opening"):
		game.story.done.connect(_start_task, CONNECT_ONE_SHOT)
		game.story.play([{"picture": activity.opening.pic, "text": activity.opening.text}])
	else:
		phase = "intro"
		game.shell.set_status(game.level_name())

func _practice_start() -> void:
	if selected.is_empty():
		return
	steps = []
	var farm: Array = Chapters.HOME.levels[0].steps
	var market: Array = Chapters.HOME.levels[1].steps
	var routines := [[farm[0], farm[1]], [farm[2]], [farm[3], farm[4]], [market[0]], [market[1]], [market[2]]]
	selected.sort()
	for n in selected:
		steps.append_array(routines[n])
	game.save.set_value("practice", "tasks", selected.duplicate())
	stats["practice_tasks"] = selected.duplicate()
	_start_task()

func _pause_changed(value: bool) -> void:
	if value:
		_clear_input()
		if phase == "active" and task.kind == "sweep":
			cursor = 0
		reset_contacts = true
		if phase == "active" and task.kind == "shield":
			since = t
			shield_hold = 0.0

func _clear_input() -> void:
	turn_finger = -1
	on_course = 0.0
	fingers.clear()
	board_angles.clear()
	holder = ""
	input_source = ""
	sweep_id = -1

func _start_task() -> void:
	task = steps[index]
	cursor = 0
	aim_angle = 0
	_clear_input()
	phase = "show" if task.kind in ["memory", "islands"] else "active"
	since = t
	shown_hint = false
	game.shell.set_status(task.cue)
	game.kili.quiet()
	if activity.name == "Forest Camp" and task.kind == "choice":
		if DisplayServer.get_name() != "headless" and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH) and not AudioServer.is_bus_mute(0):
			var voices := DisplayServer.tts_get_voices_for_language("en")
			if not voices.is_empty():
				DisplayServer.tts_speak(task.cue, voices[0])
	if uses_chase():
		game.chase.target_speed = 1.1 if task.kind in ["aim", "steer", "tap"] else 0.0

func target() -> Vector2:
	match task.kind:
		"choice": return SLOTS[3 + int(task.route[cursor])]
		"turn", "shield": return DIAL
	return spot(task.route[cursor])

## The board tracker and renderer share the same landmarks, in the artwork's
## 1920 x 1080 coordinates. Plan buttons and multiple choice use the UI grid.
func spot(slot: int) -> Vector2:
	match activity.bg:
		"world/c4_whale_net":
			return [Vector2(470, 195), Vector2(945, 175), Vector2(1435, 185),
				Vector2(125, 535), Vector2(935, 935), Vector2(1790, 535)][slot]
		"world/c4_harbour":
			return [Vector2(300, 705), Vector2(1280, 690), Vector2(1690, 690),
				Vector2(310, 880), Vector2(1510, 835), Vector2(1735, 920)][slot]
		"world/c7_night_path":
			return [Vector2(690, 575), Vector2(1130, 420), Vector2(1400, 540),
				Vector2(390, 865), Vector2(895, 900), Vector2(1370, 830)][slot]
		"world/c8_village_square":
			return [Vector2(610, 645), Vector2(1320, 637), Vector2(1515, 796),
				Vector2(404, 798), Vector2(960, 915), Vector2(955, 920)][slot]
	if task.get("petals", false):
		return Vector2(960, 647) + Vector2(355, 212) * Vector2.from_angle(-PI / 2 + slot * TAU / 6)
	if activity.bg == "world/c8_farm_fields" and task.kind in ["sweep", "place", "lift", "hold", "tap"]:
		return Vector2([472, 790, 1080][slot % 3], 565 if slot < 3 else 823)
	if activity.vehicle != "" and task.kind in ["steer", "aim", "tap"]:
		# Bring each encounter closer, then let it wait within reach.
		var approach := smoothstep(0.0, 2.0, t - since)
		return SLOTS[slot] + Vector2(0, -82.0 * (1.0 - approach))
	return SLOTS[slot]

func step(delta: float) -> void:
	t += delta
	if activity.vehicle != "":
		hull_lane = lerpf(hull_lane, vehicle_lane, 1.0 - exp(-7.0 * delta))
		if uses_chase():
			game.chase.cam_x = lerpf(game.chase.cam_x, hull_lane * 0.85, 1.0 - exp(-3.0 * delta))
	if phase == "intro":
		if t >= 3.0:
			_start_task()
		return
	if phase == "between":
		if t - last_hit >= 0.55:
			index += 1
			if index < steps.size():
				_start_task()
			else:
				_end_activity()
		return
	if phase == "show":
		if t - since >= 0.45 + task.route.size() * BEAT:
			phase = "active"
			since = t
			game.kili.say("Your turn. Follow the same order.")
		return
	if phase != "active":
		return
	if reset_contacts:
		if game.tracker.points().is_empty() and game.tracker.present.is_empty():
			reset_contacts = false
		return
	if t - since > 9.0 and not shown_hint:
		shown_hint = true
		hint()
		game.kili.point(task.cue)
	if t - last_hit < 0.35:
		return
	match task.kind:
		"islands":
			_read_turn()
		"turn", "aim", "steer":
			_read_turn()
			var lined_up := aligned() if task.kind == "steer" else absf(angle_difference(aim_angle, deg_to_rad(task.route[cursor]))) < 0.14
			on_course = on_course + delta if lined_up and input_source != "" else 0.0
			if task.kind in ["steer", "turn"] and on_course >= 0.30:
				_win(steering_at, input_source)
		"place", "hold", "lift", "fish":
			if holder != "":
				if holder.begins_with("board:"):
					var board: String = holder.trim_prefix("board:")
					if not game.tracker.present.has(board):
						holder = ""
						return
					held_at = game.tracker.present[board].centre
					if held_at.distance_to(target()) > RADIUS:
						holder = ""
						return
				var age := t - held_since
				if task.kind in ["place", "hold"] and age >= 0.9:
					_win(held_at, "hold" if holder.begins_with("finger:") else "board")
		"shield":
			var covered := false
			for p: Vector2 in game.tracker.points():
				if p.distance_to(DIAL) < RADIUS:
					covered = true
					held_at = p
					break
			shield_hold = shield_hold + delta if covered else 0.0
			if task.route[cursor] == 0 and covered:
				_retry("Blue is water. Let it splash.")
				reset_contacts = true
			elif t - since >= 2.4:
				if task.route[cursor] == 0 or shield_hold >= 0.45:
					_win(held_at if covered else DIAL, "shield" if covered else "withhold")
				else:
					_retry("Red ball! Hold the shield.")

func aligned() -> bool:
	return absf(hull_lane - (int(task.route[cursor]) % 3 - 1)) < 0.36

func _read_turn() -> void:
	var present: Dictionary = game.tracker.present
	for id in board_angles.keys():
		if not present.has(id):
			board_angles.erase(id)
	for id in present:
		var angle: float = present[id].angle
		if board_angles.has(id):
			var change := angle_difference(board_angles[id], angle)
			if absf(change) > 0.005:
				aim_angle = clampf(aim_angle + change, -PI, PI)
				vehicle_lane = clampf(aim_angle / deg_to_rad(35), -1, 1)
				input_source = "board turn"
				steering_at = present[id].centre
				board_angles[id] = angle
		else:
			board_angles[id] = angle
		break

func board_placed(board: String, p: Vector2) -> void:
	if not _accept_input():
		return
	match task.kind:
		"row", "islands":
			_stroke(p, "board")
		"place", "hold", "lift", "fish":
			if p.distance_to(target()) <= RADIUS:
				_grasp("board:" + board, p)

func _lift_board(board: String) -> void:
	if game._playing() and phase == "active" and holder == "board:" + board:
		_release(holder, held_at)

func _accept_input() -> bool:
	return phase == "active" and not reset_contacts and t - last_hit >= 0.35

func _grasp(id: String, p: Vector2) -> void:
	holder = id
	held_at = p
	held_since = t

func _release(id: String, p: Vector2) -> void:
	if id != holder:
		return
	holder = ""
	if p.distance_to(target()) > RADIUS:
		return
	var age := t - held_since
	if task.kind == "lift" and age >= 0.45:
		_win(p, "board lift" if id.begins_with("board:") else "finger lift")
	elif task.kind == "fish":
		if fish_biting():
			_win(p, "board lift" if id.begins_with("board:") else "finger lift")
		else:
			_retry("Wait for the bite, then lift.")

## A patient who keeps holding gets another bite without restarting the cast.
func fish_biting() -> bool:
	var cycle := fmod(t - held_since, 4.8)
	return cycle >= 1.2 and cycle <= 3.8

func touch(id: int, p: Vector2, down: bool) -> void:
	if not down:
		if turn_finger == id:
			turn_finger = -1
		fingers.erase(id)
		if phase == "active":
			_release("finger:%s" % id, p)
			if sweep_id == id:
				sweep_id = -1
				cursor = 0
		return
	if not _accept_input():
		return
	fingers[id] = p
	match task.kind:
		"turn":
			var arm := p - DIAL
			if turn_finger < 0 and arm.length() >= 75 and arm.length() <= 275:
				turn_finger = id
				last_bearing = arm.angle()
		"aim", "steer": _finger_steer(p)
		"place", "hold", "fish", "lift":
			if holder == "" and p.distance_to(target()) <= RADIUS:
				_grasp("finger:%s" % id, p)
		"sweep":
			if p.distance_to(target()) <= RADIUS and cursor == 0:
				sweep_id = id
				_win(p, "sweep")

func drag(id: int, p: Vector2) -> void:
	if phase != "active" or not fingers.has(id):
		return
	fingers[id] = p
	if task.kind == "turn" and id == turn_finger and game.tracker.present.is_empty():
		var arm := p - DIAL
		if arm.length() < 75 or arm.length() > 275:
			turn_finger = -1
			return
		aim_angle = wrapf(aim_angle + angle_difference(last_bearing, arm.angle()), -PI, PI)
		last_bearing = arm.angle()
		input_source = "finger turn"
		steering_at = p
	elif task.kind in ["aim", "steer"]:
		_finger_steer(p)
	elif task.kind == "sweep" and sweep_id == id and p.distance_to(target()) <= RADIUS:
		_win(p, "sweep")
	elif holder == "finger:%s" % id and p.distance_to(target()) > RADIUS:
		holder = ""

func _finger_steer(p: Vector2) -> void:
	if not game.tracker.present.is_empty():
		return
	if p.y > 880:
		vehicle_lane = clampf((p.x - 960) / 420.0, -1, 1)
		aim_angle = vehicle_lane * deg_to_rad(35)
	else:
		return
	input_source = "finger"
	steering_at = p

func tap(p: Vector2) -> void:
	if phase == "intro":
		_start_task()
		return
	if phase == "plan":
		for n in PRACTICE.size():
			if p.distance_to(SLOTS[n]) < RADIUS:
				if n in selected:
					selected.erase(n)
				else:
					selected.append(n)
				return
		if p.distance_to(Vector2(960, 995)) < 90:
			_practice_start()
		return
	if not _accept_input():
		return
	if task.kind in ["row", "islands"]:
		_stroke(p, "finger")
	elif task.kind in ["tap", "aim", "choice", "memory"]:
		if p.distance_to(target()) <= RADIUS:
			if task.kind == "aim" and (input_source == "" or not aligned()):
				game.kili.point("Steer underneath it first.")
			else:
				_win(p, "tap")
		elif task.kind in ["choice", "memory"]:
			for i in (3 if task.kind == "choice" else 6):
				var option: Vector2 = SLOTS[3 + i] if task.kind == "choice" else spot(i)
				if p.distance_to(option) < RADIUS:
					_retry("Look again." if task.kind == "choice" else "Watch the lights again.")
					if task.kind == "memory":
						cursor = 0
						phase = "show"
					break

func _stroke(p: Vector2, source: String) -> void:
	if task.kind == "row":
		for side in [3, 5]:
			if p.distance_to(SLOTS[side]) < RADIUS:
				vehicle_lane = clampf(vehicle_lane + (0.32 if side == 3 else -0.32), -1, 1)
				game.chase.speed = 2.0
				if side == task.route[cursor]:
					_win(p, source + " oar")
				else:
					game.kili.point("Use the other oar.")
				return
	else:
		for side in [-1, 1]:
			if p.distance_to(SLOTS[4 + side]) <= RADIUS:
				vehicle_lane = clampf(roundf(vehicle_lane) + side, -1, 1)
				aim_angle = vehicle_lane * deg_to_rad(35)
				game.chase.speed = 1.6
				game.play_sound("soft")
				return
		if p.distance_to(SLOTS[4]) <= RADIUS:
			if roundi(vehicle_lane) + 1 == int(task.route[cursor]):
				game.chase.speed = 2.0
				_win(p, source + " dock")
			else:
				_retry("Watch the lighthouse code again.")
				phase = "show"
				cursor = 0

func _retry(words: String) -> void:
	shield_hold = 0.0
	mistakes += 1
	hint()
	game.kili.encourage(words)
	since = t

func _win(p: Vector2, source: String) -> void:
	on_course = 0.0
	if source != "withhold":
		record(p, t - since)
	stats.actions.append({"task": task.kind, "input": source, "target": task.route[cursor], "elapsed_s": snappedf(t - since, 0.01)})
	match task.kind:
		"fish", "row", "islands": game.play_sound("splash")
		"place", "lift": game.play_sound("wood" if game.chapter in [4, 6] else "soft")
		"turn": game.play_sound("latch")
		"shield": game.play_sound("wood" if source == "shield" else "splash")
		_: game.play_sound("chime")
	if task.has("burst"):
		game.fx.burst(task.burst, p, 230.0, 16.0)
	if task.kind == "aim" and game.chapter == 5:
		game.chase.modulate = Color.WHITE.lerp(Color("b7ecac"), (cursor + 1.0) / task.route.size())
	holder = ""
	cursor += 1
	shield_hold = 0.0
	since = t
	last_hit = t
	shown_hint = false
	input_source = ""
	if cursor >= task.route.size():
		phase = "between"
		sweep_id = -1

func _end_activity() -> void:
	phase = "ending"
	game.chase.target_speed = 0.0
	if activity.has("ending"):
		_story()
	else:
		_finish()

func _story() -> void:
	var pages := []
	for words in activity.ending.lines:
		pages.append({"picture": activity.ending.pic, "text": words})
	if activity.name == "Festival":
		game.story.draw_extra = _show_statue
	game.story.done.connect(_after_story, CONNECT_ONE_SHOT)
	game.story.play(pages)

func _after_story() -> void:
	if activity.ending.rest != "":
		game.rest(_finish, activity.ending.rest)
	else:
		_finish()

func _show_statue(canvas: Control) -> void:
	if game.story.index != 1:
		return
	var statue := Sheet.tex("rewards/hero_statue")
	var height := 570.0
	var size := statue.get_size() * (height / statue.get_height())
	canvas.draw_texture_rect(statue, Rect2(Vector2(960 - size.x / 2, 220), size), false)
	Ink.label(canvas, Vector2(960, 810), game.hero.who.capitalize() + " · Hero of Malarpuram", 1600, 52)

func _finish() -> void:
	phase = "done"
	if activity.has("ending"):
		for item in activity.ending.items:
			game.save_item(item)
		if activity.ending.seed != "":
			game.save_seed(activity.ending.seed)
	if activity.name == "Kayal's Oars" and "kayal" not in game.save.get_value("player", "items", []):
		game.coins = maxi(0, game.coins - 10)
		game.save_item("kayal")
	if activity.get("harvest", false) or (activity.get("practice", false) and 5 in selected):
		game.coins += 6
	if activity.get("harvest", false) or (activity.get("practice", false) and 4 in selected):
		var families := mini(4, 1 + int(game.save.get_value("farm", "families", 0)))
		game.save.set_value("farm", "families", families)
		return_caption = "%d of 4 families home" % families
	if activity.get("practice", false):
		game.save.set_value("practice", "last_day", Time.get_date_string_from_system())
		stats["season"] = SEASONS[season]
	stats["retries"] = mistakes
	game.play_sound("win")
	var outcome: String = activity.outcome
	if return_caption != "":
		outcome = "Market earnings: 6 coins · " + return_caption if activity.get("harvest", false) else return_caption
	finished.emit(maxi(1, 3 - mistakes), game.level_name() + " complete!", outcome)

func draw(canvas: Control) -> void:
	View.paint(self, canvas)
