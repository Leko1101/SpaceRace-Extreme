extends SceneTree
## Bedient Besprechung, Bauplatz, Besatzung und Andocken mit Tastatur, Maus und Controller. Endet mit 1 bei Fehlern.
## Aufruf: XDG_DATA_HOME=$(mktemp -d) godot --path . -s tests/station.gd   (braucht einen Bildschirm; mit SHOTS=/ordner entstehen Bilder)
## Teile einzeln: -- besprechung, bauplatz, besatzung, mondbasis, andocken
const Campaign = preload("res://scripts/campaign.gd")
const Station = preload("res://scripts/projects/station.gd")
const Moonbase = preload("res://scripts/projects/moonbase.gd")
const Parts = preload("res://scripts/parts.gd")
const Views = preload("res://scripts/views/index.gd")
const Crew = preload("res://scripts/crew.gd")
const Ship = preload("res://scripts/ship.gd")
const Docking = preload("res://scripts/docking.gd")
const Flight = preload("res://scripts/flight.gd")
const C = preload("res://scripts/controls.gd")
var main
var errors := 0
var checks := 0

func _initialize() -> void:
	create_timer(280.0, true, false, true).timeout.connect(func() -> void: print("FEHLER: Zeitgrenze"); quit(1))
	run()
func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond: errors += 1; print("FEHLER: ", what)
func frame(n := 1) -> void:
	for i in n: await process_frame
func wait(s: float) -> void: await create_timer(s).timeout; await process_frame
func shot(n: String) -> void:
	if OS.get_environment("SHOTS") == "": return
	await frame(3); await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + n + ".png")

## Echter Tastendruck: Spieler 1 mit der Tastatur, Spieler 2 mit Controller oder Ersatztaste.
func press(p: int, action: String) -> void:
	for down in [true, false]:
		var e: InputEvent
		if p == 1 and C.has_pad() and C.PAD_BUTTONS.has(action): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]
		else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]
		e.pressed = down; Input.parse_input_event(e); await frame(2)
func click(c: Control, at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down
		e.position = root.get_final_transform() * c.get_global_transform() * at; root.push_input(e)
	await frame(2)

func fresh(seed_value := 7) -> void:
	main._close_menu(); main.camp = Campaign.new(seed_value)
	for v in main.views: v.camp = main.camp; v.reset(); v.messages.list.clear()
func begin() -> void:
	main.camp.decide()
	for p in 2: main.camp.agree(p)
	main._start(); await wait(0.2)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main); await wait(0.5)
	print("Controller: ", C.has_pad())
	var parts: Array = OS.get_cmdline_user_args()
	for part in (parts if not parts.is_empty() else ["besprechung", "bauplatz", "besatzung", "mondbasis", "andocken"]):
		var before := errors; await call(part); print(part, ": ", errors - before, " Fehler")
	print("%d Prüfungen, %d Fehler" % [checks, errors]); quit(1 if errors > 0 else 0)

