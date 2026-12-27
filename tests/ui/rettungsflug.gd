extends "res://tests/ui/helfer.gd"
## Rettungsflug mit echten Tasten: der Auftrag auf der Tafel, Treibstoff abgeben, an Bord nehmen, und dass alles auf 640 px passt.
const Ship = preload("res://scripts/ship.gd")
const Rescue = preload("res://scripts/challenges/rescue.gd")
const W = preload("res://scripts/widgets.gd")
const Lang = preload("res://scripts/lang.gd")

## Lässt jemanden aus der Besatzung wirklich warten, gebucht wie nach dem Notruf.
func strand(who: String, body: int, high: float, fuel := 0.2) -> Dictionary:
	var c = main.camp; c.team.crew.stranded[who] = {"body": body, "r": Ship.RADIUS[body] + high, "start": 0.8, "player": 0, "week": c.week, "fuel": fuel}
	Rescue._ask(c, who, c.contracts.size()); return c.contracts[-1]

## Startet mit der echten Taste und setzt das Schiff neben die Kapsel.
func beside(p: int, stack: Array, who: String, off_by := 14.0) -> void:
	var v = main.views[p]; v.hangar.set_tab(0); await frames(2); v.prog.stack = stack + ["trenner", "tank_l", "merkur"]; await press(p, "start"); await frames(2)
	check(v.mode == "flug" and not v.simulation, "Person %d fliegt nicht: %s" % [p + 1, main.camp.launch_problem(p)])
	var s = v.ship; var id := "kapsel_" + who; check(id in s.targets, "Kein Ziel: %s" % [s.targets]); s.segs.pop_back(); s.next_stage(); s.throttle = 0.0; s.grounded = false; s.body = Ship.target_body(id); s.target = id; s.max_alt = 60000.0
	var t: Array = Ship.target_state(id, s.now()); s.x = t[0] + off_by; s.y = t[1] + 3.0; s.vx = t[2]; s.vy = t[3]; await frames(20)

func hold(p: int, secs: float) -> void:
	Input.action_press("p%d_payload" % p); await create_timer(secs).timeout; Input.action_release("p%d_payload" % p); await frames(3)

func place(v): return v.flight.scenes.filter(func(sc) -> bool: return sc.get_script().resource_path.ends_with("/rescue.gd"))[0]

func way(v) -> String:
	return place(v)._way(v.ship, place(v)._mate(v.ship)) if place(v)._mate(v.ship) != "" else ""

