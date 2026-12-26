extends "res://scripts/choices/choice.gd"
## Welches Zukunftsprojekt kommt als Nächstes? Alle Projekte stehen nebeneinander, gleiche Zeilen auf gleicher Höhe.
## Wählbar ist, was in options() steht. Der Rest ist zu sehen: schon geschafft oder "noch nicht gebaut".

const Projects = preload("res://scripts/projects/index.gd")

const PATH_Y := 124.0               # der Weg zum Sternenschiff, unter der Kopfzeile
const TOP := 182.0                  # Oberkante der Karten
const PICTURE_TOP := 48.0
const ROWS_TOP := 156.0             # Grundlinie der ersten Zeile auf der Karte
const ROW := 74.0                   # Abstand der Zeilen: Überschrift und bis zu zwei Textzeilen
const SHOWN := 2                    # so viele Zukunftsprojekte zeigt der Weg, mehr passen kaum in einen Abend

## Aus der Tabelle "Die sieben Projekte" und dem Abschnitt Produktion in docs/koop-plan.md. part ist das Teil am Sternenschiff.
const INFO := {
	"hotel": {"flight": "Sanft am drehenden Ring andocken", "goods": "Aus Schmuck wird Sternenwein", "ship": "Geld und Passagiere", "part": "leute"},
	"shipyard": {"flight": "Asteroiden fangen und bremsen", "goods": "Aus Bauteilen werden ganze Rümpfe", "ship": "Riesiger Rumpf", "part": "rumpf"},
	"mars": {"flight": "Startfenster treffen, in dünner Luft bremsen", "goods": "Aus Treibstoff wird Fusionstreibstoff", "ship": "Fusionsantrieb", "part": "antrieb"},
	"swarm": {"flight": "Dicht an die Sonne, ohne zu überhitzen", "goods": "Eine Kette läuft ganz ohne Leute", "ship": "Energie für den Sprung", "part": "energie"},
}
## Zeile der Karte: [Eintrag in INFO, Symbol, Überschrift]
const ROWS := [["flight", "schub", "Neue Herausforderung"], ["goods", "bauteile", "Eure Produktion"], ["ship", "bonus", "Fürs Sternenschiff"]]


func title() -> String:
	var list := options()
	return "Euer nächstes Projekt: %s" % card(list[0])["title"] if list.size() == 1 else "Welches Projekt kommt als Nächstes?"


func card(id: String) -> Dictionary:
	return {"title": camp.team.projects[id].name}


func columns() -> int:
	return Projects.future.size()


## "wahl", "geschafft" oder "gesperrt" (noch nicht gebaut).
func state(id: String) -> String:
	if id in options():
		return "wahl"
	return "geschafft" if camp.team.projects[id].picked else "gesperrt"


## Wie viel Zeit zum Bauen bleibt, diese Woche mitgezählt.
func time_left() -> String:
	var left: int = camp.weeks_left()
	return "nur noch diese Woche" if left <= 0 else "diese und noch %s" % ("eine Woche" if left == 1 else "%d Wochen" % left)


## Zukunftsprojekte, die ihr heute schon gewählt und geschafft habt.
func _done() -> Array:
	return Projects.future.filter(func(k: String) -> bool: return camp.team.projects[k].picked)


## Die Stationen des Abends als [Name, Zustand]: fertig, jetzt, offen oder gesperrt.
func path() -> Array:
	var out := [["Station", "fertig"], ["Mondbasis", "fertig"]]
	var done := _done()
	for k in done:
		out.append([camp.team.projects[k].name, "fertig"])
	out.append(["Das wählt ihr jetzt", "jetzt"])
	if done.size() + 1 < SHOWN and options().size() > 1:
		out.append(["Vielleicht noch eins", "offen"])
	var ready := Projects.playable("starship")
	out.append(["Sternenschiff, Woche %d" % camp.WEEKS if ready else "Sternenschiff: noch nicht gebaut", "offen" if ready else "gesperrt"])
	return out


# --- Zeichnen ----------------------------------------------------------------------------

func draw_head(pos: Vector2, wide: float) -> void:
	super.draw_head(pos, wide)
	_draw_path(pos.x)
	var s := "Jedes Zukunftsprojekt liefert ein Teil für euer Sternenschiff. "
	if options().size() == 1:
		s += "Stimmt beide dafür, dann geht es los."
	else:
		s += ("Heute Abend ist Zeit für etwa zwei. " if _done().is_empty() else "") + "Was übrig bleibt, wartet auf den nächsten Abend."
	W.text(draft, Vector2(pos.x, PATH_Y + 44.0), s, Style.SMALL, Style.DIM)


