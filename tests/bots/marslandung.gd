extends "res://tests/bots/helfer.gd"
## Marslandung: Anflug in den Korridor, bremsen in der Luft, Abstieg zur Stadt, Fallschirm, Triebwerk. Der Bot hat dieselben Eingaben
## wie ein Mensch und richtet sich nach den Ansagen des Flugcomputers.
const Mars = preload("res://scripts/projects/mars.gd")
const Bodies = preload("res://scripts/bodies.gd")
const LANDER_MARS := ["kapsel", "schirm", "beine", "tank_m", "tank_m", "luna"]
const FAR := 900000.0               # so weit vom Mars beginnt der Anflug

## Eine Runde mit angefangener Marsstadt, darin ein Schiff auf dem Weg zum Mars.
func arrive(stack: Array, low: float, way := 1.0) -> Ship:
	camp = Campaign.new(3)
	var city: Mars = camp.team.projects["mars"]
	city.start(camp, "forschung", 0)
	var s: Ship = make(stack, {"computer": 3})[0]
	s.challenges["mars"].city = city.info
	s.targets.append("mars")
	send(s, low, way)
	return s

## Setzt das Schiff weit vor den Mars, der tiefste Punkt seiner Bahn liegt low Meter hoch. way 1 = im Uhrzeigersinn.
func send(s, low: float, way := 1.0) -> void:
	s.target = "mars"
	s.grounded = false; s.ignited = true; s.max_alt = 90000.0; s.body = Bodies.MARS; s.throttle = 0.0
	s.epoch = 1000.0
	var mu := Bodies.mu(Bodies.MARS); var r := Bodies.radius(Bodies.MARS) + FAR; var rp := Bodies.radius(Bodies.MARS) + low
	var v := sqrt(149.0 * 149.0 + 2.0 * mu / r); var side := rp * sqrt(149.0 * 149.0 + 2.0 * mu / rp) / r
	s.x = r; s.y = 0.0; s.vx = -sqrt(v * v - side * side); s.vy = -side * way

func say(s, what: String) -> void: print("  %s: Höhe %.1f km, %d m/s, dv %d, Bahn %d bis %d km, Hitze %.2f, t %d" % [what, s.altitude() / 1000.0, s.speed(), s.delta_v(), s.orbit()[1] / 1000.0, minf(s.orbit()[0], 9e9) / 1000.0, s.max_heat, s.t])

## Lässt das Spiel n Bilder laufen.
func wait(s, n: int) -> void:
	for i in n:
		if s.outcome == "": frame(s, i)

## Schiebt quer zur Flugrichtung, bis der tiefste Punkt stimmt.
func aim(s, low: float) -> void:
	var n := 0
	while absf(s.orbit()[1] - low) > 100.0 and s.delta_v() > 0.0 and n < 60 * 200:
		n += 1
		var up: float = s.up_angle(); var a: float = atan2(s.vy, s.vx); var side := signf(angle_difference(a, up))
		s.throttle = clampf(absf(s.orbit()[1] - low) / 60000.0, 0.02, 1.0)
		s.ang = a + side * PI / 2.0 * signf(low - s.orbit()[1]); s._step(D)
	off(s); s.predict()

## Durch die Luft, bis das Schiff wieder draußen ist oder aufkommt.
func through(s) -> void:
	skip(s, "Atmos")
	var n := 0
	while s.outcome == "" and not s.in_atmosphere() and n < 60 * 60: n += 1; frame(s, n)
	while s.outcome == "" and s.in_atmosphere() and n < 60 * 900: n += 1; s.sas = 2; frame(s, n)

## Vom höchsten Punkt aus eine sichere Umlaufbahn, wie angesagt.
func settle(s) -> void:
	s.predict(); print("  ", s.nav_plan()); skip(s, "Apoapsis")
	while s.delta_v() > 0.0 and s.orbit()[1] < s.challenges["mars"].STEADY: burn(s, atan2(s.vy, s.vx))
	off(s); s.predict(); say(s, "Umlaufbahn")

