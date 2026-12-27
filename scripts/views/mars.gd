extends "res://scripts/views/view.gd"
## Die Marsstadt auf rotem Boden: wo Eis liegt, welche Felder eine Kuppel abdeckt und wann wieder etwas zum Mars fliegt.
##
## Helle Flecken im Boden sind Eis, die Kristalle am unteren Rand eines Felds zählen, wie viel. Um eine Kuppel leuchtet der Boden,
## den sie abdeckt. Ohne Strom bleibt nur ein gestrichelter Rand.

const Mars = preload("res://scripts/projects/mars.gd")

const WARM := Color(Style.SUN, 0.2)
const RIM := Color(Craft.GLASS, 0.85)


func rows() -> Array:
	return [["frei", "Strom übrig"], ["platz", "Plätze"], ["docks", "Landefelder"], ["wissen", "Wissen/Woche"], ["geld", "€/Woche"]]


func words() -> Dictionary:
	return super.words().merged({"unterwegs": "gelandet, der Rover holt es", "blocked": "Noch kein Halt: erst muss stehen, woran es hängt"}, true)


## Was unter dem gewählten Feld liegt. Beim Aussuchen und Versetzen sagt er, was dem Modul hier fehlt.
func hint(y) -> String:
	var st: Mars = y.st()
	var ice := st.ice_at(y.at)
	if y.mode in ["wahl", "greifen"]:
		var m := Project.find_at(y.preview(), y.at)
		if m.get("type", "") in Mars.NEEDS_ICE and ice == 0:
			return "Hier liegt kein Eis. Stellt das Modul auf ein Feld mit hellem Boden."
		if m.get("type", "") in Mars.NEEDS_DOME and not st.covered(y.preview(), y.at, st.measure(y.preview())["dark"]):
			return "Hier ist es zu kalt: Daneben muss eine Kuppel mit Strom stehen."
		return super.hint(y)
	if ice > 0:
		return "Hier liegt Eis für %d Fusionstreibstoff je Woche. Dafür braucht ihr einen Eisbohrer und ein Fusionswerk." % ice
	return "Helle Flecken sind Eis. Eine Kuppel hält die vier Felder neben sich warm: Nur dort kann man wohnen und gärtnern."


## Eine Kuppel hilft allem, was sie warm hält.
func bond(st: Project, a: Dictionary, b: Dictionary) -> int:
	for k in [[a["type"], b["type"]], [b["type"], a["type"]]]:
		if k[0] in Mars.DOMES and k[1] in Mars.NEEDS_DOME:
			return 1
	return super.bond(st, a, b)


## Unter der Tabelle: wann es zum Mars geht, wie weit Suche oder Fabrik sind, der Sturm und der Fusionstreibstoff.
func foot(y, r: Rect2, _now: Dictionary, _then: Dictionary) -> void:
	var st: Mars = y.st()
	var camp = y.hangar.view.camp
	var open := st.window_open(camp.week)
	Symbols.draw(y.ci, "haken" if open else "hinweis", r.position + Vector2(6, 13), 5.0, Style.GOOD if open else Style.DIM)
	W.slim(y.ci, r.position + Vector2(17, 18), window_text(st, camp), Style.SMALL, Style.GOOD if open else Style.DIM, r.size.x - 17.0)
	var work := progress(st)
	if not work.is_empty():
		W.slim(y.ci, r.position + Vector2(0, 37), "%s: %d %%" % [work[0], roundi(work[1] * 100.0)], Style.SMALL, Style.TEXT, r.size.x)
		W.bar(y.ci, Rect2(r.position + Vector2(0, 42), Vector2(r.size.x, 6)), work[1], Style.GOLD)
	W.para(y.ci, Vector2(r.position.x, r.end.y - 41.0), r.size.x, city_text(st, camp), Style.BAD if st.storm() else Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)


func window_text(st: Mars, camp) -> String:
	if st.window_open(camp.week):
		return "Flug zum Mars: diese Woche"
	var next := st.next_window(camp.week)
	return "Flug zum Mars: erst Woche %d" % next if next <= camp.WEEKS else "Kein Flug zum Mars mehr"


