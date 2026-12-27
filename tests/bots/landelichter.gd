extends "res://tests/bots/helfer.gd"
## Landelichter: Rover und Landung gleichzeitig, beide nur mit den Eingaben, die auch Spieler haben. Dazu Fahrregeln, Schaden, Speichern.
const Lights = preload("res://scripts/challenges/lights.gd")
const Scene = preload("res://scripts/scenes/lights.gd")
const Joint = preload("res://scripts/joint.gd")
const SEEDS := 2                    # im normalen Lauf je Ort und Können, "landelichter 10" misst mehr
const LIMIT := 60 * 400

class Haelfte:
	var joint = Joint.new()
	var player := 0
	var camp

## Ein Mensch am Steuer: sieht alles mit Verspätung und schätzt daneben.
class Hand:
	var rng := RandomNumberGenerator.new()
	var lag := 0
	var wrong := 0.0                # so viele Meter schätzt er höchstens daneben
	var queue: Array = []
	var runup := false              # holt gerade Schwung
	func pending(k: int) -> float: return queue.reduce(func(sum: float, q: Array) -> float: return sum + q[k], 0.0) * D
	func _init(seed_value: int, sloppy: bool) -> void:
		rng.seed = seed_value; lag = 18 if sloppy else 8; wrong = rng.randf_range(-1.0, 1.0) * (32.0 if sloppy else 8.0)
	func late(now: Array) -> Array:
		queue.append(now); return queue.pop_front() if queue.size() > lag else [0.0, 0.0, false]

## Setzt ein Schiff mit Modul auf den Weg zum Landeplatz, so wie nach dem angesagten Bremsen. Ab hier zählen nur noch Eingaben.
func approach(site: String, rng: RandomNumberGenerator, c = null) -> Array:
	if c == null: c = with_base(site)
	var uid := "l1"
	if c.team.base.find(uid).is_empty(): check(c.add_module(0, "wohnen", {"suedpol": Vector2i(3, 3), "ebene": Vector2i(2, 3), "hoehle": Vector2i(2, 4)}[site], c.team.base) == "", "%s: Einzeichnen" % site); c.build_module(0, uid)
	var stack: Array = LANDER.duplicate(); stack.insert(1, uid); var a := moon_ship(c, 0, stack); var s = a[0]
	var v := Haelfte.new(); v.camp = c
	for h in s.challenges.values(): if h is Lights: h.begin(s, v)
	var m = a[1]; var ref: WeakRef = weakref(s); var j = v.joint; s.on_step = func(dt: float) -> void: m.step(ref.get_ref(), dt); j.step(ref.get_ref(), dt)
	s.next_stage(); s.throttle = 0.0; s.grounded = false; s.body = 1; s.max_alt = 1.2e6; s.sas = 2
	var high := 7000.0; var gap := -rng.randf_range(6500.0, 8500.0); var way: float = Base.SITES[site]["angle"] - gap / Base.MOON; var r := Base.MOON + high
	var side := rng.randf_range(80.0, 110.0); s.x = cos(way) * r; s.y = sin(way) * r; s.vx = sin(way) * side - cos(way) * 40.0; s.vy = -cos(way) * side - sin(way) * 40.0; s.ang = atan2(-s.vy, -s.vx); s.predict()
	return [s, j, s.challenges["lights"], c]

