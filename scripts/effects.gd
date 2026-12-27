extends RefCounted
## Effekte der Nahansicht: Rauch, Mondstaub, Explosion, Zweites Leben, Fahne und Landung. Zeichnet auf flight.
##
## Nur Darstellung: Die Effekte lesen den Flug, ändern ihn aber nie. Der eigene Zufallsgenerator sorgt dafür,
## dass Aufträge, Markt und Wetter mit und ohne Effekte gleich ausfallen.

const Parts = preload("res://scripts/parts.gd")
const Ship = preload("res://scripts/ship.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Style = preload("res://scripts/style.gd")
const Tex = preload("res://scripts/textures.gd")
const Art = preload("res://scripts/art.gd")
const W = preload("res://scripts/widgets.gd")

const MAX_PUFFS := 260
const SHAKE_TIME := 0.4
const SHAKE := 5.0                  # größter Ausschlag in Pixeln
const FLASH_TIME := 0.5
const LIFE_TIME := 1.1              # so lange leuchtet der Ring nach einem Zweiten Leben

## Wolke, Flamme oder Staubkorn. Orte in Metern um den Himmelskörper, in 64 Bit wie im Flug.
class Puff:
	var x := 0.0
	var y := 0.0
	var vx := 0.0
	var vy := 0.0
	var life := 1.0
	var span := 1.0
	var size := 1.0                 # halbe Breite in Metern
	var grow := 1.0
	var drag := 1.0
	var rise := 0.0                 # Auftrieb in m/s²
	var falls := false              # fliegt ohne Luft im Bogen
	var fire := false               # glüht erst und wird dann zu Rauch, liegt vor der Rakete
	var col := Color.WHITE
	var flip := false

var flight                          # flight.gd (ohne Typ wegen gegenseitigem Laden)
var view
var rng := RandomNumberGenerator.new()
var puffs: Array[Puff] = []
var pieces: Array = []              # Trümmer: {id, x, y, vx, vy, ang, om, hot}
var time := 0.0
var blast := -1.0                   # Sekunden seit der Explosion, -1 = keine
var blast_x := 0.0
var blast_y := 0.0
var blast_size := 4.0               # Meter
var saved := -1.0                   # Sekunden seit einem Zweiten Leben
var landed := -1.0                  # Sekunden seit der Mondlandung
var last_x := 0.0
var last_y := 0.0
var fresh := true
var owed := 0.0                     # angesparte Bruchteile von Wolken
var owed_ground := 0.0


func begin() -> void:
	puffs.clear()
	pieces.clear()
	blast = -1.0
	saved = -1.0
	landed = -1.0
	fresh = true
	rng.randomize()


func step(delta: float) -> void:
	var ship: Ship = view.ship
	time = fmod(time + delta, 1000.0)
	if blast >= 0.0:
		blast += delta
	if saved >= 0.0:
		saved += delta
		if saved > LIFE_TIME:
			saved = -1.0
	if landed >= 0.0:
		landed += delta
	elif ship.outcome == "moon":
		_touch(ship)
	_emit(ship, delta)
	_move_puffs(ship, delta)
	_move_pieces(ship, delta)


## Verschiebung der Welt in Pixeln, klingt in 0,4 Sekunden aus.
func shake() -> Vector2:
	if blast < 0.0 or blast >= SHAKE_TIME:
		return Vector2.ZERO
	var k := pow(1.0 - blast / SHAKE_TIME, 2.0) * SHAKE
	return Vector2(sin(blast * 52.0), cos(blast * 43.0) * 0.8) * k


# --- Entstehen ---------------------------------------------------------------------------------

func _puff(x: float, y: float, vx: float, vy: float, life: float, size: float, grow: float, col: Color) -> Puff:
	var p := Puff.new()
	p.x = x
	p.y = y
	p.vx = vx
	p.vy = vy
	p.life = life
	p.span = life
	p.size = size
	p.grow = grow
	p.col = col
	p.flip = rng.randi() % 2 == 0
	puffs.append(p)
	return p


func _emit(ship: Ship, delta: float) -> void:
	var fx := last_x
	var fy := last_y
	last_x = ship.x
	last_y = ship.y
	if fresh or ship.thrust_now <= 0.0 or ship.outcome != "" or not view.active:
		fresh = false
		owed = 0.0
		return
	var way := sqrt((ship.x - fx) * (ship.x - fx) + (ship.y - fy) * (ship.y - fy))
	if way > 200.0 or puffs.size() > MAX_PUFFS:
		return
	var power := clampf(ship.throttle, 0.3, 1.0)
	var up := ship.up_angle()
	# so weit zeigt der Strahl nach unten
	var down := cos(angle_difference(up, ship.ang))
	var low := ship.clearance()
	if not Bodies.has_air(ship.body):
		if low < 28.0 and down > 0.6:
			owed_ground += delta * 60.0 * power * (1.0 - low / 28.0)
			while owed_ground >= 1.0:
				owed_ground -= 1.0
				_dust(ship, up, rng.randf_range(12.0, 30.0) * power, rng.randf_range(0.2, 1.6), 0.38)
		return
	var air := ship.air()
	if air < 0.01:
		return
	# Abstand nach Weg, damit die Spur auch bei hohem Tempo nicht abreißt
	owed += maxf(way / maxf(1.3, 9.0 / maxf(flight.cam_scale, 0.01)), delta * 24.0)
	var n := mini(int(owed), 6)
	owed = fmod(owed, 1.0)
	var wide := Parts.part(ship.bottom()["engines"][0])["w"] * 0.5 as float if not ship.bottom()["engines"].is_empty() else 0.5
	var tone := Color(0.9, 0.91, 0.94).darkened(0.25 * flight.world.storm)
	for k in n:
		var q := (k + rng.randf()) / n
		var p := _puff(lerpf(fx, ship.x, q), lerpf(fy, ship.y, q), -cos(ship.ang) * 7.0 + rng.randf_range(-1.6, 1.6), -sin(ship.ang) * 7.0 + rng.randf_range(-1.6, 1.6), rng.randf_range(1.8, 2.8), wide * 1.2, rng.randf_range(1.3, 2.2) + minf(ship.speed() * 0.012, 3.5), Color(tone, 0.6 * pow(air, 0.25) * lerpf(0.6, 1.0, power)))
		p.drag = 1.4
		p.rise = 0.8
	if low < 14.0 and down > 0.6:
		owed_ground += delta * 34.0 * power * (1.0 - low / 14.0)
		while owed_ground >= 1.0:
			owed_ground -= 1.0
			var side := 1.0 if rng.randi() % 2 == 0 else -1.0
			var v := side * rng.randf_range(6.0, 19.0) * power
			var p := _puff(ship.x, ship.y, sin(up) * v, -cos(up) * v, rng.randf_range(1.6, 2.6), wide, rng.randf_range(1.6, 2.6), Color(tone if Bodies.LIST[ship.body]["biome"] else Bodies.LIST[ship.body]["glow"], 0.5))
			p.drag = 1.3


## Staub von Mond und Mars: fliegt flach vom Rand der Rakete weg, damit Beine und Boden frei bleiben.
func _dust(ship: Ship, up: float, out: float, high: float, alpha: float) -> void:
	var side := 1.0 if rng.randi() % 2 == 0 else -1.0
	var at := side * (Art.half_width(ship.segs) + rng.randf_range(0.6, 2.2))
	var ground: float = Bodies.radius(ship.body) + ship.ground_level()
	var p := _puff(cos(up) * ground + sin(up) * at, sin(up) * ground - cos(up) * at, sin(up) * side * out + cos(up) * high, -cos(up) * side * out + sin(up) * high, rng.randf_range(0.9, 1.7), 0.3, rng.randf_range(0.4, 0.9), Color(Bodies.LIST[ship.body]["glow"].lightened(0.35), alpha))
	p.falls = true


func _touch(ship: Ship) -> void:
	landed = 0.0
	for k in 44:
		_dust(ship, ship.up_angle(), rng.randf_range(3.0, 13.0), rng.randf_range(0.3, 2.4), 0.34)


## Rakete zerlegt sich in ihre echten Teile.
func explode() -> void:
	var ship: Ship = view.ship
	var height := Parts.total_height(ship.segs)
	var up := ship.up_angle()
	var ux := cos(up)
	var uy := sin(up)
	var burned := ship.burned
	var airless := not Bodies.has_air(ship.body)
	blast = 0.0
	blast_size = maxf(2.5 + height * 0.35, 50.0 / maxf(flight.cam_scale, 0.01))
	var mid := height * 0.5 if burned else height * 0.3
	blast_x = ship.x + cos(ship.ang) * mid
	blast_y = ship.y + sin(ship.ang) * mid
	# Beim Verglühen fliegt alles in Flugrichtung weiter, beim Aufschlag nach oben und zur Seite
	var speed := maxf(ship.speed(), 1.0)
	var fx := ship.vx / speed
	var fy := ship.vy / speed
	var across := ship.vx * uy - ship.vy * ux
	var top := 0.0
	for seg in ship.segs:
		var ids: Array = (["trenner"] if seg["decoupler"] else []) + seg["ids"]
		var spans := Art.spans(ids)
		for i in ids.size():
			var kind: String = Parts.part(ids[i])["kind"]
			if kind == "rcs" or kind == "booster" and seg["boosters"] == 0 or kind == "sidetank" and seg["sides"] == 0:
				continue
			var at: float = height - top - (spans[i][0] + spans[i][1]) * 0.5
			var piece := {"id": ids[i], "x": ship.x + cos(ship.ang) * at, "y": ship.y + sin(ship.ang) * at, "ang": ship.ang, "om": rng.randf_range(-5.0, 5.0), "hot": rng.randf_range(0.5, 1.3), "owed": 0.0}
			if burned:
				var ahead := rng.randf_range(6.0, 34.0)
				piece["vx"] = fx * ahead + rng.randf_range(-7.0, 7.0)
				piece["vy"] = fy * ahead + rng.randf_range(-7.0, 7.0)
			else:
				var high := rng.randf_range(3.0 if airless else 5.0, 16.0)
				var wide := rng.randf_range(-11.0, 11.0) * (1.4 if airless else 1.0) + clampf(across * 0.35, -14.0, 14.0)
				piece["vx"] = ux * high + uy * wide
				piece["vy"] = uy * high - ux * wide
			pieces.append(piece)
		top += Parts.seg_height(seg)
	var b := blast_size
	for k in 26:
		var a := rng.randf() * TAU if burned or airless else up + rng.randf_range(-1.7, 1.7)
		var v := rng.randf_range(0.3, 2.0) * b * (1.6 if airless else 1.0)
		var p := _puff(blast_x, blast_y, cos(a) * v + (fx * 9.0 if burned else 0.0), sin(a) * v + (fy * 9.0 if burned else 0.0), rng.randf_range(0.35, 0.6) if airless else rng.randf_range(0.7, 1.5), b * rng.randf_range(0.16, 0.3), b * rng.randf_range(0.2, 0.45), Color(Style.SCRAP_DARK.darkened(0.45), 0.0 if airless else 0.7))
		p.drag = 0.0 if airless else 2.6
		p.rise = 0.0 if airless or burned else 3.0
		p.fire = true
	if airless:
		for k in 70:
			_dust(ship, up, rng.randf_range(5.0, 34.0), rng.randf_range(0.5, 9.0), 0.42)
	elif not burned:
		for k in 14:
			var v := rng.randf_range(-3.2, 3.2) * b
			var p := _puff(ship.x, ship.y, uy * v, -ux * v, rng.randf_range(1.2, 2.2), b * 0.14, b * 0.22, Color(Tex.biome(PI / 2.0 - up).lerp(Color(0.75, 0.72, 0.66), 0.6) if Bodies.LIST[ship.body]["biome"] else Bodies.LIST[ship.body]["glow"], 0.55))
			p.drag = 2.2


## Gerettet: ein grüner Ring statt Feuer, die Rakete bleibt ganz.
func save_life() -> void:
	saved = 0.0


# --- Bewegen -----------------------------------------------------------------------------------

func _move_puffs(ship: Ship, delta: float) -> void:
	var ground: float = Bodies.radius(ship.body) + ship.ground_level()
	var mu: float = Bodies.mu(ship.body)
	var far: float = 1500.0 / maxf(flight.cam_scale, 0.01)
	var keep: Array[Puff] = []
	# Nach einer Explosion in der Luft verfliegt die Spur schnell, sonst deckt sie Feuer und Trümmer zu
	var gone := blast >= 0.0 and ship.burned
	for p in puffs:
		p.life -= delta * (3.0 if gone and not p.fire else 1.0)
		if gone and not p.fire:
			p.grow *= exp(-6.0 * delta)
		if p.life <= 0.0 or absf(p.x - ship.x) + absf(p.y - ship.y) > far:
			continue
		var r := sqrt(p.x * p.x + p.y * p.y)
		if p.falls:
			var g := mu / (r * r * r) * delta
			p.vx -= p.x * g
			p.vy -= p.y * g
		else:
			var slow := exp(-p.drag * delta)
			p.vx = p.vx * slow + p.x / r * p.rise * delta
			p.vy = p.vy * slow + p.y / r * p.rise * delta
			p.grow *= exp(-0.5 * delta)
		p.x += p.vx * delta
		p.y += p.vy * delta
		p.size += p.grow * delta
		# Rauch liegt auf dem Boden auf, Staub bleibt dort liegen
		var least := ground + p.size * (0.15 if p.falls else 0.5)
		r = sqrt(p.x * p.x + p.y * p.y)
		if r < least:
			p.x *= least / r
			p.y *= least / r
			if p.falls:
				p.vx *= exp(-9.0 * delta)
				p.vy *= exp(-9.0 * delta)
		keep.append(p)
	puffs = keep


func _move_pieces(ship: Ship, delta: float) -> void:
	var ground: float = Bodies.radius(ship.body) + ship.ground_level()
	var mu: float = Bodies.mu(ship.body)
	var air := ship.air()
	for p in pieces:
		var r := sqrt(p["x"] * p["x"] + p["y"] * p["y"])
		var g := mu / (r * r * r) * delta
		var slow := exp(-0.4 * air * delta)
		p["vx"] = p["vx"] * slow - p["x"] * g
		p["vy"] = p["vy"] * slow - p["y"] * g
		p["x"] += p["vx"] * delta
		p["y"] += p["vy"] * delta
		p["ang"] += p["om"] * delta
		r = sqrt(p["x"] * p["x"] + p["y"] * p["y"])
		var least := ground + 0.6
		if r < least:
			var ux: float = p["x"] / r
			var uy: float = p["y"] / r
			var fall: float = p["vx"] * ux + p["vy"] * uy
			var wide: float = p["vx"] * uy - p["vy"] * ux
			fall = -fall * 0.3 if fall < -1.5 else 0.0
			wide *= 0.6
			p["x"] = ux * least
			p["y"] = uy * least
			p["vx"] = ux * fall + uy * wide
			p["vy"] = uy * fall - ux * wide
			p["om"] *= 0.4
		p["hot"] -= delta
		if p["hot"] > 0.0 and air > 0.01:
			p["owed"] += delta * 45.0
			if p["owed"] >= 1.0 and puffs.size() < MAX_PUFFS:
				p["owed"] = 0.0
				var smoke := _puff(p["x"], p["y"], p["vx"] * 0.1, p["vy"] * 0.1, rng.randf_range(0.5, 0.9), 0.4, 1.3, Color(Style.SCRAP_DARK.darkened(0.3), 0.32))
				smoke.fire = true


# --- Zeichnen ----------------------------------------------------------------------------------

## Rauch und Staub hinter der Rakete. cam = [x, y, ux, uy, s, c] wie in flight._to_screen().
func draw_back(cam: Array) -> void:
	var ship: Ship = view.ship
	if blast >= 0.0 and not ship.burned:
		# Brandfleck auf der Erde, frischer Krater auf dem Mond
		var foot: Vector2 = flight._to_screen(ship.x, ship.y, cam[0], cam[1], cam[2], cam[3], cam[4], cam[5])
		var r: float = blast_size * cam[4] * 0.9 * smoothstep(0.0, 0.2, blast)
		if Bodies.LIST[ship.body]["craters"]:
			flight.draw_texture_rect_region(Tex.sheet(), Rect2(foot + Vector2(-r, 2.0), Vector2(r * 2.0, r * 0.4)), Tex.CRATER)
		else:
			flight.draw_texture_rect_region(Tex.sheet(), Rect2(foot + Vector2(-r * 1.3, -r * 0.04), Vector2(r * 2.6, r * 0.32)), Tex.DOT, Color(0, 0, 0, 0.8))
	_draw_puffs(cam, false)


## Trümmer, Feuer, Blitz und Ring vor der Welt. big = so viel größer wird eine winzige Rakete gezeichnet.
func draw_front(cam: Array, big: float) -> void:
	var s: float = cam[4]
	if blast >= 0.0:
		var up := atan2(cam[3], cam[2])
		for p in pieces:
			var pos: Vector2 = flight._to_screen(p["x"], p["y"], cam[0], cam[1], cam[2], cam[3], s, cam[5])
			if Rect2(Vector2.ZERO, flight.size).grow(60.0).has_point(pos):
				if p["hot"] > 0.0:
					_glow(pos, 1.6 * s * big, Color(Style.FLAME, 0.6 * minf(p["hot"] * 2.0, 1.0)))
				Art.piece(flight, pos, -angle_difference(up, p["ang"]), s * big, p["id"], view.color)
		_draw_puffs(cam, true)
		if blast < FLASH_TIME:
			# ein einziger weicher Blitz: schnell hell, dann langsam aus
			var k := smoothstep(0.0, 0.05, blast) * pow(1.0 - blast / FLASH_TIME, 1.6)
			var at: Vector2 = flight._to_screen(blast_x, blast_y, cam[0], cam[1], cam[2], cam[3], s, cam[5])
			flight.draw_rect(Rect2(Vector2.ZERO, flight.size), Color(Style.HEAT_HOT, 0.2 * k))
			_glow(at, blast_size * s * 3.4, Color(Style.FLAME, 0.75 * k))
			_glow(at, blast_size * s * 1.9, Color(Style.HEAT_HOT, k))
	if saved >= 0.0:
		var k := saved / LIFE_TIME
		var c: Vector2 = cam[5]
		var r := maxf(Parts.total_height(view.ship.segs) * 0.5 * s * big, 26.0) * (1.05 + 0.5 * sqrt(k))
		_glow(c, r * 1.5, Color(Style.GOOD, 0.35 * (1.0 - k)))
		flight.draw_arc(c, r, 0, TAU, 96, Color(Style.GOOD, 0.95 * (1.0 - k)), 4.0, true)


func _glow(at: Vector2, r: float, col: Color) -> void:
	flight.draw_texture_rect_region(Tex.sheet(), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), Tex.DOT, col)


