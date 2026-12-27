extends "res://scripts/projects/project.gd"
## Die Raumstation: das erste Bauprojekt jeder Runde, und das Muster für alle anderen. Es ändert keine der drei Regeln.

const PLAYABLE := true

## need = Strombedarf, base = Ertrag je Woche bei voller Leistung, job = braucht jemanden, der dort arbeitet.
## big = groß und schwer, siehe big().
const TYPES := {
	"kern": {"name": "Kern", "mass": 1.5, "cost": 0, "need": 0, "desc": "Mitte der Station: 2 Strom, 2 Plätze, 1 Dock."},
	"dock": {"name": "Dock", "mass": 0.5, "cost": 170, "need": 1, "desc": "Platz für eine Frachtlinie. Laut: stört Labor und Wohnen daneben."},
	"solar": {"name": "Solar", "mass": 0.4, "cost": 140, "need": 0, "desc": "2 Strom je freiem Feld daneben, höchstens 4."},
	"wohnen": {"name": "Wohnen", "mass": 0.7, "cost": 200, "need": 1, "desc": "2 Plätze. Mit Garten daneben 3, neben Lärm nur 1."},
	"labor": {"name": "Labor", "mass": 0.7, "cost": 240, "need": 2, "job": true, "wissen": 12, "desc": "12 Wissen je Woche. Will Ruhe."},
	"werk": {"name": "Werk", "mass": 0.9, "cost": 280, "need": 2, "job": true, "geld": 180, "desc": "180 € je Woche, mit Tank daneben 25 % mehr. Laut."},
	"tank": {"name": "Tank", "mass": 0.6, "cost": 200, "need": 1, "fuel": 0.5, "desc": "Füllt beim Ankommen die halbe Stufe auf, neben einem Dock drei Viertel."},
	"garten": {"name": "Garten", "mass": 0.6, "cost": 170, "need": 1, "job": true, "geld": 60, "desc": "60 € je Woche. Wohnen daneben bekommt einen Platz mehr."},
	"sternwarte": {"name": "Sternwarte", "mass": 1.0, "cost": 400, "need": 2, "job": true, "wissen": 22, "only": "forschung", "desc": "22 Wissen je Woche. Will Ruhe. Nur beim Projekt Forschung. Groß: Fangt es zu zweit mit dem Greifarm.", "big": true},
	"raffinerie": {"name": "Raffinerie", "mass": 1.1, "cost": 400, "need": 2, "job": true, "geld": 260, "fuel": 0.5, "only": "industrie", "desc": "260 € je Woche und eine halbe Tankfüllung. Laut. Nur beim Projekt Industrie. Groß: Fangt es zu zweit mit dem Greifarm.", "big": true},
	"kuppel": {"name": "Kuppel", "mass": 0.9, "cost": 400, "need": 1, "job": true, "geld": 200, "seats": 1, "only": "menschen", "desc": "200 € je Woche von Gästen und 1 Platz. Nur beim Projekt Menschen. Groß: Fangt es zu zweit mit dem Greifarm.", "big": true},
}
const ORDER: Array[String] = ["solar", "wohnen", "labor", "dock", "werk", "tank", "garten", "sternwarte", "raffinerie", "kuppel"]
const LOUD := ["dock", "werk", "raffinerie"]

## Bauprojekte: was die Station können muss, nicht wie sie aussieht. extra kommt je schon fertigem Projekt derselben Art dazu.
const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Forschungsstation", "special": "sternwarte", "goal": {"platz": 4, "docks": 2, "wissen": 30}, "extra": {"platz": 2, "wissen": 30},
		"desc": "Labore und eine Sternwarte.", "reward": "Zum Abschluss: 60 Wissen, und die günstigste offene Teileforschung geschenkt", "pay": {"wissen": 60, "teil": true}},
	"industrie": {"name": "Industrie", "title": "Tankstelle", "special": "raffinerie", "goal": {"docks": 2, "tank": 100, "geld": 250}, "extra": {"docks": 1, "geld": 300},
		"desc": "Werk und Tanks. Raketen kommen leer an und fliegen voll weiter.", "reward": "Zum Abschluss: 2500 €", "pay": {"geld": 2500}},
	"menschen": {"name": "Menschen", "title": "Wohnstation", "special": "kuppel", "goal": {"platz": 6, "docks": 2, "geld": 200}, "extra": {"platz": 4, "geld": 100},
		"desc": "Viel Platz, ein Garten und eine Aussichtskuppel.", "reward": "Zum Abschluss: noch jemand für eure Besatzung und 800 €", "pay": {"geld": 800, "leute": 1}},
}


