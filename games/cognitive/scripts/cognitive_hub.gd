extends Control
## Shared engine of Memory Meadow, Melody Steps and Focus Finder in 2D.
## Each game has its own scene (memory_meadow, melody_steps, focus_finder.tscn)
## that sets `game`. Menus, pause and results come from the shared game shell.
## All delayed gameplay advances through _process, so pause freezes every phase.
## Each level lasts one minute (the shell's clock): a cleared meadow is dealt again, a
## finished tune starts a new one, and objects to find keep coming.
const Profile = preload("res://scripts/core/profile.gd")
const Art = preload("res://games/cognitive/scripts/cognitive_art.gd")
const Tile = preload("res://games/cognitive/scripts/cognitive_tile_2d.gd")
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")
const Fx = preload("res://games/cognitive/scripts/cognitive_fx.gd")
const Shell = preload("res://scripts/common/game_shell.gd")
const LEVEL_NOTES := [["4 pairs", "6 pairs", "8 pairs"],
	["4 notes, slow", "6 notes", "8 notes, fast"],
	["5 objects", "8 objects", "12 look-alikes"]]
const ACCENTS := [Color("4f8a3c"), Color("2f7fa8"), Color("b8732a")]
const NAMES = ["Memory Meadow", "Melody Steps", "Focus Finder"]
## GameName in sessions.csv, and the patient profile's name for each game.
const GAME_IDS := ["MEMORY-MEADOW", "MELODY-STEPS", "FOCUS-FINDER"]

## The board lies to the right of the host.
const BOARD_AREA := Rect2(500, 140, 1360, 920)
const MELODY_AREA := Rect2(520, 215, 1300, 860)
## With a reach check the cards may use the whole table below the HUD (Profile.cog_fan).
const FAN_BOUNDS := Rect2(20, 140, 1880, 930)
const HOST_PLACE := [Vector2(250, 990), Vector2(235, 985), Vector2(235, 1020)]
## The elephant, peacock and red panda: kept small, so they do not take over the screen.
const HOST_SIZE := [420.0, 520.0, 380.0]
## How long two different flowers stay open, after the second one has opened.
const LOOK_TIME := [1.3, 0.9, 0.6]
## One finger can break the infrared beams twice; a second touch this close in
## time and place is the same touch.
const SAME_TOUCH_TIME := 0.22
const SAME_TOUCH_DISTANCE := 120.0
## C major pentatonic, so every melody sounds pleasant.
const NOTE_HERTZ := [261.63, 293.66, 329.63, 392.0, 440.0, 523.25]
const ICON := {home = 0, pause = 1, sound = 4, muted = 5, clock = 6, star = 7, no_star = 8, look = 11, hand = 12}

static var _notes: Array[AudioStreamWAV] = []

## The one game this scene plays: 0 Memory Meadow, 1 Melody Steps, 2 Focus Finder.
@export_range(0, 2) var game := 0
var shell: Control
## Tests switch this off, so that they never touch the saved best scores.
@export var persist := true
var mode := 0
var difficulty := 0
var state := "ready"
var score := 0
var attempts := 0
var correct := 0
var elapsed := 0.0
var stage := 1
var phase := ""
var delay := 0.0
var cards: Array = []
var selected: Array = []
var matched: Array = []
var sequence: Array = []
var sequence_index := 0
var playback := 0
var target := -1
var buttons: Array[Node2D] = []
var best: Dictionary = {}
var reduced_motion := false
var completed_level := false
var session_themes: Array = []
var _last_themes: Array = []
var _celebrations := 0
var _last_touch_time := -10.0
var _last_touch_place := Vector2.ZERO
var _touch_clock := 0.0
var _note_players: Array[AudioStreamPlayer] = []

@onready var board: Node2D = %Board
@onready var host: Node2D = %Host
@onready var ambient: Node2D = %Ambient
@onready var fx: Node2D = %Fx
@onready var target_tile: Node2D = %TargetIcon
@onready var status_label: Label = %Status
@onready var progress: ProgressBar = %Progress


