extends RefCounted
## Landschaft der Nahansicht: Himmel, Sterne, Wolken, Horizont, Boden und Glut. Zeichnet auf flight, vor der Rakete.
##
## Alle Ebenen folgen derselben Perspektive: Was Z Meter hinter der Rakete liegt, ist LENS / Z Pixel je Meter groß.
## Muster hängen fest am Ort (Zellen rund um den Himmelskörper), nie am Bild. Zieht eine Ebene zu schnell vorbei,
## blendet sie aus, statt zu flimmern.

const Parts = preload("res://scripts/parts.gd")
const Ship = preload("res://scripts/ship.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Style = preload("res://scripts/style.gd")
const Tex = preload("res://scripts/textures.gd")

const LENS := 520.0
const HORIZON := 0.72               # tiefste Lage des Horizonts in Bodennähe, Anteil der Bildhöhe
const BLUR := 1500.0                # ab so vielen Pixeln je Sekunde blendet eine Ebene aus

var flight                          # flight.gd (ohne Typ wegen gegenseitigem Laden)
var view
var flow := 0.0                     # so schnell zieht die Welt vorbei, Meter je echter Sekunde
var storm := 0.0
var rain := 0.0
var glow_time := 0.0
var last_up := 0.0
var last_alt := 0.0
var fresh := true
var stars: Array[ArrayMesh] = []

# gelten während eines Bildes
var w := 640.0
var h := 720.0
var alt := 0.0
var turn := 0.0                     # Ort als Winkel ab der Rampe im Uhrzeigersinn
var arc := 0.0                      # derselbe Ort in Metern
var body := 0
var relief: Array = []               # Orte mit Hügeln und Gruben in der Nähe, siehe scenes/scene.gd
var flown: Ship                     # das Schiff, das gerade gezeichnet wird
var place: Dictionary = Bodies.LIST[0]
var airy := true                    # hat dieser Himmelskörper Luft?
var radius := 100000.0
var line := 0.0                     # Bildhöhe des Horizonts in der Mitte
var bend := 1000.0                  # sichtbarer Radius des Horizonts
var haze := Color.WHITE
var near := Color.WHITE
var space := 0.0                    # 0 in dichter Luft, 1 im All
var night := 0.0                    # 0 am Tag, 1 auf der dunklen Seite
var dusk := 0.0                     # 1, solange die Sonne am Horizont steht


func setup() -> void:
	Tex.warm()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for tier in 3:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		for i in [26, 80, 170][tier]:
			var at := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 900.0
			var r: float = [4.6, 3.3, 2.4][tier] * rng.randf_range(0.85, 1.2)
			var col := Color(1, 1, 1, [1.0, 0.8, 0.5][tier] * rng.randf_range(0.75, 1.0)).lerp(Color(Style.AIR_GLOW, 0.8), rng.randf() * 0.3)
			for k in [0, 1, 2, 0, 2, 3]:
				var corner := Vector2([0, 1, 1, 0][k], [0, 0, 1, 1][k])
				pts.append(at + (corner * 2.0 - Vector2.ONE) * r)
				uvs.append((Tex.DOT.position + corner * Tex.DOT.size) / Vector2(512, 160))
				cols.append(col)
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = pts
		data[Mesh.ARRAY_TEX_UV] = uvs
		data[Mesh.ARRAY_COLOR] = cols
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		stars.append(mesh)


func begin() -> void:
	fresh = true
	flow = 0.0


func step(delta: float) -> void:
	var ship: Ship = view.ship
	var up := ship.up_angle()
	var high := ship.altitude()
	var goal := 1.0 if Bodies.LIST[ship.body]["biome"] and _stormy(ship) else 0.0
	if fresh or delta <= 0.0:
		storm = goal
	else:
		var moved := absf(angle_difference(last_up, up)) * Bodies.radius(ship.body) + absf(high - last_alt)
		flow = lerpf(flow, minf(moved / delta, 300000.0), 1.0 - exp(-10.0 * delta))
		storm = move_toward(storm, goal, delta * 0.4)
	fresh = false
	last_up = up
	last_alt = high
	rain = fmod(rain + delta, 1000.0)
	glow_time = fmod(glow_time + delta, 1000.0)


func _stormy(ship: Ship) -> bool:
	return view.mission != null and view.camp.event_at(view.mission.clock(ship)) == "sturm"


## Deckkraft einer Ebene mit so vielen Pixeln je Meter: schnelle Ebenen verschwinden weich.
func _calm(scale: float) -> float:
	return 1.0 - smoothstep(BLUR, BLUR * 2.2, flow * scale)


func draw_stars(rot: float, bright := 1.0) -> void:
	for tier in 3:
		var a := smoothstep(0.25 * tier, 0.25 * tier + 0.5, bright)
		if a > 0.01:
			flight.draw_mesh(stars[tier], Tex.sheet(), Transform2D(rot, flight.size * 0.5), Color(1, 1, 1, a))


## Hintergrund bis zum Horizont und die Ebenen davor. top = Bildhöhe des Bodens unter der Rakete, s = Pixel je Meter.
func draw_back(ship: Ship, c: Vector2, top: float, s: float) -> void:
	w = flight.size.x
	h = flight.size.y
	alt = maxf(ship.altitude(), 0.0)
	body = ship.body
	place = Bodies.LIST[body]
	airy = Bodies.has_air(body)
	radius = Bodies.radius(body)
	var up := ship.up_angle()
	turn = wrapf(PI / 2.0 - up, -PI, PI)
	arc = turn * radius
	space = smoothstep(0.4, 1.0, alt / Bodies.atmo(body)) if airy else 1.0
	var sun := Bodies.sun_height(body, up, ship.now()) if place.has("nights") else 1.0
	night = 1.0 - smoothstep(-0.2, 0.15, sun)
	dusk = 1.0 - smoothstep(0.05, 0.35, absf(sun))
	var q := alt / radius
	var sunk := clampf(log(maxf(q, 0.1) / 0.1) / log(40.0), 0.0, 1.0)
	line = minf(top, h * (HORIZON + (1.06 - HORIZON) * pow(sunk, 1.2)))
	bend = minf(h * 3.6 * pow(0.2 / maxf(q, 0.0001), 0.6), 200000.0)
	var high := Style.SPACE
	haze = Style.SPACE
	if airy:
		var sky := _sky(alt)
		high = sky[0]
		haze = sky[1]
	_grid([0.0, w], [[0.0, 0.0], [line * 0.5, line * 0.5], [line + 2.0, line + 2.0], [h, h]], [high, high.lerp(haze, 0.42), haze, haze])
	var dark := 1.0 - clampf(high.get_luminance() * 4.5, 0.0, 1.0)
	if dark > 0.0:
		draw_stars(up, dark)
	if place["parent"] == Bodies.ERDE:
		_draw_earth(ship, up)
	if sunk < 1.0:
		_draw_floor()
		_draw_marks()
	if place["biome"]:
		_draw_sky_clouds()
		_ridge(0.03, 46.0, 20.0, 74.0, near.lerp(haze, 0.72), 1.0 - smoothstep(1500.0, 5000.0, alt), 3)
		_ridge(0.075, 34.0, 8.0, 34.0, near.lerp(haze, 0.55), 1.0 - smoothstep(1000.0, 3500.0, alt), 8)
		_draw_middle(top, s)
		_draw_clouds(c, s)
	else:
		var rock: Color = _dim(place["far"])
		_ridge(0.03, 60.0, 8.0, 44.0, rock.lerp(haze, 0.55) if airy else rock.darkened(0.5), 1.0 - smoothstep(2500.0, 8000.0, alt), 5)
		_ridge(0.08, 44.0, 3.0, 20.0, rock.lerp(haze, 0.3) if airy else rock.darkened(0.36), 1.0 - smoothstep(1500.0, 5000.0, alt), 9)


func _sky(height: float) -> Array:
	var out := [Style.SPACE, Style.SPACE]
	var skies: Array = place.get("sky", Style.SKIES)
	for i in range(1, skies.size()):
		var a: Array = skies[i - 1]
		var b: Array = skies[i]
		if height <= b[0]:
			var k: float = (height - a[0]) / (b[0] - a[0])
			out = [a[1].lerp(b[1], k), a[2].lerp(b[2], k)]
			break
	if place.has("nights"):
		return [out[0].lerp(Style.SPACE, night * 0.9), out[1].lerp(Style.MARS_DUSK.lerp(Style.SPACE, space), dusk * 0.45).lerp(Style.SPACE, night * 0.72)]
	var bad := storm * (1.0 - smoothstep(7000.0, 12000.0, height))
	return [out[0].lerp(Style.STORM_HIGH, bad * 0.9), out[1].lerp(Style.STORM_LOW, bad * 0.9)]


## Eine Farbe des Bodens, auf der Nachtseite dunkler, aber nie so dunkel, dass man den Boden nicht mehr sieht.
func _dim(col: Color) -> Color:
	return col.darkened(0.55 * night)


## Farbfläche aus Zeilen und Spalten in einem Aufruf. rows = je Zeile die Bildhöhen aller Spalten.
func _grid(xs: Array, rows: Array, cols: Array) -> void:
	var pts := PackedVector2Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var n := xs.size()
	for r in rows.size():
		for i in n:
			pts.append(Vector2(xs[i], rows[r][i]))
			colors.append(cols[r])
			if r > 0 and i > 0:
				var a := r * n + i
				idx.append_array([a - n - 1, a - n, a, a - n - 1, a, a - 1])
	RenderingServer.canvas_item_add_triangle_array(flight.get_canvas_item(), idx, pts, colors)


## So weit fällt der Horizont neben der Bildmitte ab.
func _sag(x: float) -> float:
	return bend - sqrt(maxf(bend * bend - x * x, 0.0))


## Ferne Oberfläche unter dem Horizont. In der Luft im Dunst, im All mit dünner Lufthülle.
func _draw_floor() -> void:
	var edge: Color
	var middle: Color
	if place["biome"]:
		var ground: Color = Tex.biome(turn).darkened(0.35 * storm)
		near = ground.lerp(haze, lerpf(0.3, 0.55, smoothstep(300.0, 8000.0, alt)) * (1.0 - space))
		near = near.lerp(ground.darkened(0.45).lerp(Style.SEA_DEEP, 0.3), space)
		edge = near.lerp(haze, 0.75).lerp(Style.AIR_GLOW.darkened(0.25), space)
		middle = near.lerp(haze, 0.35).lerp(Style.SEA_DEEP, space)
	else:
		var far: Color = _dim(place["far"])
		var veil := 1.0 - space
		near = far.darkened(0.42).lerp(haze, 0.12 * veil)
		edge = far.darkened(0.2).lerp(haze, 0.7 * veil)
		middle = far.darkened(0.36).lerp(haze, 0.3 * veil)
	var reach := minf(w * 0.5, bend * 0.999)
	var xs := []
	var rows := [[], [], [], []]
	var sky := []
	var glow := 34.0 * clampf(bend / 1500.0, 0.35, 1.0)
	for i in 33:
		var x := reach * (i / 16.0 - 1.0)
		var y := line + _sag(x)
		xs.append(w * 0.5 + x)
		sky.append(y - glow)
		rows[0].append(y)
		rows[1].append(y + 3.0)
		rows[2].append(y + 34.0)
		rows[3].append(maxf(y + 35.0, h + 4.0))
	if airy and space > 0.0:
		_grid(xs, [sky, rows[0]], [Color(place["glow"], 0.0), Color(place["glow"], 0.5 * space * (1.0 - 0.8 * night))])
	_grid(xs, rows, [edge, edge, middle, near])


## Felder, Wälder, Wolken oder Krater auf der fernen Oberfläche. Nähere Reihen sind größer und ziehen schneller.
func _draw_marks() -> void:
	var room := h - line + 60.0
	if alt < 3.0 or bend < 420.0:
		return
	var fade := smoothstep(420.0, 900.0, bend)
	var k0 := maxi(0, ceili(log(alt * LENS / room / 150.0) / log(1.5)))
	var k1 := floori(log(alt * LENS / 3.0 / 150.0) / log(1.5))
	for k in range(mini(k1, 40), k0 - 1, -1):
		var z := 150.0 * pow(1.5, k)
		var scale := LENS / z
		var calm := _calm(scale) * fade
		if calm <= 0.01:
			continue
		var count := maxi(3, roundi(TAU * radius / (z * 0.5)))
		var cell := TAU * radius / count
		var reach := minf(w * 0.5 + 140.0, bend * 0.8) / (cell * scale)
		var at := arc / cell
		for i in range(floori(at - reach), ceili(at + reach) + 1):
			var r := absi(hash(Vector3i(posmod(i, count), k, body)))
			var x := (i + 0.7 * (r % 100) / 100.0 - at) * cell * scale
			if absf(x) > bend * 0.85:
				continue
			var dy := alt * scale / (1.0 + 0.45 * ((r >> 8) % 100) / 100.0)
			var a := calm * smoothstep(3.0, 16.0, dy)
			if a <= 0.01:
				continue
			var wide := cell * scale * (0.35 + 0.5 * ((r >> 16) % 100) / 100.0)
			var tall := wide * clampf(dy / LENS * 1.3, 0.04, 0.5)
			var rect := Rect2(w * 0.5 + x - wide * 0.5, line + _sag(x) + dy - tall * 0.5, wide, tall)
			if place["craters"]:
				flight.draw_texture_rect_region(Tex.sheet(), rect, Tex.CRATER, Color(_dim(Color.WHITE), a * 0.8))
			else:
				var tint := near.darkened(0.4) if r % 2 == 0 else near.lightened(0.22)
				flight.draw_texture_rect_region(Tex.sheet(), rect.grow_individual(wide * 0.2, tall * 0.2, wide * 0.2, tall * 0.2), Tex.DOT, Color(tint, a * lerpf(0.6, 0.35, space)))
				if space > 0.0 and r % 3 != 0:
					flight.draw_texture_rect_region(Tex.sheet(), rect.grow_individual(wide * 0.3, tall * 0.3, wide * 0.3, tall * 0.2), Tex.CLOUDS[(r >> 5) % 4], Color(0.85, 0.92, 1.0, a * 0.5 * space))


## Gleichmäßiges Muster aus Höhen, rundherum geschlossen.
func _height(i: int, count: int, salt: int) -> float:
	return (absi(hash(Vector2i(posmod(i, count), salt))) % 1000) / 1000.0


## Berg- oder Hügelkette auf dem Horizont. scale = Pixel je Meter, pitch = Abstand der Punkte in Pixeln.
func _ridge(scale: float, pitch: float, low: float, tall: float, col: Color, alpha: float, salt: int) -> void:
	alpha *= _calm(scale)
	if alpha <= 0.01:
		return
	var count := maxi(8, roundi(TAU * radius * scale / pitch))
	var step := TAU * radius * scale / count
	var at := arc * scale / step
	var shrink := 1.0 / (1.0 + alt / 2500.0)
	var xs := []
	var crest := []
	var foot := []
	for i in range(floori(at - w * 0.5 / step) - 1, ceili(at + w * 0.5 / step) + 2):
		var x := (i - at) * step
		var y := line + _sag(clampf(x, -bend, bend)) + 2.0
		# große Form aus jeder vierten Stelle, dazu kleine Zacken
		var part := posmod(i, 4) / 4.0
		var big := lerpf(_height(floori(i / 4.0), int(count / 4.0), salt), _height(floori(i / 4.0) + 1, int(count / 4.0), salt), part * part * (3.0 - 2.0 * part))
		xs.append(w * 0.5 + x)
		crest.append(y - (low + (tall - low) * (big * 0.75 + _height(i, count, salt + 50) * 0.25)) * shrink)
		foot.append(y)
	_grid(xs, [crest, foot], [Color(col, alpha), Color(col.lerp(haze if airy else near, 0.35), alpha)])


## Bildhöhe einer Ebene mit diesen Pixeln je Meter: am Boden auf der Bodenlinie, beim Steigen sinkt sie nach unten.
func _base(scale: float, top: float) -> float:
	return minf(top, line + alt * scale)


## Hügel, Raumbahnhof und Waldrand zwischen Horizont und Rampe.
func _draw_middle(top: float, s: float) -> void:
	_draw_hills(top, s)
	_draw_port(top, s)
	var scale := 3.2
	var base := _base(scale, top)
	var a := _calm(scale) * smoothstep(scale, scale * 2.0, s)
	if a <= 0.01 or base > h + 50.0:
		return
	var green := _green(turn)
	var col := Style.FOREST.darkened(0.35 * storm).lerp(haze, 0.42)
	var count := roundi(TAU * radius * scale / 17.0)
	var step := TAU * radius * scale / count
	var at := arc * scale / step
	for i in range(floori(at - w * 0.5 / step) - 1, ceili(at + w * 0.5 / step) + 2):
		var r := absi(hash(Vector2i(posmod(i, count), 77)))
		# Lichtungen, und rund um die Rampe bleibt es frei
		if _height(floori(i / 9.0), int(count / 9.0), 31) < 0.45 or (r % 100) / 100.0 > green or absf(i * step) < 330.0:
			continue
		var x := w * 0.5 + (i - at) * step + r % 7
		var tall := 16.0 + (r >> 4) % 15
		_fir(Vector2(x, base + 1.0), tall, Color(col.lightened(0.05 * ((r >> 9) % 3)), a))


func _draw_hills(top: float, s: float) -> void:
	var scale := 0.9
	var a := _calm(scale) * smoothstep(scale, scale * 2.0, s)
	var base := _base(scale, top)
	if a <= 0.01 or base > h + 70.0:
		return
	var count := roundi(TAU * radius * scale / 40.0)
	var step := TAU * radius * scale / count
	var at := arc * scale / step
	var xs := []
	var crest := []
	var foot := []
	for i in range(floori(at - w * 0.5 / step) - 1, ceili(at + w * 0.5 / step) + 2):
		var part := posmod(i, 5) / 5.0
		var big := lerpf(_height(floori(i / 5.0), int(count / 5.0), 41), _height(floori(i / 5.0) + 1, int(count / 5.0), 41), part * part * (3.0 - 2.0 * part))
		xs.append(w * 0.5 + (i - at) * step)
		crest.append(base - 5.0 - 22.0 * big)
		foot.append(base + 3.0)
	var col: Color = Tex.biome(turn).darkened(0.12 + 0.35 * storm).lerp(haze, 0.42)
	_grid(xs, [crest, foot], [Color(col, a), Color(col.lightened(0.05), a * 0.6)])


## Halle, Tanks und Wasserturm hinter der Rampe, blass genug, um nicht wie ein Hindernis zu wirken.
func _draw_port(top: float, s: float) -> void:
	var scale := 2.4
	var a := _calm(scale) * smoothstep(scale, scale * 2.0, s)
	var base := _base(scale, top)
	if a <= 0.01 or absf(arc) * scale > w or base > h + 90.0:
		return
	var x := w * 0.5 - arc * scale
	var wall := Color(Style.METAL.darkened(0.3 + 0.3 * storm).lerp(haze, 0.5), a)
	var shade := Color(Style.SCRAP_DARK.lerp(haze, 0.5), a)
	var red := Color(Style.TOWER.lerp(haze, 0.5), a)
	# Montagehalle
	flight.draw_rect(Rect2(x - 262, base - 74, 84, 75), wall)
	flight.draw_rect(Rect2(x - 178, base - 46, 40, 47), wall.darkened(0.08))
	flight.draw_rect(Rect2(x - 246, base - 62, 24, 63), shade)
	flight.draw_rect(Rect2(x - 262, base - 78, 84, 5), red)
	for k in 4:
		flight.draw_rect(Rect2(x - 172 + k * 9.0, base - 34, 5, 6), shade)
	# Kugeltanks
	for k in 2:
		var at := Vector2(x + 128 + k * 36.0, base - 19)
		for side in [-9.0, 7.0]:
			flight.draw_rect(Rect2(at.x + side, at.y, 2, 20), shade)
		flight.draw_circle(at, 14.0, wall)
		flight.draw_rect(Rect2(at.x - 13.0, at.y - 1.5, 26, 3), red)
	# Wasserturm und Lichtmasten
	flight.draw_rect(Rect2(x + 226, base - 50, 3, 51), shade)
	flight.draw_rect(Rect2(x + 243, base - 50, 3, 51), shade)
	flight.draw_rect(Rect2(x + 219, base - 72, 34, 24), wall)
	flight.draw_rect(Rect2(x + 219, base - 62, 34, 4), red)
	for mast in [-112.0, 96.0]:
		flight.draw_rect(Rect2(x + mast, base - 58, 2, 59), shade)
		flight.draw_rect(Rect2(x + mast - 5, base - 62, 12, 4), wall.lightened(0.3))


## So viel wächst hier, 0 = Wüste oder Eis.
func _green(a: float) -> float:
	var col: Color = Tex.biome(a)
	return clampf((col.g - maxf(col.r, col.b)) * 9.0, 0.0, 1.0)


func _fir(foot: Vector2, tall: float, col: Color) -> void:
	flight.draw_colored_polygon(PackedVector2Array([foot + Vector2(-tall * 0.24, 0), foot + Vector2(-tall * 0.1, -tall * 0.45), foot + Vector2(-tall * 0.17, -tall * 0.45), foot + Vector2(0, -tall), foot + Vector2(tall * 0.17, -tall * 0.45), foot + Vector2(tall * 0.1, -tall * 0.45), foot + Vector2(tall * 0.24, 0)]), col)


func _cloud_color(deep: float) -> Color:
	return Color.WHITE.lerp(haze, deep).lerp(Style.STORM_HIGH.lightened(0.12), storm * 0.85)


## Ferne Wolken über dem Horizont, schon an der Rampe zu sehen.
func _draw_sky_clouds() -> void:
	var scale := 0.045
	var a := (1.0 - smoothstep(2500.0, 6000.0, alt)) * _calm(scale)
	if a <= 0.01:
		return
	var count := roundi(TAU * radius * scale / 118.0)
	var step := TAU * radius * scale / count
	var at := arc * scale / step
	for i in range(floori(at - w * 0.5 / step) - 2, ceili(at + w * 0.5 / step) + 3):
		var r := absi(hash(Vector2i(posmod(i, count), 63)))
		var wide := 110.0 + (r >> 8) % 90
		var x := w * 0.5 + (i - at) * step + r % 60
		var y := line - 96.0 - (r >> 16) % 250 + alt * scale
		flight.draw_texture_rect_region(Tex.sheet(), Rect2(x - wide * 0.5, y - wide * 0.2, wide, wide * 0.4), Tex.CLOUDS[r % 4], Color(_cloud_color(0.35), a * lerpf(0.55, 0.9, storm)))


## Wolken in zwei Tiefen, durch die man hindurchfliegt.
func _draw_clouds(c: Vector2, s: float) -> void:
	if alt > 14000.0:
		return
	var main_scale := clampf(s * 0.12, 0.35, 3.0)
	for layer in 2:
		var scale := maxf(main_scale * 0.45, 0.3) if layer == 0 else main_scale
		var calm := _calm(scale)
		if calm <= 0.01:
			continue
		var count := roundi(TAU * radius / 300.0)
		var step := TAU * radius / count
		var half := w / scale * 0.5 + 120.0
		var half_h := h / scale * 0.5 + 120.0
		for cx in range(floori((arc - half) / step) - 1, ceili((arc + half) / step) + 1):
			for cy in range(maxi(2, floori((alt - half_h) / 220.0) - 1), mini(50, ceili((alt + half_h) / 220.0) + 1)):
				var r := absi(hash(Vector3i(posmod(cx, count), cy, layer)))
				if r % 4 > 1:
					continue
				var high := cy * 220.0 + (r >> 8) % 120
				var pos := c + Vector2(cx * step + r % 200 - arc, alt - high) * scale
				var wide := (90.0 + (r >> 16) % 110) * scale
				var a: float = calm * (1.0 - smoothstep(6000.0, 11000.0, high)) * [0.4, 0.62][layer]
				flight.draw_texture_rect_region(Tex.sheet(), Rect2(pos - Vector2(wide * 0.5, wide * 0.2), Vector2(wide, wide * 0.4)), Tex.CLOUDS[(r >> 3) % 4], Color(_cloud_color(0.3 if layer == 0 else 0.0), lerpf(a, minf(a * 1.4, 0.9), storm)))


## Regen am Sturmtag, vor der Landschaft und hinter der Rakete.
func draw_rain() -> void:
	var a := storm * (1.0 - smoothstep(6000.0, 9000.0, alt))
	if not place["biome"] or a <= 0.01:
		return
	var pts := PackedVector2Array()
	# kurz, dicht und immer gleich schräg, anders als die langen Tempostreifen in Flugrichtung
	for k in 130:
		var r := absi(hash(k * 97 + 5))
		var deep := 0.6 + (r >> 20) % 5 * 0.1
		var y := fposmod((r >> 8) % 900 + rain * 900.0 * deep, h + 60.0) - 30.0
		var x := fposmod(r % 1000 - y * 0.34, w + 40.0) - 20.0
		pts.append(Vector2(x, y))
		pts.append(Vector2(x - 5.4 * deep, y + 16.0 * deep))
	flight.draw_multiline(pts, Color(Style.RAIN, 0.42 * a), 1.5)


## Kleine Erde am Mondhimmel. Auf der Rückseite des Mondes ist sie nicht zu sehen.
func _draw_earth(ship: Ship, up: float) -> void:
	var m := Ship.moon_state(ship.now())
	var d := angle_difference(atan2(-m[1], -m[0]), up)
	var a := 1.0 - smoothstep(2.3, 2.9, absf(d))
	if a <= 0.0:
		return
	var pos := Vector2(w * 0.5 + 215.0 * sin(d * 0.5 + 0.55), h * 0.62 - 260.0 * cos(d * 0.5))
	var r := 21.0
	flight.draw_texture_rect_region(Tex.sheet(), Rect2(pos - Vector2.ONE * r * 1.7, Vector2.ONE * r * 3.4), Tex.DOT, Color(Style.AIR_GLOW, a * 0.4))
	disc(pos, r, Tex.earth(), Color(1, 1, 1, a))


## Himmelskörper mit Bild. Stark vergrößert wird nur der sichtbare Teil gezeichnet.
func disc(pos: Vector2, r: float, tex: Texture2D, col := Color.WHITE) -> void:
	var size: Vector2 = flight.size
	var to_view := size / 2.0 - pos
	var reach := size.length()
	if to_view.length() > r + reach:
		return
	var pts := PackedVector2Array()
	if r <= 4000.0:
		for k in 128:
			pts.append(pos + Vector2.from_angle(TAU * k / 128.0) * r)
	elif to_view.length() < r - reach:
		pts = PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)])
	else:
		var a := to_view.angle()
		var span := minf(reach * 1.5 / r, PI)
		for k in range(-24, 25):
			pts.append(pos + Vector2.from_angle(a + span * k / 24.0) * r)
		var inward := -Vector2.from_angle(a) * reach * 2.0
		pts.append(pts[-1] + inward)
		pts.append(pts[0] + inward)
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append((p - pos) / (2.0 * r) + Vector2(0.5, 0.5))
	flight.draw_colored_polygon(pts, col, uvs, tex)


