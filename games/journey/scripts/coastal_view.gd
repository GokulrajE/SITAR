extends RefCounted
## Draw the chapter scenery and current interaction in the game's 1920 x 1080 space.
const Sheet = preload("res://games/journey/scripts/sheet.gd")
const Ink = preload("res://games/journey/scripts/desert_panel.gd")
const SCREEN := Vector2(1920, 1080)
const COLOURS := [Color("c77a48"), Color("cfa542"), Color("378c95"), Color("b5adc8"), Color("45885d"), Color("ab6270")]

static func paint(l, c: Control) -> void:
	if l.activity.bg == "world/c5_rust_ship":
		Sheet.draw_cover(c, Sheet.tex("world/c5_deck"), SCREEN)
		var ship := Sheet.tex(l.activity.bg)
		var ship_size := ship.get_size() * (650.0 / ship.get_height())
		c.draw_texture_rect(ship, Rect2(Vector2(960 - ship_size.x / 2, 110), ship_size), false)
	elif not l.uses_chase():
		Sheet.draw_cover(c, Sheet.tex(l.activity.bg), SCREEN)
	if l.activity.get("practice", false):
		c.draw_rect(Rect2(Vector2.ZERO, SCREEN), [Color(0.6,0.5,0.1,0.08), Color(0.1,0.35,0.65,0.19), Color(0.9,0.55,0.1,0.12), Color(0.5,0.15,0.4,0.12)][l.season])
	if l.phase == "plan":
		_practice(l, c)
		return
	if l.activity.vehicle != "":
		var frame := clampi(roundi(7 + l.vehicle_lane * 7), 0, 14)
		if l.task.get("kind", "") == "row":
			frame = Sheet.loop(l.t, 12) if l.t - l.last_hit < 0.8 else 0
		Sheet.draw_foot(c, Sheet.tex(l.activity.vehicle), frame, Vector2(960 + l.hull_lane * 320, 1050), 375)
	if l.activity.name == "Festival":
		l.game.hero.hold("dance_front", 14)
		l.game.hero.draw(c, Vector2(860, 1010), 325)
	if l.activity.bg in ["world/c8_village_square", "world/c8_village_alive"]:
		var families := int(l.game.save.get_value("farm", "families", 0))
		for i in families:
			Sheet.draw_foot(c, Sheet.tex("world/c8_houses_4x4"), i * 4 + 3, Vector2(280 + i * 260, 468), 155)
			Sheet.draw_centre(c, Sheet.tex("rewards/collectibles_4x4"), 4, Vector2(360 + i * 260, 450), 64)
	if l.activity.name == "Forest Camp" and l.index >= 2:
		Sheet.draw_foot(c, Sheet.tex("world/c7_survival_4x4"), 3, Vector2(940, 990), 240)
	if l.phase not in ["show", "active"]:
		return
	var a: Dictionary = l.task
	var i: int = l.cursor
	if l.activity.bg == "world/c8_farm_fields":
		_field_crops(l, c)
	match a.kind:
		"turn":
			_dial(l, c)
		"shield":
			var red: bool = a.route[i] == 1
			var travel := clampf((l.t - l.since) / 2.4, 0, 1)
			var ball := Vector2(1200, 410).lerp(l.DIAL, travel * 0.8)
			Sheet.draw_centre(c, Sheet.tex(a.art), 7 if red else 8, ball, 130 + 100 * travel)
			Ink.pad(c, l.DIAL, l.RADIUS, "Shield")
			Ink.label(c, Vector2(960, 375), "Red · shield" if red else "Blue · let through", 1200, 54)
		"choice":
			for k in a.choices.size():
				var pos: Vector2 = l.SLOTS[k + 3]
				_token(c, a, pos, a.cells[k], false)
				Ink.label(c, pos + Vector2(0, 130), a.choices[k], 300, 42)
		"memory", "islands":
			_sequence(l, c)
		"row":
			for k in [3, 5]:
				Ink.pad(c, l.SLOTS[k], l.RADIUS, "Left" if k == 3 else "Right", a.route[i] == k)
		"sweep":
			for k in a.route.size() - 1:
				c.draw_line(l.spot(a.route[k]), l.spot(a.route[k + 1]), Color("d7b688"), 12, true)
			for k in a.route.size():
				Ink.pad(c, l.spot(a.route[k]), 51, str(k + 1), i == k)
		_:
			var pos: Vector2 = l.target()
			var frame := int(a.get("cell", 0))
			if a.has("cells"):
				frame = a.cells[i]
			if a.get("animated", false):
				frame = Sheet.loop(l.t, 12)
			if a.get("seeds", false):
				var seeds := Sheet.tex(a.art)
				var cell := seeds.get_size() / Vector2(5, 2)
				c.draw_circle(pos, 105, Color("4d382c"))
				c.draw_texture_rect_region(seeds, Rect2(pos - Vector2(95,95), Vector2(190,190)), Rect2(Vector2(i * cell.x, 0), cell))
				Ink.label(c, pos + Vector2(0, 130), ["Grandma · Earth","Rao · Sun","Selvi · Water","Vayu · Air","Minmini · Forest"][i], 520, 38)
			else:
				if a.get("colours", false):
					for k in a.route.size():
						c.draw_arc(l.spot(a.route[k]), 102, 0, TAU, 60, COLOURS[k], 12, true)
						Ink.label(c, l.spot(a.route[k]) + Vector2(0,118), ["Amber","Gold","Teal"][k], 240, 34)
				if a.kind == "fish":
					var bob := Vector2(0, sin(l.t * (7.0 if l.holder != "" else 2.5)) * 7.0)
					Sheet.draw_centre(c, Sheet.tex("world/c4_sea_props_4x4"), 0, pos + bob, 140)
					if l.holder != "" and l.fish_biting():
						Sheet.draw_centre(c, Sheet.tex(a.art), i * 4, pos + Vector2(-89, 22), 125)
				elif l.activity.bg != "world/c4_whale_net":
					Sheet.draw_centre(c, Sheet.tex(a.art), frame, pos, 205)
				# Keep the painted object visible inside its touch outline.
				c.draw_arc(pos, l.RADIUS, 0, TAU, 72, Color(0.17, 0.12, 0.08, 0.8), 8, true)
				c.draw_arc(pos, l.RADIUS, 0, TAU, 72, Color("ffdc88"), 4, true)
			if a.has("hazard"):
				Sheet.draw_centre(c, Sheet.tex(a.art), a.hazard, l.SLOTS[(int(a.route[i]) + 1) % 3], 180)
			if a.kind in ["aim","steer"]:
				Ink.label(c, Vector2(960, 370), "Turn the board or slide along the steering bar", 1550, 40)
				c.draw_line(Vector2(540, 965), Vector2(1380, 965), Color("edd6ae"), 16)
				c.draw_circle(Vector2(960 + 420 * l.vehicle_lane, 965), 29, Color("397366"))
			elif l.holder != "":
				var age: float = l.t - l.held_since
				var lift: bool = a.kind == "lift" and age >= 0.45
				var bite: bool = a.kind == "fish" and l.fish_biting()
				Ink.label(c, pos + Vector2(0, 140), "Lift!" if lift or bite else "Hold", 300, 46)
				c.draw_arc(pos, 110, -PI/2, -PI/2 + TAU * clampf(age / (1.2 if a.kind == "fish" else 0.9), 0, 1), 56, Color("ffe085"), 10, true)
	Ink.label(c, Vector2(1670, 196), "%d / %d" % [i + 1, a.route.size()], 300, 38)

