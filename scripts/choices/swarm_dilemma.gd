extends "res://scripts/choices/choice.gd"
## Die Zwickmühle des Sonnenschwarms: Die Erde friert und bittet um den ganzen Strom. Texte und Folgen stehen als WINTER in
## projects/swarm.gd, hier kommen das Bild dazu und was jede Antwort mit eurem Schwarm von heute bringt.

const Views = preload("res://scripts/views/index.gd")

const TALL := 180.0                 # Höhe des Bildes
const FIGURES := 52.0               # Höhe der Zahlen unten auf der Karte
const EARTH := 46.0                 # Radius der Erde im Bild
const FLAKES := 40                  # so viele Schneeflocken fallen auf sie
const COMES := "+1 am Montag"
const ALONE := "%d € sofort"


func title() -> String:
	return "Die Erde friert und bittet um euren Strom"


# --- Was die Antworten bringen ---------------------------------------------------------------

## Die Zahlen für die Karte: [Beschriftung, Wert]. Gerechnet mit den Leuten, die gerade im Schwarm arbeiten.
func figures(id: String) -> Array:
	var out: Dictionary = project.measure(project.built(), project.here(camp.team.crew.staff(camp.week)), camp.team.crew)
	if id == "geben":
		return [["sofort", "+%d €" % project.WINTER_PAY], ["Besatzung", newcomer()], ["Geld je Woche", "%d → 0 €" % int(out["geld"])], ["Wissen je Woche", "%d → 0" % int(out["wissen"])]]
	return [["nächste %d Module" % project.WINTER_GIFTS, "0 €"], ["gespart", "bis %d €" % saved()], ["Geld je Woche", "%d €" % int(out["geld"])], ["Wissen je Woche", "%d" % int(out["wissen"])]]


## So viel kosten die teuersten Module, die ihr geschenkt bekommen könnt.
func saved() -> int:
	return project.WINTER_GIFTS * project.allowed().reduce(func(most: int, type: String) -> int: return maxi(most, project.types[type]["cost"]), 0)


## Kommt fürs Helfen wirklich noch jemand? Nicht, wenn alle schon da sind oder kein Montag mehr folgt.
func newcomer() -> String:
	if camp.team.crew.members.size() + camp.team.crew.hires >= camp.team.crew.PEOPLE.size():
		return "schon alle da"
	return "zu spät" if camp.weeks_left() == 0 else COMES


## Die Zeile auf der Karte verspricht nur dann Verstärkung, wenn auch noch jemand kommt.
func card(id: String) -> Dictionary:
	var c: Dictionary = super.card(id)
	return c.merged({"gain": ALONE % project.WINTER_PAY if newcomer() != COMES else "%d € sofort, und am Montag kommt Verstärkung in eure Besatzung" % project.WINTER_PAY}, true) if id == "geben" else c


## Bis wann der Strom weg wäre.
func note() -> String:
	var last: int = camp.week + project.WINTER_WEEKS - 1
	return "Der Winter dauert bis zum Ende von Woche %d. So lange könnt ihr trotzdem weiterbauen." % last if last < camp.WEEKS else "Der Winter dauert bis zum Ende der Runde."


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


## Links die Sonne, davor euer Schwarm, rechts die Erde. Bekommt sie den Strom, wird es dort warm, sonst wächst hier euer Schwarm.
func picture(r: Rect2, id: String) -> bool:
	var give := id == "geben"
	draft.draw_rect(r, Style.SPACE)
	for i in 50:
		var h := absi(hash(i * 71 + 5))
		draft.draw_circle(r.position + Vector2(h % int(r.size.x), (h >> 11) % int(r.size.y)), 0.6 + (h >> 20) % 2 * 0.5, Color(1, 1, 1, 0.3))
	for halo: Array in [[34.0, 0.1], [17.0, 0.2], [0.0, 1.0]]:
		draft.draw_colored_polygon(_sun(r, 30.0 + halo[0]), Color(Style.SUN_GLOW, halo[1]) if halo[0] > 0.0 else Style.SUN)
	var earth := Vector2(r.end.x - EARTH - 26.0, r.get_center().y)
	var station := Vector2(r.position.x + r.size.x * 0.52, r.get_center().y)
	if give:
		_draw_beam(station + Vector2(16, 0), earth)
	_draw_swarm(r, station, give)
	_draw_earth(earth, give)
	draft.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
	return true


## Der rechte Rand der Sonne, in der Mitte deep Pixel breit, oben und unten vom Bild begrenzt.
static func _sun(r: Rect2, deep: float) -> PackedVector2Array:
	var pts := PackedVector2Array([r.position])
	for i in 25:
		var t := i / 24.0
		pts.append(r.position + Vector2(deep * (1.0 - 0.6 * pow(2.0 * t - 1.0, 2.0)), t * r.size.y))
	pts.append(Vector2(r.position.x, r.end.y))
	return pts


