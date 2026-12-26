extends "res://tests/ui/helfer.gd"
## lauf: takt bild
## Der Start des Sternenschiffs im echten Spiel, mit künstlichen Tastendrücken geflogen: links das kleinste Schiff, rechts das größte, Bilder aus jeder Phase.
## Danach dasselbe zu zweit. Geprüft wird, dass das Schiff zwischen den Feldern bleibt, jede Phase ihre Anzeige hat und die Tasten ankommen.
const Solo = preload("res://tests/bots/sternenstart.gd")
const Start = preload("res://scripts/challenges/launch.gd")
const Scene = preload("res://scripts/scenes/starship.gd")
const Schiff = preload("res://scripts/projects/starship.gd")
const W = preload("res://scripts/widgets.gd")
const Lang = preload("res://scripts/lang.gd")
const KINDS := ["rumpf", "antrieb", "solar", "wohnen", "denker", "werft", "arche"]

## Steht für das Schiff: Hier drückt die Hand, press_keys() macht daraus echte Tasten.
class Pult:
	var turn_input := 0.0
	var throttle_input := 0.0
	var strafe := false
	var stage := false
	func next_stage() -> void: stage = true

var down := {}

## Wie im Gerüst, nur ohne dessen Grenze: Sie zählt Spielzeit, und beide Flüge zusammen dauern länger als 280 Sekunden davon. Hier gilt die Uhr.
func _initialize() -> void:
	if OS.get_environment("XDG_DATA_HOME") == "": print("FEHLER: XDG_DATA_HOME fehlt, der Test würde echte Spielstände überschreiben"); quit(1); return
	main = load("res://scenes/main.tscn").instantiate(); root.add_child(main)
	await frames(30); await test()
	print("%s, %d Prüfungen" % ["in Ordnung" if bad.is_empty() else "FEHLER: %s" % [bad], count]); quit(int(not bad.is_empty() or count == 0))

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > 280000: print("FEHLER: Zeitgrenze, bisher %s" % [bad]); quit(1)
	return false

func key(p: int, action: String, on: bool) -> void:
	if down.get([p, action], false) == on: return
	down[[p, action]] = on
	var e := InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]; e.pressed = on; Input.parse_input_event(e)

func press_keys(p: int, d: Pult, flies := true, drives := true) -> void:
	if flies:
		key(p, "left", d.turn_input < 0.0); key(p, "right", d.turn_input > 0.0); key(p, "hold", d.strafe)
	if drives:
		key(p, "thr_up", d.throttle_input > 0.0); key(p, "thr_down", d.throttle_input < 0.0); key(p, "ok" if flies else "payload", d.stage)
	d.stage = false

func let_go() -> void:
	for k in down.keys(): key(k[0], k[1], false)

func scene(p: int): return main.views[p].flight.stage()

## p fliegt den Start mit diesen Werten.
func lift(p: int, values: Array) -> Array:
	var v = main.views[p]; v.prog.stack = ["kapsel", "schirm", "tank_m", "funke"]; v.launch()
	var s = v.ship; var l = s.challenges["launch"]; l.start(s, Solo.new().status(values)); return [s, l, p]

## Das Schiff füllt den Platz zwischen oben und unten, ohne unter ein Feld zu geraten.
func framed(p: int, l) -> void:
	var f = main.views[p].flight; var half: float = l.length * 0.5 * f.cam_scale
	check(f.cam_y - half >= f.hud.STRIP and f.cam_y + half <= f.hud.bottom_y + 4.0, "Person %d, %s: Das Schiff steht hinter einem Feld: %s bis %s, frei bis %s" % [p + 1, l.phase, f.cam_y - half, f.cam_y + half, f.hud.bottom_y])
	check(half * 2.0 > 180.0, "Person %d, %s: Das Schiff ist nur %d Pixel lang" % [p + 1, l.phase, half * 2.0])
	check(l.width * f.cam_scale > 30.0, "Person %d, %s: Das Schiff ist nur %d Pixel breit" % [p + 1, l.phase, l.width * f.cam_scale])

func test() -> void:
	await apart()
	await together()
	texts()

## Ein Bild in jeder Phase: Name -> gilt es jetzt?
func moment(l) -> String:
	if l.phase == "ablegen" and l.y > l.length * 0.5: return "2_ausfahrt"
	if l.phase == "brennen": return ("3_drehen" if l.clock > 0.5 else "") if l.waiting else ("4_brennen" if l.clock > 9.0 else "")
	if l.phase == "trennen" and l.dropped == 0: return "" if l.level > 0.5 else ("5_tanks" if l.level > 0.0 else "6_leer")
	return "7_abgeworfen" if l.phase == "trennen" and l.dropped == 1 and l.level > 0.85 else ""

