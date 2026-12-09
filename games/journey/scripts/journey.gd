extends Control
## Journey Home: the story adventure. Chapters are listed in CHAPTERS; each has a
## place (the chase view's horizon, ground and roadside) and its levels.
## This scene owns everything levels share: the chase view, the hero, Kili, effects,
## the story player, the hero choice, the campfire rest, saving and the therapist log.
## Each level is its own script (level_*.gd); the shared shell gives the menus.
##
## Input: the IR frame gives taps (via the board tracker), raw contacts (for sweeping,
## holding and turning by hand) and standing boards with their angle.

const Shell = preload("res://scripts/common/game_shell.gd")
const Library = preload("res://games/pegboard/scripts/peg_library.gd")
const Tracker = preload("res://games/pegboard/scripts/peg_tracker.gd")
const Sheet = preload("res://games/journey/scripts/sheet.gd")
const Chase = preload("res://games/journey/scripts/chase_view.gd")
const Hero = preload("res://games/journey/scripts/hero.gd")
const Kili = preload("res://games/journey/scripts/kili.gd")
const Fx = preload("res://games/journey/scripts/fx.gd")
const Story = preload("res://games/journey/scripts/story_player.gd")
const FONT := preload("res://assets/fonts/Nunito-SemiBold.ttf")
const SAVE := "user://journey.cfg"
const LOG := "user://journey_log.jsonl"
const JourneyAudio = preload("res://games/journey/scripts/journey_audio.gd")
const CoastalChapters = preload("res://games/journey/scripts/coastal_chapters.gd")
const CoastalLevel = preload("res://games/journey/scripts/level_coastal.gd")

const C2_PROPS := [[0, 1.0, "edge"], [1, 1.0, "edge"], [0, 1.1, "edge"], [13, 0.9, "edge"], [3, 1.0, "edge"],
	[2, 4.6, "far"], [4, 1.6, "far"], [7, 1.6, "far"], [8, 1.2, "far"], [10, 1.4, "far"], [11, 4.8, "far"],
	[12, 3.0, "far"], [15, 1.5, "far"], [1, 1.0, "far"], [1, 1.0, "far"]]
## Chapter names also label the illustrated chapter picker.
const CHAPTER_NAMES := ["Giant Road", "Hill Trail", "Desert Highway", "The Harbour", "Pirate Attack",
	"Storm Skies", "The Forest", "Home"]
