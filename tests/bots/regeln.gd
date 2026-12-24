extends "res://tests/bots/helfer.gd"
## Regeln der Kampagne ohne Flug: Kalender, gemeinsame Welt, Speichern.

## Kalender, Besprechung, Wochenende, Markt und Labor nach den Regeln für ein Team.
func t_regeln() -> void:
	var c = Campaign.new(11); c.decide()
	# Besprechung: höchstens vier, jede Änderung hebt die Zustimmung auf
	var ids: Array = c.weekly().map(func(k): return k["id"])
	check(ids.size() == 5 and c.plan["stage"] == "planung", "Woche 1 hat keine fünf Vorschläge")
	check(c.complete(0, ids[0], 0.0) == [], "Nicht angenommener Auftrag zählt")
	check(not c.agree(0), "Einer allein entscheidet"); c.toggle(1, ids[0]); check(c.plan["ready"] == [false, false], "Änderung hebt die Zustimmung nicht auf")
	for id in ids.slice(1): c.toggle(0, id)
	check(c.taken().size() == 4 and not c.find(ids[4])["taken"], "Mehr als vier Aufträge angenommen")
	c.agree(0); check(c.agree(1) and c.plan["stage"] == "fertig" and not c.toggle(0, ids[0]), "Besprechung endet nicht")
	# Jeder kann jeden annehmen und erfüllen, aber nur einmal
	var had: int = c.team.money; var pay: Array = c.complete(1, ids[0], 0.0)
	check(pay[0] > 0 and c.team.money == had + pay[0] and c.find(ids[0])["by"] == 1, "Fremd angenommener Auftrag zahlt nicht")
	check(c.complete(0, ids[0], 0.0) == [], "Auftrag zahlt doppelt")
	c.complete(0, "s_space", 0.0); c.complete(0, "s_zero", 0.0); print("REGELN mit teil ", c.team.items.keys()); check(c.team.items.size() == 1, "Spezialteil fehlt")
	# Kalender: jeder Start, egal von wem, ein Tag. Sturm fällt aus.
	c.events = {2: "sturm", 4: "messe"}; var days: Array = [c.day()]
	for who in [0, 1, 1, 0]: c.launch(who, []); c.land(who, 300.0); days.append(c.day())
	check(days == [0, 1, 3, 4, 5], "Kalender läuft falsch: %s" % [days])
	check(c.starts_left(0) == 1 and c.starts_left(1) == 1 and not c.week_finished(), "Starts falsch gezählt")
	check(c.reward(c.find("s_high"), 4)[0] == int(c.find("s_high")["money"] * 1.5), "Messe zahlt nicht mehr")
	# Weltzeit: beginnt am Tag des Starts und läuft nie zurück
	check(c.time >= 4 * Campaign.DAY and c.time < 5 * Campaign.DAY, "Weltzeit %s" % c.time)
	# Fertig melden, zurücknehmen, gemeinsam enden. Ein laufender Flug hält die Woche auf.
	c.set_ready(0, true); check(c.is_waiting(0) and not c.week_finished(), "Einer beendet die Woche allein"); c.set_ready(0, false); check(c.starts_left(0) == 1, "Fertig lässt sich nicht zurücknehmen")
	c.set_ready(0, true); c.launch(1, []); check(not c.week_finished(), "Woche endet im Flug"); c.land(1, 90000.0); check(c.week_finished(), "Woche endet nicht")
	# Wochenende
	c.team.add_sat(0, 40000.0); had = c.team.money; var r: Dictionary = c.next_week(); print("  bericht ", r)
	check(c.team.money == had + r["total"] and r["lines"].size() == 2 and r["missed"].size() == 3 and r["done"].size() == 3 and c.week == 2 and c.used == [0, 0] and c.day() == 7, "Wochenwechsel falsch")
	# Markt: gemeinsamer Kauf, jedes Teil einmal
	c.team.money = 100000; had = c.team.money; check(c.buy_offer(0, 0) == "" and c.team.money == had - c.offers[0]["price"] and c.buy_offer(1, 0) != "", "Teil zweimal gekauft")
	c.team.money = 0; check(c.buy_offer(1, 1) == "Nicht genug Geld", "Kauf ohne Geld")
	# Labor: eine Forschung für beide, keine Minusbeträge
	var lab: Dictionary = Parts.RESEARCH.filter(func(q): return q["id"] == "schub")[0]; var cost: Array = c.price(lab)
	c.team.money = cost[0]; c.team.wissen = cost[1]; check(c.buy(0, lab) and not c.buy(1, lab) and c.team.money == 0 and c.progs[1].level("schub") == 1, "Labor bucht falsch")
	# Letzte Woche
	while c.week < Campaign.WEEKS: c.next_week()
	check(not c.over and c.weeks_left() == 0, "Zu früh vorbei"); c.next_week(); check(c.over and c.week == Campaign.WEEKS, "Nach zwölf Wochen geht es weiter")
	for w in [1, 4, 8, 12]:
		for o in Market.offers_for(w, 3): print("  W%d %s %s %d € %s" % [w, Market.TIERS[o["item"]["tier"]], o["item"]["name"], o["price"], Market.trait_lines(o["item"]).map(func(l): return l[0])])
	verdict("REGELN")

