extends "res://tests/bots/helfer.gd"
## Greifarm zu zweit: Beide Rollen steuern Bots nur mit den Eingaben, die Spieler haben. Eine ordentliche und eine ungenaue Hand fliegen
## kleine und große Module, allein und mit Hilfe. Dazu die Regeln: was groß ist, stoßen, danebengreifen, abrutschen, aussteigen, alte Stände.
const Joint = preload("res://scripts/joint.gd")
const Arm = preload("res://scripts/challenges/arm.gd")

class Haelfte:
	var joint
	var simulation := false
	var pilot := ""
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
	for k in ["luna", "tank_l", "titan"]: c.team.levels[k] = 1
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
		var r: Dictionary = a.reading(d); var near: bool = (a.tip() - d.handle() - h.off * 0.7).length() < 0.8 and r["rush"] < 0.65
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

## Wie schwer ist es? Allein dauern die letzten Meter mit einem großen Modul deutlich länger, zu zweit wie mit einem kleinen.
func t_greifarm() -> void:
	var c := with_station()
	for neat in [true, false]:
		var small := series(c, "m5", false, neat); var alone := series(c, "m4", false, neat); var two := series(c, "m4", true, neat)
		check(small["ok"] == 12 and alone["ok"] == 12 and two["ok"] == 12, "Nicht alle angedockt: %s %s %s" % [small, alone, two]); check(small["crash"] + alone["crash"] + two["crash"] == 0, "Gerammt")
		check(alone["nah"] > small["nah"] * 1.35, "Allein ist es nicht schwerer: %d statt %d s" % [alone["nah"], small["nah"]]); check(two["nah"] < alone["nah"] * 0.8 and two["zeit"] < alone["zeit"], "Hilfe lohnt sich nicht: %d statt %d s" % [two["nah"], alone["nah"]])
	verdict("GREIFARM")

## Stellt das Schiff still vor den Platz, der Griff liegt gap neben dem Greifer.
func put(s, a, gap := Vector2.ZERO) -> void:
	var d = s.docking; a.shoulder = 2.05; a.elbow = -1.55; a.speed = Vector2.ZERO; a.touched = false; a.shut = 0.0; var out: Vector2 = d.normal.rotated(d.turn); d.ang = (-out).angle(); d.om = d.spin
	var mid: Vector2 = d.from_arm(a.tip() - gap) - Vector2.from_angle(d.ang) * (d.length - Station.CELL) * 0.5; d.x = mid.x; d.y = mid.y; d.vx = 0.0; d.vy = 0.0; d.follow = true

## Lässt beide so lange Tasten halten: Schub des Schiffs, Schulter und Greifer der helfenden Person.
func both(j, s, secs: float, thrust := 0.0, turn := 0.0, grab_now := false) -> Array:
	var seen: Array = []; s.strafe = false; s.turn_input = 0.0; s.throttle_input = thrust
	if j.ship != null: j.take(turn, 0.0, false, grab_now)
	for i in int(secs * 60.0): s.update(D); seen.append_array(s.events); s.events.clear()
	return seen

