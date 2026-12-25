extends "res://scripts/views/view.gd"
## Das Luxushotel: der Ring, aufgeschnitten und flach hingelegt. Oben ist die Nabe, unten außen, links und rechts hängen zusammen.
##
## Rechts neben dem Raster steht der ganze Ring klein und rund, darunter stehen die fünf Sterne mit einem Grund.
## Alle Gründe auf einmal zeigt der Knopf „Sterne“ am Empfang, siehe _page().

const Hotel = preload("res://scripts/projects/hotel.gd")

const STARS := "Sterne"             # Knopf am Empfang, solange er gewählt ist, liegt die Liste der Gründe über dem Raster
const DECORATE := "Schmücken"
const SHORT := {"aussicht": "Aussicht", "ruhe": "Ruhe", "schwerkraft": "Schwerkraft", "besonderes": "Besonderes", "anreise": "Anreise"}

## Fenster nach draußen, in Metern um die Mitte. Was darin zu sehen ist, malt _vista().
const WINDOWS := {"wohnen": Rect2(-2.0, 0.6, 4.0, 1.4), "bar": Rect2(-2.2, -1.75, 4.4, 2.0)}
## Kurze Fassungen der Gründe aus hotel.gd, damit jeder in eine Zeile unter das Raster passt. {} ist der Name des Moduls.
const BRIEF := {
	"grob": "Grob angedockt: Der Wein ist verschüttet",
	"gebremst": "Ring gebremst: Bis Sonntag schwebt das Essen",
	"star": "Die Stammgäste ärgern sich über den Star",
	"schwerkraft": "Gegenüber von {} fehlt Gewicht",
	"Es fehlt etwas Besonderes, etwa eine Sternenbar oder ein Tanzsaal": "Es fehlt etwas Besonderes, etwa eine Bar",
	"Es fehlt Schmuck oder Sternenwein aus eigener Herstellung": "Es fehlt Schmuck oder Sternenwein",
	"Über 4 g wird den Gästen schlecht, fliegt die nächsten sanfter": "Zu wild geflogen: Gäste mögen höchstens 4 g",
}
const ROWS := 8                     # so viele Gründe zeigt die Liste, darüber fasst sie die Abzüge zusammen
const VISTAS := ["sterne", "erde", "mond"]


func rows() -> Array:
	return [["sterne", "Sterne"], ["gaeste", "Gäste"], ["platz", "Plätze"], ["docks", "Docks"], ["geld", "€/Woche"], ["wissen", "Wissen/Woche"], ["taumeln", "Taumeln °"]]


func words() -> Dictionary:
	return super.words().merged({"gebaut": "angedockt", "line": "Neue Linie", "line_off": "Linie weg", "blocked": "Kein Weg: Dockt es woanders an und versetzt es, oder baut erst innen"}, true)


func hint(y) -> String:
	match _button(y):
		STARS: return "So viele Sterne geben euch die Gäste. OK springt zum Modul, das den ersten fehlenden kostet."
		DECORATE:
			var left: int = y.st().treats["schmuck"]
			if left > 0:
				return "Das Hotel ist geschmückt, noch für %d Woche%s." % [left, "" if left == 1 else "n"]
			return "Ein Schmuck aus dem Lager bringt %d Wochen lang einen halben Stern. Ihr habt %d." % [Hotel.LUXURY_WEEKS, y.hangar.view.camp.team.goods["schmuck"]]
	if _flown(y) and y.st().at(y.at).is_empty() and not y.st().open_out(y.st().modules, y.at):
		return "Hierher führt kein Flug mehr. Dockt das Modul woanders an und versetzt es dann, das kostet nichts."
	if y.mode in ["wahl", "greifen"]:
		return "Weiter innen ist noch frei: Steht hier etwas, kommt dort kein Flug mehr hin." if _hides(y) else super.hint(y)
	return "Baut innen zuerst: Was außen steht, versperrt den Weg nach innen. Heller ist, was gegenüber liegt."


## Am Empfang: alle Sterne ansehen und das Hotel schmücken.
func actions(y, m: Dictionary) -> Array:
	if not y.st().is_core(m["uid"]):
		return super.actions(y, m)
	return [[STARS, func() -> void: _jump(y, _first_fault(y.st()))],
		[DECORATE, func() -> void: y._answer(y.st().decorate(y.hangar.view.camp), "Das Hotel ist geschmückt, die Gäste staunen")]]


