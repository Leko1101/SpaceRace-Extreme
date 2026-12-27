extends RefCounted
## Zeichnet Raketen und Teile-Symbole auf ein beliebiges CanvasItem.

const Parts = preload("res://scripts/parts.gd")
const Market = preload("res://scripts/market.gd")
const Style = preload("res://scripts/style.gd")

const SHIELD := Color("6b4a35")
const WHITE := Color("dfe4ec")
const DARK := Color("4a5262")
const ARM := Color("ffb347")
const GOLD := Color("ffe14a")

static var rng := RandomNumberGenerator.new()  # nur für das Flackern der Flammen


## Rakete um ihren Mittelpunkt, s = Pixel je Meter.
static func rocket(ci: CanvasItem, center: Vector2, rot: float, s: float, segs: Array, flame: float, chute: float, main: Color, thrusting_boosters := true) -> void:
	ci.draw_set_transform(center, rot, Vector2(s, s))
	var y := Parts.total_height(segs) * 0.5
	for i in range(segs.size() - 1, -1, -1):
		y = _segment(ci, segs[i], y, i == segs.size() - 1, flame, chute, main, thrusting_boosters)
	ci.draw_set_transform(Vector2.ZERO)


## Halbe Breite samt Boostern und Seitentanks, in Metern.
## Rakete ohne das Stationsmodul im Rumpf, für die letzten Meter: Dort sitzt es auf der Nase.
static func without_module(segs: Array) -> Array:
	return segs.map(func(seg: Dictionary) -> Dictionary:
		var out := seg.duplicate()
		out["payload"] = seg["payload"].filter(func(id: String) -> bool: return Parts.base_of(id) != "modul")
		return out)


static func half_width(segs: Array) -> float:
	var w := 0.6
	for seg in segs:
		var tank := 1.2
		for id in seg["tanks"]:
			tank = maxf(tank, Parts.part(id)["w"])
		w = maxf(w, tank * 0.5 + 0.7 * (seg["boosters"] + seg["sides"]) + (1.2 if seg["legs"] else 0.0))
	return w


static func chute_radius(seg: Dictionary, chute: float) -> float:
	return (1.0 + 4.0 * chute) * sqrt(seg["chute_size"])


## So hoch ragt der offene Fallschirm über die Spitze.
static func chute_height(seg: Dictionary) -> float:
	return 8.0 + chute_radius(seg, 1.0) * 0.7


## Umriss aller Teile, vor der Rakete zu zeichnen. Hebt sie im Flug vom Hintergrund ab, px = sichtbare Breite.
static func outline(ci: CanvasItem, center: Vector2, rot: float, s: float, segs: Array, chute: float, col: Color, px := 2.0) -> void:
	ci.draw_set_transform(center, rot, Vector2(s, s))
	var w := 2.0 * px / s
	var y := Parts.total_height(segs) * 0.5
	for i in range(segs.size() - 1, -1, -1):
		var seg: Dictionary = segs[i]
		var low := y
		var eh := 0.0
		for id in seg["engines"]:
			eh = maxf(eh, Parts.part(id)["h"])
		for spot in Parts.engine_spots(seg):
			_trace(ci, spot[0], y, spot[1] * 0.5, spot[1] * 0.25, eh, col, w)
		y -= eh
		var width := 1.2
		for id in seg["tanks"] + seg["payload"]:
			var p := Parts.part(id)
			if p["kind"] == "tank":
				width = maxf(width, p["w"])
			_trace(ci, 0.0, y, p["w"] * 0.5, p["w"] * 0.5, p["h"], col, w)
			y -= p["h"]
		if seg["capsule"]:
			var p := Parts.part(seg["cap_id"])
			var top: float = {"kapsel": 0.28, "kapsel_l": 0.4}.get(Parts.base_of(seg["cap_id"]), 0.22)
			_trace(ci, 0.0, y, p["w"] * 0.5, top, p["h"], col, w)
			y -= p["h"]
			if seg["chute"] and chute > 0.0:
				var arch := _arch(Vector2(0, y - 8.0), chute_radius(seg, chute))
				arch.append(arch[0])
				ci.draw_polyline(arch, col, w)
		if seg["decoupler"]:
			_trace(ci, 0.0, y, width * 0.5 + 0.05, width * 0.5 + 0.05, 0.3, col, w)
			y -= 0.3
		for side in [-1.0, 1.0]:
			for k in seg["boosters"]:
				_trace(ci, side * (width * 0.5 + 0.35 + k * 0.65), low, 0.28, 0.28, 3.4, col, w)
			for k in seg["sides"]:
				_trace(ci, side * (width * 0.5 + 0.36 + (k + seg["boosters"]) * 0.7), low, 0.32, 0.32, 3.0, col, w)
	ci.draw_set_transform(Vector2.ZERO)


