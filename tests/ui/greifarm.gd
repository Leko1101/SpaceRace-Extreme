extends "res://tests/ui/helfer.gd"
## lauf: takt bild
## Greifarm zu zweit im echten Spiel: Beide Rollen steuern nur echte Tasten, in beiden Richtungen, mit Tastatur, Ersatztasten und Controller.
const Bot = preload("res://tests/bots/greifarm.gd")
const Arm = preload("res://scripts/challenges/arm.gd")
const Ship = preload("res://scripts/ship.gd")
const Station = preload("res://scripts/projects/station.gd")
const W = preload("res://scripts/widgets.gd")
const UNTEN := ["trenner", "tank_l", "titan"]

## Nimmt entgegen, was der Bot der helfenden Person sagen würde. Gedrückt wird es dann mit echten Tasten.
class Nirgends:
	func take(_turn: float, _thrust: float, _hold: bool, _payload: bool) -> void: pass

var bot = Bot.new()
var pressed := [{}, {}]

## Gemalt wird nur für die Bilder. Das spart ohne Grafikkarte fast die ganze Zeit und geht, weil mit "takt" jedes Bild gleich viel Spielzeit ist.
func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true; await frames(2); await super.shot(name); RenderingServer.render_loop_enabled = false

func test() -> void:
	RenderingServer.render_loop_enabled = false
	# Dass ein Modul groß ist, steht am Ende seiner Beschreibung. Auf der Karte im Bauplatz ist nur Platz für zwei Zeilen
	for t in Station.TYPES: check(W.para_lines(Station.TYPES[t]["desc"], main.views[0].hangar.size.x - 24.0 - 110.0) <= 2, "Beschreibung zu lang: %s" % t)
	await together(0, "tasten"); await together(1, "tasten")
	C.pad = 0; C.setup(); await together(0, "pad"); await together(1, "pad"); C.pad = -1; C.setup()
	await alone(); check(bot.failed == 0, "Der Bot meldet Fehler: %s" % [bot.bad])

## Eine Taste herunter oder herauf, nur wenn sich etwas ändert.
func set_key(p: int, action: String, on: bool) -> void:
	if pressed[p].get(action, false) == on: return
	pressed[p][action] = on; var e: InputEvent
	if p == 1 and C.has_pad() and action in ["thr_up", "thr_down", "left", "right"]: e = InputEventJoypadMotion.new(); e.device = C.pad; e.axis = C.PAD_AXES[action][0]; e.axis_value = C.PAD_AXES[action][1] * float(on)
	elif p == 1 and C.has_pad(): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]; e.pressed = on
	else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]; e.pressed = on
	Input.parse_input_event(e)

func drive(p: int, thr: float, turn: float, hold: bool) -> void:
	for k in [["thr_up", thr > 0.3], ["thr_down", thr < -0.3], ["left", turn < -0.3], ["right", turn > 0.3], ["hold", hold]]:
		if not k[1]: set_key(p, k[0], false)
	for k in [["thr_up", thr > 0.3], ["thr_down", thr < -0.3], ["left", turn < -0.3], ["right", turn > 0.3], ["hold", hold]]:
		if k[1]: set_key(p, k[0], true)

## Die Runde des Bots, Person p fliegt mit diesem Modul kurz vor der Station.
func start(p: int, uid: String):
	main._close_menu(); main.joint.reset(); main.camp = bot.with_station()
	for v in main.views: v.camp = main.camp; v.reset(); v.messages.list.clear()
	main._start(); await frames(12); var a = main.views[p]
	a.prog.stack = ["kapsel", "schirm", uid, "tank_m", "luna"] + UNTEN; var problem: String = main.camp.launch_problem(p); check(problem == "", "Start: %s" % problem); a.launch(); await frames(4)
	var s = a.ship; while s.segs.size() > 1: s.segs.pop_back()      # die erste Stufe ist längst weg
	s.target = "station"; var o: Array = Ship.target_state("station", s.now())
	s.grounded = false; s.ignited = true; s.body = 0; s.max_alt = 90000.0; s.heat_proof = true; s.throttle = 0.0; s.x = o[0] + 30.0; s.y = o[1] + 1050.0; s.vx = o[2]; s.vy = o[3] - 8.0
	for i in 1200:
		if s.docking != null: break
		await frames(1)
	check(s.docking != null, "Kein Anflug"); return s