## Name des gewählten Knopfes, "" solange kein Menü offen ist.
func _button(y) -> String:
	if y.mode != "menue":
		return ""
	var all: Array = y.actions()
	return all[mini(y.button, all.size() - 1)][0] if not all.is_empty() else ""


## Setzt den Zeiger auf das Modul mit dieser Kennung.
func _jump(y, uid: String) -> void:
	var m: Dictionary = y.st().find(uid)
	y.mode = "raster"
	if not m.is_empty():
		y.at = Project.cell(m)
	y.hangar.view.sound("click")


## Das erste Modul, das einen halben Stern kostet. Fehlt nur etwas ganz, ist es der Empfang.
func _first_fault(st: Project) -> String:
	var all := _faults(st, st.measure(st.modules))
	for f in all:
		if not st.is_core(f["uid"]):
			return f["uid"]
	return all[0]["uid"] if not all.is_empty() else ""


## Alles, was Sterne kostet, jeder Grund einmal: {"uid", "text", "wert"}. Erst die Sterne der Reihe nach, dann die Abzüge.
func _faults(st: Project, now: Dictionary) -> Array:
	var out := {}
	for s in now["liste"]:
		for f in s["fehlt"]:
			if not out.has(f["text"]):
				var short: String = BRIEF.get(s["key"], BRIEF.get(f["text"], f["text"]))
				out[f["text"]] = {"uid": f["uid"], "text": _named(short.replace("{}", st.find(f["uid"]).get("name", "dem neuen Modul"))), "wert": 0.0}
			out[f["text"]]["wert"] += 0.5
	for a in now["abzug"]:
		out[a["text"]] = {"uid": a["uid"], "text": BRIEF.get(a["key"], a["text"]), "wert": a["wert"]}
	return out.values()


## Ein Modul, das ihr gerade erst aussucht, hat noch keinen Namen. Dann fehlt er vorn, hinten oder nach dem Doppelpunkt.
static func _named(s: String) -> String:
	if s.begins_with(" "):
		s = "Das neue Modul" + s
	return (s + "das neue Modul" if s.ends_with(": ") else s).replace(":  ", ": Das neue Modul ")


## Dasselbe für die Liste. Ist sie zu lang, werden die Abzüge eine Zeile.
func _lines(st: Project, now: Dictionary) -> Array:
	var out := _faults(st, now)
	if out.size() <= ROWS or now["abzug"].size() < 2:
		return out
	var sum := 0.0
	for a in now["abzug"]:
		sum += a["wert"]
	return out.slice(0, -now["abzug"].size()) + [{"uid": now["abzug"][0]["uid"], "text": "Ärger beim Andocken" + (" und mit den Stammgästen" if now["abzug"][-1]["key"] == "star" else ""), "wert": sum}]


## Kommt das Modul, um das es gerade geht, erst noch angeflogen? Fertige lassen sich überallhin versetzen.
func _flown(y) -> bool:
	return y.mode != "greifen" or y.st().find(y.held)["state"] != "gebaut"


## Verbaut ein Modul auf dem gewählten Feld den Weg zu einem freien Feld weiter innen? An die Nabe führt ohnehin kein Flug.
func _hides(y) -> bool:
	var rest: Array = y.st().modules.filter(func(m: Dictionary) -> bool: return m["uid"] != y.held)
	return range(1, y.at.y).any(func(row: int) -> bool:
		var c := Vector2i(y.at.x, row)
		return Project.find_at(rest, c).is_empty() and y.st().open_out(rest, c))


# --- Der Bauplatz ------------------------------------------------------------------------

## Raster auf dem Schirm, ohne den Rand rechts und unten.
func _strip(grid: Rect2) -> Rect2:
	return Rect2(grid.position, Vector2(Hotel.AROUND, Hotel.DEEP) * FIELD)


## Oben schwerelos und dunkel, nach außen heller. Die Spalte gegenüber dem Zeiger ist heller.
func background(y, grid: Rect2) -> void:
	super.background(y, grid)
	var s := _strip(grid)
	for row in Hotel.DEEP:
		y.ci.draw_rect(Rect2(s.position + Vector2(0, row * FIELD), Vector2(s.size.x, FIELD)), Color(Style.SEA, 0.05 + row * 0.07))
		if row > 0:
			y.ci.draw_line(s.position + Vector2(0, row * FIELD), s.position + Vector2(s.size.x, row * FIELD), Color(Style.TEXT, 0.1), 1.0)
	y.ci.draw_rect(Rect2(s.position + Vector2(_across(y.at.x) * FIELD, 0), Vector2(FIELD, s.size.y)), Color(Style.TEXT, 0.13))
	y.ci.draw_rect(Rect2(s.end.x, s.position.y, grid.end.x - s.end.x, s.size.y), Style.PANEL)
	y.ci.draw_rect(Rect2(s.position.x, s.end.y, grid.size.x, grid.end.y - s.end.y), Style.PANEL)


