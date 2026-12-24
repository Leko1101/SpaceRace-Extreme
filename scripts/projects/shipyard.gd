extends "res://scripts/projects/project.gd"
## Raumwerft: Fängt Asteroiden und macht aus ihnen ganze Rümpfe. Regeln: Issue 63. Noch leer, das Muster ist station.gd.

const PLAYABLE := false


func _init() -> void:
	setup("shipyard", "Raumwerft", "y")
