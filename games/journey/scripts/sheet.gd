extends RefCounted
## Loading and drawing the Journey Home art. Pictures are loaded once, on first use,
## so a level only pays for the sheets it shows. Every 4 x 4 sheet holds 16 equal cells,
## read left to right, top to bottom.

const ROOT := "res://assets/images/journey/"

static var _cache: Dictionary = {}


## Old chapters can contain several full-size sprite sheets. Live CanvasItems
## keep their own texture references while the next chapter is being prepared.
static func clear_cache() -> void:
	_cache.clear()


static func tex(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = load(ROOT + path + ".webp")
	return _cache[path]


## A texture with mipmaps, for pictures drawn much smaller than their size (the ground).
static func tex_mipmapped(path: String) -> Texture2D:
	var key := path + "#mip"
	if not _cache.has(key):
		var image := tex(path).get_image()
		image.decompress()
		image.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


static func cell(sheet: Texture2D, index: int) -> Rect2:
	var side := sheet.get_width() / 4.0
	return Rect2((index % 4) * side, floorf((index % 16) / 4.0) * side, side, side)


## Draws one cell so that its bottom centre sits at `foot`, `height` px tall.
## `foot_gap` is the empty share of the cell below the subject's feet.
static func draw_foot(canvas: CanvasItem, sheet: Texture2D, index: int, foot: Vector2, height: float,
		modulate := Color.WHITE, flip := false, foot_gap := 0.03) -> void:
	var size := Vector2(height, height)
	var rect := Rect2(foot - Vector2(height * 0.5, height * (1.0 - foot_gap)), size)
	if flip:
		rect.position.x += rect.size.x
		rect.size.x = -rect.size.x
	canvas.draw_texture_rect_region(sheet, rect, cell(sheet, index), modulate)


## Draws one cell centred on `centre`, `side` px square, optionally turned.
static func draw_centre(canvas: CanvasItem, sheet: Texture2D, index: int, centre: Vector2, side: float,
		modulate := Color.WHITE, angle := 0.0) -> void:
	if angle != 0.0:
		canvas.draw_set_transform(centre, angle, Vector2.ONE)
		canvas.draw_texture_rect_region(sheet, Rect2(Vector2.ONE * -side * 0.5, Vector2(side, side)), cell(sheet, index), modulate)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		canvas.draw_texture_rect_region(sheet, Rect2(centre - Vector2.ONE * side * 0.5, Vector2(side, side)), cell(sheet, index), modulate)


## A whole picture scaled to cover the screen, with a slow drift for stills.
static func draw_cover(canvas: CanvasItem, picture: Texture2D, screen: Vector2, zoom := 1.0,
		drift := Vector2.ZERO, modulate := Color.WHITE) -> void:
	var scale := maxf(screen.x / picture.get_width(), screen.y / picture.get_height()) * zoom
	var size := picture.get_size() * scale
	canvas.draw_texture_rect(picture, Rect2((screen - size) * 0.5 + drift, size), false, modulate)


## Frame of a looping animation at `fps`.
static func loop(t: float, fps: float, frames := 16) -> int:
	return int(t * fps) % frames


## Frame of a one-shot animation started `age` seconds ago (holds the last frame).
static func once(age: float, fps: float, frames := 16) -> int:
	return clampi(int(age * fps), 0, frames - 1)