## Alle Wolken einer Lage in einem Aufruf.
func _draw_puffs(cam: Array, fire: bool) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var sheet := Tex.sheet()
	var full := sheet.get_size()
	var a := Tex.PUFF.position / full
	var b := Tex.PUFF.end / full
	var s: float = cam[4]
	for p in puffs:
		if p.fire != fire:
			continue
		var at: Vector2 = flight._to_screen(p.x, p.y, cam[0], cam[1], cam[2], cam[3], s, cam[5])
		var r := maxf(p.size * s, 1.5)
		if at.x < -r or at.y < -r or at.x > flight.size.x + r or at.y > flight.size.y + r:
			continue
		var k := p.life / p.span
		var col := p.col
		if p.fire:
			col = Color(Style.HEAT_HOT, 0.95).lerp(Color(Style.FLAME, 0.85), smoothstep(1.0, 0.75, k)).lerp(p.col, smoothstep(0.75, 0.4, k))
		col.a *= smoothstep(0.0, 0.55, k) * smoothstep(1.0, 0.985, k)
		var n := pts.size()
		var left := b.x if p.flip else a.x
		var right := a.x if p.flip else b.x
		pts.append_array([at + Vector2(-r, -r), at + Vector2(r, -r), at + Vector2(r, r), at + Vector2(-r, r)])
		uvs.append_array([Vector2(left, a.y), Vector2(right, a.y), Vector2(right, b.y), Vector2(left, b.y)])
		cols.append_array([col, col, col, col])
		idx.append_array([n, n + 1, n + 2, n, n + 2, n + 3])
	if not idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(flight.get_canvas_item(), idx, pts, cols, uvs, PackedInt32Array(), PackedFloat32Array(), sheet.get_rid())


