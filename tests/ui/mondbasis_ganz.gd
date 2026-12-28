extends "res://tests/ui/mond_landung.gd"
## Die Mondbasis von Anfang bis Ende, zu zweit mit Tastatur und Controller: Station fertig, Richtung, Ort, planen, landen, Signal,
## erste Waren, zwei Abholungen, Mondfähre, Projekt fertig. Tasten sind echt, nur fliegen tut ein Bot.
## Bilder nur mit SHOTS, deshalb läuft der Test blind

func test() -> void:
	classic()
	var had: int = C.pad; C.pad = 0; C.setup(); check(Parts.moon, "Die Mondbasis ist nicht eingeschaltet")
	await whole()
	C.pad = had; C.setup()

## Beendet die Woche mit den echten Tasten und liest den Bericht bis zur nächsten Besprechung.
func week_end(bild := "") -> void:
	var now: int = main.camp.week
	for p in 2: if main.camp.used[p] < 3 and not main.camp.ready[p]: await hold(p, "abort", 1.4)
	await frames(10); check(main.state == "bericht" and main.camp.week == now + 1, "Woche %d endet nicht: %s, Starts %s" % [now, main.state, main.camp.used]); await create_timer(1.2).timeout
	if bild != "": await shot(bild)
	var guard := 0
	while main.state == "bericht" and guard < 12: guard += 1; await press(guard % 2, "ok"); await create_timer(0.4).timeout
	check(main.state == "auswahl", "Nach dem Bericht kommt keine Besprechung: %s" % main.state); await frames(20)

## Beide wählen mit ihren Tasten dieselbe Antwort.
func choose(stage: String, what: String) -> void:
	var c = main.camp; check(c.plan["stage"] == stage, "Statt %s fragt die Besprechung nach %s" % [stage, c.plan["stage"]])
	for p in 2:
		for i in c.choices().find(what): await press(p, "right")
		await press(p, "ok")
	await frames(20)

## Einzeichnen und bauen mit den echten Tasten.
func plant(p: int, type: String, at: Vector2i) -> void:
	var y = main.views[p].hangar.yard; y.mode = "raster"; y.at = at; await press(p, "ok")
	while main.camp.team.base.allowed()[y.pick] != type: await press(p, "right")
	for i in 3: await press(p, "ok")

## Dasselbe für ein Modul, das danach fliegt. Liefert seine Kennung.
func order(p: int, type: String, at: Vector2i) -> String:
	await draw(p, type, at); return main.camp.team.base.at(at)["uid"]

func deliver(p: int, uid: String) -> void:
	await fly(p, ["sonde", uid, "beine", "tank_m", "luna"]); await stay(p); await leave(p)
	check(main.camp.team.base.find(uid)["state"] == "gebaut", "%s steht nicht" % uid)

