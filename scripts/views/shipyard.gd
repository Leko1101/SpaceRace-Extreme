extends "res://scripts/views/view.gd"
## Die Raumwerft von der Seite: In der mittleren Reihe liegt das Baudock, darin wächst Woche für Woche ein Rumpf.
##
## Die Lampen am Dock zeigen, ob ein Rumpf hineinpasst: grün das freie Stück, rot, wenn es zu kurz ist.
## Module, die dann im Weg stehen, sind rot schraffiert. Den Stand des Rumpfs nennt die Zeile unter der Tabelle.

const Shipyard = preload("res://scripts/projects/shipyard.gd")

const RAIL := 5.0                   # Höhe der Schienen über und unter dem Baudock in Pixeln
const HULL_HIGH := 34.0             # so dick ist der Rumpf in Pixeln
const TAPER := 0.74                 # ab hier läuft der Rumpf zum Bug hin spitz zu, als Anteil der Länge

var _dock := Rect2()                # das Baudock auf dem Schirm, setzt background()


func rows() -> Array:
	return [["frei", "Strom übrig"], ["platz", "Plätze"], ["docks", "Docks"], ["wissen", "Wissen/Woche"], ["geld", "€/Woche"]]


func words() -> Dictionary:
	return super.words().merged({"gebaut": "angedockt", "blocked": "Noch kein Weg dorthin: erst muss der Nachbar angedockt sein"}, true)


func hint(y) -> String:
	var st: Shipyard = y.st()
	if y.mode in ["wahl", "greifen"]:
		if st.in_hull_dock(y.at) and not st.hull_fits(y.preview()):
			return "Hier steht das Modul im Weg: Im Baudock müssen %d Felder am Stück frei bleiben." % Shipyard.HULL_LENGTH
		return super.hint(y)
	if not st.hull_fits(st.modules):
		return "Das Baudock ist verstellt, so wird kein Rumpf fertig. Versetzt, was rot schraffiert ist, das kostet nichts."
	if st.in_hull_dock(y.at):
		return "Im Baudock wächst der Rumpf von Woche zu Woche. Dafür müssen %d Felder am Stück frei bleiben." % Shipyard.HULL_LENGTH
	return super.hint(y)


## Unter der Tabelle: ob ein Rumpf ins Baudock passt, wie weit er ist und was schon fertig wurde.
func foot(y, r: Rect2, _now: Dictionary, then: Dictionary) -> void:
	var st: Shipyard = y.st()
	var wide := r.size.x
	var fits: bool = then["passt"]
	var tone := Style.GOOD if fits else Style.BAD
	Symbols.draw(y.ci, "haken" if fits else "kreuz", r.position + Vector2(6, 13), 5.0, tone)
	W.slim(y.ci, r.position + Vector2(17, 18), "Baudock: %d Felder frei" % then["bucht"] if fits else "Baudock: nur %d von %d Feldern frei" % [then["bucht"], Shipyard.HULL_LENGTH], Style.SMALL, tone, wide - 17.0)
	W.slim(y.ci, r.position + Vector2(0, 37), hull_text(st, y.hangar.view.camp), Style.SMALL, Style.TEXT, wide)
	W.bar(y.ci, Rect2(r.position + Vector2(0, 42), Vector2(wide, 6)), st.hull_progress(), Style.GOLD)
	var last := "Linien: %d. " % st.lines
	last += "Erz für die Schmelze: %d" % st.ore_left() if st.ore_left() > 0 else "Erträge gelten, wenn überall jemand arbeitet."
	W.para(y.ci, Vector2(r.position.x, r.end.y - 41.0), wide, last, Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)


## Stand des Rumpfs in einer Zeile, mit den Leuten, die diese Woche dort arbeiten.
func hull_text(st: Shipyard, camp) -> String:
	var rate := st.hull_rate(st.here(camp.team.crew.staff(camp.week)), camp.team.crew)
	var nr := st.hulls + 1
	if rate <= 0.0:
		return "Rumpf %d: %d %%, steht still" % [nr, roundi(st.hull_progress() * 100.0)]
	var weeks := ceili((1.0 - st.hull_progress()) / rate - 0.001)
	return "Rumpf %d: %d %%, noch %d Woche%s" % [nr, roundi(st.hull_progress() * 100.0), weeks, "" if weeks == 1 else "n"]


