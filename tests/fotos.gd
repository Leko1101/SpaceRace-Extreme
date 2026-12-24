extends "res://tests/ui.gd"
## Fotografiert alle wichtigen Bildschirme und Flugzustände nach $SHOTS, bei jedem Lauf mit derselben Kampagne.
## Aufruf über tests/fotos.sh. Einzeln: SHOTS=/ordner godot --path . -s tests/fotos.gd -- <gruppe> [ohnepad]
## Gruppen: feinschliff, menues, seltenes, bildschirme, hangar, start, all, heim, mond, fluege, welt, wetter, bahnen, hoehepunkte, folge, bildzeit, bildzeit_hoehepunkte, bildzeit_menues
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

## Zwei komplette Flüge für die Landschaft: Spieler 1 in den Orbit und zurück, Spieler 2 zum Mond. Bilder an festen Höhen.
func welt() -> void:
	await fresh(3); main.camp.find("moon")["locked"] = true
	Engine.time_scale = 4.0
	var s = await launch(["kapsel", "schirm", "hitzeschild", "tank_m", "luna", "trenner", "tank_l", "merkur"], ["kapsel", "messgeraet", "beine", "tank_m", "luna", "trenner", "tank_l", "merkur"])
	var open := [true, true]
	marks_for(s[0], "w1_auf_", [30.0, 1000.0, 3000.0, 7000.0, 12000.0, 20000.0, 26000.0], 1)
	marks_for(s[1], "w4_all_", [90000.0, 300000.0], 1)
	round_trip(s[0], open); moon_flight(s[1], open)
	while s[1].body == 0 and open[1]: await process_frame
	marks_for(s[1], "w5_mond_", [10000.0, 5000.0, 2000.0, 1000.0, 400.0, 200.0, 80.0, 20.0], -1)
	while open[0] or open[1]: await process_frame

func marks_for(s, n: String, list: Array, dir: int) -> void:
	for h in list:
		while s.altitude() * dir < h * dir:
			if s.outcome != "": return
			await process_frame
		await shot(n + str(int(h)))

func round_trip(s, open: Array) -> void:
	print("Hin und zurück: Schub/Gewicht ", snappedf(Parts.engine_output(s.bottom(), s.levels, 1.0)[0] / Parts.total_mass(s.segs) / s.local_gravity(), 0.01), ", dv ", int(s.delta_v()))
	await wait(3.0); await shot("w0_rampe"); await tap("p0_ok")
	while s.orbit()[0] < 27000.0: await burn(s, s.up_angle() - pow(clampf((s.altitude() - 400.0) / 13000.0, 0, 1), 0.6) * deg_to_rad(85))
	s.throttle = 0.0
	while s.vertical_speed() > 4.0: await process_frame
	while s.orbit()[1] < 23000.0: await burn(s, s.up_angle() - PI / 2)
	s.throttle = 0.0; await wait(4.0); await shot("w2_orbit")
	while s.orbit()[1] > 3000.0 and s.delta_v() > 0.0: await burn(s, atan2(-s.vy, -s.vx))
	s.throttle = 0.0; s.sas = 2
	while s.segs.size() > 1: s.next_stage()
	marks_for(s, "w3_ab_", [19000.0, 12000.0, 8000.0, 5000.0, 3000.0, 1000.0, 200.0, 40.0], -1)
	while s.altitude() > 4000.0 and s.outcome == "": await process_frame
	await tap("p0_ok")
	while s.outcome == "": await process_frame
	print("Rückflug: ", s.outcome, " mit ", snappedf(s.impact_speed, 0.1), " m/s, Hitze ", snappedf(s.max_heat, 0.01), " bei ", snappedf(s.ground_pos() / 1000.0, 0.1), " km"); await wait(1.0); await shot("w3_ende"); await wait(8.0); open[0] = false

