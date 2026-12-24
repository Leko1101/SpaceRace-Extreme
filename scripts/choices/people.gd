extends "res://scripts/choices/choice.gd"
## Leute aussuchen, abwechselnd. Wer schon dabei ist, bleibt sichtbar, damit nichts springt.

const Crew = preload("res://scripts/crew.gd")
const Roster = preload("res://scripts/roster.gd")


func options() -> Array:
	return Crew.PEOPLE.keys()


func columns() -> int:
	return 4


func turn() -> int:
	return camp.plan["turns"][0]


func verb() -> String:
	return "in die Besatzung holen"


func pick(p: int, id: String) -> bool:
	if not camp.hire(p, id):
		return false
	if camp.plan["stage"] == stage:
		# Der Nächste startet auf jemandem, der noch zu haben ist.
		draft.cursors[turn()] = options().find(camp.team.crew.leftover()[0])
	return true


func draw_head(pos: Vector2, _wide: float) -> void:
	var many: int = camp.plan["turns"].size()
	W.player_sign(draft, pos + Vector2(12, -7), 10.0, turn())
	W.text(draft, pos + Vector2(32, 0), "Spieler %d sucht jemanden aus" % (turn() + 1), 22, draft.main.COLORS[turn()])
	W.text(draft, pos + Vector2(0, 30), "Noch %d Plätze, ihr seid abwechselnd dran. Alle können viel und haben eine Macke." % many if many > 1 else "Noch ein Platz. Wer passt zu euch?", Style.SMALL, Style.DIM)


func draw_cards(area: Rect2) -> void:
	var w := area.size.x / 4.0
	var h := minf(area.size.y / 2.0, 260.0)
	var list := options()
	for i in list.size():
		var r := Rect2(area.position + Vector2((i % 4) * w, int(i / 4.0) * h), Vector2(w - 10.0, h - 10.0))
		var on: bool = draft.cursors[turn()] == i
		W.card(draft, r, false, Style.SELECTED if on else Style.PANEL)
		if on:
			draft.draw_rect(r.grow(1.0), draft.main.COLORS[turn()], false, 3.0)
		draw_card(r, list[i])
		draft.hits.append([r, click.bind(i)])


func draw_card(r: Rect2, id: String) -> void:
	Roster.portrait(draft, r.position + Vector2(40, 42), 30.0, id)
	var p: Dictionary = Crew.PEOPLE[id]
	W.text(draft, r.position + Vector2(82, 36), p["name"], Style.MEDIUM)
	W.text(draft, r.position + Vector2(82, 57), p["role"], Style.SMALL, Style.DIM)
	var y := r.position.y + 86.0
	for k in ["good", "bad"]:
		Symbols.draw(draft, "haken" if k == "good" else "kreuz", Vector2(r.position.x + 18.0, y + 9.0), 6.0, Style.GOOD if k == "good" else Style.BAD)
		y += W.para(draft, Vector2(r.position.x + 34.0, y), r.size.x - 46.0, Crew.about(id, k), Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3) + 6.0
	if id in camp.team.crew.members:
		draft.draw_rect(r.grow(-1.0), Color(Style.BACK_MENU, 0.72))
		W.value(draft, r.get_center().x - W.value_width("schon dabei", Style.MEDIUM) * 0.5, r.get_center().y + 6.0, "haken", "schon dabei", Style.MEDIUM, Style.GOOD, Style.GOOD)
