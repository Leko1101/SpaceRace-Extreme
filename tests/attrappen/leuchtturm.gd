extends "res://scripts/projects/project.gd"
## Ein erfundenes Projekt nur für tests/bots/projekte.gd: das kleinste, das alles hat. Taugt auch als Vorlage.

const PLAYABLE := true

const TYPES := {
	"kern": {"name": "Sockel", "mass": 1.0, "cost": 0, "need": 0, "desc": "Darauf steht der Turm."},
	"solar": {"name": "Solar", "mass": 0.4, "cost": 100, "need": 0, "desc": "2 Strom je freiem Feld daneben, höchstens 4."},
	"lampe": {"name": "Lampe", "mass": 0.4, "cost": 200, "need": 2, "job": true, "geld": 100, "desc": "100 € je Woche."},
	"dock": {"name": "Steg", "mass": 0.4, "cost": 150, "need": 1, "desc": "Platz für eine Frachtlinie. Laut."},
}
const ORDER: Array[String] = ["solar", "lampe", "dock"]
const LOUD := ["dock"]
const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Messturm", "goal": {"geld": 100}, "extra": {}, "desc": "Misst Licht.", "reward": "Zum Abschluss: 10 Wissen", "pay": {"wissen": 10}},
	"industrie": {"name": "Industrie", "title": "Werbeturm", "goal": {"geld": 200}, "extra": {}, "desc": "Leuchtet für Geld.", "reward": "Zum Abschluss: 500 €", "pay": {"geld": 500}},
	"menschen": {"name": "Menschen", "title": "Aussichtsturm", "goal": {"platz": 2}, "extra": {}, "desc": "Mit Balkon.", "reward": "Zum Abschluss: noch jemand", "pay": {"leute": 1}},
}
const MOTTEN := {
	"fangen": {"title": "Motten fangen", "desc": "Riesige Weltraummotten umkreisen die Lampe.", "gain": "300 €", "cost": "Heute Nacht bleibt es dunkel."},
	"zusehen": {"title": "Zusehen", "desc": "Sie sind eigentlich sehr schön.", "gain": "Ein Modul geschenkt", "cost": "Kein Geld."},
}

var asks := ""
var moths := 0                      # eigener Wert, der mit gespeichert wird


func _init() -> void:
	setup("leuchtturm", "Leuchtturm", "t", TYPES, ORDER, LOUD, PROJECTS)
	dilemma = MOTTEN
	dilemma_news = "Am Leuchtturm sind Motten. Am Montag sprecht ihr darüber."


## Mit asks nennt die Frage ihre eigene Datei aus scripts/choices/.
func question(c) -> Dictionary:
	var out := super.question(c)
	return out.merged({"file": asks}) if asks != "" and not out.is_empty() else out


func start(c, what: String, who: int) -> void:
	super.start(c, what, who)
	modules = [{"uid": "t0", "type": "kern", "x": CORE.x, "y": CORE.y, "name": "Sockel", "color": 0, "state": "gebaut", "by": -1, "side": -1, "again": false}]


func solve(c, choice: String) -> void:
	moths = 7
	if choice == "fangen":
		c.team.add_money(300)
	else:
		gifts = 1


func offers(_c) -> Array:
	if modules.is_empty():
		return []
	return [{"type": "alt", "alt": 5000.0, "name": "Lichttest", "money": 222, "wissen": 3, "text": "Seht euch die Lampe aus 5 km Höhe an", "need": [500.0, 0, 0.05, ""]}]


func ship_part(_c) -> Dictionary:
	return {"energie": 1} if not finished.is_empty() else {}


func to_dict() -> Dictionary:
	return super.to_dict().merged({"moths": moths})


func from_dict(d: Dictionary) -> void:
	super.from_dict(d)
	moths = int(d.get("moths", 0))