## Sturm, kleinster und größter Zoom, alle Böden, Ausbau der Station, Hitze, Umrisse je Höhe, Karte in allen Zoomstufen.
func wetter() -> void:
	await fresh(3); main.camp.progs[1].supplies = 4
	var s = await launch(TWO_STAGES, TWO_STAGES)
	for n in ["sturm", "klar"]:
		if n == "sturm": main.camp.events[14] = "sturm"
		else: main.camp.events.erase(14)
		for h in ([0.0, 600.0, 4000.0] if n == "sturm" else [0.0, 40.0, 900.0]):
			for i in 2:
				put(s[i], 0, 0.0, 100000.0 + h, 0.0, 20.0); s[i].grounded = h == 0.0; s[i].ignited = h > 0.0
				main.views[i].flight.zoom = 1.0 if n == "sturm" else [0.02, 4.0][i]; main.views[i].flight.world.fresh = true
			await wait(1.0); await shot("x1_%s_%d" % [n, int(h)])
	for i in 2: main.views[i].flight.zoom = 1.0
	for a in [-3.0, -2.0, -1.4, -0.9, 0.7, 1.2, 1.7, 2.6]:
		for i in 2: s[i].outcome = ""; put(s[i], 0, 100000.0 * sin(a), 100000.0 * cos(a), 0.0, 0.0, PI / 2 - a); s[i].grounded = i == 0; if i == 1: s[i].x *= 1.02; s[i].y *= 1.02
		await wait(0.7); await shot("x2_boden_%d" % int(a * 100.0))
	for h in [1500.0, 5000.0, 8000.0, 10000.0, 15000.0]:
		for i in 2: put(s[i], 0, 0.0, 100000.0 + h, 150.0, 60.0, PI / 2 - 0.5)
		await wait(0.7); await shot("x3_umriss_%d" % int(h))
	for v in [600.0, 850.0, 1150.0]:
		for i in 2: s[i].heat = 0.0; s[i].heat_proof = true; put(s[i], 0, 0.0, 109000.0, v, -120.0, [PI, PI / 2][i])
		await wait(0.3); await shot("x4_hitze_%d" % int(v))
	for m in 5:
		main.camp.progs[1].supplies = m; s[1].heat = 0.0; near(s[1], "station", 26.0, -14.0); s[1].outcome = ""
		main.views[1].flight.zoom = 1.0; await wait(1.2); await shot("x5_station_%d" % m)
	for z in [0.3, 1.0, 3.0, 12.0, 60.0, 400.0]:
		for i in 2: put(s[i], 0, 0.0, 127000.0, 878.9, 0.0); main.views[i].flight.show_map = true; main.views[i].flight.map_zoom = z; main.views[i].flight.map_pan = Vector2(0, -27000.0 if i == 1 else 0.0)
		await wait(1.0); await shot("x6_karte_%d" % int(z * 10.0))
	for z in [1.0, 6.0]:
		for i in 2: put(s[i], 1, 0.0, 40000.0, 160.0, 0.0); main.views[i].flight.map_zoom = z; main.views[i].flight.map_pan = Vector2.ZERO
		await wait(1.0); await shot("x7_mondkarte_%d" % int(z * 10.0))

## Bahnen über Erde und Mond, Zielflaggen auf allen Böden, Glut nach angezeigter Hitze, Tempostreifen neben Regen.
func bahnen() -> void:
	await fresh(3)
	var s = await launch(TWO_STAGES, TWO_STAGES)
	# Ort, Höhe, Tempo quer und nach oben, Zoom
	var maps := {"aufstieg": [0.1, 6000.0, 250.0, 380.0, 1.0], "aufstieg_nah": [0.1, 6000.0, 250.0, 380.0, 8.0], "rueckkehr": [1.2, 40000.0, 640.0, -80.0, 1.0], "rueckkehr_nah": [1.6, 24000.0, 620.0, -150.0, 5.0], "rueckkehr_eis": [2.4, 40000.0, 620.0, -80.0, 2.0]}
	for n in maps:
		var v: Array = maps[n]
		for i in 2:
			var a: float = v[0]; var r: float = 100000.0 + v[1]
			put(s[i], 0, r * sin(a), r * cos(a), v[2] * cos(a) + v[3] * sin(a), -v[2] * sin(a) + v[3] * cos(a), PI / 2 - a); s[i].target = ["mond", "station"][i]
			main.views[i].flight.show_map = true; main.views[i].flight.map_zoom = v[4]
		await wait(1.0); await shot("y1_%s" % n)
	for z in [1.0, 6.0]:
		for i in 2: put(s[i], 1, 0.0, 33000.0, 120.0, -15.0); main.views[i].flight.map_zoom = z
		await wait(1.0); await shot("y2_mond_%d" % int(z))
	for i in 2: main.views[i].flight.show_map = false; main.views[i].flight.zoom = 1.0
	main.camp.duel = {"kind": "spot", "limit": 2.0, "money": 340, "wissen": 8, "scores": [-1.0, 812.0], "pos": 0.0}
	for a in [0.0, 0.7, 1.2, 1.65, 2.35, 3.05]:
		main.camp.duel["pos"] = a * 100000.0 + 8.0
		for c in main.camp.contracts: if c["type"] == "spot": c["pos"] = a * 100000.0 - 9.0; c["holder"] = 0
		for i in 2: s[i].outcome = ""; put(s[i], 0, 100000.0 * sin(a), 100000.0 * cos(a), 0.0, 0.0, PI / 2 - a); s[i].grounded = true
		await wait(1.0); await shot("y3_ziel_%d" % int(a * 100.0))
	for heat in [0.3, 0.47, 0.65, 0.88, 1.16]:
		for i in 2: s[i].heat_proof = true; put(s[i], 0, 0.0, 109000.0, 1050.0, -100.0, [PI, PI - 0.5][i]); s[i].heat = heat
		await wait(0.2); await shot("y4_glut_%d" % roundi(heat * 100.0))
	for storm in 2:
		if storm: main.camp.events[14] = "sturm"
		for v in [[1000.0, 0.0, 100.0], [3000.0, 120.0, 190.0], [7000.0, 350.0, 290.0]]:
			for i in 2: s[i].heat = 0.0; put(s[i], 0, 0.0, 100000.0 + v[0], v[1], v[2], PI / 2 - atan2(v[1], v[2])); main.views[i].flight.world.fresh = true
			await wait(0.5); await shot("y5_%s_%d" % [["klar", "sturm"][storm], int(v[0])])
	main.camp.events.erase(14)
	for i in 2: put(s[i], 0, 0.0, 109000.0, 1050.0, -100.0, PI); s[i].heat = [0.88, 1.16][i]; main.views[i].flight.world.fresh = true
	await series("glut")
	for i in 2: put(s[i], 0, 0.0, 101500.0, [0.0, 300.0][i], 150.0); s[i].heat = 0.0
	await series("streifen")