## Beide handeln im selben Augenblick: derselbe Auftrag, dasselbe Spezialteil, Schmieden und Forschen während des Fluges.
func t_gleichzeitig() -> void:
	var c := camp
	for id in ["s_back", "s_space", "s_orbit"]: c.find(id)["done"] = 0
	c._give_item(0, {"uid": "g1", "base": "tank_s", "tier": 1, "name": "Tank G", "traits": [{"id": "fuel", "value": 1.2}]})
	for k in 2: c._give_item(0, {"uid": "g%d" % (k + 2), "base": "tank_m", "tier": 1, "name": "g", "traits": [], "x": 0})
	for p in 2: c.progs[p].stack = ["kapsel", "schirm", "tank_m", "g1", "merkur"]
	check(c.launch_problem(0) == "" and c.launch_problem(1) == "", "Beide dürfen das Teil einplanen: %s" % c.launch_problem(0))
	c.launch(0, ["g1"]); check("fliegt gerade mit Spieler 1" in c.launch_problem(1), "Dasselbe Teil fliegt zweimal: " + c.launch_problem(1))
	check(c.forge_problem(["g1", "g2", "g3"]) != "", "Fliegendes Teil lässt sich schmieden")
	# zwei Flüge im Gleichschritt, beide erreichen dieselben Ziele im selben Schritt
	c.launch(1, []); var money: int = c.team.money; var fly: Array = []
	for p in 2:
		var s = Ship.new(["kapsel", "schirm", "tank_m", "tank_s", "merkur"], c.team.levels.duplicate()); var m = Mission.new(c, p)
		s.on_step = func(dt: float) -> void: m.step(s, dt)
		s.next_stage(); fly.append([s, m])
	c.team.levels["schub"] = 5; check(fly[1][0].levels.get("schub", 0) == 0, "Forschung ändert eine fliegende Rakete")
	while fly[0][0].delta_v() > 1.0:
		for f in fly: burn(f[0], f[0].up_angle())
	for f in fly: off(f[0]); f[0].finish()
	while fly[0][0].outcome == "" or fly[1][0].outcome == "":
		for f in fly: if f[0].outcome == "": f[0].update(D)
	var both: Array = fly[0][1].done + fly[1][1].done; var paid := 0
	for f in fly: for id in f[1].pays: paid += f[1].pays[id][0]
	for id in both: check(both.count(id) == 1, "%s zählt doppelt" % id)
	check("s_back" in both and "s_space" in both, "Ziele nicht erreicht: %s %s" % [both, fly[0][0].outcome])
	check(c.team.money - money == paid, "Konto %d, gemeldet %d" % [c.team.money - money, paid])
	# Landung in umgekehrter Reihenfolge: Weltzeit nimmt die spätere, das Teil ist wieder frei
	var start: float = c.time; c.land(1, 5000.0); c.land(0, 200.0); check(c.time == start + 5000.0, "Weltzeit läuft falsch weiter"); check(c.item_aloft("g1") < 0, "Teil bleibt gesperrt")
	c.lose_item("g1"); check(c.progs[0].stack == ["kapsel", "schirm", "tank_m", "tank_s", "merkur"] and c.progs[1].stack == c.progs[0].stack, "Verlorenes Teil bleibt im Bauplan des anderen")
	print("GLEICHZEITIG erfüllt ", fly[0][1].done, " / ", fly[1][1].done)
	verdict("GLEICHZEITIG")