# --- Der Bauplatz ------------------------------------------------------------------------

## Schienen, Lampen und der Rumpf liegen hinter den Modulen. Rechts geht es hinaus ins All.
func background(y, grid: Rect2) -> void:
	super.background(y, grid)
	var st: Shipyard = y.st()
	var ci: CanvasItem = y.ci
	var cells := st.hull_cells()
	var first := box(grid.position, cells[0])
	_dock = Rect2(first.position, Vector2(cells.size() * FIELD, FIELD))
	var list: Array = y.preview()
	var bay := st.hull_bay(list)
	var fits := st.hull_fits(list)
	ci.draw_rect(_dock, Color(Style.SEA, 0.16))
	for top in [_dock.position.y, _dock.end.y - RAIL]:
		ci.draw_rect(Rect2(_dock.position.x, top, _dock.size.x, RAIL), Craft.SHADE.darkened(0.55))
	# Greifarme alle zwei Felder halten den Rumpf
	for i in cells.size():
		var x := _dock.position.x + (i + 0.5) * FIELD
		for side: float in [-1.0, 1.0]:
			var rail := _dock.get_center().y + side * (FIELD * 0.5 - RAIL * 0.5)
			if i % 2 == 0:
				ci.draw_line(Vector2(x, rail), Vector2(x, rail - side * 7.0), Craft.SHADE.darkened(0.3), 3.0)
			ci.draw_circle(Vector2(x, rail), 2.0, (Style.GOOD if fits else Style.BAD) if cells[i] in bay else Craft.DARK)
	# Der Rumpf liegt, wo er jetzt wächst. Passt er nach dem Plan nicht mehr, bleibt er blass dort liegen.
	var place: Array = bay if fits else st.hull_bay(st.built())
	if place.size() >= Shipyard.HULL_LENGTH:
		var at := box(grid.position, place[0])
		hull(ci, Rect2(at.position.x, at.get_center().y - HULL_HIGH * 0.5, Shipyard.HULL_LENGTH * FIELD, HULL_HIGH).grow_individual(-5.0, 0.0, -5.0, 0.0), st.hull_progress(), 1.0 if fits else 0.4)


## Im Baudock nur ein leiser Punkt, sonst sähe das freie Dock aus wie lauter Lücken.
func spot(y, r: Rect2) -> void:
	if _dock.grow(1.0).encloses(r):
		y.ci.draw_circle(r.get_center(), 2.0, Style.DIM)
	else:
		super.spot(y, r)


## Halbe Dicke des Rumpfs an der Stelle t, 0 ist das Heck und 1 der Bug.
static func _girth(t: float) -> float:
	if t < 0.05:
		return 0.72
	return 1.0 if t < TAPER else maxf(0.0, 1.0 - pow((t - TAPER) / (1.0 - TAPER), 2.0))


## Umriss des Rumpfs vom Heck bis zur Stelle part.
static func _shape(r: Rect2, part: float) -> PackedVector2Array:
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	for t in [0.0, 0.049, 0.05, 0.4, TAPER, 0.8, 0.86, 0.91, 0.95, 0.98, 1.0]:
		var s := minf(t, part)
		var half := _girth(s) * r.size.y * 0.5
		top.append(Vector2(r.position.x + s * r.size.x, r.get_center().y - half))
		if half > 0.0:
			low.append(Vector2(r.position.x + s * r.size.x, r.get_center().y + half))
		if t >= part:
			break
	low.reverse()
	top.append_array(low)
	return top


