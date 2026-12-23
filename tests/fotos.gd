extends "res://tests/ui.gd"
## Fotografiert alle wichtigen Bildschirme und Flugzustände nach $SHOTS, bei jedem Lauf mit derselben Kampagne.
## Aufruf über tests/fotos.sh. Einzeln: SHOTS=/ordner godot --path . -s tests/fotos.gd -- <gruppe> [ohnepad]
## Gruppen: bildschirme, hangar, start, all, heim, mond, fluege, bildzeit
const Campaign = preload("res://scripts/campaign.gd")
const Parts = preload("res://scripts/parts.gd")
const TWO_STAGES := ["kapsel", "schirm", "messgeraet", "tank_m", "funke", "trenner", "tank_l", "merkur"]
const LANDER := ["kapsel", "beine", "tank_m", "luna"]

func run() -> void:
	seed(5)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await wait(0.5)
	var args := OS.get_cmdline_user_args()
	if "ohnepad" in args: C.pad = -1; C.setup()
	print(args[0], ": Fenster ", DisplayServer.window_get_size(), ", Controller ", C.has_pad())
	await call(args[0])
	quit()

## Feste Kampagne, die Aufträge sind schon verteilt.
func fresh(week := 1, dealt := true) -> void:
	main.camp = Campaign.new(5)
	var camp = main.camp
	if week > 1:
		camp.week = week; camp.clocks = [(week - 1) * 7.0, (week - 1) * 7.0] as Array[float]; camp._plan_week()
	for v in main.views:
		v.camp = camp; v.reset(); v.flight.zoom = 1.0
	if dealt:
		while camp.picker() >= 0:
			camp.pick(camp.picker(), camp.weekly(-1)[0]["id"])
		camp.draft["stage"] = "fertig"
	main._close_menu()
	main._start()
	await wait(0.3)

func ships() -> Array: return [main.views[0].ship, main.views[1].ship]

## Beide starten mit diesen Raketen, die Triebwerke brennen noch nicht.
func launch(a: Array, b: Array, computer := 3) -> Array:
	for i in 2:
		rich(main.camp.progs[i])
		main.camp.progs[i].levels["computer"] = computer
		main.camp.progs[i].stack = [a, b][i].duplicate()
		main.views[i].messages.list.clear()
		main.views[i].launch()
	await wait(0.1)
	return ships()

func put(s, body: int, x: float, y: float, vx: float, vy: float, ang := PI / 2) -> void:
	s.body = body; s.x = x; s.y = y; s.vx = vx; s.vy = vy; s.ang = ang; s.om = 0.0; s.grounded = false; s.ignited = true; s.throttle = 0.0

func near(s, id: String, dx: float, dy: float, speed := 0.0) -> void:
	var o = s.target_state(id, s.t)
	put(s, 0, o[0] + dx, o[1] + dy, o[2] + speed, o[3], s.ang)
	s.target = id

func bildschirme() -> void:
	await shot("a1_titel")
	main.menu.open("steuerung"); await wait(0.1); await shot("a2_steuerung")
	await fresh(1, false); await shot("a3_vergabe")
	await fresh()
	main.views[1].hangar.set_tab(1); await wait(0.1); await shot("b1_werkstatt_labor")
	main.views[0].hangar.set_tab(2); main.views[1].hangar.set_tab(3); await wait(0.1); await shot("b2_auftraege_markt")
	main.views[0].hangar.set_tab(4); main.views[1].hangar.set_tab(0); await wait(0.1); await shot("b3_schmiede_werkstatt")
	await tap("p0_menu"); await wait(0.2); await shot("b4_pause"); await tap("p0_menu"); await wait(0.2)
	# Sturm: der eigene Tag ist gesperrt
	main.camp.events[0] = "sturm"; main.camp.events[1] = "messe"
	main.views[0].hangar.set_tab(0); await tap("p0_start"); await wait(0.1); await shot("b5_sturm"); main.camp.events.erase(0)
	main.camp.skip_week(0); main.views[0].launch(); await wait(0.1); await tap("p0_ok"); await wait(1.5); await shot("c8_simulator")
	await hold("p0_abort", 1.2); main.camp.skip_week(1); await wait(2.5); await shot("b6_wochenbericht")
	await fresh()
	var s = await launch(["kapsel", "tank_s", "funke"], TWO_STAGES)
	put(s[0], 0, 0.0, 100001.0, 0.0, -40.0); put(s[1], 0, 0.0, 100001.0, 0.0, -2.0); s[1].max_alt = 23000.0
	await wait(3.0); await shot("b7_abrechnung")
	main.camp.winner = 1; await wait(3.0); await shot("b8_sieg")

