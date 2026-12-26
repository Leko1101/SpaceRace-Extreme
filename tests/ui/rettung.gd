extends "res://tests/ui/helfer.gd"
## Notruf im Orbit mit echten Tasten, für beide Personen: Hinweis, halten, Abrechnung, und die wartende Kapsel auf der Karte der anderen.
const Ship = preload("res://scripts/ship.gd")
const Rescue = preload("res://scripts/challenges/rescue.gd")
const W = preload("res://scripts/widgets.gd")

## Startet mit der echten Taste und setzt das Schiff mit leerem Tank auf eine Kreisbahn.
func strand(p: int, extra: Array, angle: float) -> void:
	var v = main.views[p]; v.prog.stack = ["kapsel"] + extra + ["tank_m", "merkur"]; await press(p, "start"); await frames(2)
	check(v.mode == "flug" and not v.simulation, "Person %d fliegt nicht: %s" % [p + 1, main.camp.launch_problem(p)])
	v.ship.challenges["rescue"] = Rescue.new(); v.ship.challenges["rescue"].begin(v.ship, v)      # im Spiel noch aus, siehe READY
	var s = v.ship; s.next_stage(); s.throttle = 0.0; s.grounded = false; s.bottom()["fuel"] = 0.0; var r := 160000.0; var speed := sqrt(Ship.MU[0] / r)
	s.x = r * cos(angle); s.y = r * sin(angle); s.vx = sin(angle) * speed; s.vy = -cos(angle) * speed; s.max_alt = 60000.0; await frames(20)

func hold(p: int, action: String, secs: float) -> void:
	Input.action_press("p%d_%s" % [p, action]); await create_timer(secs).timeout; Input.action_release("p%d_%s" % [p, action]); await frames(2)

func test() -> void:
	fresh(); await begin(); var c = main.camp; c.team.levels["satellit"] = 1; var place = func(v, kind: String): return v.flight.scenes.filter(func(sc) -> bool: return sc.get_script().resource_path.ends_with(kind))[0]
	for p in 2: check(C.KEYS[p].has("payload") and C.PAD_BUTTONS.has("payload"), "Der Notruf hat keine Taste")
	# Person 1 hat noch einen Satelliten: Dieselbe Taste setzt erst ihn aus, dann ruft sie
	await strand(0, ["satellit"], 1.2); await strand(1, [], 1.9); var a = main.views[0]; var b = main.views[1]
	for v in [a, b]:
		var sc = place.call(v, "rescue.gd"); var line: Array = sc.hint(v.ship, v.labels()); check(line.size() == 2 and "Hilfe rufen" in line[1], "Kein Hinweis: %s" % [line])
		check(v.flight.size.x <= 642.0 and W.text_width(line[1], 16) + 80.0 < v.flight.size.x, "Hinweis zu breit")
	await shot("rettung_1_hinweis")
	await press(0, "payload"); check(c.team.sats == 1 and a.ship.outcome == "", "Der Satellit bleibt an Bord")
	# Kurz drücken ruft noch nicht
	await hold(1, "payload", 0.4); check(b.ship.outcome == "", "Ein kurzer Druck strandet jemanden")
	Input.action_press("p1_payload"); await create_timer(0.6).timeout; await shot("rettung_2_halten"); await create_timer(0.7).timeout; Input.action_release("p1_payload")
	check(b.ship.outcome == "gestrandet", "Halten ruft nicht: %s" % b.ship.outcome); await create_timer(2.0).timeout
	check(b.mode == "ergebnis" and c.team.crew.stranded.size() == 1, "Keine Abrechnung: %s" % b.mode)
	# Person 1 fliegt noch und hat die Kapsel jetzt als Ziel
	var id := "kapsel_" + str(c.team.crew.stranded.keys()[0]); check(id in a.ship.targets, "Kein neues Ziel: %s" % [a.ship.targets])
	for who in c.team.crew.PEOPLE: check(W.text_width("Kapsel " + c.team.crew.first_name(who), 14) < 104.0, "Zielname zu breit für die Bahnwerte: %s" % who)
	while a.ship.target != id and a.ship.targets.has(id): await press(0, "target")
	await press(0, "map"); await create_timer(0.8).timeout; await shot("rettung_3_karte"); await press(0, "map")
	var t := Ship.target_state(id, a.ship.now()); a.ship.x = t[0] + 12.0; a.ship.y = t[1] + 4.0; a.ship.vx = t[2]; a.ship.vy = t[3]; await create_timer(1.2).timeout; await shot("rettung_4_nah")
	await hold(0, "payload", 1.3); await create_timer(2.0).timeout; check(a.mode == "ergebnis" and c.team.crew.stranded.size() == 2, "Person 1 kann nicht rufen: %s" % a.mode)
	for p in 2: await press(p, "ok"); main.views[p].hangar.set_tab(6 if p == 0 else 0)
	await frames(10); await shot("rettung_5_besatzung")
	for i in 3:
		c.ready[0] = true; c.ready[1] = true; await frames(20); check(main.state == "bericht", "Kein Wochenbericht: %s" % main.state)
		if i == 2: await create_timer(1.0).timeout; await shot("rettung_6_bericht")
		await begin()
	check(c.team.crew.stranded.is_empty(), "Niemand holt sie ab: %s" % c.team.crew.stranded)
