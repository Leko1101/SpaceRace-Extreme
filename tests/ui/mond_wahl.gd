extends "res://tests/ui/helfer.gd"
## Richtung und Ort der Mondbasis: einig und uneinig, mit Tastatur, Controller, Ersatztasten und Maus, mitten in der Frage gespeichert.
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")

## Die Station ist fertig, jetzt fragt die Besprechung nach der Mondbasis.
func asking() -> void:
	fresh(); var c = main.camp; c.decide(); c.find("s_orbit")["done"] = 1; c.team.station.finished = [["forschung", 1]]; c.week = 4; c._next_stage()
	main._start(); await frames(20)

func test() -> void:
	var before: Dictionary = Parts.playable.duplicate(); Parts.playable["moonbase"] = true
	var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		await asking(); var c = main.camp; var q = main.draft.kickoff.current()
		check(c.plan["stage"] == "basis" and q.title().contains("Mondbasis"), "Keine Frage nach der Richtung: %s" % c.plan["stage"])
		if pad == 0: await shot("mond_richtung")
		# einig in der Richtung
		for p in 2: await press(p, "right"); await press(p, "ok")
		await frames(20)      # eine neue Frage nimmt kurz keine Tasten an
		check(c.plan["stage"] == "ort" and c.plan["kind"] == "industrie" and main.draft.cursors == ([0, 0] as Array[int]), "Einig in der Richtung, %s: %s" % [how, c.plan])
		if pad == 0: await shot("mond_ort")
		# eine Stimme, dann speichern und laden, dann uneinig: Es gilt, wer leitet
		await press(0, "right"); await press(0, "ok"); check(c.team.base.site == "" and c.plan["votes"] == ["ebene", ""], "Eine Stimme reicht schon, " + how)
		main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); c = main.camp
		check(c.plan["stage"] == "ort" and c.plan["kind"] == "industrie" and c.plan["votes"] == ["ebene", ""], "Nach dem Laden: %s" % c.plan)
		var lead: int = c.lead(); await press(1, "left"); await press(1, "ok"); var base = c.team.base
		check(base.site == ["ebene", "hoehle"][lead] and base.kind == "industrie" and base.project["lead"] == lead and base.modules.size() == 1 and Parts.special.has("l0") and base.is_ready("l0"), "Uneinig beim Ort, %s: %s %s" % [how, base.site, base.project])
		main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); check(main.camp.team.base.site == base.site and main.camp.team.base.modules.size() == 1, "Der Ort ist nach dem Laden weg")
	C.pad = had; C.setup()
	# Maus für Spieler 1, uneinig bei der Richtung, einig beim Ort, jeder Ort einmal
	for i in 3:
		await asking(); var c = main.camp; var lead: int = c.lead()
		await click(main.draft, main.draft.hits[2][0].get_center()); await press(1, "ok"); await frames(20); check(c.plan["kind"] == ["menschen", "forschung"][lead], "Uneinig bei der Richtung: %s" % c.plan)
		await click(main.draft, main.draft.hits[i][0].get_center()); for k in i: await press(1, "right")
		await press(1, "ok"); check(c.team.base.site == c.team.base.SITE_KEYS[i], "Einig beim Ort %d: %s" % [i, c.team.base.site])
		if c.plan["stage"] == "leute": check(c.team.base.kind == "menschen", "Neue Leute ohne Siedlung")
	# Die Karten nennen, was stimmt, und alles passt hinein
	await asking(); main.camp.plan["kind"] = "forschung"; main.camp._next_stage(); main.draft.open(); await frames(5); var s = main.draft.kickoff.current()
	check(s.best("suedpol") == "treibstoff" and s.best("ebene") == "bauteile" and s.best("hoehle") == "schmuck", "Beste Kette falsch")
	check(s.ores("suedpol") == {"eis": 6, "metall": 1, "kristall": 1}, "Vorkommen falsch: %s" % s.ores("suedpol"))
	var r: Rect2 = main.draft.hits[0][0]
	for id in s.options():
		var end: float = 50.0 + s.TALL + 92.0 + (W.para_lines(s.card(id)["gain"], r.size.x - 62.0) + W.para_lines(s.card(id)["cost"], r.size.x - 62.0)) * 20.0 + 16.0
		check(end <= r.size.y - 34.0, "Karte %s läuft über: %d von %d" % [id, end, r.size.y - 34.0])
	Parts.playable = before
