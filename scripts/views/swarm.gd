extends "res://scripts/views/view.gd"
## Der Raum um die Sonne: Oben brennt sie, das Licht fällt in Bahnen nach unten, und hinter jedem Modul wird die Bahn dunkler.
##
## Auf jeder Gruppe Spiegel steht unten ihr Strom und oben, wie viel Licht sie bekommt, wenn es nicht 100 % sind.
## Tausende Spiegel sind ein Bild aus höchstens DOTS[-1] kleinen Scheiben, in einem Zug gezeichnet. So bleibt es flüssig.

const Swarm = preload("res://scripts/projects/swarm.gd")
const Goods = preload("res://scripts/goods.gd")

const DOTS := [5, 8, 12, 17, 23, 30, 38]   # so viele Scheiben zeigt eine Gruppe je nach Größe, siehe Swarm.step_of()
const GLOW := 0.3                   # so hell leuchtet eine Lichtbahn in vollem Licht, direkt an der Sonne
const RIM := 12.0                   # so weit ragt die Sonne in der Mitte ins Bild, in Pixeln


func rows() -> Array:
	return [["frei", "Strom übrig"], ["platz", "Plätze"], ["docks", "Docks"], ["wissen", "Wissen/Woche"], ["geld", "€/Woche"]]


func words() -> Dictionary:
	return super.words().merged({"gebaut": "ausgesetzt"}, true)


## Was die Sonne auf dem gewählten Feld bringt. Bei Spiegeln steht dort alles, was ihren Strom ausmacht.
func hint(y) -> String:
	var st: Swarm = y.st()
	var list: Array = y.preview()
	var m := Project.find_at(list, y.at)
	if m.get("type", "") == Swarm.MIRROR:
		var told := "%d Spiegel, %d %% Licht: %d Strom." % [roundi(Swarm.size_of(Swarm.step_of(list, m)) * m.get("whole", 1.0)), percent(st, list, m), st.mirror_power(list, m)]
		if st.light_at(list, y.at) < 1.0:
			return told + " " + "Der Schatten kostet %d %%." % roundi((1.0 - st.light_at(list, y.at)) * 100.0)
		return told + " " + ("Haltet die Felder darüber frei." if m["state"] == "gebaut" else "Näher an der Sonne ausgesetzt wären es mehr.")
	if y.mode in ["wahl", "greifen"]:
		var behind := shaded(list, y.at)
		if behind > 0:
			return "Das Modul nimmt %d Gruppe%s Spiegel darunter Licht weg." % [behind, "" if behind == 1 else "n"]
		return super.hint(y)
	if m.is_empty():
		return "Hier kommen %d %% Licht an. Links und rechts geht es rundherum: Der Rand gehört zusammen." % roundi(st.light_at(list, y.at) * 100.0)
	return "Nur Spiegel brauchen Licht. Alles andere steht am besten unter ihnen, im Schatten."


## So viele Gruppen Spiegel stehen hinter diesem Feld.
static func shaded(list: Array, c: Vector2i) -> int:
	return list.filter(func(m: Dictionary) -> bool: return m["type"] == Swarm.MIRROR and m["x"] == c.x and m["y"] > c.y).size()


## Licht einer Gruppe in Prozent, ganz nah an der Sonne ausgesetzt sind es bis zu 200.
static func percent(st: Swarm, list: Array, m: Dictionary) -> int:
	return roundi(st.light_at(list, Project.cell(m)) * (1.0 + Swarm.CLOSE_BONUS * m.get("close", 0.0)) * 100.0)


