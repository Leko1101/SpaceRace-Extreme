extends "res://scripts/choices/choice.gd"
## Die Zwickmühle der Raumwerft: Ein Asteroid mit seltenem Erz kommt der Erde nahe. Texte und Folgen stehen als NEAR_MISS in
## projects/shipyard.gd, hier kommen das Bild dazu und was jede Antwort in Zahlen bringt.

const Art = preload("res://scripts/art.gd")
const Parts = preload("res://scripts/parts.gd")
const Views = preload("res://scripts/views/index.gd")

const TALL := 180.0                 # Höhe des Bildes
const FIGURES := 52.0               # Höhe der Zahlen unten auf der Karte
const TUMBLE := 0.25                # so schnell taumelt der Asteroid im Bild, im Bogenmaß je Sekunde
const TRIP := 9.0                   # so viele Sekunden braucht er im Bild an der Erde vorbei
const COMES := "+1 am Montag"
const ALONE := "%d € sofort"
const CLOTHES: Array[Color] = [Style.METAL, Style.GOOD, Style.TARGET, Style.WISSEN, Style.MOON]


func title() -> String:
	return "Ein Asteroid voller Erz rast knapp an der Erde vorbei"


# --- Was die Antworten bringen ---------------------------------------------------------------

## Die Zahlen für die Karte: [Beschriftung, Wert]
func figures(id: String) -> Array:
	if id == "fangen":
		var rock: Dictionary = project.ASTEROIDS["selten"]
		return [["an der Werft", "+%d €" % rock["money"]], ["seltenes Erz", "%d Ladungen" % rock["ore"]], ["Zeit", "bis Sonntag"]]
	return [["sofort", "+%d €" % project.THANKS], ["Euer Konto", "%d → %d €" % [camp.team.money, camp.team.money + project.THANKS]], ["Besatzung", newcomer()]]


## Kommt nach dem Wegschieben wirklich noch jemand? Nicht, wenn alle schon da sind oder kein Montag mehr folgt.
func newcomer() -> String:
	if camp.team.crew.members.size() + camp.team.crew.hires >= camp.team.crew.PEOPLE.size():
		return "schon alle da"
	return "keine Zeit mehr" if camp.weeks_left() == 0 else COMES


## Was mit dem Erz geschieht, wenn ihr ihn fangt.
func note() -> String:
	if project.built().any(func(m: Dictionary) -> bool: return m["type"] in project.SMELTERS):
		return "Ein gefangener Asteroid bleibt an der Werft hängen, bis eure Schmelze sein Erz verbraucht hat."
	return "Ihr habt noch keine Schmelze. Ein gefangener Asteroid bleibt an der Werft hängen, bis eine steht."


## Die Zeile auf der Karte verspricht nur dann jemand Neues, wenn auch noch jemand kommt.
func card(id: String) -> Dictionary:
	var c: Dictionary = super.card(id)
	return c.merged({"gain": ALONE % project.THANKS}, true) if id == "schieben" and newcomer() != COMES else c


# --- Zeichnen ----------------------------------------------------------------------------

func draw() -> void:
	super.draw()
	W.text(draft, Vector2(0, draft.size.y - 72.0), note(), Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, draft.size.x)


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


