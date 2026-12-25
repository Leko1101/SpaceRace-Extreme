extends "res://tests/bots/helfer.gd"
## Mondbasis: Regeln, Landung von Hand, Rückstart und Heimflug.

## Ein Modul an jedem Ort landen: aus dem Mondorbit, ohne Hilfe des Spiels für die letzten Meter. Aufruf: mondmodul <suedpol|ebene|hoehle>
func t_mondmodul() -> void:
	var args := OS.get_cmdline_user_args()
	for site in (Array(Base.SITE_KEYS) if args.size() < 2 else [args[1]]): module_to(site)
	# Die vier Stufen: Punktlandung, nah, der Rover holt es, zu weit. In der Höhle zählt der Schacht
	check([10.0, -200.0, 3000.0, 6000.0].map(func(d: float) -> int: return Base.rating("ebene", d)) == [3, 2, 1, 0] and Base.rating("hoehle", 60.0) == 1, "Stufen der Landung")
	var c := with_base("ebene"); var b := c.team.base
	for d in [[200.0, Vector2i(3, 2)], [3000.0, Vector2i(2, 3)]]:
		check(c.add_module(0, "wohnen", d[1], b) == "", "Einzeichnen"); var uid: String = b.at(d[1])["uid"]; c.build_module(0, uid); c.land_module(0, uid, d[0]); var m := b.find(uid)
		check(m["state"] == ("gebaut" if d[0] < 400.0 else "unterwegs") and not m.get("fine", false), "Nach %d m: %s" % [d[0], m])
		if d[0] > 400.0: c.agree(0); c.agree(1); c.next_week(); check(b.find(uid)["state"] == "gebaut", "Der Rover holt das Modul nicht")
	verdict("MONDMODUL")

func module_to(site: String) -> void:
	var c := with_base(site, "forschung", false)
	var stack: Array = LANDER.duplicate(); stack.insert(1, "l0"); var a := moon_ship(c, 0, stack); var s = a[0]; moon_orbit(s)
	check(fly_down(s), "%s: Landung misslingt: %s v=%.1f d=%.0f hoehe %.0f" % [site, s.outcome, s.impact_speed, s.site_gap(), s.clearance()])
	print("MONDMODUL %s: d=%.1f v=%.1f dv übrig %d t=%d %s" % [site, s.site_gap(), s.impact_speed, s.delta_v(), s.t, s.events])
	check("module_down" in s.events and "moon_base" in s.events, "Modul wird nicht ausgeladen: %s" % [s.events])
	print("  ", c.land_module(0, s.flags["module_down"], s.flags["module_off"])); check(c.team.base.open(), "Basis steht nicht")
	check(absf(s.site_gap()) < Base.CLOSE and c.team.base.find("l0")["fine"], "Keine Punktlandung")

## Von der Basis starten, in den Orbit, mit Waren an Bord zur Erde. Aufruf: abholung <Ort>
func t_abholung() -> void:
	var args := OS.get_cmdline_user_args(); var site: String = args[1] if args.size() > 1 else "suedpol"
	var c := with_base(site); c.team.base.goods = {"treibstoff": 3, "bauteile": 4, "schmuck": 5}
	var a := moon_ship(c, 0, ["kapsel", "schirm", "hitzeschild", "trenner", "beine", "tank_m", "tank_m", "luna"]); var s = a[0]; moon_orbit(s)
	check(fly_down(s), "Landung misslingt: %s" % s.outcome); check(s.at_base(), "Basis nimmt das Schiff nicht an")
	s.bottom()["fuel"] = 0.2; s.refuel_at_base(false); check(absf(s.bottom()["fuel"] - 1.5) < 0.01, "Halb tanken: %.2f" % s.bottom()["fuel"])
	var got := c.load_goods(0, Base.CARRY - s.cargo_count(), true); s.add_cargo(got["goods"]); s.refuel_at_base(got["fuel"])
	check(got["goods"] == {"schmuck": 5, "bauteile": 3} and c.team.base.goods == {"treibstoff": 2, "bauteile": 1, "schmuck": 0} and s.bottom()["fuel"] == 3.0, "Laden falsch: %s %s" % [got, c.team.base.goods])
	var saved: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); var e := Campaign.new(1); e.from_dict(saved)
	check(e.team.base.goods == {"treibstoff": 2, "bauteile": 4, "schmuck": 5} and e.used[0] == 0, "Waren an Bord fehlen im Spielstand: %s" % e.team.base.goods)
	check(climb_out(s), "Start vom Mond misslingt"); print("ABHOLUNG %s orbit %s dv %d" % [site, s.orbit(), s.delta_v()])
	check(fly_home(s), "Rückweg misslingt: %s" % s.outcome)
	print("  ", c.bring_home(0, s.drop_cargo()), " ", c.team.goods); check(c.team.goods["schmuck"] == 5 and c.team.base.pickups == 1, "Nichts abgeliefert")
	verdict("ABHOLUNG")