## Boden unter der Rakete. Die Oberkante ist genau die Linie, auf der man landet.
func draw_ground(ship: Ship, c: Vector2, camr: float, top: float, s: float) -> void:
	relief = flight.scenes.filter(func(sc) -> bool: return sc.rough(ship))
	flown = ship
	if top >= h + 40.0 and relief.is_empty():
		return
	var ground: Color = Tex.biome(turn).darkened(0.35 * storm) if place["biome"] else _dim(place["ground"])
	var half := w / s * 0.5
	var xs := []
	var rows := [[], [], [], []]
	var spread := minf(half * 1.15 / radius, 1.2)
	for k in range(-20, 21):
		var d := spread * k / 20.0
		var y := c.y + (camr - radius * cos(d)) * s
		xs.append(c.x + radius * sin(d) * s)
		rows[0].append(y)
		rows[1].append(y + 3.0)
		rows[2].append(y + 90.0)
		rows[3].append(maxf(h, y + 90.0) + 300.0)
	var tones := [ground.lightened(0.28), ground.lightened(0.04), ground.darkened(0.14), ground.darkened(0.4)]
	if relief.is_empty():
		_grid(xs, rows, tones)
	else:
		_draw_rough(c, camr, s, tones)
	if place["craters"]:
		for tier in 5:
			_draw_craters(14.0 * pow(4.5, tier), top, s, tier)
	else:
		for tier in 4:
			_draw_patches(18.0 * pow(5.0, tier), top, s, tier, ground)
		_draw_trees(top, s)
		_draw_pad(top, s)