## Alle Reiter in frühen, mittleren und späten Kampagnen, samt Randfällen. Je Bild zwei Zustände.
func hangar() -> void:
	var h := [main.views[0].hangar, main.views[1].hangar]
	var M = load("res://scripts/market.gd")
	await fresh()
	h[1].set_tab(1); await wait(0.1); await shot("k01_woche1_werkstatt_labor")
	h[0].set_tab(2); h[1].set_tab(3); await wait(0.1); await shot("k02_woche1_auftraege_markt")
	h[0].set_tab(4); h[1].set_tab(0); h[1].on_launch = false; h[1].row = 1; h[1].col = 3; await wait(0.1); await shot("k03_schmiede_leer_gesperrtes_teil")
	# Startprobleme
	var camp = main.camp
	h[0].set_tab(0); stacks(["kapsel", "tank_s", "tank_s", "tank_s", "funke"], ["kapsel", "messgeraet"]); await wait(0.1); await shot("k04_zu_schwer_ohne_triebwerk")
	stacks(["kapsel", "tank_m", "merkur"], ["sonde", "tank_s", "funke"]); await wait(0.1); await shot("k05_nicht_erforscht")
	camp.progs[0].levels = {"rampe": 1, "tank_m": 1}; camp.progs[1].levels = {"sonde": 1}
	stacks(["kapsel", "tank_m", "tank_m", "funke"], ["sonde", "tank_s", "funke"]); h[0].on_launch = false; await tap("p0_start"); await wait(0.1); await shot("k06_zu_wenig_schub_kleinste")
	# Mittlere Kampagne
	await fresh(3); camp = main.camp
	for i in 2: camp.progs[i].money = 900; camp.progs[i].wissen = 18; camp.progs[i].flights = 9; camp.progs[i].best_alt = 23000.0
	camp.progs[0].levels = {"rampe": 1, "tank_m": 1, "schirm": 1, "trenner": 1, "schub": 2, "crew": 1}; camp.progs[1].levels = {"rampe": 1, "tank_m": 1, "effizienz": 1, "merkur": 1, "schub": 3}
	stacks(["kapsel", "schirm", "messgeraet", "tank_m", "funke", "trenner", "tank_m", "funke", "funke"], ["kapsel", "tank_m", "merkur"])
	h[0].on_launch = false; h[0].in_palette = false; h[0].slot = 5; h[0].grabbed = true; h[1].set_tab(1); h[1].lab_cursor = 10; await wait(0.1); await shot("k07_mitte_werkstatt_labor")
	h[0].set_tab(2); h[1].set_tab(3); await wait(0.1); await shot("k08_mitte_auftraege_markt")
	# Späte Kampagne
	await fresh(6); camp = main.camp
	for i in 2:
		rich(camp.progs[i]); camp.progs[i].money = 12450; camp.progs[i].flights = 38; camp.progs[i].best_alt = 381000.0; camp.progs[i].supplies = 1
	for r in load("res://scripts/parts.gd").RESEARCH: camp.progs[1].levels[r["id"]] = r["costs"].size()
	for id in ["s_weather", "s_space", "s_orbit", "s_station", "s_wreck", "s_sat", "s_flyby"]: camp.find(id)["done"] = [2, 3]
	for key in M.UNIQUES: camp._give_item(0, M.make_unique(key))
	camp.duel["scores"] = [3761.0, 812.0]; camp.clocks[0] += 3.0; camp.clocks[1] += 1.0
	stacks(["q_phoenix", "schirm", "hitzeschild", "q_goldfinger", "q_auge", "q_schwamm", "q_komet", "trenner", "tank_l", "q_riese"], ["kapsel_l", "schirm", "beine", "satellit", "tank_xl", "luna", "trenner", "tank_xl", "tank_xl", "titan", "trenner", "tank_xl", "titan", "titan", "booster", "seitentank"])
	h[0].on_launch = false; h[0].row = 4; h[0].col = 2; await wait(0.1); await shot("k09_spaet_spezialteile_groesste")
	h[0].set_tab(1); h[0].lab_cursor = 10; h[1].set_tab(1); await wait(0.1); await shot("k10_spaet_labor_alles_erforscht")
	camp.progs[0].pins = ["s_net"]; camp.change_bet(0, "s_rescue", 1); camp.change_bet(0, "s_rescue", 1)
	h[0].set_tab(2); h[1].set_tab(2)
	for i in 2: h[i].board_cursor = maxi(0, h[i].board().find(camp.find(["s_rescue", "moon"][i])))
	await wait(0.1); await shot("k11_spaet_auftraege_wette_mond")
	camp.offers = M.offers_for(6, 4, "phoenix"); h[0].set_tab(3); h[1].set_tab(3)
	await tap("p1_down"); await tap("p1_right"); camp.spied[1] = {"1": 0}; Input.action_press("p1_ok"); await wait(0.1); await shot("k12_spaet_markt_gebot"); Input.action_release("p1_ok")
	var rng := RandomNumberGenerator.new(); rng.seed = 8
	for k in 9: camp._give_item(1, M.make_item("u%d" % k, ["merkur", "tank_m", "booster", "tank_l", "schirm", "beine", "satellit", "titan", "seitentank"][k], [1, 1, 1, 2, 1, 2, 3, 3, 2][k], rng))
	h[0].set_tab(4); h[1].set_tab(4); h[1].picks = ["u0", "u1", "u2"]; h[1].forge_cursor = 7; await wait(0.1); await shot("k13_schmiede_voll")
	# Meldungen, Haltebalken, Sturm, Woche vorbei
	h[0].set_tab(1); h[1].set_tab(0); camp.progs[0].money = 0; await tap("p0_ok"); await tap("p0_ok")
	main.views[1].toast("Spieler 1 hat den Meilenstein Einmal rum und zurück. Diese Woche gibt es für dich noch den vollen Bonus!"); await wait(0.1); await shot("k14_meldungen")
	await wait(6.5); camp.events[int(camp.clocks[0])] = "sturm"; h[0].set_tab(0); stacks(["kapsel", "tank_m", "merkur"], ["kapsel", "tank_m", "merkur"])
	await tap("p0_start"); await process_frame; Input.action_press("p1_day"); await wait(0.45); await shot("k15_sturm_tag_warten"); Input.action_release("p1_day")
	await wait(6.0); camp.skip_week(0); Input.action_press("p1_abort"); await wait(0.8); await shot("k16_simulator_woche_beenden"); Input.action_release("p1_abort")

