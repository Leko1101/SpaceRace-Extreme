extends "res://tests/bots/helfer.gd"
## Raumstation: Grundriss, Besatzung, Projekte und Andocken von Hand.

## Strom, Nachbarn, Gleichgewicht und die Projektziele.
func t_grundriss() -> void:
	var st := built([]); var m := st.measure(st.built())
	check([m["strom"], m["bedarf"], m["platz"], m["docks"], m["spin"]] == [2, 0, 2, 1, 0.0], "Der Kern allein: %s" % m)
	st = built([["solar", 4, 2]]); check(st.measure(st.built())["strom"] == 6, "Freies Solar liefert keine 4")
	st = built([["solar", 4, 2], ["dock", 5, 2], ["dock", 4, 1], ["wohnen", 4, 3]]); check(st.measure(st.built())["strom"] == 2, "Zugebautes Solar liefert Strom")
	st = built([["labor", 3, 1], ["labor", 3, 0]]); m = st.measure(st.built()); check(m["dark"] == ["m2"] and m["wissen"] == 12, "Ohne Strom arbeitet das Labor: %s" % m)
	st = built([["solar", 2, 2], ["labor", 3, 1], ["dock", 4, 1]]); check(st.measure(st.built())["wissen"] == 9, "Lärm stört das Labor nicht")
	st = built([["solar", 2, 2], ["werk", 3, 1], ["tank", 4, 1]]); check(st.measure(st.built())["geld"] == 225, "Tank hilft dem Werk nicht: %s" % st.measure(st.built())["geld"])
	st = built([["wohnen", 3, 1], ["garten", 4, 1]]); check(st.measure(st.built())["platz"] == 5, "Garten hilft Wohnen nicht")
	st = built([["wohnen", 3, 1], ["dock", 4, 1]]); check(st.measure(st.built())["platz"] == 3, "Lärm stört Wohnen nicht")
	st = built([["solar", 2, 2], ["solar", 4, 2]]); check(st.spin() == 0.0, "Ausgewogen und dreht sich")
	st = built([["dock", 4, 2], ["werk", 5, 2], ["tank", 6, 2]]); check(st.spin() < -0.3, "Schief und dreht sich nicht: %s" % st.spin())
	# Anbauen, versetzen, wegnehmen
	st = built([["dock", 4, 2], ["werk", 5, 2]]); check(st.place_problem("m1", Vector2i(3, 1)) != "" and st.place_problem("", Vector2i(0, 0)) != "" and st.place_problem("kern", Vector2i(3, 1)) != "", "Station lässt sich zerreißen")
	check(st.place_problem("m2", Vector2i(3, 1)) == "" and st.remove_problem("m2") != "", "Versetzen oder Wegnehmen falsch")
	check(st.approaches("m2") == [0] and st.approaches("m1") == [], "Anflugseiten falsch: %s" % [st.approaches("m2")])
	var plan := st.add("solar", Vector2i(2, 2)); check(st.approach(plan) == 2, "Links angebaut heißt von links kommen: %s" % st.approach(plan))
	check(st.add("sternwarte", Vector2i(3, 1)) == "", "Sternwarte ohne Projekt")
	# Jedes Projekt ist mit fünf bis sieben Modulen zu schaffen
	var plans := {
		"forschung": [["solar", 3, 3], ["labor", 2, 2], ["dock", 4, 3], ["wohnen", 2, 1], ["sternwarte", 3, 1]],
		"industrie": [["solar", 2, 2], ["dock", 4, 2], ["tank", 5, 2], ["werk", 5, 1], ["raffinerie", 3, 1], ["dock", 3, 3], ["solar", 2, 3]],
		"menschen": [["solar", 3, 3], ["wohnen", 2, 2], ["garten", 2, 1], ["wohnen", 3, 1], ["kuppel", 4, 2], ["dock", 5, 2]]}
	for kind in plans:
		st = built(plans[kind], kind); check(st.complete(), "%s nicht zu schaffen: %s" % [kind, st.checklist(st.built())])
		st.modules.pop_back(); check(not st.complete(), "%s ist zu früh fertig" % kind)
		print("  ", kind, " mit ", plans[kind].size(), " Modulen, dreht ", snappedf(built(plans[kind], kind).spin(), 0.01), " Grad/s")
	verdict("GRUNDRISS")

