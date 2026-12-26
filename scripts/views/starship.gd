extends "res://scripts/views/view.gd"
## Das Sternenschiff von der Seite: Es fliegt nach rechts, die Außenhaut wächst mit jedem Modul.
##
## Unter der Tabelle steht immer, wie weit es jetzt käme und was am meisten hilft, siehe foot().
## Waren verladet ihr an der Brücke: je Teil ein Knopf, solange einer davon gewählt ist, liegt die Ladeliste über den unteren Feldern.

const Ship = preload("res://scripts/projects/starship.gd")
const Goods = preload("res://scripts/goods.gd")

const SKIN := 4.0                   # so weit steht die Außenhaut über, in Pixeln
const LINE := 21.0                  # Höhe eines Teils in der Ladeliste
## Die Regeln nennen Module ohne Artikel, für „Baut …“ braucht es einen.
const ONE := {"Rumpfstück": "ein Rumpfstück", "Triebwerk": "ein Triebwerk", "Reaktor": "einen Reaktor",
	"Bordgehirn": "ein Bordgehirn", "Bordwerft": "eine Bordwerft", "Waldkuppel": "eine Waldkuppel"}


func rows() -> Array:
	return [["frei", "Strom übrig"]] + Ship.PARTS.map(func(p: String) -> Array: return [p, Ship.PART_INFO[p]["name"]])


func words() -> Dictionary:
	return super.words().merged({"gebaut": "eingebaut", "blocked": "Kein Weg hinein: Baut erst den Nachbarn oder lasst eine Seite frei",
		"drawn": "%s eingezeichnet. Mit „Bauen“ setzt die Werft es gleich ein.", "made": "%s ist eingebaut"}, true)


func freight() -> bool:
	return false


func hint(y) -> String:
	if y.mode in ["wahl", "greifen"]:
		var ahead: Dictionary = y.st().status(_camp(y), {"modules": y.preview()})
		if ahead["stage"] > y.st().status(_camp(y))["stage"]:
			return "Mit dem ganzen Plan kommt ihr weiter: %s." % ahead["name"]
		return "Die Spalte „geplant“ zeigt schon, was sich ändert. Versetzen kostet nichts."
	var part := _chosen(y)
	if part != "":
		var problem: String = y.st().equip_problem(_camp(y), part)
		return problem + "." if problem != "" else "OK verlädt %s. Das bleibt an Bord und fliegt mit." % Goods.text(y.st().payment(_camp(y), part))
	if not y.st().departed.is_empty():
		return "Das Sternenschiff ist schon unterwegs. Name und Aussehen dürft ihr noch ändern."
	return "Die Werft setzt gleich ein, was ihr bezahlt. Waren verladet ihr an der Brücke in der Mitte."


## Auf der Karte der Brücke.
func line_text(y) -> String:
	if not y.st().departed.is_empty():
		return "Es ist unterwegs zu den Sternen."
	var n: int = y.st().seats()
	return "Hier verladet ihr Waren. Platz für %d aus eurer Besatzung." % n


## An der Brücke für jedes Teil ein Knopf zum Verladen. Das Menü bleibt danach offen, damit ihr weiter verladen könnt.
func actions(y, m: Dictionary) -> Array:
	if not y.st().is_core(m["uid"]):
		return super.actions(y, m)
	if not y.st().departed.is_empty():
		return []                   # unterwegs verlädt niemand mehr
	return Ship.PARTS.map(func(p: String) -> Array: return [Ship.PART_INFO[p]["name"], _load.bind(y, p)])


func _load(y, part: String) -> void:
	var view = y.hangar.view
	var problem: String = y.st().equip(view.camp, view.player, part)
	if problem != "":
		y.hangar._say(problem, "kreuz")
		return
	view.sound("buy")
	y.hangar._say("Verladen: %s ist jetzt bei %d" % [Ship.PART_INFO[part]["name"], y.st().status(view.camp)["parts"][part]["value"]], "haken")
	view.saved_state.emit()


