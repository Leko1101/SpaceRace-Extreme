extends SceneTree
## Bots fliegen jede Missionsart mit dem echten Spielcode.
## Aufruf: godot --headless --path . -s tests/bots.gd -- <Name einer t_-Funktion ohne t_>
## regeln, programm, gleichzeitig, speichern und startrakete prüfen selbst und enden mit 1 bei Fehlern, die anderen drucken Werte.
const Ship = preload("res://scripts/ship.gd")
const Parts = preload("res://scripts/parts.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Mission = preload("res://scripts/mission.gd")
const Market = preload("res://scripts/market.gd")
const D := 1.0 / 60.0
var camp: Campaign
var failed := 0

func make(stack: Array, lv: Dictionary) -> Array:
	var s = Ship.new(stack, lv)
	var m = Mission.new(camp, 0)
	s.on_step = func(dt: float) -> void: m.step(s, dt)
	return [s, m]

func burn(s, a: float) -> void:
	s.throttle = 1.0; s.ang = a; s._step(D)
	if Parts.seg_fuel(s.bottom()) <= 0.0 and s.segs.size() > 1: s.next_stage(); s.throttle = 1.0

func off(s) -> void:
	s.throttle = 0.0; s._step(D)

func orbit(s, h := 27000.0, te := 13000.0) -> bool:
	s.next_stage()
	while s.orbit()[0] < h and s.outcome == "" and s.t < 500.0 and s.delta_v() > 0.0:
		burn(s, s.up_angle() - pow(clampf((s.altitude() - 400.0) / te, 0, 1), 0.6) * deg_to_rad(85))
	off(s)
	while s.outcome == "" and s.x * s.vx + s.y * s.vy > 0.0 and s.altitude() < s.orbit()[0] - 60.0: s._step(0.05)
	while s.outcome == "" and s.orbit()[1] < h - 4000.0 and s.delta_v() > 0.0: burn(s, s.up_angle() - PI / 2)
	off(s)
	return s.flags.has("orbit")

## Ein Bild wie im Spiel: die Vorhersage läuft viermal je Sekunde mit.
func frame(s, n: int) -> void:
	if n % 15 == 0: s.predict()
	s.update(D)

func skip(s, want := "") -> String:
	for tries in 12:
		s.predict()
		var e = s.next_event()
		if e.is_empty() or not s.skip_to_event(): return "kein Ereignis"
		var frames := 0
		while s.skip_left > 0.0 and frames < 2000: s.update(D); frames += 1
		if want == "" or e[0].begins_with(want): return "%s (%d Bilder)" % [e[0], frames]
	return "nicht gefunden: " + want

func _initialize() -> void:
	camp = Campaign.new(5)
	for c in camp.contracts:
		if c["id"] in ["s_space", "s_orbit", "s_sat", "s_flyby", "s_station"]: c["done"] = 1
	for id in ["s_station", "s_flyby", "s_sat"]: camp.find(id)["done"] = 0
	var args := OS.get_cmdline_user_args()
	var what: String = args[0] if args.size() > 0 else "start"
	call("t_" + what)
	quit(failed)

var bad: Array = []
func check(cond: bool, what: String) -> void: if not cond: bad.append(what)
func verdict(name: String) -> void:
	print(name, " ", "in Ordnung" if bad.is_empty() else "FEHLER: %s" % [bad]); failed = int(not bad.is_empty())

const COMP := {"computer": 1}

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

func t_station() -> void: dock("station", ["kapsel", "fracht", "tank_m", "funke", "trenner", "tank_l", "merkur"])
func t_wrack() -> void: dock("wrack", ["kapsel", "tank_m", "funke", "trenner", "tank_l", "merkur"])

func dock(id: String, stack: Array, given := []) -> void:
	var a = given if given.size() > 0 else make(stack, COMP); var s = a[0]
	s.target = id
	print(id.to_upper(), " orbit ", orbit(s, 27000.0, 9000.0 if s.segs[0]["cap_id"] == "kapsel_l" else 13000.0), " dv ", int(s.delta_v()), " skip ", skip(s, "Startfenster"), " t ", int(s.t))
	while true:
		var before: float = s._pred_closest() if s.has_method("_pred_closest") else pred(s)
		if s.orbit()[0] > Ship.TARGETS[id]["r"] - 100000.0 + 8000.0 or s.delta_v() <= 0: break
		if s.orbit()[0] > Ship.TARGETS[id]["r"] - 100000.0 - 500.0 and before < 1500.0: break
		burn(s, atan2(s.vy, s.vx))
	off(s); print("  naechste Annaeherung ", int(pred(s)), " m mit ", int(s.closest_speed), " m/s; skip ", skip(s, "Ann"))
	s.sas = 4
	var g := 0
	while not s.flags.has("dock_" + id) and g < 60 * 400 and s.outcome == "":
		g += 1
		var r = s.target_relative(id)
		var closing: float = (r[0] * r[2] + r[1] * r[3]) / r[4]
		if r[4] > 2500.0 and closing < 10.0:
			s.sas = 5; s.throttle = 0.3
		elif r[4] < 6000.0 or closing <= 0:
			s.sas = 4; s.throttle = 1.0 if r[5] > 12.0 and r[4] < 200.0 + r[5] * r[5] / 4.0 + 1800.0 else 0.0
		else: s.throttle = 0.0
		s._step(D)
	var e = s.target_relative(id)
	print("  angedockt ", s.flags.has("dock_" + id), " dist ", int(e[4]), " v ", int(e[5]), " dv ", int(s.delta_v()), " t ", int(s.t), " gemeldet ", a[1].done)

## Flug zum Ziel, dann Bremsen, Wiedereintritt und Landung am Schirm
func heim(id: String, stack: Array, lv := COMP) -> void:
	var a = make(stack, lv); var s = a[0]; s.targets.append("notruf")
	print("HEIM ", id, " dv ", int(s.delta_v()), " masse %.1f" % s.start_mass)
	dock(id, stack, a)
	while s.orbit()[1] > 5000.0 and s.delta_v() > 0: burn(s, atan2(-s.vy, -s.vx))
	off(s); var text := skip(s, "Atmos")
	while not s.chute_armed: s.next_stage()      # wie im Spiel: Schirm von Hand auslösen
	s.finish(); var g := 0
	while s.outcome == "" and g < 100000: s.update(D); g += 1
	print("  heim: %s, %s v=%.1f max_g %.1f rest-dv %d passagiere %d gemeldet %s flags %s" % [text, s.outcome, s.impact_speed, s.max_g, s.delta_v(), s.passengers, a[1].done, s.flags.keys()])

func t_risiko() -> void:
	# Zweites Leben: harter Aufschlag, danach verbraucht. Am Mond zählt es nicht.
	item("k", "tank_s", [{"id": "life", "value": 1.0}])
	Market.register(Market.make_unique("phoenix")); Market.register(Market.make_unique("schwamm"))
	for v in [["kapsel", "k", "funke", 0], ["kapsel", "k", "funke", 1], ["q_phoenix", "tank_s", "funke", 0], ["kapsel", "tank_s", "funke", 0]]:
		var s = Ship.new(v.slice(0, 3), {}); s.next_stage(); s.throttle = 0.0; s.grounded = false; s.body = v[3]
		s.x = 0.0; s.y = Ship.RADIUS[v[3]] + 200.0; s.vy = -80.0; s.vx = 0.0; s.max_alt = 5000.0
		while s.outcome == "": s._step(D)
		print("LEBEN ", v, " ", s.outcome, " verbraucht '", s.life_used, "' v ", int(s.impact_speed))
	# Verglühen mit und ohne Leben, Vorhersage gegen Wirklichkeit
	for st in [["kapsel", "schirm", "tank_m", "funke"], ["kapsel", "schirm", "k", "tank_m", "funke"], ["kapsel", "schirm", "hitzeschild", "tank_m", "funke"]]:
		var s = Ship.new(st, {}); s.next_stage(); s.throttle = 0.0; s.grounded = false; s.chute_armed = true; s.x = 0.0; s.y = 121000.0; s.vx = 1100.0; s.vy = -520.0
		s.predict(); var f: float = s.heat_forecast; s.finish(); var g := 0
		while s.outcome == "" and g < 100000: s.update(D); g += 1
		print("GLUT ", st.slice(2), " vorhersage %.2f wirklich %.2f %s verglueht %s leben %s" % [f, s.max_heat, s.outcome, s.burned, s.life_used])
	# Montagsmodell und Schwamm
	item("mo", "funke", [{"id": "monday", "value": 0.4}])
	print("MONTAG ", Parts.stage_stats(["kapsel", "tank_s", "mo"], {"montag": 1})[0]["twr"], " sonst ", Parts.stage_stats(["kapsel", "tank_s", "mo"], {"montag": 0})[0]["twr"])
	var s = Ship.new(["kapsel", "q_schwamm", "funke"], {}); s.next_stage(); s.throttle = 0.0; s.grounded = false; s.x = 0.0; s.y = 150000.0; s.vx = 808.0; s.bottom()["fuel"] = 0.1
	for i in 600: s._step(1.0)
	print("SCHWAMM nach 10 min ", s.bottom()["fuel"], " von ", s.bottom()["fuel_max"])

## Einzelstücke: Plan, Verlust, Rückkehr auf den Markt
func t_einzel() -> void:
	var c = Campaign.new(5); var p = c.team
	var plan: Array = []
	for w in range(4, 13): plan.append(c.upcoming(w)[-1]["item"].get("unique", "-"))
	print("EINZEL ", plan); seed(1); var tries := 0
	c._give_item(0, Market.make_unique("riese"))
	while p.items.has("q_riese") and tries < 200: c.settle_items(0, ["q_riese"], [], false); tries += 1
	print("  verloren nach ", tries, " Verlusten, wartet ", c.lost_uniques, " naechste Woche ", c.upcoming(2)[-1]["item"]["name"]); c.next_week(); print("  im Angebot ", c.offers[-1]["item"]["name"], " für ", c.offers[-1]["price"], " wartet ", c.lost_uniques)
	check(c.offers[-1]["item"].get("unique", "") == "riese" and c.lost_uniques.is_empty(), "Verlorenes Einzelstück kommt nicht wieder")
	for key in Market.UNIQUES: print("  ", Market.make_unique(key)["name"], " ", Market.trait_lines(Market.make_unique(key)).map(func(t): return t[0]))
	verdict("EINZEL")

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

func t_rettung() -> void:
	camp.find("s_station")["done"] = 1
	var pick := OS.get_cmdline_user_args()
	var all := [["kapsel_l", "schirm", "tank_m", "luna", "trenner", "tank_l", "merkur", "booster"], ["kapsel_l", "schirm", "tank_m", "luna", "trenner", "tank_m", "tank_m", "tank_s", "merkur", "booster"],
		["kapsel_l", "schirm", "tank_m", "tank_s", "luna", "trenner", "tank_l", "merkur", "booster"]]
	var lv := COMP.duplicate(); lv["effizienz"] = int(pick[2]) if pick.size() > 2 else 0
	heim("notruf", all[int(pick[1]) if pick.size() > 1 else 0], lv)
	print("  geld ", camp.team.money, " items ", camp.team.items.keys())

func t_ohneplatz() -> void:
	camp.find("s_station")["done"] = 1
	heim("notruf", ["kapsel", "schirm", "tank_m", "luna", "trenner", "tank_l", "merkur"])

func t_bergung() -> void:
	camp.find("s_wreck")["done"] = 1
	heim("wrack", ["sonde", "schirm", "greifarm", "tank_m", "luna", "trenner", "tank_l", "merkur"])
	print("  fund ", camp.salvage_find(0).get("name"), " zweites Mal ", camp.salvage_find(0))

func t_station2() -> void:
	print("LIEFERUNG ", camp.deliver(0)); check(camp.team.goods["bauteile"] == 2, "Fracht kommt nicht aufs Lager")
	for depot in [0.0, 0.5, 1.0]:
		var a = make(["kapsel", "duesen", "tank_m", "wespe"], COMP); var s = a[0]; s.depot = depot
		s.next_stage(); s.grounded = false; s.throttle = 0.0; s.bottom()["fuel"] = 0.2; s.bottom()["gas"] = 0.0
		var st = Ship.target_state("station", s.now()); s.x = st[0] + 500.0; s.y = st[1]; s.vx = st[2]; s.vy = st[3]
		s._step(D); check(absf(s.bottom()["fuel"] - maxf(0.2, 1.5 * depot)) < 0.01, "Station tankt falsch auf: %s" % s.bottom()["fuel"])
	verdict("STATION2")

func t_netz() -> void:
	var p = camp.progs[0]
	camp.find("s_sat")["done"] = 1
	for alt in [40000.0, 60000.0, 43000.0]:
		print("NETZ ", alt, " gruppe ", p.add_sat(0, alt), " einkommen ", p.weekly_sat_income())
	var a = make(["kapsel", "satellit", "tank_m", "funke"], {}); var s = a[0]; s.next_stage(); s.throttle = 0.0; s.grounded = false
	s.x = 0.0; s.y = 141000.0; s.vx = sqrt(Ship.MU[0] / 141000.0); s.vy = 0.0
	print("  ", a[1].release_satellite(s)); s._step(D); print("  gemeldet ", a[1].done, " einkommen ", p.weekly_sat_income(), " im Netz ", p.sats_in_net())
	# Mond und Erde zählen getrennt
	print("  mond gruppe ", p.add_sat(1, 41000.0))
	var c = Campaign.new(1); p.team.goods["bauteile"] = 3; p.forged = 2; c.from_dict(JSON.parse_string(JSON.stringify(camp.to_dict())))
	print("  geladen: netz ", c.progs[0].sats_in_net(), " einkommen ", c.progs[0].weekly_sat_income(), " bauteile ", c.team.goods["bauteile"], " forged ", c.progs[0].forged)

func t_schmiede() -> void:
	var p = camp.progs[0]; var rng := RandomNumberGenerator.new(); rng.seed = 3
	for i in 4:
		camp._give_item(0, Market.make_item("t%d" % i, ["merkur", "tank_m", "booster", "tank_m"][i], 2 if i == 3 else 1, rng))
	p.levels = {"merkur": 1}; p.stack = ["kapsel", "t1", "t0"]
	print("SCHMIEDE ", camp.forge_problem(["t0", "t1"]), " | ", camp.forge_problem(["t0", "t1", "t3"]), " | ", camp.forge_problem(["t0", "t0", "t1"]), " | ", camp.forge(0, ["t0", "t3", "t1"]))
	var item = camp.forge(0, ["t0", "t1", "t2"])
	print("  neu ", item["name"], " stufe ", item["tier"], " ", Market.trait_lines(item).map(func(t): return t[0]), " bestand ", p.items.keys(), " bauplan ", p.stack)
	# alle neuen Aufträge haben Beschreibung und Platz auf dem Brett
	for id in ["s_net", "s_rescue", "s_salvage"]: print("  ", Campaign.describe(camp.find(id)))
	var kinds := {}
	for w in range(5, 60):
		camp.week = w; camp._plan_week()
	for c in camp.contracts: kinds[c["type"]] = kinds.get(c["type"], 0) + 1
	print("  arten ", kinds)

func pred(s) -> float:
	s.predict(); return s.closest_dist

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

func item(uid: String, base: String, traits: Array) -> void:
	Market.register({"uid": uid, "base": base, "tier": 1, "traits": traits, "name": uid})

func t_teile() -> void:
	# Seitentanks: geflogenes Δv im Vakuum gegen die Anzeige der Werkstatt
	var st := ["sonde", "satellit", "tank_m", "wespe", "seitentank"]
	var s = Ship.new(st, {}); s.next_stage(); s.grounded = false; s.y = 5.0e7; s.vx = 0.0
	var want: float = Parts.stage_stats(st, {})[0]["dv"]
	print("SEITENTANK anzeige %d ship %d" % [want, s.delta_v()])
	var sum := 0.0
	while s.delta_v() > 0.5 and s.t < 2000: s.throttle = 1.0; sum += s._burn(D) * D; s.t += D
	print("  geflogen ", int(sum), " ereignisse ", s.events, " teile ", s.parts_aboard())
	# Zickig und Nachbrenner
	item("z", "funke", [{"id": "cranky", "value": 1.0}, {"id": "after", "value": 1.0}, {"id": "luck", "value": 0.2}])
	s = Ship.new(["kapsel", "tank_s", "z"], {}); s.next_stage(); s._step(D)
	print("ZICKIG streikt ", s.stalled, " schub ", s.thrust_now); s.next_stage(); s._step(D); print("  danach ", s.stalled, " schub ", s.thrust_now)
	print("  nachbrenner ", s.fire_afterburner(), " "); s._step(D); print("  schub ", s.thrust_now, " nochmal ", s.fire_afterburner(), " glueck ", s.luck())
	# Sonde
	var had: int = camp.team.money; camp.complete(0, "s_weather", 0.0, 0.5); print("GLUECK s_weather %d * 1.5 = %d" % [camp.find("s_weather")["money"], camp.team.money - had])

func t_tour() -> void:
	for stack in [["kapsel", "schirm", "tank_m", "funke"], ["kapsel", "schirm", "tank_m", "tank_s", "merkur"], ["sonde", "schirm", "tank_m", "funke"]]:
		camp.contracts.append(camp._open({"id": "t%d" % stack.size() + stack[0], "type": "tour", "name": "Tour", "alt": 8000.0, "ret": true, "money": 300, "wissen": 2, "req": []}))
		var a = make(stack, {}); var s = a[0]; s.next_stage()
		while s.delta_v() > 1.0: burn(s, s.up_angle())
		off(s); var up_g: float = s.max_g; s.finish()
		while s.outcome == "": s.update(D)
		print("TOUR ", stack[-1], " ", stack[0], " ", s.outcome, " g beim Start %.1f gesamt %.1f komfort %.2f gemeldet %s" % [up_g, s.max_g, Mission.comfort(s), a[1].done])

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

func t_duesen() -> void:
	anflug(3500.0, 2500.0, 15.0, -10.0)
	anflug(4500.0, -1500.0, -10.0, 12.0)
	anflug(-500.0, -4500.0, 12.0, 6.0)
	anflug(-4000.0, 2500.0, 8.0, 10.0)

func anflug(ox: float, oy: float, ovx: float, ovy: float) -> void:
	camp.find("s_station")["done"] = 0
	var a = make(["kapsel", "duesen", "fracht", "tank_m", "wespe", "trenner", "tank_l", "merkur"], COMP); var s = a[0]
	s.next_stage(); s.grounded = false; s.target = "station"; s.t = 100.0; s.next_stage(); s.throttle = 0.0
	var st = Ship.target_state("station", s.t); s.x = st[0] + ox; s.y = st[1] + oy; s.vx = st[2] + ovx; s.vy = st[3] + ovy; s.sas = 5
	var g := 0
	while not s.flags.has("dock_station") and g < 60 * 1500: s._step(D); g += 1
	var gas := 0.0
	for q in s.segs: gas += q["gas"]
	print("DUESEN angedockt ", s.flags.has("dock_station"), " nach ", g / 60, " s, gas uebrig %.3f von 0.12, gemeldet %s" % [gas, a[1].done])

## Kalender, Besprechung, Wochenende, Markt und Labor nach den Regeln für ein Team.
func t_regeln() -> void:
	var c = Campaign.new(11); c.decide()
	# Besprechung: höchstens vier, jede Änderung hebt die Zustimmung auf
	var ids: Array = c.weekly().map(func(k): return k["id"])
	check(ids.size() == 5 and c.plan["stage"] == "planung", "Woche 1 hat keine fünf Vorschläge")
	check(c.complete(0, ids[0], 0.0) == [], "Nicht angenommener Auftrag zählt")
	check(not c.agree(0), "Einer allein entscheidet"); c.toggle(1, ids[0]); check(c.plan["ready"] == [false, false], "Änderung hebt die Zustimmung nicht auf")
	for id in ids.slice(1): c.toggle(0, id)
	check(c.taken().size() == 4 and not c.find(ids[4])["taken"], "Mehr als vier Aufträge angenommen")
	c.agree(0); check(c.agree(1) and c.plan["stage"] == "fertig" and not c.toggle(0, ids[0]), "Besprechung endet nicht")
	# Jeder kann jeden annehmen und erfüllen, aber nur einmal
	var had: int = c.team.money; var pay: Array = c.complete(1, ids[0], 0.0)
	check(pay[0] > 0 and c.team.money == had + pay[0] and c.find(ids[0])["by"] == 1, "Fremd angenommener Auftrag zahlt nicht")
	check(c.complete(0, ids[0], 0.0) == [], "Auftrag zahlt doppelt")
	c.complete(0, "s_space", 0.0); c.complete(0, "s_zero", 0.0); print("REGELN mit teil ", c.team.items.keys()); check(c.team.items.size() == 1, "Spezialteil fehlt")
	# Kalender: jeder Start, egal von wem, ein Tag. Sturm fällt aus.
	c.events = {2: "sturm", 4: "messe"}; var days: Array = [c.day()]
	for who in [0, 1, 1, 0]: c.launch(who, []); c.land(who, 300.0); days.append(c.day())
	check(days == [0, 1, 3, 4, 5], "Kalender läuft falsch: %s" % [days])
	check(c.starts_left(0) == 1 and c.starts_left(1) == 1 and not c.week_finished(), "Starts falsch gezählt")
	check(c.reward(c.find("s_high"), 4)[0] == int(c.find("s_high")["money"] * 1.5), "Messe zahlt nicht mehr")
	# Weltzeit: beginnt am Tag des Starts und läuft nie zurück
	check(c.time >= 4 * Campaign.DAY and c.time < 5 * Campaign.DAY, "Weltzeit %s" % c.time)
	# Fertig melden, zurücknehmen, gemeinsam enden. Ein laufender Flug hält die Woche auf.
	c.set_ready(0, true); check(c.is_waiting(0) and not c.week_finished(), "Einer beendet die Woche allein"); c.set_ready(0, false); check(c.starts_left(0) == 1, "Fertig lässt sich nicht zurücknehmen")
	c.set_ready(0, true); c.launch(1, []); check(not c.week_finished(), "Woche endet im Flug"); c.land(1, 90000.0); check(c.week_finished(), "Woche endet nicht")
	# Wochenende
	c.team.add_sat(0, 40000.0); had = c.team.money; var r: Dictionary = c.next_week(); print("  bericht ", r)
	check(c.team.money == had + r["total"] and r["lines"].size() == 2 and r["missed"].size() == 3 and r["done"].size() == 3 and c.week == 2 and c.used == [0, 0] and c.day() == 7, "Wochenwechsel falsch")
	# Markt: gemeinsamer Kauf, jedes Teil einmal
	c.team.money = 100000; had = c.team.money; check(c.buy_offer(0, 0) == "" and c.team.money == had - c.offers[0]["price"] and c.buy_offer(1, 0) != "", "Teil zweimal gekauft")
	c.team.money = 0; check(c.buy_offer(1, 1) == "Nicht genug Geld", "Kauf ohne Geld")
	# Labor: eine Forschung für beide, keine Minusbeträge
	var lab: Dictionary = Parts.RESEARCH.filter(func(q): return q["id"] == "schub")[0]; var cost: Array = c.price(lab)
	c.team.money = cost[0]; c.team.wissen = cost[1]; check(c.buy(0, lab) and not c.buy(1, lab) and c.team.money == 0 and c.progs[1].level("schub") == 1, "Labor bucht falsch")
	# Letzte Woche
	while c.week < Campaign.WEEKS: c.next_week()
	check(not c.over and c.weeks_left() == 0, "Zu früh vorbei"); c.next_week(); check(c.over and c.week == Campaign.WEEKS, "Nach zwölf Wochen geht es weiter")
	for w in [1, 4, 8, 12]:
		for o in Market.offers_for(w, 3): print("  W%d %s %s %d € %s" % [w, Market.TIERS[o["item"]["tier"]], o["item"]["name"], o["price"], Market.trait_lines(o["item"]).map(func(l): return l[0])])
	verdict("REGELN")

## Beide handeln im selben Augenblick: derselbe Auftrag, dasselbe Spezialteil, Schmieden und Forschen während des Fluges.
func t_gleichzeitig() -> void:
	var c := camp
	for id in ["s_back", "s_space", "s_orbit"]: c.find(id)["done"] = 0
	c._give_item(0, {"uid": "g1", "base": "tank_s", "tier": 1, "name": "Tank G", "traits": [{"id": "fuel", "value": 1.2}]})
	for k in 2: c._give_item(0, {"uid": "g%d" % (k + 2), "base": "tank_m", "tier": 1, "name": "g", "traits": [], "x": 0})
	for p in 2: c.progs[p].stack = ["kapsel", "schirm", "tank_m", "g1", "merkur"]
	check(c.launch_problem(0) == "" and c.launch_problem(1) == "", "Beide dürfen das Teil einplanen: %s" % c.launch_problem(0))
	c.launch(0, ["g1"]); check("fliegt gerade mit Spieler 1" in c.launch_problem(1), "Dasselbe Teil fliegt zweimal: " + c.launch_problem(1))
	check(c.forge_problem(["g1", "g2", "g3"]) != "", "Fliegendes Teil lässt sich schmieden")
	# zwei Flüge im Gleichschritt, beide erreichen dieselben Ziele im selben Schritt
	c.launch(1, []); var money: int = c.team.money; var fly: Array = []
	for p in 2:
		var s = Ship.new(["kapsel", "schirm", "tank_m", "tank_s", "merkur"], c.team.levels.duplicate()); var m = Mission.new(c, p)
		s.on_step = func(dt: float) -> void: m.step(s, dt)
		s.next_stage(); fly.append([s, m])
	c.team.levels["schub"] = 5; check(fly[1][0].levels.get("schub", 0) == 0, "Forschung ändert eine fliegende Rakete")
	while fly[0][0].delta_v() > 1.0:
		for f in fly: burn(f[0], f[0].up_angle())
	for f in fly: off(f[0]); f[0].finish()
	while fly[0][0].outcome == "" or fly[1][0].outcome == "":
		for f in fly: if f[0].outcome == "": f[0].update(D)
	var both: Array = fly[0][1].done + fly[1][1].done; var paid := 0
	for f in fly: for id in f[1].pays: paid += f[1].pays[id][0]
	for id in both: check(both.count(id) == 1, "%s zählt doppelt" % id)
	check("s_back" in both and "s_space" in both, "Ziele nicht erreicht: %s %s" % [both, fly[0][0].outcome])
	check(c.team.money - money == paid, "Konto %d, gemeldet %d" % [c.team.money - money, paid])
	# Landung in umgekehrter Reihenfolge: Weltzeit nimmt die spätere, das Teil ist wieder frei
	var start: float = c.time; c.land(1, 5000.0); c.land(0, 200.0); check(c.time == start + 5000.0, "Weltzeit läuft falsch weiter"); check(c.item_aloft("g1") < 0, "Teil bleibt gesperrt")
	c.lose_item("g1"); check(c.progs[0].stack == ["kapsel", "schirm", "tank_m", "tank_s", "merkur"] and c.progs[1].stack == c.progs[0].stack, "Verlorenes Teil bleibt im Bauplan des anderen")
	print("GLEICHZEITIG erfüllt ", fly[0][1].done, " / ", fly[1][1].done)
	verdict("GLEICHZEITIG")

## Eine Welt: Flüge beginnen zur Weltzeit, Satelliten bleiben an ihrem Ort, den Gestrandeten gibt es nur einmal.
func t_welt() -> void:
	var c = Campaign.new(4); c.decide()
	c.launch(0, []); check(c.aloft[0]["start"] == 0.0, "Erster Flug beginnt nicht bei null"); c.land(0, 7000.0)
	c.launch(1, []); var start: float = c.aloft[1]["start"]; check(start == 7000.0, "Zweiter Flug beginnt nicht zur Weltzeit: %s" % start)
	# Ein Schiff, das später startet, sieht Mond und Station weitergewandert, und die Vorhersage trifft den Mond dort
	var s = Ship.new(["kapsel", "luna"], {}); s.epoch = start; s.t = 50.0
	var st: Array = Ship.target_state("station", 7050.0); s.x = st[0] + 300.0; s.y = st[1]; s.vx = st[2]; s.vy = st[3]
	var rel: Array = s.target_relative("station"); check(rel[4] < 301.0 and rel[5] < 0.01, "Station steht nicht an ihrem Weltort: %s" % [rel])
	var m: Array = Ship.moon_state(7050.0); s.grounded = false; s.x = m[0] * 0.8; s.y = m[1] * 0.8; s.vx = m[0] * 0.001; s.vy = m[1] * 0.001; s.predict()
	check(not s.encounter.is_empty() and absf(angle_difference(atan2(s.encounter[1], s.encounter[0]), atan2(m[1], m[0]))) < 0.1, "Vorhersage kennt die Weltzeit nicht: %s" % [s.encounter])
	# Satellit: ausgesetzt, wo das Schiff ist, und eine Weltstunde später dort, wo ihn die Bahn hinträgt
	s = Ship.new(["kapsel", "satellit", "luna"], {}); s.epoch = start; s.t = 100.0; s.grounded = false; st = Ship.circle_state(0, 150000.0, 0.7, s.now())
	s.x = st[0]; s.y = st[1]; s.vx = st[2]; s.vy = st[3]; var mi = Mission.new(c, 1); mi.release_satellite(s)
	var o: Array = c.team.sat_orbits[0]; var at: Array = Ship.circle_state(0, Ship.RADIUS[0] + o[1], o[3], s.now())
	check(Vector2(at[0] - s.x, at[1] - s.y).length() < 50.0 and o[4] == 1, "Satellit steht woanders: %s" % [o])
	at = Ship.circle_state(0, Ship.RADIUS[0] + o[1], o[3], s.now() + 3600.0); st = Ship.circle_state(0, 150000.0, 0.7, s.now() + 3600.0)
	check(Vector2(at[0] - st[0], at[1] - st[1]).length() < 200.0, "Satellit läuft von seiner Bahn weg")
	c.land(1, 900.0); var e = Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	check(e.team.sat_orbits.size() == 1 and absf(e.team.sat_orbits[0][3] - o[3]) < 1e-6 and e.time == c.time, "Welt übersteht das Speichern nicht: %s %s" % [e.team.sat_orbits, e.time])
	# Stände aus Etappe 1 kennen je Satellit nur Körper, Höhe und Ertrag
	var old = JSON.parse_string(JSON.stringify(c.to_dict())); old["team"]["sat_orbits"] = [[0, 41000.0, 1.0], [1, 9000.0, 1.0]]; e = Campaign.new(1); e.from_dict(old)
	check(e.team.sat_orbits.size() == 2 and e.team.sat_orbits.all(func(q): return q.size() == 5 and q[4] == 0) and e.team.weekly_sat_income() > 0, "Alter Stand lädt falsch: %s" % [e.team.sat_orbits])
	# Beide erreichen den Gestrandeten im selben Schritt: einer bekommt ihn, der andere nicht, und nach einem Absturz ist er wieder da
	for id in ["s_space", "s_orbit", "s_station"]: c.find(id)["done"] = 1
	c.used = [0, 0] as Array[int]; c.launch(0, []); c.launch(1, []); var ships: Array = []
	for p in 2:
		s = Ship.new(["kapsel_l", "luna"], {}); s.targets.append("notruf"); s.epoch = c.aloft[p]["start"]; s.grounded = false
		s.claim = func(what: String) -> bool: return c.claim(p, what)
		st = Ship.target_state("notruf", s.now()); s.x = st[0] + 100.0; s.y = st[1]; s.vx = st[2]; s.vy = st[3]; ships.append(s)
	for one in ships: one._step(D)
	check(ships[0].passengers == 1 and ships[1].passengers == 0 and "taken_notruf" in ships[1].events and c.claimed_by("notruf") == 0, "Der Gestrandete ist doppelt an Bord: %s" % [ships.map(func(x): return x.passengers)])
	c.land(0, 500.0); check(c.claimed_by("notruf") < 0 and c.claim(1, "notruf"), "Nach einem Absturz bleibt der Gestrandete gesperrt")
	ships[1]._step(D); check(ships[1].passengers == 1 and ships[1].events.count("taken_notruf") == 1, "Wer wartet, kann den wieder freien Gestrandeten nicht aufnehmen")
	c.release(1, "notruf"); c.find("s_rescue")["done"] = 1; for k in c.contracts: if k["type"] == "rescue": k["done"] = 1
	check(not c.claim(1, "notruf"), "Ein geretteter Mensch lässt sich noch einmal retten")
	verdict("WELT")

## Speichern und Laden mitten in der Runde, auch mit einem laufenden Flug.
func t_speichern() -> void:
	var c = Campaign.new(9); c.decide(); c.toggle(0, c.weekly()[1]["id"]); c.agree(0); c.agree(1); c.launch(0, []); c.land(0, 4000.0); c.next_week()
	c.team.money = 5000; c.buy_offer(1, 0); c.toggle(1, c.weekly()[2]["id"]); c.complete(1, "s_back", 7.0); c.agree(0)
	var uid: String = c.offers[0]["item"]["uid"]; c.progs[1].stack = ["kapsel", uid, "tank_s", "funke"]; c.progs[0].pins = ["s_orbit"]
	c.team.add_sat(0, 41000.0); c.set_ready(1, true)
	var text := JSON.stringify(c.to_dict()); Parts.special.clear()
	var e = Campaign.new(1); e.from_dict(JSON.parse_string(text)); var plain = JSON.parse_string(text)
	check(JSON.stringify(JSON.parse_string(JSON.stringify(e.to_dict()))) == JSON.stringify(plain), "Nach dem Laden ist etwas anders")
	check(e.progs[1].stack == c.progs[1].stack and Parts.part(uid).has("name") and e.time == c.time and e.day() == c.day() and e.plan == c.plan and e.find("s_back")["by"] == 1, "Geladener Stand passt nicht")
	check(e.progs[0].team == e.progs[1].team, "Nach dem Laden gibt es zwei Konten")
	c.set_ready(1, false); c.launch(1, [uid]); e = Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	check(e.used == [0, 0] and e.aloft == [{}, {}] and e.starts_left(1) == 3, "Laufender Flug kostet nach dem Laden den Start: %s" % [e.used])
	verdict("SPEICHERN")

## Die Rakete, mit der jede Runde beginnt, kommt mit den Teilen vom Start in den Orbit.
func t_startrakete() -> void:
	camp = Campaign.new(5)
	for te in [9000.0, 13000.0, 17000.0]:
		var a = make(camp.progs[0].stack, camp.team.levels.duplicate()); var s = a[0]; var dv: float = s.delta_v()
		var ok := orbit(s, 26000.0, te)
		print("STARTRAKETE neigung %d: dv %d, orbit %s ap/pe %s rest %d, gemeldet %s, problem '%s'" % [te, dv, ok, s.orbit(), s.delta_v(), a[1].done, camp.launch_problem(0)])
		if ok: failed += 1
	check(failed > 0 and camp.launch_problem(0) == "", "Die Startrakete erreicht keinen Orbit"); verdict("STARTRAKETE")

## Fliegt nur nach den Ansagen des Bordcomputers. Aufruf: lotse <station|wrack|mond>
func t_lotse() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[1] if args.size() > 1 else "station"
	var a = make(["kapsel", "fracht", "tank_m", "luna", "trenner", "tank_l", "merkur"] if id != "mond" else ["kapsel", "messgeraet", "tank_m", "luna", "trenner", "tank_l", "merkur"], {"computer": 3}); var s = a[0]
	s.target = id
	print("LOTSE ", id, " orbit ", orbit(s), " ansage ", s.nav_plan(), " skip ", skip(s, "Startfenster"), " lage ", Ship.SAS_NAMES[s.sas])
	var g := 0
	while not s.nav_burn and g < 60 * 200: frame(s, g); g += 1
	print("  zuendung nach ", g / 60, " s: ", s.nav_plan())
	while s.nav_burn and s.delta_v() > 0.0:
		s.throttle = 1.0 if absf(s.transfer_dv()) > 15.0 else 0.2
		frame(s, g); g += 1
		if Parts.seg_fuel(s.bottom()) <= 0.0 and s.segs.size() > 1: s.next_stage()
	s.throttle = 0.0; s.update(D); s.predict()
	if id == "mond":
		print("  begegnung ", not s.encounter.is_empty(), " mond-pe ", int(s.path_moon_pe), " skip ", skip(s, "Mondbereich"), " ansage ", s.nav_plan()); return
	print("  annaeherung ", int(s.closest_dist), " m mit ", int(s.closest_speed), " m/s, skip ", skip(s, "Ann"), " lage ", Ship.SAS_NAMES[s.sas])
	s.sas = 6; g = 0; var said: Array = []
	while not s.flags.has("dock_" + id) and g < 60 * 900 and s.delta_v() > 0.0:
		var p: Array = s.dock_phase()
		var word: String = p[0] if not p.is_empty() else "nichts"
		if said.is_empty() or said[-1] != word: said.append(word)
		var rel = s.target_relative(id)
		var want := atan2(rel[1], rel[0]) if word == "hin" else atan2(-rel[3], -rel[2])
		var ready: bool = absf(angle_difference(s.ang, want)) < 0.3
		s.throttle = (1.0 if word == "bremsen" else 0.3) if word in ["bremsen", "hin"] and ready else 0.0
		frame(s, g); g += 1
	var e = s.target_relative(id)
	print("  angedockt ", s.flags.has("dock_" + id), " nach ", g / 60, " s, dist ", int(e[4]), " v ", int(e[5]), " dv ", int(s.delta_v()), " ansagen ", said.slice(0, 14), " gemeldet ", a[1].done)

# --- Station und Besatzung ------------------------------------------------------------------

const Station = preload("res://scripts/station.gd")
const Crew = preload("res://scripts/crew.gd")
const Docking = preload("res://scripts/docking.gd")

## Eine fertige Station aus [Art, Spalte, Zeile] neben dem Kern.
func built(list: Array, project := "") -> Station:
	var st := Station.new()
	if project != "": st.project = {"kind": project, "lead": 0, "week": 1}
	for l in list:
		var uid := st.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Modul lässt sich nicht setzen: %s, %s" % [l, st.place_problem("", Vector2i(l[1], l[2]))])
		if uid != "": st.find(uid)["state"] = "gebaut"
	return st

## Strom, Nachbarn, Gleichgewicht und die Projektziele.
func t_grundriss() -> void:
	var st := built([]); var m := st.measure(st.built())
	check([m["strom"], m["bedarf"], m["platz"], m["docks"], m["spin"]] == [2, 0, 2, 1, 0.0], "Der Kern allein: %s" % m)
	st = built([["solar", 4, 2]]); check(st.measure(st.built())["strom"] == 6, "Freies Solar liefert keine 4")
	st = built([["solar", 4, 2], ["dock", 5, 2], ["dock", 4, 1], ["wohnen", 4, 3]]); check(st.measure(st.built())["strom"] == 2, "Zugebautes Solar liefert Strom")
	st = built([["labor", 3, 1], ["labor", 3, 0]]); m = st.measure(st.built()); check(m["dark"] == ["m2"] and m["wissen"] == 12, "Ohne Strom arbeitet das Labor: %s" % m)
	st = built([["solar", 2, 2], ["labor", 3, 1], ["dock", 4, 1]]); check(st.measure(st.built())["wissen"] == 9, "Lärm stört das Labor nicht")
	st = built([["solar", 2, 2], ["werk", 3, 1], ["tank", 4, 1]]); check(st.measure(st.built())["geld"] == 225, "Tank hilft dem Werk nicht: %s" % st.measure(st.built())["geld"])
	st = built([["wohnen", 3, 1], ["garten", 4, 1]]); check(st.measure(st.built())["platz"] == 5, "Garten hilft Wohnen nicht")
	st = built([["wohnen", 3, 1], ["dock", 4, 1]]); check(st.measure(st.built())["platz"] == 3, "Lärm stört Wohnen nicht")
	st = built([["solar", 2, 2], ["solar", 4, 2]]); check(st.spin() == 0.0, "Ausgewogen und dreht sich")
	st = built([["dock", 4, 2], ["werk", 5, 2], ["tank", 6, 2]]); check(st.spin() < -0.3, "Schief und dreht sich nicht: %s" % st.spin())
	# Anbauen, versetzen, wegnehmen
	st = built([["dock", 4, 2], ["werk", 5, 2]]); check(st.place_problem("m1", Vector2i(3, 1)) != "" and st.place_problem("", Vector2i(0, 0)) != "" and st.place_problem("kern", Vector2i(3, 1)) != "", "Station lässt sich zerreißen")
	check(st.place_problem("m2", Vector2i(3, 1)) == "" and st.remove_problem("m2") != "", "Versetzen oder Wegnehmen falsch")
	check(st.approaches("m2") == [0] and st.approaches("m1") == [], "Anflugseiten falsch: %s" % [st.approaches("m2")])
	var plan := st.add("solar", Vector2i(2, 2)); check(st.approach(plan) == 2, "Links angebaut heißt von links kommen: %s" % st.approach(plan))
	check(st.add("sternwarte", Vector2i(3, 1)) == "", "Sternwarte ohne Projekt")
	# Jedes Projekt ist mit sechs bis acht Modulen zu schaffen
	var plans := {
		"forschung": [["solar", 3, 3], ["labor", 2, 2], ["sternwarte", 3, 1], ["dock", 4, 3], ["wohnen", 2, 1], ["solar", 1, 2], ["labor", 4, 1]],
		"industrie": [["solar", 2, 2], ["dock", 4, 2], ["tank", 5, 2], ["werk", 5, 1], ["raffinerie", 3, 1], ["dock", 3, 3], ["solar", 2, 3]],
		"menschen": [["solar", 3, 3], ["wohnen", 2, 2], ["garten", 2, 1], ["wohnen", 3, 1], ["kuppel", 4, 2], ["dock", 5, 2]]}
	for kind in plans:
		st = built(plans[kind], kind); check(st.complete(), "%s nicht zu schaffen: %s" % [kind, st.checklist(st.built())])
		st.modules.pop_back(); check(not st.complete(), "%s ist zu früh fertig" % kind)
		print("  ", kind, " mit ", plans[kind].size(), " Modulen, dreht ", snappedf(built(plans[kind], kind).spin(), 0.01), " Grad/s")
	verdict("GRUNDRISS")

## Stärken, Macken, Ausfälle und Verbesserungen aller acht.
func t_besatzung() -> void:
	var st := built([["solar", 2, 2], ["labor", 3, 1], ["labor", 4, 1], ["werk", 3, 3], ["wohnen", 4, 2], ["solar", 2, 3], ["wohnen", 5, 2]])
	var c := Crew.new(); for id in Crew.PEOPLE: c.join(id)
	var gain := func(jobs: Dictionary) -> Array:
		for id in c.members: c.jobs[id] = jobs.get(id, "")
		var m := st.measure(st.built(), c.staff(1), c); return [m["wissen"], m["geld"]]
	var none: Array = gain.call({}); var base: Array = gain.call({"kaya": "m2"})
	check(none[0] < base[0], "Allein bringt das Labor genauso viel: %s %s" % [none, base])
	check(gain.call({"sanna": "m2"})[0] > base[0], "Sanna hilft nicht"); check(gain.call({"sanna": "m2", "kaya": "m3"})[0] < gain.call({"sanna": "m2"})[0] + 7, "Sanna stört Gesellschaft nicht")
	check(gain.call({"juno": "m2"})[0] < base[0] and gain.call({"bo": "m2"})[0] < base[0], "Juno oder Bo ohne Macke")
	for on in [false, true]:
		Parts.moon = on      # Kaya und Ines helfen auf der Station, bis es die Mondbasis gibt
		check((gain.call({"kaya": "m4"})[1] > gain.call({"rosa": "m4"})[1]) != on, "Kaya im Werk, Mondbasis %s" % on)
		check((gain.call({"rosa": "m4", "ines": "m2"})[1] > gain.call({"rosa": "m4"})[1]) != on, "Ines, Mondbasis %s" % on)
	Parts.moon = false; check("Werk" in Crew.about("kaya", "good") and "Mond" not in Crew.about("ines", "good"), "Texte nennen den Mond zu früh")
	check(gain.call({"kaya": "m2", "theo": "m3"})[0] > gain.call({"kaya": "m2", "rosa": "m3"})[0], "Theo hilft nicht")
	check(gain.call({"kaya": "m2", "emeka": "m4"})[0] <= base[0] and st.room_of(st.built(), {"m4": "emeka"}, "emeka") == "m5", "Emeka schläft nicht")
	check(c.away("kaya", 3) != "" and c.away("kaya", 4) == "", "Kaya nimmt nicht jede dritte Woche frei")
	check(c.assign("rosa", "flug0", st) != "" and c.assign("juno", "flug0", st) == "" and c.pilot(0, 1) == "juno", "Einteilung falsch")
	check(c.assign("theo", "flug0", st) == "" and c.jobs["juno"] == "" and c.assign("theo", "m5", st) != "", "Ablösung falsch")
	# Platz: 2 im Kern, je 2 im Wohnen
	for id in c.members: c.jobs[id] = ""
	# Absturz, Theo und Rosa
	c.after_flight("juno", true, 3.0, 5); check(c.away("juno", 5) != "" and c.away("juno", 6) != "" and c.away("juno", 7) == "", "Verletzte fallen nicht eine Woche aus")
	c.after_flight("theo", false, 5.0, 5); check(c.away("theo", 6) != "", "Theo verträgt harte Starts")
	c.jobs["rosa"] = "m2"; c.after_flight("emeka", true, 3.0, 5); check(c.away("emeka", 5) == "", "Rosa hilft nicht"); c.week_end(5); check(c.away("juno", 6) == "", "Rosa heilt am Wochenende nicht")
	# Wer geflogen ist, zählt erst nächste Woche im Modul
	c.flown["bo"] = 5; c.jobs["bo"] = "m4"; check(not "bo" in c.staff(5).values() and "bo" in c.staff(6).values(), "Doppelt eingeteilt")
	for k in 3: c.after_flight("bo", false, 1.0, 6)
	check(c.waiting("bo") == "flug" and not c.choose("bo", "routine") and c.choose("bo", "ruhig") and c.waiting("bo") == "" and c.soft("bo") == 2.0, "Verbesserung falsch")
	check(c.soft("juno") == 3.0 and c.thrift("emeka") > 0.05 and c.thrift("") == 0.0, "Flugstärken falsch")
	var e := Crew.new(); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(JSON.stringify(e.to_dict()) == JSON.stringify(c.to_dict()), "Besatzung übersteht das Speichern nicht")
	# im Flug: Juno landet härter, Emeka holt mehr Δv heraus
	for k in [["", "crash"], ["juno", "recovered"]]:
		var s = Ship.new(["kapsel", "tank_s", "funke"], {}); s.soft = c.soft(k[0]); s.grounded = false; s.max_alt = 100.0; s.y = 100000.5; s.vy = -8.0
		while s.outcome == "": s._step(D)
		check(s.outcome == k[1], "Landung mit 8 m/s und %s: %s" % [k[0], s.outcome])
	check(Ship.new(["kapsel", "tank_s", "funke"], {"sparsam": 0.06}).delta_v() > Ship.new(["kapsel", "tank_s", "funke"], {}).delta_v() * 1.05, "Emeka spart nichts")
	verdict("BESATZUNG")

## Projektwahl, Bau, Gleichzeitiges, Frachtlinie, Abschluss und Speichern über mehrere Wochen.
func t_projekt() -> void:
	var c := Campaign.new(21); check(c.plan["stage"] == "leute" and not c.hire(1, "bo"), "Spieler 2 darf vordrängeln")
	for k in [[0, "juno"], [1, "bo"], [0, "sanna"], [1, "ines"]]: check(c.hire(k[0], k[1]), "Auswahl klappt nicht")
	check(c.plan["stage"] == "planung" and c.team.crew.pilot(0, 1) == "juno" and c.team.crew.pilot(1, 1) == "bo", "Nach der Auswahl: %s" % c.plan)
	c.agree(0); c.agree(1); c.complete(0, "s_space", 0.0); c.complete(0, "s_orbit", 0.0); c.next_week()
	check(c.plan["stage"] == "projekt" and not c.vote(0, "industrie") and c.vote(1, "forschung") and c.team.station.project["kind"] == "industrie", "Leitung entscheidet nicht: %s" % c.team.station.project)
	var st := c.team.station; c.agree(0); c.agree(1)
	check(c.add_module(0, "dock", Vector2i(4, 2)) == "" and c.add_module(1, "dock", Vector2i(4, 2)) != "" and c.add_module(1, "solar", Vector2i(2, 2)) == "", "Beide setzen aufs selbe Feld")
	check(c.build_problem("m1") != "", "Bauen ohne Forschung"); c.team.levels["fracht"] = 1; c.team.money = 5000; c.team.goods["bauteile"] = Campaign.DELIVERY
	check(c.build_module(0, "m1") == "" and c.team.money == 5000 - 125 and c.build_module(1, "m1") != "" and c.build_module(1, "m2") == "" and c.team.money == 5000 - 125 - 200, "Bauen kostet falsch: %d" % c.team.money)
	c.progs[0].stack = ["kapsel", "m1", "tank_m", "merkur"]; c.progs[1].stack = ["kapsel", "m1", "tank_m", "merkur"]; c.team.levels["rampe"] = 3
	c.launch(0, ["m1"]); check("fliegt gerade" in c.launch_problem(1), "Ein Modul fliegt zweimal"); check(c.remove_module(1, "m1") != "" and c.move_module(1, "m1", Vector2i(3, 1)) != "", "Fliegendes Modul lässt sich versetzen")
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(e.team.station.is_ready("m1") and e.progs[0].stack == c.progs[0].stack and e.team.station.project["lead"] == 0 and e.starts_left(0) == 3, "Mitten im Flug gespeichert")
	Parts.special.clear(); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(Parts.part("m1")["mass"] == 0.5, "Modul fehlt nach dem Laden im Katalog")
	c.launch(1, ["m2"]); c.dock_module(0, "m1"); c.dock_module(1, "m2"); c.land(0, 900.0); c.land(1, 950.0)
	check(st.built().size() == 3 and st.manual == 2 and c.progs[1].stack == ["kapsel", "tank_m", "merkur"] and c.line_problem() == "", "Gleichzeitig angedockt: %s" % [st.modules])
	# Absturz: das Modul kommt zum halben Preis wieder
	c.add_module(0, "tank", Vector2i(5, 2)); c.build_module(0, "m3"); c.lose_module("m3"); check(st.find("m3")["state"] == "plan" and st.price("m3") == 150, "Verlorenes Modul falsch")
	# Frachtlinie bringt je Woche eins, solange Geld da ist
	c.set_lines(0, 1); var money: int = c.team.money; var r := c.next_week(); check(st.find("m3")["state"] == "gebaut" and r["lines"].any(func(l): return l[1] == -400), "Frachtlinie: %s" % [r["lines"]])
	check(c.team.money == money + r["total"] and r["lines"].any(func(l): return l[0].begins_with("Ines") and l[1] < 0), "Wochensumme falsch"); c.agree(0); c.agree(1)
	for l in [["werk", 5, 1], ["raffinerie", 3, 1], ["dock", 3, 3]]: check(c.add_module(1, l[0], Vector2i(l[1], l[2])) == "", "Setzen: %s" % [l])
	for uid in ["m4", "m5", "m6"]: st.find(uid)["state"] = "gebaut"
	check(not st.complete(), "Ohne Strom fertig"); c.add_module(1, "solar", Vector2i(2, 3)); money = c.team.money; c.dock_module(1, "m7")
	check(st.finished.size() == 1 and c.team.money == money + 2500 and st.project.is_empty(), "Projekt nicht fertig: %s" % [st.checklist(st.built())])
	# Schalter der Mondbasis: aus folgt das nächste Stationsprojekt, an folgt der Mond
	var twin := Campaign.new(1); twin.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); Parts.moon = true; twin.next_week()
	check(twin.plan["stage"] == "basis" and twin.lead() == 1, "Mit Schalter kommt nicht der Mond: %s" % twin.plan); Parts.moon = false; c.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); st = c.team.station
	c.next_week(); check(c.plan["stage"] == "projekt" and c.lead() == 1, "Kein neues Projekt mit neuer Leitung: %s" % c.plan); c.decide("menschen")
	# Rettung und Abschluss Menschen holen Leute dazu
	for id in ["s_space", "s_orbit", "s_station"]: c.find(id)["done"] = 1
	var n: int = c.team.crew.members.size(); c.complete(0, "s_rescue", 0.0); check(c.team.crew.members.size() == n + 1, "Gerettete bleiben nicht")
	c.team.crew.hires = 1; c.agree(0); c.agree(1); c.next_week(); check(c.plan["stage"] == "leute" and c.plan["turns"].size() == 1 and c.hire(c.plan["turns"][0], c.team.crew.leftover()[0]) and c.team.crew.hires == 0, "Neuzugang klappt nicht: %s" % c.plan)
	verdict("PROJEKT")

