extends "res://tests/bots/helfer.gd"
## Greifarm zu zweit: Beide Rollen steuern Bots nur mit den Eingaben, die Spieler haben. Eine ordentliche und eine ungenaue Hand fliegen
## kleine und große Module, allein und mit Hilfe. Dazu die Regeln: was groß ist, stoßen, danebengreifen, abrutschen, aussteigen, alte Stände.
const Joint = preload("res://scripts/joint.gd")
const Arm = preload("res://scripts/challenges/arm.gd")

class Haelfte:
	var joint
	var player := 0
	var camp

## Wie gut jemand steuert: alle beat Sekunden eine neue Entscheidung, die erst nach lag Sekunden wirkt, nach einem um blur Meter
## falschen Augenmaß. keys = nur ganz oder gar nicht, wie auf der Tastatur.
class Hand:
	var beat := 0.05
	var lag := 0.0
	var blur := 0.0
	var keys := false
	var rng := RandomNumberGenerator.new()
	var off := Vector2.ZERO
	var time := 0.0
	var next := 0.0
	var line: Array = []
	var now := {}
	func _init(neat: bool, number: int) -> void:
		rng.seed = number
		if not neat: beat = 0.2; lag = 0.25; blur = 0.45; keys = true
	## true, wenn jetzt neu entschieden wird. Der Fehler im Augenmaß wandert langsam.
	func due(dt: float) -> bool:
		time += dt
		while not line.is_empty() and line[0][0] <= time: now = line.pop_front()[1]
		if time < next: return false
		next = time + beat; off = off * 0.9 + Vector2(rng.randfn(), rng.randfn()) * blur * 0.436; return true
	func press(v: float) -> float: return (signf(v) if absf(v) > 0.3 else 0.0) if keys else clampf(v, -1.0, 1.0)
	func send(what: Dictionary) -> void: line.append([time + lag, what])

const PLAN := [["solar", 2, 2], ["solar", 3, 3], ["dock", 4, 2]]

## Eine Station mit drei Modulen, für die ein großes und ein kleines bereitliegen: m4 Sternwarte, m5 Labor, beide über dem Kern.
func with_station(manual := 2) -> Campaign:
	var c := Campaign.new(9); c.decide(); c.find("s_orbit")["done"] = 1; c.next_week(); c.decide("forschung"); c.agree(0); c.agree(1); c.team.levels["fracht"] = 1; c.team.money = 9000; var st := c.team.station
	for l in PLAN + [["sternwarte", 3, 1], ["labor", 2, 1]]: check(c.add_module(0, l[0], Vector2i(l[1], l[2])) == "", "Setzen %s" % [l])
	for uid in ["m1", "m2", "m3"]: st.find(uid)["state"] = "gebaut"
	st.manual = manual
	for uid in ["m4", "m5"]: check(c.build_module(0, uid) == "", "Bauen %s: %s" % [uid, c.build_problem(uid)])
	return c

## Ein Schiff mit diesem Modul, kurz bevor die Station es heranholt. from ist die Richtung, aus der es kommt.
func ship_at(c: Campaign, j, uid: String, from := 1.6, player := 0) -> Array:
	var s := Ship.new(["kapsel", uid, "tank_m", "funke"], {"computer": 3}); s.grounded = false; s.ignited = true; s.throttle = 0.0; s.heat_proof = true; s.max_alt = 90000.0; s.target = "station"; s.targets = ["mond", "station"]
	var v := Haelfte.new(); v.joint = j; v.player = player; v.camp = c
	for h in s.challenges.values(): h.begin(s, v)
	var ref: WeakRef = weakref(s); s.on_step = func(dt: float) -> void: j.step(ref.get_ref(), dt)
	var at: Array = Ship.target_state("station", 0.0); s.x = at[0] + cos(from) * 1000.0; s.y = at[1] + sin(from) * 1000.0; s.vx = at[2] - cos(from) * 8.0; s.vy = at[3] - sin(from) * 8.0
	s._step(D); return [s, s.challenges["arm"]]