func focus_goal() -> int:
	return [5, 8, 12][difficulty]


func melody_goal() -> int:
	return [4, 6, 8][difficulty]


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load("user://cognitive_progress.cfg") == OK:
		best = config.get_value("progress", "best", {})
	_make_note_players()
	mode = game
	# The shell's status pill shows the task; the old label only holds the text.
	status_label.get_parent().hide()
	shell = Shell.new()
	shell.title = NAMES[mode]
	shell.levels = ["Discover", "Develop", "Challenge"]
	shell.notes = LEVEL_NOTES[mode]
	shell.accent = ACCENTS[mode]
	shell.dim = 0.3
	add_child(shell)
	shell.start_pressed.connect(func(level: int):
		difficulty = level
		start_session())
	shell.pause_changed.connect(func(_paused: bool): toggle_pause())
	shell.stop_pressed.connect(func():
		if state in ["playing", "paused"]: finish(false, true)
		prepare())
	shell.time_up.connect(func(): finish(correct > 0))
	_lock_levels()
	difficulty = shell.level
	prepare()


func _exit_tree() -> void:
	Art.release_all()


func prepare() -> void:
	difficulty = clampi(difficulty, 0, 2)
	completed_level = false
	state = "ready"
	score = 0
	attempts = 0
	correct = 0
	elapsed = 0
	stage = 1
	delay = 0.0
	phase = ""
	target = -1
	fx.clear()
	status_label.text = ""
	%Background.texture = Art.texture("%s/%s_1" % [Art.GAMES[mode].dir, Art.GAMES[mode].bg])
	# The sheets of this game load while the player reads the menu.
	Art.keep_only(Art.menu_sheets() + Art.game_sheets(mode, difficulty))
	make_board()
	update_hud()


func make_board() -> void:
	for child in board.get_children():
		board.remove_child(child)
		child.queue_free()
	buttons.clear()
	cards.clear()
	selected.clear()
	matched.clear()
	var count := _board_shape(difficulty).x
	if mode == 0:
		for index in count: cards.append(floori(index / 2.0))
		cards.shuffle()
	var layout := _board_layout(difficulty)
	var icons := _choose_memory_icons(floori(count / 2.0)) if mode == 0 else []
	for index in count:
		var tile := Tile.new()
		tile.kind = [Tile.Kind.FLOWER, Tile.Kind.MUSICIAN, Tile.Kind.DISC][mode]
		tile.level = difficulty
		tile.reduced_motion = reduced_motion
		tile.side = layout.side
		tile.position = board.to_local(layout.centres[index])
		if mode == 0: tile.set_icon(icons[cards[index]])
		elif mode == 1: tile.set_icon(index)
		board.add_child(tile)
		tile.appear(0.15 + 0.05 * index)
		buttons.append(tile)
	target_tile.reduced_motion = reduced_motion
	target_tile.hide()


## Cards (x) and columns (y) of a level's board.
func _board_shape(level: int) -> Vector2i:
	match mode:
		0: return Vector2i([8, 12, 16][level], 4)
		2:
			var count: int = [6, 9, 12][level]
			return Vector2i(count, 3 if count < 12 else 4)
	return Vector2i(6, 3)


## A level's board on the screen: {"centres" (screen px), "side" (px), "fits"}.
## With a reach check the cards lie on curved rows over the patient's reach (Profile.cog_fan):
## every card inside 80% of the reach in its direction, no smaller than the targets the patient
## hits reliably (target accuracy), clear of the host, the magnifier and the HUD.
## "fits" false: they do not fit (the level is locked; its own layout is given).
## No assessment: the game's own grid.
func _board_layout(level: int) -> Dictionary:
	var shape := _board_shape(level)
	var columns := shape.y
	var rows := ceili(float(shape.x) / columns)
	var area := MELODY_AREA if mode == 1 else BOARD_AREA
	var pitch := Vector2(area.size.x / columns, area.size.y / rows)
	var side := minf(maxf(_tile_side(pitch, rows), Profile.min_target_px()), minf(pitch.x, pitch.y) * 0.98)
	var origin := board.global_position + area.position
	var own := []
	for index in shape.x:
		own.append(origin + pitch * Vector2(index % columns + 0.5, floorf(float(index) / columns) + 0.5))
	var fitted := Profile.cog_fan(shape.x, own, side, FAN_BOUNDS, _keep_clear())
	if fitted.is_empty(): return {"centres": own, "side": side, "fits": false}
	fitted.fits = true
	return fitted


