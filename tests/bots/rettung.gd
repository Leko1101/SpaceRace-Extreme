extends "res://tests/bots/helfer.gd"
## Gestrandet im Orbit: Wer rufen darf, was mit der Person passiert, und dass die wartende Kapsel ihren Platz behält. Regeln in challenges/rescue.gd.
const Rescue = preload("res://scripts/challenges/rescue.gd")
const Bodies = preload("res://scripts/bodies.gd")
const SMALL := ["kapsel", "schirm", "tank_m", "funke", "trenner", "tank_l", "merkur"]

## Startet wie player_view.gd: mit Besatzung, Mission und den Herausforderungen, die die Welt fragen.
func _start(c: Campaign, p: int, stack: Array, sim := false) -> Dictionary:
	var v := {"camp": c, "player": p, "simulation": sim, "pilot": c.team.crew.pilot(p, c.week)}
	if not sim: c.launch(p, [])
	var s := Ship.new(stack, c.team.levels.duplicate()); s.epoch = c.time if sim else c.aloft[p]["start"]
	var m := Mission.new(c, p); s.on_step = func(dt: float) -> void: m.step(s, dt)
	s.challenges["rescue"] = Rescue.new(); s.challenges["rescue"].begin(s, v)      # im Spiel noch aus, siehe READY
	v["ship"] = s; v["mission"] = m
	return v

## Verbrennt den Rest abwechselnd vor und zurück, die Bahn bleibt dabei fast gleich.
func _drain(s) -> void:
	var way := 1.0
	while s.delta_v() > 0.0: burn(s, atan2(s.vy * way, s.vx * way)); way = -way
	off(s)

## Rechnet den Flug ab wie player_view.gd.
func _settle(v: Dictionary) -> Array:
	var s = v["ship"]; var c: Campaign = v["camp"]
	var lines: Array = s.challenges["rescue"].result(s, v)
	c.team.crew.after_flight(v["pilot"], s.outcome == "crash", 0.0, c.week); c.land(v["player"], s.t)
	return lines

func _again(c: Campaign) -> Campaign:
	var n := Campaign.new(1); n.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); return n

func _fresh() -> Campaign:
	var c := Campaign.new(21); c.decide(); c.agree(0); c.agree(1); camp = c; return c

## Der ganze Weg an der Erde: hinauf, Tank leer, rufen, speichern, warten, abgeholt werden.
func t_gestrandet() -> void:
	var c := _fresh(); var v := _start(c, 0, SMALL); var s = v["ship"]; var rule = s.challenges["rescue"]; var who: String = v["pilot"]
	check(who != "" and not rule.can_call(s), "Auf der Rampe darf niemand rufen")
	check(orbit(s) and not rule.can_call(s), "Mit Treibstoff im Orbit darf niemand rufen")
	_drain(s); check(s.orbit()[1] > Ship.ATMO and rule.can_call(s), "Mit leerem Tank geht der Notruf nicht: %s" % [s.orbit()])
	check(not s.hands_off() and v["mission"].done.has("s_orbit") and not v["mission"].done.has("s_oret"), "Aufträge stimmen nicht: %s" % [v["mission"].done])
	# Der andere ist schon unterwegs und sieht die Kapsel, sobald sie ruft
	var w := _start(c, 1, SMALL); check(w["ship"].targets.size() == 3, "Ohne Notruf gibt es schon ein Ziel mehr")
	rule.call_help(s); check(s.outcome == Rescue.CALLED, "Der Ruf beendet den Flug nicht")
	var at := Vector2(s.x, s.y); var now: float = s.now(); var money := c.team.money; var lines := _settle(v)
	check(lines.size() == 1 and c.team.money == money, "Abrechnung: %s" % [lines])
	var id := "kapsel_" + who; w["ship"].predict(); check(id in w["ship"].targets and Ship.target_body(id) == Ship.ERDE, "Der andere sieht die Kapsel nicht")
	var there := Ship.target_state(id, now); var off_by := absf(angle_difference(atan2(there[1], there[0]), at.angle()))
	check(off_by < 0.001 and absf(Vector2(there[0], there[1]).length() - at.length()) < 3000.0, "Die Kapsel steht woanders: %.4f rad, %d m" % [off_by, Vector2(there[0], there[1]).length() - at.length()])
	w["ship"].outcome = "abort"; check(_settle(w).is_empty() and c.team.crew.stranded.size() == 1, "Abbrechen strandet jemanden")
	# Fehlt, auch nach dem Laden
	check(c.team.crew.away(who, c.week) != "" and c.team.crew.pilot(0, c.week) == "", "%s fliegt weiter mit" % who)
	var n := _again(c); check(n.team.crew.stranded.keys() == [who] and range(3).all(func(i: int) -> bool: return is_equal_approx(n.team.crew.stranded[who][["body", "r", "start"][i]], c.team.crew.stranded[who][["body", "r", "start"][i]])), "Geladen: %s statt %s" % [n.team.crew.stranded, c.team.crew.stranded])
	check(n.team.crew.stranded[who]["body"] is int and n.team.crew.stranded[who]["week"] is int, "Nach dem Laden sind Zahlen keine ganzen mehr")
	Ship.TARGETS.erase(id); var x := _start(n, 1, SMALL); check(id in x["ship"].targets and absf(Ship.target_state(id, now)[0] - there[0]) < 0.01, "Nach dem Laden steht die Kapsel woanders"); n.aloft[1] = {}
	# Zwei volle Wochen Zeit, dann bringt das Schiff die Person heim
	for i in 2:
		n.next_week(); check(n.team.crew.away(who, n.week) != "", "%s ist nach %d Wochenenden schon zurück" % [who, i + 1])
	money = n.team.money; var r := n.next_week()
	var bill: Array = r["own"].filter(func(l: Array) -> bool: return l[0].begins_with("Abholschiff")); check(bill.size() == 1 and bill[0][1] == -Rescue.PICKUP, "Rechnung: %s" % [r["own"]])
	check(n.team.money == money + r["total"] and n.team.crew.stranded.is_empty() and n.team.crew.members.has(who), "Nicht zurück: %s" % n.team.crew.stranded)
	check(n.team.crew.pilot(0, n.week) == who and _start(n, 1, SMALL)["ship"].targets.size() == 3, "Danach ist nicht alles wie vorher"); Ship.TARGETS.erase(id)
	verdict("GESTRANDET")