## Unter der Tabelle: was der übrige Strom bringt, wie groß der Schwarm ist und was gerade los ist.
func foot(y, r: Rect2, _now: Dictionary, then: Dictionary) -> void:
	var st: Swarm = y.st()
	var used: bool = not then["rest"].is_empty()
	Symbols.draw(y.ci, "haken" if used else "hinweis", r.position + Vector2(6, 13), 5.0, Style.GOOD if used else Style.DIM)
	W.slim(y.ci, r.position + Vector2(17, 18), spare_text(then), Style.SMALL, Style.GOOD if used else Style.DIM, r.size.x - 17.0)
	W.slim(y.ci, r.position + Vector2(0, 37), "%s Spiegel, die nächste Gruppe: %s" % [W.number(st.mirrors()), W.number(st.batch())], Style.SMALL, Style.TEXT, r.size.x)
	W.para(y.ci, Vector2(r.position.x, r.end.y - 41.0), r.size.x, news_text(st), Style.GOLD if st.lent > 0 else Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)


static func spare_text(then: Dictionary) -> String:
	if then["rest"].is_empty():
		return "Übriger Strom bringt noch nichts" if then["frei"] > 0 else "Kein Strom übrig"
	return "Übriger Strom: +%d Wissen" % then["rest"][2] if then["rest"][1] == "wissen" else "Übriger Strom: +%d €" % then["rest"][2]


func news_text(st: Swarm) -> String:
	if st.lent > 0:
		return "Der Strom wärmt die Erde: noch %d Woche%s ohne Ertrag" % [st.lent, "" if st.lent == 1 else "n"]
	if st.chain_alone() != "":
		return "Linien: %d. Ohne Leute läuft: %s" % [st.lines, Goods.LIST[st.chain_alone()]["name"]]
	return line_note(st)


## Ist der Schwarm fertig, meldet man an der Sammelstation eine neue Wahl für die Kette ohne Leute an.
func actions(y, m: Dictionary) -> Array:
	var out := super.actions(y, m)
	var st: Swarm = y.st()
	if st.is_core(m["uid"]) and st.chain_alone() != "":
		out.append(["Neue Kette", func() -> void: y._answer(st.ask_again(), "Am Montag wählt ihr, welche Kette ohne Leute läuft")])
	return out


# --- Der Bauplatz ------------------------------------------------------------------------

## Sterne, darüber die Lichtbahnen und ganz oben der Rand der Sonne.
func background(y, grid: Rect2) -> void:
	super.background(y, grid)
	var ci: CanvasItem = y.ci
	var st: Swarm = y.st()
	var list: Array = y.preview()
	for x in st.cols:
		for row in st.rows:
			var c := Vector2i(x, row)
			var r := box(grid.position, c)
			var far := 1.0 - 0.14 * row
			var light := GLOW * st.light_at(list, c)
			var top := Color(Style.SUN_GLOW, light * far)
			var low := Color(Style.SUN_GLOW, light * (far - 0.14))
			ci.draw_polygon(PackedVector2Array([r.position + Vector2(1, 0), Vector2(r.end.x - 1.0, r.position.y), r.end - Vector2(1, 0), Vector2(r.position.x + 1.0, r.end.y)]), PackedColorArray([top, top, low, low]))
	var edge := _limb(grid, RIM)
	for halo: Array in [[14.0, 0.12], [7.0, 0.25]]:
		ci.draw_colored_polygon(_limb(grid, RIM + halo[0]), Color(Style.SUN_GLOW, halo[1]))
	ci.draw_colored_polygon(edge, Style.SUN)
	# Kleine Pfeile: Der linke und der rechte Rand gehören zusammen
	for side: float in [-1.0, 1.0]:
		var x := grid.position.x + 3.0 if side < 0.0 else grid.end.x - 3.0
		for row in st.rows:
			var mid := Vector2(x, grid.position.y + (row + 0.5) * FIELD)
			ci.draw_polyline(PackedVector2Array([mid + Vector2(-side * 4.0, -4), mid, mid + Vector2(-side * 4.0, 4)]), Color(Style.SUN_GLOW, 0.6), 1.5)


