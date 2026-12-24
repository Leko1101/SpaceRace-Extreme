extends "res://scripts/views/view.gd"
## Die Mondbasis von der Seite auf echtem Boden: Fels und Höhle, was darunter liegt, wo Licht hinkommt und wo es steil ist.

const Moon = preload("res://scripts/production/moon.gd")

const Goods = preload("res://scripts/goods.gd")

const ORE := {"eis": Craft.GLASS, "metall": Style.FLAME, "kristall": Style.DUEL}

func rows() -> Array:
	return [["frei", "Strom übrig"], ["platz", "Plätze"], ["docks", "Rampen"], ["wissen", "Wissen/Woche"], ["geld", "€/Woche"], ["ketten", "Ketten"], ["waren", "Waren je W."]]


func words() -> Dictionary:
	return super.words().merged({"unterwegs": "gelandet, der Rover holt es", "lines": "Mondfähren", "line": "Fähre einrichten", "line_off": "Fähre beenden",
		"line_less": "Eine Mondfähre weniger", "line_done": "Mondfähre steht: Sie holt zum Wochenende bis zu %d Waren" % Goods.FERRY_LOAD,
		"blocked": "Noch kein Halt: erst muss stehen, woran es hängt"}, true)


## Stand der Mondfähre auf der Karte des Basislagers.
func line_text(y) -> String:
	var st: Project = y.st()
	var left: int = Goods.PICKUPS - st.pickups
	if left > 0:
		return "Mondfähre: Holt vorher noch %s selbst Waren ab" % ("einmal" if left == 1 else "%d-mal" % left)
	if st.lines == 0:
		return "Mondfähre: %d € je Woche, bringt bis zu %d Waren nach Hause" % [Goods.FERRY_COST, Goods.FERRY_LOAD]
	return "%d Mondfähre%s, je %d € und bis zu %d Waren. Bei zu wenig Geld wartet sie." % [st.lines, "" if st.lines == 1 else "n", Goods.FERRY_COST, Goods.FERRY_LOAD]


func ground(st: Project, c: Vector2i) -> float:
	return 1.5 if st.steep(c) else 1.0


func hint(y) -> String:
	if y.mode in ["wahl", "greifen"]:
		return super.hint(y)
	var under: Array = y.st().ore(y.at.x)
	var text := "Unter dieser Spalte liegt %s %d: Dort lohnt eine Mine." % [Moon.RAW[under[0]], under[1]] if not under.is_empty() else "Punkte im Fels sind Vorkommen. Eine Mine fördert, was unter ihr liegt."
	return text + " Alles kommt über den Landeplatz, dann bringt ihr es an seinen Platz."


## Eine Fabrik neben der Mine mit dem passenden Rohstoff hilft, sonst zählt der Lärm.
func bond(st: Project, a: Dictionary, b: Dictionary) -> int:
	for k in [[a, b], [b, a]]:
		if k[0]["type"] in Moon.MINES and not st.ore(k[0]["x"]).is_empty():
			var raw: String = st.ore(k[0]["x"])[0]
			if Moon.CHAINS.values().any(func(c: Array) -> bool: return c[0] == raw and c[1] == k[1]["type"]):
				return 1
	return super.bond(st, a, b)


## Himmel oder Höhle, davor der Fels in Stufen. Am Hang stehen Stützen, unter der gestrichelten Linie bleibt es dunkel.
func background(y, grid: Rect2) -> void:
	super.background(y, grid)
	var site: Dictionary = y.st().SITES[y.st().site]
	var dark: float = 0.5 if site["shade"] < y.st().rows else 0.0
	var rock: Color = Style.MOON_GROUND.darkened(0.3 + dark)
	var edge := rock.lightened(0.3)
	if not site["roof"].is_empty():
		var wide: float = site["roof"].size() * FIELD
		y.ci.draw_rect(Rect2(grid.position, Vector2(wide, grid.size.y)), Style.MOON_GROUND.darkened(0.8))
		y.ci.draw_rect(Rect2(grid.position, Vector2(wide, FIELD)), rock)
		y.ci.draw_rect(Rect2(grid.position + Vector2(0, FIELD - 3.0), Vector2(wide, 3)), edge)
	for x in y.st().cols:
		var top: float = grid.position.y + minf(site["ground"][x] * FIELD, grid.size.y - 5.0)
		var left: float = grid.position.x + x * FIELD
		y.ci.draw_rect(Rect2(left, top, FIELD, grid.end.y - top), rock)
		y.ci.draw_rect(Rect2(left, top, FIELD, 3), edge)
		for i in 3:
			var h := absi(hash([x, i, 5]))
			var at := Vector2(left + 8.0 + h % 36, top + 12.0 + (h >> 8) % 30)
			if at.y < grid.end.y - 18.0:
				y.ci.draw_circle(at, 2.0 + (h >> 16) % 3, rock.darkened(0.18))
		var c := Vector2i(x, site["ground"][x] - 1)
		if y.st().steep(c):
			var r := box(grid.position, c)
			for k in 3:
				var at := r.position.x + 9.0 + k * 17.0
				y.ci.draw_line(Vector2(at, r.end.y), Vector2(at + 7.0, r.end.y - 8.0), Style.TARGET, 1.5)
	if dark > 0.0:
		var line: float = grid.position.y + site["shade"] * FIELD
		y.ci.draw_dashed_line(Vector2(grid.position.x, line), Vector2(grid.end.x, line), Style.GOLD, 1.0, 5.0)
		W.text(y.ci, Vector2(grid.position.x + 6.0, line - 5.0), "ab hier oben Licht", Style.SMALL, Style.GOLD)