## Beide zugleich auf dem Mond: Jeder landet ein Modul, danach nimmt der eine Waren mit.
func t_mondzwei() -> void:
	var c := with_base("ebene", "industrie"); var b := c.team.base
	for k in [["solar", 3, 2], ["mine", 2, 3]]: check(c.add_module(0, k[0], Vector2i(k[1], k[2]), b) == "", "Einzeichnen %s" % c.add_module(0, k[0], Vector2i(k[1], k[2]), b))
	for uid in ["l1", "l2"]: check(c.build_module(0, uid) == "", "Bauen %s" % c.build_problem(uid))
	var ships := []
	for p in 2:
		var st: Array = LANDER.duplicate(); st.insert(1, "l%d" % (p + 1)); var a := moon_ship(c, p, st); moon_orbit(a[0], 9000.0 + p * 4000.0, 0.4 + p, -1.0 if p == 0 else 1.0); ships.append(a[0])
	check(c.move_module(1, "l1", Vector2i(4, 3)) != "", "Modul im Flug lässt sich versetzen")
	for p in 2:
		check(fly_down(ships[p]), "Spieler %d landet nicht: %s d=%.0f" % [p + 1, ships[p].outcome, ships[p].site_gap()]); print("  ", c.land_module(p, ships[p].flags["module_down"], ships[p].flags["module_off"]))
	check(b.built().size() == 3 and b.manual == 2, "Module: %s" % [b.modules]); c.land(0, ships[0].t); c.land(1, ships[1].t)
	verdict("MONDZWEI")

