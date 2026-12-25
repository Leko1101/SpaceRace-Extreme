extends "res://tests/ui/helfer.gd"
## Mondbasis zu zweit in einem Durchlauf: planen, liefern, Leute einteilen, Waren laden und heimbringen. Tasten sind echt, nur fliegen tut ein Bot.
const Base = preload("res://scripts/projects/moonbase.gd")
const Ship = preload("res://scripts/ship.gd")
const MOND := 1

func test() -> void:
	Parts.moon = true
	await whole()
	Parts.moon = false

## Eine Runde, in der die Station fertig und alles erforscht ist. Die Besprechung fragt als Nächstes nach dem Mond.
func ready_for_moon() -> void:
	fresh(); var c = main.camp; c.decide()
	for id in ["s_space", "s_orbit", "s_station", "s_flyby", "s_probe", "moon"]: c.find(id)["done"] = 1
	for r in Parts.RESEARCH: if r["id"] != "schub": c.team.levels[r["id"]] = maxi(1, c.team.levels.get(r["id"], 0))
	c.team.levels["computer"] = 3; c.team.levels["rampe"] = 3; c.team.levels["fracht"] = 1; c.team.money = 20000
	c.team.station.finished = [["forschung", 1]]; c.week = 4; c.time = 21.0; c._next_stage()

const CREWED := ["kapsel", "schirm", "hitzeschild", "trenner", "beine", "tank_m", "tank_m", "luna"]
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