func stacks(a: Array, b: Array) -> void:
	for i in 2: main.camp.progs[i].stack = [a, b][i].duplicate(); main.views[i].hangar.slot = 1

func start() -> void:
	await fresh()
	var M = load("res://scripts/market.gd")
	main.camp.duel = {"kind": "spot", "limit": 2.0, "money": 340, "wissen": 8, "scores": [-1.0, 812.0], "pos": 4000.0}
	main.camp._give_item(1, M.make_unique("komet"))
	var hot := {"uid": "x1", "base": "merkur", "tier": 2, "name": "Triebwerk Merkur „Inferno“", "traits": [{"id": "after", "value": 1.0}]}
	M.register(hot); main.camp.progs[1].items["x1"] = hot
	main.camp.progs[0].pins = [main.camp.weekly(0)[1]["id"]]
	var s = await launch(TWO_STAGES, ["kapsel_l", "schirm", "satellit", "tank_l", "tank_l", "x1", "booster"])
	await wait(0.3); await shot("c1_rampe_angeheftet")
	await tap("p0_ok"); await tap("p1_ok"); await wait(2.0); await shot("c2_start")
	await wait(4.0); await tap("p1_thr_up"); await wait(0.6); await shot("c3_steigen_nachbrenner")
	await tap("p0_ok"); await wait(0.5); await shot("c4_stufentrennung")
	await wait(9.0); await shot("c5_ohne_hilfe")
	Input.action_press("p0_abort"); await wait(0.5); await shot("c6_flug_beenden"); Input.action_release("p0_abort")
	# Schwerer Flug mit den längsten Texten
	for id in ["s_rescue", "s_salvage", "s_zero", "s_station"]:
		if not main.camp.find(id).is_empty(): main.camp.find(id)["req"] = []; main.camp.progs[1].pins.append(id)
	await wait(0.3); await shot("c7_viele_auftraege")