## Regeln der Basis ohne Flug: Orte, Gelände, Ketten, Waren, Signal, Rover, Verkauf, Fähre, alter Spielstand.
func t_basis() -> void:
	Parts.moon = true; var c := Campaign.new(21); c.decide(); c.find("s_orbit")["done"] = 1; c.find("s_space")["done"] = 1; c.team.station.finished.append(["forschung", 1])
	c.agree(0); c.agree(1); c.next_week()
	check(c.plan["stage"] == "basis" and c.lead() == 1, "Nach der Station kommt nicht der Mond: %s" % c.plan)
	c.vote(0, "menschen"); c.vote(1, "industrie"); check(c.plan["stage"] == "ort" and c.plan["kind"] == "industrie", "Leitung: %s" % c.plan)
	c.vote(1, "ebene"); c.vote(0, "suedpol"); var b := c.team.base; check(b.site == "ebene" and b.kind == "industrie" and c.plan["stage"] == "planung", "Ort: %s" % b.site)
	check(b.is_ready("l0") and c.team.has_part("l0"), "Basislager liegt nicht in der Werkstatt")
	for site in Base.SITE_KEYS:
		var q := with_base(site, "forschung"); var o := q.team.base; var free := 0
		for x in 7:
			for y in 5: free += int(not o.rock(Vector2i(x, y)))
		var best := {}
		for g in Base.GOODS:
			best[g] = 0
			for x in 7: if o.ore(x).size() > 0 and o.ore(x)[0] == Base.CHAINS[g][0]: best[g] += o.ore(x)[1]
		print("  %s: %d freie Felder, Vorkommen %s, Kern %s" % [site, free, best, o.core()]); check(best.values().max() >= 5 and best.values().min() >= 1, "Vorkommen %s" % best)
	c = with_base("ebene", "forschung"); b = c.team.base; c.team.money = 50000; var crew := c.team.crew
	check(c.add_module(0, "mine", Vector2i(2, 2), b) != "" and c.add_module(0, "solar", Vector2i(0, 0), b) != "" and c.add_module(0, "mine", Vector2i(3, 4), b) != "", "Bauen in der Luft oder im Fels")
	for k in [["mine", 2, 3], ["werk", 1, 3], ["solar", 3, 2], ["solar", 2, 2]]: check(c.add_module(0, k[0], Vector2i(k[1], k[2]), b) == "", "%s: %s" % [k, b.place_problem("", Vector2i(k[1], k[2]))])
	check(b.measure(b.modules)["ketten"] == 1 and b.measure(b.modules)["goods"]["bauteile"] == 4.5, "Kette: %s" % b.measure(b.modules)["goods"])
	check(b.steep(Vector2i(3, 3)) and c.team.base.price("l3") == 120, "Preis %d" % b.price("l3"))
	c.team.goods["bauteile"] = 9; check(c.build_from_parts(0, "l1") != "", "Bauteile zu Hause bauen auf dem Mond"); b.goods["bauteile"] = 9
	for uid in ["l1", "l2"]: check(c.build_from_parts(0, uid) == "", "Aus Bauteilen: %s" % c.parts_problem(uid))
	print("  Bauteile danach ", b.goods["bauteile"])
	check(b.produce(b.here(crew.staff(c.week)), crew) == {"treibstoff": 0, "bauteile": 0, "schmuck": 0}, "Kette läuft ohne Leute")
	crew.join("kaya"); check(crew.assign("kaya", "l1", b) == "", "Kaya darf nicht arbeiten"); var with_kaya: float = b.measure(b.built(), crew.staff(1), crew)["goods"]["bauteile"]
	crew.jobs["kaya"] = ""; crew.join("theo"); crew.assign("theo", "l1", b); var plain: float = b.measure(b.built(), crew.staff(1), crew)["goods"]["bauteile"]
	check(plain > 0.0 and is_equal_approx(with_kaya, plain * 1.5), "Kaya: %s statt %s" % [with_kaya, plain * 1.5])
	var before := c.good_price("schmuck"); crew.join("ines"); check(c.good_price("schmuck") > before * 1.35, "Ines verkauft nicht besser")
	var had: int = b.goods["bauteile"]; c.used = [3, 3] as Array[int]; var r := c.next_week(); print("  Bericht ", r["goods"], " ", r["lines"]); check(b.goods["bauteile"] > had and not r["goods"].is_empty(), "Keine Waren in der Woche")
	check(c.launch_problem(0) == "", "Start: " + c.launch_problem(0)); c.team.money = 0; c.team.goods["schmuck"] = 4; var pay := c.sell(0, "schmuck"); check(pay == 3 * c.good_price("schmuck") and c.team.goods["schmuck"] == 1, "Verkauf %d" % pay)
	check(c.line_problem(b) != "", "Fähre ohne Abholung"); b.pickups = 2; check(c.set_lines(0, 1, b) == "" and c.set_lines(0, 1, b) != "", "Fähre"); c.team.money = 1000; c.decide(); c.agree(0); c.agree(1)
	had = c.team.goods["bauteile"]; r = c.next_week(); check(c.team.goods["bauteile"] > had and r["lines"].any(func(l): return l[0] == "Mondfähre"), "Fähre bringt nichts: %s" % r)
	# Rover, dann Signal in beiden Fassungen
	for answer in Base.SIGNAL_KEYS:
		c = with_base("ebene", "forschung"); b = c.team.base; c.team.money = 50000
		for k in [["mine", 2, 3], ["werk", 1, 3], ["solar", 3, 3 - 1]]: c.add_module(0, k[0], Vector2i(k[1], k[2]), b)
		for uid in ["l1", "l2", "l3"]: check(c.build_module(0, uid) == "", "Bau %s" % uid); c.land_module(0, uid, 900.0 if uid == "l3" else 100.0)
		check(b.find("l3")["state"] == "unterwegs" and b.signal_state == "", "Rover: %s" % b.find("l3")); c.next_week()
		check(b.find("l3")["state"] == "gebaut" and b.signal_state == "wartet" and c.plan["stage"] == "signal", "Signal: %s %s" % [b.signal_state, c.plan]); c.decide("forschung", "ebene", answer)
		check(b.signal_state == answer and c.plan["stage"] == "planung", "Antwort %s" % c.plan)
		if answer == "bauen":
			c.add_module(0, "labor", Vector2i(4, 4), b); check(b.price("l4") == 0 and c.build_module(0, "l4") == "" and b.find("l4")["state"] == "gebaut" and b.gifts == 1, "Geschenk: %s" % b.find("l4"))
		else:
			c.agree(0); c.agree(1); var a := moon_ship(c, 0, ["sonde", "tank_m", "wespe"]); moon_orbit(a[0], 9000.0); a[0].coasting = true
			for i in 4000: a[0]._step(0.5)
			check(a[1].done == ["signal"] and c.team.items.values().any(func(i): return i["tier"] == 3), "Signal nicht gefunden: %s" % [a[1].done])
			c.next_week(); check(c.find("signal").is_empty(), "Signal bleibt stehen")
		var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(JSON.stringify(e.team.base.to_dict()) == JSON.stringify(c.team.base.to_dict()), "Basis nach dem Laden anders:\n%s\n%s" % [e.team.base.to_dict(), c.team.base.to_dict()])
	# Projekte abschließbar? Je Richtung und Ort ein Grundriss
	# Spielstand der Etappe 3: ohne Basis, mit Fracht auf Lager
	c = Campaign.new(3); c.decide(); var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); old["rules"] = 11; old["team"].erase("base"); old["team"].erase("goods"); old["team"]["supplies"] = 2
	var f := Campaign.new(1); f.from_dict(old); check(f.team.goods["bauteile"] == 4 and f.team.base.site == "", "Alter Stand: %s" % f.team.goods); f.agree(0); f.agree(1); f.next_week()
	verdict("BASIS")