## Bis zum Bremspunkt vorspulen und so stark bremsen wie angesagt.
func to_brake(s) -> void:
	var m = s.challenges["mars"]
	s.predict(); print("  ", s.nav_plan(), " ", skip(s, "Bremspunkt"))
	if m.burn.is_empty(): check(false, "Kein Bremspunkt"); return
	var n := 0
	while not (not m.burn.is_empty() and m.burn[0] < 0.3) and n < 60 * 60: frame(s, n); n += 1
	var want: float = s.delta_v() - m.burn[1]
	while s.delta_v() > want: burn(s, atan2(-s.vy, -s.vx))
	off(s); s.predict(); say(s, "Abstieg"); print("  ", s.nav_plan())

## Vom Bremspunkt bis zum Boden, nach den Ansagen.
func descend(s) -> void:
	to_brake(s); skip(s, "Atmos"); down(s, func(_s) -> bool: return false)
	say(s, "unten: %s, %.1f m/s, %.1f m neben dem Platz" % [s.outcome, s.impact_speed, s.flags.get("mars_off", s.challenges["mars"].gap(s))])

## Durch die Luft zum Platz, bis das Schiff steht oder ready gilt.
func down(s, ready: Callable) -> void:
	var m = s.challenges["mars"]; var full := false; var told := ""
	for n in 60 * 1200:
		if s.outcome != "" or s.grounded or ready.call(s): break
		s.sas = 2
		var plan: Array = s.nav_plan()
		if not plan.is_empty() and plan[0].left(9) != told: told = plan[0].left(9); say(s, "%s, Platz %d m" % [plan[0], m.gap(s)])
		if not full and m.brake_in(s) <= 0.3 and not m.stop.is_empty(): full = true
		if s.chute_open > 0.0: _sink(s, m)
		elif full: s.throttle = 1.0 if s.speed() > 235.0 else 0.0
		if s.speed() < 249.0 and not s.chute_armed: s.next_stage()
		frame(s, n)
	s.throttle = 0.0; s.turn_input = 0.0

## Am Schirm: mit geneigtem Triebwerk zum Platz schieben, kurz über dem Boden bremsen.
func _sink(s, m) -> void:
	var d: float = m.gap(s); var up: float = s.up_angle(); var side: float = s.vx * sin(up) - s.vy * cos(up)
	var want := clampf(-d * 0.08, -25.0, 25.0); var push := clampf((want - side) * 0.08, -0.5, 0.5)
	if s.clearance() < 60.0: push = clampf(-side * 0.08, -0.15, 0.15)
	var lean := angle_difference(up - push, s.ang)
	s.turn_input = clampf(lean * 3.0, -1.0, 1.0) if absf(lean) > 0.02 else 0.0
	var sink: float = -s.vertical_speed(); var limit: float = 4.0 + s.clearance() * 0.12
	s.throttle = clampf((sink - limit) * 0.3, 0.0, 1.0) if sink > limit else (0.35 if absf(push) > 0.1 and sink > 5.0 else 0.0)

func t_mars_korridor() -> void:
	for low: float in [800000.0, -20000.0]:
		var s := arrive(LANDER_MARS, low); var m = s.challenges["mars"]
		wait(s, 60 * 6)
		print("KORRIDOR ", low, " ", m.corridor, " ", s.nav_plan(), " Hitze ", s.heat_forecast)
		check(m.corridor.size() == 2 and m.corridor[1] > m.corridor[0], "Kein Korridor: %s" % [m.corridor])
		check(s.nav_plan()[0].begins_with("Zu flach" if low > 0.0 else "Zu steil"), "Ansage bei %d: %s" % [low, s.nav_plan()])
	verdict("MARS KORRIDOR")