## Das Teil, dessen Knopf an der Brücke gerade gewählt ist, sonst "".
func _chosen(y) -> String:
	if not y.st().departed.is_empty() or y.mode != "menue" or not y.st().is_core(y.st().at(y.at).get("uid", "")) or y.button >= Ship.PARTS.size():
		return ""
	return Ship.PARTS[y.button]


static func _camp(y):
	return y.hangar.view.camp


# --- Wie weit es kommt ------------------------------------------------------------------------

## Was am meisten hilft: der Satz zu dem Teil, dem am meisten fehlt, danach die Waren. "" auf der höchsten Stufe.
static func advice(now: Dictionary) -> String:
	var best := ""
	var most := 0
	for part in Ship.PARTS:
		var p: Dictionary = now["parts"][part]
		if p["need"] - p["value"] > most:
			most = p["need"] - p["value"]
			best = p["name"]
	for s in now["missing"]:
		if best != "" and s.begins_with(best + ":"):
			return first(s)
	return first(now["missing"][0]) if not now["missing"].is_empty() else ""


## Von zwei Vorschlägen nur den naheliegenden.
static func first(s: String) -> String:
	var out := s.get_slice(" oder ", 0).trim_suffix(".") + "."
	for name in ONE:
		out = out.replace("Baut %s." % name, "Baut %s." % ONE[name])
	return out


## Drei Halte auf dem Weg zu den Sternen, daneben der erreichte. Ein Ring zeigt, wohin der ganze Plan käme. Darunter die Hilfe.
func foot(y, r: Rect2, _now: Dictionary, _then: Dictionary) -> void:
	var st: Project = y.st()
	var now: Dictionary = st.status(_camp(y))
	var plan: Dictionary = st.status(_camp(y), {"modules": y.preview()}) if st.departed.is_empty() else now
	y.ci.draw_line(r.position, Vector2(r.end.x, r.position.y), Style.DIVIDER, 1.0)
	var at := r.position + Vector2(7, 14)
	for stage in range(1, Ship.LAST + 1):
		var c := at + Vector2((stage - 1) * 20.0, 0)
		if stage > 1:
			y.ci.draw_line(c - Vector2(14, 0), c - Vector2(6, 0), Style.GOLD if stage <= now["stage"] else Style.DIVIDER, 2.0)
		y.ci.draw_circle(c, 5.0, Style.GOLD if stage <= now["stage"] else Style.DIVIDER)
		if stage == plan["stage"] and plan["stage"] > now["stage"]:
			y.ci.draw_arc(c, 5.0, 0, TAU, 20, Style.GOOD, 2.0)
	W.slim(y.ci, r.position + Vector2(62, 19), now["name"], Style.SMALL, Style.GOLD, r.size.x - 62.0)
	var help := advice(now)
	if not st.departed.is_empty():
		help = "Es ist unterwegs zu den Sternen."
	elif help == "":
		help = "Weiter kann kein Schiff kommen."
	W.para(y.ci, r.position + Vector2(0, 26), r.size.x, help, Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3)


