extends "res://tests/ui/helfer.gd"
## Am drehenden Ring des Luxushotels mit echten Tasten: Tastatur, Controller und Ersatztasten fliegen und bremsen. Der Ring dreht sich gleichmäßig,
## Gäste steigen aus, ein Modul bleibt dran, ein Übungsflug ändert nichts. Mit SHOTS entstehen Bilder von fern, nah, angelegt, Karte und Hilfe.
## lauf: takt bild
const Bot = preload("res://tests/bots/ring.gd")
const Ship = preload("res://scripts/ship.gd")
const Hotel = preload("res://scripts/projects/hotel.gd")
const Place = preload("res://scripts/scenes/hotel.gd")
const D := 1.0 / 60.0
const FAST := 3.0                   # so viel schneller läuft die Zeit beim Fliegen und Warten, mehr lässt flight.gd je Bild nicht zu
const GAST := ["kapsel", "schirm", "tank_m", "luna"]
const RUND := [["wohnen", 2, 1], ["garten", 1, 1], ["wohnen", 0, 1], ["wohnen", 4, 1], ["bar", 5, 1]]
const VOLL := [["wohnen", 2, 1], ["garten", 1, 1], ["kueche", 0, 1], ["wohnen", 4, 1], ["bar", 5, 1], ["tanzsaal", 2, 2], ["wohnen", 1, 2], ["wohnen", 5, 2], ["kugelpool", 4, 2]]
const SCHIEF := [["technik", 4, 1], ["wohnen", 4, 2]]

## Was die Hand aus den Bots drücken will. drive() macht daraus echte Tasten.
class Wish:
	var strafe := false
	var throttle_input := 0.0
	var turn_input := 0.0

var down := {}

## Hält eine Taste, einen Knopf oder eine Achse. amount 0 lässt los.
func set_key(p: int, action: String, amount: float) -> void:
	if down.get([p, action], 0.0) == amount: return
	down[[p, action]] = amount; var e: InputEvent
	if p == 1 and C.has_pad() and C.PAD_AXES.has(action): e = InputEventJoypadMotion.new(); e.device = C.pad; e.axis = C.PAD_AXES[action][0]; e.axis_value = C.PAD_AXES[action][1] * amount
	elif p == 1 and C.has_pad(): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]; e.pressed = amount > 0.0
	else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]; e.pressed = amount > 0.0
	Input.parse_input_event(e)

func let_go(p: int) -> void:
	for a in ["thr_up", "thr_down", "left", "right", "hold"]: set_key(p, a, 0.0)

func both(p: int, less: String, more: String, v: float) -> void:
	set_key(p, more if v < 0.0 else less, 0.0); if v != 0.0: set_key(p, less if v < 0.0 else more, 1.0)

func hotel(list: Array):
	var h = main.camp.team.projects["hotel"]; h.start(main.camp, "menschen", 0)
	for l in list: var uid: String = h.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen: %s" % [l]); h.find(uid)["state"] = "gebaut"; h.find(uid)["color"] = (l[1] + l[2]) % 6
	return h

## Person p startet und ist gleich far Meter vor dem Hotel, aus der Richtung from. Gibt ihre Hälfte zurück.
func arrive(p: int, stack: Array, from: float, sim := false, far := 1000.0, computer := 3):
	var v = main.views[p]; v.prog.levels["computer"] = computer; v.prog.stack = stack; if sim: main.camp.used[p] = 3
	v.launch(); var s = v.ship
	check(v.mode == "flug" and s != null, "Kein Start: %s" % main.camp.launch_problem(p))
	s.grounded = false; s.ignited = true; s.throttle = 0.0; s.max_alt = 90000.0; s.heat_proof = true; s.target = "hotel"
	var at: Array = Ship.target_state("hotel", s.now()); s.x = at[0] + cos(from) * far; s.y = at[1] + sin(from) * far; s.vx = at[2] - cos(from) * 5.0; s.vy = at[3] - sin(from) * 5.0; s.ang = from + PI
	s.predict(); await frames(20); return v