## Beide Ränder des Korridors, mit und ohne Hitzeschild: Mit Lage Retrograd hält die Luft das Schiff jedes Mal, wie vorhergesagt.
func t_mars_raender() -> void:
	for stack: Array in [LANDER_MARS, ["kapsel", "beine", "tank_m", "tank_m", "luna"], ["kapsel", "hitzeschild", "tank_l", "luna"], ["sonde", "schirm", "beine", "tank_l", "tank_l", "luna"]]:
		var first := arrive(stack, 3000.0); wait(first, 60 * 6); var band: Array = first.challenges["mars"].corridor; check(band.size() == 2 and band[1] > band[0], "%s: kein Korridor" % [stack])
		for low: float in [band[0] + 50.0, band[1] - 50.0]:
			var s := arrive(stack, low); var m = s.challenges["mars"]; wait(s, 60 * 6); check(s.nav_plan()[0] == "Im Korridor", "%s bei %d: %s" % [stack, low, s.nav_plan()]); var told: float = m.way["high"]
			through(s); print("  %s, %.1f km: vorhergesagt %d km, geflogen %d km, Hitze %.2f" % [stack[0] + "+" + stack[1], low / 1000.0, told / 1000.0, s.orbit()[0] / 1000.0, s.max_heat])
			check(s.outcome == "" and s.orbit()[0] < Bodies.soi(Bodies.MARS) and absf(s.orbit()[0] - told) < told * 0.25 + 15000.0, "%s bei %d m: %s, %d statt %d km" % [stack, low, s.outcome, s.orbit()[0] / 1000.0, told / 1000.0])
	# Mit der Spitze voran warnt der Rechner
	var s := arrive(LANDER_MARS, 3000.0); skip(s, "Atmos")
	for i in 60 * 40: if not s.in_atmosphere() or i % 60 > 0 and i < 1200: s.sas = 1; frame(s, i)
	check(s.nav_plan()[0] == "Dreht das Triebwerk nach vorn" and s.nav_plan()[2], "Keine Warnung mit der Spitze voran: %s" % [s.nav_plan()]); verdict("MARS RAENDER")

## Fliegt vom Anflug bis zum Platz.
func whole(s) -> void:
	var m = s.challenges["mars"]
	wait(s, 60 * 6); check(s.nav_plan()[0].begins_with("Zu flach"), "Ansage: %s" % [s.nav_plan()])
	aim(s, (m.corridor[0] + m.corridor[1]) * 0.5); wait(s, 60 * 6); say(s, "Korridor %s" % [m.corridor])
	check(s.nav_plan()[0] == "Im Korridor", "Ansage im Korridor: %s" % [s.nav_plan()])
	through(s); say(s, "gebremst"); check(s.outcome == "" and s.orbit()[0] < m.ROOF, "Die Luft hält das Schiff nicht: %s" % [s.orbit()])
	settle(s); descend(s)

func t_mars_landung() -> void:
	# Mit Mannschaft, aus beiden Richtungen, danach wieder hinauf in eine Umlaufbahn
	for way: float in [1.0, -1.0]:
		var s := arrive(LANDER_MARS, 300000.0, way); var m = s.challenges["mars"]
		whole(s); check(s.outcome == "" and s.grounded and Mars.rating(m.gap(s)) == 3, "Mannschaft, Richtung %d: %s, %.0f m" % [way, s.outcome, m.gap(s)])
		check(s.flags.has("at_mars") and not s.flags.has("moon"), "Zählt nicht als Marslandung oder als Mondlandung: %s" % s.flags)
		if s.outcome != "": continue
		s.throttle = 1.0
		for i in 60 * 600:
			if s.outcome != "" or s.orbit()[0] > 25000.0: break
			var up: float = s.up_angle(); s.ang = up - way * smoothstep(1000.0, 9000.0, s.altitude()) * 1.25; s.throttle = 1.0; frame(s, i)
		off(s)
		for i in 60 * 300: if s.outcome == "" and s.in_atmosphere(): frame(s, i)
		s.predict(); skip(s, "Apoapsis")
		while s.delta_v() > 0.0 and s.orbit()[1] < 15000.0: burn(s, atan2(s.vy, s.vx))
		off(s); say(s, "wieder oben"); check(s.outcome == "" and s.orbit()[1] >= 15000.0, "Kommt nicht wieder in eine Umlaufbahn")
	verdict("MARS LANDUNG")

