extends "res://scripts/choices/choice.gd"
## Welches Zukunftsprojekt kommt als Nächstes? Karten mit Zahlen: Issue 40.


func title() -> String:
	return "Welches Projekt kommt als Nächstes?"


func card(id: String) -> Dictionary:
	return {"title": camp.team.projects[id].name}
