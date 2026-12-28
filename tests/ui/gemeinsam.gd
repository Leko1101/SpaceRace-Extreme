extends "res://tests/ui/helfer.gd"
## lauf: takt bild
## Gemeinsames Manöver mit echten Tasten: rufen, annehmen, helfen, Pause, vorspulen, aussteigen, speichern und laden. Beide Richtungen, mit Attrappe.
const Challenges = preload("res://scripts/challenges/index.gd")
const Bot = preload("res://tests/bots/gemeinsam.gd")
const Scene = preload("res://scripts/scenes/scene.gd")

## Der Ort der Attrappe: zeichnet auf der Hälfte der helfenden Person.
class Ort extends Scene:
	var areas: Array = []
	func draw_role(id: String, ship, ci: CanvasItem, area: Rect2) -> bool:
		if id != "trommel": return false
		areas.append(area)
		var c := area.get_center(); var spin: float = ship.challenges["trommel"].spin
		ci.draw_arc(c, 120.0, 0, TAU, 48, Style.METAL, 6.0); ci.draw_line(c, c + Vector2.from_angle(spin * 6.0) * 120.0, view.color, 5.0)
		return true

func hold(p: int, action: String, on: bool) -> void:
	var e: InputEvent
	if p == 1 and C.has_pad() and C.PAD_BUTTONS.has(action): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]
	else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]
	e.pressed = on; Input.parse_input_event(e); await frames(2)

## Die wartende oder sichtbare Meldung mit diesem Text, {} wenn sie schon weg ist.
func told(v, what: String) -> Dictionary:
	for m in v.messages.list: if m["text"] == what: return m
	return {}

func orbit(s) -> void:
	s.grounded = false; s.ignited = true; s.heat_proof = true; s.max_alt = 90000.0; s.target = "station"
	var r := 190000.0; s.x = 0.0; s.y = r; s.vx = sqrt(s.MU[0] / r); s.vy = 0.0; s.predict()

func test() -> void:
	Challenges.scripts["trommel"] = Bot.Trommel
	for p in 2: await round_with(p)
	await with_pad()
	Challenges.scripts.erase("trommel")

## Person 2 hilft mit dem Controller: B nimmt an, der Trigger wirkt, RB stimmt zu, die View-Taste steigt aus.
func with_pad() -> void:
	fresh(); await begin(); C.pad = 0; C.setup(); var a = main.views[0]; var b = main.views[1]; var j = main.joint
	a.prog.stack = ["kapsel", "schirm", "tank_m", "funke"]; a.prog.levels["computer"] = 3; a.launch(); orbit(a.ship); await frames(20); check(b.card.visible and b.labels()["payload"] == "B", "Ruf mit Controller")
	await press(1, "payload"); check(b.mode == "hilfe", "B nimmt nicht an")
	for v in [1.0, 0.0]:
		var e := InputEventJoypadMotion.new(); e.device = 0; e.axis = JOY_AXIS_TRIGGER_RIGHT; e.axis_value = v; Input.parse_input_event(e); await frames(4)
		check(absf(a.ship.challenges["trommel"].seen["thrust"] - v) < 0.01 and a.ship.throttle == 0.0, "Trigger: %s" % a.ship.challenges["trommel"].seen)
	await shot("gemeinsam_pad"); await press(0, "skip"); await press(1, "skip"); check(a.ship.skip_left > 0.0, "RB stimmt nicht zu"); a.ship.stop_skip()
	await hold(1, "abort", true); await frames(70); check(b.mode == "hangar" and j.waits(0), "View-Taste steigt nicht aus"); await hold(1, "abort", false)
	C.pad = -1; C.setup(); fresh(); j.reset()