## Lenkt ein Schiff beim Andocken nur mit den drei Eingaben, die auch Spieler haben. Gibt true zurück, wenn es noch läuft.
func pilot_dock(s) -> bool:
	var d: Docking = s.docking
	if d == null or s.outcome != "": return false
	var r := d.reading(); var out := d.normal.rotated(d.turn); var here := Vector2(d.x, d.y)
	var half := d.length * 0.5; var goal := d.port_now() + out * (half + 0.3); var lined: bool = absf(r["off"]) < 0.7 and absf(r["tilt"]) < 6.0
	if not lined: goal = d.port_now() + out * (half + 9.0)
	var round_it := angle_difference(here.angle(), goal.angle())
	if absf(round_it) > 0.6: goal = Vector2.from_angle(here.angle() + signf(round_it) * 0.5) * 45.0
	var gap := goal - here; var limit := 0.7 if lined else clampf(gap.length() * 0.12, 0.5, 4.0)
	var frame_move := Vector2(-d.spin * here.y, d.spin * here.x)
	var want := gap.limit_length(1.0) * minf(limit, gap.length() * 0.35) + frame_move; var push := want - Vector2(d.vx, d.vy)
	var nose := Vector2.from_angle(d.ang); var right := nose.orthogonal()
	s.throttle_input = clampf(push.dot(nose) * 4.0, -1.0, 1.0); s.strafe = absf(r["tilt"]) < 3.0 and absf(d.om - d.spin) < 0.05
	s.turn_input = clampf(push.dot(right) * 4.0, -1.0, 1.0) if s.strafe else clampf(deg_to_rad(r["tilt"]) * 1.5 + (d.om - d.spin) * 2.5, -1.0, 1.0)
	return true

