extends SceneTree
## Launcher: six skill rows, one shelf per skill, every game opens its own scene
## with the shared shell, and Home returns to the same shelf.
const TouchButtons = preload("res://scripts/common/touch_buttons.gd")
const ROUTES := [
	["FocusFinder", "FocusFinder"], ["DosaMaster", "DosaGame"],
	["MemoryMeadow", "MemoryMeadow"], ["MelodySteps", "MelodySteps"],
	["Sounds", "SoundDiscovery"], ["Patterns", "PatternDrawing"],
	["Ocean", "OceanRescue"], ["SeedQuest", "Adventure"],
	["QuickSums", "QuickSums"], ["MarketBasket", "MarketBasket"],
	["ShapeMatch", "PegMatch"], ["ShapeSpots", "ShapeSpots"],
]
## Cards shown but not open yet.
const COMING_SOON := ["JourneyHome", "HandShape"]


func _initialize() -> void:
	call_deferred("run_tests")


func settle() -> void:
	await process_frame
	await process_frame
	# Open games at once, without the launcher's closing animation.
	if "transition" in current_scene: current_scene.transition = 0.0


func touch(at: Vector2) -> void:
	# A person cannot tap twice within the ghost-double gap; give each tap its own second.
	TouchButtons.now_override = maxf(TouchButtons.now_override, 0.0) + 1000.0
	var event := InputEventScreenTouch.new()
	event.pressed = true
	event.position = at
	root.push_input(event, true)


func release(at: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.pressed = false
	event.position = at
	root.push_input(event, true)


## What Windows sends right after a finger lifts: a left click at the same place.
func mouse_copy(at: Vector2) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at
		click.global_position = at
		root.push_input(click, true)


func find_shell(node: Node) -> Node:
	for child in node.get_children():
		if child.has_signal("start_pressed"): return child
		var found := find_shell(child)
		if found: return found
	return null


func run_tests() -> void:
	root.size = Vector2i(1920, 1080)
	# Games are shown in practice mode (no patient); with a patient they need a reach check first.
	root.get_node("Session").start_practice()
	change_scene_to_file("res://scenes/ui/choose_game.tscn")
	await settle()
	var library := current_scene
	# No settings or session buttons here any more: they live on Home.
	assert(not library.has_node("%More") and not library.has_node("%MorePanel"))
	# Home shows only the skill rows; one tap shows that skill's games.
	assert(library.get_node("%Home").visible and not library.get_node("%Shelf").visible)
	touch(library.get_node("%MemoryTile").get_global_rect().get_center())
	assert(library.get_node("%Shelf").visible and not library.get_node("%Home").visible)
	assert(library.get_node("%MemoryMeadow").is_visible_in_tree())
	assert(not library.get_node("%Ocean").is_visible_in_tree())
	library.get_node("%Back").pressed.emit()
	assert(library.get_node("%Home").visible)
	# A finger on "back", then Windows' mouse copy of that touch at the same place:
	# the copy must not click the skill tile that now sits under the finger.
	for group in library.GROUPS.size():
		library.show_group(group)
		await settle()
		var at: Vector2 = library.get_node("%Back").get_global_rect().get_center() + Vector2(90 if group % 2 else -90, 0)
		touch(at)
		release(at)
		mouse_copy(at)
		await settle()
		assert(library.get_node("%Home").visible and not library.get_node("%Shelf").visible,
			"back from %s stays on the home screen" % library.GROUPS[group])
	# Cards of every skill stay inside the screen and do not overlap.
	var count := 0
	for group in library.GROUPS.size():
		library.show_group(group)
		var rects: Array[Rect2] = []
		for card in library.get_node("%Shelf").get_node(library.GROUPS[group]).get_children():
			var rect := Rect2(card.position, card.size)
			assert(Rect2(0, 112, 1920, 968).encloses(rect))
			for other in rects: assert(not rect.intersects(other))
			rects.append(rect)
			count += 1
	assert(count == ROUTES.size() + COMING_SOON.size())
	# "Coming soon" cards are shown but a tap (touch or click) opens nothing.
	for name in COMING_SOON:
		var card: Button = library.get_node("%" + name)
		assert(card.coming_soon and card.disabled, name + " is coming soon")
		for group in library.GROUPS.size():
			if library.get_node("%Shelf").get_node(library.GROUPS[group]).has_node(name): library.show_group(group)
		await settle()
		touch(card.get_global_rect().get_center())
		release(card.get_global_rect().get_center())
		await settle()
		assert(current_scene == library, name + " does not open")
	# Every card opens its own game, which has the shell; Home comes back to the same skill.
	for route in ROUTES:
		var group := -1
		for index in library.GROUPS.size():
			if library.get_node("%Shelf").get_node(library.GROUPS[index]).has_node(route[0]): group = index
		library.show_group(group)
		library.get_node("%" + route[0]).pressed.emit()
		await settle()
		assert(current_scene.name == route[1])
		var shell := find_shell(current_scene)
		assert(shell != null and shell.state == "start")
		change_scene_to_file("res://scenes/ui/choose_game.tscn")
		await settle()
		library = current_scene
		assert(library.get_node("%Shelf").visible)
		assert(library.get_node("%" + route[0]).is_visible_in_tree())
	print("PASS: launcher rows and shelves, %d games each with the shared shell, return to shelf, %d coming soon" % [ROUTES.size(), COMING_SOON.size()])
	quit()
