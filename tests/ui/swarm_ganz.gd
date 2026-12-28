extends "res://tests/ui/von_station_bis_hotel.gd"
## Der Sonnenschwarm von Anfang bis Ende, zu zweit mit Tastatur und Controller: Route, Richtung, einzeichnen, bauen, an der Sonne aussetzen,
## der kalte Winter, Projekt fertig, eine Kette ohne Leute, Energie fürs Schiff. Jede Rakete entsteht mit Tasten in der Werkstatt. Zur Sonne und
## wieder heim fliegt ein Bot, das Aussetzen geht über echte Tasten.
## lauf: takt bild
const Swarm = preload("res://scripts/projects/swarm.gd")
const Schwarm = preload("res://tests/bots/swarm_regeln.gd")
const Crew = preload("res://scripts/crew.gd")
const Reise = preload("res://tests/bots/swarm_reise.gd")
var trip := Reise.new()

func h(): return main.camp.team.projects["swarm"]
func sun(p: int): return main.views[p].ship.challenges["sun"]

func test() -> void:
	classic()
	RenderingServer.render_loop_enabled = false; var had: int = C.pad; var before: Dictionary = Parts.playable.duplicate(); Parts.moon = true
	check(Swarm.PLAYABLE and Parts.playable["swarm"], "Der Sonnenschwarm ist nicht eingeschaltet"); C.pad = second(); C.setup(); await path()
	C.pad = had; C.setup(); Parts.playable = before; Parts.moon = false; check(bot.bad.is_empty() and trip.bad.is_empty(), "%s %s" % [bot.bad, trip.bad])

## Was dieser Test spielt und womit Person 2 steuert: 0 = Controller, -1 = Ersatztasten.
func path() -> void: await evening()
func second() -> int: return 0

func sites() -> void:
	for p in 2: main.views[p].hangar.set_tab(5); for i in 5: if main.views[p].hangar.tabs["sites"].site != "swarm": await press(p, "slot_next")
	check(main.views.all(func(v) -> bool: return v.hangar.tabs["sites"].site == "swarm"), "Der Bauplatz des Schwarms fehlt")

# --- Fliegen ---------------------------------------------------------------------------------

## Baut die Rakete, wählt mit der Taste die Sonne als Ziel und fliegt bis zum tiefsten Punkt.
func to_sun(p: int, uid: String) -> bool:
	if not await lift_off(p, ["kapsel", "schirm", uid] + Reise.OBEN + Reise.UNTEN): return false
	var s = main.views[p].ship; for i in 10: if s.target != "sonne": await press(p, "target")
	check(s.target == "sonne", "Die Sonne steht nicht unter den Zielen: %s" % [s.targets]); trip.out(s); await frames(10)
	check(s.outcome == "" and sun(p).release_problem(s) == "", "Spieler %d kommt nicht an der Sonne an: %s, %s" % [p + 1, s.outcome, sun(p).release_problem(s)]); return s.outcome == ""

func attitude(p: int, sas: int) -> void:
	var s = main.views[p].ship; for i in 8: if s.sas != sas: await press(p, "sas")
	check(s.sas == sas, "Lage %d statt %d" % [s.sas, sas])

## Alle in who setzen zur selben Zeit mit ihren Tasten aus und drehen sich zurück in den Schatten.
func release(who: Array, bild := "") -> void:
	for p in who: await press(p, "payload"); check(sun(p).clamps, "Klammern von Spieler %d bleiben zu" % (p + 1))
	for p in who: await attitude(p, 1)
	if bild != "": await shot(bild)
	for i in 1500: if who.any(func(p: int) -> bool: return main.views[p].ship.outcome == "" and not main.views[p].ship.flags.has("swarm_out")): await process_frame
	for p in who: await attitude(p, 3); var s = main.views[p].ship; check(s.outcome == "" and s.flags.has("swarm_out"), "Spieler %d setzt nicht aus: %s" % [p + 1, s.outcome])
	await wait(8.0)

func home(p: int, bild := "") -> void:
	var v = main.views[p]; trip.back(v.ship); await create_timer(2.2).timeout; check(v.mode == "ergebnis", "Keine Abrechnung: %s" % v.mode); if bild != "": await shot(bild)
	for i in 5: if v.mode == "ergebnis": await press(p, "ok"); await create_timer(0.4).timeout
	check(v.mode == "hangar", "Spieler %d hängt in der Abrechnung" % (p + 1))

func deliver(p: int, uid: String) -> void:
	if not await to_sun(p, uid): return
	await release([p]); check(h().find(uid)["state"] == "gebaut", "%s ist nicht gebucht" % uid); await home(p)

# --- Der ganze Weg ---------------------------------------------------------------------------

func worker(uid: String) -> void:
	var crew = main.camp.team.crew; var free: Array = crew.members.filter(func(who: String) -> bool: return crew.jobs[who] == ""); check(not free.is_empty(), "Niemand ist frei")
	if not free.is_empty(): var why: String = crew.assign(free[-1], uid, h()); check(why == "", "Niemand darf an %s: %s" % [uid, why])

func choose_seen(stage: String, what: String, bild: String) -> void:
	await shot(bild); await choose(stage, what)

## Auf dem Mond stehen schon eine Mine auf Metall und eine Fabrik, niemand arbeitet dort.
func factory() -> void:
	var b = main.camp.team.base; var x: int = range(b.cols).find_custom(func(i: int) -> bool: return not b.ore(i).is_empty() and b.ore(i)[0] == "metall" and range(b.rows).any(func(y: int) -> bool: return b.place_problem("", Vector2i(i, y)) == ""))
	check(x >= 0, "Kein Metall am Platz"); if x < 0: return
	for y in b.rows: if b.place_problem("", Vector2i(x, y)) == "": spot(b, Vector2i(x, y)); if b.built().size() > 2: return
	check(false, "Kein Platz für Mine und Fabrik")

