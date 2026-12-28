extends "res://tests/ui/hotel_flug.gd"
## Das Luxushotel von Anfang bis Ende, zu zweit mit Tastatur und Controller: Mondbasis fertig, Route, Richtung, einzeichnen, bauen, vom Boden zum
## Ring, der berühmte Gast, Sternenwein, Gäste mit Hilfe am Ring, Projekt fertig, Beitrag zum Schiff. Fliegen tut ein Bot, die letzten Meter mit echten Tasten.
## lauf: takt bild
const PLAN := [["wohnen", 2, 1], ["wohnen", 4, 1], ["garten", 1, 1], ["wohnen", 5, 1], ["wohnen", 0, 1], ["wohnen", 1, 2]]      # das letzte steht vor dem vorletzten, damit ein Flug das Projekt beendet
const Rules = preload("res://tests/bots/hotel_regeln.gd")
const UNTEN := ["trenner", "tank_l", "tank_l", "tank_l", "titan"]
var away: float = Bot.Ring.GOALS["hotel"]["r"]   # Bahn des Hotels, von der Erdmitte aus
var bot := Bot.new()

func h(): return main.camp.team.projects["hotel"]

func test() -> void:
	classic()
	RenderingServer.render_loop_enabled = false; var had: int = C.pad; var before: Dictionary = Parts.playable.duplicate(); Parts.moon = true
	check(Hotel.PLAYABLE and Parts.playable["hotel"], "Das Hotel ist nicht eingeschaltet")
	C.pad = 0; C.setup(); await evening()
	C.pad = -1; C.setup(); await other_ways()
	C.pad = had; C.setup(); Parts.playable = before; check(bot.bad.is_empty(), "%s" % [bot.bad])

# --- Hände und Wege --------------------------------------------------------------------------

func keep(p: int, action: String, secs: float) -> void:
	Input.action_press("p%d_%s" % [p, action]); await create_timer(secs).timeout; Input.action_release("p%d_%s" % [p, action]); await frames(2)

## Eine Runde, in der Station und Mondbasis fertig sind. Am Montag dieser Woche fragt die Besprechung nach der Route.
func after_base(week: int) -> void:
	fresh(); var c = main.camp; c.decide(); bot.camp = c
	for id in ["s_space", "s_orbit", "s_station", "s_flyby", "s_probe", "moon"]: c.find(id)["done"] = 1
	for r in Parts.RESEARCH: if r["id"] != "schub": c.team.levels[r["id"]] = maxi(1, c.team.levels.get(r["id"], 0))
	c.team.levels["computer"] = 3; c.team.levels["rampe"] = 3; c.team.levels["fracht"] = 1; c.team.money = 20000
	c.team.station.finished = [["forschung", 3]]; c.team.base.found("ebene", "industrie", 0, 4); c.team.base.find("l0")["state"] = "gebaut"; c.team.base.finished = [["industrie", week - 1]]; c.team.base.project = {}
	c.week = week; c.time = (week - 1) * 7 * c.DAY; c._next_stage(); main._start(); await frames(20)

## Beide wählen mit ihren Tasten dieselbe Antwort.
func choose(stage: String, what: String) -> void:
	var c = main.camp; check(c.plan["stage"] == stage and what in c.choices(), "Statt %s fragt die Besprechung nach %s %s" % [stage, c.plan["stage"], c.choices()])
	for p in 2:
		for i in c.choices().find(what): await press(p, "right")
		await press(p, "ok")
	await frames(20)

func week_end(bild := "") -> void:
	var now: int = main.camp.week
	for p in 2: if main.camp.used[p] < 3 and not main.camp.ready[p]: await keep(p, "abort", 1.4)
	await frames(10); check(main.state == "bericht" and main.camp.week == now + 1, "Woche %d endet nicht: %s, Starts %s" % [now, main.state, main.camp.used]); await create_timer(1.2).timeout
	if bild != "": await shot(bild)
	for i in 12: if main.state == "bericht": await press(i % 2, "ok"); await create_timer(0.4).timeout
	check(main.state == "auswahl", "Nach dem Bericht kommt keine Besprechung: %s" % main.state); await frames(20)

