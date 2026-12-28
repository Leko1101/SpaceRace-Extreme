extends "res://tests/ui/von_station_bis_hotel.gd"
## Die Raumwerft von Anfang bis Ende, zu zweit mit Tastatur und Controller: Route, Richtung, einzeichnen, bauen, andocken, der Asteroid mit
## seltenem Erz, Anker und Schleppflug, Rumpfstücke aus Erz, Projekt fertig, Start von der Werft, Rumpf fürs Schiff. Jede Rakete entsteht mit
## Tasten in der Werkstatt. Bis zum Anflug fliegt ein Bot, ab dann gehen alle Eingaben über echte Tasten.
## lauf: takt bild
const Shipyard = preload("res://scripts/projects/shipyard.gd")
const Asteroid = preload("res://scripts/challenges/asteroid.gd")
const Tow = preload("res://tests/bots/asteroid_bremsen.gd")
const Mate = preload("res://tests/bots/asteroid_zu_zweit.gd")
const Anker = preload("res://tests/ui/asteroid_anker.gd")
const Werft = preload("res://tests/bots/shipyard_regeln.gd")
const WIDE := 60.0                  # die Werft ragt weiter hinaus als die Station
const ERZ := Asteroid.GOAL + "selten"
var tow := Tow.new()

func h(): return main.camp.team.projects["shipyard"]
func rock(p: int): return main.views[p].ship.challenges["asteroid"]

func test() -> void:
	classic()
	RenderingServer.render_loop_enabled = false; var had: int = C.pad; var before: Dictionary = Parts.playable.duplicate(); Parts.moon = true
	check(Shipyard.PLAYABLE and Parts.playable["shipyard"], "Die Raumwerft ist nicht eingeschaltet"); C.pad = second(); C.setup(); await path()
	C.pad = had; C.setup(); Parts.playable = before; Parts.moon = false; check(bot.bad.is_empty() and tow.bad.is_empty(), "%s %s" % [bot.bad, tow.bad])

## Was dieser Test spielt und womit Person 2 steuert: 0 = Controller, -1 = Ersatztasten.
func path() -> void: await evening()
func second() -> int: return 0

func sites() -> void:
	for p in 2: main.views[p].hangar.set_tab(5); for i in 4: if main.views[p].hangar.tabs["sites"].site != "shipyard": await press(p, "slot_next")
	check(main.views.all(func(v) -> bool: return v.hangar.tabs["sites"].site == "shipyard"), "Der Bauplatz der Werft fehlt")

# --- Fliegen ---------------------------------------------------------------------------------

## Baut die Rakete, startet und fliegt bis zum Beginn des Anflugs an der Werft.
func to_yard(p: int, uid: String) -> bool:
	if not await lift_off(p, ["kapsel", "schirm", uid, "tank_m", "luna"] + UNTEN): return false
	var s = main.views[p].ship; bot.dock_flight(s, "shipyard"); check(s.docking != null, "Spieler %d kommt nicht an der Werft an: %s" % [p + 1, s.target_relative("shipyard")]); await frames(10); return s.docking != null

## Alle in who docken gleichzeitig mit ihren Tasten an.
func dock_yard(who: Array) -> void:
	Engine.time_scale = FAST
	for i in int(300 / D / FAST):
		var busy := false
		for p in who:
			if bot.pilot_dock(main.views[p].ship, WIDE): var s = main.views[p].ship; both(p, "thr_down", "thr_up", s.throttle_input); both(p, "left", "right", s.turn_input); set_key(p, "hold", float(s.strafe)); busy = true
			else: let_go(p)
		if not busy: break
		await process_frame
	for p in who: let_go(p); check(main.views[p].ship.flags.has("dock_module"), "Spieler %d dockt nicht an: %s" % [p + 1, main.views[p].ship.outcome])
	await slow_again(); await wait(12.0)

func deliver(p: int, uid: String) -> void:
	if not await to_yard(p, uid): return
	await dock_yard([p]); check(h().find(uid)["state"] == "gebaut", "%s ist nicht gebucht" % uid); await home(p)