## What the cards must not cover: the host (its usual size and place), Focus Finder's
## magnifier and Melody Steps' row of stars.
func _keep_clear() -> Array:
	var size: float = HOST_SIZE[mode]
	var at: Vector2 = HOST_PLACE[mode]
	var out := [Rect2(at.x - size * 0.35, at.y - size * 0.8, size * 0.7, size * 0.8)]
	if mode == 2: out.append(Rect2(target_tile.position - Vector2(170, 170), Vector2(340, 340)))
	if mode == 1: out.append(Rect2(%Steps.position - Vector2(300, 45), Vector2(600, 90)))
	return out


## Levels the patient cannot reach yet are locked on the start screen (Profile.cog_level_block).
func _lock_levels() -> void:
	var closed := []
	var blocks := []
	for level in 3:
		var block := Profile.cog_level_block(GAME_IDS[mode], level, _board_layout(level).fits)
		blocks.append(block)
		closed.append(block != "")
	var all_note := "Reach under 20 cm  ·  your therapist will decide" if "short" in blocks else "Needs more reach  ·  ask your therapist"
	shell.set_locked(closed, "Needs more reach", all_note)
	if true in closed:
		Session.log_event("levels_locked", {"game": GAME_IDS[mode], "locked": blocks, "reach_ahead_mm": snappedf(Profile.reach_ahead(), 1.0)})


func _tile_side(pitch: Vector2, rows: int) -> float:
	match mode:
		0: return 370.0 if rows == 2 else (324.0 if rows == 3 else 262.0)
		1: return 400.0
	return 350.0 if rows == 2 else minf(pitch.x, pitch.y) * 0.96


## Easy boards mix two kinds of object; harder ones use one kind, whose objects
## are more alike.
func _choose_memory_icons(pairs: int) -> Array:
	_pick_themes(2 if difficulty == 0 else 1)
	var icons := []
	for part in session_themes.size():
		var theme_cells := range(16)
		theme_cells.shuffle()
		for i in floori(float(pairs) / session_themes.size()):
			icons.append(session_themes[part] * 16 + theme_cells[i])
	return icons


## Never the same themes twice in a row.
func _pick_themes(count: int) -> void:
	var fresh := range(Art.PLAIN_THEMES).filter(func(item): return item not in _last_themes)
	fresh.shuffle()
	session_themes = fresh.slice(0, count)
	_last_themes = session_themes.duplicate()
	var needed := session_themes.duplicate()
	if mode == 2 and difficulty == 2: needed.append_array([Art.FIRST_LOOKALIKE, Art.FIRST_LOOKALIKE + 1])
	Art.request(Art.object_sheets(needed))


func _input(event: InputEvent) -> void:
	if TouchButtons.is_finger_down(event):
		var button := TouchButtons.button_at(self, event.position)
		if button == null: return
		get_viewport().set_input_as_handled()
		if not _is_same_touch(event.position): TouchButtons.press(button)


func _is_same_touch(point: Vector2) -> bool:
	var same := _touch_clock - _last_touch_time < SAME_TOUCH_TIME and point.distance_to(_last_touch_place) < SAME_TOUCH_DISTANCE
	if not same:
		_last_touch_time = _touch_clock
		_last_touch_place = point
	return same