func all() -> void:
	await fresh(4)
	main.camp.duel = {"kind": "light", "limit": 5.0, "money": 340, "wissen": 8, "scores": [3761.0, -1.0], "pos": 0.0}
	main.camp.progs[1].supplies = 3
	var s = await launch(["kapsel", "messgeraet", "beine", "tank_m", "luna"], ["sonde", "greifarm", "satellit", "duesen", "tank_m", "wespe"])
	put(s[0], 0, 0.0, 127000.0, 878.9, 0.0, 0.0); put(s[1], 0, 0.0, 127000.0, 878.9, 0.0, 0.0)
	await wait(1.0); await shot("d1_all"); await wait(3.5); await shot("d1b_all_spaeter")
	s[1].target = "station"
	await tap("p0_map"); await tap("p1_map"); await wait(0.8); await shot("d2_karte")
	# Transfer zum Mond, wie ihn der Bordcomputer ansagt
	var w: float = s[0].window_time(); var a: float = s[0].up_angle() - s[0].speed() / s[0].radius() * w
	s[0].t += w; var v: float = s[0].speed() + s[0].transfer_dv() + 6.0
	put(s[0], 0, 127000.0 * cos(a), 127000.0 * sin(a), v * sin(a), -v * cos(a), a - PI / 2)
	await wait(1.2); await shot("d3_karte_mondflug"); await hold("p0_zoom_in", 1.2); await wait(0.4); await shot("d4_karte_nah")
	await tap("p0_map"); await tap("p1_map")
	near(s[0], "station", -9000.0, 300.0, 60.0); near(s[1], "station", 26.0, -14.0); s[0].sas = 6
	main.views[1].flight.zoom = 0.35; await wait(0.4); await shot("d5_andocken_station")
	near(s[0], "wrack", 12.0, -5.0); near(s[1], "wrack", 14.0, -5.0); main.views[0].flight.zoom = 0.8; main.views[1].flight.zoom = 0.8
	await wait(0.4); await shot("d6_wrack"); await wait(3.6); await shot("d6b_wrack_spaeter")
	for i in 2: s[i].targets = ["mond", "station", "wrack", "notruf"]; near(s[i], "notruf", 11.0, 4.0 if i == 0 else -4.0)
	await wait(0.4); await shot("d7_notruf")
	s[1].targets = ["mond", "station", "wrack"]; s[1].target = "mond"
	put(s[1], 1, 0.0, 40000.0, 210.0, 0.0, 0.0); await tap("p1_map"); await wait(1.0); await shot("d8_mondkarte")