## Das Erste steht in Gold, darum geht es bei der Antwort.
func _draw_figures(r: Rect2, list: Array) -> void:
	var w := r.size.x / list.size()
	draft.draw_rect(r, Style.BACK)
	for i in list.size():
		W.text(draft, r.position + Vector2(i * w, 19), list[i][0], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		W.text(draft, r.position + Vector2(i * w, 42), list[i][1], Style.MEDIUM, Style.GOLD if i == 0 else Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
		if i > 0:
			draft.draw_line(r.position + Vector2(i * w, 8), r.position + Vector2(i * w, 44), Style.DIVIDER, 1.0)


func picture(r: Rect2, id: String) -> bool:
	draft.draw_rect(r, Style.SPACE)
	for i in 60:
		var h := absi(hash(i * 31 + 7))
		draft.draw_rect(Rect2(r.position + Vector2(h % int(r.size.x - 2.0), (h >> 12) % int(r.size.y - 2.0)), Vector2(1.5, 1.5)), Color(1, 1, 1, 0.12 + 0.05 * (h % 5)))
	if id == "fangen":
		_draw_catch(r)
	else:
		_draw_push(r)
	draft.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
	return true


## Der Brocken taumelt, eure Rakete kommt mit offenen Greifarmen. Rechts wartet die Werft, wie sie gerade steht.
func _draw_catch(r: Rect2) -> void:
	var yard := Rect2(r.end.x - 170.0, r.position.y + 14.0, 156.0, r.size.y - 28.0)
	var rock := Vector2(r.position.x + r.size.x * 0.44, r.get_center().y - 4.0)
	var from := rock + Vector2(62, 14)
	var to := Vector2(yard.position.x - 8.0, yard.get_center().y)
	for i in range(0, 10, 2):
		draft.draw_line(from.lerp(to, i / 10.0), from.lerp(to, (i + 1) / 10.0), Color(Style.GOLD, 0.7), 1.5)
	draft.draw_colored_polygon(PackedVector2Array([to, to + Vector2(-11, -6), to + Vector2(-11, 6)]), Style.GOLD)
	_draw_rock(rock, 46.0, draft.age * TUMBLE)
	var ship := Vector2(r.position.x + 70.0 + 5.0 * sin(draft.age * 0.8), rock.y)
	var nose := ship + Vector2(34, 0)
	for side: float in [-1.0, 1.0]:
		var elbow := nose + Vector2(36, side * 42.0)
		draft.draw_polyline(PackedVector2Array([nose, elbow, elbow + Vector2(36, -side * 4.0)]), Style.TARGET, 3.0)
		draft.draw_circle(elbow, 3.5, Style.METAL)
	Art.rocket(draft, ship, PI * 0.5, 17.0, Parts.build_segments(["kapsel", "tank_s", "wespe"], {}), 0.6, 0.0, draft.main.COLORS[camp.lead()])
	_draw_yard(yard)


## Eure Werft aus ihrem Grundriss, so groß, dass sie in r passt.
func _draw_yard(r: Rect2) -> void:
	var list: Array = project.built()
	var low := Vector2.INF
	var high := -Vector2.INF
	for m in list:
		low = low.min(Vector2(project.cell(m)))
		high = high.max(Vector2(project.cell(m)) + Vector2.ONE)
	var k := minf(7.0, minf(r.size.x / (high.x - low.x), r.size.y / (high.y - low.y)) / project.CELL)
	var base: Vector2 = r.get_center() - (low + high) * 0.5 * project.CELL * k
	var view = Views.of(project.key)
	for m in list:
		draft.draw_set_transform(base + (Vector2(project.cell(m)) + Vector2.ONE * 0.5) * project.CELL * k, 0.0, Vector2.ONE * k)
		view.module(draft, m["type"], Craft.PAINT[m["color"]], true)
	draft.draw_set_transform(Vector2.ZERO)


## Die Sonde drückt den Brocken auf eine weitere Bahn. Unten atmen alle auf.
func _draw_push(r: Rect2) -> void:
	var c := Vector2(r.position.x + r.size.x * 0.5, r.end.y + 292.0)
	_draw_ground(r, c, 352.0, Color(Style.AIR_GLOW, 0.25))
	_draw_ground(r, c, 344.0, Style.SEA)
	_draw_ground(r, c, 334.0, Style.GRASS)
	# Rot gestrichelt die alte Bahn dicht über dem Boden, grün die neue
	for i in range(0, 40, 2):
		draft.draw_line(_way(r, i / 40.0, 0.0), _way(r, (i + 1) / 40.0, 0.0), Color(Style.BAD, 0.7), 1.5)
		draft.draw_line(_way(r, i / 40.0, 1.0), _way(r, (i + 1) / 40.0, 1.0), Color(Style.GOOD, 0.8), 1.5)
	var t := fposmod(draft.age / TRIP + 0.3, 1.0)
	var at := _way(r, t, 1.0)
	var seen := clampf(minf(t, 1.0 - t) * 12.0, 0.0, 1.0)
	_draw_rock(at, 22.0, draft.age * TUMBLE, seen)
	# Die Sonde schiebt von unten, ihr Triebwerk zeigt zur Erde
	var probe := at + Vector2(0, 29)
	draft.draw_colored_polygon(PackedVector2Array([probe + Vector2(-4, 8), probe + Vector2(4, 8), probe + Vector2(0, 22.0 + 4.0 * sin(draft.age * 30.0))]), Color(Style.FLAME, seen))
	draft.draw_rect(Rect2(probe - Vector2(5, 7), Vector2(10, 15)), Color(Style.METAL, seen))
	for side: float in [-1.0, 1.0]:
		draft.draw_rect(Rect2(probe + Vector2(side * 12.0 - 6.0, -3), Vector2(12, 6)), Color(Craft.CELL, seen))
	for i in 5:
		var x := r.position.x + r.size.x * 0.5 + (i - 2) * 34.0
		var tall := 10.0 + 2.0 * (absi(hash(i * 13 + 5)) % 3)
		var ground := c.y - sqrt(334.0 * 334.0 - (x - c.x) * (x - c.x))
		Symbols.draw(draft, "tour", Vector2(x, ground + 6.0 - tall), tall, CLOTHES[i])


## Punkt der Bahn von links nach rechts, up = 0 streift die Erde, 1 führt weit vorbei.
static func _way(r: Rect2, t: float, up: float) -> Vector2:
	var low := r.end.y - 62.0 + 60.0 * pow(2.0 * t - 1.0, 2.0) * 0.3
	var high := r.position.y + 74.0 - 40.0 * t
	return Vector2(r.position.x + 14.0 + t * (r.size.x - 28.0), lerpf(low, high, up))


## Der Boden als Bogen, unten und an den Seiten vom Bild begrenzt.
func _draw_ground(r: Rect2, c: Vector2, radius: float, col: Color) -> void:
	var pts := PackedVector2Array([r.end, Vector2(r.position.x, r.end.y)])
	for i in 41:
		var x := r.position.x + i / 40.0 * r.size.x
		pts.append(Vector2(x, clampf(c.y - sqrt(maxf(0.0, radius * radius - (x - c.x) * (x - c.x))), r.position.y, r.end.y - 0.5)))
	draft.draw_colored_polygon(pts, col)


## Ein kantiger Brocken mit Kratern und goldenen Adern, immer derselbe.
func _draw_rock(c: Vector2, radius: float, turn: float, alpha := 1.0) -> void:
	var pts := PackedVector2Array()
	for k in 13:
		pts.append(Vector2.from_angle(TAU * k / 13.0) * radius * (0.8 + 0.022 * (absi(hash(k * 7 + 2)) % 10)))
	draft.draw_set_transform(c, turn)
	draft.draw_colored_polygon(pts, Color(Style.ROCK, alpha))
	for p in [[-0.35, -0.3, 0.2], [0.3, 0.4, 0.16], [0.42, -0.22, 0.11], [-0.2, 0.45, 0.1]]:
		draft.draw_circle(Vector2(p[0], p[1]) * radius, p[2] * radius, Color(Style.ROCK_FAR, alpha))
	for vein in [[[-0.7, 0.1], [-0.35, 0.12], [-0.1, -0.08], [0.2, 0.05]], [[-0.05, -0.65], [0.1, -0.4], [0.02, -0.25]], [[0.15, 0.7], [0.05, 0.4]]]:
		var line := PackedVector2Array()
		for p in vein:
			line.append(Vector2(p[0], p[1]) * radius)
		draft.draw_polyline(line, Color(Style.GOLD, alpha), maxf(1.5, radius * 0.07))
	draft.draw_set_transform(Vector2.ZERO)