## Röhren verbinden auch schräg, danach die Module selbst.
func modules(y, grid: Rect2, list: Array, dark: Array) -> void:
	for m in list:
		for step in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
			var o := Project.find_at(list, Project.cell(m) + step)
			if not o.is_empty():
				y.ci.draw_line(box(grid.position, Project.cell(m)).get_center(), box(grid.position, Project.cell(o)).get_center(), Craft.DARK, 10.0)
	super.modules(y, grid, list, dark)


## Vorkommen am unteren Rand, auch wenn darüber schon etwas steht. Dazu der Rover und die Spur eines Meteoriten.
func marks(y, grid: Rect2, list: Array, _then: Dictionary) -> void:
	for x in y.st().cols:
		var under: Array = y.st().ore(x)
		for k in (under[1] if not under.is_empty() else 0):
			var at := Vector2(grid.position.x + (x + 0.5) * FIELD + 13.0 * (k - (under[1] - 1) * 0.5), grid.end.y - 8.0)
			y.ci.draw_circle(at, 6.0, Style.BACK)
			y.ci.draw_circle(at, 4.5, ORE[under[0]])
	for m in list:
		var r := box(grid.position, Project.cell(m))
		if m["state"] == "unterwegs":
			var c := r.position + Vector2(15, 12)
			y.ci.draw_rect(Rect2(c - Vector2(9, 4), Vector2(18, 7)), Style.GOLD)
			y.ci.draw_rect(Rect2(c + Vector2(2, -9), Vector2(6, 5)), Craft.GLASS)
			for w in [-6.0, 0.0, 6.0]:
				y.ci.draw_circle(c + Vector2(w, 5), 3.0, Craft.DARK)
		elif m.get("hit", 0) > 0:
			var c := r.position + Vector2(16, 36)
			for i in 5:
				y.ci.draw_line(c, c + Vector2.from_angle(i * TAU / 5.0 + 0.4) * 12.0, Style.HEAT_COOL, 2.0)
			y.ci.draw_circle(c, 5.0, Style.HEAT_DANGER)


## Die Module, die es nur auf dem Mond gibt. Alle anderen sehen aus wie an der Station.
func module(ci: CanvasItem, type: String, paint: Color, lit := true) -> void:
	var lamp := Craft.LAMP if lit else Craft.DARK.darkened(0.3)
	match type:
		"mine", "bergwerk":
			# Förderturm mit Rad, das Bergwerk hat zwei und dazu eine Halle
			for x: float in ([0.0] if type == "mine" else [-1.3, 1.3]):
				for side in [-1.0, 1.0]:
					ci.draw_line(Vector2(x + side * 1.2, 2.6), Vector2(x + side * 0.3, -1.6), Craft.SHADE, 0.35)
				for y in [0.0, 1.4]:
					ci.draw_line(Vector2(x - 0.8, y), Vector2(x + 0.8, y), Craft.SHADE.darkened(0.2), 0.2)
				ci.draw_line(Vector2(x, -1.7), Vector2(x, 2.6), Craft.DARK, 0.12)
				ci.draw_arc(Vector2(x, -1.8), 0.75, 0, TAU, 20, Craft.FOIL, 0.3)
				ci.draw_circle(Vector2(x, -1.8), 0.25, lamp)
			ci.draw_rect(Rect2(-2.6, 1.7, 5.2, 0.9), Craft.HULL.darkened(0.15))
			ci.draw_rect(Rect2(-2.6, 1.9, 5.2, 0.35), paint)
		"atelier":
			ci.draw_rect(Rect2(-2.6, -0.6, 5.2, 3.2), Craft.HULL)
			ci.draw_rect(Rect2(-2.6, 1.8, 5.2, 0.8), Craft.HULL.darkened(0.28))
			ci.draw_rect(Rect2(-2.6, 1.2, 5.2, 0.4), paint)
			for x in [-1.75, 1.75]:
				ci.draw_rect(Rect2(x - 0.4, -0.1, 0.8, 0.8), lamp)
			# Kristall unter der Glashaube
			Craft._dome(ci, 1.5, Color(Craft.GLASS, 0.35))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -0.5), Vector2(0.6, 0.2), Vector2(0, 0.9), Vector2(-0.6, 0.2)]), Style.DUEL if lit else Craft.DARK)
		"siedlung":
			# drei Kuppeln, hinter den Fenstern brennt Licht
			for d in [[-1.6, 1.0], [1.6, 1.0], [0.0, 1.7]]:
				var pts := PackedVector2Array()
				for i in 13:
					pts.append(Vector2(d[0], 1.6) + Vector2.from_angle(PI + PI * i / 12.0) * Vector2(d[1], d[1] * 1.5))
				ci.draw_colored_polygon(pts, Craft.HULL if d[0] == 0.0 else Craft.HULL.darkened(0.15))
				ci.draw_polyline(pts, Craft.SHADE.darkened(0.2), 0.14)
			for p in [Vector2(-1.9, 0.9), Vector2(-0.55, 0.0), Vector2(0.55, 0.0), Vector2(-0.55, 0.95), Vector2(0.55, 0.95), Vector2(1.9, 0.9)]:
				ci.draw_circle(p, 0.32, lamp)
			ci.draw_rect(Rect2(-2.7, 1.6, 5.4, 1.0), Craft.SHADE)
			ci.draw_rect(Rect2(-2.7, 1.8, 5.4, 0.4), paint)
		_: super(ci, type, paint, lit)