## Was hier Woche für Woche wächst: [Name, Anteil], [] wenn nichts.
func progress(st: Mars) -> Array:
	if st.modules.any(func(m: Dictionary) -> bool: return m["type"] == "baufabrik"):
		return ["Baufabrik baut", st.growth]
	if st.search > 0.0 or st.modules.any(func(m: Dictionary) -> bool: return m["type"] == "eislabor"):
		return ["Suche nach Leben", st.search]
	return []


func city_text(st: Mars, camp) -> String:
	if st.storm():
		return "Staubsturm: noch %d Woche%s, %s" % [st.storm_left, "" if st.storm_left == 1 else "n", "alles bringt das Doppelte" if st.storm_factor() > 1.0 else "alles ist abgeschaltet"]
	return "Linien: %d. Fusionstreibstoff je Woche: %d" % [st.lines, st.fusion_rate(camp)]


# --- Der Bauplatz ------------------------------------------------------------------------

## Roter Boden mit Dünen und Steinen, darin die hellen Stellen mit Eis. Alles hängt an festen Zahlen und bleibt stehen.
func background(y, grid: Rect2) -> void:
	var ci: CanvasItem = y.ci
	ci.draw_rect(grid, Style.MARS_FAR.darkened(0.12))
	for i in 11:
		var pts := PackedVector2Array()
		for k in 33:
			var x := k / 32.0
			pts.append(Vector2(grid.position.x + x * grid.size.x, clampf(grid.position.y + (i + 0.6) * grid.size.y / 11.0 + 7.0 * sin(x * 9.0 + i * 1.7) + 4.0 * sin(x * 21.0 + i), grid.position.y + 1.0, grid.end.y - 1.0)))
		ci.draw_polyline(pts, Color(Style.MARS_GROUND, 0.55), 2.0 + i % 3)
	for i in 26:
		var h := absi(hash(i * 53 + 19))
		var at := grid.position + Vector2(6.0 + h % int(grid.size.x - 12.0), 6.0 + (h >> 11) % int(grid.size.y - 12.0))
		ci.draw_circle(at, 1.5 + (h >> 20) % 3, Style.MARS_FAR.darkened(0.4))
	for c: Vector2i in Mars.ICE:
		_draw_ice(ci, box(grid.position, c), c)


## Eine helle, kantige Fläche im Boden.
func _draw_ice(ci: CanvasItem, r: Rect2, c: Vector2i) -> void:
	for ring: Array in [[0.5, Color(Style.SEA, 0.55)], [0.4, Style.AIR_GLOW.lightened(0.25)]]:
		var pts := PackedVector2Array()
		for k in 11:
			pts.append(r.get_center() + Vector2.from_angle(TAU * k / 11.0) * FIELD * ring[0] * (0.78 + 0.02 * (absi(hash([c, k])) % 11)))
		ci.draw_colored_polygon(pts, ring[1])
	for k in 3:
		var from := r.get_center() + Vector2(-13.0 + 9.0 * k, 9.0 - (absi(hash([c, k, 3])) % 9))
		ci.draw_line(from, from + Vector2(7, -9), Color(1, 1, 1, 0.5), 1.5)


## Das Licht der Kuppeln, dann Röhren zwischen den Modulen, danach die Module selbst.
func modules(y, grid: Rect2, list: Array, dark: Array) -> void:
	_draw_domes(y, grid, list, dark)
	for m in list:
		for e in y.st().shared_edges(list, m):
			y.ci.draw_line(box(grid.position, Project.cell(m)).get_center(), box(grid.position, Project.cell(e[1])).get_center(), Craft.DARK, 10.0)
	super.modules(y, grid, list, dark)


## Was eine Kuppel abdeckt, leuchtet mit ihr zusammen als eine Fläche. Der Rand läuft außen herum.
func _draw_domes(y, grid: Rect2, list: Array, dark: Array) -> void:
	for lit: bool in [false, true]:
		var cells := {}
		for m in list:
			if m["type"] in Mars.DOMES and (not m["uid"] in dark) == lit:
				cells[Project.cell(m)] = true
				for c: Vector2i in y.st().dome_cells(Project.cell(m)):
					cells[c] = true
		for c: Vector2i in cells:
			var r := box(grid.position, c)
			if lit:
				y.ci.draw_rect(r, WARM)
			for d: Vector2i in Project.DIRS:
				if cells.has(c + d):
					continue
				var mid := r.get_center() + Vector2(d) * (FIELD * 0.5 - 1.0)
				var half := Vector2(d).orthogonal() * FIELD * 0.5
				if lit:
					y.ci.draw_line(mid - half, mid + half, RIM, 2.0)
				else:
					y.ci.draw_dashed_line(mid - half, mid + half, Color(Style.SNOW, 0.5), 1.0, 4.0)


