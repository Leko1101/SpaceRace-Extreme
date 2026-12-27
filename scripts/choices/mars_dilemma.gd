extends "res://scripts/choices/choice.gd"
## Die Zwickmühle der Marsstadt: Ein Staubsturm zieht auf. Texte und Folgen stehen als STORM in projects/mars.gd, hier kommen das
## Bild dazu und was jede Antwort mit eurer Stadt von heute ungefähr bringt.

const TALL := 180.0                 # Höhe des Bildes
const FIGURES := 52.0               # Höhe der Zahlen unten auf der Karte
const GROUND := 38.0                # so viel vom Bild ist Boden
const SLOT := 58.0                  # so breit steht ein Modul im Bild höchstens
const STREAKS := 46                 # so viele Staubfahnen ziehen durch ein Bild
const LATE := "zu spät"


func title() -> String:
	return "Ein Staubsturm zieht auf eure Stadt zu"


# --- Was die Antworten bringen ---------------------------------------------------------------

## Die Zahlen für die Karte: [Beschriftung, Wert]. Gerechnet mit den Leuten, die gerade in der Stadt arbeiten.
func figures(id: String) -> Array:
	var out: Dictionary = project.measure(project.built(), project.here(camp.team.crew.staff(camp.week)), camp.team.crew)
	var times := 2 if id == "voll" else 0
	var list: Array = [["Geld je Woche", "%d → %d €" % [int(out["geld"]), int(out["geld"] * times)]], ["Wissen je Woche", "%d → %d" % [int(out["wissen"]), int(out["wissen"] * times)]]]
	if id == "ruhe":
		return [["nächstes Modul", LATE if window() == 0 else "0 €"]] + list + [["Schaden", "keiner"]]
	var fuel: int = project.fusion_rate(camp)
	return list + [["Fusionstreibstoff", "%d → %d" % [fuel, fuel * times]], ["Modul kaputt", LATE if last() > camp.WEEKS else "%d %%" % roundi(project.STORM_RISK * 100.0)]]


## Nach dieser Woche ist der Sturm vorbei.
func last() -> int:
	return camp.week + project.STORM_WEEKS - 1


## Die nächste Woche, in der ein Modul zum Mars fliegen kann, 0 = keine mehr.
func window() -> int:
	var next: int = project.next_window(camp.week)
	return next if next <= camp.WEEKS else 0


## Wie lange der Sturm dauert und wann wieder etwas zum Mars fliegt: Ein geschenktes Modul muss auch noch hin.
func note() -> String:
	var storm := "Der Sturm dauert bis zum Ende von Woche %d." % last() if last() < camp.WEEKS else "Der Sturm dauert bis zum Ende der Runde."
	if window() == 0:
		return storm + " Bis dahin fliegt nichts mehr zum Mars."
	return storm + (" Diese Woche könnt ihr zum Mars fliegen." if window() == camp.week else " Zum Mars fliegt ihr wieder in Woche %d." % window())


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


## Eure Stadt von der Seite. Abgeschaltet ist alles dunkel und das geschenkte Modul schon eingezeichnet, sonst drehen sich Windräder.
func picture(r: Rect2, id: String) -> bool:
	var on := id == "voll"
	var floor_y := r.end.y - GROUND
	draft.draw_rect(r, Style.MARS_FAR.darkened(0.45))
	for i in 12:                        # nach unten wird der Himmel heller
		draft.draw_rect(Rect2(r.position.x, floor_y - i * 11.0, r.size.x, i * 11.0), Color(Style.MARS_GLOW, 0.025))
	_draw_dunes(r, floor_y, 26.0, 0.021, Style.MARS_FAR.darkened(0.2))
	_draw_dust(r, 0, STREAKS / 2, on)
	_draw_dunes(r, floor_y + 6.0, 4.0, 0.05, Style.MARS_GROUND)
	var list: Array = project.built()
	var room := r.size.x - (130.0 if on else 70.0)
	var w := minf(SLOT, room / (list.size() + int(not on)))
	var x := r.position.x + (r.size.x - w * (list.size() + int(not on))) * 0.5
	for i in list.size():
		_draw_module(Vector2(x + (i + 0.5) * w, floor_y + 12.0), w * 0.82, list[i]["type"], on)
	if on:
		for side: float in [-1.0, 1.0]:
			_draw_windmill(Vector2(r.get_center().x + side * (r.size.x * 0.5 - 34.0), floor_y + 14.0))
		if fposmod(draft.age, 2.2) < 0.5 and list.size() > 1:
			_draw_sparks(Vector2(x + (list.size() - 0.5) * w, floor_y - 12.0))
	else:
		_draw_plan(Rect2(x + (list.size() + 0.09) * w, floor_y + 12.0 - w * 0.6, w * 0.82, w * 0.6))
	_draw_dust(r, STREAKS / 2, STREAKS, on)
	draft.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
	return true


## Hügel über die ganze Breite, unten und an den Seiten vom Bild begrenzt.
func _draw_dunes(r: Rect2, y: float, high: float, often: float, col: Color) -> void:
	var pts := PackedVector2Array([r.end, Vector2(r.position.x, r.end.y)])
	for i in 41:
		var x := i / 40.0 * r.size.x
		pts.append(Vector2(r.position.x + x, y - high * (0.5 + 0.5 * sin(x * often) * cos(x * often * 0.37))))
	draft.draw_colored_polygon(pts, col)


