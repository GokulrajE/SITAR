extends SceneTree
func _initialize() -> void:
	call_deferred("run_tests")
func quiet(game) -> void:
	root.add_child(game)
	game.set_process(false)
	for sound in game.find_children("*Sound", "AudioStreamPlayer", true, false): sound.stream = null
func run_tests() -> void:
	var garden = load("res://games/cognitive/scenes/cognitive_hub.tscn").instantiate()
	garden.persist = false
	quiet(garden)
	for level in range(3):
		garden.mode = 2
		garden.shell.choose_level(level)
		garden.difficulty = level
		garden.start_session()
		assert(garden.buttons.size() == [6, 9, 12][level])
		# Objects keep coming past the old goal until the minute is over.
		for match_index in range(garden.focus_goal() + 2):
			garden.on_tile(garden.cards.find(garden.target))
			assert(garden.state == "playing")
			garden.advance_phase()
		garden.shell.time_up.emit()
		assert(garden.completed_level and garden.score == (garden.focus_goal() + 2) * 50)
		assert(garden.shell._next.visible == (level < 2))
	# A cleared meadow is planted again.
	garden.mode = 0
	garden.difficulty = 0
	garden.start_session()
	for pair in garden.cards.size() / 2:
		var both := []
		for index in garden.cards.size():
			if garden.cards[index] == pair: both.append(index)
		for index in both: garden.on_tile(index)
	assert(garden.state == "playing" and garden.phase == "new_meadow" and garden.correct == 4)
	garden.advance_phase()
	assert(garden.matched.is_empty() and garden.phase == "" and garden.cards.size() == 8)
	garden.queue_free()
	await process_frame
	var game = load("res://games/adventure/scenes/adventure.tscn").instantiate()
	quiet(game)
	for level in range(3):
		game.level = level
		game.start_session()
		assert(game.enemies.size() == 3 + level)
		assert(game.seed_goal() == [8, 12, 16][level])
	game.level = 2
	game.start_session()
	game.clear_actors()
	game.spawn_enemy()
	var enemy = game.enemies[0]
	enemy.position = Vector3(0, 0, -4)
	enemy.set_meta("role", 0)
	enemy.set_meta("clock", 0.0)
	game.move_enemies(0.01)
	assert(enemy.get_meta("attack") == "windup")
	assert(enemy.get_node("ChargeWarning").visible)
	var location: Vector3 = enemy.position
	game.toggle_pause()
	game._process(2)
	assert(enemy.position == location and enemy.get_meta("attack") == "windup")
	game.toggle_pause()
	game.move_enemies(0.7)
	assert(enemy.get_meta("attack") == "dash")
	game.move_enemies(0.6)
	game.check_collisions()
	assert(game.hearts == 2, "Fast attacks use swept collision and cannot tunnel through Nova")
	game.cooldown = 0
	enemy.position = game.player.position + Vector3(1, 0, 0)
	game.send_pulse()
	assert(game.enemies.is_empty())
	var burst = game.get_node("%Effects").get_child(game.get_node("%Effects").get_child_count() - 1)
	assert(burst.has_node("Wave0") and burst.has_node("Wave1"))
	game.advance_effects(0.2)
	var radius: float = burst.get_node("Wave0").scale.x
	game.toggle_pause()
	game._process(1)
	assert(burst.get_node("Wave0").scale.x == radius)
	game.toggle_pause()
	game.level = 0
	game.start_session()
	game.collected = game.seed_goal() - 1
	game.crystals[0].position = game.player.position
	game.check_collisions()
	assert(game.state == "playing")
	game.shell.time_up.emit()
	assert(game.completed_level and game.shell._next.visible)
	game.shell._next.pressed.emit()
	assert(game.level == 1 and game.state == "playing" and game.score == 0)
	game.queue_free()
	await process_frame
	print("PASS: level goals, cognitive endless rounds, harder populations, charge warning, pause, swept damage, pulse cancellation and next level")
	quit()