## Höhe und Helligkeit des Bodens, off Meter rechts vom Schiff, aus den Orten, die hier Gelände haben.
func _rise(off: float) -> float:
	return relief.reduce(func(sum: float, sc) -> float: return sum + sc.height(flown, off), 0.0)


func _light(off: float) -> float:
	return relief.reduce(func(dim: float, sc) -> float: return dim * sc.light(flown, off), 1.0)


## Boden mit Hügeln und Gruben: alle vier Pixel eine Stelle, jede so hell, wie der Ort sagt.
func _draw_rough(c: Vector2, camr: float, s: float, tones: Array) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in ceili(w / 4.0) + 1:
		var x := i * 4.0
		var off := (x - c.x) / s
		var y := c.y + (camr - (radius + _rise(off)) * cos(clampf(off / radius, -1.2, 1.2))) * s
		var lit := _light(off)
		for k in 4:
			pts.append(Vector2(x, [y, y + 3.0, y + 90.0, maxf(h, y + 90.0) + 300.0][k]))
			cols.append(Color((tones[k] as Color).darkened(1.0 - lit), 1.0))
			if i > 0 and k > 0:
				var n := i * 4 + k
				idx.append_array([n - 5, n - 4, n, n - 5, n, n - 1])
	RenderingServer.canvas_item_add_triangle_array(flight.get_canvas_item(), idx, pts, cols)


