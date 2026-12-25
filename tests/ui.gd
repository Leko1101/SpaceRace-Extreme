extends SceneTree
## Bedient die Oberfläche und speichert Bilder nach $SHOTS.
## Aufruf: SHOTS=/ordner godot --path . -s tests/ui.gd -- <hangar|flug|menue|vergabe>
var main
var out := OS.get_environment("SHOTS")
const C = preload("res://scripts/controls.gd")

func _initialize() -> void:
	create_timer(240.0).timeout.connect(func() -> void: print("FEHLER: Zeitgrenze, Zustand ", main.state, ", Seite ", main.menu.page, ", Punkt ", main.menu.cursor); quit(1))
	run()
func wait(s: float) -> void: await create_timer(s).timeout; await process_frame
func tap(a: String) -> void:
	await process_frame
	Input.action_press(a); await process_frame
	Input.action_release(a); await process_frame
func hold(a: String, s: float) -> void:
	await process_frame
	Input.action_press(a); await create_timer(s).timeout; Input.action_release(a); await process_frame
func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + n + ".png")

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await wait(0.6)
	if OS.get_cmdline_user_args()[0] == "hangar": await hangar()
	elif OS.get_cmdline_user_args()[0] == "menue": await menue()
	elif OS.get_cmdline_user_args()[0] == "vergabe": await vergabe()
	else: await flug()
	quit()

## Montag: wählt reihum den ersten freien Auftrag, bietet nichts und geht ins Spiel.
func deal() -> void:
	await wait(0.3)
	if main.state != "auswahl": print("FEHLER: keine Auftragsvergabe, Zustand ", main.state, ", Seite ", main.menu.page, ", Punkt ", main.menu.cursor); quit(1); await wait(9.0)
	while main.camp.picker() >= 0:
		var p: int = main.camp.picker()
		while main.camp.weekly()[main.draft.cursors[p]]["holder"] >= 0: await tap("p%d_down" % p)
		await tap("p%d_ok" % p); await wait(0.3)
	if main.camp.draft["stage"] == "gebote":
		for p in 2: await tap("p%d_up" % p); await tap("p%d_ok" % p)
		await wait(0.2)
	await wait(1.1); await tap("p1_ok"); await wait(0.1)

## Vergabe mit echten Controller-Tasten: Wahl, Pause, Laden mitten in der Wahl, Ausschreibung, Ergebnis.
func vergabe() -> void:
	await tap("p0_ok"); await wait(0.4); print("neu ", main.state, " dran ", main.camp.picker()); await shot("v1_wahl")
	await deal(); print("woche 1 ", main.state, " je ", main.camp.weekly(0).size(), "/", main.camp.weekly(1).size(), " aktiv ", main.views[1].active); await shot("v2_hangar")
	var camp = main.camp
	rich(camp.progs[0]); camp.progs[0].earned = 4000; camp.week = 4; camp.clocks = [28.0, 28.0] as Array[float]
	camp.skip_week(0); camp.skip_week(1); await wait(0.3); print("bericht ", main.state); await wait(3.0); await shot("v3_bericht")
	if not main.report_view.done(): await pad(JOY_BUTTON_A, "p1_ok"); print("erst aufgedeckt ", main.state, " ", main.report_view.done()); await wait(0.5)
	await pad(JOY_BUTTON_A, "p1_ok"); await wait(0.4); print("woche ", camp.week, " ", main.state, " dran ", camp.picker(), " zuerst weniger Verdienst"); await shot("v4_wahl5")
	# Falscher Spieler drückt: nichts passiert
	var other: int = 1 - camp.picker(); var turn: int = camp.draft["turn"]; await tap("p%d_ok" % other); print("falscher Spieler ", camp.draft["turn"] == turn)
	await pad(JOY_BUTTON_DPAD_DOWN, "p1_down"); await tap("p%d_ok" % camp.picker()); await wait(0.3)
	print("nach Wahl ", camp.draft["turn"], " haben ", [camp.weekly(0).size(), camp.weekly(1).size()])
	await tap("p0_menu"); await wait(0.3); print("pause ", main.state); await tap("p0_ok"); await wait(0.3); print("weiter ", main.state, " dran ", camp.picker())
	await tap("p0_menu"); await wait(0.3); main.load_slot(main.SAVE_PATH); await wait(0.4); camp = main.camp; print("geladen ", main.state, " ", camp.draft["stage"], " zug ", camp.draft["turn"], " dran ", camp.picker())
	while camp.picker() >= 0:
		var p: int = camp.picker()
		while camp.weekly()[main.draft.cursors[p]]["holder"] >= 0: await tap("p%d_down" % p)
		await tap("p%d_ok" % p); await wait(0.3)
	print("stufe ", camp.draft["stage"], " rest ", camp.weekly(-1).size())
	await tap("p0_right"); await tap("p1_right"); await tap("p1_left"); await tap("p1_left")
	Input.action_press("p1_ok"); await wait(0.1); await shot("v5_ausschreibung"); Input.action_release("p1_ok"); await process_frame
	print("preise ", camp.draft["bids"])
	await tap("p0_up"); await tap("p0_ok"); await wait(0.1); await shot("v6_warten"); await tap("p1_up"); await tap("p1_ok"); await wait(1.2); await shot("v7_ergebnis")
	print("ergebnis ", camp.draft["results"]); await tap("p0_ok"); await wait(0.2); print("spiel ", main.state, " aktiv ", main.views[0].active)
	for v in main.views: v.hangar.set_tab(2)
	await wait(0.1); await shot("v8_brett")
	# Ein Flug kostet einen Tag, die Abrechnung sagt es
	camp.progs[1].levels["crew"] = 1
	for i in 2:
		main.views[i].launch(); var s = main.views[i].ship; s.next_stage(); s.throttle = 0.0; s.grounded = false; s.y = 100000.3; s.vy = -1.0; s._step(1.0 / 60); main.views[i].finish_flight()
	await wait(0.2); print("uhr ", camp.clocks, " ", main.views[0].day_line, " | ", main.views[1].day_line); await shot("v9_abrechnung")