## Kristalle zählen das Eis, auch wenn darüber etwas steht. Wem hier Eis oder Wärme fehlt, trägt ein Zeichen. Dazu Rover und Staub.
func marks(y, grid: Rect2, list: Array, then: Dictionary) -> void:
	var ci: CanvasItem = y.ci
	for c: Vector2i in Mars.ICE:
		var r := box(grid.position, c)
		for k in Mars.ICE[c]:
			var at := Vector2(r.get_center().x + 12.0 * (k - (Mars.ICE[c] - 1) * 0.5), r.end.y - 7.0)
			ci.draw_circle(at, 6.0, Style.BACK)
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -5), at + Vector2(3.5, 0), at + Vector2(0, 5), at + Vector2(-3.5, 0)]), Craft.GLASS)
	for m in list:
		var r := box(grid.position, Project.cell(m))
		if not m["uid"] in then["dark"] and (m["uid"] in then["draussen"] or m["type"] in Mars.NEEDS_ICE and y.st().ice_at(Project.cell(m)) == 0):
			Symbols.draw(ci, "warnung", r.position + Vector2(FIELD - 11.0, 10), 7.0, Style.GOLD)
		if m["state"] == "unterwegs":
			var c := r.position + Vector2(15, 12)
			ci.draw_rect(Rect2(c - Vector2(9, 4), Vector2(18, 7)), Style.GOLD)
			ci.draw_rect(Rect2(c + Vector2(2, -9), Vector2(6, 5)), Craft.GLASS)
			for w in [-6.0, 0.0, 6.0]:
				ci.draw_circle(c + Vector2(w, 5), 3.0, Craft.DARK)
	if y.st().storm():
		for i in 40:
			var h := absi(hash(i * 41 + 3))
			var x := 4.0 + h % int(grid.size.x - 60.0)
			var line := grid.position.y + 4.0 + (h >> 10) % int(grid.size.y - 8.0)
			ci.draw_line(Vector2(grid.position.x + x, line), Vector2(grid.position.x + x + 20.0 + h % 32, line), Color(Style.MARS_GLOW, 0.35), 1.0 + h % 2)


# --- Die Module, in Metern um die Mitte ---------------------------------------------

## Was es nur hier gibt. Alles andere sieht aus wie an der Station.
func module(ci: CanvasItem, type: String, paint: Color, lit := true) -> void:
	match type:
		"kern": _lander(ci, paint, lit)
		"kuppel": _dome(ci, paint, lit, false)
		"stadtkuppel": _dome(ci, paint, lit, true)
		"bohrer": _drill(ci, paint, lit)
		"fusionswerk": _reactor(ci, paint, lit)
		"eislabor": _ice_lab(ci, paint, lit)
		"baufabrik": _factory(ci, paint, lit)
		_: super(ci, type, paint, lit)


static func _glow(lit: bool, col: Color) -> Color:
	return col if lit else Craft.DARK.darkened(0.3)


## Landestation: ein Lander auf vier Beinen mit Tank, Fenstern und Antenne.
func _lander(ci: CanvasItem, paint: Color, lit: bool) -> void:
	for side: float in [-1.0, 1.0]:
		ci.draw_line(Vector2(side * 1.2, 0.8), Vector2(side * 2.4, 2.4), Craft.SHADE, 0.35)
		ci.draw_rect(Rect2(side * 2.35 - 0.45, 2.3, 0.9, 0.3), Craft.DARK)
		ci.draw_circle(Vector2(side * 1.75, 0.7), 0.7, Craft.FOIL)
	Craft._hull(ci, Rect2(-1.6, -1.5, 3.2, 3.2))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-1.6, -1.5), Vector2(-0.8, -2.4), Vector2(0.8, -2.4), Vector2(1.6, -1.5)]), Craft.SHADE)
	ci.draw_rect(Rect2(-1.6, 0.6, 3.2, 0.5), paint)
	for x in [-0.75, 0.75]:
		ci.draw_circle(Vector2(x, -0.5), 0.5, Craft.DARK)
		ci.draw_circle(Vector2(x, -0.5), 0.36, _glow(lit, Craft.LAMP))
	ci.draw_line(Vector2(0.4, -2.4), Vector2(1.5, -2.7), Craft.SHADE, 0.16)
	ci.draw_circle(Vector2(1.6, -2.6), 0.22, _glow(lit, Style.BAD))


