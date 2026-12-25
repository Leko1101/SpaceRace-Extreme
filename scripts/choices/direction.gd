extends "res://scripts/choices/choice.gd"
## Die Richtung eines Bauprojekts: Forschung, Industrie oder Menschen, mit Ziel und Lohn. Gilt für jedes Projekt.


const Views = preload("res://scripts/views/index.gd")


func title() -> String:
	return "Was baut ihr als Nächstes an der Station?" if project.key == "station" else "%s: In welche Richtung baut ihr?" % project.name


## Das besondere Modul der Richtung, so wie es auf dem Bauplatz aussieht.
func picture(r: Rect2, id: String) -> bool:
	draft.draw_rect(r, Style.SPACE)
	draft.draw_set_transform(r.get_center(), 0.0, Vector2.ONE * 12.5)
	Views.of(project.key).module(draft, project.projects[id]["special"], Craft.PAINT[0])
	draft.draw_set_transform(Vector2.ZERO)
	return true


## So viele Zeilen braucht die längste Beschreibung. Alle Karten rücken gleich weit, damit sie sich vergleichen lassen.
func _lines(wide: float) -> int:
	return options().reduce(func(most: int, id: String) -> int: return maxi(most, W.para_lines(project.projects[id]["desc"], wide)), 2)


func draw_card(r: Rect2, id: String) -> void:
	var d: Dictionary = project.projects[id]
	W.text(draft, r.position + Vector2(20, 36), d["title"], 24)
	W.para(draft, r.position + Vector2(20, 48), r.size.x - 40.0, d["desc"], Style.DIM)
	var down := (_lines(r.size.x - 40.0) - 2) * 20.0
	if d.has("special"):
		var t: Dictionary = project.types[d["special"]]
		picture(Rect2(r.position + Vector2(20, 94.0 + down), Vector2(PICTURE, PICTURE)), id)
		W.text(draft, r.position + Vector2(118, 110.0 + down), "Neu: %s" % t["name"], Style.MEDIUM)
		W.para(draft, r.position + Vector2(118, 118.0 + down), r.size.x - 134.0, t["desc"].get_slice(" Nur beim", 0), Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3)
	W.text(draft, r.position + Vector2(20, 208.0 + down), "Das muss die Station können" if project.key == "station" else "Das müsst ihr schaffen", Style.SMALL, Style.DIM)
	var y := r.position.y + 212.0 + down
	var goal: Dictionary = project.goal(id)
	for k in goal:
		y += 23.0
		var name: String = project.GOAL_NAMES[k]
		if goal[k] == 1 and k == "ketten":
			name = name.trim_suffix("n")
		W.text(draft, Vector2(r.position.x + 20.0, y), "%d%s%s" % [goal[k], "" if name.begins_with(" ") else " ", name], Style.MEDIUM)
	W.para(draft, Vector2(r.position.x + 20.0, y + 14.0), r.size.x - 40.0, "Dazu genug Strom für alles. Wie sie aussieht, entscheidet ihr." if project.key == "station" else "Dazu genug Strom für alles. Wie es aussieht, entscheidet ihr.", Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)
	W.para(draft, Vector2(r.position.x + 20.0, r.end.y - 84.0), r.size.x - 40.0, d["reward"], Style.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 2)
