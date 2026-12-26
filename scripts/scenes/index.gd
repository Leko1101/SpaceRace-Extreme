extends RefCounted
## Alle Orte im Flug. flight.gd, hud.gd, result.gd und symbols.gd kennen nur dieses Verzeichnis.

const Scene = preload("res://scripts/scenes/scene.gd")

static var scripts := {
	"station": preload("res://scripts/scenes/station.gd"),
	"moonbase": preload("res://scripts/scenes/moonbase.gd"),
	"arm": preload("res://scripts/scenes/arm.gd"),
	"lights": preload("res://scripts/scenes/lights.gd"),
	"hotel": preload("res://scripts/scenes/hotel.gd"),
	"shipyard": preload("res://scripts/scenes/shipyard.gd"),
	"mars": preload("res://scripts/scenes/mars.gd"),
	"swarm": preload("res://scripts/scenes/swarm.gd"),
	"starship": preload("res://scripts/scenes/starship.gd"),
	"rescue": preload("res://scripts/scenes/rescue.gd"),
}


## Für eine Bildschirmhälfte von jedem Ort ein neues Objekt.
static func fresh(flight) -> Array[Scene]:
	var out: Array[Scene] = []
	for k in scripts:
		var s: Scene = scripts[k].new()
		s.flight = flight
		out.append(s)
	return out


static func sign(ci: CanvasItem, kind: String, c: Vector2, r: float, col: Color, w: float) -> bool:
	return scripts.values().any(func(s) -> bool: return s.sign(ci, kind, c, r, col, w))
