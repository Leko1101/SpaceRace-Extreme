extends "res://tests/ui/helfer.gd"
## An der Sonne im Bild: drei Abstände, im Schatten und in voller Sonne, mit und ohne Spiegel. Nichts darf flackern, auch nicht beim
## Vorspulen, und jede Zeile passt in die halbe Bildschirmbreite. Die Bahn setzt der Bot, gesteuert wird mit Lage und Tasten.
## lauf: takt bild
const Bodies = preload("res://scripts/bodies.gd")
const Sun = preload("res://scripts/challenges/sun.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const STACKS := [["kapsel", "schirm", "hitzeschild", "tank_l", "luna"], ["kapsel", "schirm", "tank_l", "luna"]]
const FAR := [1.7e7, 1.2e7, 8.0e6]      # drei Abstände vom Mittelpunkt der Sonne
const STEP := 0.02                      # so viel heller oder dunkler darf ein Feld des Bildes von einem Bild zum nächsten werden
var bot = preload("res://tests/bots/sonnenflug.gd").new()

func ship(p: int): return main.views[p].ship
func scene(p: int): return main.views[p].flight.scenes.filter(func(sc) -> bool: return sc.get_script().resource_path.ends_with("scenes/swarm.gd"))[0]

## Beide auf eine Bahn mit tiefstem Punkt low, kurz davor.
func place(p: int, low: float, sas := 3) -> void:
	var s = ship(p); var o = bot.arrive(STACKS[p], low, low * 1.02)
	for k in ["grounded", "ignited", "max_alt", "body", "x", "y", "vx", "vy", "ang"]: s.set(k, o.get(k))
	s.target = "sonne"; s.sas = sas; s.heat = Sun.goal(low, Sun.shade(s)); s.throttle = 0.0; s.predict()

func calm() -> void:
	for v in main.views: v.messages.list.clear(); v.flight.hud.help_left = 0.0

## Zeilen und Felder passen, und die Werte stimmen mit den Regeln überein.
func fits(what: String) -> void:
	for p in 2:
		var s = ship(p); var f = main.views[p].flight; var sc = scene(p); check(s.outcome == "", "%s: Person %d ist raus" % [what, p + 1])
		var rows: Array = sc.rows(s); check(rows.size() == int(s.radius() < Sun.hot_zone()), "%s: Zeilen %s" % [what, rows])
		for r in rows:
			check(W.text_width(r[0], Style.SMALL) + W.text_width(r[1], Style.SMALL) <= (f.size.x * 0.5 - 50.0) * 0.5, "%s: Zeile zu lang: %s" % [what, r])
			check(r[1] == "%d %%" % roundi(Sun.goal(s.radius(), Sun.lit(s)) * 100.0) and (r[2] == Style.GOOD) == (Sun.goal(s.radius(), Sun.lit(s)) < Sun.SCORCH), "%s: %s" % [what, r])
		for text in ["Schatten vom Schild 100 %", "Schatten vom Triebwerk 100 %"]: check(W.text_width(text, Style.SMALL) + W.text_width("Sonne 11999 km", Style.SMALL) <= minf(f.size.x - 24.0, 400.0) - 36.0, "%s zu lang" % text)
		var plan: Array = s.nav_plan(); if not plan.is_empty(): check(W.text_width(plan[0], Style.MEDIUM) <= f.size.x - 48.0 and W.text_width(plan[1], Style.SMALL) <= f.size.x - 48.0, "%s: Ansage zu lang: %s" % [what, plan])
		check(f.hud.bottom_y > f.size.y * 0.5, "%s: Die Felder unten reichen bis %d" % [what, f.hud.bottom_y])

## Helligkeit des Bildes in groben Feldern, ohne die Anzeigen oben.
func fields() -> PackedFloat32Array:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image(); img = img.get_region(Rect2i(0, int(img.get_height() * 0.25), img.get_width(), int(img.get_height() * 0.5))); img.resize(32, 9, Image.INTERPOLATE_LANCZOS)
	var out := PackedFloat32Array(); for y in 9: for x in 32: out.append(img.get_pixel(x, y).get_luminance())
	return out

## Aufeinanderfolgende Bilder: Kein Feld springt, und keines geht schnell hin und her.
func steady(what: String, n := 40) -> void:
	var last := await fields(); var most := 0.0; var turns := []; turns.resize(last.size()); turns.fill(0); var way := []; way.resize(last.size()); way.fill(0)
	for i in n:
		var now := await fields()
		for k in now.size():
			var d := now[k] - last[k]; most = maxf(most, absf(d))
			if absf(d) > STEP * 0.5: turns[k] += int(way[k] != 0 and int(signf(d)) != way[k]); way[k] = int(signf(d))
		last = now
	print("  %s: größter Sprung %.3f, Wechsel %d" % [what, most, turns.max()]); check(most < STEP, "%s flackert: %.3f" % [what, most]); check(turns.max() <= 1, "%s geht hin und her" % what)

func test() -> void:
	fresh(3); var c = main.camp; await begin(); c.team.levels["computer"] = 3
	var y = c.team.projects["swarm"]; y.start(c, "forschung", 0)
	for p in 2: main.views[p].prog.stack = STACKS[p].duplicate(); main.views[p].launch(); ship(p).levels["computer"] = 3
	await frames(5)
	# Ohne Spiegel im All, dann mit einem kleinen und einem großen Schwarm
	for p in 2: place(p, FAR[1])
	await frames(90); calm(); await frames(2); fits("noch ohne Spiegel"); await shot("swarm_flug_0_leer")
	for i in 3: y.find(y.add("spiegel", Vector2i(i, 0)))["state"] = "gebaut"
	for i in 3:
		if i == 2: for k in 3: y.find(y.add("spiegel", Vector2i(3 + k, 0)))["state"] = "gebaut"
		for p in 2: place(p, FAR[i])
		await frames(100); calm(); await frames(2); fits("Abstand %d" % i); await shot("swarm_flug_%d" % (i + 1)); await steady("Abstand %d" % i)
	# Ohne Schild reicht bei diesem Abstand auch der Schatten nicht: Die Ansage schickt weg von der Sonne, nicht ins Heck
	check(ship(1).radius() < Sun.nearest(ship(1)) and ship(0).radius() > Sun.nearest(ship(0)), "Abstände"); check("Zu nah" in ship(1).nav_plan()[0] and not "Zu nah" in ship(0).nav_plan()[0], "Ansage ganz nah: %s, %s" % [ship(1).nav_plan(), ship(0).nav_plan()])
	# Herausgedreht: Die Anzeige wechselt, die Kante glüht
	place(0, FAR[1], 1); place(1, FAR[2] * 1.3, 1); await frames(130); calm(); await frames(2); fits("in der Sonne"); await shot("swarm_flug_4_sonne")
	for p in 2: check(scene(p).cover(ship(p)) < 0.1 and scene(p).rows(ship(p))[0][2] == Style.BAD, "Person %d gilt noch als im Schatten" % [p + 1])
	# Gedrückt vorspulen, im Schatten: Die Spiegel blenden aus, statt zu flimmern
	for p in 2: place(p, FAR[1])
	await frames(30); calm(); for a in ["p0_skip", "p1_skip"]: Input.action_press(a)
	await frames(20); await steady("Vorspulen", 20); await shot("swarm_flug_5_vorspulen"); for a in ["p0_skip", "p1_skip"]: Input.action_release(a)
	# Karte und wieder zurück, danach weiter draußen als die heiße Zone: keine Felder, aber die Sonne bleibt
	for p in 2: await press(p, "map"); await frames(3)
	for p in 2: await press(p, "map"); place(p, 2.6e7)
	await frames(90); calm(); await frames(2); fits("weit draußen"); await shot("swarm_flug_6_fern")
	# Ohne Sonnenschwarm gibt es keine Anzeige, die Sonne ist trotzdem da
	for p in 2: ship(p).challenges["sun"].active = false; place(p, FAR[2]); check(scene(p).rows(ship(p)).is_empty(), "Anzeige ohne Schwarm")
	await frames(60); calm(); await frames(2); await shot("swarm_flug_7_ohne")