## Stärken, Macken, Ausfälle und Verbesserungen aller acht.
func t_besatzung() -> void:
	var st := built([["solar", 2, 2], ["labor", 3, 1], ["labor", 4, 1], ["werk", 3, 3], ["wohnen", 4, 2], ["solar", 2, 3], ["wohnen", 5, 2]])
	var c := Crew.new(); for id in Crew.PEOPLE: c.join(id)
	var gain := func(jobs: Dictionary) -> Array:
		for id in c.members: c.jobs[id] = jobs.get(id, "")
		var m := st.measure(st.built(), c.staff(1), c); return [m["wissen"], m["geld"]]
	var none: Array = gain.call({}); var base: Array = gain.call({"kaya": "m2"})
	check(none[0] < base[0], "Allein bringt das Labor genauso viel: %s %s" % [none, base])
	check(gain.call({"sanna": "m2"})[0] > base[0], "Sanna hilft nicht"); check(gain.call({"sanna": "m2", "kaya": "m3"})[0] < gain.call({"sanna": "m2"})[0] + 7, "Sanna stört Gesellschaft nicht")
	check(gain.call({"juno": "m2"})[0] < base[0] and gain.call({"bo": "m2"})[0] < base[0], "Juno oder Bo ohne Macke")
	for on in [false, true]:
		Parts.moon = on      # Kaya und Ines helfen auf der Station, bis es die Mondbasis gibt
		check((gain.call({"kaya": "m4"})[1] > gain.call({"rosa": "m4"})[1]) != on, "Kaya im Werk, Mondbasis %s" % on)
		check((gain.call({"rosa": "m4", "ines": "m2"})[1] > gain.call({"rosa": "m4"})[1]) != on, "Ines, Mondbasis %s" % on)
	Parts.moon = false; check("Werk" in Crew.about("kaya", "good") and "Mond" not in Crew.about("ines", "good"), "Texte nennen den Mond zu früh")
	check(gain.call({"kaya": "m2", "theo": "m3"})[0] > gain.call({"kaya": "m2", "rosa": "m3"})[0], "Theo hilft nicht")
	check(gain.call({"kaya": "m2", "emeka": "m4"})[0] <= base[0] and st.room_of(st.built(), {"m4": "emeka"}, "emeka") == "m5", "Emeka schläft nicht")
	check(c.away("kaya", 3) != "" and c.away("kaya", 4) == "", "Kaya nimmt nicht jede dritte Woche frei")
	check(c.assign("rosa", "flug0", st) != "" and c.assign("juno", "flug0", st) == "" and c.pilot(0, 1) == "juno", "Einteilung falsch")
	check(c.assign("theo", "flug0", st) == "" and c.jobs["juno"] == "" and c.assign("theo", "m5", st) != "", "Ablösung falsch")
	# Platz: 2 im Kern, je 2 im Wohnen
	for id in c.members: c.jobs[id] = ""
	# Absturz, Theo und Rosa
	c.after_flight("juno", true, 3.0, 5); check(c.away("juno", 5) != "" and c.away("juno", 6) != "" and c.away("juno", 7) == "", "Verletzte fallen nicht eine Woche aus")
	c.after_flight("theo", false, 5.0, 5); check(c.away("theo", 6) != "", "Theo verträgt harte Starts")
	c.jobs["rosa"] = "m2"; c.after_flight("emeka", true, 3.0, 5); check(c.away("emeka", 5) == "", "Rosa hilft nicht"); c.week_end(5); check(c.away("juno", 6) == "", "Rosa heilt am Wochenende nicht")
	# Wer geflogen ist, zählt erst nächste Woche im Modul
	c.flown["bo"] = 5; c.jobs["bo"] = "m4"; check(not "bo" in c.staff(5).values() and "bo" in c.staff(6).values(), "Doppelt eingeteilt")
	for k in 3: c.after_flight("bo", false, 1.0, 6)
	check(c.waiting("bo") == "flug" and not c.choose("bo", "routine") and c.choose("bo", "ruhig") and c.waiting("bo") == "" and c.soft("bo") == 2.0, "Verbesserung falsch")
	check(c.soft("juno") == 3.0 and c.thrift("emeka") > 0.05 and c.thrift("") == 0.0, "Flugstärken falsch")
	var e := Crew.new(); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(JSON.stringify(e.to_dict()) == JSON.stringify(c.to_dict()), "Besatzung übersteht das Speichern nicht")
	# im Flug: Juno landet härter, Emeka holt mehr Δv heraus
	for k in [["", "crash"], ["juno", "recovered"]]:
		var s = Ship.new(["kapsel", "tank_s", "funke"], {}); s.soft = c.soft(k[0]); s.grounded = false; s.max_alt = 100.0; s.y = 100000.5; s.vy = -8.0
		while s.outcome == "": s._step(D)
		check(s.outcome == k[1], "Landung mit 8 m/s und %s: %s" % [k[0], s.outcome])
	check(Ship.new(["kapsel", "tank_s", "funke"], {"sparsam": 0.06}).delta_v() > Ship.new(["kapsel", "tank_s", "funke"], {}).delta_v() * 1.05, "Emeka spart nichts")
	verdict("BESATZUNG")

