extends RefCounted
## One-shot sheet effects (rock breaks, pops, confetti) and coins or stars that fly
## to the counter in the corner. Effects are played by time, so pausing just stops `step`.

const Sheet = preload("res://games/journey/scripts/sheet.gd")

## Where flying coins and stars end up (the counter at the top left).
const COIN_COUNTER := Vector2(190, 68)
const STAR_COUNTER := Vector2(340, 68)

var _bursts: Array = []          # {sheet, pos, side, age, fps, delay}
var _flyers: Array = []          # {kind, from, to, age, dur, delay}


func burst(path: String, pos: Vector2, side: float, fps := 18.0, delay := 0.0) -> void:
	_bursts.append({"sheet": Sheet.tex(path), "pos": pos, "side": side, "age": -delay, "fps": fps})


## `kind` is "coin" or "star".
func fly(kind: String, from: Vector2, count := 1, to := Vector2(-1, -1)) -> void:
	for i in count:
		var spread := Vector2(randf_range(-40, 40), randf_range(-30, 10))
		var counter := COIN_COUNTER if kind == "coin" else STAR_COUNTER
		_flyers.append({"kind": kind, "from": from + spread, "to": counter if to.x < 0 else to,
			"age": -i * 0.08, "dur": 0.75 + randf() * 0.15, "side": 70.0})


func busy() -> bool:
	return not _bursts.is_empty() or not _flyers.is_empty()


func clear() -> void:
	_bursts.clear()
	_flyers.clear()


func step(delta: float) -> void:
	for b in _bursts:
		b.age += delta
	_bursts = _bursts.filter(func(b): return b.age * b.fps < 16.0)
	for f in _flyers:
		f.age += delta
	_flyers = _flyers.filter(func(f): return f.age < f.dur)


func draw(canvas: CanvasItem) -> void:
	for b in _bursts:
		if b.age >= 0.0:
			Sheet.draw_centre(canvas, b.sheet, Sheet.once(b.age, b.fps), b.pos, b.side)
	var coin := Sheet.tex("rewards/coin_spin_4x4")
	var star := Sheet.tex("rewards/star_spin_4x4")
	for f in _flyers:
		if f.age < 0.0:
			continue
		var k: float = clampf(f.age / f.dur, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		# An arc: up first, then into the counter.
		var p: Vector2 = f.from.lerp(f.to, e) + Vector2(0, -220.0 * sin(k * PI) * (1.0 - k * 0.5))
		var side: float = f.side * (1.0 - 0.35 * k)
		Sheet.draw_centre(canvas, coin if f.kind == "coin" else star, Sheet.loop(f.age, 16.0), p, side)