## Rechteck oder Trapez um x, unten auf Höhe y.
static func _trace(ci: CanvasItem, x: float, y: float, low: float, top: float, h: float, col: Color, w: float) -> void:
	ci.draw_polyline(PackedVector2Array([Vector2(x - low, y), Vector2(x + low, y), Vector2(x + top, y - h), Vector2(x - top, y - h), Vector2(x - low, y), Vector2(x + low, y)]), col, w)


static func _tint(id: String, normal: Color) -> Color:
	var tier: int = Parts.part(id).get("tier", 0)
	return Market.TIER_COLORS[tier] if tier > 0 else normal


## Eigenes Aussehen der Einzelstücke. r = Umriss des Teils.
static func _decor(ci: CanvasItem, id: String, r: Rect2) -> void:
	var c := r.get_center()
	match Parts.part(id).get("unique", ""):
		"schwamm":
			ci.draw_rect(r, Color("e8c84a"))
			for k in 9:
				var h := absi(hash(k * 131 + 7))
				ci.draw_circle(r.position + Vector2(0.15 + (h % 100) / 100.0 * (r.size.x - 0.3), 0.2 + ((h >> 8) % 100) / 100.0 * (r.size.y - 0.4)), 0.07 + (h >> 16) % 3 * 0.035, Color("a8862a"))
		"komet":
			ci.draw_circle(c, r.size.x * 0.24, Color("7ff0ff"))
			for k in 6:
				ci.draw_line(c, c + Vector2.from_angle(k * TAU / 6.0) * r.size.x * 0.42, Color("d8fbff"), 0.05)
		"riese":
			for k in 3:
				ci.draw_line(Vector2(r.position.x + r.size.x * (0.22 - 0.06 * k), r.position.y + r.size.y * (0.3 + 0.25 * k)), Vector2(r.end.x - r.size.x * (0.22 - 0.06 * k), r.position.y + r.size.y * (0.3 + 0.25 * k)), Color("ffe08a"), 0.12)
		"phoenix":
			for side in [-1.0, 1.0]:
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(side * r.size.x * 0.36, 0.1), c + Vector2(side * r.size.x * 0.95, -0.75), c + Vector2(side * r.size.x * 0.75, 0.1), c + Vector2(side * r.size.x * 0.9, 0.55), c + Vector2(side * r.size.x * 0.42, 0.6)]), Color("ff7a2d"))
		"polarstern":
			for k in 4:
				var d := Vector2.from_angle(k * PI / 2.0) * r.size.x * 0.42
				ci.draw_colored_polygon(PackedVector2Array([c + d, c + d.orthogonal() * 0.22, c - d.orthogonal() * 0.22]), Style.TEXT)
		"fass":
			ci.draw_rect(r, Style.SHADE_WOOD)
			for k in 3:
				ci.draw_rect(Rect2(r.position.x, r.position.y + r.size.y * (0.12 + 0.34 * k), r.size.x, r.size.y * 0.07), Style.PAD)
		"stube":
			for side in [-1.0, 1.0]:
				ci.draw_rect(Rect2(c + Vector2(side * r.size.x * 0.2 - 0.17, 0.25), Vector2(0.34, 0.34)), Style.GOLD)
		"auge":
			ci.draw_circle(c, r.size.y * 0.48, Color.WHITE)
			ci.draw_circle(c, r.size.y * 0.28, Color("9b3fd1"))
			ci.draw_circle(c, r.size.y * 0.13, Color.BLACK)


