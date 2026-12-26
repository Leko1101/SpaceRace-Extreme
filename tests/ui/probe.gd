extends "res://tests/ui/helfer.gd"
## Wegwerf-Fahrt
var bot = preload("res://tests/bots/helfer.gd").new()

func say(s) -> void: print("[%s W%s %s] %.1f s, Bild %d: " % [main.state, main.camp.week, main.camp.plan["stage"], Time.get_ticks_msec() / 1000.0, Engine.get_process_frames()], s)

func hold(p: int, action: String, n: int) -> void:
	var e := InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]; e.pressed = true; Input.parse_input_event(e); await frames(n)
	e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]; e.pressed = false; Input.parse_input_event(e); await frames(3)

func until(what: Callable, most: int) -> bool:
	for i in most:
		if what.call(): return true
		await process_frame
	return false

func neustart() -> void:
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST); main.queue_free(); await frames(5)
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main); await frames(30)
	check(main.menu.page == "titel" and main.menu.items[0][0] == "Weiterspielen", "Kein Weiterspielen: %s" % [main.menu.items]); say("Titel: %s" % [main.menu.items[0]])
	await press(0, "ok"); await frames(20); say("weitergespielt")

func besprechung(nehmen := 4) -> void:
	var guard := 0
	while main.state == "auswahl" and main.camp.asking() and guard < 40:
		guard += 1; var s: String = main.camp.plan["stage"]
		if s == "leute":
			var who: int = main.camp.plan["turns"][0]; var n := 0
			while main.draft.kickoff.current().options()[main.draft.cursors[who]] in main.camp.team.crew.members and n < 9: n += 1; await press(who, "right")
			if n > 0: say("Zeiger stand auf jemandem, der schon dabei ist, %d mal rechts" % n)
			await press(who, "ok")
		else:
			for p in 2: if main.camp.plan["stage"] == s: await press(p, "ok")
		await frames(20)
	check(main.camp.plan["stage"] == "planung", "Besprechung hängt: %s" % main.camp.plan)
	for i in nehmen:
		await press(i % 2, "ok"); await press(i % 2, "down"); 
		if i % 2 == 0: await press(1, "down")
		else: await press(0, "down")
	say("angenommen %d von %d" % [main.camp.taken().size(), main.camp.weekly().size()]); await shot("w%02d_tafel" % main.camp.week)
	for p in 2:
		while main.draft.cursors[p] != main.camp.weekly().size(): await press(p, "down")
	await press(0, "ok"); await press(1, "ok"); await frames(10)
	check(main.state == "spiel", "Nach der Besprechung geht es nicht los: %s %s" % [main.state, main.camp.plan])

func leave(p: int) -> void:
	check(await until(func(): return main.views[p].mode == "ergebnis", 300), "Keine Abrechnung bei %d: %s" % [p, main.views[p].mode]); await frames(70)
	await shot("w%02d_abrechnung_%d_%d" % [main.camp.week, p, main.camp.used[p]])
	await press(p, "ok"); check(main.views[p].mode == "hangar", "Hängt in der Abrechnung")

## Flug nur mit Tasten: zünden, warten, Schirm falls da, Flug abschließen
func huepfer(p: int) -> void:
	var v = main.views[p]; await press(p, "start")
	if v.mode != "flug": say("Start geht nicht: %s, Stapel %s" % [main.camp.launch_problem(p), v.prog.stack]); check(false, "kein Start"); return
	Engine.time_scale = 3.0
	await press(p, "ok"); await until(func(): return v.ship == null or v.ship.outcome != "" or v.ship.vertical_speed() < 0.0 and v.ship.max_alt > 100.0 or v.ship.t > 200.0, 9000)
	if v.ship and v.ship.outcome == "": await press(p, "ok"); await press(p, "skip")
	await until(func(): return v.mode != "flug", 9000)
	Engine.time_scale = 1.0
	say("Hüpfer %d: %s, %d m, t %d" % [p, v.ship.outcome if v.ship else "?", int(v.ship.max_alt) if v.ship else 0, int(v.ship.t) if v.ship else 0]); await leave(p)

func bericht() -> void:
	check(await until(func(): return main.state == "bericht", 300), "Kein Bericht: %s %s" % [main.state, main.camp.used]); await frames(60); await shot("w%02d_bericht" % (main.camp.week - 1)); await press(1, "ok"); await frames(20)

func test() -> void:
	C.pad = -1; C.setup()
	say("Titel: %s" % [main.menu.items.map(func(i): return i[0])]); await shot("a_titel")
	await press(0, "ok"); await frames(20); say("nach Neues Spiel"); await shot("b_leute")
	await press(0, "ok"); await frames(20); await neustart()
	await besprechung(); await shot("c_werkstatt")
	for t in (7 if OS.has_environment("SHOTS") else 0): main.views[0].hangar.set_tab(t); main.views[1].hangar.set_tab(t); await frames(5); await shot("d_reiter_%d" % t)
	for p in 2: main.views[p].hangar.set_tab(0)
	print("levels ", main.camp.team.levels, " geld ", main.camp.team.money, " wissen ", main.camp.team.wissen, " problem ", main.camp.launch_problem(0), " bp ", main.camp.progs[0].stack)
	await press(0, "start"); await frames(5); await shot("e_flug"); say("Flug: %s" % main.views[0].mode); await press(0, "abort"); await hold(0, "abort", 80); await leave(0)
	await press(0, "slot_next"); await press(1, "slot_next"); await frames(5); await shot("f_huepfer")
	await huepfer(0); await huepfer(1); await neustart()
	for p in 2: main.views[p].hangar.set_tab(0); print("slot ", main.camp.progs[p].slot, " ", main.camp.used)
	await huepfer(0); await huepfer(1); await huepfer(1); await bericht()
	for w in 11:
		say("Woche beginnt, Geld %d, Wissen %d" % [main.camp.team.money, main.camp.team.wissen]); await besprechung(4 if w < 3 else 0)
		if w == 0: await huepfer(0)
		if w == 3: await neustart()
		for p in 2: await hold(p, "abort", 90)
		await bericht()
	say("Ende"); check(main.state == "bilanz", "keine Bilanz"); await frames(100); await shot("z_bilanz"); print(main.summary.verdict(main.camp)); await neustart(); check(main.state == "bilanz", "nach Laden keine Bilanz"); await frames(100)
	await press(0, "ok"); await frames(20); say("Titel: %s" % [main.menu.items.map(func(i): return i[0])]); check(main.menu.page == "titel", "Kein Titel"); await shot("zz_titel")
	await press(0, "down"); await press(0, "ok"); await frames(20); say(main.menu.page); await shot("zz_neu"); await press(0, "down"); await press(0, "ok"); await frames(20); say("neu"); check(main.state == "auswahl" and main.camp.week == 1, "Zweite Runde")