## Projektwahl, Bau, Gleichzeitiges, Frachtlinie, Abschluss und Speichern über mehrere Wochen.
func t_projekt() -> void:
	Parts.moon = false      # Regeln der Station allein, der Schalter kommt unten
	var c := Campaign.new(21); check(c.plan["stage"] == "leute" and not c.hire(1, "bo"), "Spieler 2 darf vordrängeln")
	for k in [[0, "juno"], [1, "bo"], [0, "sanna"], [1, "ines"]]: check(c.hire(k[0], k[1]), "Auswahl klappt nicht")
	check(c.plan["stage"] == "planung" and c.team.crew.pilot(0, 1) == "juno" and c.team.crew.pilot(1, 1) == "bo", "Nach der Auswahl: %s" % c.plan)
	c.agree(0); c.agree(1); c.complete(0, "s_space", 0.0); c.complete(0, "s_orbit", 0.0); c.next_week()
	check(c.plan["stage"] == "projekt" and not c.vote(0, "industrie") and c.vote(1, "forschung") and c.team.station.project["kind"] == "industrie", "Leitung entscheidet nicht: %s" % c.team.station.project)
	var st := c.team.station; c.agree(0); c.agree(1)
	check(c.add_module(0, "dock", Vector2i(4, 2)) == "" and c.add_module(1, "dock", Vector2i(4, 2)) != "" and c.add_module(1, "solar", Vector2i(2, 2)) == "", "Beide setzen aufs selbe Feld")
	c.team.levels.erase("fracht"); check(c.build_problem("m1") != "", "Bauen ohne Forschung"); c.team.levels["fracht"] = 1; c.team.money = 5000; c.team.goods["bauteile"] = Campaign.DELIVERY; var cost: Dictionary = st.TYPES
	check(c.build_module(0, "m1") == "" and c.team.money == 5000 - cost["dock"]["cost"] / 2 and c.build_module(1, "m1") != "" and c.build_module(1, "m2") == "" and c.team.money == 5000 - cost["dock"]["cost"] / 2 - cost["solar"]["cost"], "Bauen kostet falsch: %d" % c.team.money)
	c.progs[0].stack = ["kapsel", "m1", "tank_m", "merkur"]; c.progs[1].stack = ["kapsel", "m1", "tank_m", "merkur"]; c.team.levels["rampe"] = 3
	c.launch(0, ["m1"]); check("fliegt gerade" in c.launch_problem(1), "Ein Modul fliegt zweimal"); check(c.remove_module(1, "m1") != "" and c.move_module(1, "m1", Vector2i(3, 1)) != "", "Fliegendes Modul lässt sich versetzen")
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(e.team.station.is_ready("m1") and e.progs[0].stack == c.progs[0].stack and e.team.station.project["lead"] == 0 and e.starts_left(0) == 3, "Mitten im Flug gespeichert")
	Parts.special.clear(); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(Parts.part("m1")["mass"] == 0.5, "Modul fehlt nach dem Laden im Katalog")
	c.launch(1, ["m2"]); c.dock_module(0, "m1"); c.dock_module(1, "m2"); c.land(0, 900.0); c.land(1, 950.0)
	check(st.built().size() == 3 and st.manual == 2 and c.progs[1].stack == ["kapsel", "tank_m", "merkur"] and c.line_problem() == "", "Gleichzeitig angedockt: %s" % [st.modules])
	# Absturz: das Modul kommt zum halben Preis wieder
	c.add_module(0, "tank", Vector2i(5, 2)); c.build_module(0, "m3"); c.lose_module("m3"); check(st.find("m3")["state"] == "plan" and st.price("m3") == cost["tank"]["cost"] / 2, "Verlorenes Modul falsch")
	# Frachtlinie bringt je Woche eins, solange Geld da ist
	c.set_lines(0, 1); var money: int = c.team.money; var r := c.next_week(); check(st.find("m3")["state"] == "gebaut" and r["lines"].any(func(l): return l[1] == -250 - cost["tank"]["cost"] / 2), "Frachtlinie: %s" % [r["lines"]])
	check(c.team.money == money + r["total"] and r["lines"].any(func(l): return l[0].begins_with("Ines") and l[1] < 0), "Wochensumme falsch"); c.decide(); check(st.dilemma_state == "weg", "Zur Hälfte kommt kein Satellit"); c.agree(0); c.agree(1)
	for l in [["werk", 5, 1], ["raffinerie", 3, 1], ["dock", 3, 3]]: check(c.add_module(1, l[0], Vector2i(l[1], l[2])) == "", "Setzen: %s" % [l])
	for uid in ["m4", "m5", "m6"]: st.find(uid)["state"] = "gebaut"
	check(not st.complete(), "Ohne Strom fertig"); c.add_module(1, "solar", Vector2i(2, 3)); money = c.team.money; c.dock_module(1, "m7")
	check(st.finished.size() == 1 and c.team.money == money + 2500 and st.project.is_empty(), "Projekt nicht fertig: %s" % [st.checklist(st.built())])
	# Schalter der Mondbasis: aus folgt das nächste Stationsprojekt, an folgt der Mond
	var twin := Campaign.new(1); twin.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); Parts.moon = true; twin.next_week()
	check(twin.plan["stage"] == "basis" and twin.lead() == 1, "Mit Schalter kommt nicht der Mond: %s" % twin.plan); Parts.moon = false; c.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); st = c.team.station
	c.next_week(); check(c.plan["stage"] == "projekt" and c.lead() == 1, "Kein neues Projekt mit neuer Leitung: %s" % c.plan); c.decide("menschen")
	# Rettung und Abschluss Menschen holen Leute dazu
	for id in ["s_space", "s_orbit", "s_station"]: c.find(id)["done"] = 1
	var n: int = c.team.crew.members.size(); c.complete(0, "s_rescue", 0.0); check(c.team.crew.members.size() == n + 1, "Gerettete bleiben nicht")
	c.team.crew.hires = 1; c.agree(0); c.agree(1); c.next_week(); check(c.plan["stage"] == "leute" and c.plan["turns"].size() == 1 and c.hire(c.plan["turns"][0], c.team.crew.leftover()[0]) and c.team.crew.hires == 0, "Neuzugang klappt nicht: %s" % c.plan)
	verdict("PROJEKT")