func test() -> void:
	fresh(); await begin(); var c = main.camp; var a = main.views[0]; var b = main.views[1]; var crew: Array = c.team.crew.members.duplicate()
	for id in ["kapsel_l", "schirm", "luna", "tank_l", "merkur", "trenner"]: c.team.levels[id] = 1
	var free: Array = crew.filter(func(w: String) -> bool: return not c.team.crew.jobs[w].begins_with("flug")); check(free.size() >= 1, "Zu kleine Besatzung"); var first: String = free[0]
	var job := strand(first, 0, 60000.0)
	# Die Tafel zeigt den Auftrag, die Wochenaufträge zählen wie vorher
	for p in 2:
		main.views[p].hangar.set_tab(2); var list: Array = main.views[p].hangar.board(); check(job in list, "Der Auftrag steht nicht auf der Tafel"); main.views[p].hangar.board_cursor = list.find(job)
	await frames(10); await shot("rettungsflug_1_tafel")
	# Person 1 hat beide Wege: kurz drücken wechselt, halten hilft
	await beside(0, ["kapsel_l", "schirm", "tank_m", "luna"], first); await beside(1, ["kapsel", "schirm", "tank_m", "luna"], first, -20.0); check(a.flight.size.x <= 642.0, "Nicht auf halber Breite")
	check(way(a) == Rescue.FUEL and way(b) == Rescue.FUEL, "Falscher Weg: %s, %s" % [way(a), way(b)]); await shot("rettungsflug_2_angekommen")
	await hold(0, 0.15); check(way(a) == Rescue.BOARD and a.ship.passengers == 0, "Kurz drücken wechselt nicht: %s" % way(a)); await hold(1, 0.15); check(way(b) == Rescue.FUEL, "Ein Weg, der nicht geht: %s" % way(b))
	await hold(0, 0.6); check(a.ship.passengers == 0 and way(a) == Rescue.BOARD, "Zu kurz gehalten, und doch passiert etwas")
	for v in [a, b]:
		for w in [Rescue.FUEL, Rescue.BOARD]:
			for who in c.team.crew.PEOPLE: check(W.text_width("halten: " + place(v)._deed(w, who), 16) + 80.0 < v.flight.size.x, "Hinweis zu breit: %s" % who)
	check(W.text_width("kurz drücken wechselt zu: Treibstoff abgeben", 14) + 80.0 < a.flight.size.x and W.text_width("%s t für den Heimweg der Kapsel. Dir bleiben %d m/s." % ["0,2", 1234], 14) + 40.0 < a.flight.size.x, "Zeile zu breit")
	Input.action_press("p0_payload"); await create_timer(0.7).timeout; await shot("rettungsflug_3_halten"); await create_timer(0.6).timeout
	check(a.ship.passengers == 1 and way(a) == "" and a.ship.outcome == "", "Nicht an Bord: %d" % a.ship.passengers); await create_timer(1.4).timeout
	check(a.ship.outcome == "", "Weiter gehalten ruft selbst um Hilfe"); Input.action_release("p0_payload"); await frames(3)
	check(way(b) == "" and "Spieler 1" in place(b)._rule(b.ship).problem(b.ship, first, Rescue.FUEL), "Zwei retten dieselbe Person"); await shot("rettungsflug_4_an_bord")
	# Sicher auf der Erde: bezahlt, und in der Abrechnung steht es
	var money: int = c.team.money; a.ship.outcome = "recovered"; a.ship.on_step.call(0.01); await create_timer(2.5).timeout
	check(a.mode == "ergebnis" and job["done"] == c.week and c.team.money >= money + 600 and not c.team.crew.stranded.has(first), "Nicht gerettet: %s, %s" % [a.mode, job])
	check(a.result_lines.any(func(l: Array) -> bool: return "zu Hause" in l[1]), "Fehlt in der Abrechnung: %s" % [a.result_lines]); await shot("rettungsflug_5_abrechnung")
	b.ship.outcome = "abort"; await create_timer(2.5).timeout
	for p in 2: await press(p, "ok")
	# Am Mond, für beide mit der eigenen Taste
	for p in 2:
		job = strand(first, 1, 35000.0); await beside(p, ["kapsel", "schirm", "tank_m", "luna"], first); if p == 0: await shot("rettungsflug_6_mond")
		check(way(main.views[p]) == Rescue.FUEL, "Am Mond geht nichts"); await hold(p, 1.3)
		check(job["done"] == 0 and first in place(main.views[p])._rule(main.views[p].ship).fueled and main.views[p].ship.outcome == "", "Person %d: Treibstoff nicht abgegeben" % (p + 1)); if p == 1: await shot("rettungsflug_7_treibstoff")
		# Person 1 landet und bekommt den Lohn, Person 2 bricht ab und geht leer aus
		main.views[p].ship.outcome = "recovered" if p == 0 else "abort"; main.views[p].ship.on_step.call(0.01); await create_timer(2.5).timeout
		check(c.team.crew.stranded.is_empty() and job["done"] == (c.week if p == 0 else 0) and (p == 0 or not job in c.contracts), "Person %d: falsch abgerechnet, %s" % [p + 1, job]); if p == 1: await shot("rettungsflug_9_ohne_lohn")
		await press(p, "ok")
	# Wer gar nicht helfen kann, liest beim Ankommen, woran es liegt
	strand(first, 0, 60000.0, 0.0); await beside(0, ["kapsel", "schirm", "tank_m", "luna"], first); check(way(a) == "" and "Große Kapsel" in place(a)._reason(a.ship), "Kein Grund: %s" % place(a)._reason(a.ship)); await shot("rettungsflug_8_kein_platz")