## Der untere Rand der Sonne, in der Mitte deep Pixel tief.
static func _limb(grid: Rect2, deep: float) -> PackedVector2Array:
	var pts := PackedVector2Array([grid.position])
	for i in 25:
		var t := i / 24.0
		pts.append(grid.position + Vector2(t * grid.size.x, deep * (1.0 - 0.7 * pow(2.0 * t - 1.0, 2.0))))
	pts.append(Vector2(grid.end.x, grid.position.y))
	return pts


## Die Gruppen sind verschieden groß, das weiß nur der Grundriss.
func modules(y, grid: Rect2, list: Array, dark: Array) -> void:
	super.modules(y, grid, list.filter(func(m: Dictionary) -> bool: return m["type"] != Swarm.MIRROR), dark)
	var k := FIELD / Project.CELL
	for m in list:
		if m["type"] != Swarm.MIRROR:
			continue
		y.ci.draw_set_transform(box(grid.position, Project.cell(m)).get_center(), 0.0, Vector2(k, k))
		group(y.ci, Swarm.step_of(list, m), Craft.PAINT[m["color"]], y.st().light_at(list, Project.cell(m)), m.get("whole", 1.0))
	y.ci.draw_set_transform(Vector2.ZERO)


## Strom und Licht jeder Gruppe, dazu wer wen stört. Hier berühren sich die Module nicht, deshalb zeichnet der Editor das nicht selbst.
func marks(y, grid: Rect2, list: Array, _then: Dictionary) -> void:
	var ci: CanvasItem = y.ci
	var st: Swarm = y.st()
	for m in list:
		var r := box(grid.position, Project.cell(m))
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var o := Project.find_at(list, st.wrap_cell(Project.cell(m) + d))
			if not o.is_empty() and bond(st, m, o) != 0:
				_bond_sign(ci, (r.get_center() + Vector2(d) * FIELD * 0.5).min(grid.end - Vector2(9, 9)), bond(st, m, o))
		if m["type"] != Swarm.MIRROR:
			continue
		var power := str(st.mirror_power(list, m))
		var wide := 14.0 + W.text_width(power, Style.SMALL)
		ci.draw_rect(Rect2(r.position.x + 2.0, r.end.y - 18.0, wide + 2.0, 16), Color(Style.BACK, 0.85))
		_bolt(ci, Vector2(r.position.x + 8.0, r.end.y - 10.0), Style.GOLD)
		W.text(ci, Vector2(r.position.x + 14.0, r.end.y - 5.0), power, Style.SMALL, Style.TEXT)
		var light := percent(st, list, m)
		if light != 100:
			var s := "%d%%" % light
			var w := W.text_width(s, Style.SMALL) + 4.0
			ci.draw_rect(Rect2(r.end.x - 2.0 - w, r.position.y + 2.0, w, 16), Color(Style.BACK, 0.85))
			W.text(ci, Vector2(r.end.x - w, r.position.y + 15.0), s, Style.SMALL, Style.BAD if light < 100 else Style.GOLD)


static func _bolt(ci: CanvasItem, c: Vector2, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(1.5, -6), c + Vector2(-3.5, 1), c + Vector2(-0.5, 1), c + Vector2(-1.5, 6), c + Vector2(3.5, -1), c + Vector2(0.5, -1)]), col)


static func _bond_sign(ci: CanvasItem, p: Vector2, kind: int) -> void:
	var col := Style.GOOD if kind > 0 else Style.BAD
	ci.draw_circle(p, 8.0, Style.BACK)
	ci.draw_arc(p, 8.0, 0, TAU, 24, col, 1.5)
	Symbols.draw(ci, "haken" if kind > 0 else "kreuz", p, 4.5, col)


# --- Die Module, in Metern um die Mitte ---------------------------------------------