## Waren vom Mond direkt zur Station: Heimflug, am erdnächsten Punkt einbremsen, auf die Station warten, langsam heran.
func t_mondwaren() -> void:
	var c := with_base("ebene"); c.team.base.goods = {"treibstoff": 0, "bauteile": 6, "schmuck": 0}
	var a := moon_ship(c, 0, ["kapsel", "schirm", "hitzeschild", "trenner", "beine", "tank_m", "tank_m", "luna"]); var s = a[0]; moon_orbit(s)
	check(fly_down(s) and s.at_base(), "Landung misslingt: %s" % s.outcome)
	var got := c.load_goods(0, Base.CARRY, false); s.add_cargo(got["goods"]); s.bottom()["fuel"] = s.bottom()["fuel_max"]; check(got["goods"] == {"bauteile": 6} and climb_out(s), "Laden oder Start: %s" % got)
	skip(s, "Heimflug")
	while s.home_burn().size() > 0 and s.home_burn()[0] > 0.3: s.update(D)
	var v0: float = s.speed(); var dv: float = s.home_burn()[1]
	while s.speed() < v0 + dv and s.delta_v() > 0.0: burn(s, atan2(s.vy, s.vx))
	off(s); skip(s, "Mondbereich"); check(s.body == 0, "Kommt nicht vom Mond weg")
	var far: float = Ship.TARGETS["station"]["r"]; var home: float = Ship.RADIUS[0]
	while absf(s.orbit()[1] + home - far) > 1500.0 and s.delta_v() > 1.0: burn(s, atan2(s.vy, s.vx) if s.orbit()[1] + home < far else atan2(-s.vy, -s.vx))
	off(s); s.coasting = true
	while s.vertical_speed() < 0.0 and s.outcome == "": s._step(0.2)
	s.coasting = false
	# Die Umlaufzeit so wählen, dass die Station beim nächsten Mal zur selben Zeit hier ist
	var st: Array = Ship.target_state("station", s.now()); var way := signf(st[0] * st[3] - st[1] * st[2]); var turn := TAU * sqrt(far * far * far / Ship.MU[0])
	var time := turn * (1.0 + fposmod((atan2(s.y, s.x) - atan2(st[1], st[0])) * way, TAU) / TAU)
	var period := func() -> float: var r: float = (s.orbit()[0] + s.orbit()[1]) * 0.5 + home; return INF if s.orbit()[0] < 0.0 else TAU * sqrt(r * r * r / Ship.MU[0])
	while period.call() > time and s.delta_v() > 0.0: burn(s, atan2(-s.vy, -s.vx))
	off(s); print("MONDWAREN Umlauf %d s, dv %d, Bahn %s" % [int(time), int(s.delta_v()), s.orbit()]); s.target = "station"; s.coasting = true; var t: float = s.t
	while s.t < t + time - 120.0 and s.outcome == "": s._step(0.2)
	s.coasting = false; s.sas = 4; var g := 0
	while not "goods_home" in s.events and g < 60 * 900 and s.outcome == "":
		g += 1; var r: Array = s.target_relative("station"); var closing: float = (r[0] * r[2] + r[1] * r[3]) / r[4]
		if r[4] > 2500.0 and closing < 10.0: s.sas = 5; s.throttle = 0.3
		elif r[4] < 6000.0 or closing <= 0: s.sas = 4; s.throttle = 1.0 if r[5] > 12.0 and r[4] < 200.0 + r[5] * r[5] / 4.0 + 1800.0 else 0.0
		else: s.throttle = 0.0
		s._step(D)
	var e: Array = s.target_relative("station"); print("  an der Station: %d m, %.1f m/s, dv %d, %s" % [int(e[4]), e[5], int(s.delta_v()), s.events])
	check("goods_home" in s.events, "Die Station nimmt die Waren nicht an"); print("  ", c.bring_home(0, s.drop_cargo())); check(c.team.goods["bauteile"] == 6 and c.team.base.pickups == 1 and s.cargo_count() == 0, "Nicht im Lager: %s" % c.team.goods)
	for i in 120: s._step(D)
	check(s.events.count("goods_home") <= 1, "Die Station nimmt dieselben Waren zweimal"); verdict("MONDWAREN")

