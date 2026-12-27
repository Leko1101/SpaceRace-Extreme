extends "res://tests/ui/helfer.gd"
## Der Mars in jeder Höhe, bei Tag, Dämmerung und Nacht, mit und ohne Stadt und im Staubsturm. Person 1 am Tag, Person 2 bei Nacht.
const Mars = preload("res://scripts/projects/mars.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const CITY := [["solar", 3, 1], ["kuppel", 4, 2], ["wohnen", 4, 3], ["labor", 5, 2], ["eislabor", 5, 3], ["solar", 2, 2]]
const DAY := 1.0
const DUSK := 0.0
const NIGHT := -1.0

## Setzt ein Schiff neben den Landeplatz, zu der Zeit, zu der die Sonne dort so hoch steht.
func put(p: int, high: float, off: float, sun: float, speed := Vector2.ZERO) -> void:
	var s = main.views[p].ship; var planet := Bodies.radius(Bodies.MARS); var a: float = Mars.ANGLE - off / planet; var best := 9.0
	for i in 400:
		var t: float = i * TAU / absf(Bodies.LIST[Bodies.MARS]["omega"]) / 400.0; var miss := absf(Bodies.sun_height(Bodies.MARS, a, t) - sun)
		if miss < best: best = miss; s.epoch = t; s.t = 0.0
	s.body = Bodies.MARS; s.grounded = high <= 0.0; s.ignited = true; s.heat = 0.0; s.heat_proof = true; s.throttle = 0.0; s.chute_open = 0.0; s.max_alt = 90000.0; s.target = "mars"; s.sas = 0; s.om = 0.0; s.outcome = ""
	var r: float = planet + maxf(high, Mars.height(off) if absf(off) < 2500.0 else 0.0); s.x = cos(a) * r; s.y = sin(a) * r; s.ang = a if speed.x == 0.0 else a - PI / 2.0
	s.vx = sin(a) * speed.x + cos(a) * speed.y; s.vy = -cos(a) * speed.x + sin(a) * speed.y; if s.grounded: s.flags["at_mars"] = true
	s.predict()

func look(what: String) -> void:
	for v in main.views: v.messages.list.clear(); v.flight.hud.help_left = 0.0; v.flight.predict_timer = 0.0
	await frames(6)
	for v in main.views:
		for sc in v.flight.scenes: for row in sc.rows(v.ship): check(W.text_width(row[0], Style.SMALL) + W.text_width(row[1], Style.SMALL) <= (v.flight.size.x * 0.5 - 50.0) * 0.5, "%s: Zeile zu lang: %s" % [what, row])
	await shot("mars_flug_" + what)

func grown() -> void:
	fresh(3); var c = main.camp; await begin(); c.team.levels["computer"] = 3; var city: Mars = c.team.projects["mars"]; city.start(c, "forschung", 0); city.find("r0")["state"] = "gebaut"
	for l in CITY: check(city.add(l[0], Vector2i(l[1], l[2])) != "", "Geht nicht: %s" % [l])
	for m in city.modules: m["state"] = "gebaut"
	for v in main.views: v.prog.stack = ["kapsel", "schirm", "beine", "tank_m", "tank_m", "luna"]; v.launch(); v.ship.levels["computer"] = 3
	await frames(5)

func test() -> void:
	await grown(); var city: Mars = main.camp.team.projects["mars"]
	for v in main.views: check("mars" in v.ship.targets, "Der Mars fehlt unter den Zielen")
	var steps := {"1_umlauf": [40000.0, 20000.0, Vector2(330, 0)], "2_hoch": [14000.0, 9000.0, Vector2(400, -40)], "3_luft": [6000.0, 5000.0, Vector2(420, -60)], "4_tief": [1500.0, 900.0, Vector2(20, -60)], "5_nah": [160.0, 40.0, Vector2(0, -20)], "6_boden": [0.0, 0.0, Vector2.ZERO]}
	for what: String in steps:
		put(0, steps[what][0], steps[what][1], DAY, steps[what][2]); put(1, steps[what][0], steps[what][1], NIGHT, steps[what][2]); await look(what)
		var day = main.views[0].flight.world; var dark = main.views[1].flight.world
		check(day.night < 0.01 and dark.night > 0.99, "%s: Nacht %.2f und %.2f" % [what, day.night, dark.night]); check(day.near.get_luminance() > dark.near.get_luminance(), "%s: Die Nachtseite ist nicht dunkler" % what)
	for v in main.views: v.flight.landing_zoom = 0.3; v.flight.zoom = 0.3
	put(0, 60.0, -30.0, DAY); put(1, 60.0, -30.0, NIGHT); await frames(40); put(0, 60.0, -30.0, DAY); put(1, 60.0, -30.0, NIGHT); await look("7_stadt")
	put(0, 300.0, 1200.0, DUSK); put(1, 5000.0, 1200.0, DUSK); await look("8_daemmerung")
	city.storm_left = 1; put(0, 60.0, -30.0, DAY); put(1, 60.0, -30.0, NIGHT); await frames(40); put(0, 60.0, -30.0, DAY); put(1, 60.0, -30.0, NIGHT); check(city.storm(), "Kein Sturm"); await look("9_sturm")
	# Auf der Erde bleibt alles beim Alten
	for v in main.views: v.ship.body = Bodies.ERDE
	await frames(3); check(main.views[0].flight.world.night == 0.0, "Auf der Erde wird es Nacht")
