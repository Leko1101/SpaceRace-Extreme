extends "res://scripts/choices/choice.gd"
## Der Ort der Mondbasis, Karte und Zahlen: Issue 22.


func title() -> String:
	return "Wo baut ihr die Mondbasis?"


func card(id: String) -> Dictionary:
	var s: Dictionary = project.SITES[id]
	return {"title": s["name"], "gain": s["good"], "cost": s["bad"]}