func _draw_path(x: float) -> void:
	var stops := path()
	for i in stops.size():
		var done: bool = stops[i][1] == "fertig"
		var now: bool = stops[i][1] == "jetzt"
		var r := Rect2(x, PATH_Y, W.text_width(stops[i][0], Style.SMALL) + (38.0 if done else 20.0), 24.0)
		draft.draw_rect(r, Style.SELECTED if now else Style.PANEL)
		draft.draw_rect(r.grow(-0.5), Style.GOLD if now else Style.DIVIDER, false, 1.5 if now else 1.0)
		if done:
			Symbols.draw(draft, "haken", r.position + Vector2(15, 12), 6.0, Style.GOOD)
		W.text(draft, r.position + Vector2(28.0 if done else 10.0, 17), stops[i][0], Style.SMALL, Style.GOLD if now else (Style.TEXT if done else Style.DIM))
		x = r.end.x + 24.0
		if i < stops.size() - 1:
			var c := Vector2(x - 12.0, r.get_center().y)
			draft.draw_polyline(PackedVector2Array([c + Vector2(-4, -5), c + Vector2(3, 0), c + Vector2(-4, 5)]), Style.DIM, 2.0)


## Alle Zukunftsprojekte, aber Zeiger und Klick kennen nur die wählbaren.
func draw_cards(area: Rect2) -> void:
	var w := (area.size.x + GAP) / columns()
	var list := options()
	for k in columns():
		var id: String = Projects.future[k]
		var r := Rect2(area.position.x + k * w, TOP, w - GAP, minf(area.end.y + 14.0 - TOP, HIGH))
		var i := list.find(id)
		if i < 0:
			W.card(draft, r, false, Style.BACK)
		else:
			_draw_frame(r, i)
			draft.hits.append([r, click.bind(i)])
		draw_card(r, id)
		_draw_votes(r, id)


func draw_card(r: Rect2, id: String) -> void:
	var how := state(id)
	var open := how == "wahl"
	var x := r.position.x + 20.0
	var wide := r.size.x - 40.0
	W.text(draft, Vector2(x, r.position.y + 36.0), W.fit(card(id)["title"], 24, wide), 24, Style.TEXT if open else Style.DIM)
	var frame := Rect2(x, r.position.y + PICTURE_TOP, wide, PICTURE)
	picture(frame, id)
	if not open:
		_draw_banner(frame, id, how)
	var info: Dictionary = INFO.get(id, {})
	var y := r.position.y + ROWS_TOP
	for row in ROWS:
		if info.has(row[0]):
			Symbols.draw(draft, row[1], Vector2(x + 6.0, y - 5.0), 6.0, Style.DIM)
			W.text(draft, Vector2(x + 18.0, y), row[2], Style.SMALL, Style.DIM)
			_draw_big(Vector2(x, y + 21.0), wide, info[row[0]], Style.DIM if not open else (Style.GOLD if row[0] == "ship" else Style.TEXT))
		y += ROW
	if info.has("part"):
		_draw_ship(Rect2(x, y - 36.0, wide, 34.0), info["part"], open)
	if open:
		W.text(draft, Vector2(x, y + 20.0), "Übrige Zeit", Style.SMALL, Style.DIM)
		W.text(draft, Vector2(x, y + 40.0), W.fit(time_left(), Style.MEDIUM, wide), Style.MEDIUM, Style.TEXT if camp.weeks_left() > 1 else Style.GOLD)


## Höchstens zwei Zeilen in MEDIUM, pos ist die erste Grundlinie.
func _draw_big(pos: Vector2, wide: float, s: String, col: Color) -> void:
	draft.draw_multiline_string(ThemeDB.fallback_font, pos, W.Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, wide, Style.MEDIUM, 2, col)


## Quer über dem Bild: warum es diese Karte nicht zu wählen gibt.
func _draw_banner(r: Rect2, id: String, how: String) -> void:
	draft.draw_rect(r, Color(Style.BACK, 0.6))
	var done := how == "geschafft"
	var finished: Array = camp.team.projects[id].finished
	var s := "noch nicht gebaut" if not done else ("geschafft" if finished.is_empty() else "fertig in Woche %d" % finished[0][1])
	var w := W.text_width(s, Style.MEDIUM) + 24.0
	var x := r.get_center().x - w * 0.5
	draft.draw_rect(Rect2(r.position.x, r.get_center().y - 16.0, r.size.x, 32.0), Style.PANEL)
	Symbols.draw(draft, "haken" if done else "schloss", Vector2(x + 7.0, r.get_center().y), 7.0, Style.GOOD if done else Style.DIM)
	W.text(draft, Vector2(x + 24.0, r.get_center().y + 6.0), s, Style.MEDIUM, Style.GOOD if done else Style.TEXT)