## Leute abwechselnd aussuchen, dann das Projekt wählen. Wer nicht dran ist, bewegt nichts.
func besprechung() -> void:
	fresh(); main._start(); await wait(0.4)
	var draft = main.draft; ok(main.state == "auswahl" and main.camp.plan["stage"] == "leute", "Spiel beginnt nicht mit den Leuten"); await shot("s1_leute")
	await press(1, "ok"); ok(main.camp.team.crew.members.is_empty(), "Spieler 2 drängelt vor")
	await press(0, "right"); await press(0, "ok"); ok(main.camp.team.crew.members == ["emeka"], "Tastatur wählt falsch: %s" % [main.camp.team.crew.members])
	await press(1, "ok"); ok(main.camp.team.crew.members.size() == 2 and main.camp.plan["turns"][0] == 0, "Controller wählt nicht")
	await frame(2); await click(draft, draft.hits[3][0].get_center()); ok(main.camp.team.crew.members.size() == 3 and "sanna" in main.camp.team.crew.members, "Maus wählt nicht"); await shot("s2_leute_letzter")
	main.save_game(); main.load_slot(main.SAVE_PATH); await wait(0.4); ok(main.state == "auswahl" and main.camp.team.crew.members.size() == 3 and main.camp.plan["turns"] == [1], "Mitten in der Auswahl geladen: %s" % main.camp.plan)
	draft.cursors[1] = 5; await press(1, "ok"); await wait(0.4); ok(main.camp.plan["stage"] == "planung" and main.camp.team.crew.members.size() == 4, "Danach kommen nicht die Aufträge"); await shot("s3_auftraege")
	var before: Array = main.camp.taken().duplicate(); ok(before.is_empty(), "Der letzte Druck nimmt schon einen Auftrag")
	fresh(); main.camp.decide(); main.camp.find("s_orbit")["done"] = 1; main.camp.week = 2; main.camp._plan_week(); main._start(); await wait(0.4)
	ok(main.camp.plan["stage"] == "projekt", "Keine Projektwahl"); draft.cursors = [0, 0] as Array[int]
	await press(0, "right"); await press(0, "ok"); await press(1, "right"); await press(1, "right"); await shot("s4_projekt")
	ok(main.camp.plan["votes"] == ["industrie", ""] and main.camp.team.station.project.is_empty(), "Eine Stimme reicht schon")
	await press(1, "ok"); await wait(0.4); ok(main.camp.team.station.project.get("kind", "") == "industrie" and main.camp.plan["stage"] == "planung", "Bei Uneinigkeit gilt nicht die Leitung")

func with_project(kind := "forschung") -> void:
	fresh(); main.camp.decide(); main.camp.find("s_orbit")["done"] = 1; main.camp.week = 3; main.camp._plan_week(); main.camp.decide(kind); await begin()
	main.camp.team.money = 9000; main.camp.team.wissen = 200
	for id in ["fracht", "tank_l", "merkur", "luna", "trenner", "schirm"]: main.camp.team.levels[id] = 1
	main.camp.team.levels["rampe"] = 3; main.camp.team.levels["computer"] = 3

func yards() -> Array: return [main.views[0].hangar.yard, main.views[1].hangar.yard]

