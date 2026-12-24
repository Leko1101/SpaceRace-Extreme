extends "res://scripts/views/view.gd"
## Die Mondbasis von der Seite auf echtem Boden. Gelände, Vorkommen und eigene Modulbilder kommen mit Issue 24.

func rows() -> Array:
	return [["frei", "Strom übrig"], ["platz", "Plätze"], ["docks", "Rampen"], ["wissen", "Wissen/Woche"], ["geld", "€/Woche"], ["ketten", "Ketten"], ["waren", "Waren/Woche"]]


func words() -> Dictionary:
	return super.words().merged({"unterwegs": "gelandet, der Rover holt es", "blocked": "Noch kein Halt: erst muss stehen, woran es hängt"}, true)
