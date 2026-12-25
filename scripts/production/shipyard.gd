extends RefCounted
## Was die Raumwerft an der Produktion ändert. Noch leer. Geplant: Erz von Asteroiden für die Bauteile, daraus ganze Rümpfe. Issue 67


## Ändert die Ketten, die Felder erklärt index.gd. Läuft auch zum Anzeigen, darf also nichts verbrauchen.
static func change(_c, _chains: Dictionary) -> void:
	pass


## Nach der Abrechnung einer Woche, made ist, was entstand: Ware -> Anzahl. Hier wird verbraucht, was nur für eine Weile reicht.
static func week(_c, _made: Dictionary) -> void:
	pass