## Gemalt wird nur für Bilder, das kostet ohne Grafikkarte fast die ganze Zeit. Gezeichnet, also _draw(), wird trotzdem in jedem Bild.
func shot(name: String) -> void:
	if not OS.has_environment("SHOTS"): await process_frame; return
	RenderingServer.render_loop_enabled = true; await super(name); RenderingServer.render_loop_enabled = false; await process_frame

## Das nächste Bild rechnet noch mit dem alten Tempo.
func slow_again() -> void:
	Engine.time_scale = 1.0; await process_frame

## Wartet so viele Sekunden im Spiel, in weniger Bildern.
func wait(secs: float) -> void:
	Engine.time_scale = FAST; await frames(ceili(secs / D / FAST)); await slow_again()

## Fliegt mit echten Tasten bis zum Andocken. each(Bild) läuft nach jedem Bild mit.
func dock(p: int, hand, each := Callable(), most := 220) -> bool:
	var s = main.views[p].ship; var r = s.challenges["ring"]; var f = r.flight; var w := Wish.new(); Engine.time_scale = FAST
	for i in int(most / D / FAST):
		if r.flight == null or f.berthed or s.outcome != "": break
		hand.steer(w, f, D * FAST); both(p, "thr_down", "thr_up", w.throttle_input); both(p, "left", "right", w.turn_input); set_key(p, "hold", float(w.strafe)); await process_frame
		if each.is_valid(): await each.call(i)
	await slow_again(); let_go(p); await frames(3); return f.docked

func hand(seed_value := 1, follow := false):
	var h = Bot.Hand.new(); h.rng.seed = seed_value; h.follow = follow; return h

func order(target := "hotel", g := 4.0) -> void:
	main.camp.add_extra({"type": "dock", "target": target, "id": "g_" + target, "name": "Kurgäste fürs Hotel", "g": g, "money": 900, "wissen": 5, "need": [1980.0, 2, 0.4, ""], "text": "Kurgäste in einer Kapsel zum Luxushotel bringen"})

func test() -> void:
	RenderingServer.render_loop_enabled = false
	await nothing(); await keyboard(); await pad(); await spare(); await module_flight(); await practice(); await ramming()

## Ohne begonnenes Hotel gibt es weder Ziel noch Bild noch Zeilen.
func nothing() -> void:
	fresh(); await begin(); var v = main.views[0]; v.prog.stack = GAST; v.launch(); await frames(5)
	check(not v.ship.targets.has("hotel") and v.flight.stage() == null and v.flight.scenes.all(func(sc) -> bool: return sc.rows(v.ship).is_empty()), "Das Hotel zeigt sich vor dem Bau"); v.finish_flight()

## Ist der ganze Ring neben dem Schiff im Bild? Gerechnet wie flight.gd, vom Schiff in der Mitte aus.
func whole(v, what: String) -> void:
	var gap: Vector2 = v.flight._dock_gap(v.ship); var k: float = v.flight.cam_scale; var mid := Vector2(v.flight.size.x * 0.5, v.flight.cam_y) + gap * k
	var ring := Rect2(mid - Vector2.ONE * Place.REACH * k, Vector2.ONE * 2.0 * Place.REACH * k); check(Rect2(Vector2.ZERO, v.flight.size).encloses(ring) and k * Place.REACH > 40.0, "%s: Der Ring ragt aus dem Bild oder ist winzig, %s" % [what, ring])