## Die Ladeliste unter der Brücke: je Teil seine Güte, wie viele Ladungen an Bord sind und was die nächste kostet. Unten die Waren an Bord.
func _page(y, r: Rect2) -> void:
	var st: Project = y.st()
	var now: Dictionary = st.status(_camp(y))
	y.ci.draw_rect(r, Style.PANEL)
	for i in Ship.PARTS.size():
		var part: String = Ship.PARTS[i]
		var p: Dictionary = now["parts"][part]
		var line := Rect2(r.position.x, r.position.y + i * LINE, r.size.x, LINE)
		var base := line.position.y + 16.0
		if i == y.button:
			y.ci.draw_rect(line, Style.SELECTED)
			y.ci.draw_rect(line.grow(-1.0), Color.WHITE, false, 1.5)
		var enough: bool = now["next"] == 0 or p["value"] >= p["need"]
		W.text(y.ci, Vector2(r.position.x + 8.0, base), p["name"], Style.SMALL)
		W.text(y.ci, Vector2(r.position.x + 92.0, base), "%d" % p["value"] if now["next"] == 0 else "%d von %d" % [p["value"], p["need"]], Style.SMALL, Style.GOOD if enough else Style.TEXT)
		W.pips(y.ci, Vector2(r.position.x + 150.0, line.position.y + 5.5), st.loads[part], Ship.LOADS_MAX, Style.GOLD)
		var told := _price(y, part)
		W.slim(y.ci, Vector2(r.position.x + 186.0, base), told[0], Style.SMALL, told[1], r.size.x - 192.0)
		y.hangar.hits.append([line, func() -> void:
			if y.button == i:
				y.confirm()
			else:
				y.button = i])
	var low := r.position.y + Ship.PARTS.size() * LINE + 15.0
	W.text(y.ci, Vector2(r.position.x + 8.0, low), "An Bord", Style.SMALL, Style.DIM)
	for i in Goods.KEYS.size():
		var g: String = Goods.KEYS[i]
		var have: int = now["supplies"][g]
		var s := "%d" % have if now["next"] == 0 else "%d von %d" % [have, now["supply_need"]]
		W.value(y.ci, r.position.x + 92.0 + i * 88.0, low, g, s, Style.SMALL, Style.GOOD if have >= now["supply_need"] else Style.TEXT, Style.TEXT)


## [Text, Farbe]: was die nächste Ladung dieses Teils kostet, mit dem Tausch, falls eine Ware fehlt.
func _price(y, part: String) -> Array:
	var cost: Dictionary = y.st().load_cost(part)
	if cost.is_empty():
		return ["voll beladen", Style.DIM]
	var pay: Dictionary = y.st().payment(_camp(y), part)
	if pay.is_empty():
		return [_short(cost), Style.BAD]
	var same: bool = Goods.KEYS.all(func(g: String) -> bool: return pay.get(g, 0) == cost.get(g, 0))
	return [_short(cost) if same else "Tausch: " + _short(pay), Style.TEXT]


## Von allem dasselbe steht kürzer, sonst passt es nicht in die Zeile.
static func _short(what: Dictionary) -> String:
	if what.size() == Goods.KEYS.size() and what.values().min() == what.values().max():
		return "von allem %d" % what.values()[0]
	return Goods.text(what)


# --- Das Schiff --------------------------------------------------------------------------------

## Außenhaut hinter den Modulen, vorn eine Spitze und hinten die Düsen. So sieht auch das kleinste Schiff nach einem aus.
func modules(y, grid: Rect2, list: Array, dark: Array) -> void:
	var skin := Craft.SHADE.darkened(0.45)
	for grow in [SKIN + 1.5, SKIN]:
		for m in list:
			var r := box(grid.position, Project.cell(m)).grow(grow).intersection(grid)
			y.ci.draw_rect(r, Craft.SHADE if grow > SKIN else skin)
	for m in list:
		var c := Project.cell(m)
		var r := box(grid.position, c)
		if c.y == Ship.CORE.y and c.x < y.st().cols - 1 and not list.any(func(o: Dictionary) -> bool: return o["y"] == c.y and o["x"] > c.x):
			var nose := PackedVector2Array([Vector2(r.end.x + SKIN, r.position.y + 4.0), Vector2(r.end.x + 22.0, r.get_center().y), Vector2(r.end.x + SKIN, r.end.y - 4.0)])
			y.ci.draw_colored_polygon(nose, skin)
			y.ci.draw_polyline(nose, Craft.SHADE, 1.5)
		if c.y == Ship.CORE.y and c.x > 0 and not list.any(func(o: Dictionary) -> bool: return o["y"] == c.y and o["x"] < c.x):
			for side in [-13.0, 13.0]:
				var at := Vector2(r.position.x - SKIN, r.get_center().y + side)
				y.ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -4), at + Vector2(-9, -8), at + Vector2(-9, 8), at + Vector2(0, 4)]), Craft.SHADE)
				y.ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-10, -5), at + Vector2(-20, 0), at + Vector2(-10, 5)]), Color(Style.WISSEN, 0.7))
	super.modules(y, grid, list, dark)


