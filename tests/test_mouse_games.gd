extends SceneTree
## Every Attention, Memory, Perception and Numbers game played with a mouse, in practice mode
## (no patient, no assessment: the games' own full layout). The clicks go through Godot's
## input like a real mouse (Input.parse_input_event), so they also arrive as touches
## (emulate_touch_from_mouse): each click must count once, never twice.
## Run in a window (headless Godot does not turn clicks into touches):
##   Godot --path . --script tests/test_mouse_games.gd
var passed := 0
var _starts := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	root.get_node("Session").start_practice()
	get_root().size = Vector2i(1920, 1080)
	await memory_meadow()
	await tile_game("res://games/cognitive/scenes/melody_steps.tscn", "Melody Steps")
	await tile_game("res://games/cognitive/scenes/focus_finder.tscn", "Focus Finder")
	await sounds()
	await patterns()
	await numbers("res://games/numbers/scenes/quick_sums.tscn", "Quick Sums")
	await numbers("res://games/numbers/scenes/market_basket.tscn", "Market Basket")
	await dosa()
	print("PASS: all %d mouse games" % passed if passed == 8 else "FAIL: only %d of 8 mouse games" % passed)
	quit()


## A left click at a point of the 1920 x 1080 game, held for 60 ms like a real click.
func click(at: Vector2) -> void:
	var window_at: Vector2 = root.get_final_transform() * at
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = window_at
	down.global_position = window_at
	Input.parse_input_event(down)
	await create_timer(0.06).timeout
	var up := down.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await create_timer(0.1).timeout


func open(path: String) -> Node:
	var game: Node = load(path).instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.shell.auto_fullscreen = false
	_starts = 0
	game.shell.start_pressed.connect(func(_level): _starts += 1)
	for sound in game.find_children("*", "AudioStreamPlayer", true, false): sound.volume_db = -80
	return game


## The start screen with the mouse: the first level card, then Start (counted once).
func start_by_mouse(game) -> void:
	await click(game.shell._cards[0].get_global_rect().get_center())
	await click(game.shell._start_button.get_global_rect().get_center())
	await create_timer(0.3).timeout
	assert(game.shell.state == "playing", "Start by mouse begins the game")
	assert(_starts == 1, "one click on Start begins once, not twice (%d)" % _starts)


## Waits (up to `seconds`) until `ready` is true.
func wait_for(ready: Callable, seconds := 8.0) -> bool:
	var left := seconds
	while left > 0.0 and not ready.call():
		await create_timer(0.1).timeout
		left -= 0.1
	return ready.call()


func centre_of(tile) -> Vector2:
	return tile.get_global_rect().get_center() if tile is Control else tile.global_position


func memory_meadow() -> void:
	var game = await open("res://games/cognitive/scenes/memory_meadow.tscn")
	await start_by_mouse(game)
	assert(await wait_for(func(): return game.phase == ""), "the cards can be turned")
	await click(game.buttons[0].get_global_rect().get_center() if game.buttons[0] is Control else game.buttons[0].position)
	assert(game.selected == [0], "one click turns one card")
	await click(game.buttons[1].get_global_rect().get_center() if game.buttons[1] is Control else game.buttons[1].position)
	assert(game.attempts == 1, "two cards turned: one try, not two (%d)" % game.attempts)
	print("PASS: Memory Meadow by mouse")
	passed += 1
	game.queue_free()


## Melody Steps and Focus Finder: one click on a tile is one try.
func tile_game(path: String, title: String) -> void:
	var game = await open(path)
	await start_by_mouse(game)
	assert(await wait_for(func(): return game.phase == ""), "%s waits for a tap" % title)
	var tile = game.buttons[0]
	await click(tile.get_global_rect().get_center() if tile is Control else tile.position)
	assert(game.attempts == 1, "%s: one click is one try (%d)" % [title, game.attempts])
	print("PASS: %s by mouse" % title)
	passed += 1
	game.queue_free()


func sounds() -> void:
	var game = await open("res://games/sensory/scenes/sounds.tscn")
	await start_by_mouse(game)
	var right := -1
	for index in 4:
		if game._cards[index].visible and int(game._cards[index].get_meta("item")) == game.answer: right = index
	assert(await wait_for(func(): return not game._cards[right].disabled), "the answers open after the sound")
	await click(game._cards[right].get_global_rect().get_center())
	assert(game.solved and game.found == 1 and game.mistakes == 0, "one click on the right picture: found once")
	print("PASS: Listen & Discover by mouse")
	passed += 1
	game.queue_free()


func patterns() -> void:
	var game = await open("res://games/sensory/scenes/patterns.tscn")
	await start_by_mouse(game)
	for point in game.targets:
		await create_timer(game.SAME_TOUCH_TIME).timeout
		await click(point)
	assert(game.solved and game.mistakes == 0, "the dots joined by mouse, in order")
	print("PASS: Connect & Draw by mouse")
	passed += 1
	game.queue_free()


func numbers(path: String, title: String) -> void:
	var game = await open(path)
	await start_by_mouse(game)
	var right: Button = null
	for button in game._buttons:
		if button.visible and int(button.get_meta("value")) == game.answer: right = button
	assert(right != null)
	await click(right.get_global_rect().get_center())
	assert(game.solved and game.right == 1, "%s: one click on the answer counts once (%d)" % [title, game.right])
	print("PASS: %s by mouse" % title)
	passed += 1
	game.queue_free()


func dosa() -> void:
	var game = await open("res://games/dosa/scenes/dosa_game.tscn")
	await start_by_mouse(game)
	var root_node: Node = game._dosa_root
	# A dosa can be picked once it is poured (cooking or ready).
	var cooking := func():
		for d in root_node.get_children():
			if d.state in [d.DosaState.COOKING, d.DosaState.READY]: return d
		return null
	assert(await wait_for(func(): return cooking.call() != null, 15.0), "a dosa is cooking on the tawa")
	var dosa: Node2D = cooking.call()
	await click(game.get_viewport().get_canvas_transform() * dosa.global_position)
	assert(dosa.is_selected or not is_instance_valid(dosa), "a click picks the dosa")
	print("PASS: Dosa Master by mouse")
	passed += 1
	game.queue_free()