func rich(p) -> void:
	p.money = 3000; p.wissen = 120
	p.levels = {"rampe": 2, "tank_m": 1, "tank_l": 1, "merkur": 1, "trenner": 1, "schirm": 1, "booster": 1, "computer": 1, "satellit": 1, "fracht": 1, "beine": 1, "luna": 1, "sonde": 1, "wespe": 1, "duesen": 1, "seitentank": 1, "kapsel_l": 1, "greifarm": 1, "hitzeschild": 1}

func hangar() -> void:
	await shot("h0_titel")
	await tap("p0_ok"); await deal()
	print("state ", main.state, " steer 0.05/0.2/0.5/1.0: ", [0.05, 0.2, 0.5, 1.0].map(func(v): return snappedf(C.shape(v), 0.01)))
	if C.has_pad():
		var e := InputEventJoypadMotion.new(); e.device = C.pad; e.axis = JOY_AXIS_LEFT_X; e.axis_value = 0.5
		Input.parse_input_event(e); await process_frame; print("stick 0.5 -> ", snappedf(C.steer(1), 0.01)); e = e.duplicate(); e.axis_value = 0.0; Input.parse_input_event(e)
	await tap("p1_tab_next"); await wait(0.1)
	await shot("h1_werkstatt_labor")
	# P1 baut mit der Palette: Tank S dazu, dann entfernen
	var n: int = main.camp.progs[0].stack.size()
	await tap("p0_up"); main.views[0].hangar.row = 0; await tap("p0_ok"); print("nach anbauen ", main.camp.progs[0].stack)
	await tap("p0_remove"); print("nach entfernen ", main.camp.progs[0].stack, " ", n == main.camp.progs[0].stack.size())
	await tap("p0_down"); await tap("p0_right"); await tap("p0_ok")
	print("gesperrtes Teil: ", main.views[0].messages.list)
	var camp = main.camp
	var M = load("res://scripts/market.gd")
	rich(camp.progs[0]); rich(camp.progs[1])
	camp.week = 5; camp.clocks[0] = 29.3; camp.clocks[1] = 31.6; camp._plan_week()
	for id in ["s_weather", "s_space", "s_orbit", "s_flyby"]: camp.find(id)["done"] = [1, 1]
	while camp.picker() >= 0: camp.pick(camp.picker(), camp.weekly(-1)[0]["id"])
	camp.draft["stage"] = "fertig"
	camp.complete(1, "s_back", 31.0)
	var item = M.offers_for(9, 4)[2]["item"]; M.register(item); camp.progs[0].items[item["uid"]] = item
	camp.progs[0].stack = ["kapsel", "schirm", "satellit", "tank_m", "luna", "trenner", "tank_l", "merkur", "booster"]
	main.views[0].hangar.slot = 4
	camp.offers = M.offers_for(5, camp.seed_value, "phoenix"); camp.week = 5
	for key in M.UNIQUES: camp._give_item(0, M.make_unique(key))
	camp.progs[0].stack = ["q_phoenix", "schirm", "hitzeschild", "q_goldfinger", "q_auge", "q_schwamm", "q_komet", "trenner", "tank_l", "q_riese"]
	camp.duel["scores"] = [3761.0, -1.0]
	await tap("p1_tab_next"); await wait(0.2)
	await tap("p1_right"); await tap("p1_right"); print("wette ", camp.bets)
	await shot("h2_werkstatt_auftraege")
	await tap("p1_tab_next"); await tap("p1_right"); await tap("p1_right")
	await tap("p0_tab_next"); await tap("p0_tab_next"); await tap("p0_tab_next"); await tap("p0_right"); await wait(0.1)
	camp._give_item(1, M.make_unique("auge")); await tap("p1_dup"); print("spion ", camp.spied); Input.action_press("p1_ok"); await wait(0.1); await shot("h3_markt"); camp.progs[1].items.erase("q_auge"); Input.action_release("p1_ok")
	print("gebote ", camp.offers[0]["bids"])
	# Schmiede: drei seltene Teile verschmelzen
	var rng := RandomNumberGenerator.new(); rng.seed = 8
	for k in 5: camp._give_item(1, M.make_item("u%d" % k, ["merkur", "tank_m", "booster", "tank_l", "schirm"][k], 2 if k == 3 else 1, rng))
	camp.progs[1].supplies = 1
	await tap("p1_tab_next"); await tap("p1_ok"); await tap("p1_down"); await tap("p1_ok"); await tap("p1_down"); await tap("p1_ok"); await wait(0.1); await shot("h5_schmiede")
	await tap("p1_dup"); await wait(0.2); print("geschmiedet ", camp.progs[1].items.keys()); await shot("h6_schmiede_fertig")
	var before: float = camp.clocks[0]
	for k in 3: await tap("p0_day")
	print("dreimal getippt, Uhr gleich: ", camp.clocks[0] == before, " ", main.views[0].messages.list[-1]["text"])
	await process_frame; Input.action_press("p0_day"); await wait(0.4); await shot("h7_tag_halten"); await wait(1.6); Input.action_release("p0_day"); await wait(0.1)
	print("lange gehalten, genau ein Tag: ", camp.clocks[0] == floorf(before) + 1.0, " ", before, " -> ", camp.clocks[0])
	await hold("p0_abort", 1.5); print("woche beendet: ", camp.clocks, " wartet ", camp.is_waiting(0))
	await tap("p0_start"); await tap("p0_start"); await wait(0.1); print("simulator: ", main.views[0].mode, " sim ", main.views[0].simulation)
	await hold("p0_abort", 1.4); print("abgebrochen: ", main.views[0].mode)
	await tap("p0_ok"); await hold("p1_abort", 1.5); await wait(0.3)
	print("Duell offen, Woche wartet: ", main.state, " Frist ", snappedf(main.views[1].closing, 0.1)); main.closing = 0.1; await wait(2.5)
	print("bericht: ", main.state, " woche ", camp.week); await shot("h4_bericht")
	if not main.report_view.done(): await tap("p0_ok"); await wait(0.5)
	await tap("p0_ok"); await wait(0.1); print("weiter: ", main.state); await deal(); print("nach Vergabe: ", main.state)