func _unhandled_input(event: InputEvent) -> void:
	# A mouse click also arrives as a touch (emulate_touch_from_mouse).
	if state != "playing" or not (event is InputEventScreenTouch and event.pressed): return
	for index in buttons.size():
		if buttons[index].contains(event.position):
			get_viewport().set_input_as_handled()
			if _is_same_touch(event.position): return
			fx.ring(event.position)
			on_tile(index)
			return


func start_session() -> void:
	prepare()
	state = "playing"
	%ClickSound.play()
	var info: Dictionary = Art.GAMES[mode]
	%Background.texture = Art.texture("%s/%s_%d" % [info.dir, info.bg, difficulty + 1])
	for item in [host, ambient, fx]: item.reduced_motion = reduced_motion
	ambient.setup(mode, difficulty)
	host.setup(info, HOST_SIZE[mode])
	host.position = HOST_PLACE[mode]
	_celebrations = 0
	if mode == 1:
		sequence.clear()
		next_sequence()
	elif mode == 2:
		_pick_themes(2)
		host.rest_with("search", 3.0)
		next_focus()
	else:
		host.play_once("water")
		_show_pairs()
	update_hud()


## Recording: each pair to find is a target, numbered on from the boards before.
func _show_pairs() -> void:
	status_label.text = "Find a pair"
	for pair in cards.size() / 2: Session.target_shown(correct + pair + 1, Vector2.INF, 0.0, {"pairs": cards.size() / 2})


func toggle_pause() -> void:
	if state == "playing": state = "paused"
	elif state == "paused": state = "playing"
	update_hud()


func _process(delta: float) -> void:
	_touch_clock += delta
	Art.poll()
	if state == "ready": return
	if state == "finished":
		host.advance(delta)
		fx.advance(delta)
		return
	if state != "playing": return
	for tile in buttons: tile.advance_animation(delta)
	target_tile.advance_animation(delta)
	host.advance(delta)
	ambient.advance(delta)
	fx.advance(delta)
	elapsed += delta
	if delay > 0:
		delay -= delta
		if delay <= 0: advance_phase()
	update_hud()


func on_tile(index: int) -> void:
	if state != "playing" or phase != "": return
	var tried := attempts
	var right := correct
	match mode:
		0: _on_flower(index)
		1: _on_musician(index)
		2: _on_disc(index)
	# Recording (Session): every attempt is a hit (right) or a miss (wrong).
	if attempts > tried:
		var info := {"tile": index}
		if correct > right: Session.target_hit(attempts, buttons[index].global_position, info)
		else: Session.target_missed(attempts, buttons[index].global_position, info)
	update_hud()


func _on_flower(index: int) -> void:
	if index in matched or index in selected: return
	%ClickSound.play()
	selected.append(index)
	buttons[index].reveal(true)
	buttons[index].bounce()
	if selected.size() == 1:
		host.rest_with("think", 2.5)
		return
	attempts += 1
	if cards[selected[0]] == cards[selected[1]]:
		correct += 1
		score += 100
		%SuccessSound.play()
		matched.append_array(selected)
		for item in selected:
			buttons[item].mark_matched()
			fx.burst(buttons[item].global_position, Fx.PETALS if matched.size() % 4 else Fx.STARS)
		selected.clear()
		status_label.text = "Lovely match!"
		_celebrate("happy")
		# A cleared meadow is planted again while the minute lasts.
		if matched.size() == cards.size():
			phase = "new_meadow"
			delay = 1.6
	else:
		status_label.text = "Try again. Remember these two."
		host.play_once("encourage")
		host.then_rest_with("", 0.0)
		phase = "hide_cards"
		delay = Tile.OPEN_TIME + LOOK_TIME[difficulty]