## Eine Welt: Flüge beginnen zur Weltzeit, Satelliten bleiben an ihrem Ort, den Gestrandeten gibt es nur einmal.
func t_welt() -> void:
	var c = Campaign.new(4); c.decide()
	c.launch(0, []); check(c.aloft[0]["start"] == 0.0, "Erster Flug beginnt nicht bei null"); c.land(0, 7000.0)
	c.launch(1, []); var start: float = c.aloft[1]["start"]; check(start == 7000.0, "Zweiter Flug beginnt nicht zur Weltzeit: %s" % start)
	# Ein Schiff, das später startet, sieht Mond und Station weitergewandert, und die Vorhersage trifft den Mond dort
	var s = Ship.new(["kapsel", "luna"], {}); s.epoch = start; s.t = 50.0
	var st: Array = Ship.target_state("station", 7050.0); s.x = st[0] + 300.0; s.y = st[1]; s.vx = st[2]; s.vy = st[3]
	var rel: Array = s.target_relative("station"); check(rel[4] < 301.0 and rel[5] < 0.01, "Station steht nicht an ihrem Weltort: %s" % [rel])
	var m: Array = Ship.moon_state(7050.0); s.grounded = false; s.x = m[0] * 0.8; s.y = m[1] * 0.8; s.vx = m[0] * 0.001; s.vy = m[1] * 0.001; s.predict()
	check(not s.encounter.is_empty() and absf(angle_difference(atan2(s.encounter[1], s.encounter[0]), atan2(m[1], m[0]))) < 0.1, "Vorhersage kennt die Weltzeit nicht: %s" % [s.encounter])
	# Satellit: ausgesetzt, wo das Schiff ist, und eine Weltstunde später dort, wo ihn die Bahn hinträgt
	s = Ship.new(["kapsel", "satellit", "luna"], {}); s.epoch = start; s.t = 100.0; s.grounded = false; st = Ship.circle_state(0, 150000.0, 0.7, s.now())
	s.x = st[0]; s.y = st[1]; s.vx = st[2]; s.vy = st[3]; var mi = Mission.new(c, 1); mi.release_satellite(s)
	var o: Array = c.team.sat_orbits[0]; var at: Array = Ship.circle_state(0, Ship.RADIUS[0] + o[1], o[3], s.now())
	check(Vector2(at[0] - s.x, at[1] - s.y).length() < 50.0 and o[4] == 1, "Satellit steht woanders: %s" % [o])
	at = Ship.circle_state(0, Ship.RADIUS[0] + o[1], o[3], s.now() + 3600.0); st = Ship.circle_state(0, 150000.0, 0.7, s.now() + 3600.0)
	check(Vector2(at[0] - st[0], at[1] - st[1]).length() < 200.0, "Satellit läuft von seiner Bahn weg")
	c.land(1, 900.0); var e = Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	check(e.team.sat_orbits.size() == 1 and absf(e.team.sat_orbits[0][3] - o[3]) < 1e-6 and e.time == c.time, "Welt übersteht das Speichern nicht: %s %s" % [e.team.sat_orbits, e.time])
	# Stände aus Etappe 1 kennen je Satellit nur Körper, Höhe und Ertrag
	var old = JSON.parse_string(JSON.stringify(c.to_dict())); old["team"]["sat_orbits"] = [[0, 41000.0, 1.0], [1, 9000.0, 1.0]]; e = Campaign.new(1); e.from_dict(old)
	check(e.team.sat_orbits.size() == 2 and e.team.sat_orbits.all(func(q): return q.size() == 5 and q[4] == 0) and e.team.weekly_sat_income() > 0, "Alter Stand lädt falsch: %s" % [e.team.sat_orbits])
	# Beide erreichen den Gestrandeten im selben Schritt: einer bekommt ihn, der andere nicht, und nach einem Absturz ist er wieder da
	for id in ["s_space", "s_orbit", "s_station"]: c.find(id)["done"] = 1
	c.used = [0, 0] as Array[int]; c.launch(0, []); c.launch(1, []); var ships: Array = []
	for p in 2:
		s = Ship.new(["kapsel_l", "luna"], {}); s.targets.append("notruf"); s.epoch = c.aloft[p]["start"]; s.grounded = false
		s.claim = func(what: String) -> bool: return c.claim(p, what)
		st = Ship.target_state("notruf", s.now()); s.x = st[0] + 100.0; s.y = st[1]; s.vx = st[2]; s.vy = st[3]; ships.append(s)
	for one in ships: one._step(D)
	check(ships[0].passengers == 1 and ships[1].passengers == 0 and "taken_notruf" in ships[1].events and c.claimed_by("notruf") == 0, "Der Gestrandete ist doppelt an Bord: %s" % [ships.map(func(x): return x.passengers)])
	c.land(0, 500.0); check(c.claimed_by("notruf") < 0 and c.claim(1, "notruf"), "Nach einem Absturz bleibt der Gestrandete gesperrt")
	ships[1]._step(D); check(ships[1].passengers == 1 and ships[1].events.count("taken_notruf") == 1, "Wer wartet, kann den wieder freien Gestrandeten nicht aufnehmen")
	c.release(1, "notruf"); c.find("s_rescue")["done"] = 1; for k in c.contracts: if k["type"] == "rescue": k["done"] = 1
	check(not c.claim(1, "notruf"), "Ein geretteter Mensch lässt sich noch einmal retten")
	verdict("WELT")

