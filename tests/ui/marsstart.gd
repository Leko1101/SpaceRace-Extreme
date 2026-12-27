extends "res://tests/ui/helfer.gd"
## Start von der Marsstadt im Bild: tanken, abheben mit echten Tasten, neigen, Schub aus, Umlaufbahn, Startfenster zur Erde.
## Beide Hälften starten kurz nacheinander. Nach dem Abheben steuert der Bot nach den Ansagen.
const Mars = preload("res://scripts/projects/mars.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
var bot = preload("res://tests/bots/marsstart.gd").new()

func ship(p: int): return main.views[p].ship

func look(what: String, n := 30) -> void:
	for v in main.views: v.messages.list.clear(); v.flight.hud.help_left = 0.0
	await frames(n)
	for p in 2:
		var plan: Array = ship(p).nav_plan(); check(ship(p).outcome == "" and not plan.is_empty(), "%s: Person %d ohne Ansage, %s" % [what, p + 1, ship(p).outcome])
		for i in mini(2, plan.size()): check(W.text_width(plan[i], [Style.MEDIUM, Style.SMALL][i]) <= main.views[p].flight.size.x - 48.0, "%s: Ansage zu lang: %s" % [what, plan])
	await shot("marsstart_" + what)

func test() -> void:
	fresh(3); var c = main.camp; bot.camp = c; await begin(); c.team.levels["computer"] = 3
	var city: Mars = c.team.projects["mars"]; city.start(c, "forschung", 0); city.find("r0")["state"] = "gebaut"; await frames(4)
	for p in 2: main.views[p].prog.stack = bot.ROCKET.duplicate(); main.views[p].launch(); ship(p).levels["computer"] = 3
	await frames(5)
	for p in 2: ship(p).targets.append("mars"); bot.send(ship(p), 3000.0); bot.set_down(ship(p), p * 60.0, 0.0)
	await frames(20); await shot("marsstart_1_getankt")
	for p in 2: check(ship(p).grounded and ship(p).flags.has("at_mars") and ship(p).target == "erde" and ship(p).delta_v() > 1000.0, "Person %d steht nicht betankt neben der Stadt" % [p + 1])
	# Abheben und nach rechts neigen mit den Tasten beider Personen
	for p in 2: Input.action_press("p%d_thr_up" % p)
	await frames(60 * 6)
	for p in 2: check(not ship(p).grounded, "Person %d hebt nicht ab" % [p + 1]); Input.action_release("p%d_thr_up" % p); Input.action_press("p%d_right" % p)
	await frames(12)
	for p in 2: Input.action_release("p%d_right" % p); check(angle_difference(ship(p).ang, ship(p).up_angle()) > 0.01, "Person %d neigt sich nicht nach rechts" % [p + 1])
	for p in 2: bot.climb(ship(p), 1.0, func(s) -> bool: return s.altitude() > 2500.0 + 3000.0 * p)
	await look("2_neigen", 5)
	bot.climb(ship(0), 1.0, func(s) -> bool: return s.nav_plan()[0].begins_with("Hoch genug")); bot.climb(ship(1), 1.0, func(s) -> bool: return s.nav_plan()[0].begins_with("Am höchsten"))
	await look("3_hoch_genug", 3)
	for p in 2: bot.climb(ship(p), 1.0, func(s) -> bool: return s.nav_plan()[0].begins_with("JETZT"))
	await look("4_rund", 3)
	for p in 2: bot.climb(ship(p)); check(ship(p).outcome == "" and ship(p).orbit()[1] > 14000.0, "Person %d ist nicht in der Umlaufbahn" % [p + 1])
	ship(1).target = "mars"; await look("5_startfenster"); check(ship(0).nav_plan()[0].begins_with("Startfenster Erde") and ship(1).nav_plan()[0] == "Heim zur Erde", "%s %s" % [ship(0).nav_plan(), ship(1).nav_plan()])