## Bilder zu festen Zeiten nach diesem Moment. Gespeichert wird erst am Ende, damit nichts stockt.
func burst(n: String, times: Array) -> void:
	var t0 := Time.get_ticks_msec(); var pics: Array = []
	for t in times:
		while Time.get_ticks_msec() - t0 < t * 1000.0: await process_frame
		await RenderingServer.frame_post_draw
		pics.append(root.get_texture().get_image())
	for k in times.size(): pics[k].save_png(out + "/%s_%d.png" % [n, roundi(times[k] * 100.0)])

func both_end(s) -> void:
	while s[0].outcome == "" or s[1].outcome == "": await process_frame

## Explosionen, Zweites Leben, Rauch, Mondstaub und Landung, Abrechnungen, Aufdecken und Sieg.
func hoehepunkte() -> void:
	var M = load("res://scripts/market.gd")
	await fresh(3); main.camp.find("moon")["locked"] = true
	var s = await launch(TWO_STAGES, ["kapsel_l", "schirm", "satellit", "tank_l", "tank_l", "merkur", "booster"])
	await tap("p0_ok"); await tap("p1_ok"); await burst("p0_rampe", [0.3, 1.0, 2.5])
	for i in 2: put(s[i], 0, 0.0, 100000.0 + [5000.0, 9000.0][i], [150.0, 420.0][i], [250.0, 200.0][i], [1.05, 0.45][i]); s[i].throttle = 1.0
	await burst("p0_schnell", [0.8, 1.6])
	for i in 2: put(s[i], 0, 0.0, 100000.0 + [30.0, 40.0][i], [4.0, 30.0][i], -45.0)
	await both_end(s); await burst("p1_aufschlag", [0.03, 0.15, 0.3, 0.6, 1.2]); await wait(1.5); await shot("p7_absturz")
	s = await launch(TWO_STAGES, ["kapsel_l", "schirm", "messgeraet", "tank_l", "merkur"])
	for i in 2: put(s[i], 0, 0.0, 109000.0, 1150.0, -150.0, PI); s[i].heat = 0.96
	await both_end(s); await burst("p2_vergluehen", [0.03, 0.15, 0.3, 0.6, 1.2]); await wait(1.0)
	s = await launch(LANDER, ["kapsel_l", "beine", "messgeraet", "tank_l", "luna"])
	for i in 2: put(s[i], 1, [0.0, 300.0][i], 25040.0, [3.0, 25.0][i], -40.0)
	await both_end(s); await burst("p3_mondabsturz", [0.03, 0.15, 0.3, 0.6, 1.2]); await wait(1.0)
	var life := {"uid": "x9", "base": "tank_s", "tier": 2, "name": "Tank S „Katze“", "traits": [{"id": "life", "value": 1.0}]}
	M.register(life)
	for i in 2: main.camp.progs[i].items["x9"] = life
	s = await launch(["kapsel", "x9", "funke"], ["kapsel", "x9", "funke"])
	put(s[0], 0, 0.0, 109000.0, 1150.0, -150.0, PI); s[0].heat = 0.97; put(s[1], 0, 0.0, 100030.0, 0.0, -30.0); s[1].max_alt = 3000.0
	while s[1].outcome == "": await process_frame
	await burst("p4_leben", [0.05, 0.3, 0.7]); await wait(1.5); await hold("p0_abort", 1.2); await wait(0.3); await shot("p7_leben_abbruch")
	s = await launch(LANDER, ["kapsel_l", "beine", "messgeraet", "tank_l", "luna"])
	put(s[0], 1, 0.0, 25090.0, 0.0, -12.0); put(s[1], 1, 300.0, 25090.0, 0.0, -12.0)
	var low := true
	while s[0].outcome == "" or s[1].outcome == "":
		for k in s: if k.outcome == "": brake(k)
		await process_frame
		if low and s[0].altitude() < 9.0: low = false; await shot("p5_mondstaub")
	await burst("p6_gelandet", [0.1, 0.4, 0.9, 1.3]); await wait(1.2); await shot("p7_mond")
	# Abrechnungen: Erfolg, Abbruch, sehr viele Zeilen
	await fresh(3); main.camp.find("moon")["locked"] = true
	s = await launch(["kapsel", "schirm", "messgeraet", "tank_m", "funke"], TWO_STAGES)
	put(s[0], 0, 0.0, 121000.0, 0.0, 10.0); await wait(0.3); put(s[0], 0, 0.0, 100001.0, 0.0, -3.0); await hold("p1_abort", 1.2); await wait(1.6); await shot("p7_erfolg_abbruch")
	var many: Array = []
	for m in Parts.MILESTONES: many.append(["Erstmals: " + m["name"], "+%d €" % m["money"]])
	many.append_array([["Nachschub für die Station", "+1080 €  +40 Wissen"], ["Duell: Leichtgewicht", "104512 m"], ["Wette auf Einmal rum und zurück", "-150 €"], ["Triebwerk Merkur „Inferno“", "Zweites Leben verbraucht"], ["Fundstück im Schrott", "Triebwerk Titan „Donnerkeil“"], ["Zusatzbooster „Kleiner Riese“", "verloren"], ["Tank L „Eiserne Jungfrau“", "geborgen!"]])
	for i in 2: main.views[i].result_lines = many if i == 0 else many + many.slice(0, 10)
	for i in 2: if "earned" in main.views[i]: main.views[i].earned = many_sum(main.views[i].result_lines)
	await wait(0.1); await shot("p7_viele_zeilen")
	# Aufdecken: Zuschlag, Gleichstand, niemand
	await fresh(5); var camp = main.camp
	for i in 2: rich(camp.progs[i])
	camp.offers[0]["bids"] = [450, 620]; camp.offers[1]["bids"] = [900, 900]
	camp.duel["scores"] = [3761.0, 812.0]; camp.progs[0].sats = 2; camp.progs[0].sat_orbits = [[0, 30000.0, 1.0], [0, 60000.0, 1.0]]
	camp.skip_week(0); camp.skip_week(1)
	while main.state != "bericht": await process_frame
	await burst("p8_aufdecken", [0.6, 1.4, 1.7, 2.6, 5.0, 9.0])
	# Sieg aus einer echten Landung
	await fresh(9); camp = main.camp
	for i in 2: rich(camp.progs[i]); camp.progs[i].flights = [31, 28][i]; camp.progs[i].best_alt = [1.2e6, 381000.0][i]; camp.progs[i].earned = [14250, 11830][i]; camp.progs[i].sats = 3 - i; camp.progs[i].supplies = 2 * i
	for id in ["s_weather", "s_back", "s_space", "s_orbit", "s_sat"]: camp.find(id)["done"] = [2, 3 if id != "s_sat" else 0]
	for id in ["s_probe", "s_mret"]: camp.find(id)["done"] = [2, 0]
	main.play_time = 8040.0; camp.clocks[1] = 63.0
	main.camp.progs[0].stack = LANDER.duplicate(); main.views[0].launch(); await wait(0.1)
	var l = main.views[0].ship; put(l, 1, 0.0, 25030.0, 0.0, -8.0)
	while l.outcome == "": brake(l); await process_frame
	await burst("p9_sieg", [1.0, 4.5, 6.5, 9.0]); print("Zustand ", main.state, " Sieger ", camp.winner)