## Andocken von allen Seiten, ruhig und mit drehender Station. Daneben: zu schnell, zu schief und gerammt.
func t_andocken() -> void:
	var st := built([["dock", 4, 2], ["werk", 5, 2]]); var uid := st.add("solar", Vector2i(3, 1)); var times: Array = []
	for spin in [0.0, 0.5, -1.5]:
		for from in [0.0, 1.6, 3.1, -1.6]:
			var berth := st.berth(uid); berth["spin"] = spin; var s = Ship.new(["kapsel", "tank_m", "funke"], {}); s.grounded = false
			s.docking = Docking.new(berth, 6.0, from, 8.0, 0.3); var t := 0.0
			while pilot_dock(s) and not s.docking.docked and not s.docking.crashed and t < 400.0: s.docking.follow = true; s.docking.step(D, s.throttle_input, s.turn_input if s.strafe else 0.0, 0.0 if s.strafe else s.turn_input); t += D
			check(s.docking.docked, "Kein Andocken von %.1f bei %.1f Grad/s: %s" % [from, spin, s.docking.reading()]); times.append(int(t))
	print("  Sekunden bis zum Andocken: ", times)
	var b := st.berth(uid); b["spin"] = 0.0
	for k in [[0.6, 0.0, true], [2.2, 0.0, false], [0.6, 14.0, false]]:
		var d := Docking.new(b, 6.0, PI / 2, 5.0, 0.0); var at := d.port_now() + Vector2(0, d.length * 0.5 + 1.6); d.x = at.x; d.y = at.y; d.vx = 0.0; d.vy = -k[0]; d.ang = -PI / 2 + deg_to_rad(k[1])
		for i in 240: d.step(D, 0.0, 0.0, 0.0)
		check(d.docked == k[2] and not d.crashed, "Mit %.1f m/s und %d Grad: angedockt %s" % [k[0], k[1], d.docked])
	var d := Docking.new(b, 6.0, PI, 5.0, 0.0); d.vx = 9.0
	for i in 900: d.step(D, 0.0, 0.0, 0.0)
	check(d.crashed, "Rammen bleibt ohne Folgen")
	d = Docking.new(b, 6.0, 0.0, 5.0, 0.0); d.vx = 6.0
	for i in 60 * 30: d.step(D, 0.0, 0.0, 0.0)
	check("again" in d.events, "Wer wegtreibt, bekommt keinen neuen Anflug")
	# Der andere dockt daneben an: Die Station springt nicht, der Anflug kennt die neue Wand. Verbaut er den Weg, endet der Anflug.
	var c := Campaign.new(3); st = c.team.station; for l in [["dock", 4, 2], ["werk", 5, 2], ["solar", 6, 2], ["tank", 3, 1]]: st.add(l[0], Vector2i(l[1], l[2]))
	c.dock_module(0, "m1", 1000.0); var lie := st.angle_at(5000.0); c.dock_module(0, "m2", 5000.0); check(absf(angle_difference(lie, st.angle_at(5000.0))) < 0.001 and st.spin() != 0.0, "Station springt beim Andocken")
	var s = Ship.new(["kapsel", "tank_m", "funke"], {}); s.grounded = false; s.berth = st.berth; s.docking = Docking.new(st.berth("m4"), 6.0, 1.5, 5.0, 0.0); var old: int = s.docking.boxes.size()
	c.dock_module(1, "m3", 6000.0); for i in 30: s._step(D)
	check(s.docking.boxes.size() == old + 1 and absf(rad_to_deg(s.docking.spin) - st.spin()) < 0.001, "Anflug kennt die neue Station nicht")
	st.add("dock", Vector2i(2, 2)); st.add("dock", Vector2i(2, 1)); st.find("m5")["state"] = "gebaut"; st.find("m6")["state"] = "gebaut"; st.modules.append({"uid": "x", "type": "solar", "x": 3, "y": 0, "name": "", "color": 0, "state": "gebaut", "by": 0, "side": -1, "again": false})
	for i in 30: s._step(D)
	check(s.docking != null and s.docking.normal == Vector2(1, 0), "Neue Anflugseite kommt nicht an: %s" % [st.approaches("m4")])
	verdict("ANDOCKEN")