const CHAPTERS := [
	{"title": "Chapter 1 · The Giant Road",
		"world": {"horizon": "world/c1_road_horizon", "line": 576.0, "ground": "world/c1_road_ground",
			"props": "world/c1_road_props_4x4", "table": Chase.C1_PROPS, "verge": Color("6f9a3c"), "haze": Color("c9cfae"),
			"curve": 0.0, "road_half": 2.4},
		"levels": [
			{"name": "Prologue", "note": "The storm", "script": preload("res://games/journey/scripts/level_prologue.gd")},
			{"name": "Boulder Run", "note": "Tap the cracks", "script": preload("res://games/journey/scripts/level_boulders.gd")},
			{"name": "Spark Stones", "note": "Stand a board", "script": preload("res://games/journey/scripts/level_boulders.gd"),
				"opts": {"spark": true}},
			{"name": "Six Chests", "note": "Find the key", "script": preload("res://games/journey/scripts/level_chests.gd")},
			{"name": "Shila's Gate", "note": "Turn the rings", "script": preload("res://games/journey/scripts/level_gate.gd")},
		]},
	{"title": "Chapter 2 · Hill Trail",
		"world": {"horizon": "world/c2_hills_horizon", "line": 652.0, "ground": "world/c2_hills_ground",
			"props": "world/c2_hills_props_4x4", "table": C2_PROPS, "verge": Color("3f7a2e"), "haze": Color("7d9450"),
			"curve": 1.4, "road_half": 1.5},
		"levels": [
			{"name": "Chain Repair", "note": "Same order", "script": preload("res://games/journey/scripts/level_chain.gd")},
			{"name": "Tea-Hill Ride", "note": "Turn to steer", "script": preload("res://games/journey/scripts/level_ride.gd")},
			{"name": "Race the Sunset", "note": "Hold uphill", "script": preload("res://games/journey/scripts/level_ride.gd"),
				"opts": {"sunset": true}},
			{"name": "Firefly Bridge", "note": "Fill the gaps", "script": preload("res://games/journey/scripts/level_bridge.gd"),
				"world": {"curve": 0.0}},
		]},
	{"title": "Chapter 3 · Desert Highway",
		"world": {"horizon": "world/c3_desert_horizon", "line": 580.0, "ground": "world/c3_desert_ground",
			"props": "world/c3_desert_props_4x4", "table": [[0, 1.6, "edge"], [3, 0.7, "edge"], [9, 0.8, "edge"],
				[2, 3.0, "far"], [5, 2.0, "far"], [10, 3.5, "far"], [14, 2.1, "far"]],
			"verge": Color("c39558"), "haze": Color("e6c389"), "curve": 0.5, "road_half": 2.4},
		"levels": [
			{"name": "Coin Locks", "note": "Pay at the pump", "script": preload("res://games/journey/scripts/level_coin_locks.gd")},
			{"name": "Fill to the Green", "note": "Hold and release", "script": preload("res://games/journey/scripts/level_fuel.gd")},
			{"name": "Desert Highway", "note": "Find the clear lane", "script": preload("res://games/journey/scripts/level_highway.gd")},
			{"name": "Sona's Stepwell", "note": "Follow the steps", "script": preload("res://games/journey/scripts/level_stepwell.gd")},
		]},
	CoastalChapters.HARBOUR, CoastalChapters.PIRATES, CoastalChapters.SKIES,
	CoastalChapters.FOREST, CoastalChapters.HOME,
]
const SOUNDS := {
	"wood": ["res://assets/audio/journey/wood.ogg", -7.0],
	"metal": ["res://assets/audio/journey/metal.ogg", -9.0],
	"latch": ["res://assets/audio/journey/latch.ogg", -8.0],
	"splash": ["res://assets/audio/ocean/splash.ogg", -10.0],
	"click": ["res://assets/audio/click_001.ogg", 0.0],
	"soft": ["res://assets/audio/click_001.ogg", -10.0],
	"chime": ["res://assets/images/dosa_early_late_vfx_and_sounds/sounds/03_perfect_pick_chime.wav", -2.0],
	"pop": ["res://assets/audio/select_001.ogg", -4.0],
	"break": ["res://assets/images/dosa_early_late_vfx_and_sounds/sounds/04_early_pick_pop.wav", 0.0],
	"open": ["res://assets/audio/open_001.ogg", 0.0],
	"win": ["res://assets/audio/confirmation_001.ogg", 0.0],
}

var lib := Library.new()
var soundscape := JourneyAudio.new()
var tracker: Node
var shell: Control
var chase: Control
var stage: Control
var overlay: Control
var story: Control
var hero := Hero.new()
var kili := Kili.new()
var fx := Fx.new()
var level: Node
var level_index := 0
var chapter := 0
var paused := false
var coins := 0
var stars := 0
var save := ConfigFile.new()

var _t := 0.0
var _shake := 0.0
var _started_at := 0.0
var _choice: Dictionary = {}     # hero choice: {then, picked, at}
var _rest: Dictionary = {}       # campfire rest: {then, at, line}
var _raw_seen := false
var _level_contacts := {}
var result_backdrop := ""


func _ready() -> void:
	add_child(soundscape)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if Library.persist:
		save.load(SAVE)
	hero.who = str(save.get_value("player", "hero", "arun"))
	coins = int(save.get_value("player", "coins", 0))
	stars = int(save.get_value("player", "stars", 0))

	chase = Chase.new()
	add_child(chase)
	stage = _layer(_draw_stage)
	overlay = _layer(_draw_overlay)
	story = Story.new()
	story.size = Chase.SCREEN
	story.mouse_filter = MOUSE_FILTER_IGNORE
	story.hide()
	add_child(story)

	tracker = Tracker.new()
	tracker.lib = lib
	tracker.area = Rect2(0, 130, 1920, 950)      # the top strip holds Home, Pause and Sound
	add_child(tracker)
	tracker.tapped.connect(_on_tap)
	tracker.placed.connect(func(board: String, centre: Vector2):
		if _playing() and level: level.board_placed(board, centre))

	chapter = clampi(int(save.get_value("player", "chapter", _first_open_chapter())), 0, CHAPTERS.size() - 1)
	shell = Shell.new()
	shell.title = CHAPTERS[chapter].title
	shell.levels = _names("name")
	shell.notes = _names("note")
	shell.accent = Color("c0672b")
	shell.dim = 0.25
	shell.extra = "Chapters"
	# Story levels end with their story, not after one minute.
	shell.timed = false
	add_child(shell)
	shell.choose_level(_next_level())
	shell.start_pressed.connect(start_level)
	shell.pause_changed.connect(_pause_changed)
	shell.pause_changed.connect(soundscape.pause)
	shell.stop_pressed.connect(_stop)
	shell.extra_pressed.connect(_open_chapters)


