extends RefCounted
## Welche Datei welche Frage der Besprechung zeigt. Was hier nicht steht, zeigt choice.gd mit der Tabelle dilemma des Projekts.
## Eine Frage, die es heute noch nicht gibt, braucht hier keine Zeile: Das Projekt nennt in question() seine Datei als "file".

const Choice = preload("res://scripts/choices/choice.gd")

const FILES := {
	"leute": preload("res://scripts/choices/people.gd"),
	"projekt": preload("res://scripts/choices/direction.gd"),
	"basis": preload("res://scripts/choices/direction.gd"),
	"richtung": preload("res://scripts/choices/direction.gd"),
	"ort": preload("res://scripts/choices/site.gd"),
	"signal": preload("res://scripts/choices/signal.gd"),
	"route": preload("res://scripts/choices/route.gd"),
	"zwickmuehle_station": preload("res://scripts/choices/station_dilemma.gd"),
	"zwickmuehle_hotel": preload("res://scripts/choices/hotel_guest.gd"),
	"zwickmuehle_shipyard": preload("res://scripts/choices/shipyard_dilemma.gd"),
	"zwickmuehle_mars": preload("res://scripts/choices/mars_dilemma.gd"),
	"zwickmuehle_swarm": preload("res://scripts/choices/swarm_dilemma.gd"),
	"zwickmuehle_starship": preload("res://scripts/choices/starship_dilemma.gd"),
	"abschied": preload("res://scripts/choices/farewell.gd"),
}


## Der Bildschirm zur Frage, die gerade offen ist.
static func open(draft) -> Choice:
	var q: Dictionary = draft.main.camp.question()
	var stage: String = draft.main.camp.plan["stage"]
	var script: GDScript = load("res://scripts/choices/%s.gd" % q["file"]) if q.has("file") else FILES.get(stage, Choice)
	var out: Choice = script.new()
	out.draft = draft
	out.stage = stage
	out.project = q.get("project")
	return out