func _cells(size: float) -> Array:
	var count := maxi(4, roundi(TAU * radius / size))
	return [count, TAU * radius / count]


## Krater am Landeboden in fünf Größen. Welche man sieht, zeigt beim Anflug die Höhe an.
func _draw_craters(size: float, top: float, s: float, tier: int) -> void:
	var a := smoothstep(26.0, 70.0, size * s) * (1.0 - smoothstep(380.0, 750.0, size * s)) * _calm(s)
	if a <= 0.01:
		return
	var grid := _cells(size)
	var at: float = arc / grid[1]
	var reach: float = w * 0.5 / (grid[1] * s) + 1.0
	for i in range(floori(at - reach), ceili(at + reach) + 1):
		var r := absi(hash(Vector2i(posmod(i, grid[0]), 200 + tier)))
		var wide: float = grid[1] * s * (0.3 + 0.45 * (r % 100) / 100.0)
		var tall := wide * 0.24
		var x: float = w * 0.5 + (i + 0.6 * ((r >> 8) % 100) / 100.0 - at) * grid[1] * s
		var y := top + tall * 0.62 + 3.0 + ((r >> 16) % 100) / 100.0 * minf(grid[1] * s * 0.5, 110.0)
		var lit := 1.0
		if not relief.is_empty():
			var off := (x - w * 0.5) / s
			y -= _rise(off) * s
			lit = _light(off)
			# An Kanten und steilen Hängen hinge ein Krater in der Luft
			if absf(_rise(off - wide * 0.5 / s) - _rise(off + wide * 0.5 / s)) * s > tall:
				continue
		flight.draw_texture_rect_region(Tex.sheet(), Rect2(x - wide * 0.5, y - tall * 0.5, wide, tall), Tex.CRATER, Color(_dim(Color.WHITE), a * lit))