## Landet nur mit Lenken und Schub, je -1, 0 oder 1. Wartet in 150 m Höhe, solange der Rover im Weg steht.
func pilot(s, hand: Hand, wait: bool) -> void:
	var lead: float = s.up_angle(); var d: float = s.site_gap() + hand.wrong; var amax: float = s._full_accel()
	var right: float = sin(lead) * s.vx - cos(lead) * s.vy; var climb: float = s.vertical_speed(); var ahead := hand.lag * D; var high := altitude_over(s) + climb * ahead; var gas := clampf(s.throttle + hand.pending(1) * 1.5, 0.0, 1.0)
	var side := -signf(d) * sqrt(maxf(absf(d) - 3.0, 0.0) * maxf(amax * 0.45, 0.6)); if absf(d) < 14.0: side = -d * 0.22
	var floor_at := 0.0 if absf(d) < 12.0 and absf(right) < 2.5 else minf(45.0 + absf(d) * 0.25, 4000.0)
	if wait: floor_at = maxf(floor_at, 150.0)
	var drop := high - floor_at; var want := -sqrt((amax - 1.62) * 0.6 * maxf(drop, 0.0)) - 1.2 if drop > 0.0 else minf(-drop * 0.3, 6.0)
	if floor_at == 0.0 and high < 14.0: want = -1.5
	var ax := clampf((side - right) * 0.8, -amax, amax); var ay := clampf((want - climb) * 1.1 + 1.62, 0.0, amax); if high < 5.0: ax = 0.0
	var err := angle_difference(s.ang + s.om * (0.35 + ahead), lead - clampf(atan2(ax, maxf(ay, 0.5)), -1.3, 1.3))
	var push := clampf(sqrt(ax * ax + ay * ay) / amax, 0.0, 1.0) if absf(err) < 0.5 else 0.0
	var out := hand.late([0.0 if absf(err) < 0.06 else -signf(err), 0.0 if absf(push - gas) < 0.04 else signf(push - gas), false])
	s.sas = 0; s.turn_input = out[0]; s.throttle_input = out[1]

## Wo das Schiff aufkommt, so wie es beide Hälften anzeigen: Wer daneben herunterkommt, landet nicht am Platz.
func target(s) -> float:
	return Scene._goal(s)

## Fährt zu den Fähnchen und dann in Sicherheit: links, rechts oder stehen bleiben und die Nutzlasttaste. at = wo das Schiff aufkommt.
func driver(l: Lights, hand: Hand, time: float, at := 0.0) -> Array:
	var open: Array = l.spots().filter(func(x: float) -> bool: return not l.is_lit(x)); var goal: float = l.d
	if not open.is_empty() and time > 0.0: goal = open[0] + clampf(hand.wrong * 0.1, -1.8, 1.8)
	elif l.in_way(at): goal = -74.0 if l.site() == "hoehle" else 70.0
	# Zu steil für die Räder: zurück auf den Platz und mit Schwung noch einmal
	var steep := Lights.slope_at(l.site(), l.d)
	if hand.runup: hand.runup = l.d > -12.0
	elif goal - l.d > 8.0 and steep > 0.4 and l.v < 0.6: hand.runup = true
	if hand.runup: goal = -16.0
	var way: float = goal - l.d; var brake := l.v * l.v / (2.0 * 0.8) + absf(l.v) * hand.lag / 60.0; var turn := signf(way)
	if absf(way) < 1.2: turn = -signf(l.v) if absf(l.v) > 0.6 else 0.0
	elif way * l.v > 0.0 and absf(way) < brake: turn = -signf(l.v)
	elif absf(way) < 8.0 and way * l.v > 0.0 and absf(l.v) > 1.6: turn = 0.0
	var here := not open.is_empty() and absf(l.d - open[0]) < Lights.NEAR_SPOT * 0.9 and l.steady() and l.beside() < 0
	if here and absf(l.v) < 0.7: turn = 0.0
	var out := hand.late([turn, 0.0, here and not hand.queue.any(func(q: Array) -> bool: return q[2])])
	return out if not (out[2] and l.beside() >= 0) else [out[0], 0.0, false]