func t_greifarm_regeln() -> void:
	# Groß ist nur das besondere Modul, und erst nach zwei von Hand angedockten. Alte Stände ohne neue Werte wissen das auch
	for n in 3: check(with_station(n).team.station.big("m4") == (n == 2), "Groß nach %d Modulen" % n)
	var c := with_station(); var st := c.team.station; check(not st.big("m5") and not st.big("kern") and not st.big("l1") and not st.big(""), "Kleine Module gelten als groß")
	for k in Station.PROJECTS: check(Station.TYPES.keys().filter(func(t): return Station.TYPES[t].has("big") and Station.TYPES[t]["only"] == k) == [Station.PROJECTS[k]["special"]], "Große Module bei %s" % k)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); check(saved["team"]["station"].keys().all(func(k): return k in ["modules", "count", "project", "finished", "manual", "lines", "phase", "picked", "kind", "dilemma", "gifts", "calm_at"]), "Neuer Wert im Spielstand: %s" % [saved["team"]["station"].keys()])
	c.from_dict(saved); st = c.team.station; check(st.big("m4") and not st.big("m5"), "Nach dem Laden")
	# Kleine Module merken nichts vom Arm
	var j := Joint.new(); var a := ship_at(c, j, "m5"); both(j, a[0], 1.0); check(a[0].docking != null and not a[0].docking is Arm.Load and j.state == "" and a[0].busy == a[0].challenges["docking"], "Der Arm mischt sich bei kleinen Modulen ein")
	# Allein muss es genauer sitzen
	for k in [[0.4, 0.0, true], [0.7, 0.0, false], [0.4, 8.0, false]]:
		var d := Arm.Load.new(Docking.new(st.berth("m4").merged({"spin": 0.0}, true), 6.0, PI / 2, 5.0, 0.0)); var at := d.port_now() + Vector2(0, d.length * 0.5 + 1.6); d.x = at.x; d.y = at.y; d.vx = 0.0; d.vy = -k[0]; d.ang = -PI / 2 + deg_to_rad(k[1])
		for i in 300: d.step(D, 0.0, 0.0, 0.0)
		check(d.docked == k[2] and not d.crashed, "Groß mit %.1f m/s und %d Grad: angedockt %s" % [k[0], k[1], d.docked])
	for p in 2:
		# Rufen, annehmen, danebengreifen: Der Greifer braucht danach Zeit
		j = Joint.new(); a = ship_at(c, j, "m4", 1.6, p); var s: Ship = a[0]; var h = a[1]; var seen: Array = ["arm_ruf"] if "arm_ruf" in s.events else []; both(j, s, 0.5); check("arm_ruf" in seen and j.calls(1 - p) and s.busy == h, "Kein Ruf von Spieler %d" % (p + 1)); check(j.accept(1 - p), "Annehmen")
		put(s, h, Vector2(2.0, 0.0)); seen = both(j, s, 0.5, 0.0, 0.0, true); check("arm_leer" in seen and not h.grip and h.misses == 1, "Danebengreifen: %s" % [seen]); put(s, h); h.shut = 1.0; both(j, s, 0.5, 0.0, 0.0, true); check(not h.grip, "Greift, obwohl er noch zu ist")
		# Zu schnell heran: Das Modul treibt weg
		put(s, h, Vector2(-1.5, 0.0)); h.speed.x = -0.2; seen = both(j, s, 1.5, 0.0, 1.0); check("arm_stoss" in seen and s.docking.handle_speed().length() > 0.3, "Stoßen bleibt ohne Folgen: %s %s" % [seen, s.docking.handle_speed()])
		# Zugreifen. Ein zweiter Druck gleich danach öffnet nicht, später schon
		put(s, h); seen = both(j, s, 0.2, 0.0, 0.0, true); check("arm_fest" in seen and h.grip, "Greift nicht zu"); both(j, s, 1.0, 0.0, 0.0, true); check(h.grip, "Doppelter Druck lässt los"); seen = both(j, s, 0.2, 0.0, 0.0, true); check("arm_ab" in seen and not h.grip, "Lässt nicht los")
		# Ziehen beide gegeneinander, rutscht das Modul ab. Nur einer von beiden reißt es nicht los
		put(s, h); both(j, s, 0.2, 0.0, 0.0, true); both(j, s, 4.0, -1.0); check(h.grip, "Schub allein reißt es los"); seen = both(j, s, 8.0, -1.0, 1.0); check("arm_ab" in seen and not h.grip, "Gegeneinander ziehen reißt es nicht los")
		# Aussteigen hält alles an, allein weiter öffnet den Greifer und ruft nicht noch einmal
		put(s, h); both(j, s, 0.2, 0.0, 0.0, true); j.leave(); check(j.waits(p) and h.grip, "Aussteigen"); check(j.accept(1 - p), "Rückkehr"); both(j, s, 0.2); check(h.grip, "Nach der Rückkehr ist das Modul los"); j.leave(); j.alone(); both(j, s, 0.5); check(not h.grip and not s.docking.held and j.state == "", "Allein hängt es noch am Arm")
		# Gerammt: dieselbe Abrechnung wie bisher, und die helfende Person ist wieder frei
		j.landed(p); both(j, s, 0.1); j.accept(1 - p); put(s, h, Vector2(0.0, -4.0)); var to: Vector2 = (s.docking.port_now() - s.docking.tip()).normalized() * 8.0; s.docking.vx = to.x; s.docking.vy = to.y; both(j, s, 5.0); var why := ""
		for k in s.challenges.values(): if why == "" and not k.loss(s).is_empty(): why = k.loss(s)[0]
		check(s.outcome == "crash" and why == "Station gerammt", "Rammen: '%s' %s %s %s" % [s.outcome, why, s.flags.keys(), s.docking.reading() if s.docking != null else {}]); j.landed(p); check(j.state == "", "Nach dem Absturz läuft das Manöver noch")
	# Läuft schon ein anderes Manöver, kommt der Ruf danach. Und nichts bleibt im Speicher
	j = Joint.new(); a = ship_at(c, j, "m4"); j.state = "ruf"; j.pilot = 1; j.role = {"id": "anderes", "name": "", "keys": [["turn", ""]]}; j.ship = a[0]; both(j, a[0], 0.5); check(j.pilot == 1, "Verdrängt ein anderes Manöver"); j.end(); both(j, a[0], 0.2); check(j.calls(1) and j.role["id"] == "arm", "Der Ruf kommt nicht nach")
	j.reset(); var gone: WeakRef = weakref(a[0]); a.clear(); check(gone.get_ref() == null, "Das Schiff bleibt im Speicher"); verdict("GREIFARM_REGELN")