func _on_musician(index: int) -> void:
	attempts += 1
	_play_note(index)
	buttons[index].play_note(0.6)
	fx.note(buttons[index].global_position + Vector2(0, -190), index)
	if index == sequence[sequence_index]:
		correct += 1
		score += 25
		sequence_index += 1
		if sequence_index == sequence.size():
			score += 100
			%SuccessSound.play()
			if stage == melody_goal():
				# The whole tune: a new one begins, short again.
				stage = 1
				sequence.clear()
				status_label.text = "A whole tune! Here is a new one."
			else:
				stage += 1
				status_label.text = "Beautiful! One more step."
			host.play_once("happy")
			for tile in buttons: tile.be_happy(1.1)
			fx.burst(buttons[index].global_position + Vector2(0, -80), Fx.NOTES + Fx.STARS)
			phase = "next_sequence"
			delay = 1.5
	else:
		status_label.text = "Let's watch that once more."
		host.play_once("encourage")
		phase = "repeat_sequence"
		delay = [1.6, 1.4, 1.2][difficulty]


func _on_disc(index: int) -> void:
	attempts += 1
	if cards[index] == target:
		correct += 1
		score += 50
		%SuccessSound.play()
		status_label.text = "You found it!"
		buttons[index].highlight(true)
		fx.burst(buttons[index].global_position, Fx.LEAVES + Fx.STARS)
		_celebrate("found")
		phase = "next_focus"
		delay = 0.6
	else:
		%ClickSound.play()
		status_label.text = "Not that one. Look once more."
		buttons[index].shake()
		host.play_once("encourage")
		host.then_rest_with("search", 2.0)


## Two different celebrations take turns.
func _celebrate(first: String) -> void:
	host.play_once(first if _celebrations % 2 == 0 else "dance")
	host.then_rest_with("search" if mode == 2 else "", 3.0)
	_celebrations += 1


func next_sequence() -> void:
	sequence.append(randi_range(0, 5))
	# Recording: each tune to repeat is a target, its notes in Misc.
	Session.target_shown(sequence.size(), Vector2.INF, 0.0, {"notes": sequence.duplicate()})
	begin_playback()


func begin_playback() -> void:
	sequence_index = 0
	playback = 0
	status_label.text = "Watch and listen"
	host.loop("conduct")
	phase = "flash"
	delay = 0.8


func advance_phase() -> void:
	match phase:
		"hide_cards":
			for index in selected: buttons[index].reveal(false)
			selected.clear()
			status_label.text = "Find a pair"
			phase = ""
		"new_meadow":
			phase = ""
			make_board()
			_show_pairs()
		"next_sequence": next_sequence()
		"repeat_sequence": begin_playback()
		"flash":
			var length: float = [0.85, 0.65, 0.45][difficulty]
			var index: int = sequence[playback]
			buttons[index].highlight(true, minf(0.6, length))
			_play_note(index)
			fx.note(buttons[index].global_position + Vector2(0, -190), index)
			phase = "unflash"
			delay = length
		"unflash":
			buttons[sequence[playback]].highlight(false)
			playback += 1
			if playback == sequence.size():
				phase = ""
				status_label.text = "Your turn"
				host.rest_with("listen", 5.0)
			else:
				phase = "flash"
				delay = 0.3
		"next_focus": next_focus()
	update_hud()


func next_focus() -> void:
	phase = ""
	var previous := target
	cards = _choose_focus_icons(buttons.size())
	target = cards[0]
	if target == previous:
		target = cards[1]
	cards.shuffle()
	for index in buttons.size():
		buttons[index].highlight(false)
		buttons[index].set_icon(cards[index])
		buttons[index].reveal(true, false)
		buttons[index].flip_in(0.025 * index)
	target_tile.set_icon(target)
	# Recording: the tile to find is the target.
	var at := cards.find(target)
	Session.target_shown(correct + 1, buttons[at].global_position if at >= 0 else Vector2.INF, 0.0, {"tile": at})
	target_tile.flip_in(0.0)
	target_tile.show()
	status_label.text = "Find this object"