## Person 1 fliegt mit der Tastatur, Person 2 bremst mit Ersatztasten.
func keyboard() -> void:
	fresh(); await begin(); var h = hotel(VOLL); order("hotel", 3.0); var v = await arrive(0, GAST, 2.0, false, 6000.0); var s = v.ship; var r = s.challenges["ring"]; var b = main.views[1]
	check(r.flight == null and s.targets.has("hotel"), "Anflug zu früh"); s.max_g = 2.4; await frames(10); await shot("hotel_fern")
	await press(0, "map"); await frames(10); await shot("hotel_karte"); check(v.flight.show_map, "Keine Karte"); await press(0, "map")
	v.flight.zoom = 0.1; await frames(60); var at: Array = Ship.target_state("hotel", s.now()); s.x = at[0] - 1200.0; s.y = at[1]; s.vx = at[2] + 5.0; s.vy = at[3]; await frames(40)
	check(r.flight != null and v.flight.stage() is Place and v.flight.hud.phase == "ring", "Kein Anflug: %s" % v.flight.hud.phase); check(b.card.visible, "Kein Ruf an Person 2"); await frames(60); await shot("hotel_anflug")
	# Der Ring dreht sich in jedem Bild gleich weit
	var last: float = r.lie; var steps: Array = []
	for i in 60: await process_frame; steps.append(angle_difference(last, r.lie)); last = r.lie
	check(steps.max() - steps.min() < 0.0001 and absf(steps[0] - deg_to_rad(Hotel.RING_SPIN) * D) < 0.0001, "Der Ring ruckelt: %s bis %s" % [steps.min(), steps.max()])
	for i in 6: await shot("hotel_folge_%d" % i); await wait(1.0)
	# "näher mit" passt zur Zahl darüber, auch weit draußen, wo das Schiff noch neben der Schneise fliegt
	var far: float = r.flight.reading()["far"]; var near_by: float = Place._nearing(r.flight); await process_frame
	check(absf((far - r.flight.reading()["far"]) / D - near_by) < 0.05, "Abstand schrumpft mit %s, Anzeige %s" % [(far - r.flight.reading()["far"]) / D, near_by])
	# Mitdrehen an und aus
	await press(0, "sas"); check(r.flight.follow, "Mitdrehen geht nicht an"); await press(0, "sas"); check(not r.flight.follow, "Mitdrehen geht nicht aus"); var stages: int = s.segs.size(); await press(0, "ok"); check(s.segs.size() == stages and not s.chute_armed, "Die Stufentaste wirkt am Ring")
	# Hilfe: Runter bremst, darunter schweben die Gäste
	await press(1, "payload"); check(b.mode == "hilfe", "Person 2 nimmt nicht an"); await frames(5); await shot("hotel_hilfe"); set_key(1, "thr_down", 1.0); Engine.time_scale = FAST
	for i in 600: await process_frame; if r.rate <= Bot.Ring.FREE + 0.1: break
	await slow_again(); set_key(1, "thr_down", 0.0); await wait(3.0); check(r.rate > Bot.Ring.FREE and r.rate < 1.4 and not s.flags.has("ring_slow"), "Etwas bremsen: %s" % r.rate); await shot("hotel_gebremst")
	var near := {"n": 0}
	var snap := func(_i: int) -> void:
		if near["n"] < 5 and r.flight != null and r.flight.reading()["far"] < [40.0, 18.0, 9.0, 5.0, 2.5][near["n"]]: near["n"] += 1; await shot("hotel_nah_%d" % near["n"])
	check(await dock(0, hand(), snap), "Tastatur dockt nicht an"); check(s.busy == r and v.flight.hud.phase == "angelegt" and b.mode == "hangar" and v.mission.done.has("g_hotel"), "Angelegt: %s, %s" % [v.flight.hud.phase, b.mode])
	for i in 3: await shot("hotel_angelegt_%d" % i); await wait(1.0)
	check(r.can_leave() and v.flight.hud._hint(s, v.labels())[0] == "S", "Taste zum Ablegen: %s" % [v.flight.hud._hint(s, v.labels())]); await shot("hotel_ablegen")
	set_key(0, "thr_down", 1.0); await frames(10); set_key(0, "thr_down", 0.0); check(r.flight == null and s.busy == null, "Ablegen mit S geht nicht"); await wait(4.0); await shot("hotel_abgelegt")
	# Von weiter weg, ohne dass ein Anflug läuft
	at = Ship.target_state("hotel", s.now()); var side := Vector2(at[2], at[3]).normalized() * 80.0; s.x = at[0] - side.x; s.y = at[1] - side.y; s.vx = at[2]; s.vy = at[3]; await frames(90); check(r.flight == null, "Neuer Anflug gleich nach dem Ablegen"); whole(v, "hotel_vorbei"); await shot("hotel_vorbei")
	# Auf halbem Weg weg: Der Ring ist noch ganz da, und auf der Karte steht das Hotel an seinem Ort
	at = Ship.target_state("hotel", s.now()); s.x = at[0] - side.x * 1.9; s.y = at[1] - side.y * 1.9; s.vx = at[2]; s.vy = at[3]; await frames(90); whole(v, "hotel_weiter_weg"); await shot("hotel_weiter_weg")
	at = Ship.target_state("hotel", s.now()); s.x = -at[1]; s.y = at[0]; s.vx = -at[3]; s.vy = at[2]; s.predict(); await press(0, "map"); await frames(60); check(s.targets.has("hotel") and v.flight.show_map, "Hotel nicht auf der Karte"); await shot("hotel_karte_fern"); await press(0, "map")
	s.outcome = "recovered"; v.finish_flight(); await frames(20); check(is_equal_approx(h.comfort, 1.0) and v.result_lines.any(func(l: Array) -> bool: return l == ["Komfort eurer Gäste", "100 %"]), "Abrechnung: %s" % [v.result_lines]); await shot("hotel_abrechnung")

