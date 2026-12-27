extends "res://tests/ui/helfer.gd"
## Die Karte reicht von der Umlaufbahn bis zum Mars. Mit gehaltenen Tasten heraus und hinein, an jedem Himmelskörper: Das eigene Schiff bleibt immer
## im Bild, nichts springt, Namen verdecken weder das Schiff noch einander. Mit SHOTS entstehen je Körper drei Zoomstufen.
const Ship = preload("res://scripts/ship.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Lang = preload("res://scripts/lang.gd")
const HIGH := {Bodies.ERDE: 25000.0, Bodies.MOND: 12000.0, Bodies.MARS: 60000.0, Bodies.ASTEROID: 1500.0, Bodies.SONNE: 2.4e7}
const PAIRS := [[Bodies.ERDE, Bodies.MARS], [Bodies.ASTEROID, Bodies.SONNE], [Bodies.MOND, Bodies.ERDE]]
const JUMP := 40.0                  # weiter wandert das Schiff in einem Bild nicht, in Pixeln

func hold(p: int, action: String, on: bool) -> void:
	var e: InputEvent
	if p == 1 and C.has_pad() and C.PAD_AXES.has(action): e = InputEventJoypadMotion.new(); e.device = C.pad; e.axis = C.PAD_AXES[action][0]; e.axis_value = C.PAD_AXES[action][1] * float(on)
	elif p == 1 and C.has_pad(): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]; e.pressed = on
	else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][action][0]; e.pressed = on
	Input.parse_input_event(e)

## Setzt ein Schiff auf eine Kreisbahn um einen Körper.
func around(p: int, b: int) -> void:
	var s = main.views[p].ship; s.body = b; s.grounded = false; s.ignited = true; s.max_alt = 90000.0; s.heat_proof = true; s.throttle = 0.0
	var r: float = Bodies.radius(b) + HIGH[b]; var a := 0.7 + p; s.x = cos(a) * r; s.y = sin(a) * r; var v := sqrt(Bodies.mu(b) / r); s.vx = sin(a) * v; s.vy = -cos(a) * v; s.predict()

## Ist alles da, wo es sein soll? Das Schiff im freien Teil der Karte, die Namen im Bild und überschneidungsfrei.
func look(p: int, where: String) -> void:
	var f = main.views[p].flight; var free := Rect2(0, f.map_top - 2.0, f.size.x, f.map_low - f.map_top + 4.0)
	check(free.has_point(f.map_ship), "%s, Person %d: Schiff aus dem Bild, %s bei Zoom %.5f" % [where, p + 1, f.map_ship, f.map_zoom])
	var boxes: Array = f.map_names.values(); boxes.append(Rect2(f.map_ship - Vector2(8, 8), Vector2(16, 16)))
	for i in boxes.size():
		for k in i: check(not boxes[i].intersects(boxes[k]), "%s, Person %d: Namen liegen aufeinander" % [where, p + 1])

## Hält eine Zoomtaste und schaut in jedem Bild hin. Zurück kommt, wie viele Namen am Ende dastehen.
func sweep(action: String, where: String, n: int) -> void:
	for p in 2: hold(p, action, true)
	var was := [main.views[0].flight.map_ship, main.views[1].flight.map_ship]
	for i in n:
		await frames(1); if bad.size() > 12: break
		for p in 2:
			var f = main.views[p].flight; look(p, where)
			if was[p].distance_to(f.map_ship) > JUMP: check(false, "%s, Person %d: Schiff springt um %d px bei Zoom %.5f" % [where, p + 1, was[p].distance_to(f.map_ship), f.map_zoom])
			was[p] = f.map_ship
	for p in 2: hold(p, action, false)
	await frames(30)

func test() -> void:
	fresh(3); await begin()
	for v in main.views: v.prog.stack = ["kapsel", "schirm", "tank_m", "luna"]; v.launch(); v.ship.levels["computer"] = 3
	await frames(5)
	for v in main.views: v.messages.list.clear(); v.flight.hud.help_left = 0.0
	for p in 2: await press(p, "map")
	var had: int = C.pad
	for pair in PAIRS:
		C.pad = 0 if pair == PAIRS[1] else had; C.setup()      # einmal mit Controller, sonst mit dem, was da ist, meist den Ersatztasten
		var title := "%s und %s" % [Bodies.LIST[pair[0]]["name"], Bodies.LIST[pair[1]]["name"]]
		for p in 2: around(p, pair[p]); main.views[p].flight.map_zoom = 1.0
		await frames(60); for p in 2: look(p, title)
		var file: String = title.to_lower().replace(" ", "_"); await shot("karte_%s_nah" % file)
		await sweep("zoom_out", title + " heraus", 130); await shot("karte_%s_mittel" % file); await sweep("zoom_out", title + " heraus", 200); await shot("karte_%s_ganz" % file)
		for p in 2:
			var f = main.views[p].flight; var half: float = minf(f.size.x, f.map_low - f.map_top) * 0.5 / f.map_scale
			check(half > Bodies.dist(Bodies.MARS), "%s, Person %d: Die Bahn des Mars passt nicht hin, %d km" % [title, p + 1, half / 1000.0]); check(f.map_names.has(Bodies.SONNE) and f.map_names.size() >= 3, "%s, Person %d: Namen %s" % [title, p + 1, f.map_names.keys()])
		await sweep("zoom_in", title + " hinein", 330)
		for p in 2: var f = main.views[p].flight; check(f.map_ship.distance_to(Vector2(f.size.x * 0.5, (f.map_top + f.map_low) * 0.5)) < 4.0 or f.map_zoom < 4.0, "%s, Person %d: ganz nah steht das Schiff nicht in der Mitte: %s" % [title, p + 1, f.map_ship])
	C.pad = had; C.setup()
	# Über den Rand der Erde hinaus: Die Karte wechselt den Mittelpunkt, ohne dass das Schiff aus dem Bild springt
	for p in 2:
		var s = main.views[p].ship; around(p, Bodies.ERDE); var r: float = Bodies.soi(Bodies.ERDE) * 1.0045; var v := 900.0; s.x = r; s.y = 0.0; s.vx = v; s.vy = 0.0; s.predict(); main.views[p].flight.map_zoom = [1.0, 0.05][p]
	await frames(60); var seen := [0, 0]
	for i in 240:
		await frames(1)
		for p in 2: look(p, "Rand der Erde"); seen[p] += int(main.views[p].ship.body == Bodies.SONNE)
	check(seen.min() > 60 and seen.max() < 239, "Der Wechsel zur Sonne fehlt: %s" % [seen]); await shot("karte_wechsel")
	var before := Lang.now
	for lang: String in Lang.LANGS: Lang.choose(lang); await frames(3); for p in 2: look(p, lang)
	Lang.choose(before)