func whole() -> void:
	# Woche 4: Der Station fehlt noch ein Modul, dann ist ihr Projekt fertig
	ready_for_moon(); var c = main.camp; bot.camp = c; var st = c.team.station; st.finished = []; st.dilemma_state = "weg"; c._next_stage(); c.decide("industrie"); await begin()
	for l in [["dock", 4, 2], ["raffinerie", 5, 2], ["tank", 2, 2], ["solar", 3, 1], ["solar", 3, 3]]: check(c.add_module(0, l[0], Vector2i(l[1], l[2])) == "", "Station: %s" % [l])
	for uid in ["m1", "m2", "m3", "m4"]: st.find(uid)["state"] = "gebaut"
	check(st.finished.is_empty() and c.team.base.site == "", "Zu früh fertig"); c.dock_module(1, "m5"); check(st.finished == [["industrie", 4]], "Station nicht fertig: %s" % [st.checklist(st.built())])
	c.team.levels.erase("beine")
	# Woche 5: Richtung und Ort, das Basislager liegt in der Werkstatt, die Landebeine sind geschenkt
	await week_end(); await shot("g01_richtung"); await choose("basis", "menschen"); await shot("g02_ort"); await choose("ort", "ebene"); var b = c.team.base
	check(b.site == "ebene" and b.kind == "menschen" and c.team.level("beine") == 1, "Baubeginn: %s %s" % [b.site, b.kind]); await begin()
	for p in 2: main.views[p].hangar.set_tab(5); if main.views[p].hangar.tabs["sites"].site != "moonbase": await press(p, "slot_next")
	await shot("g03_bauplatz"); await deliver(0, "l0")
	for p in 2: main.views[p].hangar.set_tab(5)
	var mine: String = await order(1, "mine", Vector2i(2, 3)); var werk: String = await order(0, "werk", Vector2i(1, 3)); var haus: String = await order(1, "siedlung", Vector2i(3, 2)); await shot("g04_geplant")
	await deliver(0, mine); await deliver(1, werk); await deliver(1, haus); check(b.dilemma_state == "wartet", "Kein Signal zur Hälfte")
	for t in [[0, mine], [1, werk]]: check(c.team.crew.assign(c.team.crew.members[t[0]], t[1], b) == "", "Einteilen")
	# Woche 6: das Signal, zwei geschenkte Module
	await week_end(); await shot("g05_signal"); await choose("signal", "bauen"); check(b.gifts == 2, "Keine Geschenke"); await begin(); main.views[0].hangar.set_tab(5); var money: int = c.team.money
	await plant(0, "solar", Vector2i(2, 2)); check(b.at(Vector2i(2, 2)).get("state", "") == "gebaut" and b.gifts == 1 and c.team.money == money, "Das erste Geschenk steht nicht: %s" % b.at(Vector2i(2, 2))); await week_end("g06_bericht")
	# Woche 7: Beide holen gleichzeitig Waren, danach fährt die Mondfähre
	await begin(); var there: int = b.goods["bauteile"]; check(there >= 2, "Die Kette liefert nichts: %s" % b.goods)
	for p in 2: await fly(p, CREWED)
	await shot("g07_beide_an_der_basis"); b.goods["bauteile"] = maxi(there, 9)
	for p in 2: await press(p, "payload"); await hold(p, "thr_up", 1.5); check(not main.views[p].ship.grounded, "Spieler %d kommt nicht los" % (p + 1))
	for p in 2: check(main.views[p].ship.cargo_count() > 0 and bot.climb_out(main.views[p].ship) and bot.fly_home(main.views[p].ship), "Heimflug %d: %s" % [p + 1, main.views[p].ship.outcome])
	await create_timer(2.2).timeout; await shot("g08_heim"); await leave(0); await leave(1); check(b.pickups == 2 and c.team.goods["bauteile"] == maxi(there, 9), "Waren: %s, %d Abholungen" % [c.team.goods, b.pickups])
	var v = main.views[1]; v.hangar.set_tab(5); var y = v.hangar.yard; y.at = b.core(); y.mode = "raster"; await press(1, "ok"); check(y.actions()[0][0] == "Fähre einrichten", "Knopf: %s" % [y.actions()]); await press(1, "ok"); check(b.lines == 1, "Fähre steht nicht"); await shot("g09_faehre")
	# Das zweite Geschenk macht die Siedlung voll, das Projekt ist fertig
	main.views[0].hangar.set_tab(5); var people: int = c.team.crew.members.size(); money = c.team.money
	var letztes: String = await order(0, "siedlung", Vector2i(3, 1)); check(b.gifts == 0 and c.team.money == money, "Das zweite Geschenk kostet etwas"); await deliver(0, letztes)
	check(b.finished == [["menschen", 7]] and b.project.is_empty() and c.team.money == money + 800, "Projekt nicht fertig: %s" % [b.checklist(b.built())])
	check(preload("res://scripts/directions.gd").pairs(c).size() == 1, "Kein Paar aus Industrie und Menschen"); await frames(10); await shot("g10_fertig")
	c = Campaign.new(1); c.from_dict(JSON.parse_string(JSON.stringify(main.camp.to_dict()))); check(c.team.base.finished.size() == 1 and c.team.base.lines == 1 and c.team.base.pickups == 2, "Nach dem Laden: %s" % c.team.base.to_dict())
	# Woche 8: Die Fähre liefert, und es kommt jemand Neues dazu
	c = main.camp; there = c.team.goods["bauteile"]; b.goods["bauteile"] += 3; await week_end("g11_bericht"); check(c.team.goods["bauteile"] > there, "Die Fähre bringt nichts")
	check(c.plan["stage"] == "leute" and people == c.team.crew.members.size(), "Niemand kommt dazu: %s" % c.plan); await shot("g12_danach"); await begin(); check(c.week == 8 and main.state == "spiel", "Es geht nicht weiter")
	check(bot.bad.is_empty(), "%s" % [bot.bad])