func module(ci: CanvasItem, type: String, paint: Color, lit := true) -> void:
	match type:
		"kern": _collector(ci, paint, lit)
		"spiegel": group(ci, 2, paint, 1.0 if lit else 0.0)
		"sender": _dish(ci, paint, lit)
		"teleskop": _telescope(ci, paint, lit)
		"erdsender": _beamer(ci, paint, lit)
		"lichtstadt": _city(ci, paint, lit)
		_: super(ci, type, paint, lit)


static func _glow(lit: bool, col: Color) -> Color:
	return col if lit else Craft.DARK.darkened(0.3)


## Eine Gruppe Spiegel: step wie Swarm.step_of(), light 0 bis 1 macht sie hell, whole lässt verbrannte dunkel zurück.
## Alle Scheiben einer Farbe sind ein einziger Zeichenbefehl.
static func group(ci: CanvasItem, step: int, paint: Color, light := 1.0, whole := 1.0) -> void:
	var n: int = DOTS[clampi(step, 0, DOTS.size() - 1)]
	var size := 1.25 if n < 9 else 0.95 if n < 18 else 0.72
	var good := PackedVector2Array()
	var shine := PackedVector2Array()
	var burnt := PackedVector2Array()
	for i in n:
		# Sonnenblumenmuster: füllt den Kreis gleichmäßig, egal wie viele es sind
		var c := Vector2.from_angle(i * 2.39996) * 2.35 * sqrt((i + 0.5) / n)
		var from := c + Vector2(-size * 0.5, 0.12)
		var to := c + Vector2(size * 0.5, -0.12)
		if i >= roundi(n * whole):
			burnt.append_array([from, to])
			continue
		good.append_array([from, to])
		shine.append_array([from + Vector2(size * 0.15, -size * 0.18), to - Vector2(size * 0.35, size * 0.18)])
	ci.draw_circle(Vector2.ZERO, 0.4, paint)
	if not burnt.is_empty():
		ci.draw_multiline(burnt, Craft.DARK, size * 0.45)
	if not good.is_empty():
		ci.draw_multiline(good, Craft.SHADE.darkened(0.35).lerp(Style.SUN, light), size * 0.62)
		ci.draw_multiline(shine, Color(1, 1, 1, 0.25 + 0.7 * light), size * 0.16)


## Sammelstation: eine große Schale, in der das Licht aller Spiegel ankommt.
func _collector(ci: CanvasItem, paint: Color, lit: bool) -> void:
	for side: float in [-1.0, 1.0]:
		ci.draw_rect(Rect2(side * 2.2 - 0.6, 0.7, 1.2, 1.5), Craft.CELL)
	Craft._hull(ci, Rect2(-1.6, 0.4, 3.2, 2.2))
	ci.draw_rect(Rect2(-1.6, 1.6, 3.2, 0.5), paint)
	var bowl := PackedVector2Array()
	for i in 17:
		bowl.append(Vector2(0, -1.5) + Vector2(cos(PI * i / 16.0) * 2.6, sin(PI * i / 16.0) * 2.0))
	ci.draw_colored_polygon(bowl, Craft.SHADE)
	ci.draw_circle(Vector2(0, -1.4), 0.95, Color(Style.SUN_GLOW, 0.5 if lit else 0.0))
	ci.draw_circle(Vector2(0, -1.4), 0.55, _glow(lit, Style.SUN))
	ci.draw_line(Vector2(-2.6, -1.5), Vector2(2.6, -1.5), Craft.HULL, 0.25)


## Sender: ein Mast mit schräger Schüssel.
func _dish(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.2, 0.9, 4.4, 1.7))
	ci.draw_rect(Rect2(-2.2, 1.9, 4.4, 0.45), paint)
	ci.draw_line(Vector2(0, 1.0), Vector2(0, -0.4), Craft.DARK, 0.5)
	var bowl := PackedVector2Array()
	for i in 15:
		bowl.append(Vector2(0.2, -0.9) + (Vector2(cos(PI * i / 14.0) * 1.9, sin(PI * i / 14.0) * 1.2)).rotated(0.7))
	ci.draw_colored_polygon(bowl, Craft.HULL)
	ci.draw_line(Vector2(0.2, -0.9), Vector2(1.2, -2.0), Craft.SHADE, 0.2)
	ci.draw_circle(Vector2(1.2, -2.0), 0.35, _glow(lit, Style.GOLD))