func _layer(callback: Callable) -> Control:
	var layer := Control.new()
	layer.size = Chase.SCREEN
	layer.mouse_filter = MOUSE_FILTER_IGNORE
	layer.draw.connect(func(): callback.call(layer))
	add_child(layer)
	return layer


func _names(key: String) -> PackedStringArray:
	var out := PackedStringArray()
	for l in CHAPTERS[chapter].levels:
		out.append(l[key])
	return out


func _best(ch: int, index: int) -> int:
	return int(save.get_value("best", "%d_%d" % [ch + 1, index], 0))


## The first level of this chapter without stars, so Start continues the story.
func _next_level() -> int:
	for i in CHAPTERS[chapter].levels.size():
		if _best(chapter, i) == 0:
			return i
	if CHAPTERS[chapter].levels.back().get("practice", false):
		return CHAPTERS[chapter].levels.size() - 1
	return 0


func _first_open_chapter() -> int:
	for ch in CHAPTERS.size():
		for i in CHAPTERS[ch].levels.size():
			if _best(ch, i) == 0:
				return ch
	return 0


func set_chapter(ch: int) -> void:
	if ch != chapter:
		Sheet.clear_cache()
	chapter = ch
	save.set_value("player", "chapter", ch)
	shell.set_title(CHAPTERS[ch].title)
	shell.set_levels(_names("name"), _names("note"))
	shell.choose_level(_next_level())


func level_name() -> String:
	return CHAPTERS[chapter].levels[level_index].name


## The prologue is the only level without the hero on screen or counters.
func _is_prologue() -> bool:
	return chapter == 0 and level_index == 0


# ------------------------------------------------------------ levels ------

func start_level(index: int) -> void:
	_stop()
	level_index = index
	if not _is_prologue() and not save.has_section_key("player", "hero"):
		choose_hero(func(): _begin(index))
	else:
		_begin(index)


func _begin(index: int) -> void:
	var info: Dictionary = CHAPTERS[chapter].levels[index]
	var world: Dictionary = CHAPTERS[chapter].world.duplicate()
	world.merge(info.get("world", {}), true)
	chase.road_half = world.road_half
	chase.modulate = Color.WHITE
	chase.setup(world.horizon, world.line, world.ground, world.props, world.table, world.verge, world.haze, world.curve, world.get("open", false))
	if info.has("steps"):
		level = CoastalLevel.new()
		level.activity = info
	else:
		level = info.script.new()
	level.game = self
	for key in info.get("opts", {}):
		level.set(key, info.opts[key])
	add_child(level)
	move_child(level, tracker.get_index())
	level.finished.connect(_on_finished)
	_started_at = _t
	kili.visible = true
	kili.quiet()
	hero.hold("run_back", 16.0)
	hero.run_rate = 0.0
	chase.speed = 0.0
	chase.target_speed = 0.0
	level.begin()
	soundscape.start(chapter, level_name())


func _stop() -> void:
	_level_contacts.clear()
	soundscape.stop()
	if level:
		level.queue_free()
		level = null
	story.stop()
	_choice = {}
	_rest = {}
	fx.clear()
	kili.quiet()
	chase.target_speed = 0.0
	paused = false


