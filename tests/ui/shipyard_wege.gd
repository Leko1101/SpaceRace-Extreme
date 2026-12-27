extends "res://tests/ui/shipyard_ganz.gd"
## Die beiden anderen Richtungen der Raumwerft mit Ersatztasten, und der Asteroid wird weggeschoben. Nichts bleibt stecken.
## lauf: takt bild
func second() -> int: return -1

func path() -> void:
	for kind in ["forschung", "menschen"]:
		await after_base(7); await choose("route", "shipyard"); await choose("richtung", kind); check(h().kind == kind, "Richtung %s: %s" % [kind, h().kind]); await begin(); await sites(); var c = main.camp
		var plan: Array = Werft.PLANS[kind][{"forschung": "mit Labor", "menschen": "mit Wohnen"}[kind]]; var uid: Array = []
		for i in plan.size(): uid.append(await draw(i % 2, plan[i]))
		for i in 3: c.dock_module(i % 2, uid[i])
		var people: int = c.team.crew.members.size(); await week_end(); var money: int = main.camp.team.money; await choose("zwickmuehle_shipyard", "schieben"); c = main.camp; check(c.team.money == money + 600, "Kein Dank fürs Wegschieben"); check(h().asteroids(c).size() == 2, "Der seltene Asteroid ist noch da"); await begin()
		for i in range(3, plan.size()): c.dock_module(i % 2, uid[i])
		check(h().finished == [[kind, 8]], "%s nicht fertig: %s" % [kind, h().checklist(h().built())])
		if kind == "forschung": check(main.views[0].hangar.tabs["build"].palette_rows().any(func(g: Array) -> bool: return Shipyard.ENGINE in g[1]), "Das neue Triebwerk fehlt in der Werkstatt")
		for i in 3: await week_end(); main.camp.decide(); await begin()
		c = main.camp; check(c.week == 11 and main.state == "spiel", "%s bleibt stecken: Woche %d, %s" % [kind, c.week, main.state]); check(c.team.crew.members.size() == people + (2 if kind == "menschen" else 1), "%s: %d Leute statt %d" % [kind, c.team.crew.members.size(), people + 1])
		await sites(); await frames(4); await shot("w20_%s" % kind)
