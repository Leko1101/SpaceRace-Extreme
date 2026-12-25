extends RefCounted
## Feste Symbole für Werte, Zustände und Auftragsarten. c = Mitte, r = halbe Größe in Pixeln.

const Style = preload("res://scripts/style.gd")

## Farben der Werte, damit dasselbe überall gleich aussieht.
const COLORS := {
	"geld": Style.GOOD, "wissen": Style.WISSEN, "gewicht": Style.TEXT, "schub": Style.TEXT, "dv": Style.TEXT,
	"treibstoff": Style.TEXT, "effizienz": Style.TEXT, "schloss": Style.DIM, "bonus": Style.GOLD, "wette": Style.GOLD, "nadel": Style.GOLD,
}


static func draw(ci: CanvasItem, kind: String, c: Vector2, r: float, col := Color.TRANSPARENT) -> void:
	if col.a == 0.0:
		col = COLORS.get(kind, Style.TEXT)
	var w := maxf(r * 0.24, 1.5)
	match kind:
		"geld":
			ci.draw_arc(c, r - w * 0.5, 0, TAU, 24, col, w)
			ci.draw_arc(c + Vector2(r * 0.12, 0), r * 0.4, 0.8, TAU - 0.8, 12, col, w * 0.8)
			ci.draw_line(c + Vector2(-r * 0.5, 0), c + Vector2(r * 0.15, 0), col, w * 0.7)
		"wissen":
			var body := PackedVector2Array([c + Vector2(-r * 0.3, -r * 0.2), c + Vector2(r * 0.3, -r * 0.2), c + Vector2(r * 0.85, r * 0.95), c + Vector2(-r * 0.85, r * 0.95)])
			ci.draw_colored_polygon(body, col)
			ci.draw_rect(Rect2(c.x - r * 0.3, c.y - r * 0.8, r * 0.6, r * 0.7), col, false, w * 0.7)
			ci.draw_line(c + Vector2(-r * 0.5, -r * 0.9), c + Vector2(r * 0.5, -r * 0.9), col, w)
		"gewicht":
			ci.draw_arc(c + Vector2(0, -r * 0.55), r * 0.32, 0, TAU, 14, col, w * 0.8)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.25), c + Vector2(r * 0.55, -r * 0.25), c + Vector2(r * 0.95, r * 0.95), c + Vector2(-r * 0.95, r * 0.95)]), col)
		"schub":
			for k in 2:
				ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.8, r * (0.05 + 0.75 * k)), c + Vector2(0, r * (-0.8 + 0.75 * k)), c + Vector2(r * 0.8, r * (0.05 + 0.75 * k))]), col, w)
		"dv":
			ci.draw_line(c + Vector2(-r, r * 0.7), c + Vector2(r * 0.5, -r * 0.4), col, w)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r, -r * 0.8), c + Vector2(r * 0.1, -r * 0.8), c + Vector2(r * 0.75, r * 0.15)]), col)
		"treibstoff", "effizienz":
			var pts := PackedVector2Array([c + Vector2(0, -r)])
			for k in 11:
				pts.append(c + Vector2(0, r * 0.3) + Vector2.from_angle(-0.35 + (PI + 0.7) * k / 10.0) * r * 0.68)
			if kind == "treibstoff":
				ci.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				ci.draw_polyline(pts, col, w)
		"bauteile":
			var nut := PackedVector2Array()
			for k in 7:
				nut.append(c + Vector2.from_angle(TAU * k / 6.0) * r * 0.75)
			ci.draw_polyline(nut, col, r * 0.5)
		"schmuck":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.7), c + Vector2(r * 0.55, -r * 0.7), c + Vector2(r, -r * 0.1), c + Vector2(0, r * 0.95), c + Vector2(-r, -r * 0.1)]), col)
			ci.draw_line(c + Vector2(-r * 0.75, -r * 0.1), c + Vector2(r * 0.75, -r * 0.1), Style.BACK, w * 0.6)
		"schloss":
			ci.draw_arc(c + Vector2(0, -r * 0.15), r * 0.5, PI, TAU, 12, col, w)
			ci.draw_rect(Rect2(c.x - r * 0.75, c.y - r * 0.15, r * 1.5, r * 1.1), col)
		"bonus": ci.draw_colored_polygon(_star(c, r), col)
		"wette":
			ci.draw_circle(c, r, col)
			ci.draw_arc(c, r * 0.55, 0, TAU, 16, Style.BACK, w)
		"nadel":
			ci.draw_circle(c + Vector2(0, -r * 0.4), r * 0.55, col)
			ci.draw_line(c, c + Vector2(0, r), col, w)
		"haken": ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.9, 0), c + Vector2(-r * 0.2, r * 0.7), c + Vector2(r * 0.9, -r * 0.8)]), col, w * 1.3)
		"kreuz":
			ci.draw_line(c - Vector2(r, r) * 0.7, c + Vector2(r, r) * 0.7, col, w * 1.3)
			ci.draw_line(c + Vector2(r, -r) * 0.7, c + Vector2(-r, r) * 0.7, col, w * 1.3)
		"warnung":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, r * 0.8), c + Vector2(-r, r * 0.8)]), col)
			ci.draw_line(c + Vector2(0, -r * 0.4), c + Vector2(0, r * 0.25), Style.BACK, w)
			ci.draw_line(c + Vector2(0, r * 0.4), c + Vector2(0, r * 0.62), Style.BACK, w)
		"hinweis":
			ci.draw_arc(c, r - w * 0.5, 0, TAU, 20, col, w)
			ci.draw_line(c + Vector2(0, -r * 0.05), c + Vector2(0, r * 0.55), col, w)
			ci.draw_line(c + Vector2(0, -r * 0.5), c + Vector2(0, -r * 0.28), col, w)
		_: _contract(ci, kind, c, r, col, w)


