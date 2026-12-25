extends "res://scripts/projects/project.gd"
## Sonnenschwarm: Spiegel um die Sonne, danach läuft eine Kette ohne Leute. Regeln: Issue 79. Noch leer, das Muster ist station.gd.

const PLAYABLE := false


func _init() -> void:
	setup("swarm", "Sonnenschwarm", "s")
