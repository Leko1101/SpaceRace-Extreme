extends "res://tests/ui/helfer.gd"
## Landelichter mit echten Tasten an allen drei Orten: Eine Hälfte landet, die andere fährt den Rover. Tastatur, Controller und Ersatztasten, dazu Bilder,
## wenn SHOTS gesetzt ist.
## lauf: takt bild
const Base = preload("res://scripts/projects/moonbase.gd")
const Bot = preload("res://tests/bots/landelichter.gd")
const Lights = preload("res://scripts/challenges/lights.gd")
const LANDER := ["sonde", "l1", "beine", "tank_m", "tank_m", "wespe", "wespe", "wespe"]

var bot := Bot.new()
var down := {}                      # gerade gedrückte Tasten

## Gemalt wird nur für die Bilder. Das spart ohne Grafikkarte fast die ganze Zeit und geht, weil mit "takt" jedes Bild gleich viel Spielzeit ist.
func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true; await frames(2); await super.shot(name); RenderingServer.render_loop_enabled = false

func test() -> void:
	RenderingServer.render_loop_enabled = false; Parts.moon = true
	await tour("ebene", 0, true); await tour("hoehle", 1, false); await tour("suedpol", 0, false)
	await damaged()
	check(bot.bad.is_empty(), "%s" % [bot.bad]); C.pad = -1; C.setup(); Parts.moon = false

func key(p: int, action: String, on: bool) -> void:
	var id := "%d %s" % [p, action]
	if down.get(id, false) == on: return
	down[id] = on; var e: InputEvent
	if p == 1 and C.has_pad() and action in ["thr_up", "thr_down"]: e = InputEventJoypadMotion.new(); e.device = C.pad; e.axis = JOY_AXIS_TRIGGER_RIGHT if action == "thr_up" else JOY_AXIS_TRIGGER_LEFT; e.axis_value = float(on)
	elif p == 1 and C.has_pad(): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]; e.pressed = on
	else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]; e.pressed = on
	Input.parse_input_event(e)

## Eingaben von -1 bis 1 als Tasten.
func keys(p: int, turn: float, thrust: float) -> void:
	key(p, "left", turn < -0.5); key(p, "right", turn > 0.5); key(p, "thr_down", thrust < -0.5); key(p, "thr_up", thrust > 0.5)

## Werkstatt mit stehender Basis am Ort und einem Modul, das noch fehlt.
func prepare(site: String) -> void:
	fresh(); var c = bot.with_base(site); main.camp = c; for v in main.views: v.camp = c; v.reset(); v.messages.list.clear()
	main.joint.reset(); main._start(); await frames(12); check(c.add_module(0, "wohnen", {"suedpol": Vector2i(3, 3), "ebene": Vector2i(2, 3), "hoehle": Vector2i(2, 4)}[site], c.team.base) == "", "Einzeichnen"); c.build_module(0, "l1")

func start(p: int, high: float) -> Object:
	var a = main.views[p]; a.prog.stack = LANDER.duplicate(); a.launch(); var s = a.ship; s.next_stage(); s.throttle = 0.0
	s.grounded = false; s.body = 1; s.max_alt = 1.2e6; var way: float = Base.SITES[s.site]["angle"] + 40.0 / Base.MOON; var r := Base.MOON + high
	s.x = cos(way) * r; s.y = sin(way) * r; s.vx = -cos(way) * 25.0; s.vy = -sin(way) * 25.0; s.ang = way; s.predict(); return s

