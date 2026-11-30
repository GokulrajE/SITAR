extends Control
## The 2D chase view: a wide horizon picture, the ground tile in perspective, and
## roadside things that grow as they come closer. The camera sits behind the hero.
## World units: x to the side (0 = road centre), z ahead of the camera.
## Levels draw their own objects on `front` with `project()`.

const Sheet = preload("res://games/journey/scripts/sheet.gd")
const GROUND_SHADER = preload("res://games/journey/scripts/ground.gdshader")

const SCREEN := Vector2(1920, 1080)
const HORIZON := 500.0
const FOCAL := 700.0
const CAM_H := 1.0
const FAR := 40.0
const NEAR := 0.55
## Where the hero's feet are: the bottom centre of the screen.
const HERO_Z := 1.3

## Roadside things in a props sheet: [cell, height in world units, kind].
## "edge" things line the road; "far" things stand further out.
const C1_PROPS := [[0, 2.4, "far"], [1, 1.8, "far"], [2, 1.3, "far"], [3, 4.6, "far"], [4, 4.2, "far"],
	[5, 1.1, "edge"], [6, 1.0, "far"], [7, 2.0, "far"], [8, 0.8, "edge"], [9, 2.2, "far"],
	[10, 2.0, "far"], [11, 0.6, "edge"], [12, 1.3, "far"], [13, 3.9, "far"], [14, 1.0, "edge"], [15, 0.8, "edge"]]

var speed := 0.0            # world units per second, eased toward `target_speed`
var target_speed := 0.0
var scroll := 0.0
var cam_x := 0.0
var road_half := 2.4
## The road winds: its centre is at road_x(distance along the road).
var curve_amp := 0.0
var curve_len := 40.0
var front: Control          # levels draw here, above the ground and the roadside
var draw_front: Callable    # func(canvas: Control)

var _horizon: Texture2D
var _ground_line := 576.0
var _props_sheet: Texture2D
var _props_table: Array = []
var _props: Array = []      # {x, z, cell, h}
var open_terrain := false
var _ground: ColorRect
var _rng := RandomNumberGenerator.new()
var _next_edge := 0.0
var _next_far := 0.0


func _ready() -> void:
	size = SCREEN
	mouse_filter = MOUSE_FILTER_IGNORE
	_rng.seed = 7
	_ground = ColorRect.new()
	_ground.position = Vector2(0, HORIZON)
	_ground.size = Vector2(SCREEN.x, SCREEN.y - HORIZON)
	_ground.mouse_filter = MOUSE_FILTER_IGNORE
	_ground.material = ShaderMaterial.new()
	_ground.material.shader = GROUND_SHADER
	add_child(_ground)
	front = Control.new()
	front.size = SCREEN
	front.mouse_filter = MOUSE_FILTER_IGNORE
	front.draw.connect(_draw_front)
	add_child(front)


## Sets up one place. `ground_line` is the y in the horizon picture where its land ends.
func setup(horizon: String, ground_line: float, ground: String, props: String, props_table: Array,
		verge := Color("6f9a3c"), haze := Color("c9cfae"), curve := 0.0, open := false) -> void:
	open_terrain = open
	curve_amp = curve
	scroll = 0.0
	speed = 0.0
	target_speed = 0.0
	cam_x = 0.0
	_horizon = Sheet.tex(horizon)
	_ground_line = ground_line
	_props_sheet = Sheet.tex(props)
	_props_table = props_table
	var m: ShaderMaterial = _ground.material
	m.set_shader_parameter("ground", Sheet.tex_mipmapped(ground))
	m.set_shader_parameter("horizon", HORIZON)
	m.set_shader_parameter("focal", FOCAL)
	m.set_shader_parameter("cam_h", CAM_H)
	m.set_shader_parameter("road_half", road_half)
	m.set_shader_parameter("road_edges", not open_terrain)
	m.set_shader_parameter("verge", verge)
	m.set_shader_parameter("haze", haze)
	m.set_shader_parameter("curve_amp", curve_amp)
	m.set_shader_parameter("curve_len", curve_len)
	_props.clear()
	_next_edge = NEAR
	_next_far = NEAR
	_fill_props(FAR)