## Der Kreis um die Brücke: Solange der Schwerpunkt darin liegt, schiebt der Antrieb gerade. Eine Warnung steht am eingebauten Reaktor.
func marks(y, grid: Rect2, list: Array, then: Dictionary) -> void:
	if _chosen(y) != "":
		_page(y, Rect2(grid.position + Vector2(0, 3.0 * FIELD), Vector2(grid.size.x, 2.0 * FIELD)))
		return
	var middle := box(grid.position, Ship.CORE).get_center()
	y.ci.draw_arc(middle, Project.CALM * FIELD, 0, TAU, 32, Color(Style.TEXT, 0.55), 1.0)
	var mark: Vector2 = middle + then["off"] * FIELD
	y.ci.draw_circle(mark, 5.0, Style.SPACE)
	y.ci.draw_circle(mark, 3.5, Style.GOOD if then["spin"] == 0.0 else Style.BAD)
	for m in list:
		if m["type"] == "solar" and Project.DIRS.size() - y.st().around(list, m).size() < 2:
			Symbols.draw(y.ci, "warnung", box(grid.position, Project.cell(m)).position + Vector2(FIELD - 11.0, 10), 7.0, Style.BAD)


# --- Die Module, in Metern um die Mitte. Rechts ist vorn ---------------------------------------------

func module(ci: CanvasItem, type: String, paint: Color, lit := true) -> void:
	match type:
		"kern": _bridge(ci, paint, lit)
		"rumpf": _plate(ci, paint)
		"antrieb": _engine(ci, paint, lit)
		"solar": _reactor(ci, paint, lit)
		"wohnen": _cabins(ci, paint, lit)
		"denker": _brain(ci, paint, lit)
		"werft": _yard(ci, paint, lit)
		"arche": _forest(ci, paint, lit)
		_: super(ci, type, paint, lit)


static func _lamp(lit: bool) -> Color:
	return Craft.LAMP if lit else Craft.DARK.darkened(0.3)


## Brücke: rundes Fenster mit Blick nach vorn, darunter die Pulte.
func _bridge(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.5, 5.4, 5.0))
	ci.draw_circle(Vector2.ZERO, 1.95, Craft.DARK)
	ci.draw_circle(Vector2.ZERO, 1.65, Style.SEA_DEEP if lit else Craft.DARK.darkened(0.3))
	for p in [Vector2(-0.8, -0.7), Vector2(0.5, -1.0), Vector2(1.0, -0.2), Vector2(-0.2, -0.3)]:
		ci.draw_circle(p, 0.14, Color.WHITE)
	ci.draw_rect(Rect2(-1.3, 0.45, 2.6, 0.4), Craft.HULL)
	for x in [-0.8, 0.0, 0.8]:
		ci.draw_circle(Vector2(x, 0.65), 0.17, _lamp(lit))
	ci.draw_rect(Rect2(-2.7, 1.95, 5.4, 0.4), paint)