func _draw_patches(size: float, top: float, s: float, tier: int, ground: Color) -> void:
	var a := smoothstep(26.0, 70.0, size * s) * (1.0 - smoothstep(1200.0, 3000.0, size * s)) * _calm(s) * 0.5
	if a <= 0.01:
		return
	var grid := _cells(size)
	var at: float = arc / grid[1]
	var reach: float = w * 0.5 / (grid[1] * s) + 1.0
	for i in range(floori(at - reach), ceili(at + reach) + 1):
		var r := absi(hash(Vector2i(posmod(i, grid[0]), 300 + tier)))
		var wide: float = grid[1] * s * (0.5 + 0.6 * (r % 100) / 100.0)
		var tall := wide * 0.16
		var x: float = w * 0.5 + (i + 0.6 * ((r >> 8) % 100) / 100.0 - at) * grid[1] * s
		var y := top + tall * 0.5 + 4.0 + ((r >> 16) % 100) / 100.0 * minf(grid[1] * s * 0.6, 120.0)
		flight.draw_texture_rect_region(Tex.sheet(), Rect2(x - wide * 0.5, y - tall * 0.5, wide, tall), Tex.DOT, Color(ground.darkened(0.35) if r % 3 > 0 else ground.lightened(0.18), a))


## Bäume auf der Bodenlinie. Weit weg bleibt jeder vierte stehen, die übrigen blenden aus.
func _draw_trees(top: float, s: float) -> void:
	var a := smoothstep(0.5, 1.0, s) * _calm(s)
	if a <= 0.01:
		return
	var more := smoothstep(2.0, 4.0, s)
	var stride := 1 if more > 0.0 else 4
	var reach := w * 0.5 / s + 30.0
	for i in range(floori((arc - reach) / 25.0 / stride), ceili((arc + reach) / 25.0 / stride) + 1):
		var cell := i * stride
		var r := absi(hash(cell * 31))
		if absi(cell) <= 1 or r % 3 == 0 or ((r >> 12) % 100) / 100.0 > _green(cell * 25.0 / radius):
			continue
		var shown := a if posmod(cell, 4) == 0 else a * more
		var x := w * 0.5 + (cell * 25.0 + r % 18 - arc) * s
		var tall := (4.0 + (r >> 6) % 5) * s
		flight.draw_rect(Rect2(x - 0.25 * s, top - tall * 0.3, 0.5 * s, tall * 0.3 + 1.0), Color(Style.SHADE_WOOD, shown))
		var col := Style.FOREST.darkened(0.12 + 0.3 * storm)
		if (r >> 9) % 3 == 0:
			for k in 3:
				flight.draw_circle(Vector2(x + (k - 1) * tall * 0.17, top - tall * (0.5 if k != 1 else 0.68)), tall * 0.23, Color(col.lightened(0.06 * k), shown))
		else:
			_fir(Vector2(x, top - tall * 0.2), tall * 0.8, Color(col, shown))


