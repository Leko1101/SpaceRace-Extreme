extends RefCounted
## Zeichenbausteine für alle Ansichten. Alles wird mit _draw() auf ein CanvasItem gemalt.

const Style = preload("res://scripts/style.gd")


static func text(ci: CanvasItem, pos: Vector2, s: String, px := 16, col := Style.TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	ci.draw_string(ThemeDB.fallback_font, pos, s, align, width, px, col)


static func text_width(s: String, px: int) -> float:
	return ThemeDB.fallback_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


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
