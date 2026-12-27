extends "res://tests/ui/helfer.gd"
## Start von der fertigen Raumwerft: umschalten, sehen warum es nicht geht, abheben. Mit Tastatur, Controller, Ersatztasten und Maus.
## lauf: takt bild
const TOP := ["kapsel", "schirm", "beine", "tank_l", "tank_l", "tank_l", "titan"]       # zu schwer für die Rampe
const GROUND := ["kapsel", "schirm", "tank_m", "luna", "trenner", "tank_l", "merkur"]
var yard

func open(done := true) -> void:
	fresh(); var c = main.camp; c.decide(); await begin(); c.team.money = 9000
	for id in ["schirm", "beine", "tank_m", "tank_l", "luna", "titan", "trenner", "merkur"]: c.team.levels[id] = 1
	yard = c.team.projects["shipyard"]; yard.start(c, "industrie", 0); var before: int = yard.modules.size()
	for x in [3, 2, 4, 1, 5]:
		for y in 6:
			if yard.modules.size() < before + 4 and yard.place_problem("", Vector2i(x, y)) == "": var uid: String = yard.add(["solar", "dock"][yard.modules.size() % 2], Vector2i(x, y)); if uid != "": yard.find(uid)["state"] = "gebaut"
	if done: yard.finished = [["industrie", 1]]; yard.project = {}
	for v in main.views: v.hangar.set_tab(0); v.prog.stack = TOP.duplicate(); v.hangar.on_launch = true
	await frames(4)

func said(v, words: String) -> bool:
	return v.messages.list.any(func(m: Dictionary) -> bool: return words in m["text"])

func test() -> void:
	RenderingServer.render_loop_enabled = false; var had: int = C.pad       # gezeichnet wird nur für Bilder, braucht den festen Takt
	await open(false); check(main.views.all(func(v) -> bool: return not v.hangar.tabs["build"].has_yard()), "Der Schalter ist vor der fertigen Werft da"); await press(0, "remove"); check(not main.views[0].prog.from_yard, "Ohne Werft umgeschaltet")
	for pad in [0, -1]:
		C.pad = pad; C.setup()
		for p in 2: await launch_from_yard(p, pad)
	await mouse(); C.pad = had; C.setup()

func launch_from_yard(p: int, pad: int) -> void:
	await open(); var c = main.camp; var v = main.views[p]; var o = main.views[1 - p]; var b = v.hangar.tabs["build"]; var stack: Array = v.prog.stack.duplicate()
	check(c.launch_problem(p) == "Zu schwer für die Startrampe", "Vom Boden: %s" % c.launch_problem(p)); check(b.help(v.labels()).any(func(e: Array) -> bool: return e[1] == "Boden/Werft"), "Die Taste steht nicht in der Hilfe")
	await press(p, "remove"); await frames(3); check(v.prog.from_yard and v.prog.stack == stack and c.launch_problem(p) == "", "Umschalten: %s" % c.launch_problem(p))
	await press(p, "remove"); check(not v.prog.from_yard, "Zurück zum Boden geht nicht"); await press(p, "remove"); await press(1 - p, "remove"); check(o.prog.from_yard, "Beide dürfen es planen")
	if p == 0: Parts.moon = true; c.team.goods["treibstoff"] = 2; c.team.base.found("ebene", "industrie", 0, 1); c.team.base.find("l0")["state"] = "gebaut"; await frames(3); check(b.has_fuel(), "Kein Mondtreibstoff"); await picture("1_werkstatt"); Parts.moon = false
	await press(p, "ok"); await frames(4); check(v.mode == "flug" and not v.simulation and c.used[p] == 1 and yard.orbit_used == 1 and not v.prog.from_yard, "Kein Start: %s %s" % [v.mode, c.launch_problem(p)]); if v.mode != "flug": return
	# In Ruhe neben der Werft, bis jemand zündet
	var s = v.ship; await frames(90); var rel: Array = s.target_relative("shipyard"); check(absf(rel[4] - v.YARD_GAP) < 3.0 and rel[5] < 0.1 and not s.grounded and s.outcome == "" and s.docking == null, "Nicht in Ruhe an der Werft: %s" % [rel])
	var gap: float = v.flight._dock_gap(s).length() * v.flight.cam_scale; check(is_finite(v.flight.cam_scale) and v.flight.framed and gap > 60.0 and gap < v.flight.size.x * 0.5, "Die Werft ist nicht mit im Bild: %s" % gap)
	if pad == 0: await picture("2_flug_%d" % (p + 1))
	# Der andere erfährt den Grund, und abschalten geht noch
	await press(1 - p, "ok"); check(o.mode == "hangar" and said(o, "schon eine Rakete gestartet"), "Kein Grund beim Start: %s" % o.mode); if p == 0 and pad == 0: await picture("3_vergeben")
	await press(1 - p, "remove"); check(not o.prog.from_yard, "Abschalten geht nicht"); o.messages.list.clear(); await press(1 - p, "remove"); check(not o.prog.from_yard and said(o, "schon eine Rakete gestartet"), "Der Schalter sagt keinen Grund")
	o.prog.stack = GROUND.duplicate(); await frames(2); check(c.launch_problem(1 - p) == "", "Vom Boden: %s" % c.launch_problem(1 - p)); if p == 0 and pad == 0: await picture("4_boden")
	await press(1 - p, "ok"); await frames(4); check(o.mode == "flug" and o.ship.grounded, "Der zweite Start beginnt nicht am Boden: %s" % o.mode)
	await press(p, "ok"); await frames(60); rel = s.target_relative("shipyard"); check(s.ignited and s.thrust_now > 0.0 and rel[5] > 1.0 and s.outcome == "", "Zünden schiebt nicht: %s" % [rel])
	s.outcome = "abort"; v.finish_flight(); await frames(70)
	for i in 4: if v.mode == "ergebnis": await press(p, "ok"); await frames(30)
	check(v.mode == "hangar" and yard.orbit_used == 1 and not v.prog.from_yard, "Nach dem Flug: %s" % v.mode)
	# Laden gibt den Start nicht zurück
	main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); c = main.camp; check("schon eine" in c.team.projects["shipyard"].orbit_start_problem(c), "Nach dem Laden ist der Start wieder frei")

func mouse() -> void:
	await open(); var h = main.views[0].hangar; await frames(3); var at: Array = h.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(248, 27)); check(at.size() == 1, "%d Schalter" % at.size())
	await click(h, at[0][0].get_center()); check(main.views[0].prog.from_yard, "Maus schaltet nicht um")
	# Eine Übungsrakete darf auch dort beginnen und verbraucht nichts
	main.camp.used[0] = 3; h.on_launch = true; await press(0, "ok"); await frames(4); check(main.views[0].mode == "flug" and main.views[0].simulation and yard.orbit_used == 0 and not main.views[0].ship.grounded, "Üben an der Werft: %s, %d" % [main.views[0].mode, yard.orbit_used])

func picture(name: String) -> void:
	RenderingServer.render_loop_enabled = true; await frames(6); await shot(name); RenderingServer.render_loop_enabled = false