## Rumpfstück: genietete Platten über Kreuz verstrebt.
func _plate(ci: CanvasItem, paint: Color) -> void:
	ci.draw_rect(Rect2(-2.7, -2.5, 5.4, 5.0), Craft.SHADE)
	ci.draw_rect(Rect2(-2.7, -2.5, 5.4, 0.6), Craft.HULL)
	ci.draw_rect(Rect2(-2.1, -1.6, 4.2, 3.2), Craft.SHADE.darkened(0.35))
	ci.draw_line(Vector2(-2.1, -1.6), Vector2(2.1, 1.6), Craft.HULL, 0.45)
	ci.draw_line(Vector2(-2.1, 1.6), Vector2(2.1, -1.6), Craft.HULL, 0.45)
	ci.draw_circle(Vector2.ZERO, 0.65, Craft.HULL)
	for x in [-2.4, 2.4]:
		for y in [-1.6, -0.5, 0.6, 1.6]:
			ci.draw_circle(Vector2(x, y), 0.16, Craft.DARK)
	ci.draw_rect(Rect2(-2.7, 1.95, 5.4, 0.4), paint)


## Triebwerk: Spulen um die Röhre, hinten die Düse mit blauem Strahl.
func _engine(ci: CanvasItem, paint: Color, lit: bool) -> void:
	if lit:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-1.4, -1.1), Vector2(-2.9, -0.4), Vector2(-2.9, 0.4), Vector2(-1.4, 1.1)]), Style.WISSEN)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.3, -2.1), Vector2(-0.9, -1.0), Vector2(-0.9, 1.0), Vector2(-2.3, 2.1), Vector2(-1.9, 1.0), Vector2(-1.9, -1.0)]), Craft.DARK.lightened(0.15))
	ci.draw_rect(Rect2(-0.9, -1.3, 3.6, 2.6), Craft.HULL.darkened(0.15))
	for x in [-0.6, 0.45, 1.5]:
		ci.draw_rect(Rect2(x, -2.0, 0.65, 4.0), Craft.FOIL)
		ci.draw_rect(Rect2(x, -2.0, 0.65, 0.9), Craft.FOIL.lightened(0.35))
	ci.draw_rect(Rect2(-0.9, 1.0, 3.6, 0.4), paint)


## Reaktor: glühender Kern im Ring, oben und unten die Kühlrippen.
func _reactor(ci: CanvasItem, paint: Color, lit: bool) -> void:
	for x in [-2.4, -1.5, -0.6, 0.3, 1.2, 2.1]:
		ci.draw_rect(Rect2(x, -2.7, 0.35, 5.4), Craft.SHADE)
	ci.draw_circle(Vector2.ZERO, 2.1, Craft.DARK)
	ci.draw_arc(Vector2.ZERO, 1.85, 0, TAU, 28, paint, 0.4)
	ci.draw_circle(Vector2.ZERO, 1.35, Style.FLAME if lit else Craft.DARK.darkened(0.3))
	if lit:
		ci.draw_circle(Vector2.ZERO, 0.85, Style.HEAT_HOT)
	for i in 3:
		ci.draw_line(Vector2.from_angle(i * TAU / 3.0 - PI / 2.0) * 1.0, Vector2.from_angle(i * TAU / 3.0 - PI / 2.0) * 2.1, Craft.HULL, 0.4)