## Zu steil und zu flach ohne Gegenwehr, und der Sturz auf die Stadt.
func t_mars_fehler() -> void:
	var low := {"flach": 9000.0, "steil": 0.0, "senkrecht": -40000.0}
	for name: String in low:
		var s := arrive(LANDER_MARS, low[name]); s.levels = s.levels.duplicate(); wait(s, 60 * 6); var told: String = s.nav_plan()[0]; through(s); say(s, "%s, %s" % [name, told])
		if name == "flach": check(told.begins_with("Zu flach") and s.outcome == "" and s.orbit()[0] > s.challenges["mars"].ROOF, "Zu flach hält trotzdem: %s, %s" % [told, s.orbit()])
		else: check(told.begins_with("Zu steil") and s.outcome == "crash", "Zu steil geht gut: %s, %s" % [told, s.outcome])
	# Schwer und ohne Schild kurz unter dem Korridor: Dort verglüht das Schiff
	var heavy := arrive(["kapsel", "beine", "tank_m", "tank_m", "tank_m", "tank_m", "luna"], -2000.0); wait(heavy, 60 * 6); through(heavy); say(heavy, "schwer"); check(heavy.burned, "Schwer und steil verglüht nicht: %.2f" % heavy.max_heat)
	var safe := arrive(["kapsel", "beine", "tank_m", "tank_m", "tank_m", "tank_m", "luna", "hitzeschild"], -2000.0); wait(safe, 60 * 6); through(safe); check(not safe.burned, "Der Hitzeschild hilft nicht")
	var s := arrive(LANDER_MARS, 3000.0); var city: Mars = camp.team.projects["mars"]; city.find("r0")["state"] = "gebaut"
	var planet := Bodies.radius(Bodies.MARS); var a := Mars.ANGLE + Mars.PAD / planet
	s.x = cos(a) * (planet + 80.0); s.y = sin(a) * (planet + 80.0); s.vx = -cos(a) * 20.0; s.vy = -sin(a) * 20.0
	for i in 600: if s.outcome == "": frame(s, i)
	check(s.flags.has("hit_city") and s.outcome == "crash" and s.challenges["mars"].loss(s).size() == 3, "Sturz auf die Stadt: %s %s" % [s.outcome, s.flags])
	verdict("MARS FEHLER")

## Die Landestation kommt mit der Sonde.
func t_mars_modul() -> void:
	var s := arrive(["sonde", "r0", "schirm", "beine", "tank_m", "tank_m", "luna"], 300000.0); var city: Mars = camp.team.projects["mars"]
	whole(s); check(s.outcome == "" and s.flags.get("mars_down", "") == "r0" and s.events.has("mars_down"), "Kein Modul abgesetzt: %s %s" % [s.outcome, s.flags])
	if s.flags.has("mars_down"):
		print("  ", city.land(camp, 0, "r0", s.flags["mars_off"])); check(city.open() and city.find("r0")["fine"], "Die Landestation steht nicht genau richtig")
		# Punktlandung: 10 % mehr Wissen aus demselben Labor
		city.modules.append({"uid": "r7", "type": "labor", "x": 2, "y": 2, "state": "gebaut", "name": "Labor", "color": 0}); var before: float = city.measure(city.built())["wissen"]
		city.find("r7")["fine"] = true; var after: float = city.measure(city.built())["wissen"]; check(before > 0.0 and roundi(after) == roundi(before * 1.1), "Die Punktlandung lohnt nicht: %.1f statt %.1f" % [after, before])
		s.bottom()["fuel"] = 0.0; s.challenges["mars"].refuel(s); check(s.bottom()["fuel"] > 0.0, "Die Stadt tankt nicht auf")
	verdict("MARS MODUL")

## Die ganze Reise mit einem Modul: von der Rampe der Erde bis neben den Landeplatz.
func t_mars_reise() -> void:
	camp = Campaign.new(3); var city: Mars = camp.team.projects["mars"]; city.start(camp, "forschung", 0)
	var lv := COMP.duplicate(); lv["computer"] = 3
	var s: Ship = make(["sonde", "r0", "schirm", "beine", "tank_l", "tank_m", "luna", "trenner", "tank_l", "tank_l", "tank_l", "titan"], lv)[0]
	s.challenges["mars"].city = city.info; s.targets.append("mars")
	check(orbit(s, 27000.0, 7000.0), "Kein Orbit"); say(s, "Umlaufbahn um die Erde")
	var far = load("res://tests/bots/fernflug.gd").new(); far.camp = camp
	far.go(s, "mars"); far.ride(s, Bodies.MARS); bad.append_array(far.bad)
	var m = s.challenges["mars"]; wait(s, 60 * 6); print("  ", s.nav_plan()); check(m.corridor.size() == 2 and m.corridor[1] > 0.0, "Kein Korridor: %s" % [m.corridor])
	aim(s, (m.corridor[0] + m.corridor[1]) * 0.5); wait(s, 60 * 6); say(s, "Korridor %s" % [m.corridor])
	through(s); say(s, "gebremst"); settle(s); descend(s)
	check(s.flags.get("mars_down", "") == "r0" and Mars.rating(s.flags["mars_off"]) == 3, "Reise endet nicht an der Stadt: %s %s" % [s.outcome, s.flags])
	verdict("MARS REISE")