## Einzeichnen, bauen, versetzen, benennen und streichen, mit beiden Eingaben und beiden gleichzeitig.
func bauplatz() -> void:
	await with_project(); var st: Station = main.camp.team.station; var y := yards()
	for v in main.views: v.hangar.set_tab(5)
	await wait(0.1); await shot("t1_leer")
	await press(0, "left"); await press(0, "ok"); ok(y[0].mode == "wahl", "Kein Modul zur Wahl"); await shot("t2_wahl")
	ok(y[0].preview().size() == 2 and st.modules.size() == 1, "Vorschau ändert schon etwas")
	await press(0, "ok"); ok(st.at(Vector2i(2, 2)).get("type", "") == "solar", "Solar nicht eingezeichnet")
	await press(1, "up"); await press(1, "ok"); await press(1, "right"); await press(1, "right"); await press(1, "ok"); ok(st.at(Vector2i(3, 1)).get("type", "") == "labor", "Controller zeichnet nicht: %s" % [st.modules])
	# Beide wollen im selben Bild dasselbe Feld
	for i in 2: y[i].at = Vector2i(4, 2); y[i].mode = "raster"
	await press(0, "ok"); await press(1, "ok"); y[0].pick = 3; y[1].pick = 4
	for a in ["p0_ok", "p1_ok"]: Input.action_press(a)
	await frame(1)
	for a in ["p0_ok", "p1_ok"]: Input.action_release(a)
	await frame(3); ok(st.modules.size() == 4 and st.at(Vector2i(4, 2))["type"] == "dock", "Zwei Module auf einem Feld: %s" % st.modules.size())
	# Bauen, Name, Farbe über das Menü
	y[0].mode = "raster"; y[0].at = Vector2i(4, 2); var money: int = main.camp.team.money; await press(0, "ok"); ok(y[0].mode == "menue", "Kein Menü"); await shot("t3_menue"); await press(0, "ok"); ok(st.is_ready("m3") and main.camp.team.money == money - st.TYPES["dock"]["cost"], "Bauen über das Menü")
	ok("m3" in main.views[1].hangar.palette_rows()[-1][1], "Modul fehlt beim anderen in der Werkstatt")
	y[1].mode = "raster"; y[1].at = Vector2i(3, 1); await press(1, "ok"); y[1].button = 2; await press(1, "ok"); ok(y[1].mode == "name", "Namen ändern geht nicht: %s" % y[1].mode); await press(1, "up"); await shot("t4_name"); await press(1, "ok"); ok(st.at(Vector2i(3, 1))["name"] == "KABOR", "Name falsch: %s" % st.at(Vector2i(3, 1))["name"])
	# Mit der Maus: Feld wählen, nochmal klicken, versetzen
	var h = main.views[0].hangar; y[0].mode = "raster"; y[0].at = Vector2i(0, 0); await frame(3)
	var field := func(c: Vector2i) -> Vector2: return Vector2(12, h.TOP) + (Vector2(c) + Vector2(0.5, 0.5)) * 52.0
	await click(h, field.call(Vector2i(2, 2))); ok(y[0].at == Vector2i(2, 2) and y[0].mode == "raster", "Klick wählt nicht"); await click(h, field.call(Vector2i(2, 2))); ok(y[0].mode == "menue", "Zweiter Klick öffnet nicht")
	y[0].button = 1; await press(0, "ok"); ok(y[0].mode == "greifen", "Versetzen beginnt nicht"); await frame(2); await click(h, field.call(Vector2i(3, 3))); ok(not st.at(Vector2i(3, 3)).is_empty() and st.at(Vector2i(2, 2)).is_empty(), "Maus versetzt nicht")
	y[0].mode = "raster"; y[0].at = Vector2i(3, 3); await press(0, "ok"); y[0].button = y[0].actions().size() - 1; await press(0, "ok"); ok(st.at(Vector2i(3, 3)).is_empty(), "Streichen geht nicht")
	grown(st); await frame(3); y[0].at = Vector2i(3, 1); y[1].at = Vector2i(4, 3); y[1].mode = "wahl"; y[1].pick = 5; await shot("t5_gross")
	y[1].mode = "greifen"; y[1].held = "m3"; y[1].at = Vector2i(1, 2); y[0].at = Vector2i(3, 2); await press(0, "ok"); await shot("t6_greifen_kern")

func grown(st: Station) -> void:
	st.modules = st.modules.slice(0, 1); st.count = 0
	for l in [["solar", 2, 2], ["labor", 3, 1], ["dock", 4, 2], ["werk", 5, 2], ["wohnen", 2, 1], ["sternwarte", 4, 1], ["garten", 1, 1], ["solar", 3, 3], ["tank", 5, 1]]: st.add(l[0], Vector2i(l[1], l[2]))
	for i in 6: st.find("m%d" % (i + 1))["state"] = "gebaut"
	st.find("m1")["color"] = 1; st.find("m2")["color"] = 4; st.find("m5")["color"] = 2; st.manual = 2
	main.camp.build_module(0, "m7")

func besatzung() -> void:
	await with_project(); grown(main.camp.team.station); var crew: Crew = main.camp.team.crew
	for v in main.views: v.hangar.set_tab(6)
	await wait(0.1); await shot("u1_besatzung")
	await press(0, "ok"); ok(main.views[0].hangar.roster.mode == "arbeit", "Keine Aufgaben zur Wahl"); await press(0, "down"); await press(0, "ok"); ok(crew.jobs[crew.members[0]] in ["flug0", "flug1"], "Einteilen mit Tastatur: %s" % crew.jobs)
	await press(1, "down"); await press(1, "down"); await press(1, "ok")
	while main.views[1].hangar.roster.options(crew.members[2])[main.views[1].hangar.roster.job][0] != "m2": await press(1, "down")
	await shot("u2_aufgaben"); await press(1, "ok"); ok(crew.jobs[crew.members[2]] == "m2", "Einteilen mit Controller: %s" % crew.jobs)
	var h = main.views[0].hangar; await frame(3); await click(h, h.hits[7 + 3][0].get_center()); ok(h.roster.cursor == 3 and h.roster.mode == "arbeit", "Maus öffnet Person nicht: %s" % h.roster.cursor)
	for id in Crew.PEOPLE: crew.join(id)
	crew.xp[crew.members[1]]["flug"] = 3; h.roster.mode = "liste"; h.roster.cursor = 1; crew.rest[crew.members[4]] = 9; await press(0, "ok"); ok(h.roster.mode == "lernen", "Lernen geht nicht auf"); await shot("u3_lernen_alle")
	await press(0, "down"); await press(0, "ok"); ok(crew.picks[crew.members[1]]["flug"] == ["sparsam"], "Gelernt: %s" % crew.picks[crew.members[1]])

