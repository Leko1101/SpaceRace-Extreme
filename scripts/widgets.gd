extends RefCounted
## Zeichenbausteine für alle Ansichten. Alles wird mit _draw() auf ein CanvasItem gemalt.
## Texte kommen deutsch herein und werden hier übersetzt, beim Messen genauso wie beim Zeichnen, siehe lang.gd.

const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Lang = preload("res://scripts/lang.gd")


static func text(ci: CanvasItem, pos: Vector2, s: String, px := 16, col := Style.TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	ci.draw_string(ThemeDB.fallback_font, pos, Lang.t(s), align, width, px, col)


static func text_width(s: String, px: int) -> float:
	return _width(Lang.t(s), px)


static func _width(s: String, px: int) -> float:
	return ThemeDB.fallback_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## Kürzt mit Auslassungspunkten, bis der Text in width passt.
static func fit(s: String, px: int, width: float) -> String:
	s = Lang.t(s)
	if _width(s, px) <= width:
		return s
	while s != "" and _width(s + "…", px) > width:
		s = s.left(-1)
	s = s.rstrip(" ,") + "…"
	Lang.own(s)
	return s


static var _slim_fonts := {}         # schmale Schriften nach Breite in Prozent, einmal angelegt


## Dieselbe Schrift, nur schmaler. Die Buchstaben werden gleich schmal gezeichnet, nicht nachträglich gestaucht, so bleiben sie scharf.
static func slim_font(percent: int) -> Font:
	if percent >= 100:
		return ThemeDB.fallback_font
	if not _slim_fonts.has(percent):
		var f := FontVariation.new()
		f.base_font = ThemeDB.fallback_font
		f.variation_transform = Transform2D(Vector2(percent / 100.0, 0), Vector2(0, 1), Vector2.ZERO)
		_slim_fonts[percent] = f
	return _slim_fonts[percent]


## Text, der ganz in die Breite muss: Reicht der Platz nicht, werden die Buchstaben schmaler, höchstens bis SLIMMEST.
## Gibt [Prozent, gezeichnete Breite] zurück. Ist sie größer als width, hat der Platz nicht gereicht.
static func slim(ci: CanvasItem, pos: Vector2, s: String, px: int, col: Color, width: float) -> Array:
	s = Lang.t(s)
	var w := _width(s, px)
	if w <= width:
		text(ci, pos, s, px, col)
		return [100, w]
	var percent := clampi(int(width / w * 100.0), SLIMMEST, 99)
	# Die Schrift macht nur die Buchstaben schmal, nicht ihre Abstände. Deshalb hier Buchstabe für Buchstabe.
	var font := slim_font(percent)
	for i in s.length():
		var before := ThemeDB.fallback_font.get_string_size(s.left(i), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		ci.draw_string(font, pos + Vector2(before * percent / 100.0, 0), s[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	return [percent, w * percent / 100.0]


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
	if maxf(absf(pos.x), absf(pos.y)) > 10000.0:
		return      # weit außerhalb, dort fallen die Ecken durch Rundung zusammen
	var pts := PackedVector2Array()
	for k in 3:
		pts.append(pos + Vector2(0, r * 0.2) + Vector2.from_angle(TAU * k / 3.0 - PI / 2.0) * r * 1.25)
	if filled:
		ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	pts.append(pts[1])
	ci.draw_polyline(pts, edge if filled else col, 1.5 if filled else 2.0)


## Nur die Form des Zeichens, zum Beispiel dunkel auf der Fahne.
static func sign_shape(ci: CanvasItem, pos: Vector2, r: float, player: int, col: Color) -> void:
	if r < 0.5:
		return
	if player == 1:
		ci.draw_circle(pos, r, col)
		return
	var pts := PackedVector2Array()
	for k in 3:
		pts.append(pos + Vector2(0, r * 0.2) + Vector2.from_angle(TAU * k / 3.0 - PI / 2.0) * r * 1.25)
	ci.draw_colored_polygon(pts, col)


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


## Tastensymbol, pos ist die linke obere Ecke, 22 Pixel hoch. Mit pad = true sind A, B, X und Y rund wie am Controller, Tasten bleiben eckig. Gibt die Breite zurück.
static func key(ci: CanvasItem, pos: Vector2, label: String, alpha := 1.0, pad := false) -> float:
	var w := key_width(label)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Style.SELECTED, alpha)
	box.border_color = Color(Style.DIM, alpha)
	box.set_border_width_all(1)
	box.set_corner_radius_all(11 if pad and label.length() == 1 and label in "ABXY" and w <= 22.0 else 4)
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


static func keys(ci: CanvasItem, pos: Vector2, entries: Array, layout: Array, alpha := 1.0, pad := false) -> void:
	for i in entries.size():
		var at: Vector2 = pos + layout[i]
		text(ci, at + Vector2(key(ci, at, entries[i][0], alpha, pad) + 6.0, 16), entries[i][1], Style.SMALL, Color(Style.TEXT, alpha))


# --- Karten und Fließtext im Hangar --------------------------------------------------------

const SLIMMEST := 78                # schmaler wird Text in slim() nicht, in Prozent
const LINE := 18.0                  # Zeilenabstand für umbrochenen Text in SMALL


## Zahl und Einheit sollen beim Umbruch zusammenbleiben.
static func glue(s: String) -> String:
	s = Lang.t(s)
	for unit in ["€", "%", "km", "m/s", "kN", "t ", "s "]:
		s = s.replace(" " + unit, char(0xa0) + unit)
	return s


static func para_lines(s: String, width: float) -> int:
	return roundi(ThemeDB.fallback_font.get_multiline_string_size(glue(s), HORIZONTAL_ALIGNMENT_LEFT, width, Style.SMALL).y / ThemeDB.fallback_font.get_height(Style.SMALL))


## Umbrochener Text in SMALL, pos ist die linke obere Ecke. Gibt die Höhe zurück.
static func para(ci: CanvasItem, pos: Vector2, width: float, s: String, col := Style.TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, max_lines := -1) -> float:
	var font := ThemeDB.fallback_font
	var n := para_lines(s, width)
	if max_lines > 0:
		n = mini(n, max_lines)
	ci.draw_set_transform(Vector2.ZERO)
	ci.draw_multiline_string(font, pos + Vector2(0, font.get_ascent(Style.SMALL)), glue(s), align, width, Style.SMALL, max_lines, col)
	return n * font.get_height(Style.SMALL)


## Fläche, die sich vom Hintergrund abhebt. Gewählt heißt: heller Rand, damit es nicht nur an der Farbe hängt.
static func card(ci: CanvasItem, r: Rect2, selected := false, fill := Style.PANEL, edge := Style.DIVIDER) -> void:
	ci.draw_rect(r, fill)
	ci.draw_rect(r.grow(-1.0) if selected else r.grow(-0.5), Color.WHITE if selected else edge, false, 2.0 if selected else 1.0)


## Eine Zahl, mit Komma nur, wenn sie eins braucht: 4 oder 4,5.
static func number(v: float) -> String:
	return ("%d" % int(v) if v == floorf(v) else "%.1f" % v).replace(".", ",")


## Symbol und Wert nebeneinander, y ist die Grundlinie. Gibt die Breite zurück.
static func value(ci: CanvasItem, x: float, y: float, kind: String, s: String, px := Style.SMALL, col := Style.TEXT, sign_col := Color.TRANSPARENT) -> float:
	var r := px * 0.42
	Symbols.draw(ci, kind, Vector2(x + r, y - px * 0.36), r, sign_col)
	text(ci, Vector2(x + r * 2.0 + 4.0, y), s, px, col)
	return value_width(s, px)


static func value_width(s: String, px := Style.SMALL) -> float:
	return px * 0.84 + 4.0 + text_width(s, px)


## Kosten oder Lohn rechtsbündig: Geld und Wissen, das Wissen nur, wenn es welches gibt. Gibt die linke Kante zurück.
static func cost(ci: CanvasItem, right: float, y: float, amount: Array, px := Style.SMALL, col := Style.TEXT, bright := true) -> float:
	var x := right
	var parts := [["wissen", "%d" % amount[1]], ["geld", "%d" % amount[0]]]
	if amount[1] <= 0:
		parts.pop_front()
	for p in parts:
		x -= value_width(p[1], px)
		value(ci, x, y, p[0], p[1], px, col, Color.TRANSPARENT if bright else Style.DIM)
		x -= 8.0
	return x + 8.0


## Ausbaustufen als Kästchen, gefüllt = erreicht. Gibt die Breite zurück.
static func pips(ci: CanvasItem, pos: Vector2, have: int, all: int, col := Style.TEXT) -> float:
	for k in all:
		var r := Rect2(pos + Vector2(k * 9.0, 0), Vector2(6, 10))
		if k < have:
			ci.draw_rect(r, col)
		else:
			ci.draw_rect(r.grow(-0.5), Style.DIM, false, 1.0)
	return all * 9.0


## Meldung am Rand, bricht lange Texte um. Gibt die Höhe zurück.
static func toast(ci: CanvasItem, pos: Vector2, width: float, s: String, col: Color, alpha: float) -> float:
	var font := ThemeDB.fallback_font
	s = Lang.t(s).replace(" €", char(0xa0) + "€")
	var h := font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, width - 20.0, Style.SMALL).y + 10.0
	ci.draw_rect(Rect2(pos, Vector2(width, h)), Color(Style.FIELD, Style.FIELD.a * alpha))
	ci.draw_rect(Rect2(pos, Vector2(4, h)), Color(col, alpha))
	ci.draw_multiline_string(font, pos + Vector2(12, 5.0 + font.get_ascent(Style.SMALL)), s, HORIZONTAL_ALIGNMENT_LEFT, width - 20.0, Style.SMALL, -1, Color(Style.TEXT, alpha))
	return h