func flug() -> void:
	await tap("p0_ok"); await deal()
	var camp = main.camp
	rich(camp.progs[1])
	camp.progs[1].supplies = 3; camp.progs[1].add_sat(0, 26000.0); camp.progs[1].add_sat(0, 27000.0)
	for id in ["s_space", "s_orbit", "s_station", "s_wreck"]: camp.find(id)["done"] = [1, 1]
	camp.progs[1].stack = ["sonde", "greifarm", "satellit", "duesen", "tank_m", "wespe", "trenner", "tank_l", "merkur", "seitentank"]
	camp.duel = {"kind": "spot", "limit": 2.0, "money": 340, "wissen": 8, "scores": [-1.0, 812.0], "pos": 4000.0}
	await tap("p0_start"); await tap("p1_start"); print("modi ", main.views[0].mode, " ", main.views[1].mode)
	await shot("f1_rampe")
	await tap("p0_ok"); await tap("p1_ok"); await wait(2.5); await shot("f2_start")
	await wait(5.0); await shot("f3_steigen")
	await hold("p0_zoom_out", 1.0); print("zoom ", snappedf(main.views[0].flight.zoom, 0.01))
	var s = main.views[1].ship
	s.next_stage(); s.throttle = 0.0
	s.x = 0.0; s.y = 125000.0; s.vx = 886.0; s.vy = 0.0; s.ang = 0.0; s.grounded = false; s.target = "station"
	s.levels["computer"] = 3
	await tap("p1_map"); await wait(0.6); await shot("f4_karte"); print("navi ", s.nav_plan())
	print("ereignis ", s.next_event())
	await hold("p1_zoom_in", 1.2); await hold("p1_pan_right", 0.4); await wait(0.3); await shot("f5_karte_nah")
	print("vor dem Vorspulen: fps ", Engine.get_frames_per_second(), " schub ", s.thrust_now, " t ", int(s.t), " ap/pe ", s.orbit(), " ereignis ", s.next_event())
	await tap("p1_skip"); print("vorspulen ", int(s.skip_left), " ", main.views[1].messages.list); await wait(4.4); print("rest ", s.skip_left, " t ", int(s.t))
	await tap("p1_payload"); print("satellit ", camp.progs[1].sats)
	var far = s.target_state("station", s.t); s.x = far[0] - 9000.0; s.y = far[1] + 300.0; s.vx = far[2] + 60.0; s.vy = far[3]; s.sas = 6; s.levels["computer"] = 3
	await tap("p1_map"); await wait(0.4); await shot("f5b_docken"); print("docken ", s.dock_plan()); await tap("p1_map"); s.sas = 0
	# Station in der Naehe
	var st = s.target_state("station", s.t)
	s.x = st[0] + 26.0; s.y = st[1] - 14.0; s.vx = st[2]; s.vy = st[3]; main.views[1].flight.zoom = 0.35
	await tap("p1_map"); await wait(0.3)
	await shot("f6_station")
	st = s.target_state("wrack", s.t); s.x = st[0] + 12.0; s.y = st[1] - 5.0; s.vx = st[2]; s.vy = st[3]; main.views[1].flight.zoom = 0.8
	await wait(0.4); await shot("f6b_wrack"); print("ziele ", s.targets, " flags ", s.flags.keys(), " vollgetankt ", s.bottom()["fuel"])
	s.flags.erase("pick_notruf"); st = s.target_state("notruf", s.t); s.x = st[0] + 12.0; s.y = st[1] - 5.0; s.vx = st[2]; s.vy = st[3]
	await wait(0.4); await shot("f6c_notruf")
	# Wiedereintritt mit Plasma
	s.x = 0.0; s.y = 109000.0; s.vx = 1150.0; s.vy = -150.0; s.ang = PI; s.target = "mond"; s.heat = 0.45
	await wait(0.35); await shot("f6d_hitze"); print("hitze ", s.heat, " vorhersage ", s.heat_forecast); s.outcome = ""; s.heat = 0.0; s.heat_proof = true
	# P1: abschliessen
	var w = 0.0
	while not main.views[0].ship.hands_off() and w < 20.0: await wait(0.2); w += 0.2
	await tap("p0_skip"); await wait(2.5); await shot("f7_ergebnis"); print("p1 ", main.views[0].mode, " ", main.views[0].result_lines)
	# Mondlandung
	for id in ["s_probe", "s_mret"]: camp.find(id)["done"] = [1, 1]
	s.segs[0]["cap_id"] = "kapsel"
	s.body = 1; s.x = 0.0; s.y = 25045.0; s.vx = 0.0; s.vy = -3.0; s.ang = PI / 2; s.sas = 0; main.views[1].flight.zoom = 1.0; s.t = 6000.0
	await wait(0.5); await shot("f8_mond")
	for i in 4000:
		s.throttle = 1.0 if s.vertical_speed() < -4.0 else 0.0
		await process_frame
		if s.outcome != "": break
	print("mond ", s.outcome, " sieger ", camp.winner, " besitzer ", camp.find("moon")["owner"])
	await wait(0.5); await shot("f9_mond_vorlaeufig")
	await wait(3.0); camp.skip_week(0); await wait(0.5); print("sieger ", camp.winner, " ", main.state); await wait(2.0); await shot("f10_sieg")

