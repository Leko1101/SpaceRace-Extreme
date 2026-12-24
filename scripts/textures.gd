extends RefCounted
## Weiche Bilder für die Welt: Wolken, Krater, Lichtpunkt, Erde und Mond. Alles wird beim Start im Hintergrund
## gerechnet und danach von beiden Spielern benutzt, es gibt keine Bilddateien.

const Style = preload("res://scripts/style.gd")

# Bildteile im gemeinsamen Bogen
const CLOUDS: Array[Rect2] = [Rect2(2, 2, 188, 76), Rect2(194, 2, 188, 76), Rect2(2, 82, 188, 76), Rect2(194, 82, 188, 76)]
const CRATER := Rect2(386, 2, 124, 60)
const DOT := Rect2(388, 68, 56, 56)
const PUFF := Rect2(449, 67, 60, 60)  # Rauchwolke, oben heller

static var _task := -1
static var _images: Array[Image] = []
static var _textures: Array[ImageTexture] = []


## Startet das Rechnen. Darf mehrmals aufgerufen werden.
static func warm() -> void:
	if _task < 0 and _textures.is_empty():
		_task = WorkerThreadPool.add_task(_build)


static func _get_texture(i: int) -> ImageTexture:
	if _textures.is_empty():
		warm()
		WorkerThreadPool.wait_for_task_completion(_task)
		for img in _images:
			_textures.append(ImageTexture.create_from_image(img))
		_images.clear()
	return _textures[i]


## Fertig gerechnet? Das Titelbild wartet nicht darauf, es blendet Mond und Sterne danach ein.
static func ready() -> bool:
	warm()
	return not _textures.is_empty() or WorkerThreadPool.is_task_completed(_task)


static func sheet() -> ImageTexture:
	return _get_texture(0)


static func earth() -> ImageTexture:
	return _get_texture(1)


static func moon() -> ImageTexture:
	return _get_texture(2)


static func _build() -> void:
	_images = [_sheet_image(), _earth_image(320), _moon_image(224)]
	for img in _images:
		img.generate_mipmaps()


## Farbe des Bodens an dieser Stelle der Erde, a = Winkel ab der Rampe im Uhrzeigersinn.
## Karte und Flug benutzen dieselbe Funktion. Der ganze Rand ist Land, denn dort landet man.
static func biome(a: float) -> Color:
	a = wrapf(a, -PI, PI)
	var keys: Array = EAST if a >= 0.0 else WEST
	a = absf(a)
	for i in range(1, keys.size()):
		if a <= keys[i][0]:
			return (keys[i - 1][1] as Color).lerp(keys[i][1], smoothstep(keys[i - 1][0], keys[i][0], a))
	return keys[-1][1]


const EAST := [[0.0, Style.GRASS], [0.3, Style.GRASS], [0.65, Style.FOREST], [1.1, Style.STEPPE], [1.6, Style.DESERT], [2.1, Style.STEPPE], [2.6, Style.TUNDRA], [3.1, Style.SNOW]]
const WEST := [[0.0, Style.GRASS], [0.3, Style.GRASS], [0.9, Style.STEPPE], [1.5, Style.FOREST], [2.1, Style.TUNDRA], [2.7, Style.SNOW], [3.1, Style.SNOW]]


static func _noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.frequency = frequency
	n.fractal_octaves = 4
	return n


## Erde von oben auf die Bahnebene gesehen: in der Mitte Eis, darum Meer, Kontinente bis zum Rand.
static func _earth_image(n: int) -> Image:
	var data := PackedByteArray()
	data.resize(n * n * 4)
	var coast := _noise(11, 1.3)
	var cover := _noise(4, 2.2)
	var i := 0
	for py in n:
		for px in n:
			var x := (px + 0.5) / n * 2.0 - 1.0
			var y := 1.0 - (py + 0.5) / n * 2.0
			var r := sqrt(x * x + y * y)
			var c := Style.SEA
			if r < 1.04:
				var v := coast.get_noise_2d(x, y)
				# Land: am Rand immer, nach innen je nach Muster
				var land := v * 1.7 + smoothstep(0.72, 0.95, r) * 1.2 - 0.12
				c = Style.SEA_DEEP.lerp(Style.SEA, smoothstep(-0.5, -0.05, land))
				# nur der Rand folgt genau dem Boden im Flug, innen mischen sich die Farben
				var inner := smoothstep(0.92, 0.55, r)
				var ground := biome(PI / 2.0 - atan2(y, x) + v * 3.0 * inner)
				ground = ground.lerp(Style.FOREST.lerp(Style.STEPPE, smoothstep(-0.25, 0.25, cover.get_noise_2d(y * 0.7, x * 0.7))), inner * 0.8).darkened(0.12 + 0.2 * clampf(-v, 0.0, 1.0))
				c = c.lerp(ground, smoothstep(-0.03, 0.03, land))
				c = c.lerp(Style.SNOW, smoothstep(0.24, 0.19, r + v * 0.16))
				c = c.lerp(Color(0.85, 0.9, 0.95), 0.5 * smoothstep(0.12, 0.42, cover.get_noise_2d(x + 0.25 * y, y * 1.5)) * smoothstep(0.99, 0.9, r))
			data[i] = int(c.r * 255.0)
			data[i + 1] = int(c.g * 255.0)
			data[i + 2] = int(c.b * 255.0)
			data[i + 3] = 255
			i += 4
	return Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, data)


