extends "res://tests/bots/helfer.gd"
## Rettungsflug: Einer strandet, der andere fliegt hin, gibt Treibstoff ab oder nimmt die Person mit heim. Regeln in challenges/rescue.gd.
## Geflogen wird nur nach den Ansagen des Bordcomputers und mit den Tasten, die Spieler haben.
const Rescue = preload("res://scripts/challenges/rescue.gd")
const Bodies = preload("res://scripts/bodies.gd")
const STUCK := ["kapsel", "schirm", "tank_m", "funke", "trenner", "tank_l", "merkur"]
const HELPER := ["kapsel", "schirm", "tank_m", "luna", "trenner", "tank_l", "merkur"]
const FETCH := ["kapsel_l", "schirm", "tank_m", "luna", "trenner", "tank_l", "merkur", "booster"]

func _fresh() -> Campaign:
	var c := Campaign.new(21); c.decide(); c.agree(0); c.agree(1); c.team.levels["computer"] = 3; camp = c; return c

## Startet wie player_view.gd.
func _start(c: Campaign, p: int, stack: Array, sim := false) -> Dictionary:
	var v := {"camp": c, "player": p, "simulation": sim, "pilot": c.team.crew.pilot(p, c.week), "joint": null}
	if not sim: c.launch(p, [])
	var s := Ship.new(stack, c.team.levels.duplicate()); s.epoch = c.time if sim else c.aloft[p]["start"]
	var m := Mission.new(c, p); var rule = s.challenges["rescue"]; rule.begin(s, v)
	if not sim:
		s.claim = func(what: String) -> bool: return c.claim(p, what)
		s.on_step = func(dt: float) -> void: m.step(s, dt)
	v["ship"] = s; v["mission"] = m; v["rule"] = rule
	return v

func _settle(v: Dictionary) -> Array:
	var s = v["ship"]; var c: Campaign = v["camp"]; s.on_step = Callable(); s.claim = Callable()
	var lines: Array = v["rule"].result(s, v)
	c.team.crew.after_flight(v["pilot"], s.outcome == "crash", 0.0, c.week); c.land(v["player"], s.t)
	return lines

func _again(c: Campaign) -> Campaign:
	var n := Campaign.new(1); n.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); return n

func _job(c: Campaign, who: String) -> Dictionary:
	var all := c.contracts.filter(func(k: Dictionary) -> bool: return k["type"] == Rescue.TYPE and k["who"] == who)
	return all[-1] if not all.is_empty() else {}

## Verbrennt den Rest abwechselnd vor und zurück und ruft dann um Hilfe.
func _strand(v: Dictionary) -> String:
	var s = v["ship"]; var way := 1.0
	while s.delta_v() > 0.0: burn(s, atan2(s.vy * way, s.vx * way)); way = -way
	off(s); check(v["rule"].can_call(s), "Kein Notruf möglich: %s" % [s.orbit()]); v["rule"].call_help(s); _settle(v)
	return v["pilot"]

## Setzt das Schiff mit vollem oberen Teil auf eine Kreisbahn um die Erde.
func _circle(s, high: float, a := 0.0) -> void:
	while s.segs.size() > 1: s.segs.pop_back()
	s.next_stage(); s.throttle = 0.0; s.grounded = false; s.max_alt = high; s.flags["orbit"] = true
	var r: float = Ship.RADIUS[0] + high; var v := sqrt(Ship.MU[0] / r); s.x = r * cos(a); s.y = r * sin(a); s.vx = sin(a) * v; s.vy = -cos(a) * v

