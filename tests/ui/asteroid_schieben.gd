extends "res://tests/ui/shipyard_flug.gd"
## Beide Hälften schieben gegriffene Asteroiden mit echten Tasten: Person 1 bringt den großen bis zur Werft, Person 2 lässt den kleinen unterwegs los.
## Dazu passen Hinweise, Ansagen und Felder in jeder Sprache auf 640 px. Mit SHOTS entstehen Bilder von jedem Abschnitt.
## lauf: takt bild
const Tow = preload("res://tests/bots/asteroid_bremsen.gd")

## Setzt das Schiff einer Hälfte so an den Rand, dass die Klammern halten.
func hold_on(p: int, spot: float) -> void:
	var f = rule(p).flight; var out: Vector2 = f.rock.normal(spot).rotated(f.turn); var mid: Vector2 = Vector2.from_angle(spot + f.turn) * f.rock.edge(spot) + out * f.length * 0.5
	f.ang = (-out).angle(); f.x = mid.x; f.y = mid.y; f._grab(); main.views[p].ship.flags["asteroid"] = f.uid

func note(p: int) -> String:
	return " ".join(main.views[p].messages.list.map(func(m: Dictionary) -> String: return str(m)))

func test() -> void:
	RenderingServer.render_loop_enabled = false
	fresh(3); await begin(); y = main.camp.team.projects["shipyard"]; y.start(main.camp, "industrie", 0); y.rare_week = main.camp.week
	for v in main.views: v.prog.stack = STACK.duplicate(); v.launch(); v.ship.levels["computer"] = 3 - v.player * 2
	await frames(5); var ids := ["gross", "klein"]
	for p in 2: beside(p, Asteroid.GOAL + ids[p], Vector2(1000, 0).rotated(1.0 + p), Vector2(-5, 0).rotated(1.0 + p))
	await frames(5); await shot("schieben_anflug")
	for p in 2: hold_on(p, 1.0 + p)
	await frames(30); await shot("schieben_gegriffen")
	for p in 2: set_key(p, "thr_up", 1.0)
	await frames(6)
	for p in 2:
		var v = main.views[p]; check(rule(p).load != null and rule(p).flight == null and v.ship.throttle == 0.0 and v.flight.hud.phase == "schieben" and scene(p).owns(v.ship) and "schwerer" in note(p), "Person %d schiebt nicht: %s, %s" % [p + 1, v.flight.hud.phase, note(p)]); set_key(p, "thr_up", 0.0)
	await press(0, "sas"); check(main.views[0].ship.sas == 0 and "Lenk selbst" in note(0), "Die Lagehilfe geht an"); await frames(40); await shot("schieben_los"); await words()
	await drive(); for p in 2: let_go(p)

## Jede Ansage und jede Zeile passt in eine Bildschirmhälfte.
func words() -> void:
	var before := Lang.now; var wide: float = main.views[0].flight.size.x - 2.0 * Style.GAP - 24.0; var s = main.views[0].ship; var r = rule(0); var was := [s.vx, s.vy, r.load.rate, s.x, s.y]; var seen := {}
	for turning in [0.2, -0.2, 0.0]:
		for more in [1.0, 0.949, 0.92]:
			r.load.rate = turning; s.vx = was[0] * more; s.vy = was[1] * more; var told: Array = r.advice(s); seen[told[0] + told[1]] = told
	seen["Schub"] = ["Weniger Schub!", "Die schwere Seite zieht stärker, als ihr gegenlenken könnt", true]; seen["aus"] = ["Schub aus, die Schlepper der Werft übernehmen", "Die Bahn liegt auf der Höhe der Werft", true]
	s.vx = was[0]; s.vy = was[1]; r.load.rate = was[2]; check(seen.size() >= 7, "Ansagen: %s" % [seen.keys()])
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for told in seen.values():
			check(W.text_width(told[0], Style.MEDIUM) <= wide and W.text_width(told[1], Style.SMALL) <= wide, "%s: Ansage zu breit: %s" % [lang, told]); check(lang == "de" or Lang.t(told[0]) != told[0] and Lang.t(told[1]) != told[1], "%s: Ansage fehlt: %s" % [lang, told])
		for t in [["Nase %d° daneben", 180], ["Dreht %s°/s", "11,5"], ["Schub %d %%", 100], ["höchstens %d %%", 100]]: check(W.text_width(t[0] % t[1], Style.SMALL) <= (minf(480.0, wide + 24.0) - 10.0) / 3.0 - 20.0, "%s: zu breit: %s" % [lang, t[0]])
		for t in ["Bringt den Asteroiden auf die Höhe der Werft", "Die Klammern halten. Vorwärts schiebt, rückwärts lässt los"]: check(W.text_width(t, Style.MEDIUM) <= wide, "%s: zu breit: %s" % [lang, t])
	Lang.choose(before)

