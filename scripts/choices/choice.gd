extends RefCounted
## Eine Frage der Besprechung: Karten nebeneinander, beide wählen gleichzeitig mit ihrem eigenen Zeiger.
##
## Sind sich beide einig, gilt die Antwort sofort, sonst die Stimme von dem, der das Projekt leitet. Gezählt wird in campaign.vote().
## Woher die Frage kommt, sagt question() in projects/project.gd, welche Datei sie zeigt, steht in index.gd.
##
## Eine eigene Frage überschreibt nur, was sie braucht: title() und card() für andere Worte, picture() für ein Bild, draw_card() für
## eine ganz andere Karte. Für eine Zwickmühle reicht schon die Tabelle dilemma im Projekt: title, desc, gain und cost je Antwort.

const Controls = preload("res://scripts/controls.gd")
const Craft = preload("res://scripts/craft.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const W = preload("res://scripts/widgets.gd")

const GAP := 10.0
const HIGH := 460.0                 # so hoch wird eine Karte höchstens
const PICTURE := 84.0               # Höhe des Bildes, das picture() malen darf

var draft                           # draft.gd (ohne Typ wegen gegenseitigem Laden), darauf wird gezeichnet
var stage := ""                     # Name des Schritts, siehe campaign.plan
var project                         # das Projekt, das fragt, null wenn keins (Leute, Route)
var camp:
	get: return draft.main.camp


# --- Was eine Frage überschreibt -------------------------------------------------------

## Überschrift in Gold.
func title() -> String:
	return "%s: Was macht ihr?" % project.name if project != null else "Was macht ihr?"


## Die Antworten in der Reihenfolge der Karten.
func options() -> Array:
	return camp.choices()


## Was auf der Karte steht: title, desc, gain (was es bringt, in Zahlen) und cost (was es kostet). Leeres bleibt weg.
func card(id: String) -> Dictionary:
	return project.dilemma.get(id, {"title": id}) if project != null else {"title": id}


## Malt in r ein Bild zur Antwort. false heißt: keins, dann rückt der Text nach oben.
func picture(_r: Rect2, _id: String) -> bool:
	return false


func columns() -> int:
	return options().size() if options().size() <= 3 else 4


## Wer gerade wählen darf, -1 heißt beide zugleich.
func turn() -> int:
	return -1


## Antwortet für Person p. true, wenn das Spiel es angenommen hat.
func pick(p: int, id: String) -> bool:
	camp.vote(p, id)
	return camp.plan["votes"][p] == id


## Was die OK-Taste tut, für die Tastenhilfe.
func verb() -> String:
	return "dafür stimmen"


# --- Eingaben --------------------------------------------------------------------------

func may(p: int) -> bool:
	return turn() in [-1, p]


func step() -> void:
	var n := options().size()
	var row := columns() if n > columns() else 0
	for p in 2:
		if not may(p):
			continue
		var dx := int(Controls.pressed(p, "right")) - int(Controls.pressed(p, "left"))
		var dy := int(Controls.pressed(p, "down")) - int(Controls.pressed(p, "up"))
		if dx != 0 or dy != 0:
			draft.cursors[p] = posmod(draft.cursors[p] + dx + dy * row, n)
			draft.main.sfx.play("click")
		if Controls.pressed(p, "ok"):
			choose(p, draft.cursors[p])
			return


## Karte i für Person p. Ist die Frage damit beantwortet, kommt die nächste mit frischen Zeigern.
func choose(p: int, i: int) -> void:
	var worked := pick(p, options()[i])
	draft.main.sfx.play("buy" if worked else "click")
	draft.main.save_game()
	if camp.plan["stage"] != stage:
		draft.open()


func click(i: int) -> void:
	if may(0):
		draft.cursors[0] = i
		choose(0, i)


# --- Zeichnen ----------------------------------------------------------------------------

func draw() -> void:
	var size: Vector2 = draft.size
	var wide := minf(1240.0, size.x - 40.0)
	var x0 := (size.x - wide) * 0.5
	W.text(draft, Vector2(x0, 38), "Woche %d: Besprechung" % camp.week, 28)
	draft.draw_weeks(draft, Rect2(x0 + wide - 420.0, 14, 420, 28), camp)
	draw_head(Vector2(x0, 84), wide)
	draw_cards(Rect2(x0, 140, wide, size.y - 140.0 - 90.0))
	for p in 2:
		if may(p):
			var l: Dictionary = Controls.labels(p)
			draft._draw_keys(p, x0 + p * wide * 0.5, wide * 0.5, size.y - 58.0, [[l["move"], "wählen"], [l["ok"], verb()]])


## Die Frage und wer bei Uneinigkeit entscheidet.
func draw_head(pos: Vector2, _wide: float) -> void:
	var lead: int = camp.lead()
	W.text(draft, pos, title(), 22, Style.GOLD)
	W.player_sign(draft, pos + Vector2(7, 25), 6.0, lead)
	W.text(draft, pos + Vector2(20, 30), "Spieler %d leitet dieses Projekt: Seid ihr euch nicht einig, gilt diese Stimme. Beim nächsten Projekt wechselt das." % (lead + 1), Style.SMALL, Style.DIM)


func draw_cards(area: Rect2) -> void:
	var list := options()
	var w := area.size.x / columns()
	var h := minf((area.size.y - 14.0 + GAP) / ceilf(float(list.size()) / columns()), HIGH + GAP)
	for i in list.size():
		var r := Rect2(area.position + Vector2(i % columns() * w, floorf(float(i) / columns()) * h), Vector2(w - GAP, h - GAP))
		_draw_frame(r, i)
		draw_card(r, list[i])
		_draw_votes(r, list[i])
		draft.hits.append([r, click.bind(i)])


## Karte mit den Rahmen aller, die darauf stehen. Stehen beide dort, liegen die Rahmen ineinander.
func _draw_frame(r: Rect2, i: int) -> void:
	W.card(draft, r)
	for p in 2:
		if draft.cursors[p] == i:
			draft.draw_rect(r.grow(1.0 - 4.0 * p if draft.cursors[1 - p] == i else 1.0), draft.main.COLORS[p], false, 3.0)


func _draw_votes(r: Rect2, id: String) -> void:
	for p in 2:
		if camp.plan["votes"][p] == id:
			var x := r.position.x + 20.0 + p * minf(150.0, (r.size.x - 40.0) * 0.5)
			W.player_sign(draft, Vector2(x + 8.0, r.end.y - 20.0), 8.0, p)
			W.text(draft, Vector2(x + 24.0, r.end.y - 14.0), "ist dafür", Style.MEDIUM, draft.main.COLORS[p])


## Der Inhalt einer Karte. Die untersten 34 Pixel gehören den Stimmen.
func draw_card(r: Rect2, id: String) -> void:
	var c := card(id)
	var x := r.position.x + 20.0
	var wide := r.size.x - 40.0
	W.text(draft, Vector2(x, r.position.y + 36.0), W.fit(c.get("title", id), 24, wide), 24)
	var y := r.position.y + 48.0
	if picture(Rect2(x, y + 6.0, wide, PICTURE), id):
		y += PICTURE + 14.0
	if c.get("desc", "") != "":
		y += W.para(draft, Vector2(x, y), wide, c["desc"], Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 4) + 14.0
	for k in [["gain", "haken", Style.GOOD], ["cost", "kreuz", Style.BAD]]:
		if c.get(k[0], "") != "":
			Symbols.draw(draft, k[1], Vector2(x + 6.0, y + 10.0), 6.0, k[2])
			y += W.para(draft, Vector2(x + 22.0, y), wide - 22.0, c[k[0]], Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 4) + 8.0