static func _segment(ci: CanvasItem, seg: Dictionary, y: float, is_bottom: bool, flame: float, chute: float, main: Color, boost: bool) -> float:
	var seg_bottom := y
	var eh := 0.0
	for id in seg["engines"]:
		eh = maxf(eh, Parts.part(id)["h"])
	var spots := Parts.engine_spots(seg)
	for k in spots.size():
		var id: String = seg["engines"][k]
		var ex: float = spots[k][0]
		var ew: float = spots[k][1]
		if is_bottom and flame > 0.0 and Parts.seg_fuel(seg) > 0.0:
			_flame(ci, ex, y, ew, flame)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(ex - ew * 0.5, y), Vector2(ex + ew * 0.5, y), Vector2(ex + ew * 0.25, y - eh), Vector2(ex - ew * 0.25, y - eh)]), _tint(id, DARK))
		ci.draw_line(Vector2(ex - ew * 0.42, y - eh * 0.25), Vector2(ex + ew * 0.42, y - eh * 0.25), Color(1, 1, 1, 0.25), 0.06)
		_decor(ci, id, Rect2(ex - ew * 0.5, y - eh, ew, eh))
	y -= eh
	var width := 1.2
	for id in seg["tanks"]:
		var p := Parts.part(id)
		var tw: float = p["w"]
		var th: float = p["h"]
		width = maxf(width, tw)
		ci.draw_rect(Rect2(-tw * 0.5, y - th, tw, th), WHITE)
		ci.draw_rect(Rect2(-tw * 0.5, y - th * 0.6, tw, th * 0.18), _tint(id, main))
		ci.draw_rect(Rect2(-tw * 0.5, y - th, tw * 0.22, th), Color(0, 0, 0, 0.14))
		ci.draw_rect(Rect2(tw * 0.32, y - th, tw * 0.1, th), Color(1, 1, 1, 0.5))
		ci.draw_line(Vector2(-tw * 0.5, y), Vector2(tw * 0.5, y), Color(0, 0, 0, 0.3), 0.05)
		_decor(ci, id, Rect2(-tw * 0.5, y - th, tw, th))
		y -= th
	for id in seg["payload"]:
		var p := Parts.part(id)
		var h: float = p["h"]
		var hw: float = p["w"] * 0.5
		match Parts.base_of(id):
			"satellit":
				ci.draw_rect(Rect2(-hw, y - h, hw * 2.0, h), Color("33415c"))
				ci.draw_rect(Rect2(-hw * 0.5, y - h * 0.85, hw, h * 0.7), _tint(id, Color("d9b34a")))
				for k in 3:
					ci.draw_line(Vector2(-hw, y - h * (0.25 + 0.25 * k)), Vector2(-hw * 0.55, y - h * (0.25 + 0.25 * k)), Color("6fa8ff"), 0.08)
					ci.draw_line(Vector2(hw * 0.55, y - h * (0.25 + 0.25 * k)), Vector2(hw, y - h * (0.25 + 0.25 * k)), Color("6fa8ff"), 0.08)
			"modul":
				ci.draw_rect(Rect2(-0.8, y - 2.15, 1.6, 2.1), Style.METAL)
				ci.draw_rect(Rect2(0.35, y - 2.15, 0.45, 2.1), Style.METAL.darkened(0.25))
				ci.draw_rect(Rect2(-0.8, y - 1.35, 1.6, 0.35), Style.TARGET)
				ci.draw_circle(Vector2(0, y - 0.6), 0.28, Style.BACK)
			"fracht":
				ci.draw_rect(Rect2(-hw, y - h, hw * 2.0, h), _tint(id, Color("8a7a55")))
				ci.draw_line(Vector2(-hw, y - h * 0.5), Vector2(hw, y - h * 0.5), Color(0, 0, 0, 0.3), 0.08)
				ci.draw_line(Vector2(0, y), Vector2(0, y - h), Color(0, 0, 0, 0.3), 0.08)
			_:
				ci.draw_rect(Rect2(-hw, y - h, hw * 2.0, h), Color("5d6b80"))
				ci.draw_circle(Vector2(-hw * 0.4, y - h * 0.5), h * 0.25, _tint(id, Style.GOOD))
				ci.draw_circle(Vector2(hw * 0.4, y - h * 0.5), h * 0.25, Style.BAD)
				_decor(ci, id, Rect2(-hw, y - h, hw * 2.0, h))
		y -= h
	if seg["shield"]:
		ci.draw_rect(Rect2(-0.72, y - 0.02, 1.44, 0.16), SHIELD)
		ci.draw_rect(Rect2(-0.66, y + 0.14, 1.32, 0.07), Color("3d2a20"))
	if seg["capsule"] and Parts.base_of(seg["cap_id"]) == "sonde":
		_probe(ci, y, main)
		y -= Parts.PARTS["sonde"]["h"]
	elif seg["capsule"] and Parts.base_of(seg["cap_id"]) == "kapsel_l":
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.85, y), Vector2(0.85, y), Vector2(0.4, y - 2.2), Vector2(-0.4, y - 2.2)]), main)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.85, y), Vector2(-0.5, y), Vector2(-0.18, y - 2.2), Vector2(-0.4, y - 2.2)]), Color(0, 0, 0, 0.15))
		ci.draw_rect(Rect2(-0.8, y - 0.28, 1.6, 0.14), WHITE)
		for wx in [-0.38, 0.0, 0.38]:
			ci.draw_circle(Vector2(wx, y - 0.85), 0.2, DARK)
			ci.draw_circle(Vector2(wx, y - 0.85), 0.15, Color("bfe6ff"))
		y -= 2.2
	elif seg["capsule"]:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.6, y), Vector2(0.6, y), Vector2(0.28, y - 1.6), Vector2(-0.28, y - 1.6)]), main)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.6, y), Vector2(-0.35, y), Vector2(-0.12, y - 1.6), Vector2(-0.28, y - 1.6)]), Color(0, 0, 0, 0.15))
		ci.draw_circle(Vector2(0, y - 0.75), 0.27, DARK)
		ci.draw_circle(Vector2(0, y - 0.75), 0.21, Color("bfe6ff"))
		_decor(ci, seg["cap_id"], Rect2(-0.6, y - 1.6, 1.2, 1.6))
		y -= 1.6
	if seg["capsule"]:
		if seg["chute"]:
			ci.draw_rect(Rect2(-0.25, y - 0.2, 0.5, 0.2), Style.GOLD)
			if chute > 0.0:
				var r := chute_radius(seg, chute)
				var cy := y - 8.0
				for k in [-1.0, -0.4, 0.4, 1.0]:
					ci.draw_line(Vector2(0, y), Vector2(r * k, cy), WHITE, 0.05)
				_canopy(ci, Vector2(0, cy), r, main)
	if seg["decoupler"]:
		ci.draw_rect(Rect2(-width * 0.5 - 0.05, y - 0.3, width + 0.1, 0.3), Color("ffcc33"))
		y -= 0.3
	for k in seg["boosters"]:
		for side in [-1.0, 1.0]:
			var bx: float = side * (width * 0.5 + 0.35 + k * 0.65)
			if is_bottom and flame > 0.0 and boost:
				_flame(ci, bx, seg_bottom, 0.5, 1.0)
			_booster(ci, Vector2(bx, seg_bottom), main)
	for k in seg["sides"]:
		for side in [-1.0, 1.0]:
			_side_tank(ci, Vector2(side * (width * 0.5 + 0.36 + (k + seg["boosters"]) * 0.7), seg_bottom), main)
	if seg["rcs"] > 0:
		for side in [-1.0, 1.0]:
			_nozzle(ci, Vector2(side * width * 0.5, y + minf(1.9, (seg_bottom - y) * 0.6)), side)
	if seg["arm"]:
		var gold: bool = seg["ids"].any(func(id: String) -> bool: return Parts.part(id).has("golden"))
		_arm(ci, Vector2(width * 0.5, y + minf(2.4, (seg_bottom - y) * 0.8)), seg["cargo"] > 0, GOLD if gold else ARM)
	if seg["legs"]:
		for side in [-1.0, 1.0]:
			_leg(ci, Vector2(side * width * 0.5, seg_bottom - 1.4), side)
	return y


