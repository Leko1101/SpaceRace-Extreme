extends RefCounted
## Wie ein Bauplatz im Editor aussieht: Hintergrund, Module, Zeichen, welche Zahlen zählen und wie die Dinge heißen.
## Bedienung, Karte und Knöpfe sind für alle gleich und stehen in yard.gd.
##
## Ein Projekt überschreibt in views/NAME.gd nur, was anders ist. Ohne eigene Datei gilt das hier, damit lässt sich schon bauen.
## y ist überall der Editor (yard.gd): y.ci zum Zeichnen, y.st() das Projekt, y.at das gewählte Feld, y.mode was gerade geschieht.

const Project = preload("res://scripts/projects/project.gd")
const Parts = preload("res://scripts/parts.gd")
const Craft = preload("res://scripts/craft.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const W = preload("res://scripts/widgets.gd")

const FIELD := 52.0                 # Feld des Rasters in Pixeln


## Zeilen der Tabelle: [Eigenschaft aus measure(), Name]. "frei" ist Strom minus Bedarf. Höchstens sieben passen.
func rows() -> Array:
	return [["frei", "Strom übrig"], ["platz", "Plätze"], ["docks", "Docks"], ["wissen", "Wissen/Woche"], ["geld", "€/Woche"]]


## Alle Texte, die von Ort zu Ort anders sind.
func words() -> Dictionary:
	return {
		"plan": "eingezeichnet", "bereit": "gebaut, wartet auf den Flug", "gebaut": "steht", "unterwegs": "noch unterwegs",
		"lines": "Linien", "line": "Linie einrichten", "line_off": "Linie beenden", "line_less": "Eine Frachtlinie weniger", "line_done": "Frachtlinie steht: Sie bringt zum Wochenende das nächste Modul",
		"blocked": "Dorthin führt noch kein Weg",
		"drawn": "%s eingezeichnet. Mit „Bauen“ wird es Fracht für eine Rakete.", "made": "%s ist gebaut. Es liegt in der Werkstatt bei den Spezialteilen.",
	}


func hint(y) -> String:
	if y.mode in ["wahl", "greifen"]:
		return "Die Spalte „geplant“ zeigt schon, was sich ändert. Versetzen kostet nichts."
	return "Bauen macht aus einem Plan Fracht. Dann fliegt ihr das Modul an seinen Platz."


## Stand der Frachtlinien auf der Karte des Kerns.
func line_text(y) -> String:
	var problem: String = y.hangar.view.camp.line_problem(y.st())
	if y.st().lines == 0 and problem != "":
		return problem
	return "%d Frachtlinie%s, je %d € und Woche plus Modulpreis" % [y.st().lines, "" if y.st().lines == 1 else "n", Project.LINE_COST]


## Weitere Knöpfe zu einem Modul: [Beschriftung, Aktion]. Hier: aus Bauteilen bauen, die am Bauplatz liegen, ganz ohne Flug.
func actions(y, m: Dictionary) -> Array:
	var camp = y.hangar.view.camp
	if not Parts.moon or m["state"] != "plan" or y.st().is_core(m["uid"]) or camp.parts_at(m["uid"]) == 0:
		return []
	var n: int = camp.parts_price(m["uid"])
	return [["%d Bauteil%s" % [n, "" if n == 1 else "e"], func() -> void: y._answer(camp.build_from_parts(y.hangar.view.player, m["uid"]), "%s steht schon, gebaut aus %d Bauteil%s" % [m["name"], n, "" if n == 1 else "en"])]]


## Fliegen die Module an ihren Platz? Nur dann gibt es Frachtlinien und eine Seite, von der sie kommen.
func freight() -> bool:
	return true


## So viel mal mehr kostet ein Modul auf diesem Feld.
func ground(_st: Project, _c: Vector2i) -> float:
	return 1.0


## 1 = die beiden helfen einander, -1 = einer stört den anderen, 0 = egal.
func bond(st: Project, a: Dictionary, b: Dictionary) -> int:
	for k in [[a["type"], b["type"]], [b["type"], a["type"]]]:
		if k[0] in st.loud and k[1] in Project.QUIET:
			return -1
		if Project.FRIENDS.has(k[0]) and Project.FRIENDS[k[0]][0] == k[1]:
			return 1
	return 0


# --- Zeichnen ------------------------------------------------------------------------

static func box(origin: Vector2, c: Vector2i) -> Rect2:
	return Rect2(origin + Vector2(c) * FIELD, Vector2(FIELD, FIELD))


## Laufende Frachtlinien und wofür die Erträge in der Tabelle gelten. Muss auch übersetzt in zwei Zeilen passen.
func line_note(st: Project) -> String:
	return "%s: %d. Erträge gelten, wenn überall jemand arbeitet." % [words()["lines"], st.lines]


## Unter der Tabelle rechts, r ist der freie Platz dort. now ist measure() des Fertigen, then das des ganzen Plans.
func foot(y, r: Rect2, _now: Dictionary, _then: Dictionary) -> void:
	W.para(y.ci, Vector2(r.position.x, r.end.y - 42.0), r.size.x, line_note(y.st()), Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)


## Hinter allem. grid ist die Fläche des Rasters.
func background(y, grid: Rect2) -> void:
	y.ci.draw_rect(grid, Style.SPACE)
	for i in 40:
		var h := absi(hash(i * 31 + 7))
		y.ci.draw_rect(Rect2(grid.position + Vector2(h % int(grid.size.x - 2.0), (h >> 12) % int(grid.size.y - 2.0)), Vector2(1.5, 1.5)), Color(1, 1, 1, 0.12 + 0.05 * (h % 5)))


## Ein freies Feld, auf das etwas passt.
func spot(y, r: Rect2) -> void:
	y.ci.draw_rect(r.grow(-8.0), Style.DIVIDER, false, 1.0)
	y.ci.draw_line(r.get_center() - Vector2(4, 0), r.get_center() + Vector2(4, 0), Style.DIM, 1.0)
	y.ci.draw_line(r.get_center() - Vector2(0, 4), r.get_center() + Vector2(0, 4), Style.DIM, 1.0)


## Alle Module des Grundrisses samt Verbindungen.
func modules(y, grid: Rect2, list: Array, dark: Array) -> void:
	var k := FIELD / Project.CELL
	for m in list:
		y.ci.draw_set_transform(box(grid.position, Project.cell(m)).get_center(), 0.0, Vector2(k, k))
		module(y.ci, m["type"], Craft.PAINT[m["color"]], not m["uid"] in dark)
	y.ci.draw_set_transform(Vector2.ZERO)


## Ein Modul um die Mitte, in Metern, etwas kleiner als Project.CELL.
func module(ci: CanvasItem, type: String, paint: Color, lit := true) -> void:
	if type in ["kern", "solar", "dock", "wohnen", "labor", "werk", "tank", "garten", "sternwarte", "raffinerie", "kuppel"]:
		Craft.module(ci, type, paint, lit)
		return
	ci.draw_rect(Rect2(-2.6, -2.0, 5.2, 4.0), Craft.HULL)
	ci.draw_rect(Rect2(-2.6, 0.8, 5.2, 0.5), paint)
	ci.draw_circle(Vector2(0, -0.6), 0.8, Craft.GLASS if lit else Craft.DARK)


## Zeichen über den Modulen, etwa der Schwerpunkt. then ist measure() des ganzen Plans.
func marks(_y, _grid: Rect2, _list: Array, _then: Dictionary) -> void:
	pass
