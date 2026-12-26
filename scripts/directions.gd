extends RefCounted
## Bleiben oder mischen. Zweimal dieselbe Richtung macht euch zu Spezialisten: Ein Einzelstück liegt in der Werkstatt.
## Verschiedene Richtungen ergänzen sich: Jedes Paar bringt der Produktion für immer eine Kleinigkeit.
##
## Gemerkt wird nichts Eigenes, alles folgt aus den fertigen Projekten. Deshalb hängt diese Datei auch in production/index.gd.
## Ein späteres Projekt bringt seine Paare selbst mit, in seiner Datei als
## const PAIRS := {"moonbase": {"forschung+menschen": {...}}}, vorn die Richtung des anderen Projekts, hinten die eigene.
## good = Ware ("" alle), price oder factor = so viel mehr, extra = Rohstoff je Woche auch ohne Mine.

const Market = preload("res://scripts/market.gd")

## Richtung -> Einzelstück für das zweite Projekt dieser Richtung
const TWICE := {"forschung": "polarstern", "industrie": "fass", "menschen": "stube"}

## Paare aus Station und Mondbasis: Richtung der Station + Richtung der Basis.
const PAIRS := {
	"forschung+industrie": {"name": "Werkstofflabor", "good": "bauteile", "price": 1.25, "desc": "Bauteile bringen 25 % mehr Geld"},
	"forschung+menschen": {"name": "Goldschmiede", "good": "schmuck", "price": 1.25, "desc": "Schmuck bringt 25 % mehr Geld"},
	"industrie+forschung": {"name": "Reinraum", "good": "treibstoff", "extra": 1.0, "desc": "Eine Raffinerie bekommt jede Woche ein Eis extra, auch ohne Mine"},
	"industrie+menschen": {"name": "Werkssiedlung", "good": "", "factor": 1.15, "desc": "Alle Ketten schaffen 15 % mehr"},
	"menschen+forschung": {"name": "Kurbetrieb", "good": "treibstoff", "price": 1.4, "desc": "Kuren mit Mondeis, Treibstoff bringt 40 % mehr Geld"},
	"menschen+industrie": {"name": "Andenkenladen", "good": "schmuck", "price": 1.25, "desc": "Schmuck bringt 25 % mehr Geld"},
}


## Ein Projekt ist fertig. c ist die Kampagne, project das Projekt, kind seine Richtung (forschung, industrie, menschen).
static func finished(c, project, kind: String) -> void:
	if times(c, kind) == 2 and TWICE.has(kind):
		var item := Market.make_unique(TWICE[kind])
		c._give_item(0, item)
		c.news.append([-1, "Zweimal %s: Ihr seid Spezialisten! „%s“ liegt in der Werkstatt" % [project.projects[kind]["name"], item["name"]]])
	# Nur das erste Projekt eines Orts bringt neue Paare
	if project.finished.size() == 1:
		for p in pairs(c):
			if project.key in p["from"]:
				c.news.append([-1, "Eure Projekte ergänzen sich, %s: %s" % [p["name"], p["desc"]]])


## So viele fertige Projekte haben diese Richtung.
static func times(c, kind: String) -> int:
	return c.team.projects.values().reduce(func(n: int, p) -> int: return n + p.finished.filter(func(f: Array) -> bool: return f[0] == kind).size(), 0)


## Alle Paare, die ihr gerade habt. Je Ort zählt die Richtung seines ersten fertigen Projekts.
static func pairs(c) -> Array:
	var out: Array = []
	var all: Dictionary = c.team.projects
	for own in all:
		var table: Dictionary = all[own].get_script().get_script_constant_map().get("PAIRS", {}) if own != "moonbase" else {"station": PAIRS}
		for other in table:
			if not all.has(other) or all[own].finished.is_empty() or all[other].finished.is_empty():
				continue
			var id := "%s+%s" % [all[other].finished[0][0], all[own].finished[0][0]]
			if table[other].has(id):
				out.append(table[other][id].merged({"from": [own, other]}))
	return out


## Stufe der Produktion, die Felder erklärt production/index.gd.
static func change(c, chains: Dictionary) -> void:
	for p in pairs(c):
		for g in chains:
			if p["good"] in ["", g]:
				chains[g]["price"] *= p.get("price", 1.0)
				chains[g]["factor"] *= p.get("factor", 1.0)
				chains[g]["extra"] += p.get("extra", 0.0)


static func week(_c, _made: Dictionary) -> void:
	pass