## Vom eigenen Orbit zur Kapsel, bis das Schiff daneben treibt.
func _meet(v: Dictionary, who: String) -> bool:
	var s = v["ship"]; var id := "kapsel_" + who; s.predict(); check(id in s.targets, "Kein Ziel: %s" % [s.targets]); s.target = id
	var found := skip(s, "Startfenster"); var g := 0
	while not s.nav_burn and g < 60 * 200: frame(s, g); g += 1
	while s.nav_burn and g < 60 * 400:
		s.throttle = 1.0 if absf(s.transfer_dv()) > 15.0 else 0.2
		frame(s, g); g += 1
		if Parts.seg_fuel(s.bottom()) <= 0.0 and s.segs.size() > 1: s.next_stage()
	s.throttle = 0.0; s.update(D); s.predict()
	print("  %s, Annäherung %d m mit %d m/s, %s" % [found, int(s.closest_dist), int(s.closest_speed), skip(s, "Ann")])
	s.sas = 6; g = 0
	while v["rule"].near(s) == "" and g < 60 * 900 and s.delta_v() > 0.0 and s.outcome == "":
		var phase: Array = s.dock_phase(); var word: String = phase[0] if not phase.is_empty() else ""; var rel: Array = s.target_relative(id)
		var want := atan2(rel[1], rel[0]) if word == "hin" else atan2(-rel[3], -rel[2])
		s.throttle = (1.0 if word == "bremsen" else 0.3) if word in ["bremsen", "hin"] and absf(angle_difference(s.ang, want)) < 0.3 else 0.0
		frame(s, g); g += 1
	s.throttle = 0.0; s.update(D); var e: Array = s.target_relative(id)
	print("  bei %s: %d m, %d m/s, noch %d m/s Δv, nach %d s" % [id, int(e[4]), int(e[5]), int(s.delta_v()), int(s.t)])
	return v["rule"].near(s) == who

## Bremst in die Luft und landet am Schirm.
func _home(s) -> void:
	while s.orbit()[1] > 8000.0 and s.delta_v() > 0.0: burn(s, atan2(-s.vy, -s.vx))
	off(s); skip(s, "Atmos")
	while not s.chute_armed: s.next_stage()
	s.finish(); var g := 0
	while s.outcome == "" and g < 100000: s.update(D); g += 1

## Beide Flüge ganz vom Boden aus. Der Retter gibt Treibstoff ab und kommt selbst noch heim.
func t_rettungsflug() -> void:
	var c := _fresh(); var v := _start(c, 0, STUCK); check(orbit(v["ship"], 60000.0, 16000.0), "Der erste kommt nicht in den Orbit"); var who := _strand(v)
	var o: Dictionary = c.team.crew.stranded[who]; var job := _job(c, who); print("RETTUNGSFLUG %s in %d km, braucht %.1f t" % [who, int(o["r"] / 1000.0) - 100, o["fuel"]])
	check(not job.is_empty() and c.is_open(job) and job["expires"] == c.week + Rescue.WAIT and "%d km hoch" % roundi((o["r"] - Ship.RADIUS[0]) / 1000.0) in c.describe(job), "Kein Auftrag mit der echten Bahn: %s" % job)
	var w := _start(c, 1, HELPER); var s = w["ship"]; orbit(s); check(_meet(w, who), "Der Retter kommt nicht an")
	var fuel: float = s.bottom()["fuel"]; var dv: float = s.delta_v(); var left: float = w["rule"].left_after(s, who); var money := c.team.money
	check(w["rule"].ways(s, who) == [Rescue.FUEL] and w["rule"].problem(s, who, Rescue.BOARD) != "", "Falsche Wege: %s" % [w["rule"].ways(s, who)])
	check(w["rule"].help(s, who, Rescue.FUEL) and absf(fuel - s.bottom()["fuel"] - o["fuel"]) < 0.0001 and absf(s.delta_v() - left) < 0.01 and left < dv, "Treibstoff stimmt nicht")
	s._step(D); check(not job["id"] in w["mission"].done and not w["rule"].help(s, who, Rescue.FUEL), "Schon vor der Landung bezahlt, oder zweimal geholfen")
	# Wird das Spiel jetzt beendet, wartet die Kapsel wieder, und der Auftrag passt dazu
	var mid := _again(c); check(mid.team.crew.stranded.has(who) and mid.is_open(mid.find(job["id"])), "Mitten im Flug gespeichert passt es nicht")
	s.predict(); check(not "kapsel_" + who in s.targets and s.target == "mond", "Die leere Bahn ist noch ein Ziel")
	_home(s); check(s.outcome == "recovered", "Der Retter kommt nicht heim: %s" % s.outcome); check(w["mission"].pays.get(job["id"], [0])[0] == Rescue.PAY[Bodies.ERDE][0] and c.team.money >= money + Rescue.PAY[Bodies.ERDE][0], "Nicht bezahlt: %s" % [w["mission"].pays])
	var lines := _settle(w); check(lines.size() == 1 and lines[0][1] == "ist wieder zu Hause" and c.team.crew.away(who, c.week) == "", "%s ist nicht zurück: %s" % [who, lines])
	check(_again(c).team.crew.stranded.is_empty() and _again(c).find(job["id"])["done"] == c.week, "Nach dem Laden sitzt sie wieder fest")
	verdict("RETTUNGSFLUG")