## Fliegt, bis alle am Ziel sind, und hält in jeder Phase ein Bild fest. each drückt je Bild die Tasten. Dazwischen wird nichts gezeichnet:
## Das spart die meiste Zeit und geht nur mit --fixed-fps. Vor jedem Bild laufen 20 gezeichnete, damit Felder und Kamera stehen.
func tour(flights: Array, name: String, tails: Array, each: Callable) -> void:
	var seen := {}; var fell := {}; var due := ""; var wait := 0
	RenderingServer.render_loop_enabled = false
	for i in 60 * 200:
		for a in flights:
			if a[0].outcome == "": each.call(a)
			var p: int = a[2]; var sc = main.views[p].flight.stage()
			if sc != null and not sc.falling.is_empty(): fell[p] = true
			var now := moment(a[1]) if a[0].outcome == "" else ""
			if due == "" and now != "" and not seen.has([p, now]):
				seen[[p, now]] = true; due = "%s_%s%s" % [name, now, tails[flights.find(a)]]; wait = 20; RenderingServer.render_loop_enabled = true
		await frames(1); wait -= 1
		if due != "" and wait <= 0:
			for a in flights: if a[0].outcome == "": framed(a[2], a[1])
			await shot(due); due = ""; RenderingServer.render_loop_enabled = false
		if flights.all(func(a: Array) -> bool: return a[0].outcome != ""): break
	RenderingServer.render_loop_enabled = true; let_go()
	for a in flights:
		var p: int = a[2]; check(a[0].outcome == "away", "Person %d: Der Flug endet nicht: %s" % [p + 1, a[1].phase]); check(fell.has(p), "Person %d: Kein Tank fällt" % (p + 1))
		check(seen.keys().filter(func(k: Array) -> bool: return k[0] == p).size() >= 5, "Person %d: Eine Phase war nicht zu sehen: %s" % [p + 1, seen.keys()])
		check(Start.PHASES.all(func(x: String) -> bool: return a[1].grade(x) >= 0), "Person %d: Die Tasten kommen nicht an: %s" % [p + 1, a[1].scores])

func hand(seed_value: int) -> Solo.Hand:
	var h := Solo.Hand.new(); h.rng.seed = seed_value; return h

func module(type: String, x: int, y: int, color: int) -> Dictionary:
	return {"uid": "t%d_%d" % [x, y], "type": type, "x": x, "y": y, "name": "", "color": color, "state": "gebaut", "by": -1, "side": -1, "again": false}

## Beide fliegen ihr eigenes: links nur die Brücke und kein Flugcomputer, rechts jedes Feld verbaut und der Transferrechner.
func apart() -> void:
	fresh(); await begin(); var home = main.camp.team.projects["starship"]; var big: Array = []
	for x in home.cols: for y in home.rows: big.append(module("kern" if Vector2i(x, y) == Schiff.CORE else KINDS[big.size() % KINDS.size()], x, y, big.size() % 6))
	var flights: Array = [lift(0, Solo.SCHIFFE["einfach"]), lift(1, Solo.SCHIFFE["alles"])]
	for p in 2: flights[p][0].levels = {"computer": [0, 3][p]}; scene(p).plan = [[module("kern", 3, 2, 0)], big][p]
	await frames(60)
	for p in 2:
		check(scene(p) is Scene, "Person %d: Das Bild gehört nicht dem Sternenschiff" % (p + 1)); framed(p, flights[p][1])
		var hud = main.views[p].flight.hud; check(hud.phase == "dock" and hud._hint(flights[p][0], main.views[p].labels())[1] == "Klammern lösen", "Person %d: Es fehlt, was im Dock zu tun ist" % (p + 1))
	await shot("start_1_dock")
	var hands := [hand(0), hand(1)]; var desks := [Pult.new(), Pult.new()]
	await tour(flights, "start", ["_klein", "_gross"], func(a: Array) -> void:
		hands[a[2]].fly(desks[a[2]], a[1], 1.0 / 60.0); press_keys(a[2], desks[a[2]]))
	await frames(110); await shot("start_8_abrechnung")
	for v in main.views: check(v.mode == "ergebnis" and v.flight.scenes.any(func(sc) -> bool: return not sc.title(v.ship).is_empty()), "Person %d: keine Abrechnung" % (v.player + 1))
	for v in main.views: for sc in v.flight.scenes: if sc is Scene: sc.plan = []

## Die eine lenkt, die andere hat Schub, Tanks und Energie. Das Schiff ist ein mittleres aus dem Spielstand.
func together() -> void:
	fresh(); main.joint.reset(); await begin(); var home = main.camp.team.projects["starship"]
	home.modules = [module("kern", 3, 2, 0), module("rumpf", 2, 2, 1), module("rumpf", 4, 2, 2), module("wohnen", 3, 1, 3), module("wohnen", 3, 3, 4), module("antrieb", 1, 2, 5), module("solar", 3, 0, 0), module("arche", 5, 2, 1)]
	var a := lift(0, Solo.SCHIFFE["mittel"]); await frames(20)
	await press(1, "payload"); check(main.views[1].mode == "hilfe" and a[1].helped(), "Niemand hilft"); await frames(60)
	check(main.views[0].flight.hud.phase == "dock_zu_zweit", "Die Tastenhilfe zeigt Tasten der anderen Person"); await shot("zu_zweit_1_dock")
	var h := hand(3); var desk := Pult.new(); var other := Pult.new()
	await tour([a], "zu_zweit", [""], func(b: Array) -> void:
		h.fly(desk, b[1], 1.0 / 60.0); other.stage = desk.stage; other.throttle_input = desk.throttle_input; press_keys(0, desk, true, false); press_keys(1, other, false, true))
	await frames(110); check(main.views[1].mode == "hangar", "Die helfende Person kommt nicht zurück")

## Der längste Text passt in seine Spalte, auch auf Englisch und Spanisch.
func texts() -> void:
	var before := Lang.now; var col := (640.0 - 136.0 - 12.0) / 3.0
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for t in ["Ausfahrt", "höchstens 4", "zu weit rechts", "zu weit links", "Haupttank", "noch 4 Tanks", "noch 1 Tank", "auf Kurs"]:
			check(W.text_width(t, 14) <= col - 6.0, "%s: „%s“ ist zu breit" % [lang, t]); check(lang == "de" or Lang.t(t) != t, "%s: „%s“ fehlt" % [lang, t])
		check(W.text_width("Leer! Reißt ab in 5 s", 14) <= 172.0, "%s: Der leere Tank ist zu breit" % lang)
		for k in Scene.HELP.values(): for h in k: check(lang == "de" or Lang.t(h[1]) != h[1] or h[1] == "Zoom", "%s: „%s“ fehlt" % [lang, h[1]])
	Lang.choose(before)
