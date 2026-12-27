extends "res://tests/ui/helfer.gd"
## Marslandung im Bild: Korridor zu steil, richtig und zu flach, Bremsen in der Luft, Abstieg, Schirm, Boden und Start.
## Person 1 fliegt mit Mannschaft, Person 2 bringt die Landestation. Das Steuern übernimmt der Bot, die Tasten am Ende sind gedrückt.
const Mars = preload("res://scripts/projects/mars.gd")
const Bodies = preload("res://scripts/bodies.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const STACKS := [["kapsel", "schirm", "beine", "tank_m", "tank_m", "luna"], ["sonde", "r0", "schirm", "beine", "tank_m", "tank_m", "luna"]]
var bot = preload("res://tests/bots/marslandung.gd").new()

func ship(p: int): return main.views[p].ship
func rules(p: int): return ship(p).challenges["mars"]

## Die Ansage passt in ihre Zeile und das Schiff fliegt noch.
func fits(what: String) -> void:
	for p in 2:
		var v = main.views[p]; check(ship(p).outcome == "", "%s: Person %d ist raus: %s" % [what, p + 1, ship(p).outcome])
		var plan: Array = ship(p).nav_plan()
		if plan.is_empty(): continue
		check(W.text_width(plan[0], Style.MEDIUM) <= v.flight.size.x - 48.0 and W.text_width(plan[1], Style.SMALL) <= v.flight.size.x - 48.0, "%s: Ansage zu lang: %s" % [what, plan])
		for r in v.flight.scenes.map(func(sc) -> Array: return sc.rows(ship(p))): for row in r: check(W.text_width(row[0], Style.SMALL) + W.text_width(row[1], Style.SMALL) <= (v.flight.size.x * 0.5 - 50.0) * 0.5, "%s: Zeile zu lang: %s" % [what, row])

func look(what: String, n := 50) -> void:
	for v in main.views: v.messages.list.clear(); v.flight.hud.help_left = 0.0
	await frames(n); fits(what); await shot("marslandung_" + what)

## Fliegt beide so weit, bis die Bedingung gilt. Die Flugbahn rechnet der Bot, das Bild steht solange.
func until(p: int, ready: Callable) -> void:
	var s = ship(p)
	for i in 60 * 1200:
		if s.outcome != "" or ready.call(s): return
		s.sas = 2; bot.frame(s, i)

func test() -> void:
	fresh(3); var c = main.camp; bot.camp = c; await begin(); c.team.levels["computer"] = 3
	var city: Mars = c.team.projects["mars"]; city.start(c, "forschung", 0); await frames(4)
	for p in 2: main.views[p].prog.stack = STACKS[p].duplicate(); main.views[p].launch(); ship(p).levels["computer"] = 3
	await frames(5)
	for p in 2:
		if not "mars" in ship(p).targets: ship(p).targets.append("mars")
		bot.send(ship(p), [-3000.0, 8000.0][p])
	await frames(320); check(ship(0).nav_plan()[0].begins_with("Zu steil") and ship(1).nav_plan()[0].begins_with("Zu flach"), "%s %s" % [ship(0).nav_plan(), ship(1).nav_plan()]); await look("1_daneben")
	for p in 2: bot.aim(ship(p), (rules(p).corridor[0] + rules(p).corridor[1]) * 0.5)
	await look("2_korridor", 100)
	for p in 2: bot.skip(ship(p), "Atmos"); until(p, func(s) -> bool: return s.altitude() < 5000.0 + p * 1500.0)
	await look("3_luft", 10)
	for p in 2: bot.through(ship(p)); bot.settle(ship(p))
	await look("4_umlauf")
	for p in 2: bot.to_brake(ship(p))
	await look("5_abstieg")
	for p in 2: bot.skip(ship(p), "Atmos"); until(p, func(s) -> bool: return s.in_atmosphere() and rules(p).brake_in(s) < 12.0)
	await look("6_bremsen", 10)
	for p in 2: bot.down(ship(p), func(s) -> bool: return s.chute_open > 0.9 and s.clearance() < 700.0 - 550.0 * p)
	await look("7_schirm", 10)
	for p in 2: bot.down(ship(p), func(s) -> bool: return s.clearance() < 25.0)
	await look("8_platz", 3)
	for p in 2: bot.down(ship(p), func(_s) -> bool: return false)
	await frames(20); await shot("marslandung_9_gelandet"); for v in main.views: v.flight.hud.help_left = 0.0
	check(city.open() and city.find("r0")["state"] == "gebaut" and ship(1).flags.has("mars_down"), "Die Landestation steht nicht: %s" % city.find("r0"))
	Input.action_press("p0_zoom_out"); await frames(60); Input.action_release("p0_zoom_out"); await look("10_stadt", 60)
	# Person 1 bleibt da, Person 2 startet wieder
	Input.action_press("p1_thr_up"); Input.action_press("p0_abort"); await create_timer(1.3).timeout; Input.action_release("p0_abort")
	await frames(110); check(ship(0).outcome == "moon" and main.views[0].mode == "ergebnis", "Hierbleiben ist kein sicheres Ende: %s" % ship(0).outcome); await shot("marslandung_11_dableiben")
	check(not ship(1).grounded and ship(1).altitude() > 20.0, "Kein Start von der Stadt: Höhe %d" % ship(1).altitude()); await shot("marslandung_12_start"); Input.action_release("p1_thr_up")