func heim() -> void:
	await fresh(3)
	main.camp.duel = {"kind": "spot", "limit": 2.0, "money": 340, "wissen": 8, "scores": [-1.0, 812.0], "pos": -4000.0}
	var s = await launch(["kapsel", "schirm", "hitzeschild", "tank_m", "luna"], ["kapsel_l", "schirm", "messgeraet", "tank_m", "luna"])
	for i in 2: put(s[i], 0, 0.0, 109000.0, 1150.0, -150.0, PI - 0.1); s[i].heat = [0.45, 0.8][i]
	await wait(0.4); await shot("e1_wiedereintritt")
	for i in 2: s[i].heat = 0.0; s[i].heat_proof = true; put(s[i], 0, 200.0, 100900.0, 4.0, -60.0); s[i].segs[0]["fuel"] = 0.0
	await tap("p0_ok"); await tap("p1_ok"); await wait(4.5); await shot("e2_fallschirm")
	for i in 2: put(s[i], 0, 200.0, 100000.0 + [180.0, 90.0][i], 0.0, -9.0)
	await wait(1.2); await shot("e3_schirm_nah")
	for i in 2: put(s[i], 0, 200.0, 100000.0 + [22.0, 9.0][i], 0.0, -8.0)
	await wait(0.8); await shot("e4_landung")
	await wait(4.5)
	s = await launch(["kapsel", "tank_s", "funke"], TWO_STAGES)
	for i in 2: put(s[i], 0, 60.0, 100000.0 + [25.0, 60.0][i], 6.0, -40.0)
	while s[0].outcome == "": await process_frame
	await wait(0.15); await shot("e5_explosion")

## Gebremster Abstieg: hält den Bremsweg knapp unter der Resthöhe.
func brake(s) -> void:
	s.sas = 2
	var amax: float = Parts.engine_output(s.bottom(), s.levels, s.air())[0] / Parts.total_mass(s.segs) - s.local_gravity()
	s.throttle = 1.0 if s.speed() ** 2 / (2.0 * amax * 0.7) + 8.0 > s.altitude() and s.speed() > 3.0 and s.vertical_speed() < 0.0 else 0.0

func mond() -> void:
	await fresh(3); main.camp.find("moon")["locked"] = true   # sonst endet das Spiel mit der ersten Landung
	var s = await launch(LANDER, ["kapsel_l", "beine", "messgeraet", "tank_l", "luna"])
	put(s[0], 1, 0.0, 25450.0, 0.0, -30.0); put(s[1], 1, 300.0, 25450.0, 0.0, -30.0)
	var marks := {"g1_mond_400m": 400.0, "g2_mond_200m": 200.0, "g3_mond_80m": 80.0, "g4_mond_20m": 20.0}
	while s[0].outcome == "" or s[1].outcome == "":
		for k in s: if k.outcome == "": brake(k)
		await process_frame
		for m in marks.keys():
			if s[0].altitude() < marks[m]: marks.erase(m); await shot(m)
	print("Mond: ", s[0].outcome, " ", s[1].outcome, " Tempo ", snappedf(s[0].impact_speed, 0.1), " ", snappedf(s[1].impact_speed, 0.1))
	await wait(0.5); await shot("g5_mondlandung")

## Zwei echte Flüge ohne gesetzte Zustände: Spieler 1 fliegt hoch und kommt am Schirm zurück, Spieler 2 landet auf dem Mond.
func fluege() -> void:
	await fresh(3); main.camp.find("moon")["locked"] = true
	Engine.time_scale = 4.0
	var s = await launch(["kapsel", "schirm", "messgeraet", "tank_s", "funke", "trenner", "tank_m", "merkur"], ["kapsel", "messgeraet", "beine", "tank_m", "luna", "trenner", "tank_l", "merkur"])
	var open := [true, true]
	home_flight(s[0], open); moon_flight(s[1], open)
	while open[0] or open[1]: await process_frame
	await wait(1.0); await shot("h9_ende")

func home_flight(s, open: Array) -> void:
	await wait(2.0); await tap("p0_ok")
	while Parts.seg_fuel(s.bottom()) > 0.0: await process_frame
	await tap("p0_ok"); await wait(1.0); await shot("h1_zweite_stufe")
	while s.vertical_speed() > 0.0: await process_frame
	await shot("h2_fall")
	while s.altitude() > 6000.0: await process_frame
	await tap("p0_ok")
	for h in [1500.0, 150.0, 12.0]:
		while s.altitude() > h and s.outcome == "": await process_frame
		await shot("h3_schirm_%dm" % int(h))
	while s.outcome == "": await process_frame
	print("Flug 1: ", s.outcome, " mit ", snappedf(s.impact_speed, 0.1), " m/s nach ", int(s.t), " s"); await wait(8.0); open[0] = false