## Zur Hälfte treibt ein alter Satellit heran: ausweichen oder einfangen. Beides hat seinen Preis.
const SATELLITE := {
	"weg": {"title": "Station ausweichen lassen", "desc": "Ein kurzer Schubs, und der Satellit fliegt vorbei.", "gain": "Alle Module sind sicher, und ihr braucht dafür keinen Start", "cost": "Der Schubs bringt die Station ins Drehen. Bis zwei neue Module dran sind, ist das Andocken schwerer."},
	"fangen": {"title": "Satelliten einfangen", "desc": "Bringt noch diese Woche eine Fracht mit einem Fangnetz zur Station.", "gain": "300 €, 20 Wissen und ein episches Spezialteil", "cost": "Das kostet einen Flug. Kommt bis Sonntag kein Netz an, reißt der Satellit ein Modul ab."},
}
const HALF := 3                     # so viele Module nach dem Kern gilt das erste Projekt als halb fertig
const CALM_AFTER := 2               # so viele neue Module beruhigen die Station nach dem Ausweichen
const SHOVE := 0.8                  # so viel schneller dreht sie sich bis dahin, in Grad je Sekunde

var calm_at := 0                    # ab so vielen fertigen Modulen ist die Station nach dem Ausweichen wieder ruhig


func _init() -> void:
	setup("station", "Station", "m", TYPES, ORDER, LOUD, PROJECTS)
	dilemma = SATELLITE
	dilemma_news = "Ein alter Satellit treibt auf eure Station zu. Am Montag entscheidet ihr, was ihr tut."
	modules = [{"uid": "kern", "type": "kern", "x": CORE.x, "y": CORE.y, "name": "Kern", "color": 0, "state": "gebaut", "by": -1, "side": -1, "again": false}]


## Nach dem ersten Orbit gibt es immer etwas zu erweitern. Andere Projekte gehen vor.
func question(c) -> Dictionary:
	var out := super.question(c)
	if out.is_empty() and c.idle() and c.find("s_orbit").get("done", 0) > 0:
		return {"stage": "projekt", "options": KINDS, "rank": AGAIN}
	return out


## Ist dieses Modul groß? Dann fängt es der Greifarm, den die andere Person steuert, siehe challenges/arm.gd.
## Groß ist je Richtung nur das eine besondere Modul, so übt ihr vorher an kleinen. Die ersten beiden von Hand gehen immer wie
## gewohnt, und ab dann bringt eine Frachtlinie auch ein großes: Niemand muss den Arm benutzen, um weiterzukommen.
func big(uid: String) -> bool:
	return manual >= LINE_AFTER and types[find(uid).get("type", "kern")].has("big")


# --- Der alte Satellit --------------------------------------------------------------------

func half() -> bool:
	return built().size() > HALF


func solve(c, choice: String) -> void:
	if choice == "weg":
		var lie := angle_at(c.time)
		calm_at = built().size() + CALM_AFTER
		hold_turn(lie, c.time)
		return
	c.add_extra({"id": "fangnetz", "type": "dock", "target": "netz", "need": [1980.0, 2, 0.4, "fracht"], "name": "Fangnetz zur Station", "money": 300, "wissen": 20,
		"text": "Bringt Fracht zur Raumstation (60 km), unter 2 km Abstand und 15 m/s. Darin steckt das Fangnetz für den Satelliten. Nur diese Woche"}, [2, ["tank_m", "merkur", "tank_l"]])


## Nach dem Ausweichen dreht sich die Station schneller, in die Richtung, in die sie ohnehin will.
func balance(list: Array, out: Dictionary) -> void:
	super.balance(list, out)
	if built().size() < calm_at:
		out["spin"] += SHOVE * (-1.0 if out["spin"] < 0.0 else 1.0)
		if out["notes"].has("kern"):
			out["notes"]["kern"].append("Dreht sich noch vom Ausweichen: Neue Module beruhigen sie")


func week(c, staff: Dictionary, lines_out: Array, made: Array) -> int:
	var out := super.week(c, staff, lines_out, made)
	var net: Dictionary = c.find("fangnetz")
	if not net.is_empty() and net["done"] == 0 and net["expires"] == c.week:
		_hit(c, made)
	return out


## Ohne Netz trifft der Satellit das jüngste Modul, an dem nichts anderes hängt. Es muss neu gebaut werden, zum halben Preis.
func _hit(c, made: Array) -> void:
	var fixed := built()
	var loose: Array = fixed.filter(func(m: Dictionary) -> bool: return not is_core(m["uid"]) and connected(fixed.filter(func(o: Dictionary) -> bool: return o != m)))
	if loose.is_empty():
		return
	var m: Dictionary = loose[-1]
	var lie := angle_at(c.time)
	m["state"] = "plan"
	m["again"] = true
	hold_turn(lie, c.time)
	for id in c.team.crew.jobs:
		if c.team.crew.jobs[id] == m["uid"]:
			c.team.crew.jobs[id] = ""
	lines_fit()
	made.append(["Der Satellit hat ein Modul abgerissen", m["name"]])
	c.news.append([-1, "Der Satellit hat ein Modul abgerissen: %s. Ein neues kostet die Hälfte." % m["name"]])


func to_dict() -> Dictionary:
	return super.to_dict().merged({"calm_at": calm_at})


func from_dict(d: Dictionary) -> void:
	calm_at = int(d.get("calm_at", 0))
	super.from_dict(d)
