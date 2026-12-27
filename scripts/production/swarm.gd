extends RefCounted
## Was der Sonnenschwarm an der Produktion ändert: Die Kette eurer Wahl läuft mit seinem Strom ganz ohne Leute.
##
## Mine und Fabrik müssen trotzdem auf dem Mond stehen und dort Strom haben. Wer mag, arbeitet weiter mit: Stärken wie die von Kaya
## und der Bonus für zwei Leute zählen nur, wenn wirklich jemand da ist. Weniger als ohne Leute wird es durch niemanden.
## Welche Kette es ist, steht in projects/swarm.gd, dort wird die Wahl auch gespeichert. Gerechnet wird in moon.gd.


## Ändert die Ketten, die Felder erklärt index.gd. Läuft auch zum Anzeigen, darf also nichts verbrauchen.
static func change(c, chains: Dictionary) -> void:
	var good: String = c.team.projects["swarm"].chain_alone()
	if chains.has(good):
		chains[good]["alone"] = true


## Nach der Abrechnung einer Woche, made ist, was entstand: Ware -> Anzahl. Der Schwarm verbraucht nichts.
static func week(_c, _made: Dictionary) -> void:
	pass