## Vier direkt aufeinanderfolgende Bilder je Zustand, um Flackern und Springen zu finden.
func folge() -> void:
	await fresh(3)
	var s = await launch(TWO_STAGES, TWO_STAGES)
	var cases := {"start": [60.0, 0.0, 40.0], "wolken": [2500.0, 60.0, 180.0], "schnell": [9000.0, 500.0, 300.0], "rand": [18000.0, 800.0, 60.0], "orbit": [60000.0, 760.0, 0.0], "boden_quer": [80.0, 90.0, 0.0], "eintritt": [9000.0, 900.0, -200.0]}
	for n in cases:
		var v: Array = cases[n]
		for i in 2: s[i].outcome = ""; s[i].heat = 0.2; s[i].heat_proof = true; put(s[i], 0, 0.0, 100000.0 + v[0], v[1], v[2]); main.views[i].flight.zoom = [1.0, 0.05][i]; main.views[i].flight.cam_scale = 0.0
		await series(n)
	for warp in ["zeitraffer", "karte", "karte_nah"]:
		for i in 2: put(s[i], 0, 0.0, 160000.0, 783.0, 0.0); s[i].hold_warp = true; main.views[i].flight.show_map = warp != "zeitraffer"; main.views[i].flight.map_zoom = 40.0 if warp == "karte_nah" else 1.0
		Input.action_press("p0_hold"); Input.action_press("p1_hold"); await series(warp); Input.action_release("p0_hold"); Input.action_release("p1_hold")
	for i in 2: main.views[i].flight.show_map = false; put(s[i], 1, 0.0, 25000.0 + [300.0, 6000.0][i], 20.0, -20.0)
	await series("mond")