## Mit der Großen Kapsel: Bezahlt wird erst nach der sicheren Landung.
func t_rettungsflug_abholen() -> void:
	var c := _fresh(); var v := _start(c, 0, STUCK); _circle(v["ship"], 60000.0); var who := _strand(v); var job := _job(c, who); var money := c.team.money
	var w := _start(c, 1, FETCH); var s = w["ship"]; orbit(s, 27000.0, 9000.0); check(_meet(w, who), "Der Retter kommt nicht an"); var mass: float = Parts.total_mass(s.segs)
	check(Rescue.BOARD in w["rule"].ways(s, who) and w["rule"].help(s, who, Rescue.BOARD) and s.free_seats() == 1 and Parts.total_mass(s.segs) > mass, "Nicht an Bord")
	s._step(D); check(w["mission"].done.is_empty() and c.team.money == money and c.team.crew.stranded.has(who), "Schon vor der Landung bezahlt")
	_home(s); check(s.outcome == "recovered" and job["id"] in w["mission"].done and c.team.money > money, "Nicht bezahlt: %s %s" % [s.outcome, w["mission"].done])
	var lines := _settle(w); check(lines.size() == 1 and "zu Hause" in lines[0][1] and c.team.crew.stranded.is_empty() and c.team.crew.away(who, c.week) == "", "Nicht daheim: %s" % [lines])
	verdict("RETTUNGSFLUG_ABHOLEN")

## Dasselbe am Mond. Auch der Weg vom Mond heim ist nachgeflogen: Reicht der Treibstoff, den die Kapsel bekommt?
func t_rettungsflug_mond() -> void:
	var c := _fresh(); var v := _start(c, 0, ["kapsel", "schirm", "hitzeschild", "tank_m", "luna"]); moon_orbit(v["ship"], 35000.0, 1.0); var who := _strand(v); var o: Dictionary = c.team.crew.stranded[who]
	check(o["body"] == Bodies.MOND and o["fuel"] > 0.0 and "Mondorbit" in c.describe(_job(c, who)), "Falscher Auftrag: %s %s" % [o, _job(c, who)])
	for way in [Rescue.BOARD, Rescue.FUEL]:
		var w := _start(c, 1, ["kapsel_l", "schirm", "hitzeschild", "tank_l", "luna"]); var s = w["ship"]; moon_orbit(s, 12000.0); print("MOND ", way, ", die Kapsel braucht %.1f t" % o["fuel"]); check(_meet(w, who), "Am Mond kommt niemand an")
		check(w["rule"].help(s, who, way), "Hilfe geht nicht: %s" % way); s._step(D)
		if way == Rescue.BOARD:
			# Wer am Mond bleibt, bringt niemanden heim. Danach darf es der Nächste versuchen.
			s.outcome = "moon"; var lines := _settle(w); check("wartet weiter" in lines[0][1] and c.team.crew.stranded.has(who) and c.claimed_by("kapsel_" + who) == -1, "Falsch abgerechnet: %s" % [lines]); c.used[1] = 0
		else:
			s.outcome = "recovered"; s._step(D); s.on_step.call(D); _settle(w); check(c.team.crew.stranded.is_empty() and w["mission"].done.any(func(id: String) -> bool: return id.begins_with("kapsel_")), "Am Mond nicht gerettet: %s" % [w["mission"].done])
	for r in [32000.0, 60000.0, 150000.0]: _return(Bodies.MOND, r)
	for r in [125000.0, 160000.0, 260000.0]: _return(Bodies.ERDE, r)
	verdict("RETTUNGSFLUG_MOND")

