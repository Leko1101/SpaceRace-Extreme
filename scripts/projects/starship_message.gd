extends RefCounted
## Die Zwickmühle des Sternenschiffs: Die ganze Erde will eine Botschaft mitschicken. Reine Regeln, das Bild dazu malt choices/starship_dilemma.gd.
##
## Eingeschaltet wird sie in starship.gd mit drei Zeilen, so wie es tests/ui/sternenschiff_zwickmuehle.gd vormacht:
## dilemma = ANSWERS und dilemma_news = NEWS in _init(), dazu solve() mit dem Aufruf von solve() hier.
## Welche Antwort galt, steht wie bei jeder Zwickmühle in dilemma_state und wird mit dem Projekt gespeichert.

const MONEY := 2000                 # Spenden für das Archiv
const SCIENCE := 80
const ROOM := {"passagiere": 1, "energie": 1}      # so viel besser wird das Schiff mit dem freien Raum

const NEWS := "Die ganze Erde will eurem Sternenschiff etwas mitgeben: Entscheidet am Montag"
const ANSWERS := {
	"archiv": {"title": "Ein Archiv der Erde einbauen", "desc": "Alle Länder schicken Lieder, Bilder und Grüße. Das Archiv füllt den letzten freien Raum im Schiff.",
		"gain": "Spenden aus aller Welt: 2000 € und 80 Wissen", "cost": "Der freie Raum ist weg, das Schiff selbst wird nicht besser"},
	"platz": {"title": "Den Raum selbst nutzen", "desc": "Nur eine Postkarte fliegt mit. In den freien Raum kommen Betten und ein größerer Speicher.",
		"gain": "Passagiere +1 und Energie +1, ohne Module und ohne Waren", "cost": "Keine Spenden und kein Wissen"},
}


## Folgen der Antwort. ship ist das Projekt aus starship.gd, c die Kampagne.
static func solve(ship, c, choice: String) -> void:
	if choice == "archiv":
		c.team.add_money(MONEY)
		c.team.wissen += SCIENCE
	else:
		for part in ROOM:
			ship.add_bonus(part, ROOM[part])