func _on_finished(got: int, headline: String, line: String) -> void:
	_level_contacts.clear()
	soundscape.stop()
	var key := "%d_%d" % [chapter + 1, level_index]
	save.set_value("best", key, maxi(got, _best(chapter, level_index)))
	# After a chapter's last level, the game opens at the next chapter next time.
	var next_chapter := Callable()
	if level_index == CHAPTERS[chapter].levels.size() - 1 and chapter + 1 < CHAPTERS.size():
		save.set_value("player", "chapter", chapter + 1)
		next_chapter = _continue_chapter.bind(chapter + 1)
	save.set_value("player", "coins", coins)
	save.set_value("player", "stars", stars)
	if Library.persist:
		save.save(SAVE)
		_write_log(got)
	var levels: Array = CHAPTERS[chapter].levels
	var info: Dictionary = levels[level_index]
	result_backdrop = info.get("ending", {}).get("pic", info.get("bg", ""))
	if result_backdrop == "":
		result_backdrop = CHAPTERS[chapter].world.horizon
	if level_index == levels.size() - 1 and chapter < 3:
		result_backdrop = "story/p%d_end" % (chapter + 1)
	var next_title := "Next level"
	if level_index + 1 < levels.size():
		next_title = str(levels[level_index + 1].name) + "  ›"
	shell.finish(got, headline, line, next_chapter, next_title)
	level.queue_free()
	level = null
	kili.quiet()


func _continue_chapter(next: int) -> void:
	set_chapter(next)
	shell.begin()


func _write_log(got: int) -> void:
	var entry := {"time": Time.get_datetime_string_from_system(), "game": "journey_home", "chapter": chapter + 1,
		"level": level_name(), "stars": got, "seconds": roundi(_t - _started_at)}
	entry.merge(level.stats)
	var file := FileAccess.open(LOG, FileAccess.READ_WRITE if FileAccess.file_exists(LOG) else FileAccess.WRITE)
	if file:
		file.seek_end()
		file.store_line(JSON.stringify(entry))


func save_seed(which: String) -> void:
	var seeds: Array = save.get_value("player", "seeds", [])
	if which not in seeds:
		seeds.append(which)
	save.set_value("player", "seeds", seeds)


## Things found on the journey (map pieces, memory chips), kept in the save.
func save_item(which: String) -> void:
	var items: Array = save.get_value("player", "items", [])
	if which not in items:
		items.append(which)
	save.set_value("player", "items", items)


func has_boards() -> bool:
	return not lib.legs.is_empty()


func play_sound(name: String) -> void:
	var s: Array = SOUNDS.get(name, [])
	if not s.is_empty():
		Sfx.play(get_tree(), s[0], s[1])


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func collect(kind: String, at: Vector2, count := 1) -> void:
	if kind == "coin":
		coins += count
	else:
		stars += count
	fx.fly(kind, at, count)


func _playing() -> bool:
	return shell.state == "playing" and not paused


func _pause_changed(value: bool) -> void:
	paused = value
	if value and level:
		for id in _level_contacts:
			level.touch(id, Vector2(-1000, -1000), false)
		_level_contacts.clear()


# ------------------------------------------------------------ frame -------

func _process(delta: float) -> void:
	if not paused:
		_t += delta
	if _playing():
		soundscape.mix(delta, story.visible or kili.talking() or not _rest.is_empty())
		_shake = maxf(0.0, _shake - delta)
		if not _choice.is_empty():
			_choice_step()
		elif not _rest.is_empty():
			_rest_step()
		elif level:
			if level.uses_chase():
				# Check obstacles and contacts between short movement steps, even
				# when the renderer drops frames on the clinic PC.
				var steps := maxi(1, ceili(delta * 60.0))
				var dt := delta / steps
				for i in steps:
					level.step(dt)
					if not level or not _rest.is_empty():
						break
					chase.step(dt)
			else:
				level.step(delta)
		hero.step(delta)
		kili.step(delta)
		fx.step(delta)
		story.step(delta)
	if not paused:
		var jolt := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 60.0 * _shake
		chase.position = jolt
		stage.position = jolt
	chase.visible = level != null and level.uses_chase() and _rest.is_empty()
	stage.queue_redraw()
	overlay.queue_redraw()