## Fliegt wie pilot_dock() aus helfer.gd, nur mit dieser Hand. wait > 0: hält das Modul so viele Meter vor dem Platz still.
func fly(s, h: Hand, wait := 0.0, held := false) -> void:
	var d: Docking = s.docking
	if h.due(D):
		var out := d.normal.rotated(d.turn); var here := Vector2(d.x, d.y) + h.off * clampf(Vector2(d.x, d.y).distance_to(d.port_now()) * 0.04, 0.6, 1.0); var r := d.reading(); var tilt: float = r["tilt"] + h.off.x * 3.0
		var half := d.length * 0.5; var goal := d.port_now() + out * (half + 0.3); var side := (d.tip() - d.port_now()).dot(out.orthogonal()); var lined: bool = absf(side) < 0.7 and absf(tilt) < 6.0
		if wait > 0.0: goal = d.port_now() + out * (half + wait)
		elif not lined: goal = d.port_now() + out * (half + 9.0)
		var round_it := angle_difference(here.angle(), goal.angle())
		if absf(round_it) > 0.6: goal = Vector2.from_angle(here.angle() + signf(round_it) * 0.5) * 45.0
		var gap := goal - here; var limit := (0.35 if d is Arm.Load else 0.7) if lined and wait == 0.0 else clampf(gap.length() * 0.1, 0.4, 3.0)
		var want := gap.limit_length(1.0) * minf(limit, gap.length() * 0.3 + (0.12 if lined and wait == 0.0 else 0.0)) + Vector2(-d.spin * here.y, d.spin * here.x); var push := want - Vector2(d.vx, d.vy)
		var nose := Vector2.from_angle(d.ang); var gain := 4.0; var level: bool = absf(tilt) < (3.0 if not h.keys else 5.0) and absf(d.om - d.spin) < 0.06
		var turn := deg_to_rad(tilt) * 1.5 + (d.om - d.spin) * 3.5
		# Mit Tasten: kurz antippen und die Lageregelung machen lassen, nur gegen eine schnelle Drehung gegenlenken
		if h.keys: turn = signf(d.om - d.spin) if absf(d.om - d.spin) > 0.15 else (signf(tilt) if absf(tilt) > 4.5 and absf(d.om - d.spin) < 0.06 else 0.0)
		if held: push = Vector2.ZERO; level = false; turn = turn if absf(tilt) > 4.0 else 0.0
		h.send({"thr": h.press(push.dot(nose) * gain), "strafe": level, "turn": h.press(push.dot(nose.orthogonal()) * gain if level else turn)})
	d.follow = true
	s.throttle_input = h.now.get("thr", 0.0); s.turn_input = h.now.get("turn", 0.0); s.strafe = h.now.get("strafe", false)

## Bewegt den Arm: der Greifer soll zum Griff, danach mit dem Modul an den Platz. Gerechnet wird, was ein Mensch auf dem Bild sieht.
func grab(j, a, s, h: Hand) -> void:
	var d = s.docking
	if h.due(D):
		var goal: Vector2 = Vector2(0.0, 3.0) if a.grip else d.handle() + h.off * 0.7
		if not a.grip and (goal - a.BASE).length() > a.span(): goal = Vector2(0.0, 15.0)
		var gap: Vector2 = goal - a.tip(); var fine: bool = a.grip or gap.length() < 3.0
		if a.grip: fine = false
		var want: Vector2 = gap.limit_length(1.0) * minf(gap.length() * (0.6 if a.grip else 0.4), 0.6 if a.grip else 2.5) + (Vector2.ZERO if a.grip else d.handle_speed())
		# Welche Gelenkbewegung schiebt den Greifer dorthin?
		var p: Vector2 = a.tip() - a.BASE; var q: Vector2 = a.tip() - a.knee(); var m := Transform2D(Vector2(-p.y, p.x), Vector2(-q.y, q.x), Vector2.ZERO)
		var turn: Vector2 = m.affine_inverse() * want; var top: float = (a.FINE if fine else a.FAST) * (a.LOADED if a.grip else 1.0)
		var r: Dictionary = a.reading(d); var near: bool = (a.tip() - d.handle() - h.off * 0.7).length() < 0.9 and r["rush"] < 0.85
		h.send({"turn": h.press(-turn.x / top), "thr": h.press(turn.y / top), "hold": fine, "grab": near and not a.grip and a.shut <= 0.0})
	j.take(h.now.get("turn", 0.0), h.now.get("thr", 0.0), h.now.get("hold", false), h.now.get("grab", false)); h.now["grab"] = false

