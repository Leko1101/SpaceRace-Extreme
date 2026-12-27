extends "res://tests/bots/helfer.gd"
## Taumelnde Asteroiden greifen, nur mit den Eingaben, die auch Spieler haben: Schub, Drehen, Schieben und das Mitdrehen.
const Shipyard = preload("res://scripts/projects/shipyard.gd")
const Asteroid = preload("res://scripts/challenges/asteroid.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const Lang = preload("res://scripts/lang.gd")
const SHIP := ["kapsel", "schirm", "tank_m", "luna"]
const NAME := 129.0      # so viel Platz haben das Wort „Ziel“ und der Name im Flug zusammen
const SIZES := ["klein", "gross", "selten"]

## Was die Herausforderung von einer Bildschirmhälfte braucht.
class Half:
	var camp
	var mission
	var joint = null
	var player := 0
	var pilot := ""
	var simulation := false

## Ein Mensch am Steuer: schaut hin, drückt kurz, wartet ab. Jede Taste ganz oder gar nicht.
class Hand:
	var late := 0.3        # Pause zwischen Hinschauen und Drücken, in Sekunden
	var slip := 0.04       # so weit verschätzt er sich beim Tempo, in m/s
	var skew := 2.0        # und bei der Schieflage, in Grad
	var pace := 0.35       # Tempo auf den letzten Metern
	var haste := 1.0       # Eile auf dem Weg dorthin
	var follow := true     # die Lagehilfe dreht mit, sobald er nah ist
	var swing := true      # zieht er mit der Drehung mit?
	var rng := RandomNumberGenerator.new()
	var think := 0.0
	var left := {"rot": 0.0, "side": 0.0, "push": 0.0}
	var way := {"rot": 0.0, "side": 0.0, "push": 0.0}

	func steer(s, f, dt: float) -> void:
		f.follow = follow and f.reading()["gap"] < 14.0; think -= dt
		for k in left: left[k] = maxf(0.0, left[k] - dt)
		if think <= 0.0: _look(f)
		s.strafe = left["rot"] <= 0.0
		s.throttle_input = way["push"] if left["push"] > 0.0 else 0.0
		s.turn_input = (way["side"] if left["side"] > 0.0 else 0.0) if s.strafe else way["rot"]

	func _press(k: String, amount: float, secs: float, least: float) -> void:
		way[k] = signf(amount); left[k] = minf(secs, 1.5) if absf(amount) > least else 0.0

	func _look(f) -> void:
		var r: Dictionary = f.reading(); var nose := Vector2.from_angle(f.ang); var tilt: float = deg_to_rad(r["tilt"] + rng.randfn() * skew); think = late
		if absf(tilt) > deg_to_rad(5.0): _press("rot", tilt, sqrt(absf(tilt) / f.TURN), 0.0); think += left["rot"]
		# Erst geradeaus heran, auf den letzten Metern so schnell wie der Rand unter der Nase. Schief wird gewartet
		var spin: float = f.spin * clampf((14.0 - r["gap"]) / 6.0, 0.0, 1.0) if swing else 0.0; var in_line: bool = absf(tilt) < deg_to_rad(9.0) or r["gap"] > 8.0
		var want: Vector2 = Vector2(-spin * f.y, spin * f.x) + nose * (clampf(r["gap"] * 0.08 * haste, pace, 3.0) if in_line else -0.1)
		var push: Vector2 = want - Vector2(f.vx, f.vy) + Vector2(rng.randfn(), rng.randfn()) * slip
		_press("push", push.dot(nose), absf(push.dot(nose)) / f.PUSH, 0.05); _press("side", push.dot(nose.orthogonal()), absf(push.dot(nose.orthogonal())) / f.SIDE, 0.05)

func yard(c: Campaign) -> Shipyard:
	var y: Shipyard = c.team.projects["shipyard"]; y.start(c, "industrie", 0); y.rare_week = c.week; return y

## Ein Schiff kurz vor dem Asteroiden, aus der Richtung from: [Schiff, Herausforderung, Hälfte]
func near(c: Campaign, size: String, from: float, p := 0, claims := false) -> Array:
	var id := Asteroid.GOAL + size; var s = Ship.new(SHIP, {"computer": 3}); s.epoch = c.time + 1000.0 + from * 50.0; s.grounded = false; s.ignited = true; s.throttle = 0.0; s.max_alt = 90000.0; s.heat_proof = true; s.target = id
	var v := Half.new(); v.camp = c; v.mission = Mission.new(c, p); v.player = p
	for h in s.challenges.values(): h.begin(s, v)
	if claims: s.claim = func(what: String) -> bool: return c.claim(p, what)
	beside(s, id, from); return [s, s.challenges["asteroid"], v]

func beside(s, id: String, from: float, far := 1000.0) -> void:
	var at: Array = Ship.target_state(id, s.now()); s.x = at[0] + cos(from) * far; s.y = at[1] + sin(from) * far; s.vx = at[2] - cos(from) * 5.0; s.vy = at[3] - sin(from) * 5.0
	for i in 2: s._step(D)

## Fliegt, bis die Klammern halten: [geschafft, Sekunden, Gas übrig, Aufsetzer, die nicht hielten]
func fly(a: Array, hand: Hand, most := 300.0) -> Array:
	var s = a[0]; var f = a[1].flight; var t := 0.0; var bumps := 0
	while not f.docked and s.outcome == "" and t < most:
		hand.steer(s, f, D); s.update(D); t += D; bumps += s.events.count("asteroid_bump"); s.events.erase("asteroid_bump")
	s.throttle_input = 0.0; s.turn_input = 0.0; s.strafe = false
	return [f.docked, t, f.gas / f.GAS, bumps]

## Aus acht Richtungen und jedes Mal ein anderer Brocken: [geschafft, gerammt, mittlere Zeit, wenigstes Gas, vergebliche Aufsetzer]
func series(title: String, size: String, setup: Callable, most := 300.0, n := 8) -> Array:
	var ok := 0; var crash := 0; var secs: Array = []; var gas := 1.0; var bumps := 0
	for i in n:
		var c := Campaign.new(i + 1); yard(c); var a := near(c, size, i * TAU / n + 0.2); check(a[1].flight != null and a[0].busy == a[1], "%s: kein Anflug" % title)
		if a[1].flight == null: continue
		var hand := Hand.new(); hand.rng.seed = i; setup.call(hand); var out := fly(a, hand, most); ok += int(out[0]); crash += int(a[0].outcome == "crash"); secs.append(int(out[1])); gas = minf(gas, out[2]); bumps += out[3]
	secs.sort(); print("  %-28s %-7s %d von %d, gerammt %d, Zeit %d/%d/%d s, Gas übrig %d %%, abgeprallt %d" % [title, size, ok, n, crash, secs[0], secs[n / 2], secs[-1], int(gas * 100.0), bumps])
	return [ok, crash, secs[n / 2], gas, bumps]

func clumsy(h: Hand) -> void: h.late = 0.6; h.slip = 0.08; h.skew = 4.0
func hasty(h: Hand) -> void: h.late = 0.7; h.slip = 0.15; h.pace = 0.9; h.haste = 2.0
func still(h: Hand) -> void: h.swing = false

## Allein geht jeder, und je größer, desto mühsamer. Beim kleinen reicht Geduld, die anderen halten meist nur, wenn man mitzieht.
func t_asteroid_greifen() -> void:
	for size in SIZES:
		var r := series("geübt", size, func(_h): pass); check(r[0] == 8 and r[1] == 0 and r[3] > 0.2, "Geübt, %s: %s" % [size, r])
		r = series("ohne Mitdrehen", size, func(h): h.follow = false); check(r[0] >= 6 and r[1] == 0, "Ohne Mitdrehen, %s: %s" % [size, r])
		r = series("hastig", size, hasty); check(r[0] >= 5, "Hastig, %s: %s" % [size, r])
	for k in [["klein", 7], ["gross", 6], ["selten", 2]]:
		var r := series("ungenau und langsam", k[0], clumsy); check(r[0] >= k[1] and r[1] == 0, "Ungenau, %s: %s" % [k[0], r])
	for k in [["gross", 4], ["selten", 4]]:
		var r := series("zieht nicht mit", k[0], still, 150.0); check(r[0] <= k[1] and r[4] >= 20, "Ohne Mitziehen geht es zu leicht, %s: %s" % [k[0], r])
	series("zieht nicht mit", "klein", still, 150.0)      # der kleine dreht so langsam, dass Geduld reicht
	verdict("ASTEROID GREIFEN")

## Festhalten, mittaumeln, loslassen, wiederkommen. Dazu wer ihn haben darf und was ohne Werft oder nach dem Abliefern gilt.
func t_asteroid_loslassen() -> void:
	var c := Campaign.new(1); var plain := Half.new(); plain.camp = c; var s = Ship.new(SHIP, {}); s.challenges["asteroid"].begin(s, plain)
	check(s.targets == ["mond", "station", "wrack"] and not SIZES.any(func(k): return s.challenges["asteroid"].wants(s, Asteroid.GOAL + k)), "Ohne Werft gibt es Ziele: %s" % [s.targets])
	c.aloft = [0, 1].map(func(_p): return {"day": 0, "start": c.time, "items": [], "claims": []})
	var y := yard(c); y.rare_week = 0; var a := near(c, "gross", 1.0, 0, true); check(a[0].targets.filter(func(id): return id.begins_with(Asteroid.GOAL)) == ["asteroid_klein", "asteroid_gross"], "Ziele ohne den seltenen: %s" % [a[0].targets])
	s = a[0]; var r = a[1]; check("asteroid_near" in s.events and r.up(s) == s.up_angle() and not s.can_warp(), "Anflug nicht gemeldet"); s.events.clear()
	check(c.claimed_by(r.rocks["asteroid_gross"].id) == 0, "Der Asteroid ist nicht vergeben"); var out := fly(a, Hand.new()); check(out[0] and s.events.has("asteroid_grabbed") and s.flags.get("asteroid") == r.flight.uid, "Nicht gegriffen: %s %s" % [out, s.events])
	# Das Schiff wandert mit dem Rand mit, die Nase bleibt an ihrer Stelle, und die Lage folgt weiter der Weltzeit
	var f = r.flight; var where: Vector2 = f.tip().rotated(-f.turn); s.throttle_input = 1.0
	for i in 60 * 30: s._step(D)
	check(f.docked and f.tip().rotated(-f.turn).distance_to(where) < 0.001 and f.reading()["speed"] < 0.001 and absf(angle_difference(f.turn, f.rock.turn(s.now()))) < 0.001, "Das Schiff rutscht: %s" % [f.reading()])
	# Wer beim Aufsetzen noch rückwärts drückt, hält trotzdem fest. Erst ein neuer Druck lässt los
	f.free = false; s.throttle_input = -1.0; s._step(D); check(r.flight != null, "Lässt sofort wieder los"); s.throttle_input = 0.0; s._step(D); s.throttle_input = -1.0; s._step(D)
	check(r.flight == null and s.busy == null and "asteroid_off" in s.events and not s.flags.has("asteroid"), "Loslassen geht nicht"); s.throttle_input = 0.0; s.throttle = 0.0
	for i in 60 * 30: s._step(D)
	check(r.flight == null and s.outcome == "" and s.target_relative("asteroid_gross")[4] > 20.0 and s.dock_plan().is_empty(), "Treibt nicht weg: %s" % [s.target_relative("asteroid_gross")])
	# Die andere Person kommt zu spät, darf aber zum kleinen. Nach dem Wegfliegen geht es für die erste wieder
	var b := near(c, "gross", 2.0, 1, true); check(b[1].flight == null and b[0].events == ["asteroid_taken"] and b[0].busy == null, "Zwei am selben Asteroiden: %s" % [b[0].events]); for i in 60: b[0]._step(D)
	check(b[0].events.size() == 1, "Meldet es dauernd: %s" % [b[0].events]); beside(b[0], "asteroid_klein", 1.0); check(b[1].flight != null, "Der kleine ist auch weg")
	beside(s, "asteroid_gross", 2.0, 9000.0); beside(s, "asteroid_gross", 2.0); check(r.flight != null, "Kein zweiter Anlauf")
	# Abgeliefert ist er weg, auch für den, der schon unterwegs ist
	c.aloft[0] = {}; b = near(c, "klein", 1.0); b[1].take_over(b[0], null); y.bring_in(c, 0, b[1].rocks["asteroid_klein"].id); beside(b[0], "asteroid_klein", 1.0); check(b[1].flight == null and not "asteroid_klein" in b[0].targets and b[0].target == "mond", "Einen gefangenen Asteroiden gibt es noch einmal: %s" % [b[0].targets])
	check(not "asteroid_klein" in near(c, "gross", 1.0)[0].targets, "Der gefangene ist noch ein Ziel"); check(b[1].result(b[0], b[2]) == [], "Zeilen ohne Fang")
	var gone: WeakRef = weakref(a[0]); a.clear(); s = null; r = null; f = null; check(gone.get_ref() == null, "Das Schiff bleibt im Speicher")
	verdict("ASTEROID LOSLASSEN")

## Rammen, prallen, danebenfliegen. Durch den Brocken kommt niemand, und seine Form hängt nur an der Kennung.
func t_asteroid_brocken() -> void:
	for seed_value in 6:
		var c := Campaign.new(seed_value + 1); var y := yard(c)
		for k in y.asteroids(c):
			var one := Asteroid.Rock.new(k); var two := Asteroid.Rock.new(k); var line := one.outline(90); check(line == two.outline(90) and one.turn(500.0) == two.turn(500.0) and line == Asteroid.Rock.caught(c, k["id"]).outline(90), "%s sieht jedes Mal anders aus" % k["id"])
			var far := 0.0; var close := INF; var lean := 0.0
			for i in line.size():
				far = maxf(far, line[i].length()); close = minf(close, line[i].length()); var n := one.normal(TAU * i / 90.0); var along: Vector2 = line[(i + 1) % 90] - line[(i + 89) % 90]
				check(absf(n.dot(along.normalized())) < 0.05 and n.dot(line[i]) > 0.0, "%s: Die Senkrechte stimmt nicht bei %d" % [k["id"], i]); lean = maxf(lean, absf(rad_to_deg(n.angle_to(line[i]))))
			check(close > k["radius"] * 0.7 and far < k["radius"] * 1.3 and far - close > k["radius"] * 0.05 and lean < 40.0, "%s: von %.1f bis %.1f m, Hang %d°" % [k["id"], close, far, lean]); check(is_equal_approx(absf(one.spin), deg_to_rad(k["turn"])), "%s dreht falsch" % k["id"])
	for size in SIZES:
		for v in [9.0, 2.0]:
			for i in 8:
				var c := Campaign.new(i + 1); yard(c); var a := near(c, size, i * TAU / 8.0); var s = a[0]; var f = a[1].flight; var way: Vector2 = Vector2(-f.x, -f.y).normalized() * v; f.vx = way.x; f.vy = way.y; var deepest := INF
				for n in 60 * 60: if s.outcome == "" and not f.docked: s._step(D); deepest = minf(deepest, f.reading()["gap"])
				check(s.outcome == ("crash" if v > 4.0 else ""), "%s mit %s m/s aus %d: „%s“" % [size, v, i, s.outcome]); check(deepest > -0.4, "%.1f m tief im Asteroiden" % -deepest)
				if v > 4.0: check(a[1].loss(s)[0] == "Asteroid gerammt" and s.impact_speed > 4.0, "Grund: %s" % [a[1].loss(s)])
	# Warum es nicht hält, sagt der Anflug vorher und nachher
	var c := Campaign.new(1); yard(c); var a := near(c, "klein", 0.0); var f = a[1].flight; var out: Vector2 = f.rock.normal(-f.turn).rotated(f.turn); f.ang = (-out).angle(); f.vx = 0.0; f.vy = 0.0
	var stand: Dictionary = f.reading(); check(stand["gap"] > 60.0 and absf(stand["speed"] - f.rock.edge(-f.turn) * absf(f.spin)) < 0.1, "Stillstand 80 m weit weg wird als %.1f m/s angezeigt" % stand["speed"])
	var p: Vector2 = Vector2.from_angle(f.tip().angle()) * f.rock.edge(f.tip().angle() - f.turn); var still_there := Vector2(-f.spin * p.y, f.spin * p.x); f.vx = still_there.x; f.vy = still_there.y; var was: String = f.problem()
	f.vx -= out.x; f.vy -= out.y; var fast: String = f.problem(); f.vx = still_there.x + out.orthogonal().x * 0.5; f.vy = still_there.y + out.orthogonal().y * 0.5; check(fast == "schnell" and f.problem() == "rutscht", "Gründe: „%s“, „%s“, „%s“" % [was, fast, f.problem()])
	var before := Lang.now
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for g in Asteroid.GOALS.values(): check(W.text_width("Startfenster %s" % g["name"], Style.SMALL) <= 300.0 and W.text_width("Ziel", Style.SMALL) + W.text_width(g["name"], Style.SMALL) <= NAME, "%s: Name zu lang: %s, %d px" % [lang, g["name"], W.text_width(g["name"], Style.SMALL)])
		for q in ["Asteroid Erz", "Asteroid gerammt", "Asteroid gerammt am Asteroiden"]: check(lang == "de" or Lang.t(q) != q, "%s: „%s“ fehlt" % [lang, q])
	Lang.choose(before); verdict("ASTEROID BROCKEN")

## Vom Boden bis an den Asteroiden, mit seiner Bahn als Ziel.
func t_asteroid_flug() -> void:
	for size in ["klein", "gross"]:
		var c := Campaign.new(1); yard(c); var id: String = Asteroid.GOAL + size; var v := Half.new(); v.camp = c; v.mission = Mission.new(c, 0)
		var s = Ship.new(SHIP + ["trenner", "tank_l", "merkur"], {"computer": 3}); s.target = id
		for h in s.challenges.values(): h.begin(s, v)
		var goal: float = Ship.TARGETS[id]["r"]; check(orbit(s, 27000.0, 13000.0), "%s: kein Orbit" % size); print("  ", skip(s, "Startfenster"))
		while s.delta_v() > 0 and s.orbit()[0] <= goal - 92000.0:
			if s.orbit()[0] > goal - 100500.0 and pred(s) < 1500.0: break
			burn(s, atan2(s.vy, s.vx))
		off(s); print("  %s: Annäherung %d m, %s" % [size, pred(s), skip(s, "Ann")])
		for i in 60 * 400:
			if s.challenges["asteroid"].flight != null or s.outcome != "": break
			s.sas = 6; var p: Array = s.dock_phase(); s.throttle = 0.0 if p.is_empty() or p[0] in ["fertig", "warten"] else 1.0 if p[0] == "bremsen" else 0.3; frame(s, i)
		check(s.challenges["asteroid"].flight != null, "%s: nicht angekommen, %s" % [size, s.target_relative(id)])
		if s.challenges["asteroid"].flight == null: continue
		var out := fly([s, s.challenges["asteroid"], v], Hand.new()); check(out[0], "%s: nicht gegriffen, %s" % [size, out]); print("  %s gegriffen nach %d s Anflug, noch %d m/s im Tank" % [size, out[1], s.delta_v()])
	verdict("ASTEROID FLUG")
