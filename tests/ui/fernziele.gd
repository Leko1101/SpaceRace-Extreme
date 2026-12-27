extends "res://tests/ui/helfer.gd"
## Karte auf dem Weg zu Mars, Asteroid und Sonne: Zündpunkt, Abflug und Ankunft vor dem Fenster, danach die Bahn und die engste Stelle.
## Beide Hälften zugleich, einmal mit Controller, sonst mit den Ersatztasten. Mit SHOTS entstehen je Ziel Bilder.
const Ship = preload("res://scripts/ship.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Lang = preload("res://scripts/lang.gd")
const GOALS := ["mars", "asteroid", "sonne"]

func hold(p: int, action: String, on: bool) -> void:
	var e: InputEvent
	if p == 1 and C.has_pad() and C.PAD_AXES.has(action): e = InputEventJoypadMotion.new(); e.device = C.pad; e.axis = C.PAD_AXES[action][0]; e.axis_value = C.PAD_AXES[action][1] * float(on)
	elif p == 1 and C.has_pad(): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]; e.pressed = on
	else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]; e.pressed = on
	Input.parse_input_event(e)

func zoom(action: String, n: int) -> void:
	for p in 2: hold(p, action, true)
	await frames(n)
	for p in 2: hold(p, action, false)
	await frames(50)

## Setzt ein Schiff auf eine Kreisbahn um einen Körper und wählt ein Ziel.
func around(p: int, b: int, high: float, id: String) -> void:
	var s = main.views[p].ship; s.body = b; s.grounded = false; s.ignited = true; s.max_alt = 90000.0; s.heat_proof = true; s.throttle = 0.0; s.nav_burn = false
	if not id in s.targets: s.targets.append(id)
	s.target = id
	var r: float = Bodies.radius(b) + high; var a := 0.7 + p; s.x = cos(a) * r; s.y = sin(a) * r; var v := sqrt(Bodies.mu(b) / r); s.vx = sin(a) * v; s.vy = -cos(a) * v; s.predict()

## Stehen alle Beschriftungen im freien Teil der Karte, ohne einander oder das Schiff zu verdecken?
func look(p: int, where: String) -> void:
	var f = main.views[p].flight; var free := Rect2(0, f.map_top - 2.0, f.size.x, f.map_low - f.map_top + 4.0); var boxes: Array = f.map_names.values()
	for m in f.map_marks.values():
		if m[1] != null: boxes.append(m[1])
	for i in boxes.size():
		check(free.encloses(boxes[i]), "%s, Person %d: Beschriftung aus dem Bild %s" % [where, p + 1, boxes[i]]); check(not boxes[i].intersects(Rect2(f.map_ship - Vector2(8, 8), Vector2(16, 16))), "%s, Person %d: Schrift über dem Schiff" % [where, p + 1])
		for k in i: check(not boxes[i].intersects(boxes[k]), "%s, Person %d: Schrift liegt aufeinander" % [where, p + 1])

func marks(p: int) -> Dictionary: return main.views[p].flight.map_marks

## Steht die Marke da, und mit Text?
func shown(p: int, id: String, where: String) -> void:
	check(marks(p).has(id) and marks(p)[id][1] != null, "%s, Person %d: %s fehlt, da ist %s" % [where, p + 1, id, marks(p)])

