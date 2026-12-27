extends "res://tests/ui/ganze_runde.gd"
## Der letzte Flug des Abends im echten Spiel: Woche 12 wird geschlossen, jemand startet das Sternenschiff aus der Werkstatt, fliegt es mit
## echten Tasten vom Dock bis zum letzten Tank, liest die Abrechnung und den Bericht und sieht das Ende.
##
## 1. Person 1 fliegt allein mit der Tastatur. 2. Person 2 fliegt mit dem Controller, Person 1 hilft. 3. Person 2 mit Ersatztasten.
## Dazu: im offenen Fenster und mitten im Flug geschlossen, den Flug abgebrochen, eine Runde ohne diesen Flug und die Botschaft im Ende.
const Launch = preload("res://scripts/challenges/launch.gd")
const Ending = preload("res://scripts/ending.gd")

func test() -> void:
	var had: int = C.pad
	await whole("allein mit Tastatur", 0, 0, false, "archiv")
	await whole("Controller, Person 1 hilft", 0, 1, true, "platz")
	await whole("mit Ersatztasten", -1, 1, false, "")
	await given_up(); await older(); texts()
	C.pad = had; C.setup()

## Dienstag in Woche 12, die Fragen sind beantwortet und das Schiff ist mittelgut. answer ist die Antwort auf die Botschaft der Erde.
func last_week(answer: String, kind := "forschung") -> void:
	fresh(); var c = main.camp; c.week = c.WEEKS; c.time = (c.week - 1) * 7 * c.DAY; c.events = {}; ship().kind = kind; ship().farewell = true; ship().dilemma_state = answer
	for i in PLAN.size(): var uid: String = ship().add(PLAN[i][0], Vector2i(PLAN[i][1], PLAN[i][2])); ship().find(uid)["state"] = "gebaut"
	c.plan["stage"] = "fertig"; main.state = "titel"; main.continue_game()
	await until(func() -> bool: return main.state == "spiel" and main.views[0].active); await frames(4)

## Bis zum offenen Startfenster: Beide haben noch Starts und melden sich mit der echten Taste fertig.
func close_week(p: int) -> void:
	var c = main.camp; c.used = [2, 2] as Array[int]; await frames(4)
	say(main.views[p].may_repeat() and c.starts_left(0) == 1 and not c.last_ready() and not main.views[p].may_fly_ship(), "Das Fenster ist schon offen")
	c.used = [2, 3] as Array[int]; c.aloft[1] = {"day": c.day()}; var line: String = main.views[0].hangar._starts_line(c, 0); c.aloft[1] = {}
	say(line == "Der letzte Start ist fürs Schiff.", "Niemand sagt, wem der letzte Start gehört: %s" % line)
	c.used = [1, 1] as Array[int]
	for q in 2: await hold(q, "abort", 1.4)
	await frames(4); say(c.last_ready() and main.state == "spiel" and not main.views[p].may_repeat(), "Das Fenster geht nicht auf: %s, %s" % [main.state, c.ready])

func to_flight(p: int) -> void:
	var v = main.views[p]; v.hangar.set_tab(2); await frames(4)
	for i in 8:
		if v.mode == "flug": break
		if v.labels()["start"] != "": await press(p, "start")
		elif v.hangar.front() != v.hangar.tabs["build"]: await press(p, "tab_prev")
		else: await press(p, "ok" if v.hangar.on_launch else "down")
		await frames(4)
	say(v.mode == "flug" and v.last and v.ship.busy is Launch, "Person %d kommt nicht ins Sternenschiff: %s" % [p + 1, v.mode])

