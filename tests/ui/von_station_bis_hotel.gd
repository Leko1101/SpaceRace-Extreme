extends "res://tests/ui/hotel_ganz.gd"
## Eine Runde von der Station über die Mondbasis bis ins Hotel. Jede Rakete entsteht Teil für Teil mit gedrückten Tasten in der Werkstatt,
## denn nur so fällt auf, wenn dort ein Modul fehlt (Issue 218). Fliegen tut ein Bot, die letzten Meter mit echten Tasten.
## lauf: takt bild
const OBEN := ["chute", "legs", "payload", "rcs", "arm", "shield"]    # sitzen direkt unter der Kapsel, siehe add_part() in tabs/build.gd
const MOND := ["beine", "tank_m", "luna", "trenner", "tank_l", "merkur", "trenner", "tank_l", "tank_l", "tank_l", "titan"]

func test() -> void:
	classic()
	RenderingServer.render_loop_enabled = false; var had: int = C.pad; var before: Dictionary = Parts.playable.duplicate()
	Parts.moon = true; Parts.playable["moonbase"] = true; C.pad = 0; C.setup()
	await station(); if bad.is_empty(): await moon()
	if bad.is_empty(): await ring()
	C.pad = had; C.setup(); Parts.playable = before; Parts.moon = false; check(bot.bad.is_empty(), "%s" % [bot.bad])

# --- Werkstatt, nur mit Tasten -------------------------------------------------------------------

## Leert den Bauplan und baut diese Rakete aus der Teileauswahl.
func assemble(p: int, stack: Array) -> void:
	var v = main.views[p]; var b = v.hangar.tabs["build"]
	for i in 8: if v.hangar.front() != b: await press(p, "tab_next")
	if b.on_launch: await press(p, "up")
	for i in 8: if b.in_palette: await press(p, "left")
	for i in 20: if b.slot < v.prog.stack.size() - 1: await press(p, "down")
	for i in 20: if v.prog.stack.size() > 1: await press(p, "remove")
	await press(p, "right"); check(b.in_palette and v.prog.stack.size() == 1, "Bauplan nicht leer: %s" % [v.prog.stack])
	# Was oben sitzt, rückt immer an die erste Stelle, also von unten nach oben wählen
	var top: Array = stack.slice(1).filter(func(id: String) -> bool: return Parts.part(id)["kind"] in OBEN); top.reverse()
	for id in [stack[0]] + top + stack.slice(1).filter(func(o: String) -> bool: return not o in top): if not await pick_part(p, b, id): return
	check(v.prog.stack == stack, "Falsche Rakete: %s statt %s" % [v.prog.stack, stack])

func pick_part(p: int, b, id: String) -> bool:
	var rows: Array = b.palette_rows(); var row: int = rows.find_custom(func(g: Array) -> bool: return id in g[1])
	check(row >= 0, "%s steht nicht in der Werkstatt" % id); if row < 0: return false
	for i in 8: if b.row != row: await press(p, "down" if b.row < row else "up")
	var col: int = rows[row][1].find(id)
	for i in 12: if b.col != col: await press(p, "right" if b.col < col else "left")
	await press(p, "ok"); return true

## Baut mit Tasten und startet mit dem Knopf ganz unten.
func lift_off(p: int, stack: Array) -> bool:
	await assemble(p, stack); if not bad.is_empty(): return false
	var v = main.views[p]; for i in 8: if not v.hangar.tabs["build"].on_launch: await press(p, "down")
	var problem: String = main.camp.launch_problem(p); check(problem == "", "Spieler %d darf nicht starten: %s" % [p + 1, problem])
	await press(p, "ok"); await frames(2); check(v.mode == "flug" and not v.simulation, "Spieler %d fliegt nicht: %s" % [p + 1, v.mode]); return v.mode == "flug"

func climb(p: int, top: Array) -> void:
	if await lift_off(p, top + ["hitzeschild", "trenner", "tank_m", "luna"] + UNTEN): await to_ring(p)

## Die Ziele zählen hier als erreicht, dieser Test prüft den Weg und nicht die Zahlen.
func finish(project) -> void:
	var goals: Dictionary = project.projects; var easy := goals.duplicate(true)
	for k in easy: easy[k]["goal"] = {}; easy[k]["extra"] = {}
	project.projects = easy; main.camp.check_project(0, project); project.projects = goals; check(project.project.is_empty() and not project.finished.is_empty(), "%s wird nicht fertig" % project.name)

