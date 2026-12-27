extends RefCounted
## Grundgerüst einer Flugherausforderung: ein Flugabschnitt mit eigenen Regeln, etwa Andocken von Hand oder die Landung an der Basis.
##
## Jedes Schiff hat von jeder fertigen Herausforderung ein eigenes Objekt. ship.gd fragt sie der Reihe nach und kennt keine beim Namen.
## s ist immer das Schiff. Es wird übergeben und nie gespeichert, sonst halten sich beide gegenseitig im Speicher.
##
## Zwei Regeln für alle: Den schweren Teil fliegen immer die Spieler, nie der Rechner. Er darf ansagen, mehr nicht.
## Und gerechnet wird nur in step(), push() und check(), die auch beim Vorspulen laufen, nie in _process().
##
## Eigene Anflugziele auf einer Kreisbahn stehen in der eigenen Datei als
## const GOALS := {"ring": {"name": "Hotel", "r": 175000.0, "start": 0.9}}, r = Bahnradius in m, start = Winkel zur Weltzeit 0.
## Sie kreisen um die Erde. Für einen anderen Himmelskörper kommt "around" dazu, seine Nummer aus bodies.gd: "around": Bodies.MOND.
## Anwählbar wird eines erst, wenn begin() es mit s.targets.append("ring") freigibt, etwa sobald das Projekt gebaut ist.
## Ändert sich die Bahn im Spiel, schreibt begin() die Werte nach s.TARGETS["ring"]. Die Liste gilt für beide Schiffe.


# --- Vor dem Start -----------------------------------------------------------

## Ein Flug beginnt. Hier holt sich die Herausforderung, was sie aus der Welt braucht. view ist die Bildschirmhälfte.
func begin(_s, _view) -> void:
	pass


# --- Im Flug -----------------------------------------------------------------

## Übernimmt den ganzen Flug, solange s.busy auf diese Herausforderung zeigt. Eigene Bewegung, eigene Regeln, dt fest.
## Beginnen: s.busy = self. Enden: s.busy = null.
func step(_s, _dt: float) -> void:
	pass


## Wohin oben im Bild zeigt, solange sie den Flug übernimmt.
func up(s) -> float:
	return atan2(s.y, s.x)


## Zusätzliche Beschleunigung in m/s² im normalen Flug.
func push(_s, _dt: float) -> Vector2:
	return Vector2.ZERO


## Ändert die Lenkung, bevor sie wirkt: -1 bis 1.
func steer(_s, turn: float) -> float:
	return turn


## Zusätzliche Hitze je Sekunde, 1 = das Schiff verglüht.
func warmth(_s) -> float:
	return 0.0


## Darf man hier gerade vorspulen? Beim Vorspulen dreht sich das Schiff sofort in die Lage, die in s.sas steht.
func may_skip(_s) -> bool:
	return true


## Nach jedem Schritt im freien Flug. Darf s.outcome setzen und so den Flug entscheiden.
func check(_s, _dt: float) -> void:
	pass


## Nach jedem Schritt, solange die andere Person mithilft. hand sind ihre Eingaben. Wie man sie ruft, steht in scripts/joint.gd.
func assist(_s, _hand: Dictionary, _dt: float) -> void:
	pass


# --- Boden und Ziele ---------------------------------------------------------

## Höhe des Bodens unter dem Schiff gegenüber dem glatten Himmelskörper, in Metern.
func ground(_s) -> float:
	return 0.0


## Steigung des Bodens nach rechts als Winkel.
func slope(_s) -> float:
	return 0.0


## Das Schiff ist seitlich in den Boden geflogen. true = hier erledigt, sonst gilt es als Aufsetzen.
func wall(_s) -> bool:
	return false


## Das Schiff steht heil am Boden. true = der Flug geht weiter, sonst endet er.
func landed(_s) -> bool:
	return false


## Gibt es für sie am Ziel id noch etwas zu tun? Ohne ein Ja kommt arrive() nicht dran.
func wants(_s, _id: String) -> bool:
	return false


## Das Schiff ist am Ziel id, nah und langsam genug. true = sie übernimmt, danach fragt niemand mehr.
func arrive(_s, _id: String) -> bool:
	return false


## Hat sie am Ziel id gerade erst etwas erledigt? Dann schweigt der Dockrechner, solange das Schiff dort treibt.
func quiet(_s, _id: String) -> bool:
	return false


# --- Ansagen und Vorhersage --------------------------------------------------

## Ansage des Transferrechners: [Text, Zusatz, dringend] oder [].
func plan(_s) -> Array:
	return []


## Zeitpunkte, bis zu denen man vorspulen kann: [[Name, Flugzeit], …].
func marks(_s) -> Array:
	return []


## Die Bahn ohne Schub trifft den Körper b an der Stelle px, py.
func forecast(_s, _b: int, _px: float, _py: float) -> void:
	pass


# --- Danach ------------------------------------------------------------------

## Erfüllt der Flug gerade diesen Auftrag? Nur für Auftragsarten, die mission.gd nicht kennt.
func fulfils(_s, _contract: Dictionary) -> bool:
	return false


## Warum das Schiff verloren ist: [groß, darunter, Zusatz für die Überschrift der Abrechnung], [] wenn es nicht an ihr lag.
func loss(_s) -> Array:
	return []


## Zeilen für die Abrechnung: was abgeliefert und was verloren ist. Bucht es auch in die Kampagne.
func result(_s, _view) -> Array:
	return []