func spot(b, at: Vector2i) -> void:
	var mine: String = b.add("mine", at); if mine == "": return
	for d in b.DIRS:
		var plant: String = b.add("werk", at + d)
		if plant != "": for uid in [mine, plant]: b.find(uid)["state"] = "gebaut"
		if plant != "": return
	b.modules = b.modules.filter(func(m: Dictionary) -> bool: return m["uid"] != mine)

## Kommt jemand Neues, sucht die Person am Zug den ersten Freien aus.
func newcomer() -> void:
	var c = main.camp; if c.plan["stage"] != "leute": return
	var p: int = c.plan["turns"][0]; var who: Array = Crew.PEOPLE.keys()
	for i in who.size(): if not who[main.draft.cursors[p]] in c.team.crew.leftover(): await press(p, "right")
	await press(p, "ok"); await frames(20)

func evening() -> void:
	# Woche 7: Route und Richtung, beide zeichnen ein und bauen
	var plan: Array = Schwarm.PLANS["forschung"]["drei Teleskope"]
	await after_base(7); factory(); check("swarm" in main.camp.choices() and main.camp.choices().size() > 1, "Zur Wahl: %s" % [main.camp.choices()]); await choose_seen("route", "swarm", "s01_route"); await choose_seen("richtung", "forschung", "s02_richtung"); var c = main.camp
	check(h().kind == "forschung" and h().built().size() == 1 and not c.idle(), "Kein Baubeginn: %s" % h().to_dict()); await begin(); await sites(); await shot("s03_bauplatz")
	var uid: Array = []
	for i in plan.size(): uid.append(await draw(i % 2, plan[i]))
	await shot("s04_geplant"); await again(uid[0]); c = main.camp
	# Beide gleichzeitig an der Sonne, dann das dritte Modul: halb fertig, der Winter kommt
	for p in 2: if not await to_sun(p, uid[p]): return
	await shot("s05_beide_an_der_sonne"); await release([0, 1], "s06_klammern"); check(h().built().size() == 3 and h().mirrors() == 50, "Es fliegen %d Module, %d Spiegel" % [h().built().size(), h().mirrors()]); await shot("s07_ausgesetzt")
	await home(0, "s08_abrechnung"); await home(1); check(h().dilemma_state == "", "Der Winter kommt zu früh"); await deliver(0, uid[2]); check(h().dilemma_state == "wartet", "Zur Hälfte kommt kein Winter"); worker(uid[2]); if not bad.is_empty(): return
	# Woche 8: mitten in der Frage gespeichert, die Erde bekommt den Strom
	await week_end("s09_bericht"); await reload(); c = main.camp; var money: int = c.team.money; await choose_seen("zwickmuehle_swarm", "geben", "s10_winter"); check(c.team.money == money + 1500 and h().lent == 2, "Kein Geld von der Erde"); await begin(); await deliver(1, uid[3]); await week_end("s11_winterwoche")
	# Woche 9: Das Schiff fragt, obwohl am Schwarm noch gebaut wird. Das letzte Modul macht das Projekt fertig
	c = main.camp; var people: int = c.team.crew.members.size(); await newcomer(); check(c.team.crew.members.size() == people + 1, "Nach dem Winter kommt niemand dazu"); check(c.plan["stage"] == "schiff", "In Woche 9 fragt niemand nach dem Schiff: %s" % c.plan); await choose("schiff", "menschen"); await begin(); check(h().finished.is_empty() and h().ship_part(c).is_empty() and h().chain_alone() == "", "Lohn vor dem Abschluss")
	for i in [4, 5]: h().release(c, 1, uid[i], Swarm.RELEASE_FAR)
	check(h().finished.is_empty(), "Zu früh fertig: %s" % [h().checklist(h().built())]); var before_pay: int = c.team.wissen; if not await to_sun(0, uid[6]): return
	await release([0]); check(h().finished == [["forschung", 9]] and h().project.is_empty() and c.team.wissen >= before_pay + 120, "Projekt nicht fertig: %s" % [h().checklist(h().built())]); await shot("s12_fertig"); await home(0); await week_end()
	# Woche 10: Welche Kette läuft ohne Leute? Zu zweit gewählt, gespeichert, am Sonntag liegt Ware im Lager
	c = main.camp; await choose_seen(Swarm.CHAIN_STAGE, "bauteile", "s13_kette"); check(h().chain_alone() == "bauteile", "Keine Kette: %s" % h().free_chain); await begin(); await sites(); await frames(4); await shot("s14_schwarm")
	check(h().ship_part(c) == {"energie": 2} and h().mirrors() == 850, "Beitrag zum Schiff: %s bei %d Spiegeln" % [h().ship_part(c), h().mirrors()]); var parts: float = c.team.base.goods["bauteile"]; await week_end("s15_bericht"); await reload(); c = main.camp
	check(c.team.base.goods["bauteile"] > parts, "Ohne Leute entsteht nichts: %s" % c.team.base.goods); check(h().finished.size() == 1 and h().built().size() == plan.size() + 1 and h().dilemma_state == "geben" and h().chain_alone() == "bauteile", "Nach dem Laden: %s" % h().to_dict()); c.decide(); await begin(); check(main.state == "spiel" and c.week == 11, "Es geht nicht weiter: %s" % main.state)
