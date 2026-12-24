extends "res://scripts/choices/choice.gd"
## Die Richtung eines Bauprojekts: Forschung, Industrie oder Menschen, mit Ziel und Lohn. Gilt für jedes Projekt.


func title() -> String:
	return "Was baut ihr als Nächstes an der Station?" if project.key == "station" else "%s: In welche Richtung baut ihr?" % project.name


## Das besondere Modul der Richtung. Andere Projekte als die Station malen hier, sobald craft.gd ihre Module kennt.
func picture(r: Rect2, id: String) -> bool:
	draft.draw_rect(r, Style.SPACE)
	if project.key != "station":
		return true
	draft.draw_set_transform(r.get_center(), 0.0, Vector2.ONE * 12.5)
	Craft.module(draft, project.projects[id]["special"], Craft.PAINT[0])
	draft.draw_set_transform(Vector2.ZERO)
	return true


func draw_card(r: Rect2, id: String) -> void:
	var d: Dictionary = project.projects[id]
	W.text(draft, r.position + Vector2(20, 36), d["title"], 24)
	W.para(draft, r.position + Vector2(20, 48), r.size.x - 40.0, d["desc"], Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)
	if d.has("special"):
		var t: Dictionary = project.types[d["special"]]
		picture(Rect2(r.position + Vector2(20, 94), Vector2(PICTURE, PICTURE)), id)
		W.text(draft, r.position + Vector2(118, 110), "Neu: %s" % t["name"], Style.MEDIUM)
		W.para(draft, r.position + Vector2(118, 118), r.size.x - 134.0, t["desc"].get_slice(" Nur beim", 0), Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3)
	W.text(draft, r.position + Vector2(20, 208), "Das muss die Station können" if project.key == "station" else "Das müsst ihr schaffen", Style.SMALL, Style.DIM)
	var y := r.position.y + 212.0
	var goal: Dictionary = project.goal(id)
	for k in goal:
		y += 23.0
		W.text(draft, Vector2(r.position.x + 20.0, y), "%d%s%s" % [goal[k], "" if project.GOAL_NAMES[k].begins_with(" ") else " ", project.GOAL_NAMES[k]], Style.MEDIUM)
	W.para(draft, Vector2(r.position.x + 20.0, y + 14.0), r.size.x - 40.0, "Dazu genug Strom für alles. Wie sie aussieht, entscheidet ihr." if project.key == "station" else "Dazu genug Strom für alles. Wie es aussieht, entscheidet ihr.", Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)
	W.para(draft, Vector2(r.position.x + 20.0, r.end.y - 84.0), r.size.x - 40.0, d["reward"], Style.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 2)
