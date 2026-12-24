extends RefCounted
## Zeichnet Station, Wrack und Notruf-Schiff. Maße in Metern um die Mitte, y nach unten. Rein optisch, Andocken rechnet ship.gd.

const Style = preload("res://scripts/style.gd")
const Station = preload("res://scripts/projects/station.gd")

const HULL := Color("d3d8e1")
const SHADE := Color("9aa3b3")
const DARK := Color("3c4454")
const CELL := Color("2f5fae")
const CELL_DARK := Color("1f417c")
const FOIL := Color("b8923e")
const GLASS := Color("bfe3ff")
const LAMP := Color("ffdf9a")

static func draw(ci: CanvasItem, id: String, pos: Vector2, k: float, main: Color) -> void:
	ci.draw_set_transform(pos, 0.0, Vector2(k, k))
	match id:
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


## Farben für Streifen an den Modulen, die Spieler suchen sie aus.
const PAINT: Array[Color] = [SHADE, Style.PLAYERS[0], Style.PLAYERS[1], Style.GOOD, Style.TARGET, Style.GOLD]


## Die Station aus ihrem Grundriss, um den Kern gedreht. pos ist die Mitte des Kerns, k Pixel je Meter, turn im Uhrzeigersinn auf dem Schirm.
static func station(ci: CanvasItem, list: Array, pos: Vector2, k: float, turn: float, dark := []) -> void:
	var at := Transform2D(turn, Vector2(k, k), 0.0, pos)
	# Verbindungen liegen unter den Modulen
	ci.draw_set_transform_matrix(at)
	for m in list:
		var c := place(m)
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			if not Station.find_at(list, Station.cell(m) + d).is_empty():
				var mid: Vector2 = c + Vector2(d) * Station.CELL * 0.5
				ci.draw_rect(Rect2(mid - Vector2(1.1, 1.1), Vector2(2.2, 2.2)), DARK)
	for m in list:
		ci.draw_set_transform_matrix(at * Transform2D(0.0, place(m)))
		module(ci, m["type"], PAINT[m["color"]], not m["uid"] in dark)
	ci.draw_set_transform(Vector2.ZERO)


## Mitte eines Moduls in Metern, y nach unten.
static func place(m: Dictionary) -> Vector2:
	return Vector2(Station.cell(m) - Station.CORE) * Station.CELL


