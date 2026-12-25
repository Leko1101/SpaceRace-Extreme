extends "res://scripts/choices/choice.gd"
## Der berühmte Gast im Luxushotel. Texte und Folgen stehen als STAR_GUEST in projects/hotel.gd, hier kommen das Bild dazu und
## was jede Antwort mit eurem Hotel von heute ungefähr einbringt.

const Art = preload("res://scripts/art.gd")
const Parts = preload("res://scripts/parts.gd")
const Views = preload("res://scripts/views/index.gd")

const TALL := 180.0                 # Höhe des Bildes
const WIDE := 82.0                  # so weit reicht das äußerste Modul von der Mitte des Rings, in Pixeln
const TURN := 0.06                  # so schnell dreht er im Bild, im Bogenmaß je Sekunde
const CLOTHES: Array[Color] = [Style.METAL, Style.GOOD, Style.TARGET, Style.WISSEN, Style.MOON]
const CROWD := 8                    # so viele Gäste stehen höchstens im Bild


func title() -> String:
	return "Ein Star will euer ganzes Hotel für sich allein"


# --- Was die Antworten einbringen ----------------------------------------------------------

## So viele Wochen rechnet die Runde noch ab, die laufende zählt mit.
func weeks() -> int:
	return camp.weeks_left() + 1


## Was das Hotel nach dieser Antwort je Woche einbringt, so wie es heute steht und mit den Leuten, die dort arbeiten. "" = wie bisher.
func income(answer: String) -> int:
	var h = project.get_script().new()
	h.from_dict(project.to_dict())
	h.dilemma_state = answer
	return h.measure(h.built(), h.here(camp.team.crew.staff(camp.week)), camp.team.crew)["geld"]


## Die Rechnung zu einer Antwort: sofort, pause (Wochen ohne Einnahmen), woche (€ je Woche danach) und summe bis zum Ende der Runde.
func bill(answer: String) -> Dictionary:
	var out := {"sofort": 0, "pause": 0, "woche": income(answer)}
	if answer == "ganz":
		out["sofort"] = project.RENT
		out["pause"] = mini(project.RENT_WEEKS, weeks())
	out["summe"] = out["sofort"] + out["woche"] * (weeks() - out["pause"])
	return out


## Die Zahlen für die Karte: [Beschriftung, Wert]
func figures(answer: String) -> Array:
	var b := bill(answer)
	var out: Array = [["sofort", "%d €" % b["sofort"]]]
	if b["pause"] > 0:
		out.append(["diese Woche" if b["pause"] == 1 else "%d Wochen lang" % b["pause"], "0 €"])
	else:
		out.append(["bisher je Woche", "%d €" % income("")])
	if weeks() > b["pause"]:
		out.append(["danach je Woche" if b["pause"] > 0 else "jetzt je Woche", "%d €" % b["woche"]])
	out.append(["bis Woche %d etwa" % camp.WEEKS, "%d €" % (roundi(b["summe"] / 10.0) * 10)])
	return out


# --- Zeichnen ----------------------------------------------------------------------------

func draw() -> void:
	super.draw()
	var note := "Gerechnet mit eurem Hotel von heute."
	if weeks() > 1:
		note += " Wächst es noch, bringen die Stammgäste mehr. Mit dem Geld vom Star könnt ihr dafür gleich weiterbauen."
	W.text(draft, Vector2(0, draft.size.y - 72.0), note, Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, draft.size.x)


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
	_draw_figures(Rect2(x, r.end.y - 92.0, wide, 52), figures(id))