## Fahne in der Farbe des Spielers mit seinem Zeichen, entrollt sich nach der Landung und weht leicht.
func draw_flag(x: float, top: float, s: float) -> void:
	var open := smoothstep(0.1, 0.8, landed)
	var wide := 2.8 * s * open
	var tall := 1.8 * s
	var high := top - 4.4 * s
	flight.draw_line(Vector2(x, top), Vector2(x, high - 0.15 * s), Style.BACK, maxf(0.16 * s, 2.0) + 2.0)
	flight.draw_line(Vector2(x, top), Vector2(x, high - 0.15 * s), Color.WHITE, maxf(0.16 * s, 2.0))
	if open <= 0.02:
		return
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	var shine := PackedColorArray()
	for k in 13:
		var u := k / 12.0
		var y := high + _wave(u) * s
		upper.append(Vector2(x + wide * u, y))
		lower.append(Vector2(x + wide * u, y + tall))
		# Falten: heller, wo das Tuch ansteigt
		shine.append(view.color.lightened(0.14 * maxf(cos(u * 6.0 - time * 3.2), 0.0)).darkened(0.18 * maxf(-cos(u * 6.0 - time * 3.2), 0.0)))
	for k in 12:
		flight.draw_primitive([upper[k], upper[k + 1], lower[k + 1], lower[k]], [shine[k], shine[k + 1], shine[k + 1], shine[k]], PackedVector2Array())
	lower.reverse()
	var edge := upper + lower
	edge.append(upper[0])
	flight.draw_polyline(edge, Style.BACK, 1.5)
	W.sign_shape(flight, Vector2(x + wide * 0.5, high + tall * 0.5 + _wave(0.5) * s), tall * 0.27 * open, view.player, Style.BACK)