func test() -> void:
	fresh(3); await begin()
	for v in main.views: v.prog.stack = ["kapsel", "schirm", "tank_m", "luna"]; v.launch(); v.ship.levels["computer"] = 3
	await frames(5)
	for v in main.views: v.messages.list.clear(); v.flight.hud.help_left = 0.0
	for p in 2: await press(p, "map")
	var had: int = C.pad
	for id: String in GOALS:
		C.pad = 0 if id == "asteroid" else had; C.setup()
		var goal: int = Ship.TARGETS[id]["body"]
		for p in 2: around(p, Bodies.ERDE, 25000.0, id); main.views[p].flight.map_zoom = 1.0
		await frames(50)
		for p in 2: check(marks(p).is_empty(), "%s: Der Weg um die Sonne stört nah an der Erde" % id); look(p, id + " nah")
		await shot("ziel_%s_nah" % id); await zoom("zoom_out", 330)
		for p in 2:
			shown(p, "abflug", id); shown(p, "ankunft", id); look(p, id + " ganz")
			var s = main.views[p].ship; var f = main.views[p].flight; var plan: Dictionary = s.nav_far
			# Der Abflug steht auf der Bahn der Erde, die Ankunft auf der des Ziels
			var sun: Vector2 = f._map_at(Bodies.SONNE, f.map_ship - Vector2(s.x, -s.y) * f.map_scale, f.map_scale)
			check(absf(marks(p)["abflug"][0].distance_to(sun) - Bodies.dist(Bodies.ERDE) * f.map_scale) < 3.0, "%s: Abflug neben der Erdbahn" % id); check(absf(marks(p)["ankunft"][0].distance_to(sun) - Ship.TARGETS[id]["r"] * f.map_scale) < 3.0, "%s: Ankunft neben der Bahn des Ziels" % id)
			# Rechner und Karte nennen dasselbe
			check(marks(p)["abflug"][2] == ("Abflug in %d Stunden" % int(s.window_time() / 3600.0) if s.window_time() >= 3600.0 else "Abflug in %d Minuten" % int(s.window_time() / 60.0) if s.window_time() >= 60.0 else "Abflug jetzt"), "%s: %s" % [id, marks(p)["abflug"]]); check(plan["travel"] > 3600.0, id)
		await shot("ziel_%s_plan" % id)
		# Los, ohne das Fenster abzuwarten: Person 1 am richtigen Punkt, Person 2 an der falschen Stelle. Beide sehen, wie nah sie kommen
		for p in 2:
			var s = main.views[p].ship; s.window_time(); var v: float = s.nav_far["speed"] ; var r: float = s.radius(); var at: float = s.nav_far["angle"] + p * 1.2; s.x = cos(at) * r; s.y = sin(at) * r; var a := at - PI / 2.0; s.vx = cos(a) * v; s.vy = sin(a) * v; s.predict()
		await frames(50)
		for p in 2:
			var s = main.views[p].ship; look(p, id + " unterwegs"); check(not s.path_sun.is_empty(), "%s, Person %d: Die Bahn um die Sonne fehlt" % [id, p + 1])
			if goal != Bodies.SONNE and s.encounter.is_empty(): shown(p, "naechster", id + " unterwegs"); check(not s.far_pass.is_empty() and s.far_pass[0] > Bodies.soi(goal), "%s: %s" % [id, s.far_pass])
		# Der Weg um die Sonne führt nach zwei Runden wieder heim, und die Anzeige nennt dann die Erde
		if id == "sonne": var f = main.views[0].flight; check(not f.view.ship.encounter.is_empty() and f._met_body() == Bodies.ERDE and f.view.ship.path_moon_pe == INF, "Heimweg: %s, Körper %d" % [f.view.ship.encounter, f._met_body()])
		await shot("ziel_%s_bahn" % id)
		# Schon um die Sonne: dasselbe Fenster wie am Mond und die engste Stelle
		for p in 2: around(p, Bodies.SONNE, Bodies.dist(Bodies.ERDE) * (1.02 + 0.1 * p) - Bodies.radius(Bodies.SONNE), id); main.views[p].flight.map_zoom = 1.0
		await frames(50)
		for p in 2:
			look(p, id + " um die Sonne")
			if goal != Bodies.SONNE and main.views[p].ship.encounter.is_empty() and main.views[p].ship.far_pass[3] > main.views[p].ship.now() + 1800.0: shown(p, "naechster", id + " um die Sonne")
		await shot("ziel_%s_sonne" % id); await zoom("zoom_out", 100); for p in 2: look(p, id + " um die Sonne, weiter weg")
	C.pad = had; C.setup()
	# Trifft die Bahn das Ziel, steht dort sein Bereich, keine engste Stelle
	var hit = main.views[0].ship; around(0, Bodies.SONNE, Bodies.dist(Bodies.MARS) - 5.0e6 - Bodies.radius(Bodies.SONNE), "mars")
	var st := Ship.body_state(Bodies.MARS, hit.now()); var off := 1.0 - 6.0e6 / Bodies.dist(Bodies.MARS); hit.x = st[0] * off; hit.y = st[1] * off; hit.vx = st[2] + st[0] / Bodies.dist(Bodies.MARS) * 300.0; hit.vy = st[3] + st[1] / Bodies.dist(Bodies.MARS) * 300.0; hit.predict(); await frames(30)
	check(not hit.encounter.is_empty() and not marks(0).has("naechster"), "Treffer: %s %s" % [hit.encounter, marks(0)]); look(0, "Treffer"); await shot("ziel_treffer")
	# Zum Mond ändert sich nichts, und ohne Transferrechner gibt es keine Ansage
	for p in 2: around(p, Bodies.ERDE, 25000.0, "mond" if p == 0 else "mars"); main.views[p].ship.levels["computer"] = 3 - p * 2
	await frames(3)
	for p in 2: main.views[p].flight.map_zoom = 0.0015
	await frames(60); check(marks(0).is_empty() and marks(1).is_empty(), "Marken ohne Grund: %s" % [marks(0).merged(marks(1))])
	main.views[1].ship.levels["computer"] = 3
	var before := Lang.now
	for lang: String in Lang.LANGS:
		Lang.choose(lang); around(0, Bodies.ERDE, 25000.0, "asteroid"); around(1, Bodies.ERDE, 25000.0, "mars"); await frames(30)
		for p in 2: shown(p, "abflug", lang); shown(p, "ankunft", lang); look(p, lang)
		await shot("ziel_" + lang)
	Lang.choose(before)