## Fliegt mit echten Tasten bis zur Abrechnung. Hilft jemand, hat q Schub und Stufen.
func fly(p: int, helps: bool) -> void:
	var v = main.views[p]; var q := 1 - p; var l = v.ship.challenges["launch"]; hand = Start.Hand.new(); hand.rng.seed = p; desk = Pult.new()
	if helps: await until(func() -> bool: return main.views[q].card.visible); await press(q, "payload"); await frames(2); say(l.helped() and main.views[q].mode == "hilfe", "Person %d hilft nicht" % (q + 1))
	RenderingServer.render_loop_enabled = false; var n := 0; var shown := false      # gezeichnet wird nur für Bilder, das geht mit dem festen Takt
	while v.mode == "flug" and n < 60 * 300:
		if v.ship.outcome == "":
			hand.fly(desk, l, 1.0 / 60.0); key(p, "left", desk.turn_input < 0.0); key(p, "right", desk.turn_input > 0.0); key(p, "hold", desk.strafe)
			var gas := q if helps else p
			key(gas, "thr_up", desk.throttle_input > 0.0); key(gas, "thr_down", desk.throttle_input < 0.0); key(gas, "payload" if helps else "ok", desk.stage); desk.stage = false
		else: release()
		if l.phase == "brennen" and not l.waiting and l.clock > 5.0 and not shown:
			shown = true; RenderingServer.render_loop_enabled = true; await frames(5); await shot("ganz_%s_flug" % run); RenderingServer.render_loop_enabled = false
		await process_frame; n += 1
	RenderingServer.render_loop_enabled = true; release(); say(v.mode == "ergebnis", "Der Flug endet nicht: %s" % l.phase)

func release() -> void:
	for p in 2: for a in down[p].keys(): key(p, a, false)

## Von der Werkstatt bis zur Bilanz.
func whole(name: String, pad: int, p: int, helps: bool, answer: String) -> void:
	run = name; C.pad = pad; C.setup(); await last_week(answer); var c = main.camp; await close_week(p)
	if p == 0: await until(func() -> bool: return main.views.all(func(v) -> bool: return v.messages.list.is_empty()), 1200)     # unter den Meldungen steht der Hinweis
	await shot("ganz_%s_fenster" % run)
	# Im offenen Fenster geschlossen: Es ist danach noch offen
	await reload(); c = main.camp; await until(func() -> bool: return main.views[0].active); say(c.last_ready(), "Nach dem Laden ist das Fenster zu")
	await to_flight(p)
	if helps:                                               # mitten im Flug geschlossen: Er beginnt noch einmal am Dock
		await reload(); c = main.camp; for v in main.views: v.reset()
		main.joint.reset(); await until(func() -> bool: return main.views[0].active); say(c.last_ready() and c.aloft == [{}, {}], "Der abgebrochene Flug ist verloren"); await to_flight(p)
	var before: Dictionary = ship().status(c)["parts"].duplicate(true); var money: int = c.team.money; var earned: int = c.team.earned; var used: Array = c.used.duplicate(); var done: int = c.week_log.size(); var v = main.views[p]
	await fly(p, helps); if v.mode != "ergebnis": return
	var l = v.ship.challenges["launch"]; var now: Dictionary = ship().status(c)["parts"]
	say(v.ship.outcome == "away" and Launch.PHASES.all(func(x: String) -> bool: return l.grade(x) >= 0), "Die Tasten kommen nicht an: %s, %s" % [v.ship.outcome, l.scores])
	for x in Launch.PHASES: var part: String = Launch.INFO[x]["part"]; say(now[part]["value"] - before[part]["value"] == l.grade(x), "%s ändert sich um %d statt %d" % [part, now[part]["value"] - before[part]["value"], l.grade(x)])
	say(c.team.money == money and c.team.earned == earned and c.used == used and c.week_log.size() == done, "Der Flug zählt für Geld, Starts oder Aufträge: %d €, %s" % [c.team.money - money, c.week_log])
	say(v.result_lines.size() == 4 and v.result_lines[3] == ["So weit reicht es", ship().status(c)["name"]], "Abrechnung: %s" % [v.result_lines]); say(c.last_flown and not c.last_ready(), "Das Fenster bleibt offen")
	await frames(20); await shot("ganz_%s_abrechnung" % run); await press(p, "remove"); await frames(2); say(v.mode == "ergebnis", "Nach dem letzten Flug startet noch eine Rakete")
	# Die Noten stehen im Spielstand
	var bonus: Dictionary = ship().bonus.duplicate(); var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); say(e.team.projects["starship"].bonus == bonus and e.last_flown and e.week_finished(), "Nach dem Laden zählt der Flug nicht")
	await the_end(answer)