## Person p greift den Asteroiden, die andere wirft den Anker und holt das Seil ein. Danach schiebt p ihn zur Werft.
func fetch(p: int, id: String) -> void:
	if not await lift_off(p, ["kapsel", "schirm", "hitzeschild", "trenner", "tank_m", "luna"] + UNTEN): return
	var q := 1 - p; var a = main.views[p]; var b = main.views[q]; var s = a.ship; tow.dock_flight(s, id); await frames(10)
	check(rock(p).flight != null, "Kein Anflug am Asteroiden: %s, noch %d m/s" % [s.target_relative(id), s.delta_v()]); if rock(p).flight == null: return
	check(main.joint.calls(q), "Kein Ruf in der Werkstatt"); await press(q, "payload"); check(b.mode == "hilfe", "Spieler %d hilft nicht: %s" % [q + 1, b.mode]); await frames(5); await shot("w08_anflug")
	var f = rock(p).flight; var hand := Tow.Hand.new(); hand.rng.seed = 5; hand.follow = false; var mate := Mate.Mate.new(); mate.rng.seed = 6; var keys := Anker.Keys.new(); var seen := false; Engine.time_scale = FAST
	for i in int(260 / D / FAST):
		if f.docked or s.outcome != "": break
		var w := Wish.new(); hand.steer(w, f, D * FAST); both(p, "thr_down", "thr_up", w.throttle_input); both(p, "left", "right", w.turn_input); set_key(p, "hold", float(w.strafe))
		mate.act(keys, f, D * FAST); both(q, "left", "right", keys.turn); both(q, "thr_down", "thr_up", keys.thrust); if keys.throw: await press(q, "payload")
		await process_frame
		if f.anchored and not seen: seen = true; Engine.time_scale = 1.0; await shot("w09_anker"); Engine.time_scale = FAST
	await slow_again(); for v in 2: let_go(v)
	await frames(10); check(f.docked and seen and s.outcome == "", "Nicht gegriffen: %s, Anker %s" % [s.outcome, seen]); check(b.mode == "hangar" and main.camp.starts_left(q) == 3 - main.camp.used[q], "Nach dem Helfen: %s" % b.mode); if not f.docked: return
	await push_home(p)

func push_home(p: int) -> void:
	var s = main.views[p].ship; var r = rock(p); set_key(p, "thr_up", 1.0); await frames(6); set_key(p, "thr_up", 0.0); check(r.load != null, "Schieben beginnt nicht"); if r.load == null: return
	var tug := Tow.Tug.new(); tug.late = 0.15; var seen := false; Engine.time_scale = FAST
	for i in int(500 / D / FAST):
		if r.load == null or s.outcome != "": break
		var next: Dictionary = r.next_push(s)
		if s.skip_left > 0.0: await process_frame; continue
		if not next["now"] and s.throttle <= 0.0 and s.thrust_now <= 0.0 and absf(r.load.rate) < deg_to_rad(4.0):
			let_go(p); await press(p, "skip"); check(s.skip_left > 0.0, "Vorspulen geht nicht"); tug.seen.clear(); continue
		tug.steer(s, r); both(p, "thr_down", "thr_up", s.throttle_input); both(p, "left", "right", s.turn_input); await process_frame
		if not seen and s.throttle > 0.4: seen = true; Engine.time_scale = 1.0; await shot("w10_schieben"); Engine.time_scale = FAST
	await slow_again(); let_go(p); check(not r.brought.is_empty() and s.outcome == "", "Nicht heimgebracht: %s %s, noch %d m/s" % [s.outcome, s.orbit(), s.delta_v()])

# --- Der ganze Weg ---------------------------------------------------------------------------

func worker(uid: String) -> void:
	var crew = main.camp.team.crew; var free: Array = crew.members.filter(func(who: String) -> bool: return crew.jobs[who] == ""); check(not free.is_empty(), "Niemand ist frei")
	if not free.is_empty(): var why: String = crew.assign(free[-1], uid, h()); check(why == "", "Niemand darf an %s: %s" % [uid, why])

