extends "res://games/journey/scripts/level.gd"
## The night of the storm: six story panels, and the first touch of the game:
## tapping Kili's key three times to wake Kili up. Nothing can go wrong here.

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const WAKE_PAGE := 4
const KILI_SIDE := 430.0

var winds := 0
var _wound_at := -1.0
var _spoke := false
## Over the bird painted in the panel.
var _kili_centre := Vector2(1090, 720)


func begin() -> void:
	game.shell.set_status("")
	game.kili.visible = false
	game.story.draw_extra = _draw_wake
	game.story.done.connect(_on_story_done, CONNECT_ONE_SHOT)
	game.story.play([
		{"picture": "story/p0_1", "text": "Malarpuram, the evening before the storm."},
		{"picture": "story/p0_2", "text": "Then a dark cloud rolled over the hills."},
		{"picture": "story/p0_3", "text": "You held the granary door shut. Your arm was hurt."},
		{"picture": "story/p0_4", "text": "Morning came. The fields were brown. The well was dry."},
		{"picture": "story/p0_5", "text": "A little robot bird! Tap its key to wind it.", "wait": true},
		{"picture": "story/p0_6", "speaker": "Grandma Lakshmi",
			"text": "Raman's old map. Bring the five seeds home, and the rain will follow."},
	])


func step(delta: float) -> void:
	t += delta
	var story = game.story
	if story.index != WAKE_PAGE:
		return
	story.dim = clampf((story.age - 1.2) / 0.8, 0.0, 0.55)
	if winds >= 3:
		var since: float = t - _wound_at
		if since > 1.8 and not _spoke:
			_spoke = true
			story.pages[WAKE_PAGE].text = "Hello! ...Where is Megha?"
			story.pages[WAKE_PAGE].speaker = "Kili"
		if since > 5.0:
			story.pages[WAKE_PAGE].wait = false
			story.next()


func tap(p: Vector2) -> void:
	var story = game.story
	if story.index != WAKE_PAGE:
		story.tap(p)
		return
	if story.age < 1.5 or winds >= 3 or p.distance_to(_kili_centre) > KILI_SIDE * 0.6:
		return
	winds += 1
	record(p)
	game.play_sound("click")
	game.fx.burst("fx/fx_spark_pop_4x4", _key_pos(), 220.0, 22.0)
	if winds == 3:
		_wound_at = t
		game.play_sound("chime")


func _key_pos() -> Vector2:
	return _kili_centre + Vector2(0.1, -0.27) * KILI_SIDE


func _wake_frame() -> int:
	if winds == 0:
		return 0
	if winds < 3:
		return 3 + winds
	return clampi(6 + int((t - _wound_at) * 8.0), 6, 15)


func _draw_wake(canvas: Control) -> void:
	if game.story.index != WAKE_PAGE:
		return
	var a := clampf((game.story.age - 1.2) / 0.6, 0.0, 1.0)
	if a <= 0.0:
		return
	var pop := 0.85 + 0.15 * a
	Sheet.draw_centre(canvas, Sheet.tex("cast/kili_wake_4x4"), _wake_frame(), _kili_centre, KILI_SIDE * pop, Color(1, 1, 1, a))
	if winds < 3:
		Sheet.draw_centre(canvas, Sheet.tex("ui/target_ring_4x4"), Sheet.loop(t, 10.0), _key_pos(), 190.0, Color(1, 1, 1, a * 0.9))
		for i in 3:                                   # three dots: how many winds are left
			var c := Vector2(_kili_centre.x + (i - 1) * 44, _kili_centre.y - KILI_SIDE * 0.5 - 30)
			canvas.draw_circle(c, 14, Color(Color("ffd27a") if i < winds else Color(1, 1, 1, 0.5), a))
	game.fx.draw(canvas)


func _on_story_done() -> void:
	game.story.draw_extra = Callable()
	game.choose_hero(func(): finished.emit(3, "The journey begins!", "Kili is awake. Next: the Giant Road."))