## Ein ganzer Anflug: [angedockt, Sekunden, gerammt, Fehlgriffe, Rempler].
func approach(c: Campaign, uid: String, helped: bool, neat: bool, number: int, spin := 0.0) -> Array:
	var j := Joint.new(); var a := ship_at(c, j, uid, [1.6, 0.0, 3.1, -1.6][number % 4]); var s: Ship = a[0]; var arm = a[1]; check(s.docking != null, "Kein Anflug"); s.docking.x += 0.0
	var ask := s.berth; s.berth = func(id: String) -> Dictionary: return ask.call(id).merged({"spin": spin}, true)
	var one := Hand.new(neat, number * 2 + 1); var two := Hand.new(neat, number * 2 + 2); var t := 0.0; var bumps := 0; var seen: Array = [-1.0, -1.0]      # nah dran, gegriffen
	while s.docking != null and s.outcome == "" and t < 400.0:
		fly(s, one, 13.0 if helped and not arm.grip else 0.0, arm.grip)
		if helped and t > 8.0 and j.calls(1): j.accept(1)      # so lange braucht jemand, um in der Werkstatt anzunehmen
		if j.helps(1): grab(j, arm, s, two)
		if OS.has_environment("SPUR2") and helped and int(t * 60) % 180 == 0: print("      %.0f s arm %.2f %.2f v %s tip %s griff %s zu %.1f hand %s joint %s" % [t, arm.shoulder, arm.elbow, arm.speed, arm.tip(), s.docking.handle(), arm.shut, two.now, j.state])
		if seen[0] < 0.0 and s.docking.reading()["far"] < 20.0: seen[0] = t
		s.update(D); t += D; bumps += s.events.count("dock_bump")
		if s.events.has("arm_fest"): seen[1] = t
		s.events.clear()
	if OS.has_environment("SPUR"): print("    ", uid, " hilfe ", helped, " ", number, " ", s.outcome, " ", s.flags.keys(), " ", snappedf(t, 0.1), " griff ", seen[1], " daneben ", arm.misses, " rempler ", bumps, " ", s.docking.reading() if s.docking != null else "")
	return [s.flags.has("dock_module"), t, s.outcome == "crash", arm.misses, bumps, t - seen[0]]

func series(c: Campaign, uid: String, helped: bool, neat: bool, n := 12) -> Dictionary:
	var ok := 0; var crash := 0; var times: Array = []; var bumps := 0; var misses := 0; var last: Array = []
	for i in n:
		var r := approach(c, uid, helped, neat, i, [0.0, 0.4, -0.8][i % 3]); ok += int(r[0]); crash += int(r[2]); bumps += r[4]; misses += r[3]; times.append(r[1] if r[0] else 400.0); last.append(r[5] if r[0] else 400.0)
	times.sort(); last.sort(); var out := {"nah": int(last[n / 2]), "ok": ok, "crash": crash, "zeit": int(times[n / 2]), "rempler": bumps, "daneben": misses}
	print("  %-5s %-8s %-10s angedockt %d von %d, gerammt %d, Mitte %d s, längstens %d s, letzte 20 m %d s (%d bis %d), Rempler %d, Fehlgriffe %d" % ["klein" if uid == "m5" else "groß", "zu zweit" if helped else "allein", "ordentlich" if neat else "ungenau", ok, n, crash, out["zeit"], int(times[-1]), out["nah"], int(last[0]), int(last[-1]), bumps, misses]); return out

func t_greifarm() -> void:
	var c := with_station()
	if OS.has_environment("NUR"): approach(c, "m4", true, false, int(OS.get_environment("NUR")), [0.0, 0.4, -0.8][int(OS.get_environment("NUR")) % 3]); verdict("GREIFARM"); return
	for neat in [true, false]:
		series(c, "m5", false, neat); series(c, "m4", false, neat); series(c, "m4", true, neat)
	verdict("GREIFARM")