func _draw_stage(canvas: Control) -> void:
	if not _rest.is_empty():
		_draw_rest(canvas)
	elif level:
		level.draw(canvas)
	elif shell.state == "results" and result_backdrop != "":
		Sheet.draw_cover(canvas, Sheet.tex(result_backdrop), Chase.SCREEN)
	else:
		# Behind the menus: Raman's map of the whole journey.
		Sheet.draw_cover(canvas, Sheet.tex("world/world_map"), Chase.SCREEN, 1.0 + 0.01 * sin(_t * 0.3))


func _draw_overlay(canvas: Control) -> void:
	if level == null and _choice.is_empty():
		return
	if not _choice.is_empty():
		_draw_choice(canvas)
		return
	fx.draw(canvas)
	if not _is_prologue():
		_draw_counters(canvas)
	kili.draw(canvas)


func _draw_counters(canvas: Control) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.88)
	box.set_corner_radius_all(40)
	box.shadow_color = Color(0, 0, 0, 0.2)
	box.shadow_size = 8
	canvas.draw_style_box(box, Rect2(140, 26, 330, 84))
	Sheet.draw_centre(canvas, Sheet.tex("rewards/coin_spin_4x4"), 0, Vector2(190, 68), 72)
	canvas.draw_string(FONT, Vector2(228, 84), str(coins), HORIZONTAL_ALIGNMENT_LEFT, 90, 40, Shell.INK)
	Sheet.draw_centre(canvas, Sheet.tex("rewards/star_spin_4x4"), 0, Vector2(340, 68), 68)
	canvas.draw_string(FONT, Vector2(376, 84), str(stars), HORIZONTAL_ALIGNMENT_LEFT, 90, 40, Shell.INK)


# ------------------------------------------------------------ input -------

func _on_tap(p: Vector2) -> void:
	if not _playing():
		return
	if not _choice.is_empty():
		_choice_tap(p)
	elif not _rest.is_empty():
		_rest_tap()
	elif level:
		if story.visible and not _is_prologue():
			story.tap(p)
		else:
			level.tap(p)


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	# The same rule as the tracker: once a real frame is seen, drop mouse copies.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		if _raw_seen:
			return
	else:
		_raw_seen = true
	if not _playing() or level == null or story.visible or not _rest.is_empty() or not _choice.is_empty():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if not tracker.counts(event.position):
				return
			_level_contacts[event.index] = true
		elif not _level_contacts.erase(event.index):
			return
		level.touch(event.index, event.position, event.pressed)
	elif _level_contacts.has(event.index):
		level.drag(event.index, event.position)


# ------------------------------------------------------- hero choice ------

## "Who will go?" Arun or Meera, then `then` runs. Remembered for next time.
func choose_hero(then: Callable) -> void:
	_choice = {"then": then, "picked": "", "at": _t}
	shell.set_status("")


func _choice_cards() -> Array:
	return [["arun", "Arun", Vector2(640, 560)], ["meera", "Meera", Vector2(1280, 560)]]


func _choice_tap(p: Vector2) -> void:
	if _choice.picked != "" or _t - _choice.at < 0.5:
		return
	for c in _choice_cards():
		if Rect2(c[2] - Vector2(250, 330), Vector2(500, 660)).has_point(p):
			_choice.picked = c[0]
			_choice.at = _t
			hero.who = c[0]
			hero.play("cheer_front", 14.0, "idle_front")
			save.set_value("player", "hero", c[0])
			if Library.persist:
				save.save(SAVE)
			play_sound("chime")


func _choice_step() -> void:
	if _choice.picked != "" and _t - _choice.at > 1.6:
		var then: Callable = _choice.then
		_choice = {}
		then.call()


