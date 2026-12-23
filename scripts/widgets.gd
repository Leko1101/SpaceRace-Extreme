extends RefCounted
## Zeichenbausteine für alle Ansichten. Alles wird mit _draw() auf ein CanvasItem gemalt.

const Style = preload("res://scripts/style.gd")


static func text(ci: CanvasItem, pos: Vector2, s: String, px := 16, col := Style.TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	ci.draw_string(ThemeDB.fallback_font, pos, s, align, width, px, col)


static func text_width(s: String, px: int) -> float:
	return ThemeDB.fallback_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## Kürzt mit Auslassungspunkten, bis der Text in width passt.
static func fit(s: String, px: int, width: float) -> String:
	if text_width(s, px) <= width:
		return s
	while s != "" and text_width(s + "…", px) > width:
		s = s.left(-1)
	return s.rstrip(" ,") + "…"


## Knopf mit mittigem Text. Trägt seine Klickfläche selbst in hits ein, damit beides immer zusammenpasst.
static func button(ci: CanvasItem, hits: Array, r: Rect2, caption: String, px: int, base: float, fill: Color, edge: Color, action: Callable, col := Style.TEXT) -> void:
	ci.draw_rect(r, fill)
	if edge.a > 0.0:
		ci.draw_rect(r, edge, false, 1.5)
	text(ci, r.position + Vector2(0, base), caption, px, col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	hits.append([r, action])


## Balken, der sich beim Halten einer Taste füllt.
static func hold_bar(ci: CanvasItem, r: Rect2, part: float, caption: String, col: Color) -> void:
	ci.draw_rect(r, Color(0, 0, 0, 0.8))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * part, r.size.y)), col)
	text(ci, r.position + Vector2(0, 17), caption, 15, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


# --- Felder und Anzeigen im Flug ------------------------------------------------------------

## Halb deckendes Feld, auf dem Text auch vor hellem Himmel lesbar bleibt.
static func field(ci: CanvasItem, r: Rect2, edge := Color(1, 1, 1, 0.08), width := 1.0) -> void:
	ci.draw_rect(r, Style.FIELD)
	ci.draw_rect(r, edge, false, width)


## Kurzer Text auf eigenem Feld, pos ist die linke obere Ecke. Gibt das Feld zurück.
static func plate(ci: CanvasItem, pos: Vector2, s: String, col := Style.TEXT) -> Rect2:
	var r := Rect2(pos, Vector2(text_width(s, Style.SMALL) + 12.0, 22))
	field(ci, r)
	text(ci, pos + Vector2(6, 16), s, Style.SMALL, col)
	return r


static func bar(ci: CanvasItem, r: Rect2, part: float, col: Color) -> void:
	ci.draw_rect(r, Color(1, 1, 1, 0.16))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(part, 0.0, 1.0), r.size.y)), col)


## Zeichen je Spieler: Dreieck für 1, Kreis für 2. Damit hängt die Zuordnung nicht nur an der Farbe.
static func player_sign(ci: CanvasItem, pos: Vector2, r: float, player: int, filled := true, edge := Style.BACK) -> void:
	var col := Style.PLAYERS[player]
	if player == 1:
		if filled:
			ci.draw_circle(pos, r + 1.5, edge)
			ci.draw_circle(pos, r, col)
		else:
			ci.draw_arc(pos, r, 0, TAU, 32, col, 2.0)
		return
	var pts := PackedVector2Array()
	for k in 3:
		pts.append(pos + Vector2(0, r * 0.2) + Vector2.from_angle(TAU * k / 3.0 - PI / 2.0) * r * 1.25)
	if filled:
		ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	pts.append(pts[1])
	ci.draw_polyline(pts, edge if filled else col, 1.5 if filled else 2.0)


## Zustand eines Auftrags: offen, landen (Bedingung erfüllt, Rückkehr fehlt), fertig oder fehlt (so nicht erfüllbar).
static func mark(ci: CanvasItem, pos: Vector2, kind: String) -> void:
	match kind:
		"fertig": ci.draw_polyline(PackedVector2Array([pos + Vector2(-5, 0), pos + Vector2(-1, 4), pos + Vector2(5, -5)]), Style.GOOD, 2.0)
		"landen":
			ci.draw_line(pos + Vector2(0, -6), pos + Vector2(0, 2), Style.GOOD, 2.0)
			ci.draw_colored_polygon(PackedVector2Array([pos + Vector2(-5, 1), pos + Vector2(5, 1), pos + Vector2(0, 6)]), Style.GOOD)
		"fehlt":
			ci.draw_line(pos + Vector2(-4, -4), pos + Vector2(4, 4), Style.BAD, 2.0)
			ci.draw_line(pos + Vector2(4, -4), pos + Vector2(-4, 4), Style.BAD, 2.0)
		_: ci.draw_arc(pos, 4.0, 0, TAU, 16, Style.TEXT, 1.5)


static func key_width(label: String) -> float:
	return maxf(text_width(label, Style.SMALL) + 12.0, 22.0)


## Tastensymbol, pos ist die linke obere Ecke, 22 Pixel hoch. Gibt die Breite zurück.
static func key(ci: CanvasItem, pos: Vector2, label: String, alpha := 1.0) -> float:
	var w := key_width(label)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Style.SELECTED, alpha)
	box.border_color = Color(Style.DIM, alpha)
	box.set_border_width_all(1)
	box.set_corner_radius_all(11 if label.length() == 1 and label in "ABXY" and w <= 22.0 else 4)
	ci.draw_style_box(box, Rect2(pos, Vector2(w, 22)))
	text(ci, pos + Vector2(0, 16), label, Style.SMALL, Color(Style.TEXT, alpha), HORIZONTAL_ALIGNMENT_CENTER, w)
	return w


## Ordnet [Taste, Aktion] in Zeilen an. Gibt je Eintrag die Position zurück, zuletzt die Zahl der Zeilen.
static func keys_layout(entries: Array, width: float) -> Array:
	var out: Array = []
	var at := Vector2.ZERO
	for e in entries:
		var w := key_width(e[0]) + 6.0 + text_width(e[1], Style.SMALL)
		if at.x > 0.0 and at.x + w > width:
			at = Vector2(0, at.y + 28.0)
		out.append(at)
		at.x += w + 16.0
	out.append(int(at.y / 28.0) + 1)
	return out


static func keys(ci: CanvasItem, pos: Vector2, entries: Array, layout: Array, alpha := 1.0) -> void:
	for i in entries.size():
		var at: Vector2 = pos + layout[i]
		text(ci, at + Vector2(key(ci, at, entries[i][0], alpha) + 6.0, 16), entries[i][1], Style.SMALL, Color(Style.TEXT, alpha))


## Meldung am Rand, bricht lange Texte um. Gibt die Höhe zurück.
static func toast(ci: CanvasItem, pos: Vector2, width: float, s: String, col: Color, alpha: float) -> float:
	var font := ThemeDB.fallback_font
	s = s.replace(" €", char(0xa0) + "€")
	var h := font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, width - 20.0, Style.SMALL).y + 10.0
	ci.draw_rect(Rect2(pos, Vector2(width, h)), Color(Style.FIELD, Style.FIELD.a * alpha))
	ci.draw_rect(Rect2(pos, Vector2(4, h)), Color(col, alpha))
	ci.draw_multiline_string(font, pos + Vector2(12, 5.0 + font.get_ascent(Style.SMALL)), s, HORIZONTAL_ALIGNMENT_LEFT, width - 20.0, Style.SMALL, -1, Color(Style.TEXT, alpha))
	return h
