extends "res://scripts/choices/choice.gd"
## Wer fliegt mit dem Sternenschiff, wer bleibt? Eine Karte je Person, darunter für jeden Spieler ein Knopf zum Zustimmen.
##
## Beide setzen Leute ins Schiff und wieder ab. Hat die Leitung über jemanden entschieden, gilt das: Der andere kann nur noch zeigen,
## dass er es anders möchte. Fertig ist es, wenn beide zustimmen, jede Änderung nimmt die Zustimmung zurück.
## Wer an Bord ist, steht in starship.gd (aboard), was sich jeder gewünscht hat, bis zum Ende der Frage in camp.plan["wishes"].
## Beides ist nach jedem Druck gespeichert.

const Crew = preload("res://scripts/crew.gd")
const Roster = preload("res://scripts/roster.gd")

## Was jeder zum Abschied sagt, höchstens drei Zeilen auf der schmalsten Karte.
const SAYS := {
	"juno": "Sitze ich schon? Ich sitze schon. Warum fliegen wir noch nicht?",
	"emeka": "Ich komme gern mit. Packt aber Ohrstöpsel ein, denn ich schnarche bis zu den Sternen.",
	"bo": "Endlich genug Zeit, euch alles zu erzählen! Also, angefangen hat es so …",
	"sanna": "Unendliche Weite und fast keine Kollegen? Das klingt nach meinem Traumlabor.",
	"kaya": "Neue Steine, sehr gern! Aber jede dritte Woche habe ich frei, auch da draußen.",
	"theo": "Ich habe Suppe für die ganze Reise gekocht. Startet bitte sanft, sie ist noch heiß.",
	"rosa": "Fliegen? Ich? Na gut, wenn jemand meine Hand hält. Und zwar die ganze Reise.",
	"ines": "Ich habe schon Andenken gekauft, von Sternen, auf denen noch niemand war.",
}
const GO := "los"                   # die Antwort, mit der starship.gd die Frage beendet
const WITH := "mit"
const STAY := "hier"
const STRIP := 32.0                 # unterer Rand der Karte: fliegt mit oder bleibt hier
const SHOWN := 8                    # so viele Fenster hat das Bild des Schiffs höchstens
const NOTE_TIME := 6.0              # so lange steht eine Meldung da, in Sekunden

var back: Array[int] = [0, 0]       # Karte, von der jeder Zeiger zum Knopf ging
var note := ""
var note_col := Style.TEXT
var note_end := 0.0


func title() -> String:
	return "%s: Wer fliegt mit, wer bleibt hier?" % project.projects[project.kind]["our"]


func people() -> Array:
	return camp.team.crew.members


## Erst alle Leute, zuletzt der Knopf.
func options() -> Array:
	return people() + [GO]


## Höchstens vier nebeneinander, fünf und sechs stehen in Dreierreihen.
func columns() -> int:
	var n := people().size()
	return n if n <= 4 else (3 if n <= 6 else 4)


## Was die OK-Taste für Spieler p gerade tut.
func deed(p: int) -> String:
	return "mitnehmen, hierlassen" if draft.cursors[p] < people().size() else "zustimmen"


# --- Entscheiden -----------------------------------------------------------------------

## Was sich beide für diese Person gewünscht haben: je Spieler WITH, STAY oder "".
func wishes(id: String) -> Array:
	return camp.plan.get("wishes", {}).get(id, ["", ""])


func _wish(p: int, id: String, what: String) -> void:
	var list := wishes(id).duplicate()
	list[p] = what
	camp.plan.get_or_add("wishes", {})[id] = list


func state(id: String) -> String:
	return WITH if id in project.aboard else STAY


## Möchte Spieler p es für diese Person anders, als es gerade ist?
func against(p: int, id: String) -> bool:
	return wishes(id)[p] not in ["", state(id)]


func pick(p: int, id: String) -> bool:
	return _agree(p) if id == GO else _move(p, id)


func _agree(p: int) -> bool:
	if project.aboard.size() > project.seats():
		_say("Es sind mehr Leute an Bord als Plätze. Jemand muss hierbleiben.", Style.BAD)
		return false
	camp.vote(p, GO)
	if camp.plan["stage"] == stage:
		return camp.plan["votes"][p] == GO
	camp.plan.erase("wishes")
	return true


