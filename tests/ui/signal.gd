extends "res://tests/ui/helfer.gd"
## Das Signal vom Mond: einig, uneinig, mitten in der Frage gespeichert, mit allen Tasten und der Maus. Beide Antworten bis zum Ergebnis.
## lauf: takt bild

func asking(boss: int) -> void:
	fresh(); var c = main.camp; c.decide(); c.find("s_orbit")["done"] = 1; c.week = 5; c.time = 28.0; c.team.station.finished = [["forschung", 1], ["industrie", 3]].slice(0, 2 - boss)      # die Leitung wechselt mit jedem fertigen Projekt
	c.team.base.found("ebene", "industrie", boss, 4); c.team.base.find("l0")["state"] = "gebaut"; c.team.levels["fracht"] = 1; c.team.money = 3000
	for l in [["solar", 3, 2], ["mine", 2, 3], ["werk", 1, 3], ["solar", 2, 2]]: check(c.team.base.add(l[0], Vector2i(l[1], l[2])) != "", "Setzen %s" % [l])
	for uid in ["l1", "l2", "l3"]: c.team.base.find(uid)["state"] = "gebaut"
	c.team.base.check_dilemma(c); check(c.team.base.dilemma_state == "wartet", "Zur Hälfte kommt kein Signal")
	c._next_stage(); main._start(); await frames(20)
	check(c.plan["stage"] == "signal" and c.lead() == boss, "Das Signal fragt nicht: %s, Leitung %d" % [c.plan, c.lead()])

func test() -> void:
	Parts.moon = true; var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		# einig: hinfliegen. Ein Auftrag nur für diese Woche, mit Lohn und Spezialteil
		await asking(0); if pad == 0: await frames(40); await shot("signal_1")
		for p in 2: await press(p, "ok")
		var c = main.camp; var b = c.team.base; var job: Dictionary = c.find("signal")
		check(b.dilemma_state == "flug" and job.get("wissen", 0) == 80 and job["money"] == 300 and job["taken"] and job["expires"] == 5 and int(job["item"]["tier"]) == 3, "Einig, %s: %s %s" % [how, b.dilemma_state, job])
		# uneinig: Es gilt, wer leitet. Mitten in der Frage gespeichert, die Stimme bleibt
		for boss in 2:
			await asking(boss); await press(1 - boss, "ok"); check(main.camp.team.base.dilemma_state == "wartet", "Eine Stimme reicht, " + how)
			main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); c = main.camp; b = c.team.base
			check(c.plan["stage"] == "signal" and c.plan["votes"][1 - boss] == "flug" and b.dilemma_state == "wartet" and main.draft.kickoff.current().get_script().resource_path.ends_with("signal.gd"), "Nach dem Laden: %s" % c.plan)
			await press(boss, "right"); await press(boss, "ok"); check(b.dilemma_state == "bauen" and b.gifts == 2, "Leitung %d entscheidet nicht, %s: %s" % [boss, how, b.dilemma_state])
		# Weiterbauen: zwei Module geschenkt, eins steht sofort
		var money: int = c.team.money; check(c.build_module(0, "l4") == "" and c.team.money == money and b.gifts == 1, "Geschenk kostet: %d" % (money - c.team.money))
		b.add("labor", Vector2i(3, 1)); check(c.build_module(1, "l5") == "" and c.team.money == money and b.gifts == 0 and [b.find("l4")["state"], b.find("l5")["state"]].count("gebaut") == 1, "Zweites Geschenk: %s" % [b.modules])
		c.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(c.team.base.dilemma_state == "bauen" and c.team.base.gifts == 0, "Antwort nach dem Laden weg")
	C.pad = had; C.setup(); await asking(1); await click(main.draft, main.draft.hits[1][0].get_center()); check(main.camp.plan["votes"] == ["bauen", ""], "Maus wählt nicht"); await shot("signal_2_stimme")
	Parts.moon = false
