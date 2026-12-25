extends "res://scripts/choices/choice.gd"
## Der Ort der Mondbasis: das Gelände von der Seite mit allem, was darunter liegt, dazu die beste Kette, ein Vorteil und ein Nachteil.

const Moon = preload("res://scripts/production/moon.gd")
const Views = preload("res://scripts/views/index.gd")

const TALL := 150.0                 # Höhe des Geländebilds
const ORE := {"eis": Craft.GLASS, "metall": Style.FLAME, "kristall": Style.DUEL}


func title() -> String:
	return "Wo baut ihr die Mondbasis?"


func card(id: String) -> Dictionary:
	var s: Dictionary = project.SITES[id]
	return {"title": s["name"], "gain": s["good"], "cost": s["bad"]}


## Was unter dem Bauplatz liegt: Rohstoff -> Menge über alle Spalten.
func ores(id: String) -> Dictionary:
	var out := {}
	var under: Dictionary = project.SITES[id]["ore"]
	for x in under:
		out[under[x][0]] = out.get(under[x][0], 0) + under[x][1]
	return out


## Die Ware mit dem reichsten Vorkommen.
func best(id: String) -> String:
	var have := ores(id)
	return Moon.CHAINS.keys().reduce(func(a: String, b: String) -> String: return b if have.get(Moon.CHAINS[b][0], 0) > have.get(Moon.CHAINS[a][0], 0) else a)


func draw_card(r: Rect2, id: String) -> void:
	var c := card(id)
	var x := r.position.x + 20.0
	var wide := r.size.x - 40.0
	W.text(draft, Vector2(x, r.position.y + 36.0), c["title"], 24)
	picture(Rect2(x, r.position.y + 50.0, wide, TALL), id)
	var y := r.position.y + 50.0 + TALL + 22.0
	var have := ores(id)
	for raw in Moon.RAW:
		draft.draw_circle(Vector2(x + 6.0, y - 5.0), 5.0, ORE[raw])
		W.text(draft, Vector2(x + 16.0, y), "%s %d" % [Moon.RAW[raw], have.get(raw, 0)], Style.SMALL, Style.TEXT if have.get(raw, 0) > 1 else Style.DIM)
		x += wide / 3.0
	x = r.position.x + 20.0
	var good := best(id)
	W.text(draft, Vector2(x, y + 34.0), "Beste Kette: %s" % Moon.NAMES[good], Style.MEDIUM, Style.GOLD)
	W.text(draft, Vector2(x, y + 54.0), "%s fördern, im Modul %s verarbeiten" % [Moon.RAW[Moon.CHAINS[good][0]], project.types[Moon.CHAINS[good][1]]["name"]], Style.SMALL, Style.DIM)
	y += 70.0
	for k in [["gain", "haken", Style.GOOD], ["cost", "kreuz", Style.BAD]]:
		Symbols.draw(draft, k[1], Vector2(x + 6.0, y + 10.0), 6.0, k[2])
		y += W.para(draft, Vector2(x + 22.0, y), wide - 22.0, c[k[0]]) + 8.0


## Das Raster des Bauplatzes: Fels, Schatten, Vorkommen und das Basislager an seinem Platz.
func picture(r: Rect2, id: String) -> bool:
	var s: Dictionary = project.SITES[id]
	# Unten bleibt ein Streifen Fels frei, damit auch die tiefsten Spalten Boden haben
	var cell := Vector2(r.size.x / project.COLS, r.size.y / (project.ROWS + 0.7))
	draft.draw_rect(r, Style.SPACE)
	for i in 30:
		var h := absi(hash(i * 31 + 7))
		draft.draw_rect(Rect2(r.position + Vector2(h % int(r.size.x - 2.0), (h >> 12) % int(r.size.y - 2.0)), Vector2(1.5, 1.5)), Color(1, 1, 1, 0.12 + 0.05 * (h % 5)))
	var dark: float = 0.55 if s["shade"] < project.ROWS else 0.0
	for x in project.COLS:
		var top: float = r.position.y + s["ground"][x] * cell.y
		var left: float = r.position.x + x * cell.x
		var tone: Color = Style.MOON_GROUND.darkened(dark)
		draft.draw_rect(Rect2(left, top, cell.x + 0.5, r.end.y - top), tone)
		draft.draw_rect(Rect2(left, top, cell.x + 0.5, 3.0), tone.lightened(0.25))
		if x in s["roof"]:
			draft.draw_rect(Rect2(left, r.position.y, cell.x + 0.5, cell.y), Style.MOON_GROUND.darkened(0.35))
			draft.draw_rect(Rect2(left, r.position.y + cell.y - 3.0, cell.x + 0.5, 3.0), Style.MOON_GROUND.darkened(0.6))
		if s["ore"].has(x):
			var n: int = s["ore"][x][1]
			for k in n:
				var at := Vector2(left + cell.x * (0.5 + 0.26 * (k - (n - 1) * 0.5)), r.end.y - 8.5)
				draft.draw_circle(at, 6.0, Style.BACK)
				draft.draw_circle(at, 4.5, ORE[s["ore"][x][0]])
	# Licht: wo die Sonne hinkommt, ist der Rand hell
	if s["shade"] < project.ROWS:
		var y: float = r.position.y + s["shade"] * cell.y
		draft.draw_rect(Rect2(r.position.x, y, r.size.x, r.end.y - y), Color(Style.SPACE, 0.35))
		draft.draw_dashed_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Style.GOLD, 1.0, 5.0)
	var k: float = minf(cell.x, cell.y) / project.CELL
	draft.draw_set_transform(r.position + Vector2(3.5 * cell.x, s["ground"][3] * cell.y - 2.7 * k), 0.0, Vector2.ONE * k)
	Views.of(project.key).module(draft, "kern", Craft.PAINT[0])
	draft.draw_set_transform(Vector2.ZERO)
	draft.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
	return true