func series(n: String) -> void:
	await wait(0.6)
	var pics: Array = []
	for k in 4:
		await RenderingServer.frame_post_draw
		pics.append(root.get_texture().get_image())
	for k in 4: pics[k].save_png(out + "/z_%s_%d.png" % [n, k])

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
	var states := {"Start": [0, 5.0, 0.0, 1.0], "Wolken": [0, 2500.0, 120.0, 1.0], "Weit gezoomt": [0, 900.0, 30.0, 0.05], "Rand": [0, 15000.0, 600.0, 1.0], "Eintritt": [0, 9000.0, 1100.0, 1.0], "All": [0, 27000.0, 878.9, 1.0], "Karte": [0, 27000.0, 878.9, 1.0], "Karte nah": [0, 27000.0, 878.9, 1.0], "Mond hoch": [1, 6000.0, 150.0, 1.0], "Mond tief": [1, 300.0, 5.0, 1.0], "Mondkarte": [1, 15000.0, 160.0, 1.0]}
	for case in states:
		var v: Array = states[case]
		for i in 2:
			main.views[i].flight.show_map = "arte" in case; main.views[i].flight.map_zoom = 30.0 if "nah" in case else 1.0
			main.views[i].flight.zoom = v[3]; s[i].heat_proof = true; s[i].ignited = true
		var t0 := Time.get_ticks_usec(); var n := 0; var spent := 0
		while spent < 3000000:
			for i in 2: put(s[i], v[0], 0.0, [100000.0, 25000.0][v[0]] + v[1] + fmod(n, 60.0) * 0.1, v[2], -20.0 if v[0] == 1 else 1.0); s[i].outcome = ""
			await process_frame; n += 1
			if n == 40: t0 = Time.get_ticks_usec()
			if n > 40: spent = Time.get_ticks_usec() - t0
		print("Bildzeit %s: %.2f ms" % [case, spent / 1000.0 / (n - 40)])

