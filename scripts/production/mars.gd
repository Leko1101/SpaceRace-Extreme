extends RefCounted
## Was die Marsstadt an der Produktion ändert. Noch leer. Geplant: Eis vom Mars macht aus Treibstoff Fusionstreibstoff. Issue 75


## Ändert die Ketten, die Felder erklärt index.gd. Läuft auch zum Anzeigen, darf also nichts verbrauchen.
static func change(_c, _chains: Dictionary) -> void:
	pass


## Nach der Abrechnung einer Woche, made ist, was entstand: Ware -> Anzahl. Hier wird verbraucht, was nur für eine Weile reicht.
static func week(_c, _made: Dictionary) -> void:
	pass
