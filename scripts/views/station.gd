extends "res://scripts/views/view.gd"
## Die Station von oben: frei im All, dreht sich um den Kern.

const Station = preload("res://scripts/projects/station.gd")


func rows() -> Array:
	return [["frei", "Strom übrig"], ["platz", "Plätze"], ["docks", "Docks"], ["wissen", "Wissen/Woche"], ["geld", "€/Woche"], ["tank", "Tankfüllung %"], ["spin", "Drehung °/s"]]


func words() -> Dictionary:
	return super.words().merged({"gebaut": "angedockt", "blocked": "Noch kein Weg dorthin: erst muss der Nachbar angedockt sein"}, true)


func hint(y) -> String:
	if y.mode in ["wahl", "greifen"]:
		return super.hint(y)
	if y.st().manual < Station.LINE_AFTER:
		return "Bauen macht aus einem Plan Fracht. Dann fliegt ihr das Modul hoch und dockt es von Hand an seinen Platz."
	return "Frachtlinien bringen je Woche ein Modul für %d € plus Modulpreis. Ihr richtet sie am Kern ein." % Station.LINE_COST


## Ein Dock neben dem Tank füllt mehr.
func bond(st: Project, a: Dictionary, b: Dictionary) -> int:
	var out := super.bond(st, a, b)
	return out if out != 0 else int([a["type"], b["type"]] in [["garten", "wohnen"], ["wohnen", "garten"], ["dock", "tank"], ["tank", "dock"], ["tank", "werk"], ["werk", "tank"]])


func modules(y, grid: Rect2, list: Array, dark: Array) -> void:
	Craft.station(y.ci, list, _middle(grid), FIELD / Station.CELL, 0.0, dark)


func _middle(grid: Rect2) -> Vector2:
	return grid.position + (Vector2(Station.CORE) + Vector2(0.5, 0.5)) * FIELD


## Schwerpunkt: im Kreis um den Kern dreht sich nichts. Dazu der Pfeil, von wo das gewählte Modul kommt.
func marks(y, grid: Rect2, list: Array, then: Dictionary) -> void:
	var middle := _middle(grid)
	var off: Vector2 = then["off"]
	y.ci.draw_arc(middle, Station.CALM * FIELD, 0, TAU, 32, Color(Style.TEXT, 0.55), 1.0)
	var mark := middle + off * FIELD
	var tone := Style.GOOD if then["spin"] == 0.0 else Style.BAD
	y.ci.draw_circle(mark, 5.0, Style.SPACE)
	y.ci.draw_circle(mark, 3.5, tone)
	var chosen := Station.find_at(list, y.at)
	if chosen.is_empty() or chosen["state"] == "gebaut" or chosen["uid"] == "neu" or y.mode == "greifen":
		return
	var side: int = y.st().approach(chosen["uid"])
	if side >= 0:
		var d := Vector2(Station.DIRS[side])
		var tip := box(grid.position, y.at).get_center() + d * FIELD * 0.62
		y.ci.draw_line(tip + d * 22.0, tip + d * 6.0, Style.TARGET, 3.0)
		y.ci.draw_colored_polygon(PackedVector2Array([tip, tip + d * 10.0 + d.orthogonal() * 7.0, tip + d * 10.0 - d.orthogonal() * 7.0]), Style.TARGET)
