extends RefCounted
## Abrechnung nach dem Flug: links die Rakete, rechts was der Flug gebracht hat, mit Summe. Zeichnet auf view.

const Parts = preload("res://scripts/parts.gd")
const Art = preload("res://scripts/art.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Controls = preload("res://scripts/controls.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Messages = preload("res://scripts/messages.gd")
const Tex = preload("res://scripts/textures.gd")
const W = preload("res://scripts/widgets.gd")

const LEFT := 184.0                 # Breite der linken Spalte mit Rakete und Meldungen
const TOP := 112.0
const BOTTOM := 128.0               # unten: Tage und Knöpfe
const EDGE := 20.0
const WIDE := 116.0                 # so viel Platz muss unter den Beträgen frei sein, damit die Meldungen dort stehen

var view                            # player_view.gd (ohne Typ wegen gegenseitigem Laden)
var rows: Array = []                # gezeichnete Beträge [Geld, Wissen, y] je Zeile, für den Test
var total := [0, 0]                 # gezeichnete Summe


## Zerlegt "+80 €  +5 Wissen" in [Geld, Wissen]. Leer, wenn die Zeile keinen Betrag nennt.
static func amounts(s: String) -> Array:
	var out := [0, 0]
	for part in s.split("  ", false):
		if part.ends_with(" €"):
			out[0] = int(part.trim_suffix(" €"))
		elif part.ends_with(" Wissen") and part[0] in "+-":
			out[1] = int(part.trim_suffix(" Wissen"))
		else:
			return []
	return out


func draw() -> void:
	rows.clear()
	var size: Vector2 = view.size
	view.draw_rect(Rect2(Vector2.ZERO, size), Style.BACK)
	_draw_head(size)
	var room := Rect2(EDGE, TOP, LEFT - EDGE, size.y - TOP - BOTTOM)
	var list := Rect2(LEFT + 14.0, TOP, size.x - LEFT - 14.0 - EDGE, size.y - TOP - BOTTOM)
	# Meldungen stehen breit unter den Beträgen. Nur bei sehr langen Listen kommen sie in die Spalte unter der Rakete.
	# Das hängt allein an der Zahl der Zeilen, damit nichts springt, wenn eine Meldung kommt oder geht.
	var under := list.position.y + _lines_height(list) + 18.0
	var toasts := room.end.y + 12.0
	if list.end.y - under >= WIDE:
		_draw_toasts(Rect2(list.position.x, under, list.size.x, list.end.y - under), false)
	else:
		toasts = _draw_toasts(room, true)
	_draw_rocket(Rect2(room.position, Vector2(room.size.x, minf(minf(toasts - 12.0, room.end.y) - room.position.y, 320.0))))
	if view.simulation:
		W.para(view, list.position + Vector2(0, 8), list.size.x, "Simulatorflug: zählt nicht, kostet nichts." if view.school == null else view.school.text, Style.GOLD)
	elif view.result_lines.is_empty():
		W.para(view, list.position + Vector2(0, 8), list.size.x, "Nichts Neues erreicht. Schau auf dem Auftragsbrett vorbei!", Style.DIM)
	else:
		_draw_lines(list)
	W.text(view, Vector2(0, size.y - 84), view.day_line, 17, Style.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_draw_buttons(size)


## Erfolg grün mit Haken, Absturz rot mit Kreuz, Abbruch grau mit Quadrat.
func _draw_head(size: Vector2) -> void:
	var ship = view.ship
	var title := ""
	var col := Style.GOOD
	var kind := "haken"
	match ship.outcome:
		"crash":
			var cause: Array = view.crash_cause()
			title = cause[0] + cause[2]
			col = Style.BAD
			kind = "kreuz"
		"recovered": title = "Sicher zurück auf der Erde!"
		"moon": title = "Auf dem Mond gelandet!" if ship.crewed() else "Sonde sicher auf dem Mond gelandet!"
		"abort":
			title = "Flug abgebrochen"
			col = Style.DIM.lightened(0.3)
			kind = "stopp"
	for sc in view.flight.scenes:
		var own: Array = sc.title(ship)
		if not own.is_empty():
			title = own[0]
			col = own[1]
			kind = own[2]
	var px := Style.LARGE if W.text_width(title, Style.LARGE) < size.x - 90.0 else 22
	var w := W.text_width(title, px)
	var x := (size.x - w) * 0.5 + 16.0
	view.draw_rect(Rect2(0, 0, size.x, 92), Color(col, 0.1))
	view.draw_rect(Rect2(0, 90, size.x, 2), col)
	var c := Vector2(x - 24.0, 39.0)
	if kind == "stopp":
		view.draw_rect(Rect2(c - Vector2(8, 8), Vector2(16, 16)), col)
	else:
		Symbols.draw(view, kind, c, 10.0, col)
	W.text(view, Vector2(x, 48), title, px, col)
	W.text(view, Vector2(0, 76), "Maximale Höhe: %s" % view.dist(ship.max_alt) if not view.last else view.camp.team.projects["starship"].status(view.camp)["title"], 17, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Die Rakete, wie sie gestartet ist. Nach einem Absturz liegt sie in Teilen da.
func _draw_rocket(r: Rect2) -> void:
	if view.last and r.size.y >= 60.0:
		for sc in view.flight.scenes:
			sc.portrait(view.ship, view, r)
	if view.flown.is_empty() or r.size.y < 60.0:
		return
	var ship = view.ship
	var segs: Array = Parts.build_segments(view.flown, {})
	var tall := Parts.total_height(segs)
	var foot := (minf(r.end.y, r.position.y + 190.0) if ship.outcome == "crash" else r.end.y) - 14.0
	var mid := r.get_center().x
	if ship.outcome == "crash" and ship.burned:
		# in der Luft verglüht: keine Wiese, nur Glut hinter den verkohlten Teilen aus draw_ash()
		for p in _remains():
			var glow: float = p[2] * 1.5
			view.draw_texture_rect_region(Tex.sheet(), Rect2(p[0] - Vector2(glow, glow), Vector2(glow, glow) * 2.0), Tex.DOT, Color(Style.FLAME, 0.3))
			for k in 3:
				var h := absi(hash([p[3], k, p[0]]))
				view.draw_circle(p[0] + Vector2.from_angle(h % 628 / 100.0) * p[2] * (0.9 + (h >> 10) % 60 / 100.0), 1.0 + (h >> 18) % 3 * 0.5, Color(Style.FLAME, 0.8))
		return
	if ship.outcome in ["recovered", "moon", "crash"]:
		var ground: Color = Style.GRASS.darkened(0.15) if Bodies.LIST[ship.body]["biome"] else Bodies.LIST[ship.body]["ground"]
		view.draw_rect(Rect2(r.position.x, foot, r.size.x, 5), ground)
		view.draw_rect(Rect2(r.position.x, foot + 5.0, r.size.x, 9), ground.darkened(0.35))
	if ship.outcome == "crash":
		_draw_wreck(r, foot)
		return
	var s := minf((r.size.y - 26.0) / tall, minf(r.size.x * 0.46 / Art.half_width(segs), 34.0))
	Art.rocket(view, Vector2(mid, foot - tall * 0.5 * s), 0.0, s, segs, 0.0, 0.0, view.color)
	if ship.outcome == "abort":
		view.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y)), Color(Style.BACK, 0.45))