## Bericht, Abschiedsflug und Bilanz.
func the_end(answer: String) -> void:
	for v in main.views: if v.mode == "ergebnis": await press(v.player, "ok")
	await until(func() -> bool: return main.state == "bericht"); say(main.state == "bericht" and main.camp.over, "Nach dem Flug kommt kein Bericht: %s" % main.state)
	var stage: int = ship().departed["stage"]; say(stage == int(ship().departed["status"]["stage"]) and ship().departed["week"] == 12, "Der Aufbruch passt nicht zum Schiff")
	for i in 12: if main.state == "bericht": await create_timer(0.4).timeout; await press(i % 2, "ok")
	await frames(6); say(main.state == "ende" and main.ending.stage == stage and main.ending.message() == Ending.MESSAGES.get(answer, ""), "Kein Ende: %s, %s" % [main.state, main.ending.message() if main.state == "ende" else ""])
	await create_timer(1.2).timeout; await press(0, "ok"); await create_timer(1.7).timeout; await shot("ganz_%s_ende" % run); await press(1, "ok"); await frames(4); say(main.state == "bilanz", "Nach dem Ende kommt %s" % main.state)

## Wer gleich nach dem Lösen abbricht, bekommt dreimal die schlechteste Note, aber ein Ende.
func given_up() -> void:
	run = "abgebrochen"; C.pad = -1; C.setup(); await last_week(""); await close_week(0); await to_flight(0); await frames(30)
	await hold(0, "abort", 1.4); var v = main.views[0]; say(v.mode == "ergebnis" and v.ship.outcome == "abort" and ship().bonus == {"rumpf": -1, "antrieb": -1, "energie": -1, "passagiere": 0}, "Abbruch: %s, %s" % [v.mode, ship().bonus])
	await frames(10); await shot("ganz_abgebrochen"); say(v.flight.scenes.any(func(sc) -> bool: return not sc.title(v.ship).is_empty()), "Die Überschrift sagt, der Flug sei abgebrochen"); await the_end("")

## Ohne Richtung, etwa in einem alten Stand, endet die Runde wie früher ohne diesen Flug.
func older() -> void:
	run = "ohne Flug"; await last_week("", ""); var c = main.camp; c.used = [2, 3] as Array[int]; say(c.starts_left(0) == 1, "Ein Start fehlt"); c.used = [1, 1] as Array[int]
	for q in 2: await hold(q, "abort", 1.4)
	say(ship().bonus.values().all(func(b: int) -> bool: return b == 0), "Noten ohne Flug"); await the_end("")

## Neue Sätze passen auf ihren Platz, in jeder Sprache.
func texts() -> void:
	var before := Lang.now; var h = main.views[0].hangar; var c = main.camp
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for s in ["Euer Sternenschiff ist startklar!", "Der letzte Start ist fürs Schiff."]:
			check(W.text_width(s, Style.SMALL) + 38.0 + W.text_width("Letzte Woche!", Style.SMALL) <= h.size.x - 152.0, "%s: „%s“ ist zu breit" % [lang, s]); check(lang == "de" or Lang.t(s) != s, "%s fehlt: %s" % [lang, s])
		check(W.text_width("ABFLUG", Style.LARGE) + W.key_width("Leertaste") + 10.0 <= 240.0, lang + ": Startknopf")
		for s in Ending.MESSAGES.values(): check(W.text_width(s, Style.MEDIUM) + 32.0 <= 1240.0 and (lang == "de" or Lang.t(s) != s), "%s: „%s“" % [lang, s])
		check(W.para_lines("Jetzt startet ihr euer Sternenschiff. Drückt in der Werkstatt den Startknopf: Wer drückt, lenkt, die andere Person darf helfen.", h.size.x - 48.0) <= 2, lang + ": Hinweis zu lang")
	Lang.choose(before)