## Bildzeit in den schlimmsten Momenten: je zehnmal auslösen und die ersten anderthalb Sekunden messen.
func bildzeit_hoehepunkte() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for case in ["beide explodieren", "beide verglühen", "beide landen mit Staub"]:
		var all: Array = []
		for k in 5:
			await fresh(3); main.camp.find("moon")["locked"] = true
			var s = await launch(["kapsel_l", "schirm", "satellit", "tank_l", "tank_l", "merkur", "trenner", "tank_xl", "titan", "booster", "booster"], ["kapsel_l", "schirm", "satellit", "tank_l", "tank_l", "merkur", "trenner", "tank_xl", "titan", "booster", "booster"]) if "explo" in case or "glüh" in case else await launch(LANDER, LANDER)
			for i in 2:
				if "glüh" in case: put(s[i], 0, 0.0, 109000.0, 1150.0, -150.0, PI); s[i].heat = 0.99
				elif "explo" in case: put(s[i], 0, 0.0, 100010.0, 0.0, -45.0)
				else: put(s[i], 1, 0.0, 25012.0, 0.0, -8.0)
			while s[0].outcome == "" or s[1].outcome == "":
				if "Staub" in case:
					for x in s: if x.outcome == "": brake(x)
				await process_frame
			var last := Time.get_ticks_usec(); var spent := 0
			while spent < 1400000:
				await process_frame
				var now := Time.get_ticks_usec(); all.append((now - last) / 1000.0); spent += now - last; last = now
			while main.views[0].mode == "flug" or main.views[1].mode == "flug": await process_frame
		report_times(case, all)
	main.camp.winner = 0; await wait(4.0)
	var all: Array = []; var last := Time.get_ticks_usec()
	while all.size() < 3000: await process_frame; var now := Time.get_ticks_usec(); all.append((now - last) / 1000.0); last = now
	report_times("Siegbild mit Feuerwerk", all)

func report_times(n: String, all: Array) -> void:
	all.sort()
	print("Bildzeit %s: im Mittel %.2f ms, 99 von 100 unter %.2f ms, längstes %.2f ms" % [n, all.reduce(func(a, b): return a + b) / all.size(), all[int(all.size() * 0.99)], all[-1]])

## Summe der Zeilen, damit gestellte Abrechnungen dasselbe zeigen wie echte.
func many_sum(lines: Array) -> Array:
	var sum := [0, 0]
	for l in lines:
		var a: Array = load("res://scripts/result.gd").amounts(l[1])
		if not a.is_empty(): sum[0] += a[0]; sum[1] += a[1]
	return sum

## Titel, Pause, Nachfrage, Steuerung und Auftragsvergabe in allen Stufen, mit fester Kampagne.
func menues() -> void:
	var m = main.menu
	await wait(1.0); await shot("q0_titel_leer")
	main.camp = Campaign.new(5); main.play_time = 2820.0; main.camp.week = 3; main.save_game(); main.has_save = true
	m.open("titel"); await wait(0.3); await shot("q1_titel")
	m.open("neu"); await wait(0.2); await shot("q2_neu_titel")
	m.open("steuerung"); await wait(0.2); await shot("q3_steuerung")
	var had: int = C.pad; C.pad = -1; C.setup(); m.open("steuerung"); await wait(0.2); await shot("q3_steuerung_ohnepad"); m.open("titel"); await wait(0.2); await shot("q1_titel_ohnepad"); C.pad = had; C.setup()
	await fresh(3); main.play_time = 2820.0
	main.views[0].hangar.set_tab(3); main.views[1].hangar.set_tab(2); await wait(0.1)
	await tap("p0_menu"); await wait(0.3); await shot("q4_pause")
	main.save_game(); main._keep_backup(); main.play_time = 60.0; main.save_game(); main.play_time = 2820.0
	main.write_save(main.slot_path(1))
	m.open("neu"); await wait(0.2); await shot("q5_neu_pause")
	m.open("speichern"); await wait(0.2); await shot("q6_speichern")
	m.open("laden"); await wait(0.2); await shot("q7_laden")
	m.open("pause", "Controller getrennt: wieder einschalten und weiterspielen"); await wait(0.2); await shot("q4_pause_hinweis")
	main.resume(); await wait(0.2)
	for w in [1, 4, 9]:
		await fresh(w, false); var camp = main.camp
		for i in 2: rich(camp.progs[i])
		camp.progs[1].levels = {"rampe": 1, "tank_m": 1}; main.draft.open()
		var first: int = camp.picker(); await wait(0.6); await shot("r%d_wahl_a" % w)
		await tap("p%d_ok" % first); await wait(0.6); await shot("r%d_wahl_b" % w)
		await tap("p%d_down" % (1 - first)); await tap("p%d_ok" % (1 - first)); await wait(0.6); await shot("r%d_wahl_c" % w)
		if w == 9:
			for k in 2: camp.pick(camp.picker(), "")
			main.draft._next()
		while camp.picker() >= 0: camp.pick(camp.picker(), camp.weekly(-1)[0]["id"])
		if camp.draft["stage"] != "gebote": continue
		main.draft._next(); await wait(0.4); await tap("p0_right"); await tap("p1_right"); await tap("p1_left"); await tap("p1_left"); await wait(0.1); await shot("r%d_gebote" % w)
		Input.action_press("p1_ok"); await wait(0.1); await shot("r%d_gebote_zeigen" % w); Input.action_release("p1_ok"); await process_frame
		main.draft.finish_bids(0); await wait(0.1); await shot("r%d_warten" % w)
		main.draft.finish_bids(1); await wait(1.3); await shot("r%d_ergebnis" % w)