# --- Das Sternenschiff im Kleinen --------------------------------------------------------

## Immer dasselbe Schiff, golden ist das Teil, das dieses Projekt liefert.
func _draw_ship(r: Rect2, part: String, open: bool) -> void:
	var tone := func(name: String) -> Color: return (Style.GOLD if open else Style.DIM) if name == part else Style.DIVIDER.lightened(0.12)
	var c := Vector2(r.position.x + 66.0, r.get_center().y)
	for side: float in [-1.0, 1.0]:      # Energie: Segel über und unter dem Rumpf
		draft.draw_line(c + Vector2(-6, 0), c + Vector2(-6, side * 11.0), tone.call("energie"), 2.0)
		draft.draw_rect(Rect2(c + Vector2(-26, 11.0 if side > 0.0 else -15.0), Vector2(44, 4)), tone.call("energie"))
	draft.draw_colored_polygon(PackedVector2Array([c + Vector2(-36, -7), c + Vector2(30, -7), c + Vector2(52, 0), c + Vector2(30, 7), c + Vector2(-36, 7)]), tone.call("rumpf"))
	for k in 5:      # Passagiere: Fenster
		draft.draw_circle(c + Vector2(-22.0 + k * 12.0, 0), 3.4, Style.BACK)
		draft.draw_circle(c + Vector2(-22.0 + k * 12.0, 0), 2.4, tone.call("leute"))
	draft.draw_colored_polygon(PackedVector2Array([c + Vector2(-38, -4), c + Vector2(-50, -9), c + Vector2(-50, 9), c + Vector2(-38, 4)]), tone.call("antrieb"))
	if part == "antrieb":
		draft.draw_colored_polygon(PackedVector2Array([c + Vector2(-52, -5), c + Vector2(-65, 0), c + Vector2(-52, 5)]), Style.FLAME if open else Style.DIM)


# --- Ein Bild je Projekt -----------------------------------------------------------------

func picture(r: Rect2, id: String) -> bool:
	draft.draw_rect(r, Style.SPACE)
	for i in 26:
		var h := absi(hash(i * 37 + 11))
		draft.draw_rect(Rect2(r.position + Vector2(h % int(r.size.x - 2.0), (h >> 12) % int(r.size.y - 2.0)), Vector2(1.5, 1.5)), Color(1, 1, 1, 0.15 + 0.06 * (h % 5)))
	match id:
		"hotel": _hotel(r)
		"shipyard": _shipyard(r)
		"mars": _mars(r)
		"swarm": _swarm(r)
	draft.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
	return true


## Kreis, der am Rand des Bildes abgeschnitten ist.
func _disc(r: Rect2, c: Vector2, radius: float, col: Color) -> void:
	var ring := PackedVector2Array()
	for k in 72:
		ring.append(c + Vector2.from_angle(TAU * k / 72.0) * radius)
	var edge := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	for poly in Geometry2D.intersect_polygons(ring, edge):
		draft.draw_colored_polygon(poly, col)


## Kleine Kapsel, Spitze in Richtung angle.
func _capsule(c: Vector2, angle: float) -> void:
	draft.draw_set_transform(c, angle)
	draft.draw_colored_polygon(PackedVector2Array([Vector2(7, -2), Vector2(7, 2), Vector2(-6, 6), Vector2(-6, -6)]), Style.METAL)
	draft.draw_rect(Rect2(-8, -6, 2, 12), Style.SCRAP_DARK)
	draft.draw_set_transform(Vector2.ZERO)


## Der Ring dreht sich, die Kapsel wartet daneben.
func _hotel(r: Rect2) -> void:
	var c := r.get_center() + Vector2(24, 0)
	var turn: float = draft.age * 0.35
	for k in 4:
		draft.draw_line(c, c + Vector2.from_angle(turn + TAU * k / 4.0) * 30.0, Style.SCRAP_DARK, 3.0)
	draft.draw_arc(c, 31.0, 0, TAU, 48, Style.METAL, 9.0, true)
	for k in 16:
		draft.draw_circle(c + Vector2.from_angle(turn + TAU * (k + 0.5) / 16.0) * 31.0, 1.9, Style.SUN_GLOW)
	draft.draw_circle(c, 7.0, Style.METAL)
	draft.draw_arc(c, 39.0, -0.9, 0.5, 14, Style.TARGET, 1.5, true)
	var tip := c + Vector2.from_angle(0.5) * 39.0
	draft.draw_colored_polygon(PackedVector2Array([tip + Vector2(-5, -2), tip + Vector2(4, -1), tip + Vector2(-3, 6)]), Style.TARGET)
	_capsule(c + Vector2(-66, 0), 0.0)
	draft.draw_dashed_line(c + Vector2(-56, 0), c + Vector2(-38, 0), Style.TARGET, 1.5, 4.0)