## Derselbe Editor mit den Regeln der Mondbasis: umschalten, einzeichnen mit Tastatur und Controller, Leute mit Waren einteilen.
func mondbasis() -> void:
	Parts.moon = true
	await with_project(); var camp = main.camp; var base: Moonbase = camp.team.base; var y := yards(); grown(camp.team.station)
	for k in camp.team.projects: ok(Views.FILES.has(k) and Views.of(k).rows().size() <= 7 and Views.of(k).words().has_all(["plan", "bereit", "gebaut", "unterwegs", "line", "line_off", "line_done", "blocked"]), "Ansicht unvollständig: %s" % k)
	base.found("ebene", "industrie", 1, camp.week)
	for v in main.views: v.hangar.set_tab(5)
	await wait(0.1); await press(0, "slot_next"); await press(1, "slot_next"); await frame(3)
	for i in 2: ok(y[i].site == "moonbase" and y[i].st() == base and y[i].at == base.core(), "Spieler %d ist nicht auf dem Mond: %s %s" % [i + 1, y[i].site, y[i].at])
	await press(0, "ok"); ok(y[0].mode == "menue" and y[0].actions().map(func(a: Array) -> String: return a[0]) == ["Name", "Aussehen"], "Basislager vor der Landung: %s" % [y[0].actions()]); await shot("m1_basislager"); await press(0, "remove")
	base.find("l0")["state"] = "gebaut"; Parts.special.erase("l0"); camp.team.items.erase("l0")
	# Tastatur zeichnet links ein, der Controller rechts, der Fels hält beide auf
	await press(0, "left"); await press(0, "ok"); ok(y[0].mode == "wahl", "Keine Auswahl auf dem Mond"); await press(0, "right"); await shot("m2_wahl"); await press(0, "ok"); ok(base.at(Vector2i(2, 3)).get("type", "") == "wohnen", "Tastatur zeichnet nicht: %s" % [base.modules])
	await press(1, "right"); await press(1, "ok"); await press(1, "ok"); ok(base.at(Vector2i(4, 3)).is_empty(), "Modul in der Luft"); await press(1, "remove"); await press(1, "up"); await press(1, "left"); await press(1, "ok"); await press(1, "ok"); ok(base.at(Vector2i(3, 2)).get("type", "") == "solar", "Controller zeichnet nicht: %s" % [base.modules])
	y[1].at = Vector2i(2, 4); await press(1, "ok"); ok(y[1].mode == "raster" and base.modules.size() == 3, "Baut im Fels")
	# Im selben Bild auf dasselbe Feld: Es bleibt bei einem Modul
	for i in 2: y[i].at = Vector2i(1, 3); y[i].mode = "wahl"; y[i].pick = i
	for a in ["p0_ok", "p1_ok"]: Input.action_press(a)
	await frame(1)
	for a in ["p0_ok", "p1_ok"]: Input.action_release(a)
	await frame(3); ok(base.modules.size() == 4, "Zwei Module auf einem Feld")
	base.modules = base.modules.slice(0, 1)
	for l in [["solar", 3, 2], ["mine", 2, 3], ["werk", 1, 3], ["wohnen", 2, 2], ["mine", 0, 3], ["atelier", 1, 2], ["labor", 3, 1]]: ok(base.add(l[0], Vector2i(l[1], l[2])) != "", "Geht nicht: %s" % [l])
	for m in base.modules.slice(0, 5): m["state"] = "gebaut"
	base.modules[5]["state"] = "unterwegs"; y[0].mode = "raster"; y[0].at = Vector2i(1, 3); y[1].mode = "raster"; y[1].at = base.core()
	await press(1, "ok"); ok(y[1].actions()[0][0] == "Fähre einrichten", "Keine Fähre am Basislager"); await shot("m3_gebaut"); await press(1, "remove")
	y[0].at = Vector2i(0, 3); await press(0, "ok"); ok(not y[0].actions().any(func(a: Array) -> bool: return a[0] == "Wegnehmen"), "Ein gelandetes Modul lässt sich wegnehmen"); await press(0, "remove")
	y[0].at = Vector2i(3, 1); await press(0, "ok"); await press(0, "ok"); ok(base.find(base.modules[7]["uid"])["state"] == "bereit", "Bauen auf dem Mond: %s" % camp.build_problem(base.modules[7]["uid"])); await shot("m4_bereit")
	# Besatzung: Aufgaben aller Projekte, das Werk nennt seine Waren
	for v in main.views: v.hangar.set_tab(6)
	await frame(3); var r = main.views[0].hangar.roster; var crew: Crew = camp.team.crew; var mine: String = base.modules[2]["uid"]; var plant: String = base.modules[3]["uid"]
	ok(r.options("juno").any(func(o: Array) -> bool: return o[0] == mine) and r.options("juno").any(func(o: Array) -> bool: return o[0] == "m2"), "Aufgaben fehlen: %s" % [r.options("juno")])
	var who: String = crew.members[0]; var other: String = crew.members[1]
	for t in [[0, 0, plant], [1, 1, mine]]:
		var ros = main.views[t[0]].hangar.roster
		ros.cursor = t[1]; await press(t[0], "ok"); var guard := 0
		while ros.options(crew.members[t[1]])[ros.job][0] != t[2] and guard < 30: guard += 1; await press(t[0], "down")
		if t[0] == 1: await shot("m5_aufgaben")
		await press(t[0], "ok"); ok(crew.jobs[crew.members[t[1]]] == t[2], "Einteilen auf dem Mond, Spieler %d: %s" % [t[0] + 1, crew.jobs])
	ok(r._income(who, plant, base)["goods"]["bauteile"] > r._income(who, "", base)["goods"]["bauteile"], "Das Werk bringt laut Seite nichts"); crew.jobs[other] = "m2"
	ok(r._income(who, plant, base)["wissen"] == 0, "Wissen der Station zählt auf dem Mond"); await shot("m6_eingeteilt"); ok("Mondbasis" in r.hint(), "Plätze fehlen: " + r.hint())
	Parts.moon = false
	for v in main.views: v.hangar.reset()

