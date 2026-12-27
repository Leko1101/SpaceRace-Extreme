extends "res://tests/bots/helfer.gd"
## Die Beschreibungen aller Teile passen in der Werkstatt über die Zeile mit dem Δv, in jeder Sprache und auch mit Mondbasis.
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")
const Projects = preload("res://scripts/projects/index.gd")
const WIDE := 356.0      # so breit ist die Beschreibung in einer Bildschirmhälfte
const LINES := 2         # in der dritten Zeile steht schon das Δv

func t_teiletexte() -> void:
	var before := Lang.now
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for table in [Parts.INFO, Parts.MOON_INFO, Parts.PLACE_INFO]: for id in table:
			var n := W.para_lines(table[id], WIDE); check(n <= LINES, "%s, %s: %d Zeilen: %s" % [lang, id, n, Lang.t(table[id])])
	Lang.choose(before); verdict("TEILETEXTE")

## In der Werkstatt steht bei jedem Modul, wohin es gehört. Das Sternenschiff wächst auf dem Bauplatz, seine Teile fliegt niemand hin.
func t_modulziel() -> void:
	var had: bool = Parts.moon; var goals := {"station": "zur Station", "moonbase": "zum Mond", "hotel": "zum Hotel", "shipyard": "zur Raumwerft", "mars": "zum Mars", "swarm": "zur Sonne"}
	var all: Dictionary = Projects.fresh()
	for key: String in all:
		if key == "starship": continue
		var y = all[key]; var uid := "%s99" % y.prefix; y.register({"uid": uid, "type": y.order[0], "name": "Modul", "color": 0})
		for moon in [false, true]:
			Parts.moon = moon; check(goals.has(key) and "Bringt es " + goals.get(key, "?") in Parts.info(uid), "%s: %s" % [key, Parts.info(uid)])
		Parts.special.erase(uid)
	Parts.moon = had; verdict("MODULZIEL")
