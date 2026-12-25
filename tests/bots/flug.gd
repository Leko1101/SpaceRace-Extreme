extends "res://tests/bots/helfer.gd"
## Start, Orbit, Rückkehr, Hitze, Schirm und Landepunkt.

func t_start() -> void:
	var a = make(["kapsel", "messgeraet", "tank_s", "funke"], {}); var s = a[0]
	s.next_stage()
	while s.bottom()["fuel"] > 0.0: burn(s, s.up_angle())
	off(s); s.finish()
	var f := 0
	while s.outcome == "" and f < 999: s.update(D); f += 1
	print("START hoehe %d outcome %s nach %d Bildern, gemeldet %s wissen %d" % [s.max_alt, s.outcome, f, a[1].done, camp.progs[0].wissen])
	a = make(["kapsel", "schirm", "tank_m", "tank_s", "funke"], {}); s = a[0]
	s.next_stage()
	while s.bottom()["fuel"] > 0.0: burn(s, s.up_angle())
	off(s); s.finish()
	while s.outcome == "": s.update(D)
	print("SCHIRM hoehe %d %s v=%.1f gemeldet %s" % [s.max_alt, s.outcome, s.impact_speed, a[1].done])

func t_orbit() -> void:
	var a = make(["kapsel", "satellit", "tank_m", "funke", "trenner", "tank_l", "merkur"], {}); var s = a[0]
	print("ORBIT dv %d: %s ap/pe %s rest-dv %d" % [s.delta_v(), orbit(s), s.orbit(), s.delta_v()])
	print("  Satellit: ", a[1].release_satellite(s), " gemeldet ", a[1].done, " wert ", camp.progs[0].sat_orbits)

func t_rueck() -> void:
	var a = make(["kapsel", "schirm", "tank_m", "funke", "trenner", "tank_l", "merkur"], {}); var s = a[0]
	var ok := orbit(s)
	while s.orbit()[1] > 5000.0 and s.delta_v() > 0: burn(s, atan2(-s.vy, -s.vx))
	off(s); print("RUECK orbit %s, skip: %s, hoehe %d" % [ok, skip(s, "Atmos"), s.altitude()])
	while s.delta_v() > 1.0 and s.outcome == "": burn(s, atan2(-s.vy, -s.vx))
	off(s); s.finish()
	while s.outcome == "" and s.t < 9000: s.update(D)
	print("  ende ", s.outcome, " v ", s.impact_speed, " finishing ", s.finishing, " gemeldet ", a[1].done)

func t_hitze() -> void:
	var what := int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 0
	for shield in [false, true]:
		for v in [0, 1, 2]:
			var top: Array = ["kapsel", "schirm"] + (["hitzeschild"] if shield else [])
			var s = Ship.new(top + [[], ["tank_m", "funke"], ["tank_m", "luna"]][v], {}); var name := ""
			s.next_stage(); s.throttle = 0.0; s.grounded = false; s.heat_proof = true
			if v == 1: s.bottom()["fuel"] = 0.3
			if v == 2: s.segs[0]["dry"] += 0.8
			# Rückkehr: aus welcher Höhe, tiefster Punkt der Bahn
			var from: float = [27000.0, 60000.0, 120000.0, 1.2e6, 1.2e6, 60000.0, 100000.0][what]; var pe: float = [5000.0, 5000.0, 5000.0, 12000.0, 0.0, -99000.0, -99000.0][what]
			var ra: float = from + 100000.0; var rp: float = pe + 100000.0; var rr := 121000.0
			var h := sqrt(2.0 * Ship.MU[0] * ra * rp / (ra + rp)); var speed := sqrt(maxf(Ship.MU[0] * (2.0 / rr - 2.0 / (ra + rp)), 0.0))
			var vt: float = h / rr
			s.x = 0.0; s.y = rr; s.vx = vt; s.vy = -sqrt(maxf(speed * speed - vt * vt, 0.0)); s.max_alt = from; s.chute_armed = true; s.ang = atan2(-s.vy, -s.vx)
			var g := 0
			while s.outcome == "" and g < 200000: s._step(D); g += 1
			print("HITZE von %d km pe %d %s masse %.1f: eintritt %d m/s spitze %.2f, %s v=%.1f g %.1f" % [from / 1000, pe / 1000, "SCHILD" if shield else "ohne  ", Parts.total_mass(s.segs), speed, s.max_heat, s.outcome, s.impact_speed, s.max_g])

## Hitze beim Aufstieg
func t_aufstieg() -> void:
	for st in [["kapsel", "tank_m", "funke", "trenner", "tank_l", "merkur"], ["sonde", "tank_m", "tank_m", "merkur", "seitentank"], ["sonde", "tank_l", "merkur", "booster", "booster"], ["kapsel", "tank_s", "funke", "booster"]]:
		for lean in [0.0, 0.8]:
			var s = Ship.new(st, {"schub": 5}); s.heat_proof = true; s.next_stage()
			while s.delta_v() > 1.0 and s.altitude() < 40000.0 and s.outcome == "" and s.t < 400: burn(s, s.up_angle() - lean * clampf(s.t / 15.0, 0, 1))
			print("AUFSTIEG ", st, " neigung ", lean, " spitze %.2f tempo %d hoehe %d" % [s.max_heat, s.speed(), s.altitude()])

