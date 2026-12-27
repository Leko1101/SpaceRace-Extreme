extends "res://scripts/scenes/station.gd"
## Die Raumwerft im Flug. Angedockt wird wie an der Station, mit den Modulen und Worten der Werft. Das Bild aus der Ferne: Issue 65.

const Views = preload("res://scripts/views/index.gd")

var look := Views.of("shipyard")


func place() -> String:
	return "shipyard"


func words() -> Dictionary:
	return {"voll": "Für dieses Modul ist gerade kein Weg zur Werft frei", "dreht": "Werft dreht %.1f°/s", "still": "Werft steht still"}


func module(type: String, paint: Color) -> void:
	look.module(flight, type, paint)


func size(target: String) -> float:
	return 40.0 if target == "shipyard" else 0.0


## Die Leitstelle liegt am Ziel, alles andere im Raster daneben. Jedes Modul zeichnet die Ansicht des Bauplatzes.
func draw_target(target: String, pos: Vector2, k: float) -> bool:
	if target != "shipyard":
		return false
	var list: Array = home().built()
	var dark: Array = home().measure(list)["dark"]
	var frame := Transform2D(-turn() + view.ship.up_angle() - PI / 2.0, Vector2(k, k), 0.0, pos)
	for m in list:
		var spot := Vector2(Project.cell(m) - home().core()) * Project.CELL
		flight.draw_set_transform_matrix(frame)
		for e in home().shared_edges(list, m):
			flight.draw_rect(Rect2(spot + Vector2(e[0]) * Project.CELL * 0.5 - Vector2(1.1, 1.1), Vector2(2.2, 2.2)), Craft.DARK)
	for m in list:
		flight.draw_set_transform_matrix(frame * Transform2D(0.0, Vector2(Project.cell(m) - home().core()) * Project.CELL))
		look.module(flight, m["type"], Craft.PAINT[m["color"]], not m["uid"] in dark)
	flight.draw_set_transform(Vector2.ZERO)
	return true
