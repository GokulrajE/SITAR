extends RefCounted
## The hero (Arun or Meera). Plays one sheet at a time; one-shot moves fall back to `after`.

const Sheet = preload("res://games/journey/scripts/sheet.gd")

var who := "arun"
var anim := "run_back"
var age := 0.0
var fps := 16.0
var looping := true
var after := "run_back"
## 0..1: how fast the run plays; 0 holds the standing frame.
var run_rate := 1.0


func play(name: String, rate := 16.0, then := "run_back") -> void:
	anim = name
	age = 0.0
	fps = rate
	looping = false
	after = then


func hold(name: String, rate := 10.0) -> void:
	if anim == name and looping:
		return
	anim = name
	age = 0.0
	fps = rate
	looping = true


func busy() -> bool:
	return not looping


func step(delta: float) -> void:
	var rate := run_rate if anim == "run_back" else 1.0
	age += delta * rate
	if not looping and age * fps >= 16.0:
		hold(after, 16.0 if after == "run_back" else 10.0)


func frame() -> int:
	if anim == "run_back" and run_rate < 0.05:
		return 0
	return Sheet.loop(age, fps) if looping else Sheet.once(age, fps)


func sheet() -> Texture2D:
	return Sheet.tex("heroes/%s_%s_4x4" % [who, anim])


## `foot` is where the feet touch the ground; `height` the cell height on screen.
func draw(canvas: CanvasItem, foot: Vector2, height: float, flip := false, modulate := Color.WHITE) -> void:
	Sheet.draw_foot(canvas, sheet(), frame(), foot, height, modulate, flip)