## Ein Rumpf in r, das Heck links: bis part verkleidet, davor nur das Gerippe. alpha macht ihn blass.
static func hull(ci: CanvasItem, r: Rect2, part: float, alpha := 1.0) -> void:
	var bone := Color(Craft.SHADE, 0.55 * alpha)
	var mid := r.get_center().y
	var line := _shape(r, 1.0)
	line.append(line[0])
	ci.draw_polyline(line, bone, 1.5)
	for i in range(1, 15):
		var t := i / 15.0
		var half := _girth(t) * r.size.y * 0.5
		ci.draw_line(Vector2(r.position.x + t * r.size.x, mid - half), Vector2(r.position.x + t * r.size.x, mid + half), bone, 1.0)
	ci.draw_line(Vector2(r.position.x, mid), Vector2(r.end.x, mid), bone, 1.0)
	if part <= 0.0:
		return
	var seam := r.position.x + part * r.size.x
	ci.draw_colored_polygon(_shape(r, part), Color(Craft.HULL, alpha))
	# Schatten unten, ein Streifen und Fenster, soweit die Hülle schon reicht
	var body := minf(part, TAPER) * r.size.x
	ci.draw_rect(Rect2(r.position.x + 0.05 * r.size.x, mid + r.size.y * 0.24, maxf(0.0, body - 0.05 * r.size.x), r.size.y * 0.26), Color(Craft.SHADE, alpha))
	ci.draw_rect(Rect2(r.position.x, mid + 3.0, body, 3.0), Color(Style.GOLD, alpha))
	for i in 9:
		var x := r.position.x + (0.12 + i * 0.07) * r.size.x
		if x + 4.0 < seam:
			ci.draw_circle(Vector2(x, mid - 6.0), 3.0, Color(Craft.DARK, alpha))
			ci.draw_circle(Vector2(x, mid - 6.0), 1.8, Color(Craft.LAMP, alpha))
	# An der Naht wird geschweißt
	if part < 1.0:
		var half := _girth(part) * r.size.y * 0.5
		ci.draw_line(Vector2(seam, mid - half), Vector2(seam, mid + half), Color(Style.FLAME, alpha), 2.0)


## Röhren zwischen den Modulen, danach die Module selbst.
func modules(y, grid: Rect2, list: Array, dark: Array) -> void:
	for m in list:
		for e in y.st().shared_edges(list, m):
			y.ci.draw_line(box(grid.position, Project.cell(m)).get_center(), box(grid.position, Project.cell(e[1])).get_center(), Craft.DARK, 10.0)
	super.modules(y, grid, list, dark)


## Was dem Rumpf im Weg steht, und von wo das gewählte Modul angeflogen kommt.
func marks(y, grid: Rect2, list: Array, then: Dictionary) -> void:
	if not then["passt"]:
		for m in y.st().hull_blocks(list):
			var r := box(grid.position, Project.cell(m)).grow(-2.0)
			for i in range(1, 8):
				var k := i * r.size.x / 4.0
				var from := Vector2(minf(k, r.size.x), maxf(0.0, k - r.size.x))
				y.ci.draw_line(r.position + from, r.position + Vector2(from.y, from.x), Color(Style.BAD, 0.55), 1.5)
			y.ci.draw_rect(r, Style.BAD, false, 2.0)
	var chosen := Project.find_at(list, y.at)
	if chosen.is_empty() or chosen["state"] == "gebaut" or chosen["uid"] == "neu" or y.mode == "greifen":
		return
	var side: int = y.st().approach(chosen["uid"])
	if side >= 0:
		var d := Vector2(Project.DIRS[side])
		var tip := box(grid.position, y.at).get_center() + d * FIELD * 0.62
		if not grid.has_point(tip + d * 22.0):
			tip -= d * 32.0             # am Rand des Rasters liegt der Pfeil auf dem Modul, sonst ragt er in die Reiter
		y.ci.draw_line(tip + d * 22.0, tip + d * 6.0, Style.TARGET, 3.0)
		y.ci.draw_colored_polygon(PackedVector2Array([tip, tip + d * 10.0 + d.orthogonal() * 7.0, tip + d * 10.0 - d.orthogonal() * 7.0]), Style.TARGET)


# --- Die Module, in Metern um die Mitte ---------------------------------------------

func module(ci: CanvasItem, type: String, paint: Color, lit := true) -> void:
	match type:
		"kern": _office(ci, paint, lit)
		"kran": _crane(ci, paint, lit)
		"schmelze": _smelter(ci, paint, lit)
		"pruefstand": _test_stand(ci, paint, lit)
		"giesserei": _foundry(ci, paint, lit)
		"kabinen": _cabins(ci, paint, lit)
		_: super(ci, type, paint, lit)


static func _glow(lit: bool, col: Color) -> Color:
	return col if lit else Craft.DARK.darkened(0.3)