## Mit echten Tasten einzeichnen und bauen. Liefert die Kennung.
func draw(p: int, what: Array) -> String:
	var y = main.views[p].hangar.yard; var at := Vector2i(what[1], what[2]); y.mode = "raster"; y.at = at; await press(p, "ok"); check(y.mode == "wahl", "%s: keine Auswahl" % [what])
	for i in 12: if h().allowed()[y.pick] != what[0]: await press(p, "right")
	for i in 3: await press(p, "ok")
	var m: Dictionary = h().at(at); check(m.get("type", "") == what[0] and m.get("state", "") == "bereit", "%s ist nicht gebaut: %s" % [what, m]); return m.get("uid", "")

## Startet mit der echten Taste und fliegt vom Boden bis zum Beginn des Anflugs am Ring.
func climb(p: int, top: Array) -> void:
	var v = main.views[p]; v.hangar.set_tab(0); v.prog.stack = top + ["hitzeschild", "trenner", "tank_m", "luna"] + UNTEN; var problem: String = main.camp.launch_problem(p); check(problem == "", "Spieler %d darf nicht starten: %s" % [p + 1, problem])
	await press(p, "start"); await frames(2); check(v.mode == "flug" and not v.simulation, "Spieler %d fliegt nicht: %s" % [p + 1, v.mode])
	await to_ring(p)

## Von der Rampe bis zum Beginn des Anflugs am Ring.
func to_ring(p: int) -> void:
	var s = main.views[p].ship; for i in 8: if s.target != "hotel": await press(p, "target")
	check(s.target == "hotel" and bot.orbit(s), "Kein Orbit: %s, Ziel %s" % [s.outcome, s.target]); bot.skip(s, "Startfenster")
	while s.delta_v() > 0 and s.orbit()[0] <= away - 92000.0:
		if s.orbit()[0] > away - 100500.0 and bot.pred(s) < 1500.0: break
		bot.burn(s, atan2(s.vy, s.vx))
	bot.off(s); while s.segs.size() > 2: s.next_stage(); s.throttle = 0.0
	bot.skip(s, "Ann"); var r = s.challenges["ring"]
	for g in 60 * 300:
		if r.flight != null or s.outcome != "": break
		var rel = s.target_relative("hotel"); var want := Vector2(rel[0], rel[1]).normalized() * clampf(rel[4] / 50.0, 8.0, 60.0) - Vector2(rel[2], rel[3])
		if want.length() > 3.0: bot.burn(s, want.angle())
		else: s.throttle = 0.0; s._step(D)
	s.throttle = 0.0
	check(r.flight != null, "Spieler %d kommt nicht am Hotel an: %s" % [p + 1, s.target_relative("hotel")]); await frames(10)

## Beide legen zur selben Zeit mit echten Tasten an.
func dock_both() -> void:
	var hands := [hand(11, true), hand(12, true)]; var wish := [Wish.new(), Wish.new()]; var docked := [false, false]; Engine.time_scale = FAST
	for i in int(260 / D / FAST):
		for p in 2:
			var s = main.views[p].ship; var f = s.challenges["ring"].flight
			if docked[p] or f == null or s.outcome != "": let_go(p); docked[p] = docked[p] or s.flags.has("ring_module"); continue
			hands[p].steer(wish[p], f, D * FAST); both(p, "thr_down", "thr_up", wish[p].throttle_input); both(p, "left", "right", wish[p].turn_input); set_key(p, "hold", float(wish[p].strafe))
		if docked == [true, true]: break
		await process_frame
	await slow_again(); for p in 2: let_go(p)
	await frames(3); check(docked == [true, true], "Nicht beide angedockt: %s, %s" % [docked, main.views.map(func(v) -> String: return v.ship.outcome)])

## Heim zur Erde, nur die Kapsel taucht ein. Danach die Abrechnung lesen.
func home(p: int, bild := "") -> void:
	var v = main.views[p]; var s = v.ship; s.sas = 0; var g := 0
	while s.orbit()[1] > 9000.0 and s.delta_v() > 1.0: bot.burn(s, atan2(-s.vy, -s.vx))
	bot.off(s); bot.skip(s, "Atmos"); while s.segs.size() > 1: s.next_stage()
	s.next_stage(); s.throttle = 0.0; s.finish(); while s.outcome == "" and g < 300000: s.update(D); g += 1
	check(s.outcome == "recovered", "Spieler %d kommt nicht heim: %s" % [p + 1, s.outcome]); await create_timer(2.2).timeout; check(v.mode == "ergebnis", "Keine Abrechnung: %s" % v.mode)
	if bild != "": await shot(bild)
	for i in 5: if v.mode == "ergebnis": await press(p, "ok"); await create_timer(0.4).timeout
	check(v.mode == "hangar", "Spieler %d hängt in der Abrechnung" % (p + 1))

