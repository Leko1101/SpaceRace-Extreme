extends "res://tests/ui/helfer.gd"
## Die Anzeige fern der Erde: Ohne Treibstoff um die Sonne steht da, wie man den Flug beendet, und die Kurszeile der Karte nennt den Körper, den das
## Schiff wirklich erreicht. An Erde und Mond bleibt alles wie zuvor. Beide Hälften mit ihren Tasten, mit SHOTS entstehen Bilder.
const Ship = preload("res://scripts/ship.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const LOST := "halten: beenden, die Erde ist außer Reichweite"

func hint(p: int) -> Array: var v = main.views[p]; return v.flight.hud._hint(v.ship, v.labels())

func course(p: int) -> String: var v = main.views[p]; return "" if v.ship.encounter.is_empty() else v.flight.hud._meeting(v.ship, v.flight._met_body())

func drain(p: int, dry: bool) -> void:
	for g in main.views[p].ship.segs: g["fuel"] = 0.0 if dry else g["fuel_max"]

## Setzt ein Schiff hin: Ort und Tempo vom Körper b aus.
func place(p: int, b: int, at: Vector2, move: Vector2) -> void:
	var s = main.views[p].ship; s.body = b; s.grounded = false; s.ignited = true; s.max_alt = 90000.0; s.heat_proof = true; s.throttle = 0.0; s.target = "mond"
	s.x = at.x; s.y = at.y; s.vx = move.x; s.vy = move.y; main.views[p].messages.list.clear(); s.predict()

## Kreisbahn um einen Körper.
func circle(p: int, b: int, r: float) -> void: place(p, b, Vector2(0, r), Vector2(sqrt(Bodies.mu(b) / r), 0))

## Im Raum um die Sonne kurz vor dem Bereich eines Körpers. aside: so weit zielt der Kurs an seiner Mitte vorbei.
func towards(p: int, b: int, aside: float, fast := 250.0) -> void:
	var s = main.views[p].ship; var o: Array = Ship.body_state(b, s.now()); var gap: float = Bodies.soi(b) * 1.02
	place(p, Bodies.LIST[b]["parent"], Vector2(o[0] + gap, o[1] + aside), Vector2(o[2] - fast, o[3]))

func test() -> void:
	fresh(3); await begin()
	for v in main.views: v.prog.stack = ["kapsel", "schirm", "tank_m", "luna"]; v.launch(); v.ship.levels["computer"] = 3
	await frames(5); for v in main.views: v.flight.hud.help_left = 0.0
	var keys: Array = main.views.map(func(v): return v.labels())
	# Um die Sonne ohne Treibstoff: Ende ansagen. Mit Treibstoff geht das Vorspulen weiter
	for p in 2: circle(p, Bodies.SONNE, 4.5e7); drain(p, true); check(hint(p) == [keys[p]["abort"], LOST], "Ohne Treibstoff, Person %d: %s" % [p + 1, hint(p)])
	await frames(10); await shot("sonne_leer")
	for p in 2: drain(p, false); check(hint(p)[0] == keys[p]["skip"] and hint(p)[1].begins_with("vorspulen zu"), "Mit Treibstoff, Person %d: %s" % [p + 1, hint(p)])
	# Führt die Bahn auch leer noch zur Erde, wartet man lieber darauf
	towards(0, Bodies.ERDE, 0.0); drain(0, true); check(hint(0)[1] != LOST and "Erde" in hint(0)[1], "Kommt von selbst heim: %s" % [hint(0)]); drain(0, false)
	# Lange Wartezeiten stehen in Stunden da, kurze wie immer
	circle(0, Bodies.SONNE, 8.0e7); main.views[0].ship.event_list = [["Apoapsis", main.views[0].ship.t + 100000.0]]; check(hint(0)[1] == "vorspulen zu Apoapsis (27 Stunden)", "Lange: %s" % [hint(0)])
	main.views[0].ship.event_list = [["Apoapsis", main.views[0].ship.t + 125.5]]; check(hint(0)[1] == "vorspulen zu Apoapsis (2:05)", "Kurz: %s" % [hint(0)])
	await courses(); await near_earth()
	await press(1, "map"); circle(1, Bodies.SONNE, 4.5e7); drain(1, true); await frames(3); await stop(1)

## Die Kurszeile auf der Karte.
func courses() -> void:
	for p in 2: await press(p, "map")
	towards(0, Bodies.MARS, 4.0e5); towards(1, Bodies.ASTEROID, 0.0, 40.0); await frames(40)
	check(course(0).begins_with("Mars: Vorbeiflug in "), "Mars: %s" % course(0)); check(course(1) == "Asteroid: Kurs führt zum Boden", "Asteroid: %s" % course(1)); await shot("kurs_mars_asteroid")
	towards(0, Bodies.ERDE, 0.0); check(course(0) == "Erde: Kurs führt zum Boden", "Erde: %s" % course(0)); towards(0, Bodies.ERDE, 1.6e6); check(course(0).begins_with("Erde: Vorbeiflug in "), "An der Erde vorbei: %s" % course(0))
	# Vom Mars aus gesehen liegt die Begegnung hinter dem Rand der Erde, die Zeile nennt trotzdem den richtigen
	towards(1, Bodies.MARS, 0.0); var f = main.views[1].flight; check(f._met_body() == Bodies.MARS and "Mars" in course(1), "Mars: %s" % course(1))
	circle(1, Bodies.ERDE, 125000.0); var o: Array = Ship.body_state(Bodies.MARS, main.views[1].ship.now()); main.views[1].ship.encounter = [o[0], o[1]]; check(f._met_body() == Bodies.MARS, "Von der Erde aus: %d" % f._met_body())
	await frames(3); var before := Lang.now; var wide: float = f.size.x * 0.5 - 28.0
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for text in ["Asteroid: Vorbeiflug in 1234 km", "Asteroid: Kurs führt in die Luft", "Asteroid: Kurs führt zum Boden", "Mars: Kurs führt hin"]: check(W.text_width(text, Style.SMALL) <= wide, "%s zu breit: %s" % [lang, Lang.t(text)])
		check(W.text_width("vorspulen zu Startfenster Asteroid (6789 Stunden)", Style.MEDIUM) < f.size.x - 90.0, "%s: Hinweis zu breit" % lang)
	Lang.choose(before); for p in 2: await press(p, "map")

## An Erde und Mond gelten die alten Texte.
func near_earth() -> void:
	circle(0, Bodies.ERDE, 125000.0); check(hint(0)[1].begins_with("vorspulen zu") and hint(0)[1] != LOST, "Umlaufbahn: %s" % [hint(0)])
	circle(0, Bodies.ERDE, 125000.0); drain(0, true); check(hint(0)[1] != LOST, "Leer in der Umlaufbahn: %s" % [hint(0)])
	place(0, Bodies.ERDE, Vector2(0, 3.7e6), Vector2(0, 900.0)); main.views[0].ship.event_list = []; check(hint(0) == [main.views[0].labels()["abort"], LOST], "Fliegt davon: %s" % [hint(0)]); drain(0, false)
	var o: Array = Ship.moon_state(main.views[0].ship.now())
	for k in [[0.0, "Mondbegegnung: Kurs trifft den Mond"], [90000.0, "Mondbegegnung: Vorbeiflug in "]]:
		place(0, Bodies.ERDE, Vector2(o[0] + 2.1e5, o[1] + k[0]), Vector2(o[2] - 400.0, o[3])); check(course(0).begins_with(k[1]), "Mond: %s" % course(0))
	await frames(3)

## Der Hinweis hält, was er verspricht: Die Taste beendet den Flug.
func stop(p: int) -> void:
	var a := "abort"; var down := [true, false]
	check(hint(p)[1] == LOST, "Kein Hinweis zum Beenden: %s" % [hint(p)])
	for on in down:
		var e: InputEvent
		if C.has_pad() and C.PAD_BUTTONS.has(a): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[a]
		else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][a][0]
		e.pressed = on; Input.parse_input_event(e); await frames(75 if on else 2)
	check(main.views[p].ship.outcome == "abort", "Halten beendet den Flug nicht: „%s“" % main.views[p].ship.outcome)