## Ein ganzer Anflug. help = jemand sitzt nach fünf Sekunden am Rover.
func round_of(site: String, seed_value: int, sloppy: bool, help: bool, wary := true, bare := false) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = seed_value; var a := approach(site, rng); var s = a[0]; var j = a[1]; var l: Lights = a[2]
	if bare: l.joint = null
	var fly := Hand.new(seed_value, sloppy); var roll := Hand.new(seed_value + 500, sloppy); var called := -1.0; var ready := -1.0; var n := 0
	while s.outcome == "" and not s.grounded and n < LIMIT:
		n += 1
		if called < 0.0 and j.calls(1): called = s.t
		if help and called >= 0.0 and s.t > called + 5.0 and j.calls(1): j.accept(1)
		if j.helping(0):
			var h := driver(l, roll, minf(1.0, s.clearance() / 150.0) if s.clearance() > 40.0 else 0.0, target(s)); j.take(h[0], 0.0, false, h[2])
			if ready < 0.0 and l.row(): ready = s.t - called
		pilot(s, fly, wary and l.used and l.in_way(target(s))); s.update(D)
		if n % 15 == 0: s.predict()
	var off: float = s.site_gap()
	return {"ok": s.grounded and s.outcome == "", "off": off, "counts": s.flags.get("module_off", INF), "v": s.impact_speed, "time": s.t - called, "called": called, "row": l.row(), "good": l.good(), "ready": ready, "hurt": l.hurt, "dv": s.delta_v(), "why": s.outcome, "over": l.over, "note": j.note}

func t_landelichter() -> void:
	var args := OS.get_cmdline_user_args(); var many := int(args[1]) if args.size() > 1 else SEEDS
	for site in Base.SITE_KEYS:
		for sloppy in [false, true]:
			for help in [false, true]:
				var safe := 0; var fine := 0; var plain := 0; var rows := 0; var hurt := 0; var times: Array = []; var readies: Array = []; var fuel: Array = []
				for i in many:
					var r := round_of(site, 100 + i, sloppy, help)
					safe += int(r["ok"]); plain += int(r["ok"] and absf(r["off"]) <= Base.CLOSE); fine += int(r["ok"] and absf(r["counts"]) <= Base.CLOSE); rows += int(r["row"]); hurt += int(r["hurt"]); times.append(r["time"]); fuel.append(r["dv"])
					if r["ready"] > 0.0: readies.append(r["ready"])
					if OS.has_environment("SPUR") or not r["ok"]: print("    ", site, " ", 100 + i, " ", r)
					if site != "suedpol" or not sloppy: check(r["ok"], "%s: Landung %d misslingt: %s, v %.1f" % [site, 100 + i, r["why"], r["v"]])
					if help: check(not r["hurt"] and r["good"] >= 2, "%s: Rover %d: %d Lichter, kaputt %s" % [site, 100 + i, r["good"], r["hurt"]])
				times.sort(); readies.sort(); fuel.sort()
				print("LICHTER %-8s %-10s %-10s heil %d/%d  Punktlandung %d (ohne Ring %d)  Reihe %d  Rover kaputt %d  Ruf bis Boden %d s  Reihe nach %d s  dv übrig %d" % [site, "ungenau" if sloppy else "ordentlich", "mit Hilfe" if help else "allein", safe, many, fine, plain, rows, hurt, times[times.size() / 2], readies[readies.size() / 2] if not readies.is_empty() else -1, fuel[fuel.size() / 2]])
	verdict("LANDELICHTER")

## Fahrregeln, Schaden, Ring, Ruf und Spielstand, ohne ganzen Flug.
func t_landelichter_regeln() -> void:
	alone_as_before(); driving(); lamps_and_ring(); damage_and_save(); calls(); verdict("LANDELICHTER REGELN")

## Ruft das Schiff und niemand kommt, fliegt es auf den Meter genau wie ganz ohne Landelichter.
func alone_as_before() -> void:
	for site in Base.SITE_KEYS:
		var a := round_of(site, 3, false, false); var b := round_of(site, 3, false, false, true, true)
		check(a["called"] > 0.0 and b["called"] < 0.0, "%s: Ruf %s %s" % [site, a["called"], b["called"]]); check(a["off"] == b["off"] and a["v"] == b["v"] and a["dv"] == b["dv"] and a["counts"] == b["counts"], "%s: Der Ruf verändert die Landung: %s %s" % [site, a, b])