static func _booster(ci: CanvasItem, base: Vector2, main: Color) -> void:
	ci.draw_rect(Rect2(base.x - 0.28, base.y - 3.4, 0.56, 3.4), Style.METAL)
	ci.draw_rect(Rect2(base.x - 0.28, base.y - 3.4, 0.14, 3.4), Color(0, 0, 0, 0.14))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(base.x - 0.28, base.y - 3.4), Vector2(base.x + 0.28, base.y - 3.4), Vector2(base.x, base.y - 4.1)]), main)


static func _side_tank(ci: CanvasItem, base: Vector2, main: Color) -> void:
	ci.draw_circle(base + Vector2(0, -2.7), 0.32, WHITE)
	ci.draw_circle(base + Vector2(0, -0.4), 0.32, WHITE)
	ci.draw_rect(Rect2(base.x - 0.32, base.y - 2.7, 0.64, 2.3), WHITE)
	ci.draw_rect(Rect2(base.x - 0.32, base.y - 1.8, 0.64, 0.35), main)
	ci.draw_rect(Rect2(base.x - 0.32, base.y - 2.7, 0.16, 2.3), Color(0, 0, 0, 0.14))


static func _nozzle(ci: CanvasItem, pos: Vector2, side: float) -> void:
	ci.draw_rect(Rect2(pos.x - 0.1 + side * 0.1, pos.y - 0.22, 0.2, 0.44), Color("9aa5b8"))
	ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(side * 0.2, 0), pos + Vector2(side * 0.42, -0.16), pos + Vector2(side * 0.42, 0.16)]), DARK.lightened(0.3))


