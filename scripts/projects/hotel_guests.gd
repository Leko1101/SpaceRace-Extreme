extends RefCounted
## Die Aufträge der Hotelgäste. Noch leer, Issue 47 füllt diese Datei. hotel.gd fragt sie jede Woche, sobald der Empfang steht.
## c ist die Kampagne, hotel das Projekt aus hotel.gd. Beide kommen ohne Typ, weil sich die Skripte sonst im Kreis laden.


## Einträge wie in offers() von project.gd.
static func offers(_c, _hotel) -> Array:
	return []