## Person 2 fliegt mit dem Controller, Person 1 hilft mit der Tastatur und hält den Ring an.
func pad() -> void:
	fresh(); await begin(); C.pad = 0; C.setup(); var h = hotel(SCHIEF); order(); var v = await arrive(1, GAST, 0.5); var s = v.ship; var r = s.challenges["ring"]; var a = main.views[0]
	check(r.flight != null and v.labels()["thr"] == "RT/LT", "Anflug mit Controller: %s" % v.labels()["thr"]); await press(0, "payload"); check(a.mode == "hilfe", "Person 1 nimmt nicht an")
	set_key(0, "thr_down", 1.0); await wait(10.4); check(r.rate == 0.0 and s.flags.has("ring_slow") and h.spin() == Hotel.RING_SPIN, "Anhalten: %s" % r.rate); check(r.wobble > Hotel.STEADY and Place._shake(r) == 0.0, "Der stehende Ring taumelt"); await shot("hotel_steht"); set_key(0, "thr_down", 0.0)
	set_key(1, "thr_up", 1.0); await frames(5); check(s.throttle_input == 1.0, "RT schiebt nicht: %s" % s.throttle_input); set_key(1, "thr_up", 0.0)
	check(await dock(1, hand(2)), "Controller dockt nicht an"); await wait(2.2); check(v.flight.hud._hint(s, v.labels())[0] == "LT", "Ablegen mit Controller: %s" % [v.flight.hud._hint(s, v.labels())]); await shot("hotel_pad")
	set_key(1, "thr_down", 1.0); await frames(8); set_key(1, "thr_down", 0.0); check(r.flight == null, "LT legt nicht ab")
	s.outcome = "recovered"; v.finish_flight(); check(h.troubles.has("gebremst") and h.spin() == Hotel.SLOW_SPIN, "Der gebremste Ring kostet nichts: %s" % [h.troubles]); await frames(20); await shot("hotel_abrechnung_gebremst"); C.pad = -1; C.setup()