static func _arm(ci: CanvasItem, base: Vector2, holding: bool, col := ARM) -> void:
	var elbow := base + Vector2(0.55, 0.35)
	var hand := base + Vector2(0.85, -0.55)
	ci.draw_line(base, elbow, col, 0.16)
	ci.draw_line(elbow, hand, col, 0.13)
	ci.draw_circle(elbow, 0.13, DARK)
	ci.draw_line(hand, hand + Vector2(-0.2, -0.3), WHITE, 0.08)
	ci.draw_line(hand, hand + Vector2(0.2, -0.3), WHITE, 0.08)
	if holding:
		ci.draw_rect(Rect2(hand + Vector2(-0.35, -0.95), Vector2(0.7, 0.7)), Style.SCRAP)
		ci.draw_line(hand + Vector2(-0.35, -0.6), hand + Vector2(0.35, -0.6), Style.SCRAP_DARK, 0.08)


static func _probe(ci: CanvasItem, y: float, main: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.5, y), Vector2(0.5, y), Vector2(0.5, y - 0.35), Vector2(0.22, y - 0.6), Vector2(-0.22, y - 0.6), Vector2(-0.5, y - 0.35)]), Color("9aa5b8"))
	ci.draw_rect(Rect2(-0.5, y - 0.2, 1.0, 0.1), main)
	ci.draw_circle(Vector2(0, y - 0.36), 0.12, Style.BAD)
	ci.draw_line(Vector2(0, y - 0.6), Vector2(0, y - 0.8), WHITE, 0.05)


static func _leg(ci: CanvasItem, top: Vector2, side: float) -> void:
	ci.draw_line(top, top + Vector2(side * 0.9, 1.4), DARK.lightened(0.2), 0.16)
	ci.draw_line(top + Vector2(0, 0.7), top + Vector2(side * 0.55, 0.85), DARK.lightened(0.2), 0.1)
	ci.draw_line(top + Vector2(side * 0.6, 1.4), top + Vector2(side * 1.2, 1.4), DARK.lightened(0.2), 0.16)