func _across(x: int) -> int:
	return posmod(x + Hotel.AROUND / 2, Hotel.AROUND)


## Gänge verbinden Nachbarn, auch über den Rand hinweg. Dann die Module, und in die Fenster kommt, was draußen zu sehen ist.
func modules(y, grid: Rect2, list: Array, dark: Array) -> void:
	var s := _strip(grid)
	for m in list:
		var c := box(grid.position, Project.cell(m)).get_center()
		for e in y.st().shared_edges(list, m):
			_corridor(y.ci, c + Vector2(e[0]) * FIELD * 0.5, s)
			if _wraps(m, e):
				_corridor(y.ci, Vector2(s.position.x, c.y), s)
	super.modules(y, grid, list, dark)
	for m in list:
		if WINDOWS.has(m["type"]):
			y.ci.draw_set_transform(box(grid.position, Project.cell(m)).get_center(), 0.0, Vector2.ONE * FIELD / Project.CELL)
			_vista(y.ci, WINDOWS[m["type"]], VISTAS[(m["x"] + m["y"]) % 3] if y.st().open_out(list, Project.cell(m)) else "zu")
	y.ci.draw_set_transform(Vector2.ZERO)


func _corridor(ci: CanvasItem, at: Vector2, s: Rect2) -> void:
	ci.draw_rect(Rect2(at - Vector2(9, 9), Vector2(18, 18)).intersection(s), Craft.DARK.lightened(0.15))


## Geht diese gemeinsame Kante über den rechten Rand zum linken?
func _wraps(m: Dictionary, e: Array) -> bool:
	return e[0] == Vector2i.RIGHT and e[1]["x"] < m["x"]


func marks(y, grid: Rect2, list: Array, then: Dictionary) -> void:
	var s := _strip(grid)
	_edges(y, s, list)
	if _flown(y):
		_locks(y, grid, list)
	if then["taumeln"] > Hotel.STEADY:
		_counterweight(y, grid, list, then)
	for f in _faults(y.st(), then):
		var m: Dictionary = _in(list, f["uid"])
		if not m.is_empty() and m["type"] != "kern":
			var at := box(grid.position, Project.cell(m)).position + Vector2(FIELD - 11.0, 11)
			y.ci.draw_circle(at, 9.0, Style.BACK)
			_star(y.ci, at, 7.5, 0.5, Style.BAD)
	_side(y, Rect2(s.end.x, s.position.y, grid.end.x - s.end.x, s.size.y), list, then)
	if _button(y) == STARS:
		_page(y, Rect2(s.position.x, s.position.y + 2.0 * FIELD, grid.size.x, grid.size.y - 2.0 * FIELD), then)
	else:
		_stars(y, Rect2(s.position.x, s.end.y, grid.size.x, grid.end.y - s.end.y), then)


static func _in(list: Array, uid: String) -> Dictionary:
	for m in list:
		if m["uid"] == uid:
			return m
	return {}


## Pfeile links und rechts: Hier geht es auf der anderen Seite weiter. Das Zeichen für Nachbarn steht am Schnitt auf beiden Seiten.
func _edges(y, s: Rect2, list: Array) -> void:
	for row in Hotel.DEEP:
		for side in [-1.0, 1.0]:
			var tip := Vector2(s.position.x + 1.0 if side < 0.0 else s.end.x - 1.0, s.position.y + (row + 0.5) * FIELD + 17.0)
			y.ci.draw_polyline(PackedVector2Array([tip + Vector2(-side * 5.0, -5), tip, tip + Vector2(-side * 5.0, 5)]), Style.TEXT, 2.0)
	for m in list:
		for e in y.st().shared_edges(list, m):
			var kind := bond(y.st(), m, e[1])
			if kind != 0 and _wraps(m, e):
				var p := Vector2(s.position.x + 9.0, s.position.y + (m["y"] + 0.5) * FIELD)
				var col := Style.GOOD if kind > 0 else Style.BAD
				y.ci.draw_circle(p, 8.0, Style.BACK)
				y.ci.draw_arc(p, 8.0, 0, TAU, 24, col, 1.5)
				Symbols.draw(y.ci, "haken" if kind > 0 else "kreuz", p, 4.5, col)