## Leitstelle: ein Turm mit breitem Fenster zum Baudock, rechts die Klammer, die den Rumpf hält.
func _office(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.6, -2.7, 4.2, 5.4))
	ci.draw_rect(Rect2(-1.9, -1.9, 3.5, 1.7), Craft.DARK)
	ci.draw_rect(Rect2(-1.7, -1.7, 3.3, 1.3), _glow(lit, Craft.GLASS))
	for x in [-0.7, 0.4]:
		ci.draw_rect(Rect2(x, -1.7, 0.16, 1.3), Craft.DARK)
	ci.draw_rect(Rect2(-2.6, 0.3, 4.2, 0.5), paint)
	for x in [-1.9, -0.8, 0.3]:
		ci.draw_rect(Rect2(x, 1.3, 0.7, 0.6), _glow(lit, Craft.LAMP))
	for y in [-2.3, 1.7]:
		ci.draw_rect(Rect2(1.6, y, 1.2, 0.6), Craft.SHADE)
	ci.draw_circle(Vector2(2.4, 0.0), 0.35, _glow(lit, Style.GOOD))
	ci.draw_rect(Rect2(1.6, -0.2, 0.8, 0.4), Craft.SHADE)


## Kran: Mast mit Ausleger, am Haken hängt eine Platte für den Rumpf.
func _crane(ci: CanvasItem, paint: Color, lit: bool) -> void:
	for x in [-1.9, -0.7]:
		ci.draw_line(Vector2(x, 2.4), Vector2(x, -1.9), Style.GOLD.darkened(0.15), 0.3)
	for i in 4:
		var y := 2.2 - i * 1.05
		ci.draw_line(Vector2(-1.9, y), Vector2(-0.7, y - 1.05), Style.GOLD.darkened(0.3), 0.2)
	ci.draw_rect(Rect2(-2.6, -2.5, 5.3, 0.65), Style.GOLD.darkened(0.1))
	for i in 5:
		ci.draw_line(Vector2(-2.3 + i, -1.85), Vector2(-1.8 + i, -2.5), Craft.DARK, 0.16)
	Craft._hull(ci, Rect2(-2.2, -0.9, 1.8, 1.5))
	ci.draw_rect(Rect2(-1.4, -0.6, 0.8, 0.7), _glow(lit, Craft.LAMP))
	ci.draw_line(Vector2(1.5, -1.9), Vector2(1.5, -0.1), Craft.HULL, 0.14)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(1.5, -0.4), Vector2(2.4, 0.4), Vector2(0.6, 0.4)]), Craft.DARK)
	ci.draw_rect(Rect2(0.5, 0.4, 2.0, 1.1), Craft.HULL)
	ci.draw_rect(Rect2(0.5, 0.8, 2.0, 0.35), paint)
	ci.draw_rect(Rect2(-2.6, 2.0, 5.2, 0.6), Craft.SHADE)


## Schmelze: ein bauchiger Ofen mit glühender Öffnung, daneben Brocken vom Asteroiden.
func _smelter(ci: CanvasItem, paint: Color, lit: bool) -> void:
	for x in [-1.9, -0.7]:
		ci.draw_rect(Rect2(x - 0.4, -2.7, 0.8, 1.8), Craft.DARK)
		ci.draw_rect(Rect2(x - 0.4, -2.7, 0.8, 0.3), _glow(lit, Style.FLAME))
	ci.draw_circle(Vector2(-0.9, 0.2), 1.85, Craft.SHADE.darkened(0.25))
	ci.draw_arc(Vector2(-0.9, 0.2), 1.6, 3.4, 4.7, 10, Craft.HULL, 0.3)
	ci.draw_circle(Vector2(-0.9, 0.35), 0.95, Craft.DARK)
	ci.draw_circle(Vector2(-0.9, 0.4), 0.72, _glow(lit, Style.FLAME))
	ci.draw_circle(Vector2(-0.9, 0.55), 0.38, _glow(lit, Style.HEAT_HOT))
	for b in [[1.7, 1.2, 0.85], [1.35, 0.1, 0.55], [2.2, 0.2, 0.5]]:
		ci.draw_circle(Vector2(b[0], b[1]), b[2], Style.ROCK)
		ci.draw_circle(Vector2(b[0] - b[2] * 0.3, b[1] - b[2] * 0.2), b[2] * 0.3, Style.GOLD)
	ci.draw_rect(Rect2(-2.7, 1.9, 5.4, 0.7), Craft.SHADE)
	ci.draw_rect(Rect2(-2.7, 2.0, 5.4, 0.4), paint)


