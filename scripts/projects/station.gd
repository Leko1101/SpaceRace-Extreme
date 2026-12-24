extends "res://scripts/projects/project.gd"
## Die Raumstation: das erste Bauprojekt jeder Runde, und das Muster für alle anderen. Es ändert keine der drei Regeln.

const PLAYABLE := true

## need = Strombedarf, base = Ertrag je Woche bei voller Leistung, job = braucht jemanden, der dort arbeitet.
const TYPES := {
	"kern": {"name": "Kern", "mass": 1.5, "cost": 0, "need": 0, "desc": "Mitte der Station: 2 Strom, 2 Plätze, 1 Dock."},
	"dock": {"name": "Dock", "mass": 0.5, "cost": 250, "need": 1, "desc": "Platz für eine Frachtlinie. Laut: stört Labor und Wohnen daneben."},
	"solar": {"name": "Solar", "mass": 0.4, "cost": 200, "need": 0, "desc": "2 Strom je freiem Feld daneben, höchstens 4."},
	"wohnen": {"name": "Wohnen", "mass": 0.7, "cost": 300, "need": 1, "desc": "2 Plätze. Mit Garten daneben 3, neben Lärm nur 1."},
	"labor": {"name": "Labor", "mass": 0.7, "cost": 350, "need": 2, "job": true, "wissen": 12, "desc": "12 Wissen je Woche. Will Ruhe."},
	"werk": {"name": "Werk", "mass": 0.9, "cost": 400, "need": 2, "job": true, "geld": 180, "desc": "180 € je Woche, mit Tank daneben 25 % mehr. Laut."},
	"tank": {"name": "Tank", "mass": 0.6, "cost": 300, "need": 1, "fuel": 0.5, "desc": "Füllt beim Ankommen die halbe Stufe auf, neben einem Dock drei Viertel."},
	"garten": {"name": "Garten", "mass": 0.6, "cost": 250, "need": 1, "job": true, "geld": 60, "desc": "60 € je Woche. Wohnen daneben bekommt einen Platz mehr."},
	"sternwarte": {"name": "Sternwarte", "mass": 1.0, "cost": 600, "need": 2, "job": true, "wissen": 22, "only": "forschung", "desc": "22 Wissen je Woche. Will Ruhe. Nur beim Projekt Forschung."},
	"raffinerie": {"name": "Raffinerie", "mass": 1.1, "cost": 600, "need": 2, "job": true, "geld": 260, "fuel": 0.5, "only": "industrie", "desc": "260 € je Woche und eine halbe Tankfüllung. Laut. Nur beim Projekt Industrie."},
	"kuppel": {"name": "Kuppel", "mass": 0.9, "cost": 600, "need": 1, "job": true, "geld": 200, "seats": 1, "only": "menschen", "desc": "200 € je Woche von Gästen und 1 Platz. Nur beim Projekt Menschen."},
}
const ORDER: Array[String] = ["solar", "wohnen", "labor", "dock", "werk", "tank", "garten", "sternwarte", "raffinerie", "kuppel"]
const LOUD := ["dock", "werk", "raffinerie"]

## Bauprojekte: was die Station können muss, nicht wie sie aussieht. extra kommt je schon fertigem Projekt derselben Art dazu.
const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Forschungsstation", "special": "sternwarte", "goal": {"platz": 4, "docks": 2, "wissen": 40}, "extra": {"platz": 2, "wissen": 30},
		"desc": "Labore und eine Sternwarte.", "reward": "Zum Abschluss: 60 Wissen, und die günstigste offene Teileforschung geschenkt", "pay": {"wissen": 60, "teil": true}},
	"industrie": {"name": "Industrie", "title": "Tankstelle", "special": "raffinerie", "goal": {"docks": 3, "tank": 100, "geld": 400}, "extra": {"docks": 1, "geld": 300},
		"desc": "Werk und Tanks. Raketen kommen leer an und fliegen voll weiter.", "reward": "Zum Abschluss: 2500 €", "pay": {"geld": 2500}},
	"menschen": {"name": "Menschen", "title": "Wohnstation", "special": "kuppel", "goal": {"platz": 8, "docks": 2, "geld": 200}, "extra": {"platz": 4, "geld": 100},
		"desc": "Viel Platz, ein Garten und eine Aussichtskuppel.", "reward": "Zum Abschluss: noch jemand für eure Besatzung und 800 €", "pay": {"geld": 800, "leute": 1}},
}


func _init() -> void:
	setup("station", "Station", "m", TYPES, ORDER, LOUD, PROJECTS)
	modules = [{"uid": "kern", "type": "kern", "x": CORE.x, "y": CORE.y, "name": "Kern", "color": 0, "state": "gebaut", "by": -1, "side": -1, "again": false}]


## Nach dem ersten Orbit gibt es immer etwas zu erweitern. Andere Projekte gehen vor.
func question(c) -> Dictionary:
	var out := super.question(c)
	if out.is_empty() and c.idle() and c.find("s_orbit").get("done", 0) > 0:
		return {"stage": "projekt", "options": KINDS, "rank": AGAIN}
	return out