## p fliegt, die andere Person hilft.
func round_with(p: int) -> void:
	fresh(); main.joint.reset(); await begin(); var q := 1 - p; var a = main.views[p]; var b = main.views[q]; var j = main.joint; var camp = main.camp
	var place := Ort.new(); place.flight = b.flight; b.flight.scenes.push_front(place)
	a.prog.stack = ["kapsel", "schirm", "tank_m", "funke"]; a.prog.levels["computer"] = 3; var saved: Dictionary = camp.to_dict().duplicate(true)
	check(not b.card.visible and a.flight.process_mode == Node.PROCESS_MODE_INHERIT, "Ein Ruf ohne Flug")
	a.launch(); orbit(a.ship); var s = a.ship; var h = s.challenges["trommel"]; await frames(20)
	check(b.card.visible and b.mode == "hangar" and a.mode == "flug", "Kein Ruf in der Werkstatt"); check(b.card.position.y + b.card.size.y <= b.size.y - b.hangar.HELP, "Der Ruf verdeckt die Tastenhilfe"); await shot("gemeinsam_%d_ruf" % p)
	# Antworten auf Tasten gehen vor, danach ist der Ruf wieder da
	b.toast("Antwort", 0.3, 0); await frames(3); check(not b.card.visible, "Der Ruf verdeckt eine Antwort"); await frames(30); check(b.card.visible, "Der Ruf kommt nicht wieder")
	if q == 0: await click(b.card, b.card.size * 0.5)
	else: await press(q, "payload")
	check(b.mode == "hilfe" and j.helping(p) and b.desk.visible and not b.hangar.visible, "Annehmen: %s" % b.mode); check(camp.starts_left(q) == 3 and camp.starts_left(p) == 2 and camp.aloft[q].is_empty(), "Helfen kostet einen Start")
	await frames(3); check(not place.areas.is_empty() and place.areas[-1].size.x == b.size.x and place.areas[-1].size.y > 350.0, "Das Bild der Rolle fehlt")
	check(b.role_keys()[0] == ["turn", "bremsen"] and b.role_keys().all(func(k: Array) -> bool: return b.labels().get(k[0], "") != ""), "Tastenhilfe der Rolle")
	# Helfen mit den eigenen Tasten
	s.sas = 0; await frames(2); s.om = 0.0      # sonst dreht der Navigator die Nase nach seinem Plan
	var spin: float = h.spin; var ang: float = s.ang; await hold(q, "right", true); await frames(10); await hold(q, "right", false); check(h.spin < spin and s.ang == ang, "Die zweite Rolle lenkt nicht oder lenkt die Rakete"); await press(q, "payload"); check(h.clamps == 1, "Klammern: %d" % h.clamps)
	await shot("gemeinsam_%d_hilfe" % p)
	# Pause gilt für beide
	await press(q, "menu"); var t: float = s.t; var done: float = h.time; await frames(20); check(main.state == "pause" and s.t == t and h.time == done, "Die Pause hält nicht beide an"); main.resume(); await frames(10); check(s.t > t and b.mode == "hilfe" and j.helping(p), "Nach der Pause geht es nicht weiter")
	# Vorspulen und Zeitraffer nur gemeinsam
	await press(p, "skip"); await frames(5); check(s.skip_left == 0.0 and j.status(q)[0] == "skip", "Vorspulen mit einer Stimme: %s" % s.skip_left); await shot("gemeinsam_%d_wunsch" % p)
	await press(q, "skip"); check(s.skip_left > 0.0 and j.status(p) == j.status(q), "Vorspulen mit zwei Stimmen: %s" % [j.status(p)]); await shot("gemeinsam_%d_spult" % p); s.stop_skip(); await frames(2)
	for who in [p, q]:
		await hold(who, "hold", true); t = s.t; await frames(10); check(s.t - t < 0.3, "Zeitraffer durch Person %d allein" % (who + 1)); await hold(who, "hold", false)
	for who in 2: await hold(who, "hold", true)
	t = s.t; await frames(10); check(s.t - t > 0.5 and "beide" in j.status(p)[1], "Kein gemeinsamer Zeitraffer: %f" % (s.t - t)); for who in 2: await hold(who, "hold", false)
	# Aussteigen: Der Flug steht. Weiteres Halten meldet nicht die Woche fertig
	await hold(q, "abort", true); await frames(200); check(b.mode == "hangar" and j.waits(p) and b.card.visible and not camp.ready[q], "Aussteigen: %s %s" % [b.mode, camp.ready]); await hold(q, "abort", false); t = s.t; await frames(20); check(s.t == t and a.desk.visible, "Der Flug wartet nicht"); await shot("gemeinsam_%d_wartet" % p)
	await press(q, "payload"); await frames(5); check(j.helping(p) and s.t > t and not a.desk.visible, "Rückkehr"); await hold(q, "abort", true); await frames(70); await hold(q, "abort", false); var stages: int = s.segs.size(); t = s.t
	await press(p, "ok"); await frames(10); check(j.state == "" and s.t > t and s.segs.size() == stages and not s.chute_armed and not b.card.visible, "Allein weiter: %s, %d Stufen" % [j.state, s.segs.size()])
	await press(p, "skip"); check(s.skip_left > 0.0, "Allein vorspulen geht nicht mehr"); s.stop_skip()
	# Flugende bringt die helfende Person zurück
	j.closed = [[], []]; await frames(3)
	# Was unter dem Ruf oder während der Hilfe ankommt, wartet und steht danach in der Werkstatt
	b.messages.list.clear(); b.toast("Unter dem Ruf", 0.5); await frames(40); check(b.card.visible and told(b, "Unter dem Ruf").get("left", 0.0) == 0.5, "Meldung unter dem Ruf läuft ab: %s" % [b.messages.list])
	await press(q, "payload"); check(b.mode == "hilfe", "Zweites Manöver"); b.toast("Beim Helfen", 0.5); await frames(60)
	for word in ["Unter dem Ruf", "Beim Helfen"]: check(told(b, word).get("left", 0.0) > 0.4, "Meldung läuft ungesehen ab: %s, übrig %s" % [word, b.messages.list])
	s.outcome = "abort"; a.finish_flight(); await frames(3); check(b.mode == "hangar" and j.state == "" and a.mode == "ergebnis" and b.messages.list.any(func(m: Dictionary) -> bool: return "vorbei" in m["text"]), "Nach dem Flug: %s" % b.mode)
	for word in ["Unter dem Ruf", "Beim Helfen"]:
		var seen := false; var guard := 0
		while not told(b, word).is_empty() and guard < 120: seen = seen or told(b, word)["visible"]; guard += 1; await frames(1)
		check(seen and guard < 120, "Meldung nach der Rückkehr: %s, gezeigt %s, %d Bilder" % [word, seen, guard])
	# Speichern mittendrin: beide stehen vor dem Start, auch der Start ist wieder da
	fresh(); main.joint.reset(); await begin(); a.prog.stack = ["kapsel", "schirm", "tank_m", "funke"]; a.launch(); orbit(a.ship); await frames(5); await press(q, "payload"); check(b.mode == "hilfe", "Drittes Manöver")
	main.save_game(); check(main.load_slot(main.SAVE_PATH) or main.load_slot(main.BACKUP_PATH), "Laden"); await frames(10); camp = main.camp
	check(a.mode == "hangar" and b.mode == "hangar" and j.state == "" and not b.card.visible and camp.used == [0, 0] and camp.starts_left(p) == 3 and camp.starts_left(q) == 3, "Nach dem Laden: %s %s %s %s" % [a.mode, b.mode, j.state, camp.used])
	check(camp.to_dict().keys() == saved.keys(), "Der Spielstand hat neue Werte"); b.flight.scenes.erase(place)