static func _token(c: Control, a: Dictionary, pos: Vector2, frame: int, lit: bool) -> void:
	c.draw_circle(pos, 102, Color(0.12, 0.16, 0.16, 0.69))
	c.draw_arc(pos, 101, 0, TAU, 64, Color("ffda82") if lit else Color("d8bc92"), 6, true)
	Sheet.draw_centre(c, Sheet.tex(a.art), frame, pos, 187)

static func _field_crops(l, c: Control) -> void:
	var kind: String = l.task.kind
	if kind not in ["tap", "lift", "hold", "place"]:
		return
	var crops := Sheet.tex("world/c8_crops_4x4")
	for k in 6:
		var order: int = l.task.route.find(k)
		if kind == "place" and (order < 0 or order >= l.cursor):
			continue
		if kind == "lift" and order >= 0 and order <= l.cursor:
			continue
		var growth := 3 if kind in ["tap", "lift"] else 1
		for dx in [-70, 56]:
			var pos: Vector2 = l.spot(k) + Vector2(dx, 42)
			Sheet.draw_foot(c, crops, (k % 3) * 4 + growth, pos, 118)

static func _dial(l, c: Control) -> void:
	var at: Vector2 = l.DIAL
	var goal := deg_to_rad(float(l.task.route[l.cursor]))
	var hand: Vector2 = Vector2.UP.rotated(l.aim_angle)
	c.draw_circle(at, 203, Color("4c3c33"))
	c.draw_arc(at, 202, 0, TAU, 90, Color("c49d65"), 12, true)
	c.draw_arc(at, 197, goal - PI/2 - 0.14, goal - PI/2 + 0.14, 20, Color("ffda82"), 22, true)
	if l.task.has("art"):
		Sheet.draw_centre(c, Sheet.tex(l.task.art), l.task.get("cell", 7), at, 190)
	c.draw_line(at, at + hand * 175, Color.WHITE, 14, true)
	Ink.label(c, at + Vector2(0, 260), "Turn the board or trace the wheel", 1380, 42)

