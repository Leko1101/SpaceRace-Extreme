extends "res://tests/ui/helfer.gd"
## Landung an der Mondbasis im echten Spiel: Der gezeichnete Boden ist der, auf dem man steht, an allen drei Orten.
## Danach planen, liefern und nutzen zwei Leute die Basis in einem Durchlauf. Tasten sind echt, nur fliegen tut ein Bot.
const Base = preload("res://scripts/projects/moonbase.gd")
const Ship = preload("res://scripts/ship.gd")
const MOND := 1

func test() -> void:
	Parts.moon = true
	for site in Base.SITE_KEYS: await look(site)
	await whole()
	Parts.moon = false

func ships() -> Array: return [main.views[0].ship, main.views[1].ship]
func scene(p: int): return main.views[p].flight.scenes[1]

## Eine Runde, in der die Station fertig und alles erforscht ist. Die Besprechung fragt als Nächstes nach dem Mond.
func ready_for_moon() -> void:
	fresh(); var c = main.camp; c.decide()
	for id in ["s_space", "s_orbit", "s_station", "s_flyby", "s_probe", "moon"]: c.find(id)["done"] = 1
	for r in Parts.RESEARCH: if r["id"] != "schub": c.team.levels[r["id"]] = maxi(1, c.team.levels.get(r["id"], 0))
	c.team.levels["computer"] = 3; c.team.levels["rampe"] = 3; c.team.levels["fracht"] = 1; c.team.money = 20000
	c.team.station.finished = [["forschung", 1]]; c.week = 4; c.time = 21.0; c._next_stage()

## Schiff an diese Stelle über dem Mond: d Meter rechts vom Landeplatz, high Meter über dem Boden.
func put(s, d: float, high: float, down := 0.0, side := 0.0) -> void:
	var site: String = s.site; var a: float = Base.SITES[site]["angle"] - d / Base.MOON; var r: float = Base.MOON + Base.height(site, d) + high
	while s.segs.size() > 1 and not s.bottom()["legs"]: s.segs.pop_back()
	s.body = MOND; s.grounded = false; s.ignited = true; s.max_alt = 1.2e6; s.x = cos(a) * r; s.y = sin(a) * r; s.ang = a; s.om = 0.0; s.throttle = 0.0; s.segs[-1]["fuel"] = s.segs[-1]["fuel_max"]
	s.vx = sin(a) * side - cos(a) * down; s.vy = -cos(a) * side - sin(a) * down; s.predict()

const LANDER := ["sonde", "beine", "tank_m", "luna"]
const CREWED := ["kapsel", "schirm", "hitzeschild", "trenner", "beine", "tank_m", "tank_m", "luna"]

func start(a: Array, b: Array) -> Array:
	main.camp.used = [0, 0] as Array[int]
	for p in 2: main.views[p].prog.stack = [a, b][p].duplicate(); main.views[p].messages.list.clear(); main.views[p].launch()
	await frames(3); return ships()

## Farbe des Bildes an einer Stelle der Hälfte p.
func pixel(img: Image, p: int, at: Vector2) -> Color:
	var q: Vector2 = root.get_final_transform() * main.views[p].flight.get_global_transform() * at
	return img.get_pixelv(Vector2i(q.round()).clamp(Vector2i.ZERO, img.get_size() - Vector2i.ONE))