## Startrampe und Turm in den Farben der Werkstatt.
func _draw_pad(top: float, s: float) -> void:
	var x := w * 0.5 - arc * s
	if absf(x - w * 0.5) > w * 0.5 + 12.0 * s or s < 0.3:
		return
	flight.draw_rect(Rect2(x - 7.0 * s, top, 14.0 * s, 1.0 * s), Style.PAD)
	flight.draw_rect(Rect2(x - 7.0 * s, top, 14.0 * s, 0.16 * s), Style.PAD.lightened(0.3))
	flight.draw_rect(Rect2(x - 7.0 * s, top + 0.75 * s, 14.0 * s, 0.25 * s), Style.PAD.darkened(0.35))
	flight.draw_rect(Rect2(x - 1.1 * s, top + 0.16 * s, 2.2 * s, 0.84 * s), Style.PAD.darkened(0.62))
	for side in [-6.8, 1.6]:
		for k in 5:
			flight.draw_rect(Rect2(x + (side + k * 1.1) * s, top + 0.35 * s, 0.55 * s, 0.2 * s), Color(Style.GOLD, 0.55))
	# Turm mit Bühnen
	for leg in [-5.0, -4.0]:
		flight.draw_rect(Rect2(x + leg * s, top - 14.0 * s, 0.35 * s, 14.0 * s), Style.TOWER)
	for k in 7:
		flight.draw_line(Vector2(x - 4.9 * s, top - k * 2.0 * s), Vector2(x - 3.8 * s, top - (k + 1) * 2.0 * s), Style.TOWER_DARK, maxf(0.15 * s, 1.0))
	for k in range(1, 4):
		flight.draw_rect(Rect2(x - 5.3 * s, top - k * 4.0 * s, 2.0 * s, 0.2 * s), Style.TOWER_DARK)
	flight.draw_rect(Rect2(x - 4.4 * s, top - 15.6 * s, 0.12 * s, 1.7 * s), Style.TOWER_DARK)