## Beide docken gleichzeitig an, nur mit echten Tasten, während beide Hälften laufen. Dazwischen wird gespeichert.
func andocken() -> void:
	await with_project("industrie"); var st: Station = main.camp.team.station
	for l in [["dock", 4, 2], ["solar", 3, 1], ["werk", 5, 2]]: main.camp.add_module(0, l[0], Vector2i(l[1], l[2]))
	main.camp.build_module(0, "m1"); main.camp.build_module(1, "m2"); main.camp.build_module(1, "m3")
	for p in 2:
		main.camp.progs[p].stack = ["kapsel", "schirm", "m%d" % (p + 1), "tank_m", "luna", "trenner", "tank_l", "merkur"]
	main.views[1].hangar.set_tab(0); await wait(0.1); await shot("w0_werkstatt")
	for p in 2: ok(main.camp.launch_problem(p) == "", "Nicht startklar: %s" % main.camp.launch_problem(p)); main.views[p].launch()
	await wait(0.2); var ships: Array = [main.views[0].ship, main.views[1].ship]
	for p in 2:
		var s = ships[p]; while s.segs.size() > 1: s.segs.pop_back()
		s.target = "station"; var o = Ship.target_state("station", s.now())
		s.grounded = false; s.ignited = true; s.body = 0; s.max_alt = 60000.0; s.throttle = 0.0; s.x = o[0] + [3000.0, -900.0][p]; s.y = o[1] + [500.0, 2600.0][p]; s.vx = o[2] + [-9.0, 3.0][p]; s.vy = o[3] + [-1.0, -9.0][p]
	Engine.time_scale = 6.0; var n := 0
	while ships.any(func(s): return s.docking == null and s.outcome == "") and n < 4000: n += 1; await frame()
	Engine.time_scale = 1.0; ok(ships.all(func(s): return s.docking != null), "Anflug beginnt nicht: %s" % [ships.map(func(s): return s.target_relative("station"))])
	await wait(0.6); await shot("w1_anflug"); main.save_game()
	var seen := {}; var real := Time.get_ticks_msec(); Engine.time_scale = 3.0
	while ships.any(func(s): return s.docking != null and s.outcome == "") and Time.get_ticks_msec() - real < 120000:
		for p in 2: steer(p, ships[p])
		for p in 2:
			if ships[p].docking != null and ships[p].docking.reading()["far"] < [14.0, 5.0][p] and not seen.has(p): seen[p] = true; Engine.time_scale = 1.0; await shot("w%d_nah" % (p + 2)); Engine.time_scale = 3.0
		await frame()
	Engine.time_scale = 1.0
	for p in 2:
		for a in ["thr_up", "thr_down", "left", "right", "hold"]: Input.action_release("p%d_%s" % [p, a])
	print("  beide fertig nach ", (Time.get_ticks_msec() - real) / 1000, " s Echtzeit bei dreifachem Tempo"); await wait(0.5); await shot("w4_angedockt")
	ok(st.built().size() == 3 and st.manual == 2 and ships.all(func(s): return s.outcome == ""), "Nicht beide angedockt: %s" % [ships.map(func(s): return [s.outcome, s.docking.reading() if s.docking != null else {}])])
	# Gerammt: Modul weg, Ersatz zum halben Preis, Mannschaft fällt aus
	for p in 2: main.views[p].ship.outcome = "abort"; main.views[p].finish_flight()
	await wait(0.3); await shot("w5_abrechnung"); var id: String = main.camp.team.crew.members[0]; main.camp.team.crew.assign(id, "flug0", st)
	main.views[0]._to_hangar() if main.views[0].has_method("_to_hangar") else null