func deliver(p: int, uid: String) -> void:
	await climb(p, ["kapsel", "schirm", uid]); if main.views[p].ship.challenges["ring"].flight == null: return
	check(await dock(p, hand(20 + p, true)), "%s dockt nicht an" % uid); check(h().find(uid)["state"] == "gebaut", "%s ist nicht gebucht" % uid); await home(p)

func sites() -> void:
	for p in 2: main.views[p].hangar.set_tab(5); for i in 4: if main.views[p].hangar.tabs["sites"].site != "hotel": await press(p, "slot_next")
	check(main.views.all(func(v) -> bool: return v.hangar.tabs["sites"].site == "hotel"), "Der Bauplatz des Hotels fehlt")

func reload() -> void:
	main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); bot.camp = main.camp

# --- Der ganze Weg ---------------------------------------------------------------------------

func evening() -> void:
	# Woche 7: Route und Richtung, beide zeichnen ein und bauen
	await after_base(7); await shot("h01_route"); await choose("route", "hotel"); await shot("h02_richtung"); await choose("richtung", "menschen"); var c = main.camp
	check(h().kind == "menschen" and h().built().size() == 1 and not c.idle(), "Kein Baubeginn: %s" % h().to_dict()); await begin(); await sites(); await shot("h03_bauplatz")
	var uid: Array = []
	for i in PLAN.size(): uid.append(await draw(i % 2, PLAN[i]))
	await shot("h04_geplant")
	# Beide gleichzeitig am Ring, dann das dritte Modul: halb fertig, der Star meldet sich
	for p in 2: await climb(p, ["kapsel", "schirm", uid[p]])
	if not bad.is_empty(): return
	await frames(30); await shot("h05_beide_am_ring"); await dock_both(); check(h().built().size() == 3, "Es hängen %d Module am Ring" % h().built().size()); await shot("h06_beide_dran")
	await home(0, "h07_abrechnung"); await home(1); check(h().dilemma_state == "", "Der Star kommt zu früh"); await deliver(0, uid[2]); check(h().dilemma_state == "wartet", "Zur Hälfte fragt kein Star")
	var gardener: String = c.team.crew.members.filter(func(who: String) -> bool: return c.team.crew.jobs[who] == "")[-1]; check(c.team.crew.assign(gardener, uid[2], h()) == "", "Niemand darf in den Garten")
	# Woche 8: mitten in der Frage gespeichert, die Stammgäste bleiben, im Garten entsteht Wein
	await week_end("h08_bericht"); await reload(); c = main.camp; await shot("h09_star"); await choose("zwickmuehle_hotel", "stamm"); check(h().dilemma_state == "stamm", "Die Stammgäste bleiben nicht"); await begin(); await deliver(1, uid[3]); await week_end()
	# Woche 9: Das Schiff fragt, obwohl am Hotel noch gebaut wird. Gäste buchen, die andere Person hilft am Ring
	c = main.camp; check(c.plan["stage"] == "schiff", "In Woche 9 fragt niemand nach dem Schiff: %s" % c.plan); check(h().treats["wein"] > 0 and c.team.goods["schmuck"] == 2, "Kein Wein: %s, %d Schmuck" % [h().treats, c.team.goods["schmuck"]]); await choose("schiff", "menschen"); var guests: Array = c.weekly().filter(func(k: Dictionary) -> bool: return k.get("target", "") == "hotel")
	check(guests.size() == 1, "Keine Gäste buchen: %s" % [c.weekly().map(func(k: Dictionary) -> String: return k["name"])]); if guests.is_empty(): return
	if not guests[0]["taken"]: check(c.toggle(0, guests[0]["id"]), "Gäste lassen sich nicht annehmen")
	await frames(4); await shot("h10_auftraege"); await begin(); var id: String = guests[0]["id"]; await climb(1, ["kapsel", "schirm"]); var s = main.views[1].ship; var r = s.challenges["ring"]; if r.flight == null: return
	await press(0, "payload"); check(main.views[0].mode == "hilfe", "Spieler 1 hilft nicht"); set_key(0, "thr_down", 1.0); Engine.time_scale = FAST
	for i in 600: await process_frame; if r.rate <= Bot.Ring.FREE + 0.1: break
	await slow_again(); set_key(0, "thr_down", 0.0); await shot("h11_gaeste"); check(await dock(1, hand(31)), "Die Gäste kommen nicht an"); check(id in main.views[1].mission.done and not s.flags.has("ring_slow"), "Auftrag nicht erfüllt: %s" % [main.views[1].mission.done])
	await wait(2.4); check(r.can_leave(), "Ablegen geht nicht"); set_key(1, "thr_down", 1.0); await frames(8); set_key(1, "thr_down", 0.0); await wait(3.0); check(r.flight == null and main.views[0].mode == "hangar", "Nicht abgelegt: %s" % main.views[0].mode)
	await home(1, "h12_gaeste_abrechnung"); check(h().comfort >= 0.0 and c.find(id)["done"] != 0, "Die Anreise zählt nicht: %s" % h().comfort)
	c.dock_module(-1, uid[5])
	check(h().finished.is_empty(), "Zu früh fertig: %s" % [h().checklist(h().built())])
	# Das letzte Modul: Projekt fertig, Belohnung, neue Person am Montag, Beitrag zum Schiff
	var money: int = c.team.money; var people: int = c.team.crew.members.size(); check(h().ship_part(c).is_empty(), "Beitrag vor dem Abschluss"); await climb(0, ["kapsel", "schirm", uid[4]]); if main.views[0].ship.challenges["ring"].flight == null: return
	check(await dock(0, hand(41, true)), "Das letzte Zimmer dockt nicht an")
	check(h().finished == [["menschen", 9]] and h().project.is_empty() and c.team.money >= money + 800, "Projekt nicht fertig: %s" % [h().checklist(h().built())]); await shot("h13_fertig"); await home(0)
	var gift: Dictionary = h().ship_part(c); var stars: float = h().measure(h().built())["sterne"]; check(gift == {"geld": int(stars * 500), "passagiere": Hotel.seats(stars)} and stars >= 3.5, "Beitrag zum Schiff: %s bei %s Sternen" % [gift, stars])
	await sites(); await frames(4); await shot("h14_hotel"); await week_end("h15_bericht"); await reload(); c = main.camp; check(h().finished.size() == 1 and h().built().size() == PLAN.size() + 1 and h().dilemma_state == "stamm" and h().treats["wein"] > 0, "Nach dem Laden: %s" % h().to_dict())
	check(c.plan["stage"] == "leute", "Niemand kommt dazu: %s" % c.plan); await shot("h16_danach"); await begin(); check(c.team.crew.members.size() == people + 1 and main.state == "spiel" and c.week == 10, "Es geht nicht weiter: %s, %d Leute" % [main.state, c.team.crew.members.size()])