## Kuppel mit Bäumen, die große hat dazu Häuser und reicht über das ganze Feld.
func _dome(ci: CanvasItem, paint: Color, lit: bool, city: bool) -> void:
	var wide := 2.7 if city else 2.3
	var tall := 3.9 if city else 2.8
	var pts := PackedVector2Array()
	for i in 25:
		pts.append(Vector2(0, 1.6) + Vector2.from_angle(PI + PI * i / 24.0) * Vector2(wide, tall))
	ci.draw_colored_polygon(pts, Color(Style.SUN, 0.45) if lit else Craft.DARK.darkened(0.2))
	if city:
		for h in [[-1.7, 1.5], [-0.9, 2.5], [0.1, 1.9], [1.0, 1.2]]:
			ci.draw_rect(Rect2(h[0], 1.6 - h[1], 0.7, h[1]), Craft.HULL if lit else Craft.SHADE.darkened(0.4))
			for k in int(h[1] / 0.6):
				ci.draw_rect(Rect2(h[0] + 0.2, 1.75 - h[1] + k * 0.6, 0.3, 0.3), _glow(lit, Style.FLAME))
	for t in ([[2.1, 0.45], [-2.0, 0.35]] if city else [[-1.0, 0.75], [0.3, 0.95], [1.3, 0.6]]):
		ci.draw_line(Vector2(t[0], 1.6), Vector2(t[0], 1.0), Style.SHADE_WOOD, 0.2)
		ci.draw_circle(Vector2(t[0], 0.9 - t[1] * 0.4), t[1], Style.GRASS if lit else Style.FOREST.darkened(0.4))
	ci.draw_polyline(pts, Craft.GLASS if lit else Craft.SHADE.darkened(0.3), 0.18)
	for k: float in [-0.5, 0.5]:
		var rib := PackedVector2Array()
		for i in 13:
			rib.append(Vector2(0, 1.6) + Vector2(k * wide * cos(PI * 0.5 * i / 12.0), -tall * sin(PI * 0.5 * i / 12.0)))
		ci.draw_polyline(rib, Color(Craft.GLASS, 0.5), 0.1)
	ci.draw_rect(Rect2(-2.7, 1.6, 5.4, 1.0), Craft.SHADE)
	ci.draw_rect(Rect2(-2.7, 1.85, 5.4, 0.45), paint)


## Eisbohrer: Gestänge im Turm, unten steckt der Bohrkopf im Eis.
func _drill(ci: CanvasItem, paint: Color, lit: bool) -> void:
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-1.5, 2.7), Vector2(-1.1, 1.5), Vector2(1.0, 1.4), Vector2(1.6, 2.7)]), Craft.GLASS)
	for side: float in [-1.0, 1.0]:
		ci.draw_line(Vector2(side * 1.9, 1.7), Vector2(side * 0.5, -2.5), Craft.SHADE, 0.35)
	for k in 3:
		var y := 1.0 - k * 1.2
		ci.draw_line(Vector2(-1.7 + k * 0.38, y), Vector2(1.7 - k * 0.38, y), Craft.SHADE.darkened(0.2), 0.2)
	ci.draw_rect(Rect2(-0.8, -2.7, 1.6, 0.5), Craft.HULL)
	ci.draw_line(Vector2(0, -2.2), Vector2(0, 1.4), Craft.FOIL, 0.4)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.5, 1.3), Vector2(0.5, 1.3), Vector2(0, 2.4)]), Craft.DARK)
	Craft._hull(ci, Rect2(-2.7, 0.2, 1.7, 1.6))
	ci.draw_rect(Rect2(-2.7, 1.2, 1.7, 0.4), paint)
	ci.draw_rect(Rect2(-2.3, 0.5, 0.9, 0.5), _glow(lit, Craft.LAMP))