## Links das Gerüst mit einem halben Rumpf, rechts der Asteroid am Haken.
func _shipyard(r: Rect2) -> void:
	var c := r.get_center()
	for y: float in [-30.0, 30.0]:
		draft.draw_line(c + Vector2(-88, y), c + Vector2(-6, y), Style.TOWER, 3.0)
	for k in 5:
		var x := -84.0 + k * 19.0
		draft.draw_line(c + Vector2(x, -30), c + Vector2(x, 30), Style.TOWER_DARK, 2.0)
		draft.draw_arc(c + Vector2(x, 0), 17.0, -PI * 0.5, PI * 0.5, 10, Style.METAL, 2.0, true)
	draft.draw_rect(Rect2(c + Vector2(-88, -17), Vector2(42, 34)), Style.METAL)
	draft.draw_line(c + Vector2(-6, -30), c + Vector2(28, -6), Style.TARGET, 2.0, true)
	draft.draw_line(c + Vector2(-6, 30), c + Vector2(28, 10), Style.TARGET, 2.0, true)
	var rock := PackedVector2Array()
	for k in 11:
		rock.append(c + Vector2(56, 2) + Vector2.from_angle(TAU * k / 11.0) * (24.0 + absi(hash(k * 5 + 3)) % 9))
	draft.draw_colored_polygon(rock, Style.ROCK)
	for p: Vector3 in [Vector3(48, -6, 5), Vector3(66, 8, 6), Vector3(52, 14, 3)]:
		draft.draw_circle(c + Vector2(p.x, p.y), p.z, Style.ROCK_FAR)


## Kuppeln auf dem Mars, darüber die Kapsel im Feuerschein.
func _mars(r: Rect2) -> void:
	var c := r.get_center()
	_disc(r, Vector2(c.x + 20.0, r.end.y + 175.0), 218.0, Color(Style.MARS_GLOW, 0.18))
	_disc(r, Vector2(c.x + 20.0, r.end.y + 175.0), 200.0, Style.MARS_GROUND)
	for d: Vector3 in [Vector3(12, 22, 17), Vector3(42, 24, 11), Vector3(66, 27, 8)]:
		var at := c + Vector2(d.x, d.y)
		draft.draw_circle(at, d.z, Color(Style.AIR_GLOW, 0.55), true)
		draft.draw_rect(Rect2(at.x - d.z - 1.0, at.y, d.z * 2.0 + 2.0, d.z + 1.0), Style.MARS_GROUND)
		draft.draw_line(at + Vector2(-d.z, 0), at + Vector2(d.z, 0), Style.METAL, 2.0)
		draft.draw_circle(at + Vector2(0, -d.z * 0.35), d.z * 0.28, Style.GRASS)
	var ship := c + Vector2(-54, -8)
	var dir := Vector2(0.86, 0.5)
	draft.draw_colored_polygon(PackedVector2Array([ship + dir.orthogonal() * 10.0, ship - dir * 46.0, ship - dir.orthogonal() * 10.0]), Color(Style.FLAME, 0.4))
	draft.draw_arc(ship, 12.0, dir.angle() - 1.1, dir.angle() + 1.1, 12, Style.HEAT_HOT, 3.0, true)
	_capsule(ship, dir.angle() + PI)


## Rechts die Sonne, davor die Spiegel in ihren Bahnen.
func _swarm(r: Rect2) -> void:
	var sun := Vector2(r.end.x + 14.0, r.get_center().y)
	_disc(r, sun, 74.0, Color(Style.SUN_GLOW, 0.16))
	_disc(r, sun, 60.0, Color(Style.SUN_GLOW, 0.35))
	_disc(r, sun, 48.0, Style.SUN)
	for ring in 4:
		var far := 84.0 + ring * 28.0
		for k in range(-6, 7):
			var a: float = PI + (k + 0.5 * (ring % 2)) * 17.0 / far
			var at := sun + Vector2.from_angle(a) * far
			if r.grow(-8.0).has_point(at):
				draft.draw_set_transform(at, a)
				draft.draw_rect(Rect2(-1.5, -5.5, 3, 11), Style.SUN_GLOW.lerp(Style.SCRAP_DARK, ring * 0.22))
				draft.draw_set_transform(Vector2.ZERO)
	_capsule(Vector2(r.position.x + 34.0, r.get_center().y), 0.0)
