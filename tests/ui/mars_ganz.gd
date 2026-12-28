extends "res://tests/ui/von_station_bis_hotel.gd"
## Die Marsstadt von Anfang bis Ende, zu zweit mit Tastatur und Controller: Route, Richtung, einzeichnen, bauen, zum Mars, neben der Stadt
## landen, tanken und wieder heim, Staubsturm, Woche ohne Startfenster, Projekt fertig, Leben unter dem Eis, Antrieb fürs Schiff. Jede Rakete
## entsteht mit Tasten in der Werkstatt. Die Reise fliegt ein Bot, die letzten Meter am Schirm und das Abheben gehen über echte Tasten.
## lauf: takt bild
const Mars = preload("res://scripts/projects/mars.gd")
const Stadt = preload("res://tests/bots/mars_regeln.gd")
const Reise = preload("res://tests/bots/mars_rundreise.gd")
var trip := Reise.new()

func h(): return main.camp.team.projects["mars"]

func test() -> void:
	classic()
	RenderingServer.render_loop_enabled = false; var had: int = C.pad; var before: Dictionary = Parts.playable.duplicate(); Parts.moon = true
	check(Mars.PLAYABLE and Parts.playable["mars"], "Die Marsstadt ist nicht eingeschaltet"); C.pad = second(); C.setup(); await path()
	C.pad = had; C.setup(); Parts.playable = before; Parts.moon = false; check(bot.bad.is_empty() and trip.bad.is_empty(), "%s %s" % [bot.bad, trip.bad])

## Was dieser Test spielt und womit Person 2 steuert: 0 = Controller, -1 = Ersatztasten.
func path() -> void: await evening()
func second() -> int: return 0

func sites() -> void:
	for p in 2: main.views[p].hangar.set_tab(5); for i in 6: if main.views[p].hangar.tabs["sites"].site != "mars": await press(p, "slot_next")
	check(main.views.all(func(v) -> bool: return v.hangar.tabs["sites"].site == "mars"), "Der Bauplatz der Marsstadt fehlt")

# --- Fliegen ---------------------------------------------------------------------------------

## Baut die Rakete, wählt mit der Taste den Mars als Ziel und fliegt bis an den Schirm über der Stadt.
func to_city(p: int, uid: String) -> bool:
	if not await lift_off(p, ["kapsel", "schirm", uid] + Reise.UNTEN): return false
	var s = main.views[p].ship; trip.camp = main.camp; for i in 10: if s.target != "mars": await press(p, "target")
	check(s.target == "mars", "Der Mars steht nicht unter den Zielen: %s" % [s.targets]); if not trip.out(s): return false
	trip.to_brake(s); trip.skip(s, "Atmos"); trip.down(s, func(o) -> bool: return o.chute_open > 0.9 and o.clearance() < 900.0); await frames(10)
	check(s.outcome == "" and not s.grounded, "Spieler %d kommt nicht an der Stadt an: %s" % [p + 1, s.outcome]); return s.outcome == ""

## Alle in who landen zur selben Zeit mit ihren Tasten.
func touch(who: Array, bild := "") -> void:
	Engine.time_scale = FAST; var seen := bild == ""
	for i in int(200 / D / FAST):
		var busy := false
		for p in who:
			var s = main.views[p].ship; if s.grounded or s.outcome != "": let_go(p); continue
			var had: float = s.throttle; trip._sink(s, s.challenges["mars"]); var want: float = s.throttle; s.throttle = had
			both(p, "left", "right", s.turn_input); set_key(p, "thr_up", float(want > had + 0.05)); set_key(p, "thr_down", float(want < had - 0.05)); busy = true
		if not busy: break
		await process_frame
		if not seen and main.views[who[0]].ship.clearance() < 120.0: seen = true; Engine.time_scale = 1.0; await shot(bild); Engine.time_scale = FAST
	await slow_again()
	for p in who: let_go(p); var s = main.views[p].ship; check(s.grounded and s.outcome == "" and s.flags.has("mars_down"), "Spieler %d landet nicht an der Stadt: %s, %.1f m/s %s" % [p + 1, s.outcome, s.impact_speed, s.flags])
	await frames(20)

## Die Taste zum Hierbleiben, danach die Abrechnung.
func stay(p: int, bild := "") -> void:
	await keep(p, "abort", 1.2); check(main.views[p].ship.outcome == "moon", "Hierbleiben geht nicht: %s" % main.views[p].ship.outcome); await read(p, bild)

func read(p: int, bild := "") -> void:
	var v = main.views[p]; await create_timer(2.2).timeout; check(v.mode == "ergebnis", "Keine Abrechnung: %s" % v.mode); if bild != "": await shot(bild)
	for i in 5: if v.mode == "ergebnis": await press(p, "ok"); await create_timer(0.4).timeout
	check(v.mode == "hangar", "Spieler %d hängt in der Abrechnung" % (p + 1))

## Mit der eigenen Taste abheben, dann nach den Ansagen heim zur Erde.
func home(p: int, bild := "") -> void:
	var s = main.views[p].ship; check(s.bottom()["fuel"] >= s.bottom()["fuel_max"] * 0.49 and s.target == "erde", "Nicht getankt: %s, Ziel %s" % [s.bottom()["fuel"], s.target])
	set_key(p, "thr_up", 1.0); await frames(180); set_key(p, "thr_up", 0.0); await frames(2); check(not s.grounded and s.altitude() > 5.0, "Spieler %d hebt nicht ab" % (p + 1)); trip.climb(s); trip.back(s)
	check(s.outcome == "recovered", "Spieler %d kommt nicht heim: %s" % [p + 1, s.outcome]); await read(p, bild)