## Bilder in 2000 m, 200 m und gelandet, das Gelände passt zu dem, was das Schiff berührt.
func look(site: String) -> void:
	ready_for_moon(); var c = main.camp; c.decide("industrie", site); await begin(); var b = c.team.base
	b.find("l0")["state"] = "gebaut"; c.team.items.erase("l0")
	var spots: Dictionary = {"suedpol": [["solar", 3, 3], ["solar", 3, 2], ["mine", 4, 4], ["raffinerie", 2, 4], ["wohnen", 2, 3]], "ebene": [["solar", 3, 2], ["mine", 2, 3], ["werk", 1, 3], ["wohnen", 2, 2], ["mine", 0, 3]], "hoehle": [["mine", 2, 4], ["atelier", 1, 4], ["wohnen", 2, 3], ["mine", 4, 4], ["solar", 5, 4]]}
	for l in spots[site]: check(b.add(l[0], Vector2i(l[1], l[2])) != "", "%s passt nicht: %s, %s" % [l, site, b.place_problem("", Vector2i(l[1], l[2]))])
	for m in b.modules: m["state"] = "gebaut"
	var s := await start(LANDER, CREWED)
	put(s[0], -700.0, 2000.0, 40.0, 30.0); put(s[1], 12.0, 200.0, 10.0, -1.0); await frames(40); await shot("l_%s_1_anflug" % site)
	var rows: Array = scene(0).rows(s[0]); check(rows.size() >= 2 and rows[0][1].contains("rechts"), "Instrumente: %s" % [rows])
	# Beide stehen: der eine in der Mitte, der andere am Rand des Geländes, wo es nicht eben ist
	var off: float = {"suedpol": 90.0, "ebene": 70.0, "hoehle": -20.0}[site]
	put(s[0], 0.0, 0.5, 0.5); put(s[1], off, 0.5, 0.5); s[1].ang += s[1].ground_slope(); await frames(90)
	check(s[0].grounded and s[0].outcome == "" and absf(s[0].clearance()) < 0.05, "%s: steht nicht am Platz: %s" % [site, s[0].outcome]); check(s[1].outcome == "" or site == "suedpol", "%s: steht nicht am Hang: %s" % [site, s[1].outcome])
	await shot("l_%s_2_gelandet" % site); await RenderingServer.frame_post_draw; var img := root.get_texture().get_image()
	# Unter dem Schiff beginnt der Boden genau am Fuß, daneben dort, wo height() ihn hat
	for p in 2:
		var f = main.views[p].flight; var here: float = s[p].site_gap()
		var cam := [s[p].x + cos(s[p].ang) * Parts.total_height(s[p].segs) * 0.5, s[p].y + sin(s[p].ang) * Parts.total_height(s[p].segs) * 0.5, cos(s[p].up_angle()), sin(s[p].up_angle()), f.cam_scale, Vector2(f.size.x * 0.5, f.cam_y)]
		check(scene(p)._spot(cam, here, Base.height(site, here)).distance_to(scene(p).at(cam, s[p].x, s[p].y)) < 1.0, "%s: Fuß und Boden liegen auseinander" % site)
		for x in [-9.0, -5.0, 5.0, 9.0]:
			var d: float = here + x; var hit: Vector2 = scene(p)._spot(cam, d, Base.height(site, d))
			if hit.x < 8.0 or hit.x > f.size.x - 8.0 or hit.y < 330.0 or hit.y > 560.0 or absf(Base.slope(site, d)) > 0.6 or absf(absf(d) - Base.CLOSE) < 1.5 or absf(absf(d) - 22.0) < 1.5: continue
			var under := pixel(img, p, hit + Vector2(0, 9)); var over := pixel(img, p, hit - Vector2(0, 9))
			check(under.get_luminance() > over.get_luminance() + 0.03, "%s, d %.0f: kein Rand zwischen Boden und Himmel (%.2f, %.2f)" % [site, d, under.get_luminance(), over.get_luminance()])
	for p in 2: main.views[p].ship.outcome = "abort"; main.views[p].finish_flight()
	await frames(5)

const UNTEN := ["trenner", "tank_l", "merkur", "trenner", "tank_l", "tank_l", "tank_l", "titan"]
var bot = preload("res://tests/bots/helfer.gd").new()