func rover(site: String, at: float) -> Lights:
	var l := Lights.new(); l.camp = with_base(site); l.d = at; return l

func roll(l: Lights, turn: float, secs: float) -> void:
	for i in int(secs * 60.0): l.drive(turn, D)

func driving() -> void:
	# Der Boden unter den Rädern ist der, auf dem auch das Schiff landet
	for site in ["suedpol", "ebene"]: for x in [-40.0, 0.0, 50.0, 88.0]: check(Lights.floor_at(site, x) == Base.height(site, x), "%s: Boden bei %.0f" % [site, x])
	for site in Base.SITE_KEYS:
		var f: Dictionary = Lights.SITES[site]
		for x in f["spots"] + [f["home"]]: var l := rover(site, x); roll(l, 0.0, 5.0); check(l.d == x and l.v == 0.0, "%s: Der Rover rollt bei %.0f weg" % [site, x])
		var e := rover(site, f["home"]); roll(e, 1.0, 40.0); check(e.d <= f["to"], "%s: über das Ende hinaus" % site); roll(e, -1.0, 60.0); check(e.d >= f["from"], "%s: über den Anfang hinaus" % site)
	# Am Hang des Südpols: aus dem Stand zu steil, mit Schwung geht es, zu schnell über die Kuppe wirft ihn um
	var still := rover("suedpol", 55.0); roll(still, 1.0, 15.0); check(still.d < 75.0, "Der steile Hang geht aus dem Stand: %.0f" % still.d)
	var fast := rover("suedpol", -10.0); var top := 0.0; var fell := false
	for i in 60 * 40: fast.drive(1.0, D); top = maxf(top, fast.lift); fell = fell or fast.lie > 0.0
	check(fast.d > 100.0 and top > 1.0 and fell, "Mit Schwung: d %.0f, Sprung %.1f m, umgekippt %s" % [fast.d, top, fell]); roll(fast, 0.0, 4.0); check(fast.lie <= 0.0, "Er richtet sich nicht auf")
	# Vorspulen rechnet in kleinen Schritten: ein großer Schritt endet dort, wo viele kleine enden
	var one := rover("ebene", -40.0); one.v = 4.0; var many := rover("ebene", -40.0); many.v = 4.0; var hand := {"turn": 0.0, "payload": false}; var s = approach("ebene", RandomNumberGenerator.new())[0]; one.assist(s, hand, 6.0); for i in 360: many.assist(s, hand, D)
	check(absf(one.d - many.d) < 0.01, "Zeitraffer: %.2f statt %.2f" % [one.d, many.d])

func lamps_and_ring() -> void:
	for site in Base.SITE_KEYS:
		var l := rover(site, 0.0); l.v = 3.0; l.handle(); check(l.lamps.is_empty(), "Licht im Fahren aufgestellt"); l.v = 0.0
		for x in l.spots(): check(not l.row(), "Reihe zu früh"); l.d = x + 2.0; l.handle(); l.handle(); check(l.is_lit(x), "%s: Licht bei %.0f fehlt" % [site, x]); l.work = 0.0
		check(l.row() and l.lamps.size() == 3, "%s: keine Reihe" % site)
		# Der Ring ist nur wenig weiter, und nur mit ganzer Reihe
		for t in [[24.0, 24.0], [29.0, 25.0], [-29.0, -25.0], [31.0, 31.0]]: var s = Ship.new(LANDER, {}); s.flags["module_off"] = t[0]; l._reward(s); check(s.flags["module_off"] == t[1], "Ring bei %.0f: %.0f" % [t[0], s.flags["module_off"]])
		l.d = l.spots()[0]; l.handle(); check(l.good() == 2 and l.lamps.size() == 2, "Aufheben geht nicht"); var s = Ship.new(LANDER, {}); s.flags["module_off"] = 29.0; l._reward(s); check(s.flags["module_off"] == 29.0, "Ring ohne ganze Reihe")