## Fliegt ein Schiff vom Boden an die Station heran, bis der Anflug von Hand beginnt.
func dock_flight(s) -> void:
	s.target = "station"; orbit(s, 27000.0, 13000.0); skip(s, "Startfenster")
	while s.delta_v() > 0 and s.orbit()[0] <= Ship.TARGETS["station"]["r"] - 92000.0:
		if s.orbit()[0] > Ship.TARGETS["station"]["r"] - 100500.0 and pred(s) < 1500.0: break
		burn(s, atan2(s.vy, s.vx))
	off(s); skip(s, "Ann"); s.sas = 4; var g := 0
	while s.docking == null and g < 60 * 400 and s.outcome == "":
		g += 1; var r = s.target_relative("station"); var closing: float = (r[0] * r[2] + r[1] * r[3]) / r[4]
		if r[4] > 2500.0 and closing < 10.0: s.sas = 5; s.throttle = 0.3
		elif r[4] < 6000.0 or closing <= 0: s.sas = 4; s.throttle = 1.0 if r[5] > 12.0 and r[4] < 200.0 + r[5] * r[5] / 4.0 + 1800.0 else 0.0
		else: s.throttle = 0.0
		s._step(D)

## Ein ganzer Lieferflug: Start, Transfer, Annäherung und Andocken von Hand, beide Spieler nebeneinander mit eigenem Modul.
func t_lieferung() -> void:
	var c := Campaign.new(33); c.decide(); c.find("s_space")["done"] = 1; c.find("s_orbit")["done"] = 1; c.next_week(); c.decide("industrie"); c.agree(0); c.agree(1)
	c.team.money = 9000; c.team.levels.merge({"fracht": 1, "rampe": 3, "tank_l": 1, "luna": 1, "computer": 3}, true)
	c.add_module(0, "dock", Vector2i(4, 2)); c.add_module(1, "solar", Vector2i(3, 1)); c.build_module(0, "m1"); c.build_module(1, "m2"); var ships: Array = []
	for p in 2:
		var stack := ["kapsel", "schirm", "m%d" % (p + 1), "tank_m", "luna", "trenner", "tank_l", "merkur"]; c.progs[p].stack = stack; check(c.launch_problem(p) == "", "Nicht startklar: %s" % c.launch_problem(p))
		c.launch(p, ["m%d" % (p + 1)]); var s = Ship.new(stack, c.team.levels.duplicate()); s.epoch = c.aloft[p]["start"]; s.berth = c.team.station.berth; var m := Mission.new(c, p); s.on_step = func(dt: float) -> void: m.step(s, dt)
		dock_flight(s); ships.append([s, m]); print("  Spieler ", p + 1, ": beim Andocken nach ", int(s.t), " s, dv ", int(s.delta_v()))
	for f in ships: check(f[0].docking != null, "Kein Andockanflug: %s" % [f[0].target_relative("station")])
	var g := 0.0
	while g < 400.0 and ships.any(func(f): return f[0].docking != null and f[0].outcome == ""):
		for p in 2:
			var s = ships[p][0]
			if pilot_dock(s):
				s.docking.follow = true; s.update(D)
				if s.docking == null and s.flags.has("dock_module"): c.dock_module(p, s.flags["dock_module"], s.now(), s.flags["dock_turn"])
		g += D
	for p in 2: check(ships[p][0].flags.get("dock_module", "") == "m%d" % (p + 1) and ships[p][0].outcome == "", "Spieler %d hat nicht angedockt" % (p + 1))
	for f in ships:
		for i in 60 * 20: f[0]._step(D)
		check(f[0].target_relative("station")[4] > 14.0 and f[0].outcome == "", "Schiff treibt nach dem Andocken in die Station: %.1f m" % f[0].target_relative("station")[4])
	check(c.team.station.built().size() == 3 and c.team.station.manual == 2, "Station: %s" % [c.team.station.modules]); c.land(0, ships[0][0].t); c.land(1, ships[1][0].t)
	print("  beide angedockt nach ", int(g), " s, Station dreht ", snappedf(c.team.station.spin(), 0.01)); verdict("LIEFERUNG")