## Ein Schloss auf freien Feldern, vor denen weiter außen etwas steht: Dorthin führt kein Weg mehr.
func _locks(y, grid: Rect2, list: Array) -> void:
	for x in Hotel.AROUND:
		for row in Hotel.DEEP:
			var c := Vector2i(x, row)
			if Project.find_at(list, c).is_empty() and not y.st().open_out(list, c):
				var at := box(grid.position, c).get_center()
				y.ci.draw_circle(at, 11.0, Style.BACK)
				Symbols.draw(y.ci, "schloss", at, 7.0, Style.DIM)


## Der Ring taumelt: Ein Gewicht zeigt das innerste Feld gegenüber der schweren Seite, zu dem noch ein Weg führt.
func _counterweight(y, grid: Rect2, list: Array, then: Dictionary) -> void:
	var angle: float = (-then["off"]).angle() + PI / 2.0
	var x := posmod(Hotel.LOBBY.x + roundi(angle / TAU * Hotel.AROUND), Hotel.AROUND)
	for row in Hotel.DEEP:
		var c := Vector2i(x, row)
		if row > 0 and Project.find_at(list, c).is_empty() and y.st().open_out(list, c):
			var at := box(grid.position, c).position + Vector2(13, 13)
			y.ci.draw_circle(at, 10.0, Style.BACK)
			y.ci.draw_arc(at, 10.0, 0, TAU, 24, Style.GOOD, 1.5)
			Symbols.draw(y.ci, "gewicht", at, 6.0, Style.GOOD)
			return


## Rechts: oben die Nabe, unten außen, dazwischen der ganze Ring, wie er wirklich aussieht.
func _side(y, r: Rect2, list: Array, then: Dictionary) -> void:
	W.text(y.ci, r.position + Vector2(0, 17), "Nabe", Style.SMALL, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	W.text(y.ci, r.position + Vector2(0, 34), "0 g", Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	W.text(y.ci, Vector2(r.position.x, r.end.y - 8.0), "außen", Style.SMALL, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var x := r.get_center().x
	for a in [[42.0, 66.0], [146.0, 184.0]]:
		y.ci.draw_line(Vector2(x, r.position.y + a[0]), Vector2(x, r.position.y + a[1] - 4.0), Style.DIM, 2.0)
	var tip := Vector2(x, r.position.y + 184.0)
	y.ci.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-6, -9), tip + Vector2(6, -9)]), Style.DIM)
	_ring(y, Vector2(x, r.position.y + 104.0), list, then)


## Der Ring rund: der Empfang unten, das gewählte Feld weiß, der Schwerpunkt in der Mitte grün oder rot.
func _ring(y, c: Vector2, list: Array, then: Dictionary) -> void:
	for x in Hotel.AROUND:
		var a: float = -y.st().column_angle(x)
		for row in Hotel.DEEP:
			var cell := Vector2i(x, row)
			var m := Project.find_at(list, cell)
			var col := Style.DIVIDER.lightened(0.2) if x == _across(y.at.x) else Style.DIVIDER.darkened(0.35)
			if not m.is_empty():
				col = Craft.HULL.darkened(0.15) if m["state"] == "gebaut" else Style.DIM.darkened(0.2)
			if cell == y.at:
				col = Color.WHITE if m.is_empty() else y.hangar.view.color
			y.ci.draw_arc(c, 9.5 + row * 4.4, a - 0.46, a + 0.46, 8, col, 3.4)
	var off: Vector2 = then["off"] * Vector2(1, -1) * 12.0
	y.ci.draw_circle(c + off.limit_length(5.0), 2.5, Style.GOOD if then["taumeln"] <= Hotel.STEADY else Style.BAD)


# --- Die Sterne --------------------------------------------------------------------------------

## Ein Stern um c, part = 0, 0.5 oder 1 davon gefüllt.
static func _star(ci: CanvasItem, c: Vector2, r: float, part: float, col := Style.GOLD) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * r * (1.0 if i % 2 == 0 else 0.45))
	ci.draw_colored_polygon(pts, col if part >= 1.0 else Style.DIVIDER)
	if part == 0.5:
		ci.draw_colored_polygon(PackedVector2Array([pts[0], pts[9], pts[8], pts[7], pts[6], pts[5]]), col)
	pts.append(pts[0])
	ci.draw_polyline(pts, col if part > 0.0 else Style.DIM, 1.0)