## Bildzeit auf Titelbild, Pause, Steuerung und Vergabe. Dazu aufeinanderfolgende Titelbilder: Nichts darf springen.
func bildzeit_menues() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await wait(1.5)
	var last: Image; var most := 0.0; var jump := 0
	for k in 30:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		if last != null:
			var m := img.compute_image_metrics(last, true)
			most = maxf(most, m["mean"]); jump = maxi(jump, int(m["max"]))
		last = img
	print("Titelbild, 30 Bilder nacheinander: mittlerer Unterschied höchstens %.4f von 255, größter Sprung eines Punktes %d" % [most, jump])
	for page in ["titel", "pause", "neu", "steuerung", "Wahl", "Gebote", "Ergebnis"]:
		if page == "pause": await fresh(9); main.pause_game()
		elif page == "Wahl": await fresh(9, false)
		elif page == "Gebote":
			while main.camp.picker() >= 0: main.camp.pick(main.camp.picker(), main.camp.weekly(-1)[0]["id"])
			main.draft._next()
		elif page == "Ergebnis":
			for p in 2: main.draft.finish_bids(p)
		if page in ["neu", "steuerung"]: main.menu.open(page)
		await wait(0.5)
		var all: Array = []; var t := Time.get_ticks_usec(); var spent := 0
		while spent < 2500000:
			await process_frame
			var now := Time.get_ticks_usec(); all.append((now - t) / 1000.0); spent += now - t; t = now
		report_times(page, all)

## Seltene Zustände für den Rundgang: Wochenende ohne Auktion, Hinweise für Anfänger, Fehlermeldungen, Simulator, Sieg für beide.
func seltenes() -> void:
	await fresh(1); await shot("s01_anfang")
	for v in main.views: v.hangar.set_tab(3)
	await wait(0.1); await shot("s02_markt_woche1")
	for v in main.views: v.hangar.set_tab(4)
	await wait(0.1); await shot("s03_schmiede_leer")
	for v in main.views: v.hangar.set_tab(1); v.hangar.lab_cursor = 3
	await tap("p0_ok"); await tap("p1_ok"); await wait(0.1); await shot("s04_zu_wenig_geld")
	for v in main.views: v.hangar.set_tab(0); v.prog.stack = ["kapsel", "tank_m"]; v.reset()
	await wait(0.1); await tap("p0_start"); await tap("p1_start"); await wait(0.1); await shot("s05_kein_triebwerk")
	await fresh(1); main.camp.skip_week(0); await wait(0.3); await shot("s06_woche_vorbei")
	await tap("p0_start"); await tap("p0_start"); await wait(0.4); await shot("s07_simulator")
	await tap("p0_ok"); await wait(2.0); await shot("s08_simulator_flug")
	await fresh(1); main.camp.skip_week(0); main.camp.skip_week(1); await wait(0.6)
	while not main.report_view.done(): await process_frame
	await wait(0.4); await shot("s09_bericht_ohne_gebote")
	for p in 2:
		await fresh(6); main.camp.winner = p; await wait(3.0); await shot("s1%d_sieg" % p)