## Verkohlte Teile, die auseinandertreiben: [Ort, Drehung, Maßstab, Teil]. Hängt nur an der Rakete, zittert nicht.
func _remains() -> Array:
	var out: Array = []
	var ids: Array = view.flown.filter(func(id: String) -> bool: return Parts.part(id)["kind"] != "rcs")
	# feste Höhe über den Meldungen, damit nichts springt, wenn eine Meldung geht
	var r := Rect2(EDGE + 14.0, TOP + 8.0, LEFT - EDGE - 28.0, 140.0)
	var wide := 2 if ids.size() <= 6 else 3
	var down := maxi(ceili(float(ids.size()) / wide), 1)
	for i in ids.size():
		var h := absi(hash([ids[i], i]))
		var at := r.position + Vector2(r.size.x * ((i % wide + 0.5 + 0.2 * ((h >> 8) % 100 / 100.0 - 0.5)) / wide), r.size.y * (i / wide + 0.5 + 0.3 * ((h >> 16) % 100 / 100.0 - 0.5)) / down)
		var high: float = maxf(Parts.part(ids[i]).get("h", 1.0), 1.2)
		out.append([at, h % 628 / 100.0, minf(minf(r.size.y / down * 1.05, r.size.x / wide) / high, 17.0), ids[i]])
	return out


func draw_ash(ci: CanvasItem) -> void:
	if view.flown.is_empty():
		return
	for p in _remains():
		Art.piece(ci, p[0], p[1], p[2], p[3], view.color)


## Ein Haufen aus den echten Teilen, die großen unten. Die Anordnung hängt nur an der Rakete, sie zittert nicht.
func _draw_wreck(r: Rect2, foot: float) -> void:
	var ids: Array = view.flown.filter(func(id: String) -> bool: return Parts.part(id)["kind"] != "rcs")
	var big := 0.0
	for id in ids:
		big = maxf(big, Parts.part(id).get("h", 1.0))
	var s := minf(r.size.x * 0.52 / maxf(big, 2.0), 26.0)
	ids.sort_custom(func(a: String, b: String) -> bool: return Parts.part(a).get("h", 1.0) > Parts.part(b).get("h", 1.0))
	for i in ids.size():
		var h := absi(hash([ids[i], i]))
		var lies: float = Parts.part(ids[i]).get("w", 1.2) * 0.5 * s
		var turn := (PI * 0.5 + deg_to_rad(h % 50 - 25.0)) * (1.0 if h % 2 == 0 else -1.0)
		var at := Vector2(r.get_center().x + ((h >> 8) % 100 / 100.0 - 0.5) * (r.size.x * 0.5), foot - lies - (i / 3) * 0.85 * s)
		Art.piece(view, at, turn, s, ids[i], view.color)


