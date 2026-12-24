extends RefCounted
## Die beiden Entscheidungen vor den Aufträgen: Leute aussuchen und das Bauprojekt wählen. Zeichnet auf draft.gd.

const Crew = preload("res://scripts/crew.gd")
const Station = preload("res://scripts/projects/station.gd")
const Roster = preload("res://scripts/roster.gd")
const Craft = preload("res://scripts/craft.gd")
const Controls = preload("res://scripts/controls.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const W = preload("res://scripts/widgets.gd")

var draft                           # draft.gd (ohne Typ wegen gegenseitigem Laden)


func people() -> bool:
	return draft.main.camp.plan["stage"] == "leute"


## Karten in der Reihenfolge des Schirms. Wer schon dabei ist, bleibt sichtbar, damit nichts springt.
func cards() -> Array:
	return Crew.PEOPLE.keys() if people() else Station.KINDS


func columns() -> int:
	return 4 if people() else 3


func step() -> void:
	var n := cards().size()
	for p in 2:
		if people() and draft.main.camp.plan["turns"][0] != p:
			continue
		var dx := int(Controls.pressed(p, "right")) - int(Controls.pressed(p, "left"))
		var dy := int(Controls.pressed(p, "down")) - int(Controls.pressed(p, "up"))
		if dx != 0 or dy != 0:
			draft.cursors[p] = posmod(draft.cursors[p] + dx + (dy * columns() if people() else 0), n)
			draft.main.sfx.play("click")
		if Controls.pressed(p, "ok"):
			choose(p, draft.cursors[p])
			return


func choose(p: int, i: int) -> void:
	var camp = draft.main.camp
	var id: String = cards()[i]
	var worked := false
	if people():
		worked = camp.hire(p, id)
		if worked and people():
			# Der Nächste startet auf jemandem, der noch zu haben ist.
			draft.cursors[camp.plan["turns"][0]] = cards().find(camp.team.crew.leftover()[0])
	else:
		camp.vote(p, id)
		worked = camp.plan["votes"][p] == id
	draft.main.sfx.play("buy" if worked else "click")
	draft.main.save_game()
	if camp.plan["stage"] == "projekt" and worked and id in Crew.PEOPLE or camp.plan["stage"] == "planung":
		draft.open()


# --- Zeichnen ----------------------------------------------------------------------------

func draw() -> void:
	var size: Vector2 = draft.size
	var camp = draft.main.camp
	var wide := minf(1240.0, size.x - 40.0)
	var x0 := (size.x - wide) * 0.5
	W.text(draft, Vector2(x0, 38), "Woche %d: Besprechung" % camp.week, 28)
	draft.draw_weeks(draft, Rect2(x0 + wide - 420.0, 14, 420, 28), camp)
	if people():
		_draw_people(Rect2(x0, 140, wide, size.y - 140.0 - 90.0))
	else:
		_draw_projects(Rect2(x0, 140, wide, size.y - 140.0 - 90.0))
	for p in 2:
		if people() and camp.plan["turns"][0] != p:
			continue
		var l: Dictionary = Controls.labels(p)
		draft._draw_keys(p, x0 + p * wide * 0.5, wide * 0.5, size.y - 58.0, [[l["move"], "wählen"], [l["ok"], "in die Besatzung holen" if people() else "dafür stimmen"]])


func _draw_people(area: Rect2) -> void:
	var camp = draft.main.camp
	var turn: int = camp.plan["turns"][0]
	var many: int = camp.plan["turns"].size()
	W.player_sign(draft, Vector2(area.position.x + 12.0, 77), 10.0, turn)
	W.text(draft, Vector2(area.position.x + 32.0, 84), "Spieler %d sucht jemanden aus" % (turn + 1), 22, draft.main.COLORS[turn])
	W.text(draft, Vector2(area.position.x, 114), "Noch %d Plätze, ihr seid abwechselnd dran. Alle können viel und haben eine Macke." % many if many > 1 else "Noch ein Platz. Wer passt zu euch?", Style.SMALL, Style.DIM)
	var w := area.size.x / 4.0
	var h := minf(area.size.y / 2.0, 260.0)
	var list := cards()
	for i in list.size():
		var id: String = list[i]
		var r := Rect2(area.position + Vector2((i % 4) * w, int(i / 4.0) * h), Vector2(w - 10.0, h - 10.0))
		var taken: bool = id in camp.team.crew.members
		var on: bool = draft.cursors[turn] == i
		W.card(draft, r, false, Style.SELECTED if on else Style.PANEL)
		if on:
			draft.draw_rect(r.grow(1.0), draft.main.COLORS[turn], false, 3.0)
		Roster.portrait(draft, r.position + Vector2(40, 42), 30.0, id)
		var p: Dictionary = Crew.PEOPLE[id]
		W.text(draft, r.position + Vector2(82, 36), p["name"], Style.MEDIUM)
		W.text(draft, r.position + Vector2(82, 57), p["role"], Style.SMALL, Style.DIM)
		var y := r.position.y + 86.0
		for k in ["good", "bad"]:
			Symbols.draw(draft, "haken" if k == "good" else "kreuz", Vector2(r.position.x + 18.0, y + 9.0), 6.0, Style.GOOD if k == "good" else Style.BAD)
			y += W.para(draft, Vector2(r.position.x + 34.0, y), r.size.x - 46.0, Crew.about(id, k), Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3) + 6.0
		if taken:
			draft.draw_rect(r.grow(-1.0), Color(Style.BACK_MENU, 0.72))
			W.value(draft, r.get_center().x - W.value_width("schon dabei", Style.MEDIUM) * 0.5, r.get_center().y + 6.0, "haken", "schon dabei", Style.MEDIUM, Style.GOOD, Style.GOOD)
		draft.hits.append([r, func() -> void:
			if camp.plan["turns"][0] == 0:
				draft.cursors[0] = i
				choose(0, i)])


func _draw_projects(area: Rect2) -> void:
	var camp = draft.main.camp
	var lead: int = camp.lead()
	W.text(draft, Vector2(area.position.x, 84), "Was baut ihr als Nächstes an der Station?", 22, Style.GOLD)
	W.player_sign(draft, Vector2(area.position.x + 7.0, 109), 6.0, lead)
	W.text(draft, Vector2(area.position.x + 20.0, 114), "Spieler %d leitet dieses Projekt: Seid ihr euch nicht einig, gilt diese Stimme. Beim nächsten Projekt wechselt das." % (lead + 1), Style.SMALL, Style.DIM)
	var w := area.size.x / 3.0
	for i in Station.KINDS.size():
		var kind: String = Station.KINDS[i]
		var d: Dictionary = Station.PROJECTS[kind]
		var r := Rect2(area.position + Vector2(i * w, 0), Vector2(w - 10.0, minf(area.size.y - 14.0, 460.0)))
		W.card(draft, r)
		for p in 2:
			if draft.cursors[p] == i:
				draft.draw_rect(r.grow(1.0 - 4.0 * p if draft.cursors[1 - p] == i else 1.0), draft.main.COLORS[p], false, 3.0)
		W.text(draft, r.position + Vector2(20, 36), d["title"], 24)
		W.para(draft, r.position + Vector2(20, 48), r.size.x - 40.0, d["desc"], Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)
		var t: Dictionary = Station.TYPES[d["special"]]
		var pic := Rect2(r.position + Vector2(20, 94), Vector2(84, 84))
		draft.draw_rect(pic, Style.SPACE)
		draft.draw_set_transform(pic.get_center(), 0.0, Vector2.ONE * 12.5)
		Craft.module(draft, d["special"], Craft.PAINT[0])
		draft.draw_set_transform(Vector2.ZERO)
		W.text(draft, r.position + Vector2(118, 110), "Neu: %s" % t["name"], Style.MEDIUM)
		W.para(draft, r.position + Vector2(118, 118), r.size.x - 134.0, t["desc"].get_slice(" Nur beim", 0), Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3)
		W.text(draft, r.position + Vector2(20, 208), "Das muss die Station können", Style.SMALL, Style.DIM)
		var y := r.position.y + 212.0
		var goal: Dictionary = camp.team.station.goal(kind)
		for k in goal:
			y += 23.0
			W.text(draft, Vector2(r.position.x + 20.0, y), "%d%s%s" % [goal[k], "" if Station.GOAL_NAMES[k].begins_with(" ") else " ", Station.GOAL_NAMES[k]], Style.MEDIUM)
		W.para(draft, Vector2(r.position.x + 20.0, y + 14.0), r.size.x - 40.0, "Dazu genug Strom für alles. Wie sie aussieht, entscheidet ihr.", Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)
		W.para(draft, Vector2(r.position.x + 20.0, r.end.y - 84.0), r.size.x - 40.0, d["reward"], Style.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 2)
		for p in 2:
			if camp.plan["votes"][p] == kind:
				var x := r.position.x + 20.0 + p * 150.0
				W.player_sign(draft, Vector2(x + 8.0, r.end.y - 20.0), 8.0, p)
				W.text(draft, Vector2(x + 24.0, r.end.y - 14.0), "ist dafür", Style.MEDIUM, draft.main.COLORS[p])
		draft.hits.append([r, func() -> void:
			draft.cursors[0] = i
			choose(0, i)])