## Fliegt den Heimweg mit genau dem Treibstoff, den die Kapsel bekäme, und sieht nach, ob er in die Luft der Erde führt.
func _return(body: int, r: float) -> void:
	var s := Ship.new(["kapsel", "schirm", "hitzeschild", "tank_m", "luna"], {}); s.next_stage(); s.throttle = 0.0; s.grounded = false; s.body = body; s.max_alt = 1.0e5; s.bottom()["fuel"] = 0.0
	s.bottom()["fuel"] = Rescue._way_home(s, r); var v := sqrt(Ship.MU[body] / r); var word := "%s, %d km" % [Bodies.LIST[body]["name"], int(r / 1000.0)]
	var best := INF; var gas: float = s.bottom()["fuel"]
	for i in (72 if body == Bodies.MOND else 1):
		s = Ship.new(["kapsel", "schirm", "hitzeschild", "tank_m", "luna"], {}); s.next_stage(); s.throttle = 0.0; s.grounded = false; s.body = body; s.max_alt = 1.0e5; s.bottom()["fuel"] = gas
		var a := TAU * i / 72.0; s.x = r * cos(a); s.y = r * sin(a); s.vx = sin(a) * v; s.vy = -cos(a) * v
		if body == Bodies.ERDE:
			while s.delta_v() > 0.0: burn(s, atan2(-s.vy, -s.vx))
			best = s.orbit()[1]; break
		var spent := 0.0; var most: float = Rescue.home_dv(body, r); var before: float = s.delta_v()
		while s.delta_v() > 0.0 and spent < most: burn(s, atan2(s.vy, s.vx)); spent = before - s.delta_v()
		off(s); var g := 0
		while s.body == Bodies.MOND and g < 4000: s._step(4.0); g += 1
		if s.body == Bodies.ERDE: best = minf(best, s.orbit()[1])
	print("HEIMWEG %s: %.1f t, tiefster Punkt %d km" % [word, gas, int(best / 1000.0)])
	check(gas > 0.0 and best < Ship.ATMO, "Der Treibstoff reicht nicht heim: %s, %.1f t, %d m" % [word, gas, best])