## Die fünf kleinen Stellen: Kartenhilfe, Taste X, lange Auftragsnamen, Meldungen neben dem Ergebnis, Bericht ohne Gebote.
func feinschliff() -> void:
	await fresh(6); var camp = main.camp
	for i in 2: rich(camp.progs[i]); camp.progs[i].money = 12450; camp.progs[i].levels["sponsoren"] = 3
	for c in camp.contracts:
		if c["expires"] == 0 and c["id"] != "moon": camp.progs[0].pins.append(c["id"])
	for id in ["s_space", "s_orbit", "s_station", "s_wreck", "s_sat", "s_flyby"]: camp.find(id)["done"] = [2, 3]
	camp.change_bet(0, "s_rescue", 1)
	for v in main.views: v.hangar.set_tab(2)
	await wait(0.2); await shot("t3_brett_viele")
	for v in main.views: v.hangar.set_tab(0); v.hangar.on_launch = false; v.hangar.in_palette = true
	await wait(0.1); await shot("t2_taste_x")
	await fresh(3); var s = await launch(TWO_STAGES, TWO_STAGES)
	for i in 2: put(s[i], 0, 0.0, 127000.0, 878.9, 1.0); main.views[i].flight.show_map = true
	await wait(0.6); await shot("t1_kartenhilfe")
	await fresh(); s = await launch(["kapsel", "tank_s", "funke"], TWO_STAGES)
	put(s[0], 0, 0.0, 100001.0, 0.0, -40.0); put(s[1], 0, 0.0, 100001.0, 0.0, -2.0); s[1].max_alt = 23000.0
	await wait(3.0); await shot("t4_ergebnis_meldungen")
	await fresh(1); main.camp.skip_week(0); main.camp.skip_week(1); await wait(0.6)
	while not main.report_view.done(): await process_frame
	await wait(0.4); await shot("t5_bericht_ohne_gebote")
	for n in [2, 3]:
		await fresh([3, 6][n - 2])
		for i in 2: rich(main.camp.progs[i]); main.camp.progs[i].add_sat(0, 26000.0); main.camp.progs[i].supplies = 4
		if n == 3: main.camp.progs[0].earned = 9000; main.camp.offers[0]["bids"] = [0, 900]
		main.camp.skip_week(0); main.camp.skip_week(1); await wait(0.6); await shot("t6_bericht_%d_anfang" % n)
		while not main.report_view.done(): await process_frame
		await wait(0.4); await shot("t6_bericht_%d" % n)
	await fresh(3)
	for i in 2: main.camp.progs[i].money = 900; main.camp.progs[i].wissen = 18; main.camp.progs[i].levels = {"rampe": 1, "tank_m": 1}; main.views[i].hangar.set_tab(1); main.views[i].hangar.lab_cursor = 3
	main.camp.offers[0]["bids"] = [800, 0]; await wait(0.2); await shot("t7_labor_gebot")
	await tap("p0_ok"); await wait(0.1); await shot("t8_labor_abgelehnt")
	C.pad = 0; C.setup(); for v in main.views: v.hangar.set_tab(0); v.hangar.on_launch = false; v.hangar.in_palette = true; v.messages.list.clear()
	await wait(0.2); await shot("t9_controller")
	C.pad = -1; C.setup(); await fresh(3)
	for i in 2: main.camp.progs[i].money = 900; main.views[i].hangar.set_tab(2)
	main.camp.offers[0]["bids"] = [880, 0]; await tap("p0_right"); await wait(0.2); await shot("t10_wette_gebot")
	# Volle Woche: drei Auktionen mit Geboten von beiden, alle Einnahmezeilen
	await fresh(6)
	for i in 2:
		rich(main.camp.progs[i])
		for k in 3: main.camp.progs[i].add_sat(0, 26000.0 + 500.0 * k)
		main.camp.progs[i].supplies = 4
	main.camp.progs[0].earned = 9000
	main.camp.offers[0]["bids"] = [650, 900]; main.camp.offers[1]["bids"] = [1200, 1200]; main.camp.offers[2]["bids"] = [2100, 1500]
	main.camp.skip_week(0); main.camp.skip_week(1); await wait(0.6)
	await shot("t11_bericht_voll_anfang")
	while not main.report_view.done(): await process_frame
	await wait(0.4); await shot("t11_bericht_voll")
	await fresh(3); main.camp.offers = []; main.camp.skip_week(0); main.camp.skip_week(1); await wait(0.6)
	while not main.report_view.done(): await process_frame
	await wait(0.4); await shot("t12_bericht_ohne_auktion")
	# Das vollste Brett: zwei gewählte und zwei ersteigerte Wochenaufträge, zwölf Meilensteine
	await fresh(6)
	for i in 2: rich(main.camp.progs[i]); main.camp.progs[i].money = 12450; main.camp.progs[i].levels["sponsoren"] = 3
	var free: Array = main.camp.contracts.filter(func(c): return c["expires"] > 0)
	for k in free.size(): free[k]["holder"] = int(k > 3)
	for id in ["s_space", "s_orbit", "s_station", "s_wreck", "s_sat", "s_flyby"]: main.camp.find(id)["done"] = [2, 3]
	for v in main.views: v.hangar.set_tab(2)
	await wait(0.2); await shot("t13_brett_vier")
