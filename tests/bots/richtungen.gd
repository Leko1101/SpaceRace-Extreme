extends "res://tests/bots/helfer.gd"
## Zweimal dieselbe Richtung bringt ein Einzelstück, verschiedene Richtungen ein Paar. Beides bleibt im Spielstand.
const Directions = preload("res://scripts/directions.gd")
const Production = preload("res://scripts/production/index.gd")

## Station in einer Richtung, danach die Mondbasis in einer anderen, beide ganz regulär abgeschlossen.
func both(first: String, second: String) -> Campaign:
	Parts.moon = true; var c := Campaign.new(21); c.decide()
	for id in ["s_space", "s_orbit"]: c.find(id)["done"] = 1
	c.next_week(); c.decide(first); done(c, c.team.station); c.next_week(); c.decide(second, "ebene"); c.team.base.find("l0")["state"] = "gebaut"; done(c, c.team.base)
	return c

## Schließt das laufende Projekt ab, ohne den Grundriss nachzubauen.
func done(c: Campaign, p) -> void:
	var goals: Dictionary = p.projects; var easy := goals.duplicate(true)
	for k in easy: easy[k]["goal"] = {}; easy[k]["extra"] = {}
	p.projects = easy; c.check_project(0, p); p.projects = goals; check(not p.finished.is_empty() and p.project.is_empty(), "%s wird nicht fertig" % p.name)

func t_richtungen() -> void:
	for a in ["forschung", "industrie", "menschen"]:
		for b in ["forschung", "industrie", "menschen"]:
			var c := both(a, b); var uid: String = "q_" + Directions.TWICE[a]; var got: Array = c.team.items.keys().filter(func(k: String) -> bool: return k.begins_with("q_"))
			check(got == ([uid] if a == b else []), "%s und %s: %s" % [a, b, got]); check(Directions.pairs(c).size() == int(a != b), "Paare bei %s und %s: %s" % [a, b, Directions.pairs(c)])
			check(c.news.filter(func(n: Array) -> bool: return "Spezialisten" in n[1] or "ergänzen sich" in n[1]).size() == 1, "Meldung bei %s und %s: %s" % [a, b, c.news])
			var before: Dictionary = Production.Moon.chains(b); var now := Production.chains(c)
			check((JSON.stringify(before) != JSON.stringify(now)) == (a != b), "Wirkung bei %s und %s" % [a, b])
			Parts.special.clear(); c.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
			check(JSON.stringify(Production.chains(c)) == JSON.stringify(now) and (a != b or c.team.items.has(uid) and Parts.part(uid)["tier"] == 4), "Nach dem Laden bei %s und %s" % [a, b])
			if a != b: print("  %s + %s: %s, %s" % [a, b, Directions.pairs(c)[0]["name"], Directions.pairs(c)[0]["desc"]])
			else: print("  2x %s: %s %s" % [a, Parts.part(uid)["name"], Market.trait_lines(Market.make_unique(Directions.TWICE[a])).map(func(t: Array) -> String: return t[0])])
	# Kein zweites Mal, auch nicht beim dritten Projekt. Verloren kommt es auf den Markt, sonst nie
	var c := both("industrie", "industrie"); c.team.items.clear(); c.team.station.project = {"kind": "industrie", "lead": 0, "week": 5}; done(c, c.team.station); check(c.team.items.is_empty(), "Drittes Projekt schenkt noch eins")
	for w in range(1, 13): check(not c.upcoming(w)[-1]["item"].get("unique", "") in Market.REWARDS, "Belohnung liegt auf dem Markt, Woche %d" % w)
	c.lost_uniques = ["fass"]; check(c.upcoming(5)[-1]["item"]["name"] == "Fass ohne Boden" and c.upcoming(5)[-1]["price"] == 2800, "Verlorenes Fass kommt nicht wieder")
	# Ein fremdes Projekt bringt seine Paare selbst mit
	check(Directions.pairs(Campaign.new(1)).is_empty(), "Paare ohne Projekte")
	verdict("RICHTUNGEN")
