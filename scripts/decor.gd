extends RefCounted
## Schmuck für Module: Farbe, Fahne, Fenster und Licht. Hier steht, was es gibt und wie es aussieht. Es kostet nichts und ändert keine Zahl.
##
## Gespeichert wird am Modul unter "decor" nur, was jemand gewählt hat: {"fahne": "stern"}. Namen statt Nummern, damit neue
## Einträge alte Stände nicht verschieben. Ein Modul ohne Schmuck hat den Schlüssel nicht, die Farbe steht wie immer in "color".
##
## Editor und Flug rufen draw() mit der Fläche des Moduls auf dem Schirm, gleich nachdem sie das Modul gezeichnet haben.
## Nichts bewegt sich. Wird das Modul klein, verschwinden erst Fenster und Muster, dann alles, jeweils weich.

const Style = preload("res://scripts/style.gd")
const Craft = preload("res://scripts/craft.gd")
const Project = preload("res://scripts/projects/project.gd")

const KINDS: Array[String] = ["farbe", "fahne", "fenster", "licht"]
const TITLES := {"farbe": "Farbe", "fahne": "Fahne", "fenster": "Fenster", "licht": "Licht"}
const PAINTS: Array[String] = ["Grau", "Orange", "Blau", "Grün", "Violett", "Gold"]     # wie Craft.PAINT
## Kennung -> Name. Die leere Kennung heißt: wie gebaut.
const CHOICES := {
	"fahne": {"": "keine", "wimpel": "Wimpel", "team": "Team", "stern": "Stern", "mond": "Mond", "herz": "Herz"},
	"fenster": {"": "wie gebaut", "rund": "rund", "bogen": "Bogen", "raute": "Raute", "breit": "breit"},
	"licht": {"": "wie gebaut", "warm": "warm", "rot": "rot", "gruen": "grün", "tuerkis": "türkis", "violett": "violett"},
}
const LIGHTS := {"warm": Craft.LAMP, "rot": Style.BAD, "gruen": Style.GOOD, "tuerkis": Style.WISSEN, "violett": Style.TARGET}

## Wo der Schmuck sitzt, in Metern um die Mitte, y nach unten. Fehlt eine Art oder ein Wert, gilt der erste Eintrag.
## pole = Fuß der Fahne, side = wohin sie zeigt, lamps = Höhe und Abstand der beiden Lampen,
## plate = Blende hinter den Fenstern (leer: jedes Fenster deckt das alte ab), panes = [x, y, Größe].
const PLACES := {
	"": {"pole": Vector2(0.9, -0.6), "side": 1.0, "lamps": Vector2(2.4, 2.0), "plate": Rect2(-2.0, 1.45, 4.0, 1.15), "panes": [[-1.3, 2.03, 0.46], [0.0, 2.03, 0.46], [1.3, 2.03, 0.46]]},
	"kern": {"pole": Vector2(0.9, -1.8), "plate": Rect2(), "panes": [[0.0, 0.0, 1.4]], "lamps": Vector2(2.1, 2.1)},
	"wohnen": {"pole": Vector2(0.9, -2.0), "plate": Rect2(-2.3, -1.5, 4.6, 2.05), "panes": [[-1.5, -0.47, 0.64], [0.0, -0.47, 0.64], [1.5, -0.47, 0.64]], "lamps": Vector2(2.35, 1.75)},
	"labor": {"pole": Vector2(0.9, -1.6), "plate": Rect2(), "panes": [[-1.6, 0.0, 0.66], [1.6, 0.0, 0.66]], "lamps": Vector2(2.35, 1.35)},
	"bar": {"pole": Vector2(0.9, -2.2)},
	"dock": {"pole": Vector2(0.9, -1.6), "lamps": Vector2(2.1, 1.7)},
	"tank": {"pole": Vector2(0.9, -1.1), "lamps": Vector2(2.3, 0.9)},
	"werk": {"pole": Vector2(0.9, -1.4)},
	"garten": {"pole": Vector2(0.9, -1.2)},
	"sternwarte": {"pole": Vector2(-0.9, -0.9), "side": -1.0},
	"raffinerie": {"pole": Vector2(-0.9, -2.4), "side": -1.0},
	"kuppel": {"pole": Vector2(0.9, -1.4)},
	"mine": {"pole": Vector2(1.0, 1.7)},
	"bergwerk": {"pole": Vector2(0.75, 1.7)},
	"siedlung": {"pole": Vector2(0.9, -0.2)},
}
const CLOTH := Vector2(1.9, 1.25)   # Größe einer Fahne in Metern
const TOP := -2.95                  # Spitze des Mastes
const GONE := Vector2(2.0, 3.5)     # Pixel je Meter: darunter ist nichts zu sehen, darüber alles
const PLAIN := Vector2(3.5, 5.5)    # ebenso für Fenster und die Muster der Fahnen, klein würden sie beim Drehen flimmern


