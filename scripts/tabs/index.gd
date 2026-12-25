extends RefCounted
## Alle Reiter der Werkstatt in ihrer Reihenfolge: [Schlüssel, Name, Datei]. Ein neuer Reiter ist eine Zeile hier und seine Datei.
## Bauplätze bekommen keinen eigenen Reiter, sie stehen alle in sites.gd und werden dort umgeschaltet.

const LIST := [
	["build", "Werkstatt", preload("res://scripts/tabs/build.gd")],
	["lab", "Labor", preload("res://scripts/tabs/lab.gd")],
	["board", "Aufträge", preload("res://scripts/tabs/board.gd")],
	["market", "Markt", preload("res://scripts/tabs/market.gd")],
	["forge", "Schmiede", preload("res://scripts/tabs/forge.gd")],
	["sites", "Station", preload("res://scripts/tabs/sites.gd")],
	["crew", "Besatzung", preload("res://scripts/tabs/crew.gd")],
]


## Ein Satz Reiter für eine Bildschirmhälfte: Schlüssel -> Objekt, in der Reihenfolge der Leiste.
static func fresh(hangar: Control) -> Dictionary:
	var out := {}
	for t in LIST:
		out[t[0]] = t[2].new()
		out[t[0]].attach(hangar)
	return out


static func names() -> Array[String]:
	var out: Array[String] = []
	for t in LIST:
		out.append(t[1])
	return out