func burn(s, a: float) -> void:
	s.throttle = 1.0; s.ang = a; s.om = 0.0
	if Parts.seg_fuel(s.bottom()) <= 0.0 and s.segs.size() > 1: s.next_stage(); s.throttle = 1.0
	await process_frame

func skip(s, want: String) -> void:
	s.throttle = 0.0; await wait(1.2)
	for k in 12:
		var e: Array = s.next_event()
		if e.is_empty(): break
		await tap("p1_skip")
		while s.skip_left > 0.0: await process_frame
		if e[0].begins_with(want): return
		await wait(1.2)
	print("Flug 2: Ereignis fehlt: ", want)

func moon_flight(s, open: Array) -> void:
	await wait(3.0); await tap("p1_ok")
	while s.orbit()[0] < 27000.0: await burn(s, s.up_angle() - pow(clampf((s.altitude() - 400.0) / 13000.0, 0, 1), 0.6) * deg_to_rad(85))
	s.throttle = 0.0
	while s.vertical_speed() > 4.0: await process_frame
	while s.orbit()[1] < 23000.0: await burn(s, s.up_angle() - PI / 2)
	s.throttle = 0.0; await wait(2.0); await shot("h4_orbit")
	await tap("p1_map"); await skip(s, "Startfenster"); await shot("h5_startfenster")
	while s.orbit()[0] < 1080000.0 and s.delta_v() > 0.0: await burn(s, atan2(s.vy, s.vx))
	await skip(s, "Mondbereich"); await shot("h6_mondbereich")
	while s.orbit()[1] > -15000.0 and s.delta_v() > 0.0: await burn(s, atan2(-s.vy, -s.vx))
	await tap("p1_map"); await skip(s, "Landeanflug"); Engine.time_scale = 2.0
	while s.outcome == "":
		brake(s)
		if s.altitude() < 150.0 and not FileAccess.file_exists(out + "/h7_mondanflug.png"): await shot("h7_mondanflug")
		await process_frame
	print("Flug 2: ", s.outcome, " mit ", snappedf(s.impact_speed, 0.1), " m/s, Rest ", int(s.delta_v()), " m/s"); await wait(0.5); await shot("h8_mond_gelandet"); await wait(5.0); open[1] = false

## Mittlere Bildzeit mit beiden Spielern in der Luft, ohne VSync.
func bildzeit() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await fresh(6)
	var M = load("res://scripts/market.gd")
	for i in 2:
		rich(main.camp.progs[i]); main.camp.progs[i].stack = TWO_STAGES.duplicate()
		for key in M.UNIQUES: main.camp._give_item(i, M.make_unique(key))
	for t in 5:
		for v in main.views: v.hangar.set_tab(t); v.hangar.on_launch = false
		await wait(0.5)
		var t0 := Time.get_ticks_usec(); var n := 0
		while Time.get_ticks_usec() - t0 < 4000000: await process_frame; n += 1
		print("Bildzeit %s: %.3f ms" % [main.views[0].hangar.TABS[t], (Time.get_ticks_usec() - t0) / 1000.0 / n])
	await fresh(3)
	var s = await launch(TWO_STAGES, TWO_STAGES)
	for case in ["Start", "All", "Karte"]:
		for i in 2:
			if case == "Start": s[i].next_stage()
			else: put(s[i], 0, 0.0, 127000.0, 878.9, 0.0, 0.0); main.views[i].flight.show_map = case == "Karte"
		await wait(1.0)
		var t0 := Time.get_ticks_usec(); var n := 0
		while Time.get_ticks_usec() - t0 < 6000000: await process_frame; n += 1
		print("Bildzeit %s: %.3f ms" % [case, (Time.get_ticks_usec() - t0) / 1000.0 / n])