## Auftragsarten (contract["type"]) und Duelle.
static func _contract(ci: CanvasItem, kind: String, c: Vector2, r: float, col: Color, w: float) -> void:
	match kind:
		"alt":
			ci.draw_line(c + Vector2(-r * 0.9, -r * 0.9), c + Vector2(r * 0.9, -r * 0.9), col, w)
			ci.draw_line(c + Vector2(0, r), c + Vector2(0, -r * 0.4), col, w)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.55, 0), c + Vector2(0, -r * 0.55), c + Vector2(r * 0.55, 0)]), col, w)
		"measure":
			ci.draw_arc(c + Vector2(0, r * 0.4), r, PI, TAU, 16, col, w)
			ci.draw_line(c + Vector2(0, r * 0.4), c + Vector2(r * 0.5, -r * 0.25), col, w)
			ci.draw_circle(c + Vector2(0, r * 0.4), w, col)
		"speed", "sprint":
			for k in 2:
				ci.draw_polyline(PackedVector2Array([c + Vector2(r * (-0.8 + 0.8 * k), -r * 0.7), c + Vector2(r * (0.0 + 0.8 * k), 0), c + Vector2(r * (-0.8 + 0.8 * k), r * 0.7)]), col, w)
		"space":
			for k in 6:
				ci.draw_arc(c, r * 0.85, TAU * k / 6.0, TAU * (k + 0.55) / 6.0, 4, col, w)
			ci.draw_circle(c, r * 0.3, col)
		"orbit":
			ci.draw_circle(c, r * 0.42, col)
			ci.draw_arc(c, r * 0.9, -0.3, TAU - 1.0, 24, col, w * 0.7)
			ci.draw_circle(c + Vector2.from_angle(-0.65) * r * 0.9, w, col)
		"sat":
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.32, Vector2(r, r) * 0.64), col)
			for side in [-1.0, 1.0]:
				ci.draw_rect(Rect2(c + Vector2(r * (0.7 * side - 0.28), -r * 0.45), Vector2(r * 0.56, r * 0.9)), col, false, w * 0.7)
		"dock":
			ci.draw_rect(Rect2(c + Vector2(-r, -r * 0.45), Vector2(r * 0.7, r * 0.9)), col)
			ci.draw_rect(Rect2(c + Vector2(r * 0.3, -r * 0.45), Vector2(r * 0.7, r * 0.9)), col)
			ci.draw_line(c + Vector2(-r * 0.3, 0), c + Vector2(r * 0.3, 0), col, w)
		"net":
			var p := [c + Vector2(0, -r * 0.75), c + Vector2(-r * 0.8, r * 0.6), c + Vector2(r * 0.8, r * 0.6)]
			for k in 3:
				ci.draw_line(p[k], p[(k + 1) % 3], col, w * 0.6)
				ci.draw_circle(p[k], r * 0.28, col)
		"rescue":
			ci.draw_arc(c, r * 0.65, 0, TAU, 20, Color(col, 0.45), r * 0.5)
			for k in 4:
				ci.draw_arc(c, r * 0.65, TAU * k / 4.0 - 0.35, TAU * k / 4.0 + 0.35, 5, col, r * 0.5)
		"salvage":
			ci.draw_line(c + Vector2(0, -r), c + Vector2(0, 0), col, w)
			ci.draw_arc(c + Vector2(-r * 0.05, r * 0.4), r * 0.5, -PI * 0.5, PI * 0.9, 12, col, w)
		"spot":
			ci.draw_arc(c, r * 0.85, 0, TAU, 20, col, w * 0.8)
			ci.draw_circle(c, r * 0.35, col)
		"tour":
			ci.draw_circle(c + Vector2(0, -r * 0.5), r * 0.4, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.35, 0), c + Vector2(r * 0.35, 0), c + Vector2(r * 0.75, r * 0.95), c + Vector2(-r * 0.75, r * 0.95)]), col)
		"soi", "land":
			ci.draw_circle(c, r * 0.9, col)
			if kind == "land":
				ci.draw_line(c + Vector2(-r * 0.2, r * 0.45), c + Vector2(-r * 0.2, -r * 0.55), Style.BACK, w * 0.8)
				ci.draw_rect(Rect2(c + Vector2(-r * 0.2, -r * 0.55), Vector2(r * 0.65, r * 0.42)), Style.BACK)
			else:
				for k in [Vector2(-0.3, -0.25), Vector2(0.35, 0.05), Vector2(-0.1, 0.45)]:
					ci.draw_circle(c + k * r, r * 0.17, Style.BACK)
		"rampe":
			ci.draw_rect(Rect2(c + Vector2(-r, r * 0.6), Vector2(r * 2.0, r * 0.35)), col)
			ci.draw_line(c + Vector2(-r * 0.6, r * 0.6), c + Vector2(-r * 0.6, -r), col, w)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.1, r * 0.5), c + Vector2(-r * 0.1, -r * 0.3), c + Vector2(r * 0.25, -r), c + Vector2(r * 0.6, -r * 0.3), c + Vector2(r * 0.6, r * 0.5)]), col)
		"computer":
			ci.draw_rect(Rect2(c + Vector2(-r * 0.9, -r * 0.8), Vector2(r * 1.8, r * 1.2)), col, false, w)
			ci.draw_line(c + Vector2(-r * 0.6, r * 0.8), c + Vector2(r * 0.6, r * 0.8), col, w)
		"light": draw(ci, "gewicht", c, r, col)
		"soft":
			ci.draw_line(c + Vector2(-r * 0.9, r * 0.9), c + Vector2(r * 0.9, r * 0.9), col, w)
			ci.draw_arc(c + Vector2(0, -r * 0.2), r * 0.75, PI, TAU, 12, col, w)
			ci.draw_line(c + Vector2(-r * 0.75, -r * 0.2), c + Vector2(0, r * 0.55), col, w * 0.7)
			ci.draw_line(c + Vector2(r * 0.75, -r * 0.2), c + Vector2(0, r * 0.55), col, w * 0.7)
		_:
			# Neue Auftragsarten bringen ihr Zeichen im eigenen Ort mit. Erst hier geladen, weil die Orte selbst Symbole zeichnen.
			if not load("res://scripts/scenes/index.gd").sign(ci, kind, c, r, col, w):
				ci.draw_arc(c, r * 0.6, 0, TAU, 16, col, w)


static func _star(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 10:
		pts.append(c + Vector2.from_angle(-PI * 0.5 + TAU * k / 10.0) * (r if k % 2 == 0 else r * 0.45))
	return pts