## Absichtlich stranden lohnt nicht: Wer Treibstoff abgibt und dann selbst um Hilfe ruft, bekommt nichts. Fünf Starts als Kette.
func t_rettungsflug_kette() -> void:
	var c := _fresh(); var v := _start(c, 0, STUCK); _circle(v["ship"], 60000.0); var who := _strand(v); var money := c.team.money
	for i in 5:
		c.used = [0, 0] as Array[int]; var p := 1 - i % 2; var w := _start(c, p, STUCK)
		if w["pilot"] == "": c.team.crew.jobs[c.team.crew.members.filter(func(m: String) -> bool: return m != who and m != "rosa" and not c.team.crew.jobs[m].begins_with("flug"))[0]] = "flug%d" % p; c.aloft[p] = {}; w = _start(c, p, STUCK)
		var s = w["ship"]; _circle(s, 60000.0); s._step(D); var id := "kapsel_" + who; var t: Array = Ship.target_state(id, s.now()); s.x = t[0] + 300.0; s.y = t[1]; s.vx = t[2]; s.vy = t[3]
		for k in w["mission"].done: money += w["mission"].pays[k][0]
		var seen: int = w["mission"].done.size(); check(w["rule"].help(s, who, Rescue.FUEL), "Glied %d: Hilfe geht nicht" % i); s._step(D); var next := _strand(w)
		check(w["mission"].done.size() == seen and c.team.money == money, "Glied %d bringt %d €" % [i, c.team.money - money]); check(not c.team.crew.stranded.has(who) and c.team.crew.away(who, c.week) == "", "%s kommt nicht heim" % who)
		check(c.contracts.filter(func(k: Dictionary) -> bool: return k["type"] == Rescue.TYPE).size() == 1, "Glied %d: Ein Auftrag bleibt stehen, den niemand erfüllen kann" % i); who = next
	verdict("RETTUNGSFLUG_KETTE")

