extends RefCounted
## Die Produktion: drei Ketten auf dem Mond (moon.gd), und wie spätere Projekte sie verändern, eine Datei je Projekt.
##
## chains() baut für jede Ware einen Eintrag aus moon.gd auf, danach ändert ihn jede Datei in stages der Reihe nach:
## name (so heißt die Ware jetzt), price (Faktor beim Verkauf), factor (Faktor für die Menge),
## extra (zusätzlicher Rohstoff je Woche, auch ohne Mine), alone (true: läuft ohne Leute).
## Abgerechnet wird einmal je Woche mit week(). c ist die Kampagne aus campaign.gd.

const Moon = preload("res://scripts/production/moon.gd")

static var stages: Array = [
	preload("res://scripts/production/hotel.gd"),
	preload("res://scripts/production/shipyard.gd"),
	preload("res://scripts/production/mars.gd"),
	preload("res://scripts/production/swarm.gd"),
	preload("res://scripts/directions.gd"),
]


## Die Ketten, wie sie gerade laufen: Ware -> Eintrag.
static func chains(c) -> Dictionary:
	var out := Moon.chains(c.team.base.kind)
	for s in stages:
		s.change(c, out)
	return out


## Legt die Ketten bei der Basis ab, damit ihr Grundriss damit rechnet. Die Kampagne ruft das nach jeder Änderung auf.
static func refresh(c) -> void:
	c.team.base.chains = chains(c)


## Die Produktion einer Woche, ganze Waren. Der Rest wird nächste Woche fertig. staff sind alle, die gearbeitet haben.
static func week(c, staff: Dictionary) -> Dictionary:
	refresh(c)
	var out: Dictionary = c.team.base.produce(staff, c.team.crew)
	for s in stages:
		s.week(c, out)
	return out