## Ein Modul um die Mitte, etwas kleiner als sein Feld. Jede Art hat ihre eigene Form, damit man sie ohne Schrift erkennt.
static func module(ci: CanvasItem, type: String, paint: Color, lit := true) -> void:
	var glass := GLASS if lit else DARK.darkened(0.3)
	var lamp := LAMP if lit else DARK.darkened(0.3)
	match type:
		"kern":
			ci.draw_rect(Rect2(-2.7, -2.7, 5.4, 5.4), HULL.darkened(0.12))
			ci.draw_rect(Rect2(-2.7, -2.7, 1.2, 5.4), HULL.lightened(0.3))
			ci.draw_rect(Rect2(1.5, -2.7, 1.2, 5.4), SHADE.darkened(0.12))
			ci.draw_circle(Vector2.ZERO, 1.7, DARK)
			ci.draw_circle(Vector2.ZERO, 1.35, glass.darkened(0.2))
			ci.draw_circle(Vector2(-0.4, -0.4), 0.35, Color.WHITE)
		"solar":
			ci.draw_rect(Rect2(-0.35, -2.8, 0.7, 5.6), DARK)
			ci.draw_rect(Rect2(-2.8, -0.35, 5.6, 0.7), DARK)
			for x in [-2.8, 0.5]:
				for y in [-2.8, 0.5]:
					ci.draw_rect(Rect2(x, y, 2.3, 2.3), CELL)
					ci.draw_rect(Rect2(x + 1.1, y, 0.12, 2.3), CELL_DARK)
					ci.draw_rect(Rect2(x, y + 1.1, 2.3, 0.12), CELL_DARK)
					ci.draw_rect(Rect2(x, y, 2.3, 2.3), SHADE, false, 0.15)
			ci.draw_rect(Rect2(-0.6, -0.6, 1.2, 1.2), paint)
		"dock":
			_hull(ci, Rect2(-2.2, -1.8, 4.4, 3.6))
			ci.draw_circle(Vector2.ZERO, 1.45, DARK)
			ci.draw_arc(Vector2.ZERO, 1.15, 0, TAU, 24, paint, 0.35)
			for x in [-2.6, 2.6]:
				ci.draw_rect(Rect2(x - 0.3, -1.0, 0.6, 2.0), SHADE)
				ci.draw_circle(Vector2(x, 0), 0.22, Style.GOOD if lit else DARK)
		"wohnen":
			_hull(ci, Rect2(-2.7, -2.1, 5.4, 4.2))
			ci.draw_rect(Rect2(-2.7, 0.9, 5.4, 0.5), paint)
			for i in 4:
				for j in 2:
					ci.draw_rect(Rect2(-2.1 + i * 1.15, -1.4 + j * 1.1, 0.7, 0.65), lamp)
		"labor":
			_hull(ci, Rect2(-2.7, -1.7, 5.4, 3.4))
			ci.draw_rect(Rect2(-0.4, -1.8, 0.8, 3.6), paint)
			for x in [-1.6, 1.6]:
				ci.draw_circle(Vector2(x, 0), 0.75, DARK)
				ci.draw_circle(Vector2(x, 0), 0.58, Style.WISSEN if lit else glass)
		"werk":
			ci.draw_rect(Rect2(-2.6, -1.5, 5.2, 4.1), SHADE)
			ci.draw_rect(Rect2(-2.6, 1.4, 5.2, 1.2), SHADE.darkened(0.3))
			for x in [-1.9, -0.4]:
				ci.draw_rect(Rect2(x, -2.7, 0.9, 1.4), DARK)
			ci.draw_rect(Rect2(-2.1, -0.4, 4.2, 1.1), Style.FLAME.darkened(0.15) if lit else DARK)
			ci.draw_rect(Rect2(1.2, -1.5, 0.7, 4.1), paint)
		"tank":
			for x in [-1.35, 1.35]:
				ci.draw_circle(Vector2(x, 0), 1.32, FOIL)
				ci.draw_circle(Vector2(x - 0.4, -0.4), 0.5, FOIL.lightened(0.4))
			ci.draw_rect(Rect2(-2.7, -0.3, 5.4, 0.6), paint)
		"garten":
			_dome(ci, 2.5, Color(GLASS, 0.35))
			ci.draw_rect(Rect2(-2.6, 0.9, 5.2, 1.4), HULL.darkened(0.1))
			ci.draw_rect(Rect2(-2.6, 1.5, 5.2, 0.4), paint)
			for t in [[-1.4, 0.75], [0.1, 1.05], [1.4, 0.7]]:
				ci.draw_line(Vector2(t[0], 0.9), Vector2(t[0], 0.0), Style.SHADE_WOOD, 0.25)
				ci.draw_circle(Vector2(t[0], -0.3), t[1] * 0.75, Style.GRASS.lightened(0.15) if lit else Style.FOREST.darkened(0.4))
		"sternwarte":
			_dome(ci, 2.2, HULL.darkened(0.05))
			ci.draw_rect(Rect2(-2.5, 0.9, 5.0, 1.5), HULL)
			ci.draw_rect(Rect2(-2.5, 1.5, 5.0, 0.4), paint)
			ci.draw_line(Vector2(0, 0.2), Vector2(1.7, -2.6), DARK, 0.9)
			ci.draw_circle(Vector2(1.7, -2.6), 0.45, glass)
		"raffinerie":
			ci.draw_rect(Rect2(-2.6, 0.6, 5.2, 2.0), SHADE.darkened(0.15))
			for x in [-1.7, 0.0]:
				ci.draw_rect(Rect2(x - 0.6, -2.6, 1.2, 3.4), FOIL)
				ci.draw_rect(Rect2(x - 0.6, -2.6, 0.35, 3.4), FOIL.lightened(0.35))
			ci.draw_line(Vector2(1.7, 0.8), Vector2(1.7, -1.8), DARK, 0.5)
			ci.draw_circle(Vector2(1.7, -2.1), 0.55, Style.FLAME if lit else DARK)
			ci.draw_rect(Rect2(-2.6, 1.4, 5.2, 0.4), paint)
		"kuppel":
			_dome(ci, 2.6, Color(GLASS, 0.6 if lit else 0.2))
			ci.draw_rect(Rect2(-2.6, 0.9, 5.2, 1.0), HULL)
			ci.draw_rect(Rect2(-2.6, 1.2, 5.2, 0.4), paint)
			for x in [-1.3, 0.0, 1.3]:
				ci.draw_line(Vector2(x, 0.9), Vector2(x * 0.45, -1.5), HULL, 0.16)
				ci.draw_circle(Vector2(x, 0.55), 0.3, lamp)


static func _dome(ci: CanvasItem, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		pts.append(Vector2(0, 0.9) + Vector2.from_angle(PI + PI * i / 16.0) * r)
	ci.draw_colored_polygon(pts, col)
	ci.draw_polyline(pts, SHADE, 0.16)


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