func _draw_choice(canvas: Control) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Chase.SCREEN), Color(0, 0, 0, 1))
	Sheet.draw_cover(canvas, Sheet.tex("story/p0_6"), Chase.SCREEN, 1.05, Vector2.ZERO, Color(0.35, 0.35, 0.4))
	canvas.draw_string_outline(FONT, Vector2(0, 190), "Who will go?", HORIZONTAL_ALIGNMENT_CENTER, 1920, 80, 14, Color(0, 0, 0, 0.6))
	canvas.draw_string(FONT, Vector2(0, 190), "Who will go?", HORIZONTAL_ALIGNMENT_CENTER, 1920, 80, Color.WHITE)
	for c in _choice_cards():
		var picked: bool = _choice.picked == c[0]
		var other: bool = _choice.picked != "" and not picked
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1, 0.97, 0.9, 0.25 if other else 0.92)
		box.set_corner_radius_all(48)
		box.border_color = Color("c0672b") if picked else Color(1, 1, 1, 0.8)
		box.set_border_width_all(10 if picked else 4)
		box.shadow_color = Color(0, 0, 0, 0.3)
		box.shadow_size = 14
		var rect := Rect2(c[2] - Vector2(250, 330), Vector2(500, 660))
		canvas.draw_style_box(box, rect)
		var sheet := Sheet.tex("heroes/%s_%s_4x4" % [c[0], hero.anim if picked else "idle_front"])
		var frame := hero.frame() if picked else Sheet.loop(_t + (0.0 if c[0] == "arun" else 0.7), 10.0)
		Sheet.draw_foot(canvas, sheet, frame, c[2] + Vector2(0, 230), 520, Color(1, 1, 1, 0.35 if other else 1.0))
		canvas.draw_string(FONT, Vector2(rect.position.x, rect.end.y - 40), c[1], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 58, Shell.INK)


# --------------------------------------------------------- campfire rest --

## A short rest by the campfire between levels: three slow breaths with a guide
## circle. A tap after the first breath moves on.
func rest(then: Callable, line := "") -> void:
	_rest = {"then": then, "at": _t, "line": line}
	shell.set_status("")
	kili.quiet()
	hero.hold("rest_campfire", 6.0)
	if line != "":
		kili.say(line)


func _rest_age() -> float:
	return _t - float(_rest.at)


func _rest_step() -> void:
	if _rest_age() > 26.0:
		_end_rest()


func _rest_tap() -> void:
	if _rest_age() > 9.0:
		_end_rest()


func _end_rest() -> void:
	var then: Callable = _rest.then
	_rest = {}
	hero.hold("run_back", 16.0)
	then.call()


func _draw_rest(canvas: Control) -> void:
	var age := _rest_age()
	var fade := clampf(age / 0.8, 0.0, 1.0)
	Sheet.draw_cover(canvas, Sheet.tex("world/rest_campfire"), Chase.SCREEN, 1.0, Vector2.ZERO, Color(1, 1, 1, fade))
	Sheet.draw_centre(canvas, Sheet.tex("fx/fx_campfire_4x4"), Sheet.loop(age, 12.0), Vector2(1100, 700), 300, Color(1, 1, 1, fade))
	hero.draw(canvas, Vector2(760, 830), 380, false, Color(1, 1, 1, fade))
	# Breathing guide: 4 s in, 4 s out, starting after a moment.
	var b := age - 2.0
	if b > 0.0:
		var phase := fmod(b, 8.0)
		var grow := phase / 4.0 if phase < 4.0 else 1.0 - (phase - 4.0) / 4.0
		grow = grow * grow * (3.0 - 2.0 * grow)
		var c := Vector2(1300, 280)
		var r := 70.0 + 110.0 * grow
		canvas.draw_circle(c, r + 20, Color(1, 0.85, 0.5, 0.12))
		canvas.draw_circle(c, r, Color(1, 0.9, 0.65, 0.28))
		canvas.draw_arc(c, r, 0, TAU, 96, Color(1, 0.95, 0.8, 0.9), 6, true)
		var word := "Breathe in" if phase < 4.0 else "Breathe out"
		canvas.draw_string_outline(FONT, Vector2(c.x - 300, c.y + 250), word, HORIZONTAL_ALIGNMENT_CENTER, 600, 54, 10, Color(0, 0, 0, 0.5))
		canvas.draw_string(FONT, Vector2(c.x - 300, c.y + 250), word, HORIZONTAL_ALIGNMENT_CENTER, 600, 54, Color.WHITE)
	if age > 9.0:
		var k := 0.5 + 0.5 * sin(age * 2.5)
		canvas.draw_string(FONT, Vector2(0, 1040), "Tap to go on", HORIZONTAL_ALIGNMENT_CENTER, 1920, 34, Color(1, 1, 1, 0.5 + 0.3 * k))


# ------------------------------------------------------- chapter picker ---