## Farbe für eine Zeile ohne Betrag. Verlorenes und Abzüge sind schlechte Nachrichten.
static func tone(what: String, s: String) -> Color:
	if s.begins_with("verloren") or s == "ungültig" or s.begins_with("misslungen") or s.begins_with("bis Sonntag −") or what.begins_with("Zum ersten Orbit"):
		return Style.BAD
	return Style.TEXT if s.begins_with("Zweites") else Style.GOOD


func _gap(r: Rect2) -> float:
	return minf(28.0, (r.size.y - 42.0) / view.result_lines.size())


## So hoch sind die Zeilen samt Summe.
func _lines_height(r: Rect2) -> float:
	if view.simulation or view.result_lines.is_empty():
		return 30.0
	return view.result_lines.size() * _gap(r) + 40.0


## Jede Zeile bleibt stehen: Bei langen Listen werden Abstand und Schrift kleiner.
func _draw_lines(r: Rect2) -> void:
	var lines: Array = view.result_lines
	var gap := _gap(r)
	var px := 17 if gap >= 23.0 else clampi(int(gap * 0.82), 10, 15)
	var wissen_x := r.end.x
	var geld_x := r.end.x - 74.0
	for i in lines.size():
		var y := r.position.y + (i + 0.72) * gap
		if i % 2 == 0:
			view.draw_rect(Rect2(r.position.x - 6.0, r.position.y + i * gap, r.size.x + 12.0, gap), Color(1, 1, 1, 0.025))
		var s: String = lines[i][1]
		var sum := amounts(s)
		var left := r.end.x
		if not sum.is_empty():
			rows.append([sum[0], sum[1], y])
		if sum.is_empty():
			var col := tone(lines[i][0], s)
			left -= W.text_width(s, px)
			W.text(view, Vector2(left, y), s, px, col)
		else:
			if sum[1] != 0:
				left = _amount(wissen_x, y, "wissen", sum[1], px)
			if sum[0] != 0 or sum[1] == 0:
				left = _amount(geld_x, y, "geld", sum[0], px)
		var small := px
		while small > 10 and W.text_width(lines[i][0], small) > left - r.position.x - 10.0:
			small -= 1
		W.text(view, Vector2(r.position.x, y), lines[i][0], small)
	var end := r.position.y + lines.size() * gap
	total = view.earned.duplicate()
	view.draw_rect(Rect2(r.position.x - 6.0, end + 5.0, r.size.x + 12.0, 2), Style.DIM)
	W.text(view, Vector2(r.position.x, end + 31.0), "Gutgeschrieben", Style.MEDIUM)
	if view.earned[1] != 0:
		_amount(wissen_x, end + 31.0, "wissen", view.earned[1], Style.MEDIUM)
	_amount(geld_x, end + 31.0, "geld", view.earned[0], Style.MEDIUM)


## Betrag mit Vorzeichen und Symbol, rechtsbündig. Gibt die linke Kante zurück.
func _amount(right: float, y: float, kind: String, n: int, px: int) -> float:
	var s := "%+d" % n if n != 0 else "0"
	var x := right - W.value_width(s, px)
	var col: Color = Style.BAD if n < 0 else (Symbols.COLORS[kind] if n > 0 else Style.DIM)
	W.value(view, x, y, kind, s, px, col, col)
	return x


## Meldungen, das Wichtigste zuerst. Was nicht passt, wartet und rückt nach.
## column: unten in der linken Spalte, darüber bleibt Platz für die Rakete. Sonst von oben nach unten. Gibt die Oberkante zurück.
func _draw_toasts(r: Rect2, column: bool) -> float:
	var shown: Array = []
	var used := 0.0
	for m in view.messages.ordered():
		var h := ThemeDB.fallback_font.get_multiline_string_size(W.Lang.t(Messages.label(m)).replace(" €", char(0xa0) + "€"), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, Style.SMALL).y + 14.0
		m["visible"] = shown.is_empty() or used + h <= r.size.y - (150.0 if column else 0.0)
		if m["visible"]:
			used += h
			shown.append(m)
	var top := r.end.y - used if column else r.position.y
	var at := top
	for m in shown:
		at += W.toast(view, Vector2(r.position.x, at), r.size.x, Messages.label(m), view.color, clampf(m["left"], 0.0, 1.0)) + 4.0
	return top


func _draw_buttons(size: Vector2) -> void:
	var l: Dictionary = view.labels()
	var x := EDGE
	var wide := (size.x - EDGE * 2.0 - 12.0) * 0.5
	for b in [["ok", "Hangar"], ["remove", "gleiche Rakete nochmal"]]:
		if b[0] == "remove" and not view.may_repeat():
			continue
		var r := Rect2(x, size.y - 62.0, wide, 42.0)
		var kw := W.key_width(l[b[0]])
		var w := kw + 10.0 + W.text_width(b[1], Style.MEDIUM)
		W.card(view, r, false, Style.PANEL, Color(view.color, 0.7))
		W.key(view, Vector2(r.get_center().x - w * 0.5, r.position.y + 10.0), l[b[0]], 1.0, Controls.on_pad(view.player))
		W.text(view, Vector2(r.get_center().x - w * 0.5 + kw + 10.0, r.position.y + 27.0), b[1], Style.MEDIUM)
		x += wide + 12.0