static func _arch(pos: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 13:
		var a := PI + PI * k / 12.0
		pts.append(pos + Vector2(cos(a) * r, sin(a) * r * 0.7))
	return pts


static func _canopy(ci: CanvasItem, pos: Vector2, r: float, main: Color) -> void:
	ci.draw_colored_polygon(_arch(pos, r), main)


static func _flame(ci: CanvasItem, x: float, y: float, w: float, power: float) -> void:
	var l := w * (2.0 + 2.5 * power) * rng.randf_range(0.85, 1.15)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(x - w * 0.45, y), Vector2(x + w * 0.45, y), Vector2(x, y + l)]), Style.FLAME)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(x - w * 0.22, y), Vector2(x + w * 0.22, y), Vector2(x, y + l * 0.6)]), Color("fff1b8"))


## Einzelnes Teil um seine Mitte im Maßstab der Rakete, für Trümmer.
static func piece(ci: CanvasItem, pos: Vector2, rot: float, s: float, id: String, main: Color) -> void:
	var kind: String = Parts.part(id)["kind"]
	if kind in ["capsule", "tank", "engine", "payload", "decoupler"]:
		rocket(ci, pos, rot, s, Parts.build_segments([id], {}), 0.0, 0.0, main)
		if kind != "decoupler":
			return
	ci.draw_set_transform(pos, rot, Vector2(s, s))
	match kind:
		"booster": _booster(ci, Vector2(0, 2.0), main)
		"sidetank": _side_tank(ci, Vector2(0, 1.55), main)
		"legs": _leg(ci, Vector2(-0.6, -0.7), 1.0)
		"arm": _arm(ci, Vector2(-0.4, 0.2), false)
		"chute": _canopy(ci, Vector2(0, 0.3), 0.9, main)
		"decoupler": ci.draw_rect(Rect2(-0.65, -0.15, 1.3, 0.3), Color("ffcc33"))
		"shield":
			ci.draw_rect(Rect2(-0.72, -0.1, 1.44, 0.16), SHIELD)
			ci.draw_rect(Rect2(-0.66, 0.06, 1.32, 0.07), Color("3d2a20"))
	ci.draw_set_transform(Vector2.ZERO)


## Einzelnes Teil als Symbol, eingepasst in rect.
static func icon(ci: CanvasItem, rect: Rect2, id: String, main: Color) -> void:
	var c := rect.get_center()
	var kind: String = Parts.part(id)["kind"]
	match kind:
		"booster":
			var s := rect.size.y * 0.85 / 4.1
			ci.draw_set_transform(c, 0.0, Vector2(s, s))
			_booster(ci, Vector2(-0.6, 2.0), _tint(id, main))
			_booster(ci, Vector2(0.6, 2.0), _tint(id, main))
		"sidetank":
			var s := rect.size.y * 0.85 / 3.1
			ci.draw_set_transform(c, 0.0, Vector2(s, s))
			_side_tank(ci, Vector2(-0.6, 1.55), _tint(id, main))
			_side_tank(ci, Vector2(0.6, 1.55), _tint(id, main))
		"rcs":
			var s := rect.size.y * 0.8 / 1.6
			ci.draw_set_transform(c, 0.0, Vector2(s, s))
			ci.draw_rect(Rect2(-0.4, -0.7, 0.8, 1.4), WHITE)
			_nozzle(ci, Vector2(-0.4, 0), -1.0)
			_nozzle(ci, Vector2(0.4, 0), 1.0)
		"shield":
			var s := rect.size.x * 0.8 / 1.8
			ci.draw_set_transform(c, 0.0, Vector2(s, s))
			var pts := PackedVector2Array()
			for k in 13:
				var a := PI * k / 12.0
				pts.append(Vector2(cos(a) * 0.9, sin(a) * 0.45 - 0.15))
			ci.draw_colored_polygon(pts, SHIELD)
			ci.draw_rect(Rect2(-0.9, -0.3, 1.8, 0.16), _tint(id, main))
		"arm":
			var s := rect.size.y * 0.8 / 1.8
			ci.draw_set_transform(c, 0.0, Vector2(s, s))
			ci.draw_rect(Rect2(-0.75, -0.7, 0.45, 1.4), WHITE)
			_arm(ci, Vector2(-0.3, 0.2), false, _tint(id, ARM))
		"legs":
			var s := rect.size.y * 0.8 / 2.0
			ci.draw_set_transform(c, 0.0, Vector2(s, s))
			ci.draw_rect(Rect2(-0.25, -0.9, 0.5, 1.1), _tint(id, WHITE))
			_leg(ci, Vector2(-0.25, -0.6), -1.0)
			_leg(ci, Vector2(0.25, -0.6), 1.0)
		"chute":
			var s := rect.size.y * 0.8 / 2.0
			ci.draw_set_transform(c, 0.0, Vector2(s, s))
			for k in [-1.0, 0.0, 1.0]:
				ci.draw_line(Vector2(0, 0.9), Vector2(k, -0.1), WHITE, 0.06)
			_canopy(ci, Vector2(0, -0.1), 1.0, _tint(id, main))
		_:
			var segs := Parts.build_segments([id], {})
			var p := Parts.part(id)
			var s := minf(rect.size.y * 0.85 / maxf(p["h"], 0.8), rect.size.x * 0.8 / maxf(p["w"], 1.0))
			rocket(ci, c, 0.0, minf(s, 24.0), segs, 0.0, 0.0, main)
	ci.draw_set_transform(Vector2.ZERO)


