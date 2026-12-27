extends "res://scripts/choices/choice.gd"
## Die Zwickmühle des Sternenschiffs: Die ganze Erde will eine Botschaft mitschicken. Texte und Folgen stehen in projects/starship_message.gd,
## hier kommen das Bild dazu und was die Antwort bei eurem Schiff von heute ändert.

const Message = preload("res://scripts/projects/starship_message.gd")
const Views = preload("res://scripts/views/index.gd")

const TALL := 160.0                 # Höhe des Bildes
const SHIP := Vector2(230, 116)     # in dieses Feld passt euer Schiff, egal wie groß es ist
const FIGURES := 52.0               # Höhe der Zahlen unten auf der Karte
const COLUMNS: Array[float] = [0.0, 0.3, 0.6, 1.0]      # Grenzen der drei Spalten, Teil der Breite: Das Ziel braucht am meisten Platz
const LETTERS := 6
const CLOTHES: Array[Color] = [Style.METAL, Style.GOOD, Style.TARGET, Style.WISSEN, Style.MOON]


func title() -> String:
	return "Die ganze Erde will eurem Sternenschiff etwas mitgeben"


# --- Was die Antworten ändern --------------------------------------------------------------

## Die Zahlen für die Karte: [Beschriftung, Wert, ist es besser als vorher?]
func figures(id: String) -> Array:
	var seen: Dictionary = project.preview(camp, {"bonus": Message.ROOM} if id == "platz" else {})
	var now: Dictionary = seen["now"]
	var then: Dictionary = seen["then"]
	var out: Array = []
	if id == "archiv":
		out.append(["Euer Konto", "%d → %d €" % [camp.team.money, camp.team.money + Message.MONEY], true])
		out.append(["Wissen", "%d → %d" % [camp.team.wissen, camp.team.wissen + Message.SCIENCE], true])
	else:
		for part in Message.ROOM:
			var p: Dictionary = now["parts"][part]
			out.append(["%s, nötig: %d" % [p["name"], p["need"]], "%d → %d" % [p["value"], then["parts"][part]["value"]], then["parts"][part]["value"] > p["value"]])
	out.append(["So weit reicht es", then["name"], then["stage"] > now["stage"]])
	return out


# --- Zeichnen ----------------------------------------------------------------------------

func draw() -> void:
	super.draw()
	W.text(draft, Vector2(0, draft.size.y - 72.0), "Gerechnet mit eurem Schiff von heute. „Nötig“ heißt: So viel braucht es für das nächste Ziel.", Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, draft.size.x)


## Wie jede Karte, nur mit größerem Bild und den Zahlen unten.
func draw_card(r: Rect2, id: String) -> void:
	var c := card(id)
	var x := r.position.x + 20.0
	var wide := r.size.x - 40.0
	W.text(draft, Vector2(x, r.position.y + 34.0), W.fit(c["title"], 24, wide), 24)
	picture(Rect2(x, r.position.y + 48.0, wide, TALL), id)
	var y := r.position.y + 48.0 + TALL + 10.0
	y += W.para(draft, Vector2(x, y), wide, c["desc"], Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2) + 8.0
	for k in [["gain", "haken", Style.GOOD], ["cost", "kreuz", Style.BAD]]:
		Symbols.draw(draft, k[1], Vector2(x + 6.0, y + 10.0), 6.0, k[2])
		y += W.para(draft, Vector2(x + 22.0, y), wide - 22.0, c[k[0]], Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2) + 6.0
	_draw_figures(Rect2(x, r.end.y - 40.0 - FIGURES, wide, FIGURES), figures(id))