## Person 2 fliegt mit den Ersatztasten, ohne Computer und ohne Hilfe. Der Ring taumelt.
func spare() -> void:
	fresh(); await begin(); hotel(SCHIEF); order(); var v = await arrive(1, GAST, 4.0, false, 1000.0, 0); var r = v.ship.challenges["ring"]; await frames(60); await shot("hotel_taumelt_0"); await wait(3.0); await shot("hotel_taumelt_1"); await wait(6.0); await shot("hotel_taumelt_2")
	await press(1, "sas"); check(not r.flight.follow, "Mitdrehen ohne Computer"); check(await dock(1, hand(3)), "Ersatztasten docken nicht an"); await wait(2.2); check(v.flight.hud._hint(v.ship, v.labels())[0] == "Runter", "Ablegen mit Ersatztasten: %s" % [v.flight.hud._hint(v.ship, v.labels())]); v.ship.outcome = "recovered"; v.finish_flight()

func module_stack(h) -> Array:
	var uid: String = h.add("garten", Vector2i(3, 2)); check(uid != "" and h.approach(uid) >= 0, "Kein Weg für den Garten"); h.find(uid)["state"] = "bereit"; h.find(uid)["color"] = 5; h.find(uid)["decor"] = {"fahne": "herz"}; h.register(h.find(uid)); return ["kapsel", "schirm", uid, "tank_m", "luna"]

## Ein Modul bleibt am Ring und zählt sofort für beide.
func module_flight() -> void:
	fresh(); await begin(); var h = hotel(RUND); var stack := module_stack(h); var uid: String = stack[2]; var v = await arrive(0, stack, 5.0); var s = v.ship; var r = s.challenges["ring"]; check(r.flight != null and r.flight.cargo, "Kein Anflug mit Modul"); await frames(60); await shot("hotel_modul_fern"); await press(1, "payload"); await frames(5); await shot("hotel_modul_hilfe")
	var near := {"n": 0}; var lie := [0.0, 0.0]
	var snap := func(_i: int) -> void:
		if r.flight != null: lie[0] = r.turn(s); lie[1] = s.now()
		if near["n"] < 3 and r.flight != null and r.flight.reading()["far"] < [20.0, 8.0, 2.5][near["n"]]: near["n"] += 1; await shot("hotel_modul_%d" % near["n"])
	check(await dock(0, hand(4, true), snap), "Modul nicht angedockt"); check(h.find(uid)["state"] == "gebaut" and r.flight == null, "Nicht gebucht: %s" % h.find(uid)["state"]); check(absf(angle_difference(lie[0] + deg_to_rad(r.rate) * (s.now() - lie[1]), r.turn(s))) < 0.01, "Der Ring springt beim Andocken"); await shot("hotel_modul_dran"); await wait(2.0); await shot("hotel_modul_weg")
	s.outcome = "recovered"; v.finish_flight(); await frames(20); await shot("hotel_modul_abrechnung")

## Im Simulator sieht alles gleich aus, aber die Welt bleibt, wie sie war.
func practice() -> void:
	fresh(); await begin(); var h = hotel(RUND); var stack := module_stack(h); var before := JSON.stringify(h.to_dict()); var v = await arrive(0, stack, 1.0, true); var r = v.ship.challenges["ring"]
	check(v.simulation and r.flight != null, "Keine Übung am Hotel"); check(await dock(0, hand(5)), "Übung dockt nicht an"); await frames(30); await shot("hotel_uebung"); check(JSON.stringify(h.to_dict()) == before, "Die Übung ändert das Hotel"); v.finish_flight(); check(JSON.stringify(h.to_dict()) == before, "Die Abrechnung der Übung ändert das Hotel")

## Zu schnell in den Ring: Das Schiff ist hin, und die Anzeige sagt warum.
func ramming() -> void:
	fresh(); await begin(); hotel(RUND); var v = await arrive(0, GAST, 1.0); var s = v.ship; var f = s.challenges["ring"].flight; f.vx = -f.x * 0.12; f.vy = -f.y * 0.12
	for i in 1200: await process_frame; if s.outcome != "": break
	check(s.outcome == "crash" and v.crash_cause()[0] == "Hotel gerammt", "Rammen: %s" % s.outcome); await frames(12); await shot("hotel_gerammt")