# --- Etappe 4: Mondbasis -----------------------------------------------------------------------

const Base = preload("res://scripts/base.gd")

## Eine Runde mit fertiger Station, gegründeter Basis und stehendem Basislager.
func with_base(site: String, kind := "forschung", stands := true) -> Campaign:
	Parts.moon = true; var c := Campaign.new(21); c.decide()
	for id in ["s_space", "s_orbit", "s_station", "s_flyby", "s_probe", "moon"]: c.find(id)["done"] = 1
	c.team.station.finished.append(["forschung", 1]); c.team.levels["fracht"] = 1; c.team.money = 20000
	for r in Parts.RESEARCH: if r["id"] != "schub": c.team.levels[r["id"]] = maxi(1, c.team.levels.get(r["id"], 0))
	c.team.levels["computer"] = 3; c.team.levels["rampe"] = 3
	c.next_week(); c.decide(kind, site)
	if stands: c.team.base.find("l0")["state"] = "gebaut"
	c.agree(0); c.agree(1); camp = c
	return c

func moon_ship(c: Campaign, p: int, stack: Array, lv := {}) -> Array:
	c.progs[p].stack = stack; check(c.launch_problem(p) in ["", "Zu schwer für die Startrampe", "Zu wenig Schub zum Abheben"], "Kein Start: %s" % c.launch_problem(p))
	c.launch(p, c.progs[p].modules_aboard())
	var l := c.team.levels.duplicate(); l.merge(lv, true)
	var s = Ship.new(stack, l); s.epoch = c.aloft[p]["start"]; s.site = c.team.base.site; s.moon = c.moon_info; s.berth = c.team.station.berth
	var m := Mission.new(c, p); s.on_step = func(dt: float) -> void: m.step(s, dt)
	return [s, m]

