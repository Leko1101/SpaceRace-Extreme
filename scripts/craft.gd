extends RefCounted
## Zeichnet Station, Wrack und Notruf-Schiff. Maße in Metern um die Mitte, y nach unten. Rein optisch, Andocken rechnet ship.gd.

const Style = preload("res://scripts/style.gd")

const HULL := Color("d3d8e1")
const SHADE := Color("9aa3b3")
const DARK := Color("3c4454")
const CELL := Color("2f5fae")
const CELL_DARK := Color("1f417c")
const FOIL := Color("b8923e")
const GLASS := Color("bfe3ff")
const LAMP := Color("ffdf9a")

static func draw(ci: CanvasItem, id: String, pos: Vector2, k: float, modules: int, main: Color) -> void:
	ci.draw_set_transform(pos, 0.0, Vector2(k, k))
	match id:
		"station": _station(ci, modules, main)
		"notruf": _rescue(ci, k)
		"satellit": _satellite(ci, main)
		_: _wreck(ci)
	ci.draw_set_transform(Vector2.ZERO)


## Liegender Druckkörper: oben hell, unten schattig, Ringe an den Enden.
static func _hull(ci: CanvasItem, r: Rect2, col := HULL) -> void:
	ci.draw_rect(r, col)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.22)), col.lightened(0.35))
	ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.7), Vector2(r.size.x, r.size.y * 0.3)), col.darkened(0.28))
	for x in [r.position.x, r.end.x - 0.22]:
		ci.draw_rect(Rect2(x, r.position.y - 0.1, 0.22, r.size.y + 0.2), SHADE.darkened(0.3))


static func _panel(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_rect(r, CELL)
	for i in range(1, 4):
		ci.draw_rect(Rect2(r.position.x + r.size.x * i / 4.0 - 0.06, r.position.y, 0.12, r.size.y), CELL_DARK)
	for i in range(1, 6):
		ci.draw_rect(Rect2(r.position.x, r.position.y + r.size.y * i / 6.0 - 0.05, r.size.x, 0.1), CELL_DARK)
	ci.draw_rect(r, SHADE, false, 0.18)
	ci.draw_colored_polygon(PackedVector2Array([r.position + Vector2(0.4, 0), r.position + Vector2(2.2, 0), r.position + Vector2(0.4, 3.4)]), Color(1, 1, 1, 0.16))


## Satellit des Teams: goldener Kasten, zwei Sonnensegel, Schüssel. Der Streifen zeigt, wer ihn ausgesetzt hat.
static func _satellite(ci: CanvasItem, main: Color) -> void:
	ci.draw_rect(Rect2(-3.4, -0.08, 6.8, 0.16), DARK)
	for x in [-3.4, 1.2]:
		ci.draw_rect(Rect2(x, -0.6, 2.2, 1.2), CELL)
		for i in range(1, 4):
			ci.draw_rect(Rect2(x + i * 0.55 - 0.03, -0.6, 0.06, 1.2), CELL_DARK)
		ci.draw_rect(Rect2(x, -0.6, 2.2, 1.2), SHADE, false, 0.08)
	ci.draw_rect(Rect2(-0.7, -0.8, 1.4, 1.6), FOIL)
	ci.draw_rect(Rect2(-0.7, -0.8, 0.45, 1.6), FOIL.lightened(0.35))
	ci.draw_rect(Rect2(-0.7, 0.2, 1.4, 0.3), main)
	ci.draw_line(Vector2(0, 0.8), Vector2(0, 1.15), DARK, 0.12)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.7, 1.15), Vector2(0.7, 1.15), Vector2(0.3, 1.5), Vector2(-0.3, 1.5)]), HULL)