# --- Kacheln und Karten im Hangar ----------------------------------------------------------

## Teil als Kachelbild. Anders als icon() füllt es das Feld, zeigt die Größe der Tanks und Triebwerke und zeichnet Triebwerke hell.
static func tile(ci: CanvasItem, rect: Rect2, id: String, main: Color) -> void:
	var p := Parts.part(id)
	var side := minf(rect.size.x, rect.size.y)
	if p["kind"] == "engine" and not p.has("unique"):
		_engine_tile(ci, rect.get_center(), side * 0.96 * pow(p["h"] / 1.8, 0.4), Parts.base_of(id), _tint(id, Style.METAL))
	elif p["kind"] == "tank" and not p.has("unique"):
		var h := rect.size.y * 0.96 * pow(p["h"] / 6.4, 0.45)
		var w := side * 0.62 * pow(p["w"] / 2.2, 0.8)
		var r := Rect2(rect.get_center() - Vector2(w, h) * 0.5, Vector2(w, h))
		ci.draw_rect(r, WHITE)
		ci.draw_rect(Rect2(r.position + Vector2(0, h * 0.4), Vector2(w, maxf(h * 0.18, 3.0))), _tint(id, main))
		ci.draw_rect(Rect2(r.position, Vector2(w * 0.22, h)), Color(0, 0, 0, 0.14))
	elif p["kind"] in ["engine", "tank", "payload", "decoupler", "capsule"]:
		var s := minf(rect.size.y * 0.9 / maxf(p["h"], 0.3), rect.size.x * 0.9 / (p["w"] * (1.9 if p.get("unique", "") == "phoenix" else 1.0)))
		rocket(ci, rect.get_center(), 0.0, s, Parts.build_segments([id], {}), 0.0, 0.0, main)
	else:
		icon(ci, Rect2(rect.get_center() - Vector2(side, side) * 0.5, Vector2(side, side)), id, main)