## Setzt das Schiff auf eine Kreisbahn um den Mond, wie nach dem Einbremsen.
func moon_orbit(s, high := 12000.0, a := 0.0, way := -1.0) -> void:
	s.next_stage(); s.throttle = 0.0; s.grounded = false; s.body = 1; s.max_alt = 1.2e6
	var r := 25000.0 + high; var v := sqrt(Ship.MU[1] / r)
	s.x = r * cos(a); s.y = r * sin(a); s.vx = -sin(a) * v * way; s.vy = cos(a) * v * way

## Landet von Hand wie ein geübter Mensch: bremst am angesagten Punkt, fängt das Tempo ab und schwebt zum Platz.
func fly_down(s) -> bool:
	s.predict(); var guard := 0
	if OS.has_environment("SPUR"): print("    ereignisse ", s.event_list, " bremsen ", s.landing_burn(), " bahn ", s.orbit())
	if not s.skip_to_event(): return false
	while s.skip_left > 0.0 and guard < 4000: s.update(D); guard += 1
	while s.landing_burn().size() > 0 and s.landing_burn()[0] > 0.3 and guard < 90000: s.update(D); guard += 1
	var dv: float = s.landing_burn()[1] if not s.landing_burn().is_empty() else 0.0
	var v0: float = s.speed()
	while s.speed() > v0 - dv and s.delta_v() > 0.0: burn(s, atan2(-s.vy, -s.vx))
	off(s); s.predict()
	return hover(s)