func evening() -> void:
	# Woche 7: Route und Richtung, beide zeichnen ein und bauen
	var plan: Array = Werft.PLANS["industrie"]["mit Kran"]
	await after_base(7); check("shipyard" in main.camp.choices() and "hotel" in main.camp.choices(), "Zur Wahl: %s" % [main.camp.choices()]); await choose_seen("route", "shipyard", "w01_route"); await choose_seen("richtung", "industrie", "w02_richtung"); var c = main.camp
	check(h().kind == "industrie" and h().built().size() == 1 and not c.idle(), "Kein Baubeginn: %s" % h().to_dict()); await begin(); await sites(); await shot("w03_bauplatz")
	var uid: Array = []
	for i in plan.size(): uid.append(await draw(i % 2, plan[i]))
	await shot("w04_geplant"); await again(uid[0]); c = main.camp
	# Beide gleichzeitig an der Werft, dann das dritte Modul: halb fertig, der Asteroid kommt
	for p in 2: if not await to_yard(p, uid[p]): return
	await frames(30); await shot("w05_beide_an_der_werft"); await dock_yard([0, 1]); check(h().built().size() == 3, "An der Werft hängen %d Module" % h().built().size()); await shot("w06_beide_dran")
	await home(0); await home(1); check(h().dilemma_state == "", "Der Asteroid kommt zu früh"); await deliver(0, uid[2]); check(h().dilemma_state == "wartet", "Zur Hälfte kommt kein Asteroid"); worker(uid[1])
	# Woche 8: mitten in der Frage gespeichert, fangen, gemeinsam holen, die Gießerei anschließen
	await week_end(); await reload(); c = main.camp; check(h().hull_progress() > 0.5, "Der Rumpf wächst nicht mit Kran: %s" % h().hull_progress()); await choose_seen("zwickmuehle_shipyard", "fangen", "w07_asteroid"); await begin()
	var money: int = c.team.money; await fetch(0, ERZ); if not bad.is_empty(): return
	await home(0, "w11_abrechnung"); check(h().ore_left() == 14 and c.team.money >= money + 1200, "Erz %d, Geld %d statt %d" % [h().ore_left(), c.team.money, money + 1200])
	await deliver(1, uid[3]); worker(uid[3]); await sites(); await frames(4); await shot("w12_erz"); var parts: int = c.team.goods["bauteile"]; await week_end("w13_bericht")
	# Woche 9: Rumpfstücke liegen im Lager. Das Schiff fragt, obwohl an der Werft noch gebaut wird
	c = main.camp; check(c.team.goods["bauteile"] == parts + 4 and h().ore_left() == 10, "Aus dem Erz: %d Bauteile, %d Erz" % [c.team.goods["bauteile"] - parts, h().ore_left()]); check(c.plan["stage"] == "schiff", "In Woche 9 fragt niemand nach dem Schiff: %s" % c.plan); await choose("schiff", "menschen"); await begin()
	check(h().finished.is_empty() and h().ship_part(c).is_empty() and h().orbit_start_problem(c) != "", "Lohn vor dem Abschluss"); check(not main.views[1].hangar.tabs["build"].has_yard(), "Start von der Werft vor dem Abschluss")
	for i in [4, 5]: c.dock_module(i % 2, uid[i])      # zwei Module kommen ohne eigenen Flug, sonst dauert der Test zu lange
	check(h().finished.is_empty(), "Ohne das letzte Modul fertig"); money = c.team.money; if not await to_yard(0, uid[6]): return
	await dock_yard([0]); check(h().finished == [["industrie", 9]] and h().project.is_empty() and c.team.money >= money + 2500, "Projekt nicht fertig: %s" % [h().checklist(h().built())]); await shot("w14_fertig"); await home(0)
	# Die andere Person startet von der Werft, ohne erste Stufe. Der Rumpf fürs Schiff wächst mit jedem Rumpf im Dock
	await assemble(1, ["kapsel", "schirm", "tank_m", "luna"]); var v = main.views[1]; for i in 8: if not v.hangar.tabs["build"].on_launch: await press(1, "down")
	await press(1, "remove"); check(v.prog.from_yard and c.launch_problem(1) == "", "Umschalten: %s" % c.launch_problem(1)); await shot("w15_start_von_der_werft"); await press(1, "ok"); await frames(4)
	check(v.mode == "flug" and not v.simulation and not v.ship.grounded and h().orbit_used == 1, "Kein Start von der Werft: %s" % v.mode); if v.mode != "flug": return
	await press(1, "ok"); await frames(20); await home(1); check(h().ship_part(c) == {"rumpf": mini(3, 1 + h().hulls)} and h().hulls >= 1, "Beitrag zum Schiff: %s bei %d Rümpfen" % [h().ship_part(c), h().hulls])
	var hulls: int = h().hulls; await week_end("w16_bericht"); await reload(); c = main.camp
	check(h().finished.size() == 1 and h().built().size() == plan.size() + 1 and h().dilemma_state == "fangen" and h().hulls >= hulls and h().orbit_start_problem(c) == "", "Nach dem Laden: %s" % h().to_dict()); c.decide(); await begin(); check(main.state == "spiel" and c.week == 10, "Es geht nicht weiter: %s" % main.state); await sites(); await frames(4); await shot("w17_werft")

func choose_seen(stage: String, what: String, bild: String) -> void:
	await shot(bild); await choose(stage, what)