func step(delta: float) -> void:
	speed = move_toward(speed, target_speed, delta * maxf(2.0, absf(target_speed - speed) * 1.5))
	var moved := speed * delta
	scroll += moved
	for p in _props:
		p.z -= moved
	_props = _props.filter(func(p): return p.z > NEAR)
	_next_edge -= moved
	_next_far -= moved
	_fill_props(FAR)
	var m: ShaderMaterial = _ground.material
	m.set_shader_parameter("scroll", scroll)
	m.set_shader_parameter("cam_x", cam_x)
	queue_redraw()
	front.queue_redraw()


## Road centre at distance s along the road (s = scroll + z).
func road_x(s: float) -> float:
	var k := TAU / curve_len
	return curve_amp * (sin(s * k) + 0.45 * sin(s * k * 2.13 + 1.3))


## Removes roadside things between two distances (e.g. where a ravine is).
func clear_props(z_from: float, z_to: float) -> void:
	_props = _props.filter(func(p): return p.z < z_from or p.z > z_to)


## Stops adding roadside things beyond `z` (the road ends there for now).
func hold_props(z: float) -> void:
	_next_edge = maxf(_next_edge, z + 1000.0)
	_next_far = maxf(_next_far, z + 1000.0)


## Screen position of a point on the ground, and px per world unit there.
func project(x: float, z: float) -> Vector3:
	z = maxf(z, 0.05)
	return Vector3(SCREEN.x * 0.5 + FOCAL * (x - cam_x) / z, HORIZON + FOCAL * CAM_H / z, FOCAL / z)


## Distance at which a point on the ground appears at screen height `y`.
func z_at(y: float) -> float:
	return FOCAL * CAM_H / maxf(y - HORIZON, 1.0)


## World x at screen x for distance z.
func x_at(screen_x: float, z: float) -> float:
	return (screen_x - SCREEN.x * 0.5) * z / FOCAL + cam_x


func _fill_props(far: float) -> void:
	if _props_table.is_empty():
		return
	var edge := _props_table.filter(func(p): return p[2] == "edge")
	var outer := _props_table.filter(func(p): return p[2] == "far")
	while _next_edge < far:
		for side in [-1.0, 1.0]:
			if open_terrain and _rng.randf() < 0.35:
				continue
			var e: Array = edge[_rng.randi() % edge.size()]
			_props.append({"x": side * (road_half + _rng.randf_range(0.35, 0.9)), "z": _next_edge + _rng.randf_range(0.0, 0.6),
				"cell": e[0], "h": e[1] * _rng.randf_range(0.85, 1.15), "flip": _rng.randf() < 0.5})
		_next_edge += _rng.randf_range(4.0, 6.0) if open_terrain else _rng.randf_range(2.3, 3.6)
	while _next_far < far:
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var e: Array = outer[_rng.randi() % outer.size()]
		_props.append({"x": side * (road_half + _rng.randf_range(1.6, 5.5)), "z": _next_far,
			"cell": e[0], "h": e[1] * _rng.randf_range(0.9, 1.1), "flip": _rng.randf() < 0.5})
		_next_far += _rng.randf_range(4.0, 7.0)


func _draw() -> void:
	if _horizon == null:
		return
	# The horizon picture slides a little sideways with the camera (parallax).
	var w := _horizon.get_width()
	var x := (SCREEN.x - w) * 0.5 - cam_x * 60.0
	draw_texture(_horizon, Vector2(x, HORIZON - _ground_line))


func _draw_front() -> void:
	if _props_sheet:
		_props.sort_custom(func(a, b): return a.z > b.z)
		for p in _props:
			var s := project(p.x + road_x(scroll + p.z), p.z)
			if s.x < -800 or s.x > SCREEN.x + 800:
				continue
			var height: float = p.h / 0.7 * s.z
			# Fade in far away, and out right next to the camera so nothing big
			# covers the targets near the player.
			var fade := clampf((FAR - p.z) / 6.0, 0.0, 1.0) * clampf((p.z - 1.0) / 1.6, 0.0, 1.0)
			Sheet.draw_foot(front, _props_sheet, p.cell, Vector2(s.x, s.y), height, Color(1, 1, 1, fade), p.flip, 0.15)
	if draw_front.is_valid():
		draw_front.call(front)