# --- Auswahl ------------------------------------------------------------------

## Namen aller Möglichkeiten einer Zeile, die erste ist der Zustand ohne Schmuck.
static func names(kind: String) -> Array:
	return PAINTS if kind == "farbe" else CHOICES[kind].values()


## Der gespeicherte Schmuck, {} ohne und bei allem, was kein Wörterbuch ist: In einem beschädigten Stand steht dort vielleicht null oder ein Text.
static func of(m: Dictionary) -> Dictionary:
	var all = m.get("decor")
	return all if all is Dictionary else {}


## Gewählte Kennung, "" ohne Schmuck und bei allem, was dieses Spiel nicht kennt.
static func pick(m: Dictionary, kind: String) -> String:
	var id := str(of(m).get(kind, ""))
	return id if CHOICES[kind].has(id) else ""


static func index(m: Dictionary, kind: String) -> int:
	return int(m["color"]) if kind == "farbe" else CHOICES[kind].keys().find(pick(m, kind))


static func choose(m: Dictionary, kind: String, i: int) -> void:
	i = posmod(i, names(kind).size())
	if kind == "farbe":
		m["color"] = i
		return
	var all: Dictionary = of(m).duplicate()
	all[kind] = CHOICES[kind].keys()[i]
	if i == 0:
		all.erase(kind)
	m["decor"] = all
	if all.is_empty():
		m.erase("decor")


# --- Zeichnen ------------------------------------------------------------------

## Fläche eines Moduls auf dem Schirm, wenn seine Mitte in pos liegt. k = Pixel je Meter.
static func field(pos: Vector2, k: float) -> Rect2:
	return Rect2(pos - Vector2.ONE * Project.CELL * 0.5 * k, Vector2.ONE * Project.CELL * k)


## Schmuck über einem schon gezeichneten Modul. r ist sein ganzes Feld auf dem Schirm, ungedreht um die Mitte, turn dreht es im Uhrzeigersinn.
static func draw(ci: CanvasItem, r: Rect2, m: Dictionary, turn := 0.0, lit := true) -> void:
	if of(m).is_empty():
		return
	var k := r.size.x / Project.CELL
	var show := smoothstep(GONE.x, GONE.y, k)
	if show <= 0.0:
		return
	var light: Color = LIGHTS.get(pick(m, "licht"), Craft.LAMP)
	ci.draw_set_transform(r.get_center(), turn, Vector2.ONE * k)
	var detail := smoothstep(PLAIN.x, PLAIN.y, k)
	if pick(m, "fenster") != "" and detail > 0.0:
		_windows(ci, m, light if lit else Craft.DARK.darkened(0.3), detail)
	if pick(m, "licht") != "":
		var at: Vector2 = _place(m["type"], "lamps")
		for x in [-at.x, at.x]:
			_lamp(ci, Vector2(x, at.y), light if lit else Craft.DARK, show, lit)
	if pick(m, "fahne") != "":
		_pole(ci, m, k, show, detail)
	ci.draw_set_transform(Vector2.ZERO)


## Schmuck einer ganzen Station, mit denselben Werten wie Craft.station() und gleich danach zu rufen.
static func station(ci: CanvasItem, list: Array, pos: Vector2, k: float, turn: float, dark := []) -> void:
	for m in list:
		draw(ci, field(pos + (Craft.place(m) * k).rotated(turn), k), m, turn, not m["uid"] in dark)


static func _place(type: String, what: String) -> Variant:
	return PLACES.get(type, {}).get(what, PLACES[""][what])


## Die Blende trägt die Farbe des Moduls, weil sie bei manchen seinen Streifen verdeckt.
static func _windows(ci: CanvasItem, m: Dictionary, glow: Color, show: float) -> void:
	var plate: Rect2 = _place(m["type"], "plate")
	if plate.has_area():
		ci.draw_rect(plate, Color(Craft.DARK, show))
		ci.draw_rect(plate.grow(-0.12), Color(Craft.PAINT[m["color"]], show))
	for p in _place(m["type"], "panes"):
		var c := Vector2(p[0], p[1])
		if not plate.has_area():
			ci.draw_circle(c, p[2] * 1.24, Color(Craft.HULL.darkened(0.12), show))
		_pane(ci, pick(m, "fenster"), c, p[2] * 1.15, Color(Craft.DARK.darkened(0.4), show))
		_pane(ci, pick(m, "fenster"), c, p[2] * 0.82, Color(glow, show))