## Andocken von allen Seiten, ruhig und mit drehender Station. Daneben: zu schnell, zu schief und gerammt.
func t_andocken() -> void:
	var st := built([["dock", 4, 2], ["werk", 5, 2]]); var uid := st.add("solar", Vector2i(3, 1)); var times: Array = []
	for spin in [0.0, 0.5, -1.5]:
		for from in [0.0, 1.6, 3.1, -1.6]:
			var berth := st.berth(uid); berth["spin"] = spin; var s = Ship.new(["kapsel", "tank_m", "funke"], {}); s.grounded = false
			s.docking = Docking.new(berth, 6.0, from, 8.0, 0.3); var t := 0.0
			while pilot_dock(s) and not s.docking.docked and not s.docking.crashed and t < 400.0: s.docking.follow = true; s.docking.step(D, s.throttle_input, s.turn_input if s.strafe else 0.0, 0.0 if s.strafe else s.turn_input); t += D
			check(s.docking.docked, "Kein Andocken von %.1f bei %.1f Grad/s: %s" % [from, spin, s.docking.reading()]); times.append(int(t))
	print("  Sekunden bis zum Andocken: ", times)
	var b := st.berth(uid); b["spin"] = 0.0
	for k in [[0.6, 0.0, true], [2.2, 0.0, false], [0.6, 14.0, false]]:
		var d := Docking.new(b, 6.0, PI / 2, 5.0, 0.0); var at := d.port_now() + Vector2(0, d.length * 0.5 + 1.6); d.x = at.x; d.y = at.y; d.vx = 0.0; d.vy = -k[0]; d.ang = -PI / 2 + deg_to_rad(k[1])
		for i in 240: d.step(D, 0.0, 0.0, 0.0)
		check(d.docked == k[2] and not d.crashed, "Mit %.1f m/s und %d Grad: angedockt %s" % [k[0], k[1], d.docked])
	var d := Docking.new(b, 6.0, PI, 5.0, 0.0); d.vx = 9.0
	for i in 900: d.step(D, 0.0, 0.0, 0.0)
	check(d.crashed, "Rammen bleibt ohne Folgen")
	d = Docking.new(b, 6.0, 0.0, 5.0, 0.0); d.vx = 6.0
	for i in 60 * 30: d.step(D, 0.0, 0.0, 0.0)
	check("again" in d.events, "Wer wegtreibt, bekommt keinen neuen Anflug")
	# Der andere dockt daneben an: Die Station springt nicht, der Anflug kennt die neue Wand. Verbaut er den Weg, endet der Anflug.
	var c := Campaign.new(3); st = c.team.station; for l in [["dock", 4, 2], ["werk", 5, 2], ["solar", 6, 2], ["tank", 3, 1]]: st.add(l[0], Vector2i(l[1], l[2]))
	c.dock_module(0, "m1", 1000.0); var lie := st.angle_at(5000.0); c.dock_module(0, "m2", 5000.0); check(absf(angle_difference(lie, st.angle_at(5000.0))) < 0.001 and st.spin() != 0.0, "Station springt beim Andocken")
	var s = Ship.new(["kapsel", "tank_m", "funke"], {}); s.grounded = false; s.berth = st.berth; s.docking = Docking.new(st.berth("m4"), 6.0, 1.5, 5.0, 0.0); var old: int = s.docking.boxes.size()
	c.dock_module(1, "m3", 6000.0); for i in 30: s._step(D)
	check(s.docking.boxes.size() == old + 1 and absf(rad_to_deg(s.docking.spin) - st.spin()) < 0.001, "Anflug kennt die neue Station nicht")
	st.add("dock", Vector2i(2, 2)); st.add("dock", Vector2i(2, 1)); st.find("m5")["state"] = "gebaut"; st.find("m6")["state"] = "gebaut"; st.modules.append({"uid": "x", "type": "solar", "x": 3, "y": 0, "name": "", "color": 0, "state": "gebaut", "by": 0, "side": -1, "again": false})
	for i in 30: s._step(D)
	check(s.docking != null and s.docking.normal == Vector2(1, 0), "Neue Anflugseite kommt nicht an: %s" % [st.approaches("m4")])
	verdict("ANDOCKEN")