static func _station(ci: CanvasItem, modules: int, main: Color) -> void:
	# Träger und Sonnensegel
	ci.draw_rect(Rect2(-17, -0.35, 34, 0.7), DARK)
	for i in 16:
		ci.draw_line(Vector2(-10.4 + i * 1.3, -0.35), Vector2(-9.75 + i * 1.3, 0.35), SHADE, 0.12)
	for x in [-17.0, 10.0]:
		_panel(ci, Rect2(x, -4.5, 7, 4.0))
		_panel(ci, Rect2(x, 0.5, 7, 4.0))
	# Hauptmodul mit Fenstern
	_hull(ci, Rect2(-9, -1.6, 18, 3.2))
	for i in 5:
		ci.draw_rect(Rect2(-7.8 + i * 1.1, -0.5, 0.6, 0.6), GLASS)
		ci.draw_rect(Rect2(3.0 + i * 1.1, -0.5, 0.6, 0.6), GLASS)
	# Quermodul mit Andockstellen oben und unten
	ci.draw_rect(Rect2(-2.2, -4.9, 4.4, 9.8), HULL.darkened(0.12))
	ci.draw_rect(Rect2(-2.2, -4.9, 1.0, 9.8), HULL.lightened(0.3))
	ci.draw_rect(Rect2(1.2, -4.9, 1.0, 9.8), SHADE.darkened(0.12))
	for y in [-3.2, 3.0]:
		ci.draw_rect(Rect2(-2.2, y, 4.4, 0.25), DARK)
	ci.draw_circle(Vector2.ZERO, 1.25, DARK)
	ci.draw_circle(Vector2.ZERO, 0.95, GLASS.darkened(0.25))
	ci.draw_circle(Vector2(-0.3, -0.3), 0.3, Color.WHITE)
	for side in [-1.0, 1.0]:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-1.6, side * 4.9), Vector2(1.6, side * 4.9), Vector2(1.1, side * 5.6), Vector2(-1.1, side * 5.6)]), SHADE)
		ci.draw_rect(Rect2(-1.2, 5.6 if side > 0.0 else -6.0, 2.4, 0.4), DARK)
		for x in [-1.9, 1.9]:
			ci.draw_circle(Vector2(x, side * 5.1), 0.22, Style.GOOD)
	# gebaute Module, jedes mit eigener Form und dem Streifen des Spielers
	if modules > 0:   # Labor
		_hull(ci, Rect2(-8.0, 1.8, 4.5, 3.0))
		ci.draw_rect(Rect2(-6.2, 1.7, 0.9, 3.2), main)
		for x in [-7.2, -4.7]:
			ci.draw_circle(Vector2(x, 3.1), 0.42, GLASS)
	if modules > 1:   # Tankdepot
		for x in [4.6, 6.9]:
			ci.draw_circle(Vector2(x, 3.2), 1.35, FOIL)
			ci.draw_circle(Vector2(x - 0.35, 2.8), 0.55, FOIL.lightened(0.4))
		ci.draw_rect(Rect2(3.3, 2.95, 4.9, 0.55), main)
	if modules > 2:   # Hotel
		_hull(ci, Rect2(-8.0, -4.8, 4.5, 3.0))
		ci.draw_rect(Rect2(-8.0, -2.35, 4.5, 0.5), main)
		for i in 4:
			for j in 2:
				ci.draw_rect(Rect2(-7.4 + i * 0.95, -4.3 + j * 0.9, 0.55, 0.5), LAMP)
	if modules > 3:   # Sternwarte
		ci.draw_rect(Rect2(3.5, -3.0, 4.5, 1.2), HULL)
		ci.draw_rect(Rect2(3.5, -2.3, 4.5, 0.5), main)
		var dome := PackedVector2Array()
		for i in 13:
			dome.append(Vector2(5.75, -3.0) + Vector2.from_angle(PI + PI * i / 12.0) * 1.8)
		ci.draw_colored_polygon(dome, HULL.darkened(0.08))
		ci.draw_line(Vector2(5.75, -3.2), Vector2(6.9, -4.75), DARK, 0.6)


## Kegelförmige Kapsel mit Hitzeschild, Fenster und Notlicht.
static func _rescue(ci: CanvasItem, k: float) -> void:
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-1.2, 1.3), Vector2(1.2, 1.3), Vector2(0.6, -1.4), Vector2(-0.6, -1.4)]), HULL)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(0.35, 1.3), Vector2(1.2, 1.3), Vector2(0.6, -1.4), Vector2(0.2, -1.4)]), SHADE)
	ci.draw_rect(Rect2(-1.25, 1.2, 2.5, 0.4), Color("6b4a35"))
	ci.draw_line(Vector2(-0.98, 0.55), Vector2(0.98, 0.55), Style.TOWER, 0.22)
	ci.draw_circle(Vector2(-0.12, -0.25), 0.42, DARK)
	ci.draw_circle(Vector2(-0.12, -0.25), 0.3, LAMP)
	ci.draw_rect(Rect2(-0.4, -1.65, 0.8, 0.3), DARK)
	# offene Klappe und leerer Tankstutzen zeigen den Schaden
	ci.draw_line(Vector2(0.72, -0.7), Vector2(1.45, -1.1), SHADE, 0.16)
	ci.draw_line(Vector2(-0.9, 0.1), Vector2(-1.7, -0.5), SHADE, 0.1)
	ci.draw_circle(Vector2(-1.7, -0.5), 0.16, SHADE)
	var on := pow(0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU), 2.0)
	var r := maxf(0.7, 2.5 / k)
	ci.draw_circle(Vector2(0, -2.2), r * 0.55, Color("5a1d22").lerp(Style.BAD, on))
	ci.draw_circle(Vector2(0, -2.2), r * 1.6, Color(Style.BAD, 0.35 * on))