## Jedes Triebwerk hat einen eigenen Umriss: Wespe schmal, Funke schlicht, Merkur mit Pumpen, Luna mit weiter Glocke, Titan doppelt, Nova mit Ringen um die Kammer.
static func _engine_tile(ci: CanvasItem, c: Vector2, h: float, base: String, col: Color) -> void:
	ci.draw_set_transform(c - Vector2(0, h * 0.5), 0.0, Vector2(h, h))
	var low := col.darkened(0.28)
	match base:
		"wespe":
			_bell(ci, 0.0, 0.36, 0.1, 0.24, low)
			ci.draw_rect(Rect2(-0.16, 0.0, 0.32, 0.4), col)
			for k in 2:
				ci.draw_rect(Rect2(-0.16, 0.08 + 0.16 * k, 0.32, 0.07), DARK)
		"funke":
			_bell(ci, 0.0, 0.3, 0.13, 0.38, low)
			ci.draw_rect(Rect2(-0.2, 0.0, 0.4, 0.32), col)
		"luna":
			_bell(ci, 0.0, 0.2, 0.1, 0.56, low)
			for k in 3:
				ci.draw_line(Vector2(-0.3 - 0.09 * k, 0.5 + 0.18 * k), Vector2(0.3 + 0.09 * k, 0.5 + 0.18 * k), col.lightened(0.4), 0.03)
			ci.draw_rect(Rect2(-0.14, 0.0, 0.28, 0.22), col)
		"titan":
			for side in [-0.26, 0.26]:
				_bell(ci, side, 0.34, 0.12, 0.25, low)
			ci.draw_rect(Rect2(-0.5, 0.0, 1.0, 0.16), col.lightened(0.2))
			ci.draw_rect(Rect2(-0.42, 0.16, 0.84, 0.2), col)
		"testtriebwerk":
			_bell(ci, 0.0, 0.5, 0.1, 0.46, low)
			ci.draw_rect(Rect2(-0.12, 0.0, 0.24, 0.54), col)
			for k in 3:
				ci.draw_rect(Rect2(-0.34 + 0.05 * k, 0.04 + 0.16 * k, 0.68 - 0.1 * k, 0.08), col.lightened(0.3))
		_:
			_bell(ci, 0.0, 0.34, 0.14, 0.42, low)
			ci.draw_rect(Rect2(-0.18, 0.0, 0.36, 0.36), col)
			for side in [-0.34, 0.2]:
				ci.draw_rect(Rect2(side, 0.06, 0.14, 0.32), col.lightened(0.25))
			ci.draw_line(Vector2(-0.33, 0.76), Vector2(0.33, 0.76), col.lightened(0.4), 0.05)
	ci.draw_set_transform(Vector2.ZERO)


## Düse von Höhe y bis 1, oben und unten so breit wie angegeben (halbe Breite).
static func _bell(ci: CanvasItem, x: float, y: float, top: float, low: float, col: Color) -> void:
	var mid := lerpf(y, 1.0, 0.4)
	var bulge := lerpf(top, low, 0.62)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(x - top, y), Vector2(x + top, y), Vector2(x + bulge, mid), Vector2(x + low, 1.0), Vector2(x - low, 1.0), Vector2(x - bulge, mid)]), col)
	ci.draw_line(Vector2(x - low, 0.98), Vector2(x + low, 0.98), col.lightened(0.35), 0.05)


## Wo jedes Teil des Stapels in der gezeichneten Rakete sitzt: je Teil [oben, unten] in Metern ab der Spitze.
static func spans(stack: Array) -> Array:
	var out: Array = []
	out.resize(stack.size())
	var top := 0.0
	var from := 0
	while from < stack.size():
		var to := from + 1
		while to < stack.size() and Parts.part(stack[to])["kind"] != "decoupler":
			to += 1
		var y := top
		var groups := {"decoupler": [], "capsule": [], "payload": [], "tank": [], "engine": []}
		for i in range(from, to):
			var kind: String = Parts.part(stack[i])["kind"]
			if groups.has(kind):
				groups[kind].append(i)
		for kind in ["decoupler", "capsule", "payload", "tank"]:
			var list: Array = groups[kind]
			if kind in ["payload", "tank"]:
				list.reverse()      # das erste im Stapel wird ganz unten gezeichnet
			for i in list:
				var h: float = Parts.part(stack[i])["h"]
				out[i] = [y, y + h]
				y += h
		var eh := 0.0
		for i in groups["engine"]:
			eh = maxf(eh, Parts.part(stack[i])["h"])
		for i in groups["engine"]:
			out[i] = [y, y + eh]
		y += eh
		for i in range(from, to):
			match Parts.part(stack[i])["kind"]:
				"booster": out[i] = [maxf(y - 3.4, 0.0), y]
				"sidetank": out[i] = [maxf(y - 3.0, 0.0), y]
				"legs": out[i] = [maxf(y - 1.4, top), y]
				"chute": out[i] = [top, top + 0.3]
				"shield": out[i] = [top + 1.4, top + 1.9]
				"rcs": out[i] = [top + 1.6, top + 2.2]
				"arm": out[i] = [top + 1.6, top + 2.6]
		top = y
		from = to
	return out