## Kabinen: zwei Reihen Bullaugen, hinter manchen brennt Licht.
func _cabins(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._hull(ci, Rect2(-2.7, -2.3, 5.4, 4.6))
	for i in 3:
		for j in 2:
			var c := Vector2(-1.65 + i * 1.65, -1.05 + j * 1.7)
			ci.draw_circle(c, 0.68, Craft.DARK)
			ci.draw_circle(c, 0.5, _lamp(lit) if (i + j) % 3 != 1 else Style.SEA_DEEP)
	ci.draw_rect(Rect2(-2.7, 1.55, 5.4, 0.4), paint)


## Bordgehirn: leuchtende Knoten, alle miteinander verbunden.
func _brain(ci: CanvasItem, paint: Color, lit: bool) -> void:
	ci.draw_rect(Rect2(-2.6, -2.5, 5.2, 5.0), Craft.HULL.darkened(0.1))
	ci.draw_rect(Rect2(-2.1, -2.0, 4.2, 3.7), Craft.DARK.darkened(0.4))
	var glow := Style.WISSEN if lit else Craft.DARK.lightened(0.15)
	var dots := [Vector2(0, -0.15), Vector2(-1.4, -1.2), Vector2(0.2, -1.5), Vector2(1.5, -0.8), Vector2(1.2, 1.0), Vector2(-0.3, 1.2), Vector2(-1.5, 0.5)]
	for i in range(1, dots.size()):
		ci.draw_line(dots[0], dots[i], glow.darkened(0.35), 0.18)
		ci.draw_line(dots[i], dots[i % (dots.size() - 1) + 1], glow.darkened(0.35), 0.18)
	for i in dots.size():
		ci.draw_circle(dots[i], 0.55 if i == 0 else 0.33, glow)
	ci.draw_rect(Rect2(-2.6, 1.95, 5.2, 0.4), paint)


## Bordwerft: offene Halle, der Kran hält ein kleines neues Schiff.
func _yard(ci: CanvasItem, paint: Color, lit: bool) -> void:
	ci.draw_rect(Rect2(-2.7, -2.5, 5.4, 5.0), Craft.DARK.darkened(0.3))
	for x in [-2.7, 2.2]:
		ci.draw_rect(Rect2(x, -2.5, 0.5, 5.0), Craft.SHADE)
	ci.draw_rect(Rect2(-2.7, -2.5, 5.4, 0.6), Style.GOLD)
	for i in 4:
		ci.draw_line(Vector2(-2.1 + i * 1.3, -1.9), Vector2(-1.7 + i * 1.3, -2.5), Craft.DARK, 0.3)
	ci.draw_line(Vector2(0, -1.9), Vector2(0, -0.6), Craft.HULL, 0.2)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-1.6, -0.5), Vector2(0.7, -0.5), Vector2(1.7, 0.2), Vector2(0.7, 0.9), Vector2(-1.6, 0.9)]), Craft.HULL)
	ci.draw_circle(Vector2(0.6, 0.2), 0.32, Style.SEA if lit else Craft.DARK)
	ci.draw_rect(Rect2(-2.0, -0.2, 0.4, 0.8), Craft.SHADE)
	if lit:
		ci.draw_circle(Vector2(-0.8, 1.0), 0.4, Style.HEAT_HOT)
	ci.draw_rect(Rect2(-2.7, 1.95, 5.4, 0.4), paint)


## Waldkuppel: Bäume und ein Haus unter Glas.
func _forest(ci: CanvasItem, paint: Color, lit: bool) -> void:
	Craft._dome(ci, 2.7, Color(Craft.GLASS, 0.35))
	var leaf := Style.GRASS.lightened(0.2) if lit else Style.FOREST.darkened(0.4)
	for t in [[-1.7, 0.6], [-0.7, 0.95], [1.9, 0.5]]:
		var x: float = t[0]
		ci.draw_rect(Rect2(x - 0.12, 0.1, 0.24, 0.8), Style.SHADE_WOOD)
		for k in 2:
			var top: float = -t[1] * 1.6 + k * 0.7
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x, top - 0.6), Vector2(x + 0.6, top + 0.7), Vector2(x - 0.6, top + 0.7)]), leaf)
	ci.draw_rect(Rect2(0.3, 0.0, 1.0, 0.9), Craft.HULL)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(0.1, 0.05), Vector2(0.8, -0.6), Vector2(1.5, 0.05)]), Style.TOWER)
	ci.draw_rect(Rect2(0.6, 0.3, 0.4, 0.35), _lamp(lit))
	ci.draw_rect(Rect2(-2.7, 0.9, 5.4, 1.5), Craft.HULL.darkened(0.1))
	ci.draw_rect(Rect2(-2.7, 0.9, 5.4, 0.4), Style.GRASS.darkened(0.0 if lit else 0.5))
	ci.draw_rect(Rect2(-2.7, 1.6, 5.4, 0.4), paint)