## Unter dem Raster: die fünf Sterne und ein Grund, am liebsten der zum gewählten Modul. Ein Klick öffnet die ganze Liste.
func _stars(y, r: Rect2, then: Dictionary) -> void:
	var names: Array = then["liste"].map(func(s: Dictionary) -> String: return SHORT[s["key"]])
	var wide := 0.0
	for n in names:
		wide += W.text_width(n, Style.SMALL)
	var room := r.size.x - 12.0 - names.size() * 19.0 - (names.size() - 1) * 7.0
	var x := r.position.x + 6.0
	for i in names.size():
		var full := W.text_width(names[i], Style.SMALL)
		var value: float = then["liste"][i]["wert"]
		_star(y.ci, Vector2(x + 8.0, r.position.y + 14.0), 8.0, value)
		W.slim(y.ci, Vector2(x + 19.0, r.position.y + 19.0), names[i], Style.SMALL, Style.TEXT if value >= 1.0 else Style.DIM, full * minf(1.0, room / wide))
		x += 26.0 + full * minf(1.0, room / wide)
	var told := _told(y, then)
	W.slim(y.ci, Vector2(r.position.x + 8.0, r.position.y + 42.0), told[0], Style.SMALL, told[1], r.size.x - 16.0)
	if y.mode in ["raster", "menue"]:
		y.hangar.hits.append([r, func() -> void: _open_page(y)])


## [Text, Farbe] unter den Sternen.
func _told(y, then: Dictionary) -> Array:
	var all := _faults(y.st(), then)
	if all.is_empty():
		return ["Fünf Sterne! Besser geht es nicht.", Style.GOLD]
	var uid: String = y.held if y.mode == "greifen" else y.st().at(y.at).get("uid", "neu")
	for f in all:
		if f["uid"] == uid:
			return [f["text"], Style.TEXT]
	return [all[0]["text"], Style.TEXT]


func _open_page(y) -> void:
	y.at = y.st().core()
	y.mode = "menue"
	y.button = y.actions().map(func(a: Array) -> String: return a[0]).find(STARS)
	y.hangar.view.sound("click")


## Jeder Grund mit dem, was er kostet. Volle Sterne brauchen nur ihren Namen und stehen zusammen in der letzten Zeile.
func _page(y, r: Rect2, then: Dictionary) -> void:
	y.ci.draw_rect(r, Style.PANEL)
	y.ci.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
	var all := _lines(y.st(), then)
	var good: Array = then["liste"].filter(func(s: Dictionary) -> bool: return s["wert"] >= 1.0).map(func(s: Dictionary) -> String: return SHORT[s["key"]])
	var high := minf(22.0, (r.size.y - 6.0) / (all.size() + int(not good.is_empty())))
	var at := r.position.y + 3.0
	for f in all:
		W.text(y.ci, Vector2(r.position.x + 8.0, at + high * 0.5 + 5.0), "−" + Hotel.number(f["wert"]), Style.SMALL, Style.BAD)
		W.slim(y.ci, Vector2(r.position.x + 42.0, at + high * 0.5 + 5.0), f["text"], Style.SMALL, Style.TEXT, r.size.x - 50.0)
		y.hangar.hits.append([Rect2(r.position.x, at, r.size.x, high), _jump.bind(y, f["uid"])])
		at += high
	if not good.is_empty():
		Symbols.draw(y.ci, "haken", Vector2(r.position.x + 18.0, at + high * 0.5), 5.0, Style.GOOD)
		W.slim(y.ci, Vector2(r.position.x + 42.0, at + high * 0.5 + 5.0), ", ".join(good), Style.SMALL, Style.GOOD, r.size.x - 50.0)


# --- Die Module, in Metern um die Mitte. Unten ist außen ---------------------------------------------

func module(ci: CanvasItem, type: String, paint: Color, lit := true) -> void:
	match type:
		"wohnen": _room(ci, paint, lit)
		"garten": _garden(ci, paint, lit)
		"kueche": _kitchen(ci, paint, lit)
		"technik": _machine(ci, paint, lit)
		"bar": _bar(ci, paint, lit)
		"tanzsaal": _ballroom(ci, paint, lit)
		"kurbad": _spa(ci, paint, lit)
		"anleger": _pier(ci, paint, lit)
		"kugelpool": _pool(ci, paint, lit)
		_: super(ci, type, paint, lit)