static func _moon_image(n: int) -> Image:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var seas := _noise(23, 0.9)
	var fine := _noise(5, 5.0)
	for py in n:
		for px in n:
			var x := (px + 0.5) / n * 2.0 - 1.0
			var y := (py + 0.5) / n * 2.0 - 1.0
			var c := Style.MOON.lerp(Style.MARE, 0.75 * smoothstep(0.02, 0.22, seas.get_noise_2d(x, y)) * smoothstep(1.0, 0.8, x * x + y * y))
			img.set_pixel(px, py, c.lightened(0.06).darkened(0.12 * clampf(0.5 + fine.get_noise_2d(x, y), 0.0, 1.0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for k in 46:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.92
		var r := lerpf(0.018, 0.12, pow(rng.randf(), 3.0)) * n * 0.5
		var at := Vector2(cos(a), sin(a)) * d * n * 0.5 + Vector2(n, n) * 0.5
		for py in range(maxi(0, int(at.y - r * 1.3)), mini(n, int(at.y + r * 1.3) + 1)):
			for px in range(maxi(0, int(at.x - r * 1.3)), mini(n, int(at.x + r * 1.3) + 1)):
				var tone := _crater_tone((px + 0.5 - at.x) / r, (py + 0.5 - at.y) / r)
				img.set_pixel(px, py, img.get_pixel(px, py).lerp(Color.WHITE if tone > 0.0 else Color.BLACK, absf(tone)))
	return img


## Hell und Dunkel in einem Krater mit Licht von links oben: über 0 heller, unter 0 dunkler.
static func _crater_tone(x: float, y: float) -> float:
	var r := sqrt(x * x + y * y)
	if r >= 1.25:
		return 0.0
	var side := (x * 0.8 + y * 0.6) / maxf(r, 0.001)
	var rim := 0.22 * minf(1.0, (1.25 - r) / 0.25) * (0.4 - side * 0.6)
	var bowl := lerpf(-0.13, side * (0.4 if side < 0.0 else 0.3) - 0.02, smoothstep(0.45, 0.92, r))
	# weicher Übergang an der Kante, sonst sieht man bei großen Kratern Stufen
	return lerpf(bowl, rim, smoothstep(0.88, 1.06, r))


static func _sheet_image() -> Image:
	var img := Image.create(512, 160, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var edge := _noise(9, 0.05)
	for rect in CLOUDS:
		var w := int(rect.size.x)
		var h := int(rect.size.y)
		var puffs: Array[Vector3] = []
		for k in 9:
			var t := (k + 0.5) / 9.0 * 2.0 - 1.0
			var pr := h * lerpf(0.2, 0.42, (1.0 - t * t) * rng.randf_range(0.6, 1.0))
			puffs.append(Vector3(w * (0.5 + t * 0.36), h * 0.72 - pr * rng.randf_range(0.4, 0.75), pr))
		for py in h:
			for px in w:
				var v := 0.0
				for p in puffs:
					var dx := px - p.x
					var dy := py - p.y
					var q := 1.0 - (dx * dx + dy * dy) / (p.z * p.z)
					if q > 0.0:
						v += q
				if v <= 0.0:
					continue
				v += edge.get_noise_2d(px + rect.position.x, py + rect.position.y) * 0.5
				var a := smoothstep(0.02, 0.75, v) * smoothstep(h * 0.92, h * 0.6, float(py))
				var light := lerpf(1.0, 0.74, smoothstep(h * 0.25, h * 0.85, float(py)))
				img.set_pixel(int(rect.position.x) + px, int(rect.position.y) + py, Color(light, light, light, a))
	for py in int(CRATER.size.y):
		for px in int(CRATER.size.x):
			var tone := _crater_tone((px + 0.5 - CRATER.size.x * 0.5) / (CRATER.size.x * 0.39), (py + 0.5 - CRATER.size.y * 0.5) / (CRATER.size.y * 0.39))
			img.set_pixel(int(CRATER.position.x) + px, int(CRATER.position.y) + py, Color(1, 1, 1, tone) if tone > 0.0 else Color(0, 0, 0, -tone * 1.3))
	for py in int(DOT.size.y):
		for px in int(DOT.size.x):
			var d := Vector2(px + 0.5, py + 0.5).distance_to(DOT.size * 0.5) / (DOT.size.x * 0.5)
			img.set_pixel(int(DOT.position.x) + px, int(DOT.position.y) + py, Color(1, 1, 1, pow(clampf(1.0 - d, 0.0, 1.0), 1.4)))
	var lumps := _noise(17, 0.045)
	lumps.fractal_octaves = 2
	for py in int(PUFF.size.y):
		for px in int(PUFF.size.x):
			var d := Vector2(px + 0.5, py + 0.5).distance_to(PUFF.size * 0.5) / (PUFF.size.x * 0.5)
			var v := 1.0 - d + lumps.get_noise_2d(px, py) * 0.6
			var light := lerpf(1.0, 0.78, smoothstep(0.25, 0.85, py / PUFF.size.y))
			img.set_pixel(int(PUFF.position.x) + px, int(PUFF.position.y) + py, Color(light, light, light, smoothstep(0.05, 0.75, v) * smoothstep(1.0, 0.8, d)))
	return img