## Staubfahnen von links nach rechts, die vorderen schneller.
func _draw_dust(r: Rect2, from: int, to: int, fast: bool) -> void:
	for i in range(from, to):
		var h := absi(hash(i * 37 + 11))
		var long := 30.0 + h % 60
		var speed := (90.0 + h % 80) * (1.6 if fast else 1.0) * (1.0 + float(i) / STREAKS)
		var x := fposmod(h % 977 + draft.age * speed, r.size.x + long) - long
		var y := r.position.y + 6.0 + (h >> 10) % int(r.size.y - 12.0)
		draft.draw_line(Vector2(r.position.x + maxf(0.0, x), y), Vector2(r.position.x + minf(r.size.x, x + long), y), Color(Style.MARS_GLOW, 0.12 + 0.04 * (h % 6)), 1.0 + h % 3)


## Ein Modul von der Seite, at ist die Mitte unten. on: Die Fenster leuchten, sonst sind die Luken zu.
func _draw_module(at: Vector2, w: float, type: String, on: bool) -> void:
	var glass := Style.GOLD if on else Style.BACK
	var wall := Style.METAL.darkened(0.1 if on else 0.45)
	match type:
		"kuppel", "stadtkuppel":
			var pts := PackedVector2Array()
			for i in 17:
				pts.append(at + Vector2(-cos(PI * i / 16.0), -sin(PI * i / 16.0)) * w * 0.5)
			draft.draw_colored_polygon(pts, Color(Style.GOLD, 0.35) if on else wall)
			draft.draw_polyline(pts, Style.METAL.darkened(0.0 if on else 0.3), 1.5)
			draft.draw_line(at - Vector2(w * 0.5, 0), at + Vector2(w * 0.5, 0), Style.METAL.darkened(0.3), 2.0)
			if on:
				draft.draw_circle(at - Vector2(w * 0.12, w * 0.13), w * 0.1, Style.GRASS)
				draft.draw_circle(at - Vector2(-w * 0.12, w * 0.1), w * 0.07, Style.FOREST)
			else:                       # geschlossene Lamellen
				for k: float in [-0.25, 0.0, 0.25]:
					draft.draw_line(at + Vector2(k * w, 0), at + Vector2(k * w * 0.6, -w * 0.4), Style.BACK, 1.5)
		"solar":
			draft.draw_line(at, at - Vector2(0, w * 0.35), wall, 3.0)
			var tilt := Vector2(w * 0.42, -w * 0.16) if on else Vector2(w * 0.05, -w * 0.3)     # im Sturm eingeklappt
			draft.draw_line(at - Vector2(0, w * 0.35) - tilt, at - Vector2(0, w * 0.35) + tilt, Craft.CELL if on else wall, 5.0)
		"bohrer":
			var top := at - Vector2(0, w * 0.85)
			draft.draw_polyline(PackedVector2Array([at - Vector2(w * 0.28, 0), top, at + Vector2(w * 0.28, 0)]), wall, 2.5)
			for k: float in [0.3, 0.6]:
				draft.draw_line(at.lerp(top, k) - Vector2(w * 0.28 * (1.0 - k), 0), at.lerp(top, k) + Vector2(w * 0.28 * (1.0 - k), 0), wall, 1.5)
			var drop := w * (0.25 + 0.12 * sin(draft.age * 5.0)) if on else w * 0.25
			draft.draw_line(top, top + Vector2(0, drop), glass if on else wall, 3.0)
		_:
			var high := w * (0.75 if type == "kern" else 0.55)
			var box := Rect2(at - Vector2(w * 0.5, high), Vector2(w, high))
			draft.draw_rect(box, wall)
			draft.draw_rect(Rect2(box.position, Vector2(w, 4)), Style.GOOD if type == "garten" and on else Style.METAL.darkened(0.3))
			for k in 3:
				draft.draw_rect(Rect2(box.position + Vector2(w * (0.14 + 0.27 * k), high * 0.38), Vector2(w * 0.18, high * 0.26)), glass)
			if type == "kern":
				draft.draw_line(box.position + Vector2(w * 0.5, 0), box.position + Vector2(w * 0.5, -w * 0.28), wall, 2.0)


func _draw_windmill(at: Vector2) -> void:
	var hub := at - Vector2(0, 66)
	draft.draw_line(at, hub, Style.METAL.darkened(0.2), 3.0)
	for i in 3:
		draft.draw_line(hub, hub + Vector2.from_angle(draft.age * 6.0 + TAU * i / 3.0) * 26.0, Style.METAL, 3.0)
	draft.draw_circle(hub, 4.0, Style.METAL.darkened(0.3))


## Hier gibt gleich etwas nach.
func _draw_sparks(at: Vector2) -> void:
	for i in 7:
		var way := Vector2.from_angle(-PI * (0.1 + 0.8 * i / 6.0))
		var far := fposmod(draft.age, 2.2) * (30.0 + absi(hash(i)) % 20)
		draft.draw_line(at + way * far, at + way * (far + 7.0), Style.FLAME, 2.0)


## Das Modul, das nichts kostet: gestrichelt, mit einem Plus.
func _draw_plan(r: Rect2) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		draft.draw_dashed_line(corners[i], corners[(i + 1) % 4], Style.GOLD, 2.0, 5.0)
	var c := r.get_center()
	draft.draw_line(c - Vector2(7, 0), c + Vector2(7, 0), Style.GOLD, 2.5)
	draft.draw_line(c - Vector2(0, 7), c + Vector2(0, 7), Style.GOLD, 2.5)