func _wave(u: float) -> float:
	return 0.16 * u * sin(u * 6.0 - time * 3.2)


## Die Landung groß genannt, während die Anzeigen zurücktreten.
func draw_landing() -> void:
	if landed < 0.0:
		return
	var ship: Ship = view.ship
	var a := smoothstep(0.15, 0.6, landed)
	var wide: float = flight.size.x
	var y := 190.0
	for k in 2:
		flight.draw_texture_rect_region(Tex.sheet(), Rect2(-wide * 0.2, y - 70.0, wide * 1.4, 190.0), Tex.DOT, Color(Style.SPACE, a))
	var title: String = "GELANDET!" if ship.crewed() else "SONDE GELANDET"
	var w := W.text_width(title, 48)
	W.sign_shape(flight, Vector2((wide - w) * 0.5 - 8.0, y - 17.0), 15.0, view.player, Color(view.color, a))
	W.text(flight, Vector2((wide - w) * 0.5 + 24.0, y), title, 48, Color(view.color, a))
	var line := "Auf dem Mond, aufgesetzt mit %.1f m/s" % ship.impact_speed
	if view.simulation:
		line = "Im Simulator auf dem Mond, das zählt nicht"
	elif "moon" in view.mission.done:
		line = "Die ersten Menschen auf dem Mond, aufgesetzt mit %.1f m/s" % ship.impact_speed
	elif "s_probe" in view.mission.done:
		line = "Landeprobe geschafft, aufgesetzt mit %.1f m/s" % ship.impact_speed
	W.text(flight, Vector2(0, y + 32.0), line, Style.MEDIUM, Color(Style.TEXT, a), HORIZONTAL_ALIGNMENT_CENTER, wide)