## Aufgerissenes Schiff: gezackte Bruchkante, offene Spanten, abgeknicktes Sonnensegel, Trümmer.
static func _wreck(ci: CanvasItem) -> void:
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-1.4, -1.5), Vector2(1.6, -1.5), Vector2(1.0, -0.8), Vector2(2.2, -0.3), Vector2(1.3, 0.3), Vector2(2.4, 0.8), Vector2(1.5, 1.5), Vector2(-1.4, 1.5)]), DARK.darkened(0.45))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-3, -1.5), Vector2(0.3, -1.5), Vector2(-0.2, -0.9), Vector2(0.6, -0.4), Vector2(-0.1, 0.2), Vector2(0.7, 0.7), Vector2(0.1, 1.5), Vector2(-3, 1.5)]), Style.SCRAP)
	ci.draw_rect(Rect2(-3, -1.5, 3.1, 0.55), Style.SCRAP.lightened(0.25))
	ci.draw_rect(Rect2(-3, 0.85, 3.0, 0.65), Style.SCRAP.darkened(0.3))
	for x in [0.75, 1.4]:
		ci.draw_line(Vector2(x, -1.4), Vector2(x + 0.15, 1.4), Style.SCRAP_DARK, 0.16)
	ci.draw_rect(Rect2(-2.1, -1.55, 0.25, 3.1), Style.SCRAP_DARK)
	ci.draw_circle(Vector2(-1.2, -0.1), 0.42, DARK.darkened(0.6))
	ci.draw_polyline(PackedVector2Array([Vector2(-1.2, -0.1), Vector2(-0.8, 0.35), Vector2(-0.9, 0.7)]), DARK.darkened(0.6), 0.1)
	# verbeulte Düse
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-3, -0.6), Vector2(-3, 0.7), Vector2(-4.3, 1.2), Vector2(-4.0, 0.2), Vector2(-4.5, -0.8)]), Style.SCRAP_DARK)
	# abgeknicktes Segel
	ci.draw_line(Vector2(2.2, -0.3), Vector2(4.2, -1.9), Style.SCRAP_DARK, 0.25)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(3.6, -1.9), Vector2(4.6, -0.8), Vector2(5.5, -1.9), Vector2(5.2, -2.2), Vector2(6.6, -3.1), Vector2(5.7, -4.0)]), CELL_DARK)
	ci.draw_line(Vector2(4.2, -1.3), Vector2(6.1, -3.6), Style.SCRAP_DARK, 0.12)
	ci.draw_line(Vector2(4.5, -2.5), Vector2(5.4, -1.8), Style.SCRAP_DARK, 0.12)
	# Kabel und Trümmer
	ci.draw_polyline(PackedVector2Array([Vector2(1.8, 0.9), Vector2(2.9, 1.5), Vector2(3.3, 2.4), Vector2(4.1, 2.3)]), Color("c0503c"), 0.12)
	for d in [[3.9, 0.7, 0.5, 0.4], [5.3, 1.2, 0.35, 2.0], [2.7, -2.7, 0.45, 1.1], [6.4, 0.1, 0.25, 0.2], [4.6, 3.3, 0.3, 0.9]]:
		var at := Vector2(d[0], d[1])
		ci.draw_colored_polygon(PackedVector2Array([at + Vector2.from_angle(d[3]) * d[2], at + Vector2.from_angle(d[3] + 2.0) * d[2] * 0.8, at + Vector2.from_angle(d[3] + 3.9) * d[2]]), Style.SCRAP)