## Schatten der Rakete auf dem Boden: je tiefer man ist, desto kleiner und dunkler.
func draw_shadow(ship: Ship, x: float, top: float, wide: float) -> void:
	if top > h or alt > 600.0:
		return
	var near_by := 1.0 - smoothstep(0.0, 500.0, alt)
	var size := wide * lerpf(2.6, 1.15, near_by) + 10.0
	var tall := clampf(size * 0.18, 4.0, 14.0)
	flight.draw_texture_rect_region(Tex.sheet(), Rect2(x - size, top - 1.0, size * 2.0, tall), Tex.DOT, Color(0, 0, 0, lerpf(0.25, 0.75, near_by)))


## Glühende Spur beim Wiedereintritt, liegt hinter der Rakete. long und wide = halbe Maße der Rakete längs und quer zum Flug.
func draw_heat(ship: Ship, c: Vector2, a: float, long: float, wide: float) -> void:
	var k := heat_of(ship)
	if k <= 0.01:
		return
	var level := heat_level(ship.heat)
	var danger := smoothstep(0.95, 1.12, ship.heat)
	if danger > 0.0:
		# über 100 %: roter Schein, der langsam pulst
		var pulse := 0.8 + 0.2 * sin(glow_time * TAU * 1.2)
		_plume(c, a, long, wide * 1.5 + 8.0, k * level * 1.1, k * danger * 0.75 * pulse, 0.0, Style.HEAT_DANGER)
	_plume(c, a, long, wide, k * level, minf(k * level, 1.0), level, Style.FLAME)