## Eure Module von heute: die Spiegel nah an der Sonne, alles andere dahinter, ganz rechts die Sammelstation.
func _draw_swarm(r: Rect2, station: Vector2, give: bool) -> void:
	var look = Views.of(project.key)
	var list: Array = project.built()
	var mirrors := list.filter(func(m: Dictionary) -> bool: return m["type"] == project.MIRROR)
	var rest := list.filter(func(m: Dictionary) -> bool: return m["type"] != project.MIRROR and not project.is_core(m["uid"]))
	for i in mirrors.size():
		var at := _spot(r, r.position.x + 82.0, i, mirrors.size())
		draft.draw_line(at, station, Color(Style.SUN, 0.35), 1.5)
		draft.draw_set_transform(at, 0.0, Vector2.ONE * 5.6)
		look.group(draft, project.step_of(list, mirrors[i]), Craft.PAINT[mirrors[i]["color"]], project.light_at(list, project.cell(mirrors[i])), mirrors[i].get("whole", 1.0))
	draft.draw_set_transform(station, 0.0, Vector2.ONE * 7.5)
	look.module(draft, "kern", Craft.PAINT[0], true)
	for i in rest.size():               # geht der Strom zur Erde, bleiben sie dunkel
		draft.draw_set_transform(_spot(r, r.position.x + r.size.x * 0.36, i, rest.size()), 0.0, Vector2.ONE * 5.6)
		look.module(draft, rest[i]["type"], Craft.PAINT[rest[i]["color"]], not give)
	draft.draw_set_transform(Vector2.ZERO)
	if not give:
		for i in project.WINTER_GIFTS:
			_draw_plan(Rect2(station + Vector2(38.0 + 46.0 * i, -19.0), Vector2(38, 38)))


## Der i-te von n Plätzen übereinander. Sind es viele, stehen sie in zwei Spalten.
static func _spot(r: Rect2, x: float, i: int, n: int) -> Vector2:
	var columns := 1 if n <= 4 else 2
	var per := ceili(float(n) / columns)
	return Vector2(x + (i / per) * 38.0, r.position.y + r.size.y * ((i % per) + 0.5) / per)


## Der Strom läuft als Lichtstrahl zur Erde.
func _draw_beam(from: Vector2, to: Vector2) -> void:
	draft.draw_colored_polygon(PackedVector2Array([from + Vector2(0, -3), to + Vector2(0, -EARTH * 0.6), to + Vector2(0, EARTH * 0.6), from + Vector2(0, 3)]), Color(Style.SUN, 0.28))
	for i in 5:
		var t := fposmod(draft.age * 0.35 + i / 5.0, 1.0)
		var high := lerpf(3.0, EARTH * 0.6, t)
		var x := lerpf(from.x, to.x - EARTH * 0.7, t)
		draft.draw_line(Vector2(x, from.y - high), Vector2(x, from.y + high), Color(Style.SUN, 0.45 * (1.0 - t)), 2.0)


## Die Erde im Winter. warm: Städte leuchten, das Eis zieht sich zurück. Sonst liegt es weit herunter, und es schneit.
func _draw_earth(at: Vector2, warm: bool) -> void:
	draft.draw_circle(at, EARTH + 5.0, Color(Style.SUN_GLOW if warm else Style.AIR_GLOW, 0.25))
	draft.draw_circle(at, EARTH, Style.SEA if warm else Style.SEA.lerp(Style.SNOW, 0.35))
	for l: Array in [[-0.35, -0.2, 0.34], [-0.1, 0.05, 0.27], [0.42, 0.3, 0.3], [0.45, -0.25, 0.2], [-0.4, 0.45, 0.2]]:
		draft.draw_circle(at + Vector2(l[0], l[1]) * EARTH, l[2] * EARTH, Style.GRASS if warm else Style.SNOW.darkened(0.12))
	for side: float in [-1.0, 1.0]:
		var deep := 0.86 if warm else 0.52       # ab hier liegt Eis, als Anteil des Radius
		var pts := PackedVector2Array()
		var open := acos(deep)
		for i in 17:
			pts.append(at + Vector2(sin(lerpf(-open, open, i / 16.0)), side * cos(lerpf(-open, open, i / 16.0))) * EARTH)
		draft.draw_colored_polygon(pts, Style.SNOW.lightened(0.4))
	if warm:
		for l: Array in [[-0.4, -0.25], [-0.2, 0.0], [-0.3, -0.05], [0.4, 0.25], [0.5, 0.4], [0.45, -0.28], [-0.42, 0.45]]:
			draft.draw_circle(at + Vector2(l[0], l[1]) * EARTH, 2.0, Style.SUN)
		return
	for i in FLAKES:
		var h := absi(hash(i * 13 + 3))
		var x := (h % 1000 / 500.0 - 1.0) * EARTH * 0.95
		var room := sqrt(EARTH * EARTH - x * x)
		var y := fposmod((h >> 10) % 100 + draft.age * (8.0 + h % 9), room * 2.0) - room
		draft.draw_circle(at + Vector2(x, y), 1.0 + (h >> 18) % 2 * 0.6, Color.WHITE)


## Ein Modul, das nichts kostet: gestrichelt, mit einem Plus.
func _draw_plan(r: Rect2) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		draft.draw_dashed_line(corners[i], corners[(i + 1) % 4], Style.GOLD, 2.0, 5.0)
	var c := r.get_center()
	draft.draw_line(c - Vector2(7, 0), c + Vector2(7, 0), Style.GOLD, 2.5)
	draft.draw_line(c - Vector2(0, 7), c + Vector2(0, 7), Style.GOLD, 2.5)
