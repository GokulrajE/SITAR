extends RefCounted
## The SITAR table's screen scale: pixels to millimetres.
## The screen and IR frame are fixed, so this is a constant (measured screen
## width / screen width in pixels), not a calibration. The id is stored with
## every session and assessment, so a later change of screen stays traceable.
const WIDTH_MM := 920.0


static func id() -> String:
	return "table-%dmm" % int(WIDTH_MM)


static func mm_per_px() -> float:
	return WIDTH_MM / _screen_width()


## A screen position in table millimetres, and back.
static func to_mm(p: Vector2) -> Vector2:
	return p * mm_per_px()


static func to_px(mm: Vector2) -> Vector2:
	return mm / mm_per_px()


static func _screen_width() -> float:
	var tree := Engine.get_main_loop() as SceneTree
	return maxf(tree.root.get_visible_rect().size.x, 1.0) if tree else 1920.0