## Am Mond gilt dasselbe. Anwählbar wird die Kapsel dort erst, wenn Karte und Nahansicht Mondziele zeichnen.
func t_gestrandet_mond() -> void:
	var c := _fresh(); var v := _start(c, 1, ["kapsel", "tank_s", "funke"]); var s = v["ship"]; var rule = s.challenges["rescue"]
	moon_orbit(s, 20000.0, 1.0); _drain(s); check(rule.can_call(s), "Am Mond geht der Notruf nicht: %s" % [s.orbit()])
	rule.call_help(s); _settle(v); var o: Dictionary = c.team.crew.stranded[v["pilot"]]
	check(o["body"] == Bodies.MOND and o["player"] == 1 and "Mond" in c.team.crew.away(v["pilot"], c.week), "Falscher Himmelskörper: %s" % o)
	var there := Ship.circle_state(o["body"], o["r"], o["start"], s.now()); check(Vector2(there[0] - s.x, there[1] - s.y).length() < 2000.0, "Die Kapsel steht woanders")
	check(_start(c, 0, SMALL)["ship"].targets.size() == 3, "Ein Mondziel stünde auf der Karte an der Erde")
	verdict("GESTRANDET_MOND")

## Wer nicht rufen darf, und was mit Geld, Rundenende und alten Ständen ist.
func t_gestrandet_grenzen() -> void:
	var c := _fresh()
	# Kreisbahn um die Erde in dieser Höhe, der tiefste Punkt low darunter, Tank leer
	var up := func(stack: Array, high: float, low := 0.0, sim := false) -> Dictionary:
		var v := _start(c, 0, stack, sim); var s = v["ship"]; s.next_stage(); s.throttle = 0.0; s.grounded = false; var r: float = Ship.RADIUS[0] + high; s.x = 0.0; s.y = r
		s.vx = sqrt(Ship.MU[0] * 2.0 * (r - low) / (r * (2.0 * r - low))); s.vy = 0.0; s.max_alt = high; c.aloft[0] = {}; c.used[0] = 0
		for g in s.segs: g["fuel"] = 0.0
		return v
	var can := func(v: Dictionary) -> bool: return v["ship"].challenges["rescue"].can_call(v["ship"])
	var top := ["kapsel", "tank_s", "funke"]
	check(can.call(up.call(top, 40000.0)), "Der Normalfall geht nicht")
	check(not can.call(up.call(top, 40000.0, 25000.0)), "Wer in die Luft eintaucht, kommt von selbst heim")
	check(not can.call(up.call(["sonde", "tank_s", "funke"], 40000.0)), "Eine Sonde hat niemanden an Bord")
	check(not can.call(up.call(top, 40000.0, 0.0, true)), "Im Simulator strandet jemand wirklich")
	var v: Dictionary = up.call(top, 40000.0); v["ship"].bottom()["regen"] = 0.1; check(not can.call(v), "Ein Tank, der sich füllt, zählt als leer")
	v = up.call(top, 40000.0); v["ship"].vx *= 1.5; check(not can.call(v), "Auf der Flucht ist keine stabile Bahn")
	c.team.crew.jobs[c.team.crew.pilot(0, 1)] = ""; check(not can.call(up.call(top, 40000.0)), "Ohne Besatzung ruft niemand")
	# Mehr als da ist, kostet es nie, und am Ende der Runde bleibt niemand oben
	c.team.crew.stranded = {"bo": {"body": 0, "r": 160000.0, "start": 0.0, "player": 0, "week": 1}}; c.week = 3; c.team.money = -Campaign.new(1).grant() * 5; var lines: Array = [["Förderung", 100]]
	Rescue.week_end(c, lines); check(lines[-1][1] == 0 and c.team.crew.stranded.is_empty(), "Das Abholschiff kostet mehr, als da ist: %s" % [lines])
	c.team.crew.stranded = {"bo": {"body": 0, "r": 160000.0, "start": 0.0, "player": 0, "week": 12}}; c.week = 12; c.next_week(); check(c.over and c.team.crew.stranded.is_empty(), "Nach Woche 12 sitzt noch jemand im All")
	# Stände von früher kennen das Feld nicht
	var d: Dictionary = JSON.parse_string(JSON.stringify(_fresh().to_dict())); d["team"]["crew"].erase("stranded"); var n := Campaign.new(1); n.from_dict(d); check(n.team.crew.stranded.is_empty(), "Alter Stand lädt nicht")
	verdict("GESTRANDET_GRENZEN")