## Speichern und Laden mitten in der Runde, auch mit einem laufenden Flug.
func t_speichern() -> void:
	var c = Campaign.new(9); c.decide(); c.toggle(0, c.weekly()[1]["id"]); c.agree(0); c.agree(1); c.launch(0, []); c.land(0, 4000.0); c.next_week()
	c.team.money = 5000; c.buy_offer(1, 0); c.toggle(1, c.weekly()[2]["id"]); c.complete(1, "s_back", 7.0); c.agree(0)
	var uid: String = c.offers[0]["item"]["uid"]; c.progs[1].stack = ["kapsel", uid, "tank_s", "funke"]; c.progs[0].pins = ["s_orbit"]
	c.team.add_sat(0, 41000.0); c.set_ready(1, true)
	var text := JSON.stringify(c.to_dict()); Parts.special.clear()
	var e = Campaign.new(1); e.from_dict(JSON.parse_string(text)); var plain = JSON.parse_string(text)
	check(JSON.stringify(JSON.parse_string(JSON.stringify(e.to_dict()))) == JSON.stringify(plain), "Nach dem Laden ist etwas anders")
	check(e.progs[1].stack == c.progs[1].stack and Parts.part(uid).has("name") and e.time == c.time and e.day() == c.day() and e.plan == c.plan and e.find("s_back")["by"] == 1, "Geladener Stand passt nicht")
	check(e.progs[0].team == e.progs[1].team, "Nach dem Laden gibt es zwei Konten")
	c.set_ready(1, false); c.launch(1, [uid]); e = Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	check(e.used == [0, 0] and e.aloft == [{}, {}] and e.starts_left(1) == 3, "Laufender Flug kostet nach dem Laden den Start: %s" % [e.used])
	verdict("SPEICHERN")