## Die Summe steht rechts in Gold.
func _draw_figures(r: Rect2, list: Array) -> void:
	var w := r.size.x / list.size()
	draft.draw_rect(r, Style.BACK)
	for i in list.size():
		var last := i == list.size() - 1
		W.text(draft, r.position + Vector2(i * w, 19), list[i][0], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		W.text(draft, r.position + Vector2(i * w, 42), list[i][1], Style.MEDIUM, Style.GOLD if last else Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
		if i > 0:
			draft.draw_line(r.position + Vector2(i * w, 8), r.position + Vector2(i * w, 44), Style.DIVIDER, 1.0)


## Euer Ring, wie er gerade steht. Für den Star ist er dunkel bis auf ein Zimmer, für die Stammgäste ist überall Licht.
func picture(r: Rect2, id: String) -> bool:
	draft.draw_rect(r, Style.SPACE)
	for i in 60:
		var h := absi(hash(i * 31 + 7))
		draft.draw_rect(Rect2(r.position + Vector2(h % int(r.size.x - 2.0), (h >> 12) % int(r.size.y - 2.0)), Vector2(1.5, 1.5)), Color(1, 1, 1, 0.12 + 0.05 * (h % 5)))
	_draw_ring(Vector2(r.end.x - 110.0, r.get_center().y), id == "ganz")
	if id == "ganz":
		_draw_star(r)
	else:
		_draw_crowd(r)
	draft.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
	return true


func _draw_ring(c: Vector2, empty: bool) -> void:
	var turn: float = draft.age * TURN
	var list: Array = project.built()
	var rooms := list.filter(func(m: Dictionary) -> bool: return m["type"] == "wohnen")
	var suite: Dictionary = list[0] if rooms.is_empty() else rooms[0]
	var far: float = list.map(func(m: Dictionary) -> float: return project.row_radius(m["y"])).max() + project.CELL * 0.5
	var k := WIDE / far
	for floor_at in [project.HUB, project.HUB + project.CELL]:
		draft.draw_arc(c, floor_at * k, 0.0, TAU, 60, Style.SCRAP_DARK if empty else Style.METAL, 2.0)
	for i in 3:
		var way: Vector2 = Vector2.from_angle(turn + PI * i / 3.0) * project.HUB * k
		draft.draw_line(c - way, c + way, Style.SCRAP_DARK, 2.0)
	var view = Views.of(project.key)
	for m in list:
		var at: Vector2 = project.ring_spot(project.cell(m))
		var out := Vector2(at.x, -at.y).normalized().rotated(turn)
		var lit: bool = not empty or m == suite
		draft.draw_line(c + out * project.HUB * k, c + out * at.length() * k, Style.METAL, 2.0)
		draft.draw_set_transform(c + out * at.length() * k, atan2(-out.x, out.y), Vector2.ONE * k)
		view.module(draft, m["type"], Craft.PAINT[m["color"]] if lit else Craft.PAINT[m["color"]].darkened(0.6), lit)
	draft.draw_set_transform(Vector2.ZERO)


## Der Star kommt mit eigenem Schiff und viel Gepäck, die anderen Gäste ziehen aus.
func _draw_star(r: Rect2) -> void:
	var ground := r.end.y - 16.0
	var x := r.position.x + 190.0
	draft.draw_colored_polygon(PackedVector2Array([Vector2(x - 60.0, ground), Vector2(x + 150.0, ground), Vector2(x + 158.0, ground + 7.0), Vector2(x - 68.0, ground + 7.0)]), Style.TOWER)
	Symbols.draw(draft, "tour", Vector2(x, ground - 24.0), 24.0, Style.GOLD)
	Symbols.draw(draft, "bonus", Vector2(x, ground - 70.0), 11.0, Style.GOLD)
	for k in 3:
		_draw_case(Vector2(x + 44.0 + k * 26.0, ground), 20.0 - 3.0 * k, Style.GOLD.darkened(0.15 * k))
	Art.rocket(draft, Vector2(r.position.x + 76.0, r.position.y + 78.0), 0.0, 17.0, Parts.build_segments(["kapsel", "tank_s", "wespe"], {}), 0.0, 0.0, Style.GOLD)


func _draw_case(foot: Vector2, w: float, col: Color) -> void:
	draft.draw_rect(Rect2(foot - Vector2(w * 0.5, w * 0.8), Vector2(w, w * 0.8)), col)
	draft.draw_arc(foot - Vector2(0, w * 0.8), w * 0.22, PI, TAU, 8, col, 2.0)
	draft.draw_line(foot - Vector2(w * 0.5, w * 0.4), foot + Vector2(w * 0.5, -w * 0.4), Style.BACK, 1.0)


## So viele Gäste, wie heute im Hotel wohnen, höchstens CROWD.
func _draw_crowd(r: Rect2) -> void:
	var n := clampi(project.measure(project.built())["gaeste"], 1, CROWD)
	var ground := r.end.y - 16.0
	for i in n:
		var x := r.position.x + 34.0 + i * 42.0
		var tall := 17.0 + 4.0 * (absi(hash(i * 13 + 5)) % 3)
		Symbols.draw(draft, "tour", Vector2(x, ground - tall), tall, CLOTHES[i % CLOTHES.size()])
		if i % 2 == 0:
			_draw_heart(Vector2(x, ground - tall * 2.0 - 14.0 - 3.0 * sin(draft.age * 2.0 + i)), 5.0)
	draft.draw_line(Vector2(r.position.x + 12.0, ground), Vector2(r.position.x + 34.0 + CROWD * 42.0, ground), Style.DIVIDER, 2.0)


func _draw_heart(c: Vector2, r: float) -> void:
	for side in [-1.0, 1.0]:
		draft.draw_circle(c + Vector2(side * r * 0.5, 0), r * 0.62, Style.BAD)
	draft.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 1.05, r * 0.25), c + Vector2(r * 1.05, r * 0.25), c + Vector2(0, r * 1.5)]), Style.BAD)