## So stark wirkt die Glut bei dieser angezeigten Hitze: bis 50 % zart, ab 80 % kräftig.
func heat_level(heat: float) -> float:
	const KEYS := [[0.0, 0.26], [0.5, 0.4], [0.8, 0.9], [1.0, 1.2], [1.25, 1.6]]
	for i in range(1, KEYS.size()):
		if heat < KEYS[i][0]:
			return lerpf(KEYS[i - 1][1], KEYS[i][1], (heat - KEYS[i - 1][0]) / (KEYS[i][0] - KEYS[i - 1][0]))
	return KEYS[-1][1]


## Eine Fahne: size = Länge, power = Deckkraft, white = Anteil des weißglühenden Kerns.
func _plume(c: Vector2, a: float, long: float, wide: float, size: float, power: float, white: float, tint: Color) -> void:
	var dir := Vector2.from_angle(a)
	var side := dir.orthogonal()
	var front := long + wide * 0.7 + 6.0
	var tail := (long + wide) * (1.0 + 3.6 * size) + 16.0
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in 19:
		var u := pow(i / 18.0, 1.5)
		var wave := 1.0 + 0.05 * sin(glow_time * 7.0 - u * 11.0) + 0.03 * sin(glow_time * 12.0 + u * 19.0)
		var broad := (wide * (1.35 + 0.45 * size) + 5.0 + 7.0 * size) * sqrt(clampf(u * 7.0, 0.0, 1.0)) * (1.0 - 0.62 * u) * wave
		var at := c + dir * (front - u * (front + tail))
		var col := (tint.lerp(Style.HEAT_HOT, minf(white, 1.0))).lerp(tint, smoothstep(0.0, 0.12 + 0.3 * white, u)).lerp(Style.HEAT_COOL, smoothstep(0.25, 0.8, u))
		var strong := power * pow(1.0 - u, 1.3) * smoothstep(0.0, 0.03, u + 0.012)
		for j in 5:
			pts.append(at + side * broad * (j - 2) * 0.5)
			cols.append(Color(col, strong * [0.0, 0.5, 0.85, 0.5, 0.0][j]))
			if i > 0 and j > 0:
				var n := i * 5 + j
				idx.append_array([n - 6, n - 5, n, n - 6, n, n - 1])
	RenderingServer.canvas_item_add_triangle_array(flight.get_canvas_item(), idx, pts, cols)


## Heller Bogen vor der Rakete, nur schmal, damit sie erkennbar bleibt.
func draw_bow(ship: Ship, c: Vector2, a: float, long: float, wide: float) -> void:
	var k := heat_of(ship)
	if k <= 0.02:
		return
	k *= minf(heat_level(ship.heat), 1.35)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var dir := Vector2.from_angle(a)
	var side := dir.orthogonal()
	for i in 17:
		var t := i / 8.0 - 1.0
		for j in 3:
			var grow := [0.0, 0.45, 1.0][j] as float
			pts.append(c + dir * ((long + 3.0 + grow * (5.0 + wide * 0.35)) - t * t * (wide * 0.7 + 4.0)) + side * t * (wide * (1.15 + grow * 0.3) + 5.0))
			cols.append(Color(Style.HEAT_HOT, [0.0, 0.55, 0.0][j] * k * (1.0 - t * t)))
			if i > 0 and j > 0:
				var n := i * 3 + j
				idx.append_array([n - 4, n - 3, n, n - 4, n, n - 1])
	RenderingServer.canvas_item_add_triangle_array(flight.get_canvas_item(), idx, pts, cols)


func heat_of(ship: Ship) -> float:
	if not Bodies.has_air(ship.body) or ship.air() <= 0.0:
		return 0.0
	return pow(clampf(Ship.heating(ship.speed(), ship.air(), false, ship.vertical_speed() > 0.0, ship.body) * 9.0, 0.0, 1.0), 0.75)