## Schwebeflug: Wunschtempo zur Seite und nach unten, Schub und Neigung daraus.
func hover(s) -> bool:
	var n := 0
	while s.outcome == "" and not s.grounded and n < 60 * 900:
		if n % 1500 == 0 and OS.has_environment("SPUR"): print("    t%d d %.0f h %.0f v %.0f steig %.0f seite %.0f ang-up %.2f gas %.2f dv %d" % [n / 60, s.site_gap(), s.clearance(), s.speed(), s.vertical_speed(), sin(s.up_angle()) * s.vx - cos(s.up_angle()) * s.vy, angle_difference(s.up_angle(), s.ang), s.throttle, s.delta_v()])
		var up: float = s.up_angle(); var d: float = s.site_gap(); var high: float = s.clearance()
		var amax: float = s._full_accel()
		var right: float = sin(up) * s.vx - cos(up) * s.vy; var climb: float = s.vertical_speed()
		var stop: float = maxf(amax * 0.55, 0.6)
		var want_side := -signf(d) * minf(sqrt(2.0 * stop * 0.5 * maxf(absf(d) - 2.0, 0.0)), 110.0)
		if absf(d) < 12.0: want_side = -d * 0.25
		# Erst über dem Platz ganz hinunter
		var floor_at := 0.0 if absf(d) < 10.0 and absf(right) < 2.5 else minf(45.0 + absf(d) * 0.12, 4000.0)
		var drop: float = altitude_over(s) - floor_at
		var want_up := -minf(sqrt(2.0 * (amax - 1.62) * 0.35 * maxf(drop, 0.0)) + 1.2, 300.0) if drop > 0.0 else minf(-drop * 0.3, 8.0)
		if floor_at == 0.0 and high < 12.0: want_up = -1.5
		var ax := clampf((want_side - right) * 0.9, -amax, amax); var ay := clampf((want_up - climb) * 1.2 + 1.62, 0.0, amax)
		if high < 5.0: ax = 0.0
		var tilt := atan2(ax, maxf(ay, 0.4)); tilt = clampf(tilt, -1.35, 1.35)
		s.sas = 0; var err := angle_difference(s.ang, up - tilt)
		s.turn_input = clampf(-err * 2.5, -1.0, 1.0)
		var push := sqrt(ax * ax + ay * ay)
		s.throttle = clampf(push / amax, 0.0, 1.0) if absf(err) < 0.5 else 0.0
		s._step(D); n += 1
	s.turn_input = 0.0; s.throttle = 0.0
	return s.outcome == "" and s.grounded

func altitude_over(s) -> float:
	return s.altitude() if s.site == "hoehle" and absf(s.site_gap()) > 30.0 else s.clearance()

const LANDER := ["sonde", "beine", "tank_m", "tank_m", "wespe", "wespe", "wespe"]

## Ein Modul an jedem Ort landen: aus dem Mondorbit, ohne Hilfe des Spiels für die letzten Meter. Aufruf: mondmodul <suedpol|ebene|hoehle>
func t_mondmodul() -> void:
	var args := OS.get_cmdline_user_args(); var site: String = args[1] if args.size() > 1 else "ebene"
	var c := with_base(site, "forschung", false)
	var stack: Array = LANDER.duplicate(); stack.insert(1, "l0"); var a := moon_ship(c, 0, stack); var s = a[0]; moon_orbit(s)
	check(fly_down(s), "%s: Landung misslingt: %s v=%.1f d=%.0f hoehe %.0f" % [site, s.outcome, s.impact_speed, s.site_gap(), s.clearance()])
	print("MONDMODUL %s: d=%.1f v=%.1f dv übrig %d t=%d %s" % [site, s.site_gap(), s.impact_speed, s.delta_v(), s.t, s.events])
	check("module_down" in s.events and "moon_base" in s.events, "Modul wird nicht ausgeladen: %s" % [s.events])
	print("  ", c.land_module(0, s.flags["module_down"], s.flags["module_off"])); check(c.team.base.open(), "Basis steht nicht")
	check(absf(s.site_gap()) < Base.CLOSE and c.team.base.find("l0")["fine"], "Keine Punktlandung")
	verdict("MONDMODUL")

## Von der Basis starten, in den Orbit, mit Waren an Bord zur Erde. Aufruf: abholung <Ort>
func t_abholung() -> void:
	var args := OS.get_cmdline_user_args(); var site: String = args[1] if args.size() > 1 else "suedpol"
	var c := with_base(site); c.team.base.goods = {"treibstoff": 3, "bauteile": 4, "schmuck": 5}
	var a := moon_ship(c, 0, ["kapsel", "schirm", "hitzeschild", "trenner", "beine", "tank_m", "tank_m", "luna"]); var s = a[0]; moon_orbit(s)
	check(fly_down(s), "Landung misslingt: %s" % s.outcome); check(s.at_base(), "Basis nimmt das Schiff nicht an")
	s.bottom()["fuel"] = 0.2; s.refuel_at_base(false); check(absf(s.bottom()["fuel"] - 1.5) < 0.01, "Halb tanken: %.2f" % s.bottom()["fuel"])
	var got := c.load_goods(0, Base.CARRY - s.cargo_count(), true); s.add_cargo(got["goods"]); s.refuel_at_base(got["fuel"])
	check(got["goods"] == {"schmuck": 5, "bauteile": 3} and c.team.base.goods == {"treibstoff": 2, "bauteile": 1, "schmuck": 0} and s.bottom()["fuel"] == 3.0, "Laden falsch: %s %s" % [got, c.team.base.goods])
	var saved: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); var e := Campaign.new(1); e.from_dict(saved)
	check(e.team.base.goods == {"treibstoff": 2, "bauteile": 4, "schmuck": 5} and e.used[0] == 0, "Waren an Bord fehlen im Spielstand: %s" % e.team.base.goods)
	check(climb_out(s), "Start vom Mond misslingt"); print("ABHOLUNG %s orbit %s dv %d" % [site, s.orbit(), s.delta_v()])
	check(fly_home(s), "Rückweg misslingt: %s" % s.outcome)
	print("  ", c.bring_home(0, s.drop_cargo()), " ", c.team.goods); check(c.team.goods["schmuck"] == 5 and c.team.base.pickups == 1, "Nichts abgeliefert")
	verdict("ABHOLUNG")

func climb_out(s) -> bool:
	var n := 0; s.sas = 0
	while s.outcome == "" and s.orbit()[0] < 14000.0 and s.delta_v() > 0.0 and n < 60 * 400:
		var over: float = clampf((s.clearance() - 60.0) / 500.0, 0.0, 1.0)
		s.throttle = 1.0; s.ang = s.up_angle() - over * deg_to_rad(80.0); s._step(D); n += 1
	off(s)
	while s.outcome == "" and s.vertical_speed() > 0.3: s.coasting = true; s._step(0.25)
	s.coasting = false
	while s.outcome == "" and s.orbit()[1] < 9000.0 and s.delta_v() > 0.0: burn(s, s.up_angle() - PI / 2)
	off(s); return s.orbit()[1] > 3000.0 and s.outcome == ""