func drive() -> void:
	var tugs := [Tow.Tug.new(), Tow.Tug.new()]; var lost := {}; var pics := ["schieben_bremst", "schieben_mitte", "schieben_zweimal"]; var skips := 0
	Engine.time_scale = FAST
	for i in int(400.0 / D / FAST):
		if range(2).all(func(p: int) -> bool: return rule(p).load == null): break
		for p in 2:
			var s = main.views[p].ship; var r = rule(p)
			if r.load == null: let_go(p); continue
			var next: Dictionary = r.next_push(s)
			if p == 1 and s.orbit()[1] < 120000.0:
				let_go(p); Engine.time_scale = 1.0; await press(p, "payload"); check(r.load == null and "kreist jetzt" in note(p), "Loslassen unterwegs: %s" % note(p)); await frames(20); await shot("schieben_losgelassen"); Engine.time_scale = FAST; continue
			if s.skip_left > 0.0: continue
			if not next["now"] and s.throttle <= 0.0 and s.thrust_now <= 0.0 and absf(r.load.rate) < deg_to_rad(4.0):
				let_go(p); s.predict(); var h: Array = main.views[p].flight.hud._hint(s, main.views[p].labels()); check("vorspulen zu" in h[1], "Hinweis: %s" % [h]); if skips == 0: Engine.time_scale = 1.0; await frames(5); await shot("schieben_vorspulen"); await press(p, "map"); await frames(40); await shot("schieben_karte"); await press(p, "map"); Engine.time_scale = FAST
				await press(p, "skip"); skips += 1; check(s.skip_left > 0.0, "Vorspulen geht nicht"); tugs[p].seen.clear(); continue
			tugs[p].late = 0.15; tugs[p].steer(s, r); both(p, "thr_down", "thr_up", s.throttle_input); both(p, "left", "right", s.turn_input)
		await process_frame
		for p in 2: if not whole(p): lost[p] = true
		if not pics.is_empty() and main.views[0].ship.thrust_now > 0.0 and main.views[0].ship.throttle > 0.4 and i % 20 < 2: Engine.time_scale = 1.0; await shot(pics.pop_front()); Engine.time_scale = FAST
	Engine.time_scale = 1.0; var v = main.views[0]; check(rule(0).brought == ["gross1"] and v.ship.outcome == "" and "Schlepper" in note(0), "Nicht heimgebracht: %s, %s" % [v.ship.orbit(), note(0)]); check(lost.is_empty(), "Asteroid ragt aus dem Bild: %s" % lost)
	await frames(20); await shot("schieben_fertig")
	# Beide beenden den Flug. Die Abrechnung nennt, was aus den Brocken wurde
	for p in 2: set_key(p, "abort", 1.0)
	await frames(80)
	for p in 2: set_key(p, "abort", 0.0)
	await frames(30); await shot("schieben_abrechnung"); var lines := [main.views[0].result_lines, main.views[1].result_lines]
	check(["Großer Asteroid an der Werft", "10 Ladungen Erz"] in lines[0] and y.ore == 10, "Abrechnung 1: %s" % [lines[0]]); check(lines[1].any(func(l: Array) -> bool: return l[0] == "Kleiner Asteroid" and "kreist jetzt" in l[1]) and y.drift.has("klein1"), "Abrechnung 2: %s" % [lines[1]])

## Schiff und Asteroid ganz zu sehen? Die Kamera zieht weich nach, darum ein paar Pixel Nachsicht.
func whole(p: int) -> bool:
	var haul = rule(p).load; if haul == null: return true
	var v = main.views[p]; return (haul.long(v.ship) + haul.spot.x + haul.rock.radius) * 0.5 * v.flight.cam_scale < v.flight.size.x * 0.5 + 8.0