## Grün ist, was die Antwort verbessert.
func _draw_figures(r: Rect2, list: Array) -> void:
	draft.draw_rect(r, Style.BACK)
	for i in list.size():
		var x: float = r.position.x + COLUMNS[i] * r.size.x
		var w: float = (COLUMNS[i + 1] - COLUMNS[i]) * r.size.x
		W.text(draft, Vector2(x, r.position.y + 19.0), list[i][0], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		W.text(draft, Vector2(x, r.position.y + 42.0), list[i][1], Style.MEDIUM, Style.GOOD if list[i][2] else Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
		if i > 0:
			draft.draw_line(Vector2(x, r.position.y + 8.0), Vector2(x, r.position.y + 44.0), Style.DIVIDER, 1.0)


## Links die Erde, rechts euer Schiff, wie es gerade steht. Dazwischen fliegt Post in das Archiv, oder Reisende steigen ein.
func picture(r: Rect2, id: String) -> bool:
	draft.draw_rect(r, Style.SPACE)
	for i in 60:
		var h := absi(hash(i * 31 + 7))
		draft.draw_rect(Rect2(r.position + Vector2(h % int(r.size.x - 2.0), (h >> 12) % int(r.size.y - 2.0)), Vector2(1.5, 1.5)), Color(1, 1, 1, 0.12 + 0.05 * (h % 5)))
	_draw_earth(r)
	var ship := Rect2(Vector2(r.end.x - SHIP.x - 22.0, r.get_center().y - SHIP.y * 0.5), SHIP)
	_draw_ship(ship)
	if id == "archiv":
		_draw_post(r, ship)
	else:
		_draw_crowd(r, ship)
	draft.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
	return true


## Ein Kreis, der nicht über das Bild hinausragt.
func _disc(r: Rect2, c: Vector2, size: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 48:
		pts.append(c + Vector2.from_angle(TAU * i / 48.0) * size)
	var frame := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	for piece in Geometry2D.intersect_polygons(pts, frame):
		draft.draw_colored_polygon(piece, col)


func _draw_earth(r: Rect2) -> void:
	var c := Vector2(r.position.x + 18.0, r.end.y + 26.0)
	_disc(r, c, Vector2(124, 124), Color(Style.AIR_GLOW, 0.25))
	_disc(r, c, Vector2(116, 116), Style.SEA)
	for spot in [[Vector2(-4, -82), Vector2(26, 17), Style.GRASS], [Vector2(22, -70), Vector2(15, 11), Style.FOREST], [Vector2(74, -48), Vector2(17, 21), Style.STEPPE], [Vector2(36, -106), Vector2(16, 4), Style.SNOW]]:
		_disc(r, c + spot[0], spot[1], spot[2])


## Euer Schiff aus seinem Grundriss, am linken Rand des Feldes und so groß, dass es ganz hineinpasst. Rechts ist vorn.
func _draw_ship(r: Rect2) -> void:
	var list: Array = project.built()
	var low := Vector2.INF
	var high := -Vector2.INF
	for m in list:
		low = low.min(Vector2(project.cell(m)))
		high = high.max(Vector2(project.cell(m)) + Vector2.ONE)
	var k := minf(6.0, minf(r.size.x / (high.x - low.x), r.size.y / (high.y - low.y)) / project.CELL)
	var base: Vector2 = Vector2(r.position.x, r.get_center().y) - Vector2(low.x, (low.y + high.y) * 0.5) * project.CELL * k
	var view = Views.of(project.key)
	for grow in [3.5, 2.0]:
		for m in list:
			draft.draw_rect(Rect2(base + Vector2(project.cell(m)) * project.CELL * k, Vector2.ONE * project.CELL * k).grow(grow), Craft.SHADE if grow > 3.0 else Craft.SHADE.darkened(0.45))
	for m in list:
		draft.draw_set_transform(base + (Vector2(project.cell(m)) + Vector2.ONE * 0.5) * project.CELL * k, 0.0, Vector2.ONE * k)
		view.module(draft, m["type"], Craft.PAINT[m["color"]], true)
	draft.draw_set_transform(Vector2.ZERO)


## Briefe fliegen von der Erde im Bogen in die goldene Platte vor dem Schiff.
func _draw_post(r: Rect2, ship: Rect2) -> void:
	var from := Vector2(r.position.x + 96.0, r.end.y - 66.0)
	var disc := Vector2(ship.position.x - 52.0, r.get_center().y)
	for i in LETTERS:
		var way := fposmod(float(i) / LETTERS + draft.age * 0.06, 1.0)
		var at := from.lerp(disc, way) - Vector2(0, sin(way * PI) * 34.0)
		var box := Rect2(at - Vector2(8, 5.5), Vector2(16, 11))
		var seen := clampf(minf(way, 1.0 - way) * 8.0, 0.0, 1.0)
		draft.draw_rect(box, Color(Style.TEXT, seen))
		draft.draw_polyline(PackedVector2Array([box.position, at + Vector2(0, 1.5), Vector2(box.end.x, box.position.y)]), Color(Style.PLAYERS[i % 2], seen), 1.5)
	draft.draw_circle(disc, 31.0, Style.GOLD.darkened(0.35))
	draft.draw_circle(disc, 29.0, Style.GOLD)
	for ring in [24.0, 20.0, 16.0]:
		draft.draw_arc(disc, ring, 0.0, TAU, 40, Style.GOLD.darkened(0.3), 1.0)
	draft.draw_circle(disc, 10.0, Style.SEA)
	draft.draw_circle(disc + Vector2(-2, -3), 4.5, Style.GRASS)


## Reisende stehen auf dem Steg zum Schiff, vor ihnen die Batterien für den größeren Speicher.
func _draw_crowd(r: Rect2, ship: Rect2) -> void:
	var ground := r.end.y - 22.0
	var end := ship.position.x - 8.0
	draft.draw_line(Vector2(r.position.x + 136.0, ground), Vector2(end, ground), Style.METAL, 3.0)
	for i in 2:
		var box := Rect2(end - 22.0 - i * 24.0, ground - 27.5, 18, 26)
		draft.draw_rect(Rect2(box.position + Vector2(6, -4), Vector2(6, 4)), Style.METAL)
		draft.draw_rect(box, Style.METAL)
		for k in 3:
			draft.draw_rect(Rect2(box.position + Vector2(3, 3 + k * 7), Vector2(12, 5)), Style.GOOD)
	for i in 4:
		var tall := 15.0 + 4.0 * (absi(hash(i * 13 + 5)) % 3)
		Symbols.draw(draft, "tour", Vector2(end - 66.0 - i * 27.0, ground - 1.5 - tall), tall, CLOTHES[i % CLOTHES.size()])