## Heim nach der Ansage „Heimflug“, danach die Bahn auf der Karte nachbessern, Schirm.
func fly_home(s) -> bool:
	print("  heimflug ", s.home_burn(), " skip ", skip(s, "Heimflug"))
	while s.home_burn().size() > 0 and s.home_burn()[0] > 0.3: s.update(D)
	var v0: float = s.speed(); var dv: float = s.home_burn()[1]
	while s.speed() < v0 + dv and s.delta_v() > 0.0: burn(s, atan2(s.vy, s.vx))
	off(s); s.predict(); print("  dv noch ", int(s.delta_v()), " skip ", skip(s, "Mondbereich"), " koerper ", s.body, " pe ", int(s.orbit()[1]))
	if s.body != 0: return false
	while absf(s.orbit()[1] - 9000.0) > 2500.0 and s.delta_v() > 1.0: burn(s, atan2(s.vy, s.vx) if s.orbit()[1] < 9000.0 else atan2(-s.vy, -s.vx))
	off(s); print("  pe nun ", int(s.orbit()[1]), " dv ", int(s.delta_v())); skip(s, "Atmos")
	# Nur die Kapsel mit Schild, Schirm und Waren taucht ein
	while s.segs.size() > 1: s.next_stage()
	s.next_stage(); s.throttle = 0.0; s.finish(); var g := 0
	while s.outcome == "" and g < 300000: s.update(D); g += 1
	print("  ende %s hitze %.2f v=%.1f" % [s.outcome, s.max_heat, s.impact_speed]); return s.outcome == "recovered"

## Beide zugleich auf dem Mond: Jeder landet ein Modul, danach nimmt der eine Waren mit.
func t_mondzwei() -> void:
	var c := with_base("ebene", "industrie"); var b := c.team.base
	for k in [["solar", 3, 2], ["mine", 2, 3]]: check(c.add_module(0, k[0], Vector2i(k[1], k[2]), b) == "", "Einzeichnen %s" % c.add_module(0, k[0], Vector2i(k[1], k[2]), b))
	for uid in ["l1", "l2"]: check(c.build_module(0, uid) == "", "Bauen %s" % c.build_problem(uid))
	var ships := []
	for p in 2:
		var st: Array = LANDER.duplicate(); st.insert(1, "l%d" % (p + 1)); var a := moon_ship(c, p, st); moon_orbit(a[0], 9000.0 + p * 4000.0, 0.4 + p, -1.0 if p == 0 else 1.0); ships.append(a[0])
	check(c.move_module(1, "l1", Vector2i(4, 3)) != "", "Modul im Flug lässt sich versetzen")
	for p in 2:
		check(fly_down(ships[p]), "Spieler %d landet nicht: %s d=%.0f" % [p + 1, ships[p].outcome, ships[p].site_gap()]); print("  ", c.land_module(p, ships[p].flags["module_down"], ships[p].flags["module_off"]))
	check(b.built().size() == 3 and b.manual == 2, "Module: %s" % [b.modules]); c.land(0, ships[0].t); c.land(1, ships[1].t)
	verdict("MONDZWEI")

## Regeln der Basis ohne Flug: Orte, Gelände, Ketten, Waren, Signal, Rover, Verkauf, Fähre, alter Spielstand.
func t_basis() -> void:
	Parts.moon = true; var c := Campaign.new(21); c.decide(); c.find("s_orbit")["done"] = 1; c.find("s_space")["done"] = 1; c.team.station.finished.append(["forschung", 1])
	c.agree(0); c.agree(1); c.next_week()
	check(c.plan["stage"] == "basis" and c.lead() == 1, "Nach der Station kommt nicht der Mond: %s" % c.plan)
	c.vote(0, "menschen"); c.vote(1, "industrie"); check(c.plan["stage"] == "ort" and c.plan["kind"] == "industrie", "Leitung: %s" % c.plan)
	c.vote(1, "ebene"); c.vote(0, "suedpol"); var b := c.team.base; check(b.site == "ebene" and b.kind == "industrie" and c.plan["stage"] == "planung", "Ort: %s" % b.site)
	check(b.is_ready("l0") and c.team.has_part("l0"), "Basislager liegt nicht in der Werkstatt")
	for site in Base.SITE_KEYS:
		var q := with_base(site, "forschung"); var o := q.team.base; var free := 0
		for x in 7:
			for y in 5: free += int(not o.rock(Vector2i(x, y)))
		var best := {}
		for g in Base.GOODS:
			best[g] = 0
			for x in 7: if o.ore(x).size() > 0 and o.ore(x)[0] == Base.CHAINS[g][0]: best[g] += o.ore(x)[1]
		print("  %s: %d freie Felder, Vorkommen %s, Kern %s" % [site, free, best, o.core()]); check(best.values().max() >= 5 and best.values().min() >= 1, "Vorkommen %s" % best)
	c = with_base("ebene", "forschung"); b = c.team.base; c.team.money = 50000; var crew := c.team.crew
	check(c.add_module(0, "mine", Vector2i(2, 2), b) != "" and c.add_module(0, "solar", Vector2i(0, 0), b) != "" and c.add_module(0, "mine", Vector2i(3, 4), b) != "", "Bauen in der Luft oder im Fels")
	for k in [["mine", 2, 3], ["werk", 1, 3], ["solar", 3, 2], ["solar", 2, 2]]: check(c.add_module(0, k[0], Vector2i(k[1], k[2]), b) == "", "%s: %s" % [k, b.place_problem("", Vector2i(k[1], k[2]))])
	check(b.measure(b.modules)["ketten"] == 1 and b.measure(b.modules)["goods"]["bauteile"] == 4.5, "Kette: %s" % b.measure(b.modules)["goods"])
	check(b.steep(Vector2i(3, 3)) and c.team.base.price("l3") == 120, "Preis %d" % b.price("l3"))
	c.team.goods["bauteile"] = 9; check(c.build_from_parts(0, "l1") != "", "Bauteile zu Hause bauen auf dem Mond"); b.goods["bauteile"] = 9
	for uid in ["l1", "l2"]: check(c.build_from_parts(0, uid) == "", "Aus Bauteilen: %s" % c.parts_problem(uid))
	print("  Bauteile danach ", b.goods["bauteile"])
	check(b.produce(b.here(crew.staff(c.week)), crew) == {"treibstoff": 0, "bauteile": 0, "schmuck": 0}, "Kette läuft ohne Leute")
	crew.join("kaya"); check(crew.assign("kaya", "l1", b) == "", "Kaya darf nicht arbeiten"); var with_kaya: float = b.measure(b.built(), crew.staff(1), crew)["goods"]["bauteile"]
	crew.jobs["kaya"] = ""; crew.join("theo"); crew.assign("theo", "l1", b); var plain: float = b.measure(b.built(), crew.staff(1), crew)["goods"]["bauteile"]
	check(plain > 0.0 and is_equal_approx(with_kaya, plain * 1.5), "Kaya: %s statt %s" % [with_kaya, plain * 1.5])
	var before := c.good_price("schmuck"); crew.join("ines"); check(c.good_price("schmuck") > before * 1.35, "Ines verkauft nicht besser")
	var had: int = b.goods["bauteile"]; c.used = [3, 3] as Array[int]; var r := c.next_week(); print("  Bericht ", r["goods"], " ", r["lines"]); check(b.goods["bauteile"] > had and not r["goods"].is_empty(), "Keine Waren in der Woche")
	check(c.launch_problem(0) == "", "Start: " + c.launch_problem(0)); c.team.money = 0; c.team.goods["schmuck"] = 4; var pay := c.sell(0, "schmuck"); check(pay == 3 * c.good_price("schmuck") and c.team.goods["schmuck"] == 1, "Verkauf %d" % pay)
	check(c.line_problem(b) != "", "Fähre ohne Abholung"); b.pickups = 2; check(c.set_lines(0, 1, b) == "" and c.set_lines(0, 1, b) != "", "Fähre"); c.team.money = 1000; c.decide(); c.agree(0); c.agree(1)
	had = c.team.goods["bauteile"]; r = c.next_week(); check(c.team.goods["bauteile"] > had and r["lines"].any(func(l): return l[0] == "Mondfähre"), "Fähre bringt nichts: %s" % r)
	# Rover, dann Signal in beiden Fassungen
	for answer in Base.SIGNAL_KEYS:
		c = with_base("ebene", "forschung"); b = c.team.base; c.team.money = 50000
		for k in [["mine", 2, 3], ["werk", 1, 3], ["solar", 3, 3 - 1]]: c.add_module(0, k[0], Vector2i(k[1], k[2]), b)
		for uid in ["l1", "l2", "l3"]: check(c.build_module(0, uid) == "", "Bau %s" % uid); c.land_module(0, uid, 900.0 if uid == "l3" else 100.0)
		check(b.find("l3")["state"] == "unterwegs" and b.signal_state == "", "Rover: %s" % b.find("l3")); c.next_week()
		check(b.find("l3")["state"] == "gebaut" and b.signal_state == "wartet" and c.plan["stage"] == "signal", "Signal: %s %s" % [b.signal_state, c.plan]); c.decide("forschung", "ebene", answer)
		check(b.signal_state == answer and c.plan["stage"] == "planung", "Antwort %s" % c.plan)
		if answer == "bauen":
			c.add_module(0, "labor", Vector2i(4, 4), b); check(b.price("l4") == 0 and c.build_module(0, "l4") == "" and b.find("l4")["state"] == "gebaut" and b.gifts == 1, "Geschenk: %s" % b.find("l4"))
		else:
			c.agree(0); c.agree(1); var a := moon_ship(c, 0, ["sonde", "tank_m", "wespe"]); moon_orbit(a[0], 9000.0); a[0].coasting = true
			for i in 4000: a[0]._step(0.5)
			check(a[1].done == ["signal"] and c.team.items.values().any(func(i): return i["tier"] == 3), "Signal nicht gefunden: %s" % [a[1].done])
			c.next_week(); check(c.find("signal").is_empty(), "Signal bleibt stehen")
		var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(JSON.stringify(e.team.base.to_dict()) == JSON.stringify(c.team.base.to_dict()), "Basis nach dem Laden anders:\n%s\n%s" % [e.team.base.to_dict(), c.team.base.to_dict()])
	# Projekte abschließbar? Je Richtung und Ort ein Grundriss
	# Spielstand der Etappe 3: ohne Basis, mit Fracht auf Lager
	c = Campaign.new(3); c.decide(); var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); old["rules"] = 11; old["team"].erase("base"); old["team"].erase("goods"); old["team"]["supplies"] = 2
	var f := Campaign.new(1); f.from_dict(old); check(f.team.goods["bauteile"] == 4 and f.team.base.site == "", "Alter Stand: %s" % f.team.goods); f.agree(0); f.agree(1); f.next_week()
	verdict("BASIS")
