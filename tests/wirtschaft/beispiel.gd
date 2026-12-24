extends RefCounted
## Vorlage: So nutzt das Team ein Bauprojekt in der Wirtschaftssimulation. Eine Datei je Projekt, keine Liste.
## Hier passiert nichts, deshalb ändert die Vorlage keine Zahl. Je Runde entsteht ein neues Objekt, Merkwerte sind also Felder.

## Vor jedem Start von Person i: planen, bauen, Leute verteilen.
func turn(_c, _i: int) -> void:
	pass

## Ein eigener Flug für das Projekt statt eines Auftrags. score ist der Wert des besten offenen Auftrags.
## true heißt: geflogen und mit c.land() abgerechnet, out["flights"] ist erhöht. Zufall nur ziehen, wenn wirklich geflogen wird.
func fly(_c, _i: int, _skill: String, _score: float, _out: Dictionary) -> bool:
	return false
