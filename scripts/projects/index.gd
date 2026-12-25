extends RefCounted
## Alle Bauprojekte in ihrer Reihenfolge. campaign.gd und team.gd kennen nur dieses Verzeichnis, nie ein einzelnes Projekt.
## Ein Projekt ist spielbar, sobald in seiner Datei PLAYABLE auf true steht. Hier ist dafür nichts zu ändern.

const Parts = preload("res://scripts/parts.gd")
const Project = preload("res://scripts/projects/project.gd")

static var scripts := {
	"station": preload("res://scripts/projects/station.gd"),
	"moonbase": preload("res://scripts/projects/moonbase.gd"),
	"hotel": preload("res://scripts/projects/hotel.gd"),
	"shipyard": preload("res://scripts/projects/shipyard.gd"),
	"mars": preload("res://scripts/projects/mars.gd"),
	"swarm": preload("res://scripts/projects/swarm.gd"),
	"starship": preload("res://scripts/projects/starship.gd"),
}
## Zwischen diesen Zukunftsprojekten wählt ihr nach der Mondbasis.
static var future: Array[String] = ["hotel", "shipyard", "mars", "swarm"]
## Unter diesem Namen stehen die ersten beiden in den Spielständen, alle anderen unter "projects".
const SAVED_AS := {"station": "station", "moonbase": "base"}


static func _static_init() -> void:
	for k in scripts:
		Parts.playable[k] = scripts[k].PLAYABLE


static func playable(key: String) -> bool:
	return Parts.playable.get(key, false)


## Für jedes Projekt ein neues Objekt, in der Reihenfolge oben.
static func fresh() -> Dictionary:
	var out := {}
	for k in scripts:
		out[k] = scripts[k].new()
	return out


## Trägt ein Projekt nur für einen Test ein, siehe tests/bots/projekte.gd. unregister() macht es rückgängig.
static func register(key: String, script: GDScript) -> void:
	scripts[key] = script
	future.append(key)
	Parts.playable[key] = script.PLAYABLE


static func unregister(key: String) -> void:
	scripts.erase(key)
	future.erase(key)
	Parts.playable.erase(key)


## Was die Besprechung als Nächstes klären muss: die Frage mit dem kleinsten rank, bei Gleichstand das frühere Projekt.
## {} wenn niemand etwas wissen will. "project" ist das Projekt, das fragt, null bei der Wahl der Route.
static func question(c) -> Dictionary:
	var out := route(c)
	for p in c.team.projects.values():
		var q: Dictionary = p.question(c)
		if not q.is_empty() and (out.is_empty() or q["rank"] < out["rank"]):
			out = q
			out["project"] = p
	return out


## Nach der Mondbasis wählt ihr, welches Zukunftsprojekt als Nächstes kommt.
static func route(c) -> Dictionary:
	if not c.idle() or c.team.base.finished.is_empty():
		return {}
	var open := future.filter(func(k: String) -> bool: return playable(k) and not c.team.projects[k].picked)
	return {} if open.is_empty() else {"stage": "route", "options": open, "rank": Project.START, "project": null}