## Drückt für ein Schiff die Tasten, die der Bot aus tests/bots.gd auch nähme.
func steer(p: int, s) -> void:
	var d = s.docking
	var want := {"thr_up": false, "thr_down": false, "left": false, "right": false, "hold": false}
	if d != null and s.outcome == "":
		d.follow = true
		var r: Dictionary = d.reading(); var path: Array = Flight.best_line(d); var here := Vector2(d.x, d.y); var goal: Vector2 = path[1]
		var lined: bool = path.size() == 2 and absf(r["tilt"]) < 7.0
		if path.size() == 2 and not lined: goal = d.port_now() + d.normal.rotated(d.turn) * (d.length * 0.5 + 10.0)
		var gap := goal - here; var speed := (0.7 if lined and r["far"] < 12.0 else clampf(gap.length() * 0.15, 0.6, 3.0)); var go := gap.limit_length(1.0) * minf(speed, gap.length() * 0.6 + (0.4 if lined else 0.0)) + Vector2(-d.spin * d.y, d.spin * d.x)
		var push := go - Vector2(d.vx, d.vy); var nose := Vector2.from_angle(d.ang); var right := nose.orthogonal()
		if absf(push.dot(nose)) > 0.08: want["thr_up" if push.dot(nose) > 0.0 else "thr_down"] = true
		var level: bool = absf(r["tilt"]) < 3.0
		var turn: float = push.dot(right) if level else r["tilt"] * 0.03 + (d.om - d.spin) * 1.5
		want["hold"] = level
		if absf(turn) > (0.08 if level else 0.05): want["right" if turn > 0.0 else "left"] = true
	for a in want:
		var id := "p%d_%s" % [p, a]
		if want[a] and not Input.is_action_pressed(id): Input.action_press(id)
		elif not want[a] and Input.is_action_pressed(id): Input.action_release(id)