## Ein ganzer Lieferflug: Start, Transfer, Annäherung und Andocken von Hand, beide Spieler nebeneinander mit eigenem Modul.
func t_lieferung() -> void:
	var c := Campaign.new(33); c.decide(); c.find("s_space")["done"] = 1; c.find("s_orbit")["done"] = 1; c.next_week(); c.decide("industrie"); c.agree(0); c.agree(1)
	c.team.money = 9000; c.team.levels.merge({"fracht": 1, "rampe": 3, "tank_l": 1, "luna": 1, "computer": 3}, true)
	c.add_module(0, "dock", Vector2i(4, 2)); c.add_module(1, "solar", Vector2i(3, 1)); c.build_module(0, "m1"); c.build_module(1, "m2"); var ships: Array = []
	for p in 2:
		var stack := ["kapsel", "schirm", "m%d" % (p + 1), "tank_m", "luna", "trenner", "tank_l", "merkur"]; c.progs[p].stack = stack; check(c.launch_problem(p) == "", "Nicht startklar: %s" % c.launch_problem(p))
		c.launch(p, ["m%d" % (p + 1)]); var s = Ship.new(stack, c.team.levels.duplicate()); s.epoch = c.aloft[p]["start"]; s.berth = c.team.station.berth; var m := Mission.new(c, p); s.on_step = func(dt: float) -> void: m.step(s, dt)
		dock_flight(s); ships.append([s, m]); print("  Spieler ", p + 1, ": beim Andocken nach ", int(s.t), " s, dv ", int(s.delta_v()))
	for f in ships: check(f[0].docking != null, "Kein Andockanflug: %s" % [f[0].target_relative("station")])
	var g := 0.0
	while g < 400.0 and ships.any(func(f): return f[0].docking != null and f[0].outcome == ""):
		for p in 2:
			var s = ships[p][0]
			if pilot_dock(s):
				s.docking.follow = true; s.update(D)
				if s.docking == null and s.flags.has("dock_module"): c.dock_module(p, s.flags["dock_module"], s.now(), s.flags["dock_turn"])
		g += D
	for p in 2: check(ships[p][0].flags.get("dock_module", "") == "m%d" % (p + 1) and ships[p][0].outcome == "", "Spieler %d hat nicht angedockt" % (p + 1))
	for f in ships:
		for i in 60 * 20: f[0]._step(D)
		check(f[0].target_relative("station")[4] > 14.0 and f[0].outcome == "", "Schiff treibt nach dem Andocken in die Station: %.1f m" % f[0].target_relative("station")[4])
	check(c.team.station.built().size() == 3 and c.team.station.manual == 2, "Station: %s" % [c.team.station.modules]); c.land(0, ships[0][0].t); c.land(1, ships[1][0].t)
	print("  beide angedockt nach ", int(g), " s, Station dreht ", snappedf(c.team.station.spin(), 0.01)); verdict("LIEFERUNG")
