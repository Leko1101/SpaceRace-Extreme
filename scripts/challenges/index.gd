extends RefCounted
## Alle Flugherausforderungen in ihrer Reihenfolge. ship.gd kennt nur dieses Verzeichnis.
## Eine Herausforderung fliegt mit, sobald in ihrer Datei READY auf true steht. Hier ist dafür nichts zu ändern.

static var scripts := {
	"moonbase": preload("res://scripts/challenges/moonbase.gd"),
	"docking": preload("res://scripts/challenges/docking.gd"),
	"arm": preload("res://scripts/challenges/arm.gd"),
	"lights": preload("res://scripts/challenges/lights.gd"),
	"rescue": preload("res://scripts/challenges/rescue.gd"),
	"ring": preload("res://scripts/challenges/ring.gd"),
	"asteroid": preload("res://scripts/challenges/asteroid.gd"),
	"mars": preload("res://scripts/challenges/mars.gd"),
	"sun": preload("res://scripts/challenges/sun.gd"),
	"launch": preload("res://scripts/challenges/launch.gd"),
}


## Für jede fertige Herausforderung ein neues Objekt: Name -> Objekt.
static func fresh() -> Dictionary:
	var out := {}
	for k in scripts:
		if scripts[k].READY:
			out[k] = scripts[k].new()
	return out


## Ergänzt die Ziele des Schiffs um die aller Herausforderungen, auch der noch nicht fertigen.
static func with_goals(own: Dictionary) -> Dictionary:
	for k in scripts:
		own.merge(scripts[k].get_script_constant_map().get("GOALS", {}))
	return own