## Fusionswerk: ein Ring aus Magneten um das leuchtende Plasma, rechts der Tank.
func _reactor(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.5, 5.4, 5.1))
	ci.draw_circle(Vector2(-0.7, -0.4), 1.85, Craft.DARK)
	ci.draw_arc(Vector2(-0.7, -0.4), 1.25, 0, TAU, 28, _glow(lit, Style.TARGET), 0.75)
	ci.draw_arc(Vector2(-0.7, -0.4), 1.25, 0, TAU, 28, _glow(lit, Color.WHITE), 0.25)
	for i in 8:
		var d := Vector2.from_angle(TAU * i / 8.0)
		ci.draw_line(Vector2(-0.7, -0.4) + d * 0.75, Vector2(-0.7, -0.4) + d * 1.85, Craft.SHADE, 0.25)
	ci.draw_rect(Rect2(1.5, -2.0, 0.9, 3.2), Craft.FOIL)
	ci.draw_circle(Vector2(1.95, -1.4), 0.26, _glow(lit, Style.GOOD))
	ci.draw_rect(Rect2(-2.7, 1.9, 5.4, 0.45), paint)


## Eislabor: Links hängt der Bohrkern aus Eis, rechts leuchtet, was darin gefunden wird.
func _ice_lab(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.4, 5.4, 5.0))
	ci.draw_rect(Rect2(-2.2, -2.0, 1.5, 3.6), Craft.DARK)
	ci.draw_rect(Rect2(-1.8, -1.8, 0.7, 3.2), Craft.GLASS if lit else Craft.GLASS.darkened(0.55))
	for y in [-0.9, 0.0, 0.8]:
		ci.draw_line(Vector2(-1.8, y), Vector2(-1.1, y - 0.3), Style.SEA, 0.14)
	ci.draw_circle(Vector2(1.0, -0.3), 1.45, Craft.DARK)
	ci.draw_circle(Vector2(1.0, -0.3), 1.2, _glow(lit, Style.WISSEN.darkened(0.35)))
	for b in [[0.6, -0.6, 0.34], [1.45, -0.2, 0.26], [0.85, 0.35, 0.22]]:
		ci.draw_circle(Vector2(b[0], b[1]), b[2], _glow(lit, Style.GOOD))
		ci.draw_circle(Vector2(b[0], b[1]), b[2] * 0.4, Craft.DARK)
	ci.draw_rect(Rect2(-2.7, 1.9, 5.4, 0.45), paint)


## Baufabrik: Ein Greifarm setzt das nächste Modul aufs Band.
func _factory(ci: CanvasItem, paint: Color, lit: bool) -> void:
	ci.draw_rect(Rect2(-2.7, -1.6, 5.4, 4.2), Craft.SHADE.darkened(0.4))
	for i in 3:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.7 + i * 1.8, -1.6), Vector2(-2.7 + i * 1.8, -2.6), Vector2(-0.9 + i * 1.8, -1.6)]), Craft.HULL)
	ci.draw_polyline(PackedVector2Array([Vector2(-2.0, 1.2), Vector2(-1.7, -0.6), Vector2(-0.1, -1.0), Vector2(0.5, -0.4)]), Style.GOLD, 0.4)
	ci.draw_circle(Vector2(-1.7, -0.6), 0.35, Craft.DARK)
	ci.draw_rect(Rect2(-0.2, -0.3, 1.9, 1.4), Craft.HULL)
	ci.draw_rect(Rect2(0.1, 0.0, 0.6, 0.5), _glow(lit, Craft.LAMP))
	ci.draw_rect(Rect2(0.9, 0.0, 0.5, 0.5), _glow(lit, Craft.LAMP))
	ci.draw_circle(Vector2(2.2, -0.9), 0.3, _glow(lit, Style.FLAME))
	ci.draw_rect(Rect2(-2.7, 1.2, 5.4, 0.5), Craft.DARK)
	for i in 6:
		ci.draw_circle(Vector2(-2.3 + i * 0.92, 1.45), 0.2, Craft.SHADE)
	ci.draw_rect(Rect2(-2.7, 1.95, 5.4, 0.45), paint)