## Was im Fenster zu sehen ist: sterne, erde oder mond. "zu" ist ein Rollladen, weil etwas davor steht.
static func _vista(ci: CanvasItem, r: Rect2, what: String) -> void:
	ci.draw_rect(r.grow(0.18), Craft.DARK)
	if what == "zu":
		ci.draw_rect(r, Craft.SHADE.darkened(0.35))
		for i in range(1, 5):
			ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y * i / 5.0 - 0.06), Vector2(r.size.x, 0.12)), Craft.DARK)
		return
	ci.draw_rect(r, Style.SPACE)
	for p in [[0.08, 0.3], [0.22, 0.7], [0.36, 0.2], [0.55, 0.55], [0.7, 0.18], [0.82, 0.75], [0.93, 0.35]]:
		ci.draw_circle(r.position + r.size * Vector2(p[0], p[1]), 0.1, Color.WHITE)
	match what:
		"erde":
			ci.draw_colored_polygon(_hill(r, 0.25), Style.AIR_GLOW)
			ci.draw_colored_polygon(_hill(r, 0.38), Style.SEA)
			var land := r.position + r.size * Vector2(0.42, 0.72)
			ci.draw_colored_polygon(PackedVector2Array([land + Vector2(-0.8, 0.1), land + Vector2(-0.2, -0.28), land + Vector2(0.5, -0.15), land + Vector2(0.8, 0.25), land + Vector2(0.1, 0.3)]), Style.GRASS)
		"mond":
			var c := r.position + r.size * Vector2(0.62, 0.5)
			var big := r.size.y * 0.42
			ci.draw_circle(c, big, Style.MOON)
			for p in [Vector2(-0.4, -0.2), Vector2(0.3, 0.35), Vector2(0.25, -0.45)]:
				ci.draw_circle(c + p * big, big * 0.2, Style.MARE)
	ci.draw_rect(Rect2(r.get_center().x - 0.07, r.position.y, 0.14, r.size.y), Craft.DARK)


## Erdrand im Fenster: ein flacher Bogen, top ist sein höchster Punkt als Anteil der Höhe.
static func _hill(r: Rect2, top: float) -> PackedVector2Array:
	var pts := PackedVector2Array([r.end, Vector2(r.position.x, r.end.y)])
	for i in 13:
		var x := i / 12.0
		pts.append(r.position + r.size * Vector2(x, top + 0.45 * pow(2.0 * x - 1.0, 2.0)))
	return pts


static func _lamp(lit: bool) -> Color:
	return Craft.LAMP if lit else Craft.DARK.darkened(0.3)


## Zimmer: oben warme Lampen über den Betten, unten das große Fenster.
func _room(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.3, 5.4, 4.7))
	for x in [-1.5, 0.0, 1.5]:
		ci.draw_rect(Rect2(x - 0.5, -1.35, 1.0, 0.9), Craft.DARK)
		ci.draw_rect(Rect2(x - 0.36, -1.21, 0.72, 0.62), _lamp(lit))
	ci.draw_rect(Rect2(-2.7, -0.25, 5.4, 0.45), paint)
	_vista(ci, WINDOWS["wohnen"], "sterne" if lit else "zu")


## Garten: Glaskuppel mit Palmen, Blumen und einem Teich.
func _garden(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._dome(ci, 2.65, Color(Craft.GLASS, 0.3))
	var leaf := Style.GRASS.lightened(0.2) if lit else Style.FOREST.darkened(0.4)
	for t in [[-1.3, -0.9], [0.9, -1.2]]:
		var top := Vector2(t[0] + 0.15, t[1])
		ci.draw_line(Vector2(t[0], 0.9), top, Style.SHADE_WOOD.lightened(0.15), 0.26)
		for a in [-2.9, -2.2, -0.95, -0.25, 0.4, 2.75]:
			ci.draw_line(top, top + Vector2.from_angle(a) * 0.9, leaf, 0.3)
	ci.draw_rect(Rect2(-2.7, 0.8, 5.4, 1.6), Craft.HULL.darkened(0.1))
	ci.draw_rect(Rect2(-2.7, 0.8, 5.4, 0.45), Style.GRASS.darkened(0.0 if lit else 0.5))
	ci.draw_rect(Rect2(-0.6, 0.8, 1.1, 0.35), Style.AIR_GLOW)
	for f in [[-2.2, Style.BAD], [-0.9, Style.GOLD], [1.6, Style.DUEL], [2.2, Style.BAD]]:
		ci.draw_circle(Vector2(f[0], 0.75), 0.22, f[1])
	ci.draw_rect(Rect2(-2.7, 1.6, 5.4, 0.45), paint)


## Küche: ein Topf auf dem Feuer, darüber die Haube.
func _kitchen(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -1.9, 5.4, 4.3))
	ci.draw_rect(Rect2(-2.2, -1.5, 4.4, 2.9), Craft.DARK)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-0.5, -2.7), Vector2(0.5, -2.7), Vector2(0.5, -1.9), Vector2(1.5, -1.0), Vector2(-1.5, -1.0), Vector2(-0.5, -1.9)]), Craft.SHADE)
	ci.draw_rect(Rect2(-1.1, -0.45, 2.2, 1.15), Craft.HULL)
	ci.draw_rect(Rect2(-1.45, -0.2, 2.9, 0.25), Craft.HULL.darkened(0.2))
	ci.draw_rect(Rect2(-1.25, -0.65, 2.5, 0.25), Craft.HULL.lightened(0.4))
	for x in [-0.8, 0.0, 0.8]:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 0.32, 1.4), Vector2(x, 0.72), Vector2(x + 0.32, 1.4)]), Style.FLAME if lit else Craft.DARK.darkened(0.3))
	ci.draw_rect(Rect2(-2.7, 1.5, 5.4, 0.45), paint)