## Riesenteleskop: ein Spiegel aus sieben Sechsecken, davor der Fangspiegel.
func _telescope(ci: CanvasItem, paint: Color, lit: bool) -> void:
	ci.draw_rect(Rect2(-2.4, 2.0, 4.8, 0.6), Craft.SHADE)
	ci.draw_rect(Rect2(-2.4, 2.1, 4.8, 0.35), paint)
	for i in 7:
		var c := Vector2(0, -0.4) + (Vector2.ZERO if i == 0 else Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * 1.62)
		var hexagon := PackedVector2Array()
		for k in 6:
			hexagon.append(c + Vector2.from_angle(TAU * k / 6.0) * 0.88)
		ci.draw_colored_polygon(hexagon, Style.GOLD if lit else Craft.FOIL.darkened(0.5))
	for a: float in [-2.2, 2.2]:
		ci.draw_line(Vector2(a, 1.6), Vector2(0, -0.4), Craft.DARK, 0.16)
	ci.draw_circle(Vector2(0, -0.4), 0.42, Craft.DARK)
	ci.draw_circle(Vector2(0, -0.4), 0.22, _glow(lit, Style.WISSEN))


## Erdsender: ein Turm mit Spulen, unten geht der Strahl zur Erde.
func _beamer(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.5, -2.6, 5.0, 1.7))
	ci.draw_rect(Rect2(-2.5, -1.5, 5.0, 0.4), paint)
	for i in 3:
		var w := 1.9 - i * 0.45
		ci.draw_rect(Rect2(-w, -0.8 + i * 0.75, w * 2.0, 0.5), Craft.FOIL)
	if lit:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.5, 1.4), Vector2(0.5, 1.4), Vector2(1.5, 2.8), Vector2(-1.5, 2.8)]), Color(Style.SUN, 0.75))
	ci.draw_circle(Vector2(0, 1.4), 0.6, Craft.DARK)
	ci.draw_circle(Vector2(0, 1.4), 0.38, _glow(lit, Style.SUN))


## Schwebende Stadt: Häuser und Bäume unter einer Kuppel, darunter schwarzer Sonnenschutz.
func _city(ci: CanvasItem, paint: Color, lit: bool) -> void:
	var pts := PackedVector2Array()
	for i in 21:
		pts.append(Vector2(0, 0.9) + Vector2.from_angle(PI + PI * i / 20.0) * Vector2(2.7, 3.3))
	ci.draw_colored_polygon(pts, Color(Style.SKY, 0.45) if lit else Craft.DARK.darkened(0.2))
	for h in [[-1.9, 1.3], [-1.0, 2.3], [0.0, 1.8], [0.9, 2.5]]:
		ci.draw_rect(Rect2(h[0], 0.9 - h[1], 0.7, h[1]), Craft.HULL if lit else Craft.SHADE.darkened(0.4))
		for k in int(h[1] / 0.6):
			ci.draw_rect(Rect2(h[0] + 0.2, 1.05 - h[1] + k * 0.6, 0.3, 0.3), _glow(lit, Style.FLAME))
	ci.draw_circle(Vector2(2.0, 0.5), 0.45, Style.GRASS if lit else Style.FOREST.darkened(0.4))
	ci.draw_polyline(pts, Craft.GLASS if lit else Craft.SHADE.darkened(0.3), 0.18)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.8, 0.9), Vector2(2.8, 0.9), Vector2(1.5, 2.5), Vector2(-1.5, 2.5)]), Craft.DARK)
	ci.draw_rect(Rect2(-2.6, 1.1, 5.2, 0.4), paint)