## Prüfstand: Das Triebwerk liegt im Gestell und feuert nach rechts gegen eine Prallwand.
func _test_stand(ci: CanvasItem, paint: Color, lit: bool) -> void:
	ci.draw_rect(Rect2(-2.7, 1.5, 5.4, 1.0), Craft.SHADE.darkened(0.2))
	ci.draw_rect(Rect2(-2.7, 1.7, 5.4, 0.4), paint)
	for x in [-2.0, -0.6]:
		ci.draw_line(Vector2(x, 1.5), Vector2(x, -1.6), Craft.DARK, 0.35)
	ci.draw_rect(Rect2(-2.5, -1.9, 2.6, 0.4), Craft.DARK)
	if lit:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(0.7, -1.0), Vector2(2.3, -0.7), Vector2(2.3, 0.7), Vector2(0.7, 0.9)]), Style.FLAME)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(0.7, -0.5), Vector2(1.9, -0.05), Vector2(0.7, 0.4)]), Style.HEAT_HOT)
	ci.draw_rect(Rect2(-2.4, -0.8, 1.9, 1.5), Craft.HULL)
	ci.draw_rect(Rect2(-1.9, -0.8, 0.4, 1.5), Craft.FOIL)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.5, -0.45), Vector2(0.75, -1.15), Vector2(0.75, 1.05), Vector2(-0.5, 0.35)]), Craft.SHADE.darkened(0.1))
	ci.draw_rect(Rect2(2.3, -1.8, 0.4, 3.3), Craft.DARK.lightened(0.15))
	ci.draw_circle(Vector2(-1.2, -2.3), 0.3, _glow(lit, Style.BAD))


## Gießerei: Die Pfanne kippt, das Metall läuft in die Form für ein Stück Rumpf.
func _foundry(ci: CanvasItem, paint: Color, lit: bool) -> void:
	ci.draw_rect(Rect2(-2.7, -2.6, 5.4, 5.2), Craft.SHADE.darkened(0.45))
	ci.draw_rect(Rect2(-2.7, -2.6, 5.4, 0.5), Craft.SHADE)
	ci.draw_line(Vector2(-0.9, -2.1), Vector2(-0.9, -1.3), Craft.HULL, 0.2)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.1, -1.0), Vector2(0.5, -1.5), Vector2(0.3, 0.1), Vector2(-1.4, 0.5)]), Craft.DARK)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-1.9, -1.0), Vector2(0.5, -1.5), Vector2(0.35, -1.0), Vector2(-1.75, -0.55)]), _glow(lit, Style.FLAME))
	if lit:
		ci.draw_line(Vector2(0.55, -1.35), Vector2(0.95, 0.9), Style.HEAT_HOT, 0.4)
	ci.draw_rect(Rect2(-1.9, 0.8, 4.3, 0.95), Craft.HULL.darkened(0.2))
	ci.draw_rect(Rect2(-1.6, 0.8, 3.7, 0.55), _glow(lit, Style.HEAT_COOL.lightened(0.15)))
	ci.draw_rect(Rect2(-2.7, 2.0, 5.4, 0.45), paint)
	for x in [1.6, 2.2]:
		ci.draw_circle(Vector2(x, -1.6), 0.24, _glow(lit, Style.GOOD))


## Kabinenbau: ein aufgeschnittenes Stück Schiff mit zwei Decks, Betten und Fenstern.
func _cabins(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.4, 5.4, 4.8))
	for y in [-1.95, 0.15]:
		for x in [-2.3, 0.15]:
			ci.draw_rect(Rect2(x, y, 2.15, 1.6), Craft.DARK)
			ci.draw_rect(Rect2(x + 0.12, y + 0.12, 1.9, 1.36), _glow(lit, Craft.LAMP.darkened(0.35)))
			ci.draw_circle(Vector2(x + 1.5, y + 0.55), 0.34, _glow(lit, Craft.GLASS))
			ci.draw_rect(Rect2(x + 0.2, y + 0.95, 1.5, 0.45), Craft.HULL)
			ci.draw_rect(Rect2(x + 0.2, y + 0.95, 0.4, 0.3), Color.WHITE if lit else Craft.SHADE)
	ci.draw_rect(Rect2(-2.7, 1.88, 5.4, 0.42), paint)
