extends "res://tests/bots/helfer.gd"
## Von der Rampe zu Mars, Asteroid und Sonne und wieder heim, so wie der Flugcomputer es ansagt.
const Bodies = preload("res://scripts/bodies.gd")
const Transfer = preload("res://scripts/transfer.gd")
const STACK := ["kapsel", "schirm", "hitzeschild", "trenner", "tank_l", "tank_m", "luna", "trenner", "tank_l", "tank_l", "tank_l", "titan"]

func say(s, what: String) -> void: print("  %s: %s, Tag %.1f, dv %d, Bahn %s" % [what, Bodies.LIST[s.body]["name"], s.t / 3600.0, s.delta_v(), s.orbit()])

## Wie ein Mensch am Steuer: vorspulen bis zum Fenster, bei JETZT Vollgas, bei 0 aus.
func go(s, id: String) -> void:
	s.target = id
	s.predict()
	print("  ", s.nav_plan())
	var n := 0
	for i in 4:
		print("  ", skip(s, "Startfenster"))
		n = 0
		while not s.nav_burn and n < 60 * 10: frame(s, n); n += 1
		if s.nav_burn: break
	check(s.nav_burn, id + ": Der Rechner sagt das Zünden nicht an")
	var before: float = s.delta_v()
	var way := signf(s.transfer_dv())      # von weiter draußen heim: gegen die Flugrichtung
	while s.nav_burn and s.delta_v() > 0.0 and s.transfer_dv() * way > 0.0: burn(s, atan2(s.vy * way, s.vx * way))
	off(s); s.predict()
	say(s, "unterwegs, gebrannt %d m/s" % int(before - s.delta_v()))

## Spult vor, bis das Schiff bei b ist, höchstens über ein paar Ereignisse.
func ride(s, b: int) -> void:
	for i in 8:
		if s.body == b: break
		print("  ", skip(s))
	s.predict()
	say(s, "angekommen"); print("  ", s.event_list)
	check(s.body == b, "nicht angekommen: " + Bodies.LIST[b]["name"])

## Bremst am tiefsten Punkt in eine Umlaufbahn.
func settle(s) -> void:
	skip(s, "Periapsis")
	while s.delta_v() > 0.0 and (s.orbit()[0] > Ship.orbit_roof(s.body) * 0.5 or s.orbit()[2] > 0.1): burn(s, atan2(-s.vy, -s.vx))
	off(s); say(s, "in der Umlaufbahn")
	check(s.orbit()[2] < 0.12, "keine Umlaufbahn")

## Von weit draußen in die Luft der Erde und an den Schirm.
func home(s) -> void:
	# Quer zum Flug schieben, bis der tiefste Punkt in der Luft liegt
	var g := 0
	while absf(s.orbit()[1] - 6500.0) > 500.0 and g < 60 * 120 and s.delta_v() > 0.0:
		g += 1
		s.throttle = clampf(absf(s.orbit()[1] - 6500.0) / 200000.0, 0.02, 1.0)
		s.ang = atan2(s.vy, s.vx) + (PI / 2 if _miss(s, PI / 2) < _miss(s, -PI / 2) else -PI / 2)
		s._step(D)
	off(s); say(s, "auf Heimkurs"); print("  ", skip(s, "Atmos"))
	# So schnell würde das Schiff verglühen: bremsen, bis die Vorhersage unter der Warnung liegt.
	var tank: float = s.delta_v()
	s.predict()
	while s.heat_forecast > 0.6 and s.delta_v() > 0.0: burn(s, atan2(-s.vy, -s.vx)); s.predict()
	off(s); print("  gebremst %d m/s, Hitze voraus %.2f" % [int(tank - s.delta_v()), s.heat_forecast])
	while not s.chute_armed: s.next_stage()
	s.finish()
	g = 0
	while s.outcome == "" and g < 100000: s.update(D); g += 1
	print("  %s mit %.1f m/s, Hitze %.2f, Rest %d m/s, Tag %.1f" % [s.outcome, s.impact_speed, s.max_heat, s.delta_v(), s.t / 3600.0])
	check(s.outcome == "recovered", "nicht heil zu Hause: " + s.outcome)

## So weit läge der tiefste Punkt neben der Luft, wenn das Schiff ein wenig zu dieser Seite schiebt.
func _miss(s, side: float) -> float:
	var a: float = atan2(s.vy, s.vx) + side
	var old := [s.vx, s.vy]
	s.vx += cos(a) * 0.01; s.vy += sin(a) * 0.01
	var off_by: float = absf(s.orbit()[1] - 6500.0)
	s.vx = old[0]; s.vy = old[1]
	return off_by

func start(id: String) -> Ship:
	var lv := COMP.duplicate(); lv["computer"] = 3
	var s: Ship = make(STACK, lv)[0]
	s.targets.append(id)
	print(id.to_upper(), " Orbit ", orbit(s, 27000.0, 7000.0), " dv ", int(s.delta_v()))
	return s

func t_fernflug_mars() -> void:
	var s := start("mars")
	go(s, "mars"); ride(s, Bodies.MARS); settle(s)
	check("erde" in s.targets, "Die Erde fehlt unter den Zielen")
	go(s, "erde"); ride(s, Bodies.ERDE); home(s)
	verdict("FERNFLUG MARS")

func t_fernflug_sonne() -> void:
	var s := start("sonne")
	go(s, "sonne"); skip(s); skip(s, "Periapsis"); say(s, "an der Sonne")
	check(s.body == Bodies.SONNE and s.radius() < 2.0e7, "nicht nah genug an der Sonne")
	ride(s, Bodies.ERDE); home(s)
	verdict("FERNFLUG SONNE")

func t_fernflug_asteroid() -> void:
	var s := start("asteroid")
	go(s, "asteroid"); skip(s)
	print("  ", skip(s, "Annäherung")); s.sas = 6
	var n := 0
	while n < 60 * 1500 and s.outcome == "":
		n += 1
		if n % 15 == 0: s.predict()
		var p: Array = s.dock_phase()
		var rel: Array = s.target_relative("asteroid")
		if n % 6000 == 1: print("  ", n / 60, " s: ", int(rel[4]), " m, ", int(rel[5]), " m/s ", p, " ", s.dock_plan())
		if p.is_empty() or p[0] == "fertig": break
		var turned: bool = absf(angle_difference(s.ang, atan2(rel[1], rel[0]) if p[0] == "hin" else atan2(-rel[3], -rel[2]))) < 0.1
		s.throttle = 1.0 if p[0] != "warten" and turned else 0.0
		s.hold_warp = p[0] == "warten" and p[1] > 60.0
		s.update(D)
	s.hold_warp = false; off(s)
	var e: Array = s.target_relative("asteroid")
	print("  am Asteroiden nach ", n / 60, " s: ", int(e[4]), " m, ", int(e[5]), " m/s"); say(s, "dort")
	check(s.body == Bodies.ASTEROID, "nicht beim Asteroiden")
	# Kein Einschwenken: Im Weltraum daneben zündet man zum Heimflug wie von einer Umlaufbahn um die Sonne
	while e[5] > 0.5 and s.delta_v() > 0.0: s.throttle = 0.05; s.ang = atan2(-e[3], -e[2]); s._step(D); e = s.target_relative("asteroid")
	off(s)
	while s.body == Bodies.ASTEROID and s.t < 2.0e6: s.throttle = 0.1 if s.speed() < 4.0 else 0.0; s.ang = s.up_angle(); s._step(D)
	off(s); say(s, "wieder weg")
	go(s, "erde"); ride(s, Bodies.ERDE); home(s)
	verdict("FERNFLUG ASTEROID")
