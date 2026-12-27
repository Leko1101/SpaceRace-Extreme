extends "res://tests/ui/swarm_ganz.gd"
## Die beiden anderen Richtungen des Sonnenschwarms mit Ersatztasten, und ihr behaltet den Strom. Nichts bleibt stecken.
## lauf: takt bild
func second() -> int: return -1

func path() -> void:
	for kind in ["industrie", "menschen"]:
		await after_base(7); await choose("route", "swarm"); await choose("richtung", kind); check(h().kind == kind, "Richtung %s: %s" % [kind, h().kind]); await begin(); await sites(); var c = main.camp
		var plan: Array = Schwarm.PLANS[kind][{"industrie": "drei Erdsender", "menschen": "zwei Städte"}[kind]]; var uid: Array = []
		for i in plan.size(): uid.append(await draw(i % 2, plan[i]))
		for i in 2: h().release(c, i, uid[i], Swarm.RELEASE_FAR)
		await deliver(1, uid[2]); if not bad.is_empty(): return
		await week_end(); await choose("zwickmuehle_swarm", "behalten"); c = main.camp; check(h().gifts == 2 and h().lent == 0, "Keine geschenkten Module"); await begin()
		for i in range(3, plan.size()): h().release(c, i % 2, uid[i], Swarm.RELEASE_FAR)
		check(h().finished == [[kind, 8]], "%s nicht fertig: %s" % [kind, h().checklist(h().built())]); await week_end(); await newcomer(); await choose(Swarm.CHAIN_STAGE, "schmuck")
		for i in 2: await begin(); await week_end(); main.camp.decide()
		await begin(); c = main.camp; check(c.week == 11 and main.state == "spiel" and h().chain_alone() == "schmuck", "%s bleibt stecken: Woche %d, %s" % [kind, c.week, main.state]); await sites(); await frames(4); await shot("s20_%s" % kind)