## Technik: ein schwerer Block mit großem Zahnrad.
func _machine(ci: CanvasItem, paint: Color, lit: bool) -> void:
	ci.draw_rect(Rect2(-2.7, -2.4, 5.4, 4.9), Craft.SHADE.darkened(0.45))
	ci.draw_rect(Rect2(-2.7, -2.4, 5.4, 0.5), Craft.SHADE.darkened(0.15))
	ci.draw_rect(Rect2(-2.7, 1.8, 5.4, 0.45), paint)
	var c := Vector2(-0.45, -0.1)
	for i in 8:
		var d := Vector2.from_angle(i * TAU / 8.0)
		ci.draw_line(c + d, c + d * 1.75, Craft.FOIL, 0.55)
	ci.draw_circle(c, 1.4, Craft.FOIL)
	ci.draw_circle(c, 0.6, Craft.DARK)
	for y in [-1.2, -0.3, 0.6]:
		ci.draw_circle(Vector2(2.0, y), 0.28, Style.GOOD if lit else Craft.DARK)


## Sternenbar: großes Fenster, davor Theke, Gläser und Hocker.
func _bar(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.3, 5.4, 4.7), Craft.HULL.darkened(0.35))
	_vista(ci, WINDOWS["bar"], "sterne" if lit else "zu")
	ci.draw_rect(Rect2(-2.3, 0.75, 4.6, 0.95), Style.SHADE_WOOD)
	ci.draw_rect(Rect2(-2.5, 0.65, 5.0, 0.3), Style.SHADE_WOOD.lightened(0.35))
	for b in [[-1.7, Style.GOOD], [-1.2, Style.GOLD], [1.1, Style.BAD], [1.6, Style.TARGET]]:
		ci.draw_rect(Rect2(b[0] - 0.16, -0.1, 0.32, 0.75), b[1])
		ci.draw_rect(Rect2(b[0] - 0.07, -0.4, 0.14, 0.35), b[1])
	ci.draw_rect(Rect2(-2.7, 1.9, 5.4, 0.45), paint)


## Tanzsaal: Spiegelkugel, bunte Strahlen, helle Fliesen.
func _ballroom(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.4, 5.4, 4.9))
	ci.draw_rect(Rect2(-2.3, -2.0, 4.6, 3.5), Style.DUEL_BACK)
	var c := Vector2(0, -0.8)
	if lit:
		for b in [[-2.2, Style.BAD], [-0.8, Style.GOLD], [0.8, Style.WISSEN], [2.2, Style.TARGET]]:
			ci.draw_colored_polygon(PackedVector2Array([c, Vector2(b[0] - 0.45 if b[0] > -2.0 else -2.3, 1.0), Vector2(minf(b[0] + 0.45, 2.3), 1.0)]), Color(b[1], 0.55))
	ci.draw_line(Vector2(0, -2.0), c, Craft.SHADE, 0.12)
	ci.draw_circle(c, 0.85, Craft.HULL)
	for i in [-0.4, 0.0, 0.4]:
		ci.draw_line(c + Vector2(-0.75, i), c + Vector2(0.75, i), Craft.SHADE.darkened(0.3), 0.08)
		ci.draw_line(c + Vector2(i, -0.75), c + Vector2(i, 0.75), Craft.SHADE.darkened(0.3), 0.08)
	ci.draw_circle(c + Vector2(-0.3, -0.3), 0.2, Color.WHITE)
	for i in 6:
		ci.draw_rect(Rect2(-2.3 + i * 4.6 / 6.0, 1.0, 4.6 / 6.0, 0.5), Craft.LAMP if i % 2 == int(lit) else Style.DUEL_EDGE)
	ci.draw_rect(Rect2(-2.7, 1.65, 5.4, 0.45), paint)