static func _pane(ci: CanvasItem, id: String, c: Vector2, r: float, col: Color) -> void:
	match id:
		"rund": ci.draw_circle(c, r, col)
		"raute": ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), col)
		"breit": ci.draw_rect(Rect2(c - Vector2(r, r * 0.5), Vector2(2.0 * r, r)), col)
		"bogen":
			var pts := PackedVector2Array([c + Vector2(r * 0.75, r), c + Vector2(-r * 0.75, r)])
			for i in 9:
				pts.append(c + Vector2(0, -r * 0.25) + Vector2.from_angle(PI + PI * i / 8.0) * r * 0.75)
			ci.draw_colored_polygon(pts, col)


static func _lamp(ci: CanvasItem, c: Vector2, col: Color, show: float, lit := true) -> void:
	if lit:
		ci.draw_circle(c, 0.75, Color(col, 0.3 * show))
	ci.draw_circle(c, 0.42, Color(Craft.DARK.darkened(0.4), show))
	ci.draw_circle(c, 0.3, Color(col, show))


static func _pole(ci: CanvasItem, m: Dictionary, k: float, show: float, detail: float) -> void:
	var foot: Vector2 = _place(m["type"], "pole")
	var side: float = _place(m["type"], "side")
	ci.draw_line(foot, Vector2(foot.x, TOP), Color(Craft.DARK, show), maxf(0.3, 2.0 / k))
	ci.draw_line(foot, Vector2(foot.x, TOP), Color(Craft.HULL, show), maxf(0.14, 1.0 / k))
	var left := foot.x if side > 0.0 else foot.x - CLOTH.x
	_flag(ci, pick(m, "fahne"), Rect2(Vector2(left, TOP), CLOTH), side, show, detail)


## Ein Tuch, side zeigt vom Mast weg. detail blendet das Muster ein.
static func _flag(ci: CanvasItem, id: String, r: Rect2, side: float, show: float, detail: float) -> void:
	var c := r.get_center()
	var u := r.size.y
	if id == "wimpel":
		var from := r.position.x if side > 0.0 else r.end.x
		ci.draw_colored_polygon(PackedVector2Array([Vector2(from, r.position.y), Vector2(from + side * r.size.x, c.y), Vector2(from, r.end.y)]), Color(Style.BAD, show))
		return
	var cloth: Color = {"team": Craft.HULL, "stern": Style.SEA_DEEP, "mond": Style.DUEL_BACK, "herz": Craft.HULL}[id]
	ci.draw_rect(r, Color(cloth, show))
	match id:
		"team":
			# Beide Spieler, dazwischen Weiß
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, u / 3.0)), Color(Style.PLAYERS[0], detail))
			ci.draw_rect(Rect2(r.position + Vector2(0, u * 2.0 / 3.0), Vector2(r.size.x, u / 3.0)), Color(Style.PLAYERS[1], detail))
		"stern":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * u * (0.44 if i % 2 == 0 else 0.19))
			ci.draw_colored_polygon(pts, Color(Craft.LAMP, detail))
		"mond":
			ci.draw_circle(c, u * 0.38, Color(Craft.LAMP, detail))
			ci.draw_circle(c + Vector2(u * 0.18, -u * 0.08), u * 0.31, Color(cloth, detail))
		"herz":
			var pts := PackedVector2Array()
			for i in 20:
				var a := TAU * i / 20.0
				pts.append(c + Vector2(16.0 * pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))) * u * 0.027)
			ci.draw_colored_polygon(pts, Color(Style.HEAT_COOL, detail))


## Bild einer Möglichkeit für die Auswahl, i wie in names().
static func swatch(ci: CanvasItem, r: Rect2, kind: String, i: int) -> void:
	var c := r.get_center()
	if kind == "farbe":
		ci.draw_rect(r.grow(-5.0), Craft.PAINT[i])
		return
	var id: String = CHOICES[kind].keys()[i]
	if id == "":
		ci.draw_line(c - Vector2(5, 0), c + Vector2(5, 0), Style.DIM, 2.0)
		return
	match kind:
		"fahne": _flag(ci, id, Rect2(c - Vector2(10, 7), Vector2(20, 14)), 1.0, 1.0, 1.0)
		"fenster": _pane(ci, id, c, 7.5, Craft.LAMP)
		"licht":
			ci.draw_circle(c, 9.0, Color(LIGHTS[id], 0.3))
			ci.draw_circle(c, 5.0, LIGHTS[id])