## A card per chapter on the start screen; chapters not built yet show a padlock.
func _open_chapters() -> void:
	var panel := Control.new()
	panel.size = Chase.SCREEN
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	var heading := Label.new()
	heading.text = "Choose a chapter"
	heading.position = Vector2(0, 110)
	heading.size = Vector2(1920, 100)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 72)
	heading.add_theme_color_override("font_color", Color.WHITE)
	heading.add_theme_constant_override("outline_size", 14)
	heading.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	panel.add_child(heading)
	var seeds: Array = save.get_value("player", "seeds", [])
	var names := ["earth", "sun", "water", "air", "forest"]
	var sheet := Sheet.tex("rewards/seeds_of_life")
	var cell := sheet.get_size() / Vector2(5, 2)
	panel.draw.connect(func():
		panel.draw_string_outline(FONT, Vector2(335, 982), "Seeds brought home", HORIZONTAL_ALIGNMENT_LEFT, 450, 42, 9, Color("342c24"))
		panel.draw_string(FONT, Vector2(335, 982), "Seeds brought home", HORIZONTAL_ALIGNMENT_LEFT, 450, 42, Color.WHITE)
		for i in names.size():
			var row := 0 if names[i] in seeds else 1
			var pos := Vector2(820 + i * 145, 904)
			panel.draw_texture_rect_region(sheet, Rect2(pos, Vector2(100, 100)), Rect2(Vector2(i, row) * cell, cell))
			var baseline := pos + Vector2(-18, 119)
			panel.draw_string_outline(FONT, baseline, names[i].capitalize(), HORIZONTAL_ALIGNMENT_CENTER, 136, 30, 7, Color("342c24"))
			panel.draw_string(FONT, baseline, names[i].capitalize(), HORIZONTAL_ALIGNMENT_CENTER, 136, 30, Color.WHITE)
	)
	var cards := Sheet.tex("ui/chapter_card_4x4")
	for ch in CHAPTER_NAMES.size():
		var open := ch < CHAPTERS.size()
		var button := Button.new()
		button.name = "Chapter%d" % (ch + 1)
		button.position = Vector2(250 + (ch % 4) * 370, 240 + floorf(ch / 4.0) * 330)
		button.size = Vector2(310, 300)
		button.focus_mode = FOCUS_NONE
		button.disabled = not open
		for look in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color(1, 0.98, 0.93, 0.95 if open else 0.55)
			box.set_corner_radius_all(30)
			box.set_border_width_all(8 if ch == chapter else 0)
			box.border_color = Color("c0672b")
			box.shadow_color = Color(0, 0, 0, 0.3)
			box.shadow_size = 10
			button.add_theme_stylebox_override(look, box)
		var picture := TextureRect.new()
		var atlas := AtlasTexture.new()
		atlas.atlas = cards
		atlas.region = Sheet.cell(cards, ch + 1)
		picture.texture = atlas
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.position = Vector2(40, 8)
		picture.size = Vector2(230, 230)
		picture.mouse_filter = MOUSE_FILTER_IGNORE
		picture.modulate = Color.WHITE if open else Color(0.6, 0.6, 0.6)
		button.add_child(picture)
		if not open:
			var lock := TextureRect.new()
			var lock_atlas := AtlasTexture.new()
			lock_atlas.atlas = cards
			lock_atlas.region = Sheet.cell(cards, 9)
			lock.texture = lock_atlas
			lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			lock.position = Vector2(105, 70)
			lock.size = Vector2(100, 100)
			lock.mouse_filter = MOUSE_FILTER_IGNORE
			button.add_child(lock)
		var label := Label.new()
		label.text = "%d  %s" % [ch + 1, CHAPTER_NAMES[ch]]
		label.position = Vector2(0, 236)
		label.size = Vector2(310, 56)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 32)
		label.add_theme_color_override("font_color", Shell.INK if open else Color(0.3, 0.3, 0.3))
		label.mouse_filter = MOUSE_FILTER_IGNORE
		button.add_child(label)
		if open:
			button.pressed.connect(_pick_chapter.bind(ch))
		panel.add_child(button)
	shell.open_panel(panel)


func _pick_chapter(ch: int) -> void:
	set_chapter(ch)
	if Library.persist:
		save.save(SAVE)
	shell.close_panel()