## Distinct icons. Level 3 uses groups of four look-alikes in two of three rounds.
func _choose_focus_icons(count: int) -> Array:
	var icons := []
	if difficulty == 2 and correct % 3 != 2:
		var sheet := Art.FIRST_LOOKALIKE + correct % 2
		var groups := range(4)
		groups.shuffle()
		for group in groups.slice(0, floori(count / 4.0)):
			for variant in 4: icons.append(sheet * 16 + group * 4 + variant)
	else:
		var themes := session_themes if difficulty == 0 else [session_themes[correct % 2]]
		for theme_id in themes:
			var theme_cells := range(16)
			theme_cells.shuffle()
			for i in floori(float(count) / themes.size()): icons.append(theme_id * 16 + theme_cells[i])
	icons.shuffle()
	return icons


func stars() -> int:
	if correct == 0: return 0
	if mode == 0:
		# Turning over flowers takes luck as well as memory, so this is generous.
		var tries := float(attempts) / maxi(1, correct)
		return 3 if tries <= 2.0 else (2 if tries <= 3.0 else 1)
	var accuracy := float(correct) / maxi(1, attempts)
	return 3 if accuracy >= 0.9 else (2 if accuracy >= 0.7 else 1)


func update_hud() -> void:
	if shell and state in ["playing", "paused"]:
		var parts := [status_label.text if status_label.text != "" else NAMES[mode]]
		parts.append("%d points" % score)
		shell.set_status("   •   ".join(parts))
	%HUD.visible = state in ["playing", "paused"]
	for item in [board, ambient]: item.visible = state != "ready"
	host.visible = state != "ready"
	target_tile.visible = mode == 2 and state != "ready"
	%Steps.visible = mode == 1 and state != "ready"
	if mode == 1:
		var watching := phase in ["flash", "unflash"]
		%Steps.show_steps(sequence.size(), playback + int(phase == "unflash") if watching else sequence_index)
	match mode:
		0: progress.value = 100.0 * matched.size() / maxi(1, cards.size())
		1: progress.value = 100.0 * (stage - 1) / melody_goal()
		2: progress.value = 100.0 * (correct % focus_goal()) / focus_goal()
	for index in buttons.size():
		buttons[index].disabled = state != "playing" or phase != "" or index in matched


func finish(completed: bool, quiet := false) -> void:
	if state not in ["playing", "paused"]: return
	state = "finished"
	completed_level = completed
	phase = ""
	var key := "%d_%d" % [mode, difficulty]
	best[key] = maxi(score, int(best.get(key, 0)))
	_save_best()
	update_hud()
	if quiet: return
	if completed:
		host.loop("cheer")
		fx.confetti()
	else:
		host.rest_with("encourage", 4.0)
	var headline := "Time is up!" if completed else "Well practised"
	shell.finish(stars(), headline, "%d points  •  %d right in %d tries  •  best %d" % [score, correct, attempts, best[key]])


func _save_best() -> bool:
	if not persist: return true
	var config := ConfigFile.new()
	config.set_value("progress", "best", best)
	return config.save("user://cognitive_progress.cfg") == OK


func _make_note_players() -> void:
	if _notes.is_empty():
		for hertz in NOTE_HERTZ: _notes.append(_pluck(hertz))
	for index in _notes.size():
		var player := AudioStreamPlayer.new()
		player.name = "Note%dSound" % index
		player.stream = _notes[index]
		player.volume_db = -5.0
		add_child(player)
		_note_players.append(player)


func _play_note(index: int) -> void:
	_note_players[index].play()


## A soft plucked tone.
func _pluck(hertz: float) -> AudioStreamWAV:
	const RATE := 22050
	var count := int(RATE * 0.9)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var wave := sin(TAU * hertz * t) + 0.35 * sin(TAU * hertz * 2.0 * t) * exp(-t * 6.0) + 0.12 * sin(TAU * hertz * 3.0 * t) * exp(-t * 9.0)
		var envelope := minf(1.0, t / 0.008) * exp(-t * 4.2) * minf(1.0, (0.9 - t) / 0.05)
		bytes.encode_s16(i * 2, int(wave * envelope * 18000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	return stream