## Setzt jemanden um. Gegen die Leitung bleibt es beim Wunsch, nochmal drücken nimmt ihn zurück.
func _move(p: int, id: String) -> bool:
	var now := state(id)
	var other := STAY if now == WITH else WITH
	var lead: int = camp.lead()
	var who := Crew.first_name(id)
	if against(p, id):
		_wish(p, id, "")
		_say("Spieler %d ist jetzt einverstanden: %s %s." % [p + 1, who, _text(now)], Style.TEXT)
		return true
	if p != lead and wishes(id)[lead] == now:
		_wish(p, id, other)
		_say("Spieler %d leitet und bleibt dabei: %s %s. Sprecht darüber!" % [lead + 1, who, _text(now)], Style.GOLD)
		return false
	if other == WITH and project.aboard.size() >= project.seats():
		_say("Für %s ist kein Platz mehr frei. Erst muss jemand anderes hierbleiben." % who if project.seats() > 0 else "Das Schiff hat keine Plätze, %s bleibt hier." % who, Style.BAD)
		return false
	var problem: String = project.board(camp, id, other == WITH)
	if problem != "":
		_say(problem, Style.BAD)
		return false
	_wish(p, id, other)
	_say("Spieler %d leitet und entscheidet: %s %s." % [p + 1, who, _text(other)] if against(1 - p, id) else "%s %s." % [who, _text(other)], Style.TEXT)
	for q in 2:
		if camp.plan["votes"][q] == GO:
			camp.vote(q, GO)      # nimmt die Zustimmung zurück
	return true


static func _text(what: String) -> String:
	return "fliegt mit" if what == WITH else "bleibt hier"


func _say(s: String, col: Color) -> void:
	note = s
	note_col = col
	note_end = draft.age + NOTE_TIME


# --- Eingaben --------------------------------------------------------------------------

func step() -> void:
	for p in 2:
		var dx := int(Controls.pressed(p, "right")) - int(Controls.pressed(p, "left"))
		var dy := int(Controls.pressed(p, "down")) - int(Controls.pressed(p, "up"))
		if dx != 0 or dy != 0:
			_go(p, dx, dy)
			draft.main.sfx.play("click")
		if Controls.pressed(p, "ok"):
			choose(p, draft.cursors[p])
			return


## Nach links und rechts in der Reihe im Kreis, unter der letzten Reihe liegt der Knopf.
func _go(p: int, dx: int, dy: int) -> void:
	var n := people().size()
	var cols := columns()
	var at: int = draft.cursors[p]
	if at == n:
		draft.cursors[p] = back[p] if dy < 0 else (back[p] % cols if dy > 0 else n)
		return
	var first := at - at % cols
	at = first + posmod(at - first + dx, mini(cols, n - first))
	back[p] = at
	if dy < 0:
		at = at - cols if at >= cols else n
	elif dy > 0:
		at = mini(at + cols, n - 1) if first + cols < n else n
	draft.cursors[p] = at


# --- Zeichnen ----------------------------------------------------------------------------

func draw() -> void:
	var size: Vector2 = draft.size
	var wide := minf(1240.0, size.x - 40.0)
	var x0 := (size.x - wide) * 0.5
	W.text(draft, Vector2(x0, 38), "Woche %d: Besprechung" % camp.week, 28)
	draft.draw_weeks(draft, Rect2(x0 + wide - 420.0, 14, 420, 28), camp)
	draw_head(Vector2(x0, 78), wide)
	_draw_ship(Rect2(x0, 118, wide, 68))
	draw_cards(Rect2(x0, 196, wide, size.y - 196.0 - 128.0))
	for p in 2:
		_draw_button(p, Rect2(x0 + p * (wide * 0.5 + 6.0), size.y - 118.0, wide * 0.5 - 6.0, 50))
		var l: Dictionary = Controls.labels(p)
		draft._draw_keys(p, x0 + p * wide * 0.5, wide * 0.5, size.y - 58.0, [[l["move"], "wählen"], [l["ok"], deed(p)]])


func draw_head(pos: Vector2, _wide: float) -> void:
	var lead: int = camp.lead()
	W.text(draft, pos, title(), 22, Style.GOLD)
	W.player_sign(draft, pos + Vector2(7, 21), 6.0, lead)
	W.text(draft, pos + Vector2(20, 26), "Spieler %d leitet dieses Projekt: Seid ihr euch bei jemandem nicht einig, gilt diese Stimme." % (lead + 1), Style.SMALL, Style.DIM)


## Was gerade gilt, solange keine Meldung da steht.
func hint() -> String:
	if project.seats() == 0:
		return "Das Schiff hat keine Plätze. Es fliegt allein, und alle winken."
	if project.aboard.is_empty():
		return "Noch fliegt niemand mit. Das Schiff startet auch ohne Besatzung."
	if project.seats() >= people().size():
		return "Es ist Platz für alle, aber niemand muss mit."
	return "Für alle reicht der Platz nicht. Wer hierbleibt, winkt am lautesten."