## Fallschirm nach steilen, flachen, leichten und schweren Flügen
func t_schirm() -> void:
	var pick := OS.get_cmdline_user_args()
	var all := [["kapsel", "schirm", "tank_s", "funke"], ["kapsel", "schirm", "tank_m", "tank_s", "merkur"], ["kapsel", "schirm", "tank_m", "tank_m", "merkur"], ["kapsel", "schirm", "tank_l", "merkur"], ["sonde", "schirm", "tank_m", "tank_m", "merkur", "seitentank"]]
	for stack in ([all[int(pick[1])]] if pick.size() > 1 else all):
		for lean in ([float(pick[2])] if pick.size() > 2 else [0.0, 0.5, 1.1]):
			var a = make(stack, {}); var s = a[0]; s.next_stage()
			while s.delta_v() > 1.0 and s.outcome == "": burn(s, s.up_angle() - lean * clampf(s.t / 8.0, 0, 1))
			off(s); var guess: float = s.landing_forecast()
			if not s.hands_off():
				print("SCHIRMTEST %s %.1f: kommt nicht von selbst zurück, tempo %d hoehe %d ap/pe %s" % [stack.slice(2), lean, s.speed(), s.altitude(), s.orbit()] if s.has_method("orbit") else "SCHIRMTEST %s %.1f: kommt nicht von selbst zurück, tempo %d hoehe %d" % [stack.slice(2), lean, s.speed(), s.altitude()])
				continue
			s.finish(); var v_max := 0.0; var g := 0
			while s.outcome == "" and g < 200000: s.update(D); v_max = maxf(v_max, s.speed()); g += 1
			print("SCHIRMTEST %s %.1f: %s v=%.1f hoehe %d tempo %d g %.1f abweichung %d" % [stack.slice(2), lean, s.outcome, s.impact_speed, s.max_alt, v_max, s.max_g, absf(guess - s.ground_pos())])

func t_punkt() -> void:
	for lean in [0.06, 0.12, 0.2, -0.12]:
		var a = make(["kapsel", "schirm", "tank_m", "funke"], {}); var s = a[0]; s.next_stage()
		while s.delta_v() > 1.0: burn(s, s.up_angle() - lean * clampf(s.t / 3.0, 0, 1))
		off(s); var guess: float = s.landing_forecast(); s.finish()
		while s.outcome == "": s.update(D)
		print("PUNKT neigung %.2f vorhersage %d wirklich %d %s" % [lean, guess, s.ground_pos(), s.outcome])
	var s = Ship.new(["kapsel", "tank_s", "funke"], {}); s.next_stage()
	while s.vertical_speed() < 118.0: s.throttle = 1.0; s._step(D)
	while s.outcome == "":
		var amax: float = 40.0 * 0.9 / Parts.total_mass(s.segs) - 9.81
		s.throttle = 1.0 if s.vertical_speed() < -2.0 and s.speed() ** 2 / (2 * amax * 0.8) + 3 > s.altitude() else 0.0
		s._step(D)
	print("SAMTPFOTE max %d %s v=%.1f rest-dv %d" % [s.max_alt, s.outcome, s.impact_speed, s.delta_v()])

func t_tour() -> void:
	for stack in [["kapsel", "schirm", "tank_m", "funke"], ["kapsel", "schirm", "tank_m", "tank_s", "merkur"], ["sonde", "schirm", "tank_m", "funke"]]:
		camp.contracts.append(camp._open({"id": "t%d" % stack.size() + stack[0], "type": "tour", "name": "Tour", "alt": 8000.0, "ret": true, "money": 300, "wissen": 2, "req": []}))
		var a = make(stack, {}); var s = a[0]; s.next_stage()
		while s.delta_v() > 1.0: burn(s, s.up_angle())
		off(s); var up_g: float = s.max_g; s.finish()
		while s.outcome == "": s.update(D)
		print("TOUR ", stack[-1], " ", stack[0], " ", s.outcome, " g beim Start %.1f gesamt %.1f komfort %.2f gemeldet %s" % [up_g, s.max_g, Mission.comfort(s), a[1].done])

## Die Rakete, mit der jede Runde beginnt, kommt mit den Teilen vom Start in den Orbit.
func t_startrakete() -> void:
	camp = Campaign.new(5)
	for te in [9000.0, 13000.0, 17000.0]:
		var a = make(camp.progs[0].stack, camp.team.levels.duplicate()); var s = a[0]; var dv: float = s.delta_v()
		var ok := orbit(s, 26000.0, te)
		print("STARTRAKETE neigung %d: dv %d, orbit %s ap/pe %s rest %d, gemeldet %s, problem '%s'" % [te, dv, ok, s.orbit(), s.delta_v(), a[1].done, camp.launch_problem(0)])
		if ok: failed += 1
	check(failed > 0 and camp.launch_problem(0) == "", "Die Startrakete erreicht keinen Orbit"); verdict("STARTRAKETE")