## Startet mit der echten Taste aus der Werkstatt und fliegt von der Erde in den Mondorbit und hinunter zum Landeplatz.
func fly(p: int, top: Array) -> void:
	var v = main.views[p]; v.hangar.set_tab(0); v.prog.stack = top + UNTEN; var problem: String = main.camp.launch_problem(p); check(problem == "", "Spieler %d darf nicht starten: %s" % [p + 1, problem])
	await press(p, "start"); await frames(2); check(v.mode == "flug" and not v.simulation, "Spieler %d fliegt nicht: %s" % [p + 1, v.mode])
	var s = v.ship; var rest := 1 if top[0] == "sonde" else 2
	check(bot.orbit(s) and bot.skip(s, "Startfenster") != "", "Kein Orbit: %s" % s.outcome)
	while s.orbit()[0] < Ship.MOON_DIST - 120000.0 and s.delta_v() > 0.0: bot.burn(s, atan2(s.vy, s.vx))
	bot.off(s); bot.skip(s, "Mondbereich"); check(s.body == MOND, "Spieler %d kommt nicht beim Mond an" % (p + 1))
	var side := signf(s.x * s.vy - s.y * s.vx) * PI / 2.0
	while s.orbit()[1] < 10000.0 and s.delta_v() > 0.0: bot.burn(s, atan2(s.y, s.x) + side)
	bot.off(s); s.coasting = true
	while s.vertical_speed() < 0.0 and s.outcome == "": s._step(0.25)
	s.coasting = false
	while (s.orbit()[0] > 16000.0 or s.orbit()[0] < 0.0) and s.delta_v() > 0.0: bot.burn(s, atan2(-s.vy, -s.vx))
	bot.off(s)
	while s.segs.size() > rest: s.next_stage(); s.throttle = 0.0
	check(bot.fly_down(s), "Spieler %d landet nicht: %s" % [p + 1, s.outcome]); await frames(4)

## Eine Taste gedrückt halten, in Sekunden.
func hold(p: int, action: String, secs: float) -> void:
	Input.action_press("p%d_%s" % [p, action]); await create_timer(secs).timeout; Input.action_release("p%d_%s" % [p, action]); await frames(2)

## Flug an der Basis beenden, Abrechnung lesen, zurück in die Werkstatt.
func stay(p: int) -> void:
	await hold(p, "abort", 1.2); check(main.views[p].mode == "ergebnis" and main.views[p].ship.outcome == "moon", "Hierbleiben ist kein sicheres Ende: %s" % main.views[p].ship.outcome)

func leave(p: int) -> void:
	await create_timer(1.0).timeout
	for i in 4: if main.views[p].mode == "ergebnis": await press(p, "ok"); await create_timer(0.4).timeout
	check(main.views[p].mode == "hangar", "Spieler %d hängt in der Abrechnung" % (p + 1))

## Modul mit echten Tasten einzeichnen und bauen.
func draw(p: int, type: String, at: Vector2i) -> void:
	var y = main.views[p].hangar.yard; var b = main.camp.team.base; y.at = at; await press(p, "ok"); check(y.mode == "wahl", "%s: keine Auswahl" % type)
	while b.allowed()[y.pick] != type: await press(p, "right")
	await press(p, "ok"); check(b.at(at).get("type", "") == type, "%s ist nicht eingezeichnet" % type)
	await press(p, "ok"); await press(p, "ok"); check(b.at(at).get("state", "") == "bereit", "%s ist nicht gebaut: %s" % [type, main.camp.build_problem(b.at(at).get("uid", ""))])

