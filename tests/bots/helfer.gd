extends RefCounted
## Gemeinsame Werkzeuge aller Bots: Raketen bauen, fliegen, andocken, landen, prüfen. Ein Bot steht in einer eigenen Datei
## und erbt von hier. Was nur ein Bereich braucht, bleibt in dessen Datei.

const Ship = preload("res://scripts/ship.gd")
const Parts = preload("res://scripts/parts.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Mission = preload("res://scripts/mission.gd")
const Market = preload("res://scripts/market.gd")
const D := 1.0 / 60.0
const COMP := {"computer": 1}
const Station = preload("res://scripts/projects/station.gd")
const Crew = preload("res://scripts/crew.gd")
const Docking = preload("res://scripts/docking.gd")
const Base = preload("res://scripts/projects/moonbase.gd")
const LANDER := ["sonde", "beine", "tank_m", "tank_m", "wespe", "wespe", "wespe"]

var camp: Campaign
var failed := 0
var bad: Array = []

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

func check(cond: bool, what: String) -> void: if not cond: bad.append(what)

func verdict(name: String) -> void:
	print(name, " ", "in Ordnung" if bad.is_empty() else "FEHLER: %s" % [bad]); failed = int(not bad.is_empty())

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

func pred(s) -> float:
	s.predict(); return s.closest_dist

func item(uid: String, base: String, traits: Array) -> void:
	Market.register({"uid": uid, "base": base, "tier": 1, "traits": traits, "name": uid})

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

## Eine fertige Station aus [Art, Spalte, Zeile] neben dem Kern.
func built(list: Array, project := "") -> Station:
	var st := Station.new()
	if project != "": st.project = {"kind": project, "lead": 0, "week": 1}
	for l in list:
		var uid := st.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Modul lässt sich nicht setzen: %s, %s" % [l, st.place_problem("", Vector2i(l[1], l[2]))])
		if uid != "": st.find(uid)["state"] = "gebaut"
	return st

## Lenkt ein Schiff beim Andocken nur mit den drei Eingaben, die auch Spieler haben. Gibt true zurück, wenn es noch läuft.
## In wide Metern Abstand fliegt es außen herum.
func pilot_dock(s, wide := 45.0) -> bool:
	var d: Docking = s.docking
	if d == null or s.outcome != "": return false
	var r := d.reading(); var out := d.normal.rotated(d.turn); var here := Vector2(d.x, d.y)
	var half := d.length * 0.5; var goal := d.port_now() + out * (half + 0.3); var lined: bool = absf(r["off"]) < 0.7 and absf(r["tilt"]) < 6.0
	if not lined: goal = d.port_now() + out * (half + 9.0)
	var round_it := angle_difference(here.angle(), goal.angle())
	if absf(round_it) > 0.6: goal = Vector2.from_angle(here.angle() + signf(round_it) * 0.5) * wide
	var gap := goal - here; var limit := 0.7 if lined else clampf(gap.length() * 0.12, 0.5, 4.0)
	var frame_move := Vector2(-d.spin * here.y, d.spin * here.x)
	var want := gap.limit_length(1.0) * minf(limit, gap.length() * 0.35) + frame_move; var push := want - Vector2(d.vx, d.vy)
	var nose := Vector2.from_angle(d.ang); var right := nose.orthogonal()
	s.throttle_input = clampf(push.dot(nose) * 4.0, -1.0, 1.0); s.strafe = absf(r["tilt"]) < 3.0 and absf(d.om - d.spin) < 0.05
	s.turn_input = clampf(push.dot(right) * 4.0, -1.0, 1.0) if s.strafe else clampf(deg_to_rad(r["tilt"]) * 1.5 + (d.om - d.spin) * 2.5, -1.0, 1.0)
	return true

## Fliegt ein Schiff vom Boden an die Station heran, bis der Anflug von Hand beginnt.
func dock_flight(s, id := "station") -> void:
	s.target = id; orbit(s, 27000.0, 13000.0); skip(s, "Startfenster")
	while s.delta_v() > 0 and s.orbit()[0] <= Ship.TARGETS[id]["r"] - 92000.0:
		if s.orbit()[0] > Ship.TARGETS[id]["r"] - 100500.0 and pred(s) < 1500.0: break
		burn(s, atan2(s.vy, s.vx))
	off(s); skip(s, "Ann"); s.sas = 4; var g := 0
	while s.docking == null and g < 60 * 400 and s.outcome == "":
		g += 1; var r = s.target_relative(id); var closing: float = (r[0] * r[2] + r[1] * r[3]) / r[4]
		if r[4] > 2500.0 and closing < 10.0: s.sas = 5; s.throttle = 0.3
		elif r[4] < 6000.0 or closing <= 0: s.sas = 4; s.throttle = 1.0 if r[5] > 12.0 and r[4] < 200.0 + r[5] * r[5] / 4.0 + 1800.0 else 0.0
		else: s.throttle = 0.0
		s._step(D)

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

## Von der Rampe in eine niedrige Bahn um den Mond. rest ist die Zahl der Stufen, die für die Landung übrig bleiben.
func to_moon(s, rest: int) -> bool:
	if not orbit(s) or skip(s, "Startfenster") == "": return false
	while s.orbit()[0] < Ship.MOON_DIST - 120000.0 and s.delta_v() > 0.0: burn(s, atan2(s.vy, s.vx))
	off(s); skip(s, "Mondbereich")
	if s.body != 1: return false
	var side := signf(s.x * s.vy - s.y * s.vx) * PI / 2.0
	while s.orbit()[1] < 10000.0 and s.delta_v() > 0.0: burn(s, atan2(s.y, s.x) + side)
	off(s); s.coasting = true
	while s.vertical_speed() < 0.0 and s.outcome == "": s._step(0.25)
	s.coasting = false
	while (s.orbit()[0] > 16000.0 or s.orbit()[0] < 0.0) and s.delta_v() > 0.0: burn(s, atan2(-s.vy, -s.vx))
	off(s)
	while s.segs.size() > rest: s.next_stage(); s.throttle = 0.0
	return s.outcome == ""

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
