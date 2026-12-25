extends "res://tests/bots/helfer.gd"
## Flüge zum Mond und das Mondprogramm.

func t_mond() -> void:
	for id in ["s_probe", "s_mret"]: camp.find(id)["done"] = 1
	var a = make(["kapsel", "messgeraet", "beine", "tank_m", "luna", "trenner", "tank_l", "merkur"], COMP); var s = a[0]
	print("MOND dv %d orbit %s skip %s" % [s.delta_v(), orbit(s), skip(s, "Startfenster")])
	while s.orbit()[0] < Ship.MOON_DIST - 120000.0 and s.delta_v() > 0.0:
		burn(s, atan2(s.vy, s.vx))
	off(s); s.predict()
	print("  begegnung ", not s.encounter.is_empty(), " mond-pe ", int(s.path_moon_pe), " skip ", skip(s, "Mondbereich"), " koerper ", s.body)
	while s.orbit()[1] > -15000.0 and s.delta_v() > 0.0: burn(s, atan2(-s.vy, -s.vx))
	off(s); print("  skip ", skip(s, "Landeanflug"), " hoehe ", int(s.altitude()), " v ", int(s.speed()))
	s.sas = 2
	while s.outcome == "":
		var amax: float = 30.0 / Parts.total_mass(s.segs) - 1.62
		s.throttle = 1.0 if s.speed() ** 2 / (2 * amax * 0.7) + 15 > s.altitude() and s.speed() > 3.0 and s.vertical_speed() < 0 else 0.0
		s._step(D)
	print("  %s v=%.1f dv=%d t=%d Tage=%.2f gemeldet %s geld %d" % [s.outcome, s.impact_speed, s.delta_v(), s.t, s.t / Campaign.DAY, a[1].done, camp.team.money])

## Kompletter Flug: am Mond vorbei und zurück zur Erde. Aufruf: mondheim <0 ohne Schild, 1 mit Schild>
func t_mondheim() -> void:
	var shield := OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "1"
	var stack: Array = ["kapsel", "schirm"] + (["hitzeschild"] if shield else []) + ["messgeraet", "tank_m", "luna", "trenner", "tank_l", "merkur"]
	var a = make(stack, COMP); var s = a[0]
	print("MONDHEIM schild %s dv %d orbit %s skip %s" % [shield, s.delta_v(), orbit(s), skip(s, "Startfenster")])
	while s.orbit()[0] < Ship.MOON_DIST - 120000.0 and s.delta_v() > 0.0: burn(s, atan2(s.vy, s.vx))
	off(s); s.predict(); print("  skip ", skip(s, "Mondbereich"), " koerper ", s.body, " dv ", int(s.delta_v()))
	# Nicht aufschlagen: seitlich ausweichen, bis die Bahn am Mond vorbeiführt
	var side := signf(s.x * s.vy - s.y * s.vx) * PI / 2.0
	while s.orbit()[1] < 10000.0 and s.delta_v() > 0.0: burn(s, atan2(s.y, s.x) + side)
	off(s); print("  mond-pe ", int(s.orbit()[1]), " dv ", int(s.delta_v()))
	var g := 0
	while s.body == 1 and s.outcome == "" and g < 400000: s.coasting = true; s._step(0.5); g += 1
	s.coasting = false
	print("  zurueck bei der Erde ", s.body == 0, " pe ", int(s.orbit()[1]), " ap ", int(s.orbit()[0]), " dv ", int(s.delta_v()), " t ", int(s.t))
	while s.orbit()[1] > 8000.0 and s.delta_v() > 0.0: burn(s, atan2(-s.vy, -s.vx))
	off(s); print("  pe nun ", int(s.orbit()[1]), " dv ", int(s.delta_v()), " skip ", skip(s, "Atmos"))
	while s.segs.size() > 1: s.next_stage()
	s.next_stage()                      # Resttreibstoff: Schirm von Hand scharf stellen
	s.throttle = 0.0; s.ang = atan2(s.vy, s.vx) + 0.3; s.predict(); print("  vorhersage %.2f masse %.1f tempo %d" % [s.heat_forecast, Parts.total_mass(s.segs), s.speed()])
	s.finish(); g = 0
	while s.outcome == "" and g < 200000: s.update(D); g += 1
	print("  ende %s verglueht %s spitze %.2f v=%.1f Tage %.2f gemeldet %s" % [s.outcome, s.burned, s.max_heat, s.impact_speed, s.t / Campaign.DAY, a[1].done])

## Mondprogramm: erst die Landeprobe, dann in einem eigenen Flug die Besatzung. Danach geht das Spiel weiter.
func t_programm() -> void:
	var c = Campaign.new(5)
	for id in ["s_space", "s_orbit", "s_flyby"]: c.find(id)["done"] = 1
	check(c.complete(0, "moon", 2.0) == [], "Landung zählt ohne Landeprobe")
	var before := camp; camp = c
	for want in ["s_probe", "moon"]:
		var a = make(["kapsel", "beine", "tank_m", "luna"], {}); var s = a[0]
		s.next_stage(); s.throttle = 0.0; s.grounded = false; s.body = 1; s.x = 0.0; s.y = 25001.0; s.vx = 0.0; s.vy = -2.0
		while s.outcome == "": s._step(D)
		check(a[1].done == [want], "Landung meldet %s statt %s" % [a[1].done, want])
	# eine Sonde schafft nur die Probe
	c = Campaign.new(5); camp = c
	for id in ["s_space", "s_orbit", "s_flyby", "s_probe"]: c.find(id)["done"] = 1
	var a = make(["sonde", "beine", "tank_m", "luna"], {}); var s = a[0]
	s.next_stage(); s.throttle = 0.0; s.grounded = false; s.body = 1; s.x = 0.0; s.y = 25001.0; s.vx = 0.0; s.vy = -2.0
	while s.outcome == "": s._step(D)
	check(s.outcome == "moon" and c.find("moon")["done"] == 0, "Sonde gewinnt die bemannte Landung")
	c.complete(0, "moon", 2.0); check(not c.over and c.week == 1, "Die Mondlandung beendet das Spiel")
	camp = before
	verdict("PROGRAMM")