func together(p: int, how: String) -> void:
	var q := 1 - p; var s = await start(p, "m4"); var a = main.views[p]; var b = main.views[q]; var j = main.joint; var arm = s.challenges["arm"]; var name := "greifarm_%d_%s_" % [p, how]
	await frames(5); check(s.docking is Arm.Load and j.calls(q) and b.card.visible and b.mode == "hangar", "Kein Ruf (%s)" % name); await shot(name + "1_ruf")
	await press(q, "payload"); check(b.mode == "hilfe" and j.helping(p), "Annehmen (%s): %s" % [name, b.mode])
	for k in b.role_keys(): check(b.labels().get(k[0], "") != "", "Keine Taste für %s" % [k])
	var one = Bot.Hand.new(true, 3); var two = Bot.Hand.new(true, 4); one.keys = true; two.keys = true; var none := Nirgends.new(); var seen := {}; var n := 0; var grabbing := false
	while s.docking != null and s.outcome == "" and n < 14400:
		n += 1; if not s.docking.follow: await press(p, "sas")
		if s.docking == null: break
		bot.fly(s, one, 0.0 if arm.grip else 13.0, arm.grip); s.throttle_input = 0.0; s.turn_input = 0.0; s.strafe = false
		var close: bool = two.now.get("grab", false); bot.grab(none, arm, s, two); close = close or two.now.get("grab", false)
		drive(p, one.now.get("thr", 0.0), one.now.get("turn", 0.0), one.now.get("strafe", false)); drive(q, two.now.get("thr", 0.0), two.now.get("turn", 0.0), two.now.get("hold", false))
		var r: Dictionary = arm.reading(s.docking); if r["ready"] and r["far"] < 0.7 and not arm.grip: grabbing = true
		set_key(q, "payload", grabbing and n % 6 < 3); if arm.grip: grabbing = false
		var kind := "3_griff" if arm.grip and s.docking.reading()["far"] < 8.0 else ("2_nah" if r["far"] < 4.0 and not arm.grip else ("" if n < 60 else "2_anflug"))
		if kind != "" and not seen.has(kind):
			seen[kind] = true; await shot(name + kind); var told: String = a.flight.hud._hint(s, a.labels())[1]
			check(told == ("Kein Schub, nur gerade halten" if arm.grip else "Haltet das Schiff im Rahmen still"), "Falscher Hinweis (%s): %s" % [name, told])
		await frames(1)
	for who in 2: drive(who, 0.0, 0.0, false); set_key(who, "payload", false)
	print("  %s %d Bilder, Fehlgriffe %d, %s %s" % [name, n, arm.misses, s.outcome, s.flags.keys()]); check(s.flags.has("dock_module") and seen.has("3_griff"), "Nicht angedockt: %s" % name); await frames(20); await shot(name + "4_fertig")
	check(b.mode == "hangar" and j.state == "" and main.camp.team.station.find("m4")["state"] == "gebaut", "Nach dem Andocken (%s): %s %s" % [name, b.mode, j.state])

## Allein: Das Feld unten nennt die strengeren Grenzen. Ein kleines Modul sieht aus wie immer. Danach Speichern und Laden.
func alone() -> void:
	var s = await start(0, "m4"); await frames(30); await shot("greifarm_allein_gross"); check(main.views[1].mode == "hangar", "Allein")
	await press(1, "payload"); await frames(5); check(main.views[1].mode == "hilfe", "Ersatztaste nimmt nicht an"); main.save_game(); check(main.load_slot(main.SAVE_PATH) or main.load_slot(main.BACKUP_PATH), "Laden"); await frames(10)
	check(main.views[0].mode == "hangar" and main.views[1].mode == "hangar" and main.joint.state == "" and main.camp.team.station.big("m4"), "Nach dem Laden")
	for v in main.views: v.hangar.set_tab(5)
	main.views[0].hangar.yard.at = Vector2i(3, 1); await frames(5); await shot("greifarm_bauplatz")
	s = await start(0, "m5"); await frames(30); check(not s.docking is Arm.Load and main.joint.state == "" and not main.views[1].card.visible, "Kleines Modul ruft den Arm"); await shot("greifarm_allein_klein")