## Drückt eine echte Controller-Taste (ohne Controller die gleichwertige Aktion).
func pad(b: int, action: String) -> void:
	if not C.has_pad(): await tap(action); return
	for down in [true, false]:
		var e := InputEventJoypadButton.new(); e.device = C.pad; e.button_index = b; e.pressed = down
		Input.parse_input_event(e); await process_frame; await process_frame

## Alles nur mit dem Controller: Titel, Raketenstart, Pause, Speichern, Laden, neues Spiel.
func menue() -> void:
	print("controller ", C.has_pad(), " ", C.pad_name()); await shot("m0_titel")
	await pad(JOY_BUTTON_A, "p1_ok"); await deal(); print("spiel ", main.state); await shot("m1_werkstatt")
	await pad(JOY_BUTTON_A, "p1_ok"); await wait(0.2); print("START MIT A: ", main.views[1].mode)
	await pad(JOY_BUTTON_A, "p1_ok"); await wait(2.0); var s = main.views[1].ship; print("fliegt ", int(s.altitude()), " m"); await shot("m2_flug")
	await pad(JOY_BUTTON_START, "p1_menu"); await wait(0.3); var h: float = s.altitude(); var c: float = main.camp.clocks[1]
	await wait(1.0); print("PAUSE ", main.state, " steht still ", h == s.altitude(), " uhr steht ", c == main.camp.clocks[1]); await shot("m3_pause")
	await pad(JOY_BUTTON_START, "p1_menu"); await wait(0.5); print("weiter ", main.state, " fliegt wieder ", s.altitude() > h)
	while main.views[1].mode == "flug" and s.outcome == "": s.finish(); await process_frame
	await wait(2.0); print("nach flug ", main.views[1].mode); await pad(JOY_BUTTON_A, "p1_ok"); await wait(0.2)
	main.camp.progs[0].money = 1234
	await tap("p0_menu"); await wait(0.3); await tap("p1_down"); await tap("p1_ok"); await wait(0.3); await tap("p1_ok"); await wait(0.2); print("GESPEICHERT ", main.menu.message, " | ", main.save_info(main.slot_path(0))); await shot("m4_speichern")
	await pad(JOY_BUTTON_X, "p1_remove"); await wait(0.3); for k in 3: await tap("p1_down")
	await tap("p1_ok"); await wait(0.3); await shot("m5_steuerung"); await tap("p1_ok"); await wait(0.3)
	await tap("p1_menu"); await wait(0.3); main.camp.progs[0].money = 5
	await tap("p1_menu"); await wait(0.3); await tap("p1_down"); await tap("p1_down"); await tap("p1_ok"); await wait(0.3); await shot("m6_laden")
	while main.menu.items[main.menu.cursor][0] != "Platz 1": await tap("p1_down")
	await tap("p1_ok"); await wait(0.3); print("GELADEN geld ", main.camp.progs[0].money, " ", main.state, " aktiv ", main.views[1].active, " modus ", main.views[1].mode, " fluege ", main.camp.progs[1].flights)
	await tap("p0_menu"); await wait(0.3); for k in 6: await tap("p0_down")
	await tap("p0_ok"); await wait(0.3); await shot("m7_neu"); await tap("p0_down"); await tap("p0_ok"); await deal(); print("NEU geld ", main.camp.progs[0].money, " davor ", main.save_info(main.BACKUP_PATH))
	# Start aus der Teileauswahl: ganz nach unten, dann A
	await tap("p1_up"); print("auswahl ", not main.views[1].hangar.on_launch); await tap("p1_down"); await tap("p1_ok"); await wait(0.1); print("START nach unten+A: ", main.views[1].mode)
	C.pad = -1; C.setup(); print("lautstaerke ", main.volume); main.set_volume(50); print("  db ", snappedf(AudioServer.get_bus_volume_db(0), 0.1))