## Speichern, laden, und beide Hälften bieten das wartende Modul noch an.
func again(uid: String) -> void:
	Parts.special.erase(uid); await reload()
	for v in main.views: check(v.hangar.tabs["build"].palette_rows()[-1][1].has(uid), "Nach dem Laden fehlt %s in der Werkstatt" % uid)

# --- Der Weg ---------------------------------------------------------------------------------------

func station() -> void:
	fresh(); var c = main.camp; c.decide(); bot.camp = c
	for id in ["s_space", "s_orbit", "s_flyby", "s_probe", "moon"]: c.find(id)["done"] = 1
	c.week = 3; c.time = 14.0 * c.DAY; c._plan_week(); c.decide("industrie"); await begin(); c.team.money = 20000
	for r in Parts.RESEARCH: if r["id"] != "schub": c.team.levels[r["id"]] = maxi(1, c.team.levels.get(r["id"], 0))
	c.team.levels["computer"] = 3; c.team.levels["rampe"] = 3
	check(c.add_module(0, "solar", Vector2i(3, 1)) == "" and c.build_module(0, "m1") == "", "Kein Modul für die Station"); await again("m1"); c = main.camp
	if not await lift_off(0, ["kapsel", "schirm", "m1", "tank_m", "luna", "trenner", "tank_l", "merkur"]): return
	var s = main.views[0].ship; bot.dock_flight(s); check(s.docking != null, "Kein Anflug an der Station"); Engine.time_scale = FAST
	for i in int(300 / D / FAST):
		if not bot.pilot_dock(s): break
		both(0, "thr_down", "thr_up", s.throttle_input); both(0, "left", "right", s.turn_input); set_key(0, "hold", float(s.strafe)); await process_frame
	let_go(0); await slow_again(); check(c.team.station.find("m1")["state"] == "gebaut", "Das Solarmodul hängt nicht: %s" % s.outcome); await home(0); finish(c.team.station)

func moon() -> void:
	await week_end(); var c = main.camp; check(c.plan["stage"] == "basis", "Keine Frage nach dem Mond: %s" % c.plan["stage"])
	for what in ["industrie", "ebene"]: await choose(c.plan["stage"], what)
	await begin(); var b = c.team.base; check(b.is_ready("l0") and b.site == "ebene", "Kein Basislager"); await again("l0"); c = main.camp; b = c.team.base
	await land(1, "l0"); check(b.open(), "Das Basislager steht nicht")
	check(c.add_module(0, "solar", Vector2i(3, 2), b) == "", "Setzen geht nicht"); var uid: String = b.modules[-1]["uid"]; check(c.build_module(0, uid) == "", "Bauen geht nicht")
	await land(0, uid); check(b.find(uid)["state"] == "gebaut", "Das Solarfeld steht nicht"); finish(b)

## Bringt ein Modul auf den Mond. Der Flug endet dort, danach die Abrechnung.
func land(p: int, uid: String) -> void:
	if not await lift_off(p, ["sonde", uid] + MOND): return
	var v = main.views[p]; check(bot.to_moon(v.ship, 1) and bot.fly_down(v.ship), "Spieler %d landet nicht: %s" % [p + 1, v.ship.outcome]); await frames(4)
	await keep(p, "abort", 1.2); check(v.mode == "ergebnis" and v.ship.outcome == "moon", "Hierbleiben geht nicht: %s" % v.ship.outcome); await create_timer(1.0).timeout
	for i in 4: if v.mode == "ergebnis": await press(p, "ok"); await create_timer(0.4).timeout
	check(v.mode == "hangar", "Spieler %d hängt in der Abrechnung" % (p + 1))

func ring() -> void:
	await week_end(); while main.camp.plan["stage"] != "route" and main.camp.week < 9: await begin(); await week_end()
	await choose("route", "hotel"); await choose("richtung", "menschen"); await begin(); await sites()
	var uid := [await draw(0, PLAN[0]), await draw(1, PLAN[1])]; await again(uid[0])
	await deliver(0, uid[0]); await deliver(1, uid[1]); check(h().built().size() == 3, "Am Ring hängen %d Module" % h().built().size()); await shot("weg_hotel")