## Das Schiff mit einem Fenster je Platz, daneben die Zahl der Plätze und was gerade passiert ist.
func _draw_ship(r: Rect2) -> void:
	var seats: int = project.seats()
	var aboard: Array = project.aboard
	var windows := clampi(maxi(mini(seats, people().size()), aboard.size()), 0, SHOWN)
	var y := r.get_center().y
	var x := r.position.x + 34.0
	var long := maxi(windows, 2) * 48.0 + 16.0
	for s in [-1.0, 1.0]:
		draft.draw_colored_polygon(PackedVector2Array([Vector2(x + 2.0, y + s * 24.0), Vector2(x + 34.0, y + s * 24.0), Vector2(x - 6.0, y + s * 34.0)]), Style.TOWER)
	draft.draw_colored_polygon(PackedVector2Array([Vector2(x, y - 12.0), Vector2(x - 26.0 - 4.0 * sin(draft.age * 9.0), y), Vector2(x, y + 12.0)]), Style.FLAME)
	draft.draw_rect(Rect2(x, y - 28.0, long, 56), Style.METAL)
	draft.draw_colored_polygon(PackedVector2Array([Vector2(x + long, y - 28.0), Vector2(x + long + 26.0, y - 17.0), Vector2(x + long + 40.0, y), Vector2(x + long + 26.0, y + 17.0), Vector2(x + long, y + 28.0)]), Style.TOWER)
	for i in windows:
		var c := Vector2(x + 32.0 + i * 48.0, y)
		if i < aboard.size():
			Roster.portrait(draft, c, 21.0, aboard[i])
		else:
			draft.draw_circle(c, 19.0, Style.SPACE)
		draft.draw_arc(c, 21.0, 0.0, TAU, 40, Style.SCRAP_DARK, 2.0)
	var tx := x + long + 70.0
	W.text(draft, Vector2(tx, y - 6.0), "%d von %d Plätzen besetzt" % [aboard.size(), seats], Style.MEDIUM, Style.BAD if aboard.size() > seats else Style.TEXT)
	var fresh: bool = note != "" and draft.age < note_end
	W.text(draft, Vector2(tx, y + 18.0), note if fresh else hint(), Style.SMALL, note_col if fresh else Style.DIM)


## Unvollständige Reihen stehen in der Mitte.
func draw_cards(area: Rect2) -> void:
	var list := people()
	var cols := columns()
	var rows := ceili(float(list.size()) / cols)
	var w := minf(area.size.x / cols, 420.0)
	var h := minf(area.size.y / rows, 220.0)
	var top := area.get_center().y - rows * h * 0.5
	for i in list.size():
		var row := i / cols
		var here := mini(cols, list.size() - row * cols)
		var r := Rect2(area.get_center().x - here * w * 0.5 + (i % cols) * w + GAP * 0.5, top + row * h, w - GAP, h - GAP)
		_draw_frame(r, i)
		draw_card(r, list[i])
		draft.hits.append([r, click.bind(i)])


func draw_card(r: Rect2, id: String) -> void:
	var p: Dictionary = Crew.PEOPLE[id]
	Roster.portrait(draft, r.position + Vector2(44, 42), 30.0, id)
	W.text(draft, r.position + Vector2(86, 36), p["name"], Style.MEDIUM)
	W.text(draft, r.position + Vector2(86, 57), p["role"], Style.SMALL, Style.DIM)
	W.para(draft, r.position + Vector2(16, 80), r.size.x - 32.0, "„%s“" % SAYS[id], Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3)
	var on := state(id) == WITH
	var s := Rect2(r.position.x + 4.0, r.end.y - STRIP - 4.0, r.size.x - 8.0, STRIP)
	draft.draw_rect(s, Color(Style.GOOD, 0.2) if on else Style.BACK)
	if on:
		W.value(draft, s.position.x + 12.0, s.position.y + 22.0, "haken", _text(WITH), Style.MEDIUM, Style.GOOD, Style.GOOD)
	else:
		W.text(draft, s.position + Vector2(12, 22), _text(STAY), Style.MEDIUM, Style.DIM)
	for q in 2:
		if against(q, id):
			var t := "möchte es anders"
			var x := s.end.x - 10.0 - W.text_width(t, Style.SMALL)
			W.player_sign(draft, Vector2(x - 12.0, s.get_center().y), 6.0, q)
			W.text(draft, Vector2(x, s.position.y + 21.0), t, Style.SMALL, draft.main.COLORS[q])


## Jeder stimmt auf seiner Seite zu, die Maus für Spieler 1.
func _draw_button(p: int, r: Rect2) -> void:
	var n := people().size()
	var col: Color = draft.main.COLORS[p]
	var ready: bool = camp.plan["votes"][p] == GO
	var at: bool = draft.cursors[p] == n
	draft.draw_rect(r, Color(col, 0.35) if ready else (Style.SELECTED if at else Style.PANEL))
	draft.draw_rect(r.grow(1.0) if at else r.grow(-0.5), col if at else Style.DIVIDER, false, 3.0 if at else 1.0)
	var s := "Spieler %d ist einverstanden" % (p + 1) if ready else "Spieler %d: So machen wir es!" % (p + 1)
	var w := W.text_width(s, 20)
	var x := r.get_center().x - w * 0.5
	W.player_sign(draft, Vector2(x - 18.0, r.get_center().y), 9.0, p)
	if ready:
		Symbols.draw(draft, "haken", Vector2(x + w + 20.0, r.get_center().y), 9.0, Style.GOOD)
	W.text(draft, Vector2(x, r.position.y + 32.0), s, 20)
	if p == 0:
		draft.hits.append([r, click.bind(n)])