## Mit Ersatztasten: die beiden anderen Richtungen, und der Star nimmt das ganze Hotel. Nichts bleibt stecken.
func other_ways() -> void:
	for kind in ["forschung", "industrie"]:
		await after_base(7); await choose("route", "hotel"); await choose("richtung", kind); check(h().kind == kind, "Richtung %s: %s" % [kind, h().kind]); await begin(); await sites(); var c = main.camp
		var plan: Array = Rules.PLANS[kind][{"forschung": "Bäder im Ring", "industrie": "zwei Anleger"}[kind]]
		var uid: Array = []
		for i in plan.size(): uid.append(await draw(i % 2, plan[i]))
		for i in 3: c.dock_module(i % 2, uid[i])
		await week_end(); await choose("zwickmuehle_hotel", "ganz"); check(h().closed == 2, "Das Hotel ist nicht vermietet"); await begin(); c = main.camp
		for i in range(3, plan.size()): c.dock_module(i % 2, uid[i])
		check(h().finished == [[kind, 8]], "%s nicht fertig: %s" % [kind, h().checklist(h().built())])
		for i in 3: await week_end(); await begin()
		c = main.camp; check(c.week == 11 and h().closed == 0 and main.state == "spiel", "%s bleibt stecken: Woche %d, %s" % [kind, c.week, main.state])
		if kind == "industrie": check(c.weekly().any(func(k: Dictionary) -> bool: return k.get("target", "") == "kreuzfahrt"), "Keine Mondkreuzfahrt")
		await sites(); await frames(4); await shot("h20_%s" % kind)