func deliver(p: int, uid: String) -> void:
	if not await to_city(p, uid): return
	await touch([p]); check(h().find(uid)["state"] == "gebaut", "%s ist nicht gebucht" % uid); await stay(p)

# --- Der ganze Weg ---------------------------------------------------------------------------

func worker(uid: String) -> void:
	var crew = main.camp.team.crew; var free: Array = crew.members.filter(func(who: String) -> bool: return crew.jobs[who] == ""); check(not free.is_empty(), "Niemand ist frei")
	if not free.is_empty(): var why: String = crew.assign(free[-1], uid, h()); check(why == "", "Niemand darf an %s: %s" % [uid, why])

func choose_seen(stage: String, what: String, bild: String) -> void:
	await shot(bild); await choose(stage, what)

func evening() -> void:
	# Woche 7: Route und Richtung, beide zeichnen ein und bauen. Als Erstes muss die Landestation hin
	var plan: Array = Stadt.PLANS["forschung"]["mit Labor"]
	await after_base(7); check("mars" in main.camp.choices() and main.camp.choices().size() > 1, "Zur Wahl: %s" % [main.camp.choices()]); await choose_seen("route", "mars", "m01_route"); await choose_seen("richtung", "forschung", "m02_richtung"); var c = main.camp
	check(h().kind == "forschung" and h().is_ready("r0") and not h().open() and not c.idle(), "Kein Baubeginn: %s" % h().to_dict()); await begin(); await sites(); await shot("m03_bauplatz")
	var uid: Array = []
	for i in plan.size(): uid.append(await draw(i % 2, plan[i]))
	await shot("m04_geplant"); await again("r0"); c = main.camp
	if not await to_city(0, "r0"): return
	await touch([0]); check(h().open() and h().window_hit(c), "Die Landestation steht nicht"); await shot("m05_landestation"); await stay(0)
	# Beide gleichzeitig zur Stadt: Person 1 bleibt da, Person 2 tankt und fliegt heim. Das dritte Modul: halb fertig, der Sturm kommt
	for p in 2: if not await to_city(p, uid[p]): return
	await shot("m06_beide_am_schirm"); await touch([0, 1], "m07_landung"); check(h().built().size() == 3, "Es stehen %d Module" % h().built().size()); await shot("m08_beide_gelandet")
	await stay(0, "m09_abrechnung"); await home(1, "m10_wieder_zu_hause"); check(h().dilemma_state == "", "Der Sturm kommt zu früh"); await deliver(1, uid[2]); check(h().dilemma_state == "wartet", "Zur Hälfte kommt kein Sturm"); if not bad.is_empty(): return
	# Woche 8: mitten in der Frage gespeichert, abschalten. Ohne Startfenster fliegt kein Modul los
	await week_end("m11_bericht"); await reload(); c = main.camp; await choose_seen("zwickmuehle_mars", "ruhe", "m12_sturm"); check(h().storm() and h().gifts == 1, "Der Sturm wirkt nicht"); await begin(); await sites(); await frames(4); await shot("m13_stadt_im_sturm")
	await assemble(0, ["kapsel", "schirm", uid[3]] + Reise.UNTEN); check(c.launch_problem(0) == "Zum Mars geht es erst wieder in Woche 9", "Start ohne Fenster: %s" % c.launch_problem(0)); await shot("m14_kein_fenster"); await week_end()
	# Woche 9: Das Schiff fragt, obwohl an der Stadt noch gebaut wird. Das Eislabor macht das Projekt fertig
	c = main.camp; check(c.plan["stage"] == "schiff", "In Woche 9 fragt niemand nach dem Schiff: %s" % c.plan); await choose("schiff", "menschen"); await begin(); check(h().finished.is_empty() and h().ship_part(c).is_empty(), "Lohn vor dem Abschluss")
	h().land(c, 1, uid[3], 5.0); check(h().finished.is_empty(), "Ohne Eislabor fertig"); var science: int = c.team.wissen; if not await to_city(0, uid[4]): return
	await touch([0]); check(h().finished == [["forschung", 9]] and h().project.is_empty() and c.team.wissen >= science + 120, "Projekt nicht fertig: %s" % [h().checklist(h().built())]); await shot("m15_fertig"); await home(0); worker(uid[4]); await week_end("m16_bericht")
	# Woche 10 und 11: Im Eislabor wird gesucht, nach dem Laden geht alles weiter
	c = main.camp; check(h().ship_part(c) == {"antrieb": 2}, "Beitrag zum Schiff: %s" % h().ship_part(c)); await begin(); await week_end(); await reload(); c = main.camp
	check(h().finished.size() == 1 and h().built().size() == plan.size() + 1 and h().dilemma_state == "ruhe" and not h().storm() and h().search > 0.0, "Nach dem Laden: %s" % h().to_dict()); c.decide(); await begin(); await sites(); await frames(4); await shot("m17_stadt"); check(main.state == "spiel" and c.week == 11, "Es geht nicht weiter: %s" % main.state)