func tour(site: String, p: int, pad: bool) -> void:
	C.pad = 0 if pad else -1; C.setup(); down = {}; await prepare(site)
	var q := 1 - p; var a = main.views[p]; var b = main.views[q]; var j = main.joint; var s = start(p, 1100.0); await frames(20)
	check(b.card.visible and j.role["id"] == "lights", "%s: kein Ruf" % site); await shot("lichter_%s_1_ruf" % site)
	await press(q, "payload"); check(b.mode == "hilfe" and j.helping(p), "%s: Annehmen" % site); await frames(5); await shot("lichter_%s_2_garage" % site)
	var l = s.challenges["lights"]; check(b.role_keys().all(func(k: Array) -> bool: return b.labels().get(k[0], "") != ""), "Tastenhilfe"); check(l.site() == site and l.d == Lights.SITES[site]["home"], "Startplatz")
	# Das erste Licht mit echten Tasten, dabei bleibt das Schiff ungestört
	var hand := Bot.Hand.new(3, false); hand.wrong = 0.0; var fly := Bot.Hand.new(3, false); fly.wrong = 0.0; var n := 0
	while not l.is_lit(l.spots()[0]) and n < 60 * 40:
		n += 1; var o: Array = bot.driver(l, hand, 1.0); keys(q, o[0], 0.0); key(q, "payload", o[2]); steer(p, s, fly, true); await process_frame
	check(l.good() == 1, "%s: Kein Licht mit echten Tasten, Rover bei %.1f" % [site, l.d]); keys(q, 0.0, 0.0); key(q, "payload", false); await frames(3); await shot("lichter_%s_3_licht" % site)
	check(a.messages.list.any(func(m: Dictionary) -> bool: return "Licht 1 von 3" in m["text"]), "%s: Meldung bei der fliegenden Person" % site)
	# Dieselbe Taste hebt es auf und stellt es wieder hin
	l.work = 0.0; await press(q, "payload"); check(l.good() == 0, "%s: Aufheben" % site); l.work = 0.0; await press(q, "payload"); check(l.good() == 1, "%s: Wieder aufstellen" % site)
	l.lamps.append(l.spots()[1]); l.work = 0.0; l.d = l.spots()[2] - 1.0; l.v = 0.0; await frames(4); await shot("lichter_%s_4_drittes" % site); await press(q, "payload"); check(l.row(), "%s: Reihe" % site); await frames(20)
	# Der Rover steht im Weg: Beide Hälften sagen es, das Schiff wartet
	l.d = 4.0; l.work = 0.0; n = 0
	while s.clearance() > 175.0 and n < 60 * 60: n += 1; steer(p, s, fly, true); await process_frame
	check(a.flight.hud._hint(s, a.labels())[1].contains("Rover") and s.outcome == "", "%s: Keine Warnung, %.0f m" % [site, s.clearance()]); await shot("lichter_%s_5_im_weg" % site)
	# Am Südpol ist es bei 60 m so steil, dass ein stehender Rover zum Platz zurückrutscht. Sicher steht er dort in der Garage.
	l.d = 60.0 if site == "ebene" else Lights.SITES[site]["home"]; n = 0; var low := false
	while a.mode == "flug" and not s.grounded and s.outcome == "" and n < 60 * 90:
		n += 1; steer(p, s, fly, false); await process_frame
		if not low and s.clearance() < 60.0: low = true; await shot("lichter_%s_6_landung" % site)
	keys(p, 0.0, 0.0); await frames(6); check(s.grounded and s.outcome == "" and l.over and not l.hurt, "%s: Landung %s, v %.1f" % [site, s.outcome, s.impact_speed])
	check(b.mode == "hangar" and j.state == "" and b.messages.list.any(func(m: Dictionary) -> bool: return "heil" in m["text"]), "%s: Die helfende Person kommt nicht zurück" % site); await shot("lichter_%s_7_gelandet" % site)
	key(p, "abort", true); await frames(80); key(p, "abort", false); await frames(5); check(a.mode == "ergebnis" and a.result_lines.any(func(z: Array) -> bool: return z[0] == "Landelichter"), "%s: Abrechnung %s" % [site, a.result_lines]); await shot("lichter_%s_8_abrechnung" % site)

func steer(p: int, s, hand, wait: bool) -> void:
	if s.outcome != "" or s.grounded: return
	var sas: int = s.sas; bot.pilot(s, hand, wait); keys(p, s.turn_input, s.throttle_input); s.sas = 0 if sas != 0 else sas

## Ein kaputter Rover: Niemand wird gerufen, die Anzeige sagt warum, auch nach dem Laden.
func damaged() -> void:
	C.pad = -1; C.setup(); down = {}; await prepare("ebene"); Lights.damage(main.camp); main.save_game(); check(main.load_slot(main.SAVE_PATH) or main.load_slot(main.BACKUP_PATH), "Laden"); await frames(10)
	check(Lights.broken(main.camp), "Nach dem Laden ist der Rover heil"); var s = start(0, 1100.0); await frames(30); check(main.joint.state == "" and not main.views[1].card.visible, "Ruf trotz Schaden"); await shot("lichter_kaputt"); s.outcome = "abort"; main.views[0].finish_flight(); await frames(5)