static func _sequence(l, c: Control) -> void:
	var a: Dictionary = l.task
	var lit := -1
	var elapsed: float = l.t - l.since - 0.45
	if l.phase == "show" and elapsed >= 0 and int(elapsed / l.BEAT) < a.route.size() and fmod(elapsed, l.BEAT) < 0.72:
		lit = a.route[int(elapsed / l.BEAT)]
	elif l.phase == "active" and (l.shown_hint or l.mistakes >= 2):
		lit = a.route[l.cursor]
	if a.get("petals", false):
		Sheet.draw_centre(c, Sheet.tex(a.art), mini(15, l.index * 3), Vector2(960, 635), 290)
	for k in (3 if a.kind == "islands" else 6):
		var pos: Vector2 = l.spot(k)
		c.draw_circle(pos, 103, COLOURS[k].lightened(0.4) if k == lit else COLOURS[k].darkened(0.43))
		if not a.get("petals", false):
			Sheet.draw_centre(c, Sheet.tex(a.art), a.get("cell", 0), pos, 158)
		if k == lit:
			c.draw_arc(pos, 109, 0, TAU, 64, Color.WHITE, 15, true)
		Ink.label(c, pos + Vector2(0, 52), str(k + 1), 100, 40)
	Ink.label(c, Vector2(960, 365), "Watch" if l.phase == "show" else "Your turn", 800, 44)
	if a.kind == "islands" and l.phase == "active":
		var dock: Vector2 = l.SLOTS[roundi(l.vehicle_lane) + 1]
		c.draw_line(dock + Vector2(-45, 120), dock + Vector2(45, 120), Color.WHITE, 12, true)
		Ink.pad(c, l.SLOTS[3], 90, "Left")
		Ink.pad(c, l.SLOTS[4], 90, "Dock", true)
		Ink.pad(c, l.SLOTS[5], 90, "Right")

static func _practice(l, c: Control) -> void:
	Ink.label(c, Vector2(960, 334), "%s season · %s's weekly postcard" % [l.SEASONS[l.season], l.GUARDIANS[l.guardian]], 1600, 50)
	var notes := ["I followed the old road home.", "The stepwell shines in the morning.", "Kayal sails beside me today.", "The sky is clear above the fields.", "The Glowlings send their love."]
	Ink.label(c, Vector2(960, 397), notes[l.guardian], 1440, 35)
	for k in l.PRACTICE.size():
		Ink.pad(c, l.SLOTS[k], 105, l.PRACTICE[k], k in l.selected)
	Ink.pad(c, Vector2(960, 995), 68, "Go", not l.selected.is_empty())
