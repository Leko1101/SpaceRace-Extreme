extends "res://tests/bots/werft_andocken.gd"
## Einmal in der Woche beginnt ein Flug an der fertigen Raumwerft, schon im Orbit und ohne erste Stufe.
const TOP := ["kapsel", "schirm", "beine", "tank_m", "tank_m", "luna"]
const VIEW_GAP := 60.0       # wie YARD_GAP in player_view.gd

func finished_yard() -> Campaign:
	var c := round_with_yard("industrie"); var y: Shipyard = c.team.projects["shipyard"]; y.finished = [["industrie", c.week]]; y.project = {}
	c.agree(0); c.agree(1); c.team.levels.merge({"fracht": 1, "rampe": 2, "tank_l": 1, "luna": 1, "beine": 1, "schirm": 1, "titan": 1, "computer": 3}, true); return c

func from_yard(c: Campaign, p: int, stack: Array) -> Array:
	c.progs[p].stack = stack; c.progs[p].from_yard = true; check(c.launch_problem(p) == "", "Kein Start von der Werft: %s" % c.launch_problem(p))
	c.launch(p, [], true); var s = Ship.new(stack, c.team.levels.duplicate()); s.epoch = c.aloft[p]["start"]; var m := Mission.new(c, p); var v := Haelfte.new(); v.camp = c; v.player = p; v.mission = m
	for h in s.challenges.values(): h.begin(s, v)
	s.on_step = func(dt: float) -> void: m.step(s, dt)
	s.start_beside("shipyard", VIEW_GAP); return [s, m]

## Von der Werft bis auf den Mond, mit einer einzigen Stufe.
func t_werft_mondflug() -> void:
	var c := finished_yard(); c.progs[0].stack = TOP; check(c.launch_problem(0) == "Zu wenig Schub zum Abheben", "Dieselbe Rakete fliegt auch vom Boden: %s" % c.launch_problem(0))
	var a := from_yard(c, 0, TOP); var s = a[0]; check(s.segs.size() == 1 and s.target == "shipyard", "Mehr als eine Stufe")
	# In Ruhe: Eine Minute später ist die Werft noch ebenso weit weg, und die Bahn liegt im All
	for i in 3600: s.update(D)
	var rel: Array = s.target_relative("shipyard"); check(absf(rel[4] - VIEW_GAP) < 5.0 and rel[5] < 0.2 and not s.grounded and s.flags.has("orbit") and s.orbit()[1] > 100000.0 and s.docking == null, "Nicht in Ruhe neben der Werft: %s, Bahn %s" % [rel, s.orbit()])
	check(s.delta_v() > 100.0 and s.thrust_now == 0.0, "Es brennt schon"); s.target = "mond"; var dv: float = s.delta_v(); s.next_stage(); s.throttle = 0.0; skip(s, "Startfenster")
	while s.orbit()[0] < Ship.MOON_DIST - 120000.0 and s.delta_v() > 0.0: burn(s, atan2(s.vy, s.vx))
	off(s); print("  bis zum Mond braucht der Flug ", int(dv - s.delta_v()), " m/s, übrig ", int(s.delta_v())); skip(s, "Mondbereich"); check(s.body == 1, "Kommt nicht beim Mond an: %s" % s.outcome)
	while s.orbit()[1] > -15000.0 and s.delta_v() > 0.0: burn(s, atan2(-s.vy, -s.vx))
	off(s); skip(s, "Landeanflug"); s.sas = 2; var g := 0
	while s.outcome == "" and not s.grounded and g < 200000:
		var amax: float = 30.0 / Parts.total_mass(s.segs) - 1.62; g += 1
		s.throttle = 1.0 if s.speed() ** 2 / (2 * amax * 0.7) + 15 > s.altitude() and s.speed() > 3.0 and s.vertical_speed() < 0 else 0.0; s._step(D)
	check(s.flags.has("moon"), "Landet nicht: %s, v %.1f, dv %d" % [s.outcome, s.impact_speed, s.delta_v()]); verdict("WERFT MONDFLUG")

## Einer je Woche für beide zusammen, auch nach dem Laden. Ein laufender Flug zählt im Spielstand nicht, wie jeder andere Start.
func t_werft_woche() -> void:
	var c := finished_yard(); var y: Shipyard = c.team.projects["shipyard"]; var heavy := ["kapsel", "tank_l", "tank_l", "tank_l", "titan"]
	c.progs[0].stack = heavy; check(c.launch_problem(0) == "Zu schwer für die Startrampe", "Zu leicht: %s" % c.launch_problem(0)); c.progs[1].from_yard = true; c.progs[1].stack = TOP
	var a := from_yard(c, 0, heavy); var s = a[0]; check(c.used == [1, 0] and y.orbit_used == 1, "Der Start zählt nicht: %s, %d" % [c.used, y.orbit_used])
	var why := "Diese Woche ist hier schon eine Rakete gestartet"; check(c.launch_problem(1) == why, "Beide starten von der Werft: %s" % c.launch_problem(1))
	var mid := again(c); check(mid.used == [0, 0] and mid.team.projects["shipyard"].orbit_used == 0 and mid.launch_problem(0) == "" and mid.progs[1].from_yard, "Ein laufender Flug zählt nach dem Laden: %s" % mid.launch_problem(0)); check(y.orbit_used == 1, "Speichern ändert den Stand")
	for i in 600: s.update(D)
	c.land(0, s.t); var e := again(c)
	for k: Campaign in [c, e]:
		for p in 2: k.progs[p].from_yard = true; check(k.launch_problem(p) == why, "Person %d startet noch einmal: %s" % [p + 1, k.launch_problem(p)])
		k.progs[1].from_yard = false; k.progs[1].stack = STACK.filter(func(id: String) -> bool: return id != ""); check(k.launch_problem(1) == "", "Vom Boden geht es nicht: %s" % k.launch_problem(1))
		k.launch(1, []); check(k.used == [1, 1] and not k.aloft[1].has("yard") and k.team.projects["shipyard"].orbit_used == 1, "Der Start vom Boden zählt für die Werft"); k.land(1, 60.0)
		k.next_week(); k.decide(); k.agree(0); k.agree(1); check(k.launch_problem(0) == "", "Am Montag ist die Werft nicht frei: %s" % k.launch_problem(0))
	# Ohne fertige Werft geht es nicht, ein Modul für die Werft beginnt nicht an ihr
	y.finished = []; check(c.launch_problem(0) == "Dafür muss die Raumwerft fertig sein", "Ohne Werft: %s" % c.launch_problem(0)); y.finished = [["industrie", 7]]
	var uid := y.add("solar", Vector2i(0, 3)); y.find(uid)["state"] = "bereit"; y.register(y.find(uid)); c.progs[0].stack = ["kapsel", uid, "tank_m", "luna"]; check("starten vom Boden" in c.launch_problem(0), "Werftmodul von der Werft: %s" % c.launch_problem(0))
	verdict("WERFT WOCHE")