## Wer auf die eigene Basis stürzt, erfährt es. Das Modul ist weg, der Ersatz kostet die Hälfte.
func t_mondsturz() -> void:
	var c := with_base("ebene", "industrie"); var b := c.team.base; c.add_module(0, "solar", Vector2i(3, 2), b); check(c.build_module(0, "l1") == "", "Bauen: %s" % c.build_problem("l1")); var price := b.price("l1")
	var stack: Array = LANDER.duplicate(); stack.insert(1, "l1"); var a := moon_ship(c, 0, stack.duplicate()); var s = a[0]; s.challenges["moonbase"].site = "ebene"; s.challenges["moonbase"].moon = c.moon_info
	var angle: float = Base.SITES["ebene"]["angle"] + Base.PAD / Base.MOON; var r := Base.MOON + 50.0
	s.grounded = false; s.body = 1; s.x = cos(angle) * r; s.y = sin(angle) * r; s.vx = -cos(angle) * 40.0; s.vy = -sin(angle) * 40.0; s.ang = angle
	for i in 600: if s.outcome == "": s._step(D)
	var why: Array = s.challenges["moonbase"].loss(s); check(s.outcome == "crash" and s.flags.has("hit_base") and why[0] == "Auf die Basis gestürzt", "Sturz: %s %s" % [s.outcome, why])
	check(not s.flags.has("module_down"), "Ein zerschelltes Modul wird ausgeladen"); c.lose_module("l1"); check(b.find("l1")["state"] == "plan" and b.price("l1") * 2 == price, "Ersatz kostet %d statt %d" % [b.price("l1"), price / 2])
	# Weiter als 5 km daneben kommt kein Rover hin. Das Modul bleibt an Bord, und die Abrechnung sagt es
	check(c.build_module(0, "l1") == "", "Neu bauen"); a = make(stack, {}); s = a[0]; var h = s.challenges["moonbase"]; h.site = "ebene"; h.moon = c.moon_info
	s.body = 1; s.x = 0.0; s.y = -Base.MOON; check(not h.landed(s) and s.find_payload("modul") == "l1", "Weit weg wird ausgeladen"); s.outcome = "moon"
	check(h.result(s, {"camp": c}).any(func(l: Array) -> bool: return "zu weit weg" in l[1]), "Kein Wort in der Abrechnung"); verdict("MONDSTURZ")

## Ein Meteorit legt ein Modul still, bis Sonntag. Das Projekt wird trotzdem fertig, wenn das letzte Modul landet.
func t_mondmeteor() -> void:
	var c := with_base("ebene", "industrie"); var b := c.team.base; b.project = {"kind": "industrie", "lead": 0, "week": 1}
	for m in [["bergwerk", 2], ["werk", 1], ["raffinerie", 4], ["mine", 5]]: check(c.add_module(0, m[0], Vector2i(m[1], b.SITES["ebene"]["ground"][m[1]] - 1), b) == "", "Einzeichnen geht nicht: %s" % m[0])
	check(c.add_module(0, "solar", Vector2i(3, 2), b) == "", "Solar geht nicht")
	var last: String = b.modules[-1]["uid"]
	for m in b.modules: if m["uid"] != last: m["state"] = "gebaut"
	b.at(Vector2i(2, 3))["hit"] = 1; check(b.measure(b.built())["ketten"] < 2, "Der Treffer hat keine Folge")
	b.find(last)["state"] = "bereit"; b.register(b.find(last)); c.land_module(0, last, 5.0); check(b.finished.size() == 1, "Projekt hängt wegen eines Meteoriten: %s" % [b.checklist(b.built())]); verdict("MONDMETEOR")
