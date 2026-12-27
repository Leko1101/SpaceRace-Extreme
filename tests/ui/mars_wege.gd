extends "res://tests/ui/mars_ganz.gd"
## Die beiden anderen Richtungen der Marsstadt mit Ersatztasten, der Sturm bei voller Arbeit, dazu Fusionstreibstoff. Nichts bleibt stecken.
## lauf: takt bild
const EIS := [["solar", 2, 1], ["solar", 3, 0], ["bohrer", 5, 3], ["fusionswerk", 5, 2]]

func second() -> int: return -1

func path() -> void:
	for kind in ["industrie", "menschen"]:
		await after_base(7); await choose("route", "mars"); await choose("richtung", kind); check(h().kind == kind, "Richtung %s: %s" % [kind, h().kind]); await begin(); await sites(); var c = main.camp
		var plan: Array = Stadt.PLANS[kind][{"industrie": "mit Garten", "menschen": "zwei Stadtkuppeln"}[kind]]; var uid: Array = []
		for i in plan.size(): uid.append(await draw(i % 2, plan[i]))
		h().land(c, 0, "r0", 5.0); for i in 3: h().land(c, i % 2, uid[i], 5.0)
		await week_end(); await choose("zwickmuehle_mars", "voll"); c = main.camp; check(h().storm_factor() == 2.0 and h().gifts == 0, "Der Sturm treibt nichts an"); await begin(); await week_end(); c = main.camp; c.decide(); await begin()
		# Woche 9: Der Sturm kann ein Modul gekostet haben, es kommt mit dem Rest
		for m in h().modules.duplicate(): if m["state"] == "plan": check(c.build_module(0, m["uid"]) == "", "Ersatz für %s geht nicht" % m["name"])
		for m in h().modules.duplicate(): if m["state"] == "bereit": h().land(c, 0, m["uid"], 5.0)
		check(h().finished == [[kind, 9]], "%s nicht fertig: %s" % [kind, h().checklist(h().built())])
		if kind == "industrie":
			var ice: Array = []
			for l in EIS: ice.append(await draw(0, l))
			for u in ice: h().land(c, 0, u, 5.0)
			worker(ice[3]); check(h().fusion_rate(c) > 0, "Aus Eis wird nichts"); var fuel: int = c.team.goods["treibstoff"]; await week_end(); c = main.camp; check(h().fusion > 0 and c.team.goods["treibstoff"] > fuel, "Kein Fusionstreibstoff: %d" % h().fusion); check(h().ship_part(c) == {"antrieb": 3}, "Der Antrieb wird nicht besser"); c.decide(); await begin()
		while main.camp.week < 11 and bad.is_empty(): await week_end(); main.camp.decide(); await begin()
		c = main.camp; check(c.week == 11 and main.state == "spiel", "%s bleibt stecken: Woche %d, %s" % [kind, c.week, main.state]); await sites(); await frames(4); await shot("m20_%s" % kind)