func whole() -> void:
	var before: Dictionary = Parts.playable.duplicate(); Parts.playable["moonbase"] = true
	# Woche 4: gemeinsam Richtung und Ort wählen
	ready_for_moon(); var c = main.camp; bot.camp = c; main._start(); await frames(20); check(c.plan["stage"] == "basis", "Keine Frage nach dem Mond: %s" % c.plan["stage"])
	for p in 2: await press(p, "right"); await press(p, "ok")
	await frames(20)
	for p in 2: await press(p, "right"); await press(p, "ok")
	var b = c.team.base; check(b.site == "ebene" and b.kind == "industrie", "Nicht einig: %s %s" % [b.site, b.kind]); await frames(20); await begin()
	# Spieler 1 bringt das Basislager, Spieler 2 zeichnet solange
	for p in 2: main.views[p].hangar.set_tab(5); await press(p, "slot_next")
	await fly(0, ["sonde", "l0", "beine", "tank_m", "luna"]); check(b.open() and b.find("l0")["fine"], "Das Basislager steht nicht"); await shot("r1_basislager")
	await draw(1, "solar", Vector2i(3, 2)); await draw(1, "mine", Vector2i(2, 3)); await draw(1, "werk", Vector2i(1, 3)); await shot("r2_planen"); await stay(0); await shot("r3_abrechnung"); await leave(0)
	# Beide liefern zur selben Zeit, danach fliegt Spieler 2 noch einmal
	var uid := {}
	for m in b.modules: uid[m["type"]] = m["uid"]
	await fly(0, ["sonde", uid["solar"], "beine", "tank_m", "luna"]); await fly(1, ["sonde", uid["mine"], "beine", "tank_m", "luna"]); await frames(30); await shot("r4_beide_geliefert")
	for p in 2: await stay(p); await leave(p)
	await fly(1, ["sonde", uid["werk"], "beine", "tank_m", "luna"]); await stay(1); await leave(1); check(b.built().size() == 4, "Es stehen %d Module" % b.built().size())
	# Leute einteilen, dann die Woche beenden
	var crew = c.team.crew
	for t in [[0, 0, uid["mine"]], [1, 1, uid["werk"]]]:
		main.views[t[0]].hangar.set_tab(6); var r = main.views[t[0]].hangar.roster; r.cursor = t[1]; await press(t[0], "ok"); var guard := 0
		while r.options(crew.members[t[1]])[r.job][0] != t[2] and guard < 30: guard += 1; await press(t[0], "down")
		await press(t[0], "ok"); check(crew.jobs[crew.members[t[1]]] == t[2], "Einteilen, Spieler %d: %s" % [t[0] + 1, crew.jobs])
	await frames(5); await shot("r5_leute")
	for week in 2:
		var now: int = c.week
		for p in 2: if c.used[p] < 3 and not c.ready[p]: await hold(p, "abort", 1.4)
		await frames(10); check(main.state == "bericht" and c.week == now + 1, "Die Woche endet nicht: %s, Starts %s" % [main.state, c.used]); await create_timer(1.0).timeout
		if week == 1: await shot("r6_wochenbericht")
		await begin()
	check(b.goods["bauteile"] >= 2, "Die Kette liefert nichts: %s" % b.goods); print("Waren auf dem Mond: ", b.goods)
	# Beide landen mit Besatzung, laden zur selben Zeit, einer nach dem anderen fliegt heim
	for p in 2: await fly(p, CREWED)
	await shot("r7_vor_dem_laden"); var there: int = b.goods["bauteile"]
	await press(0, "payload"); check(main.views[0].ship.cargo_count() == mini(8, there), "Spieler 1 hat %d geladen" % main.views[0].ship.cargo_count())
	await press(1, "payload"); check(main.views[1].ship.cargo_count() == mini(8, there - mini(8, there)), "Spieler 2 hat %d geladen" % main.views[1].ship.cargo_count()); await shot("r8_geladen")
	var again := Campaign.new(1); again.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(again.team.base.goods["bauteile"] == there, "Waren an Bord fehlen im Spielstand: %s statt %d" % [again.team.base.goods, there])
	await hold(0, "thr_up", 1.5); check(not main.views[0].ship.grounded, "Mit Schub geht es nicht los"); await shot("r9_start")
	check(bot.climb_out(main.views[0].ship) and bot.fly_home(main.views[0].ship), "Heimflug: %s" % main.views[0].ship.outcome); await create_timer(2.2).timeout; await shot("r10_heim")
	check(main.views[0].mode == "ergebnis" and c.team.goods["bauteile"] == mini(8, there) and b.pickups == 1, "Nichts angekommen: %s" % c.team.goods)
	await stay(1); check(b.goods["bauteile"] == there - mini(8, there), "Wer bleibt, gibt die Waren nicht zurück: %s" % b.goods); await leave(0); await leave(1)
	main.views[0].hangar.set_tab(5); main.views[1].hangar.set_tab(6); await frames(5); await shot("r11_werkstatt")
	check(bot.bad.is_empty(), "%s" % [bot.bad]); Parts.playable = before