## Wer wann helfen darf, zwei Retter zugleich, Simulator, Wochen, alte Stände.
func t_rettungsflug_grenzen() -> void:
	var beside := func(s, who: String, off_by := 500.0, fast := 0.0) -> void:
		var id := "kapsel_" + who; s.body = Ship.target_body(id); var t: Array = Ship.target_state(id, s.now()); s.next_stage() if not s.ignited else null; s.throttle = 0.0; s.grounded = false; s.max_alt = 60000.0
		s.x = t[0] + off_by; s.y = t[1]; s.vx = t[2] + fast; s.vy = t[3]
	var c := _fresh(); var v := _start(c, 0, STUCK); _circle(v["ship"], 60000.0); var who := _strand(v); var id := "kapsel_" + who; var job := _job(c, who)
	var a := _start(c, 0, ["kapsel_l", "schirm", "tank_m", "luna"]); var b := _start(c, 1, ["kapsel_l", "schirm", "tank_m", "luna"])
	for l in [[2500.0, 0.0], [500.0, 20.0]]: beside.call(a["ship"], who, l[0], l[1]); check(a["rule"].near(a["ship"]) == "" and not a["rule"].help(a["ship"], who, Rescue.FUEL), "Geht auch von weitem: %s" % [l])
	beside.call(a["ship"], who); beside.call(b["ship"], who); a["ship"]._step(D); check(a["ship"].events.has("kapsel_da"), "Ankunft nicht gemeldet")
	a["ship"].events.clear(); a["ship"]._step(D); check(not a["ship"].events.has("kapsel_da"), "Ankunft doppelt gemeldet")
	# Wer zuerst da ist, hat die Person. Stürzt er ab, kommt der andere dran
	check(a["rule"].help(a["ship"], who, Rescue.BOARD) and b["rule"].ways(b["ship"], who).is_empty() and not b["rule"].help(b["ship"], who, Rescue.FUEL), "Zwei retten dieselbe Person")
	check("Spieler 1 hilft" in b["rule"].problem(b["ship"], who, Rescue.FUEL), "Falscher Grund: %s" % b["rule"].problem(b["ship"], who, Rescue.FUEL))
	a["ship"].outcome = "crash"; var lines := _settle(a); check("wartet weiter" in lines[0][1] and c.team.crew.stranded.has(who) and _job(c, who)["done"] == 0, "Nach dem Absturz: %s" % [lines])
	beside.call(b["ship"], who); b["ship"].bottom()["fuel"] = 0.1; check(b["rule"].ways(b["ship"], who) == [Rescue.BOARD], "Mit leerem Tank: %s" % [b["rule"].ways(b["ship"], who)])
	b["ship"].bottom()["fuel"] = 1.0; check(b["rule"].ways(b["ship"], who) == [Rescue.FUEL, Rescue.BOARD], "Beide Wege: %s" % [b["rule"].ways(b["ship"], who)])
	# Im Simulator übt man, ohne dass jemand gerettet ist
	var sim := _start(c, 0, ["kapsel", "tank_m", "luna"], true); beside.call(sim["ship"], who); check(sim["rule"].help(sim["ship"], who, Rescue.FUEL) and c.team.crew.stranded.has(who) and _job(c, who)["done"] == 0, "Der Simulator rettet wirklich")
	b["ship"].outcome = "abort"; _settle(b)
	# Der Auftrag bleibt bis zum Abholschiff, auch nach dem Laden, und fehlt nie zu früh
	var n := _again(c); var got := _job(n, who)
	check(["id", "who", "expires", "money", "wissen", "done", "text"].all(func(k: String) -> bool: return got[k] == job[k]) and got["expires"] is int, "Geladen: %s" % got)
	check(["body", "r", "start", "week", "fuel"].all(func(k: String) -> bool: return is_equal_approx(n.team.crew.stranded[who][k], c.team.crew.stranded[who][k])), "Geladen: %s" % n.team.crew.stranded[who])
	for i in 3:
		var r := n.next_week(); var open := i < Rescue.WAIT
		check(_job(n, who).is_empty() != open and (job["name"] in r["missed"]) != open, "Woche %d: %s, verpasst %s" % [i + 1, _job(n, who), r["missed"]])
		check(n.weekly().all(func(k: Dictionary) -> bool: return k["type"] != Rescue.TYPE), "Die Rettung zählt zu den Wochenaufträgen")
	check(n.team.crew.stranded.is_empty(), "Niemand holt sie ab")
	# Zweimal dieselbe Person: der zweite Auftrag ist ein eigener
	c.used = [0, 0] as Array[int]; var w := _start(c, 1, HELPER); beside.call(w["ship"], who); w["rule"].help(w["ship"], who, Rescue.FUEL); w["ship"]._step(D); w["ship"].outcome = "abort"; _settle(w)
	c.team.crew.jobs[who] = "flug0"; c.next_week(); var z := _start(c, 0, STUCK); _circle(z["ship"], 45000.0); check(_strand(z) == who and _job(c, who)["id"] != job["id"] and c.is_open(_job(c, who)), "Zweiter Notruf ohne Auftrag")
	# Kapseln, denen Treibstoff nicht hilft: ohne Schirm, ohne Triebwerk, am Mond ohne Hitzeschild
	for l in [[["kapsel", "tank_m", "luna"], 0], [["kapsel", "schirm"], 0], [["kapsel", "schirm", "tank_m", "luna"], 1]]:
		var s := Ship.new(l[0], {}); s.body = l[1]; check(Rescue._way_home(s, 60000.0 if l[1] == 1 else 160000.0) == 0.0, "Hilft doch: %s" % [l])
	# Kurz vor dem Ende der Runde verspricht der Auftrag keine Woche, die es nicht gibt
	var late := _fresh(); late.week = 11; late.team.crew.stranded["bo"] = {"body": 0, "r": 160000.0, "start": 0.0, "player": 0, "week": 11, "fuel": 0.2}; Rescue._ask(late, "bo", 1); check(_job(late, "bo")["expires"] == 12, "Der Auftrag läuft bis Woche %d" % _job(late, "bo")["expires"])
	# Ein Stand mit wartender Kapsel, aber ohne das neue Feld
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); d["team"]["crew"]["stranded"][who].erase("fuel"); var old := Campaign.new(1); old.from_dict(d); var y := _start(old, 1, FETCH); beside.call(y["ship"], who)
	check(y["rule"].ways(y["ship"], who) == [Rescue.BOARD], "Alter Stand: %s" % [y["rule"].ways(y["ship"], who)])
	for q in [id, "kapsel_" + who]: Ship.TARGETS.erase(q)
	verdict("RETTUNGSFLUG_GRENZEN")