## Schwebebad: Wassertropfen schweben frei, dazwischen liegt jemand mitten in der Luft.
func _spa(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.4, 5.4, 4.9))
	ci.draw_circle(Vector2(0, -0.35), 2.0, Craft.SHADE.darkened(0.3))
	ci.draw_circle(Vector2(0, -0.35), 1.78, Style.SEA_DEEP if lit else Craft.DARK)
	for d in [[-0.9, -1.2, 0.36], [0.75, -1.35, 0.26], [1.1, 0.35, 0.34], [-0.2, 0.75, 0.42], [-1.2, 0.4, 0.22]]:
		ci.draw_circle(Vector2(d[0], d[1]), d[2], Style.WISSEN)
		ci.draw_circle(Vector2(d[0] - d[2] * 0.3, d[1] - d[2] * 0.3), d[2] * 0.3, Color.WHITE)
	ci.draw_line(Vector2(-0.45, -0.35), Vector2(0.85, -0.2), Craft.HULL, 0.36)
	ci.draw_line(Vector2(-0.3, -0.35), Vector2(0.1, -0.85), Craft.HULL, 0.2)
	ci.draw_circle(Vector2(-0.85, -0.4), 0.33, Style.MARS_GLOW)
	ci.draw_rect(Rect2(-2.7, 1.75, 5.4, 0.45), paint)


## Anleger: oben die Halle, unten außen hängt das Kreuzfahrtschiff.
func _pier(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.5, 5.4, 2.1))
	ci.draw_rect(Rect2(-2.7, -1.25, 5.4, 0.45), paint)
	for x in [-1.9, 1.9]:
		ci.draw_rect(Rect2(x - 0.18, -0.4, 0.36, 1.2), Craft.SHADE)
		ci.draw_circle(Vector2(x, -1.75), 0.28, Style.GOOD if lit else Craft.DARK)
	ci.draw_rect(Rect2(-0.5, -0.5, 1.0, 0.8), Craft.DARK)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.5, 0.75), Vector2(-1.9, 0.2), Vector2(1.6, 0.2), Vector2(2.8, 1.1), Vector2(1.9, 2.0), Vector2(-2.0, 2.0)]), Craft.HULL.lightened(0.4))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.28, 1.4), Vector2(2.5, 1.4), Vector2(1.9, 2.0), Vector2(-2.0, 2.0)]), Style.SEA)
	for i in 5:
		ci.draw_circle(Vector2(-1.5 + i * 0.75, 0.85), 0.24, _lamp(lit))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.3, 0.7), Vector2(-2.3, 1.7), Vector2(-2.9, 2.0), Vector2(-2.9, 0.4)]), Style.FLAME if lit else Craft.DARK)


## Kugelpool: eine große Wasserkugel im Halter, mit Schwimmring und jemandem im Wasser.
func _pool(ci: CanvasItem, paint: Color, lit: bool) -> void:
	for x in [-2.35, 2.35]:
		ci.draw_rect(Rect2(x - 0.3, -2.4, 0.6, 4.8), Craft.SHADE)
	ci.draw_rect(Rect2(-2.7, 1.95, 5.4, 0.6), Craft.HULL.darkened(0.1))
	ci.draw_rect(Rect2(-2.7, 2.05, 5.4, 0.35), paint)
	ci.draw_rect(Rect2(-2.7, -2.6, 5.4, 0.4), Craft.HULL)
	var c := Vector2(0, -0.15)
	ci.draw_circle(c, 2.0, Style.AIR_GLOW if lit else Craft.DARK.lightened(0.1))
	ci.draw_circle(c + Vector2(0.12, 0.14), 1.8, Style.SEA if lit else Craft.DARK)
	ci.draw_arc(c, 1.45, 3.5, 4.5, 8, Color.WHITE, 0.24)
	ci.draw_arc(c + Vector2(0.65, 0.65), 0.5, 0, TAU, 20, Craft.HULL, 0.32)
	for i in 4:
		ci.draw_arc(c + Vector2(0.65, 0.65), 0.5, i * TAU / 4.0, i * TAU / 4.0 + 0.7, 5, Style.BAD, 0.32)
	ci.draw_line(c + Vector2(-0.75, 0.1), c + Vector2(0.15, -0.4), Style.GOLD, 0.3)
	ci.draw_circle(c + Vector2(0.4, -0.6), 0.3, Style.MARS_GLOW)