func damage_and_save() -> void:
	for help in [true, false]:
		# help: Jemand sitzt beim Aufsetzen am Rover. Sonst ist die Person ausgestiegen und hat ihn am Platz stehen lassen
		var a := approach("ebene", RandomNumberGenerator.new()); var s = a[0]; var j = a[1]; var l: Lights = a[2]; var c: Campaign = a[3]; var v := Haelfte.new(); v.camp = c; var hand := Hand.new(4, false); var n := 0
		while s.outcome == "" and not s.grounded and n < LIMIT:
			n += 1; if j.calls(1) and j.state == "ruf": j.accept(1); l.d = 5.0
			if not help and j.helping(0) and s.clearance() < 1500.0: j.leave(); check(j.waits(0), "Der Flug wartet nicht"); j.alone()
			pilot(s, hand, false); s.update(D)
			if n % 15 == 0: s.predict()
		check(s.grounded and l.used and l.over == help and j.state == "", "Landung neben dem Rover: %s" % [j.state]); check(not Lights.broken(c), "Schaden vor dem Ende des Fluges, der Spielstand dazwischen wäre falsch")
		s.outcome = "moon"; var lines: Array = l.result(s, v); check(l.hurt and lines.size() == 2 and "Rover" in lines[1][0] and Lights.broken(c), "Kein Schaden: %s" % [lines]); c.land(0, s.t)
		# Speichern und laden, auch zweimal
		var again := c
		for i in 2: var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(again.to_dict()))); check(Lights.back_day(e.team.base) == Lights.back_day(c.team.base) and Lights.broken(e), "Der Schaden übersteht das Laden nicht"); again = e
		var next := Lights.new(); next.camp = again; check(not next.ready(), "Der kaputte Rover wird gerufen")
		var from := again.day(); var guard := 0
		while Lights.broken(again) and guard < 5: guard += 1; again.agree(0); again.agree(1); again.next_week(); again.decide()
		check(guard in [1, 2] and again.day() - from >= Lights.WEEK - 1 and next.ready(), "Kaputt für %d Tage" % (again.day() - from))
	# Alte Stände kennen den Wert nicht
	var old: Dictionary = JSON.parse_string(JSON.stringify(with_base("hoehle").to_dict())); var o := Campaign.new(1); o.from_dict(old); check(not Lights.broken(o), "Alter Stand: Rover kaputt")

func calls() -> void:
	# Ohne Basislager ruft niemand, denn der Rover gehört dazu
	var c := with_base("ebene", "forschung", false); var l := Lights.new(); l.camp = c; check(not l.ready(), "Ruf ohne Basislager")
	# Wer wieder in den Orbit steigt, gibt die helfende Person frei und darf später noch einmal rufen
	var a := approach("ebene", RandomNumberGenerator.new()); var s = a[0]; var j = a[1]; while not j.calls(1) and s.outcome == "": s.update(D)
	j.accept(1); s.update(D); check(j.helping(0), "Keine Hilfe"); a[2].lamps.append(-32.0)
	var high := Base.MOON + 12000.0; s.x = 0.0; s.y = high; s.vx = 200.0; s.vy = 5.0; s.throttle = 0.0; s.update(D); check(j.state == "" and "abgebrochen" in j.note and not a[2].over, "Abbruch: %s %s" % [j.state, j.note])
	check(a[2].result(s, null).size() == 1 and not a[2].hurt, "Schaden ohne Landung")
	# Kurz vor dem Boden verfällt ein Ruf, sonst käme jemand zu einem Schiff, das schon steht
	var b := approach("ebene", RandomNumberGenerator.new()); s = b[0]; while not b[1].calls(1) and s.outcome == "": s.update(D)
	while s.clearance() > Lights.LATE - 5.0 and s.outcome == "": s.update(D)
	check(b[1].state == "" and "Zu spät" in b[1].note, "Der Ruf bleibt stehen: %s" % b[1].state)
