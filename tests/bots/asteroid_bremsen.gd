extends "res://tests/bots/asteroid.gd"
## Einen gegriffenen Asteroiden nach Hause schieben. Der Bot sieht nur, was auch auf dem Schirm steht, und drückt ganze Tasten.

## Ein Mensch, der schiebt: dreht die Nase in die richtige Richtung, gibt Schub, solange sie passt, und lenkt gegen die schwere Seite.
class Tug:
	var late := 0.3         # so alt ist, was er sieht, in Sekunden
	var skew := 2.0         # so weit verschätzt er sich beim Winkel, in Grad
	var calm := true        # hält er erst die Drehung an und gibt nur so viel Schub, wie er lenken kann?
	var rng := RandomNumberGenerator.new()
	var seen: Array = []
	var way := 0.0
	var hands := true       # lenkt er überhaupt?
	var worst := 0.0        # so weit stand die Nase beim Schieben höchstens daneben

	func steer(s, r) -> void:
		var next: Dictionary = r.next_push(s); var off: float = r.aside(s) + rng.randfn() * skew * 0.2; var spin := rad_to_deg(r.load.rate)
		if next["way"] != way: way = next["way"]; seen.clear()
		seen.append([off, spin]); if seen.size() > int(late * 60.0): seen.pop_front()
		off = seen[0][0]; spin = seen[0][1]
		# So weit dreht es sich noch, bis Gegenlenken wirkt
		var stop: float = rad_to_deg(r.load.STEER / r.load.inertia(s)); var ahead := off + spin * (0.35 + late) + signf(spin) * spin * spin / (2.0 * stop)
		var edge := 1.5 if s.throttle > 0.0 else 3.0
		s.turn_input = signf(ahead) if hands and absf(ahead) > edge else 0.0
		var good: bool = next["way"] != 0.0 and next["now"] and absf(off) < (20.0 if s.throttle > 0.0 else 8.0) and (absf(spin) < 4.0 or s.throttle > 0.0)
		var want: float = (minf(1.0, r.load.most(s) * 0.75) if calm else 1.0) if good else 0.0
		s.throttle_input = 1.0 if want > s.throttle + 0.06 else -1.0 if want < s.throttle - 0.06 or want == 0.0 and s.throttle > 0.0 else 0.0
		if s.throttle > 0.1 and next["now"]: worst = maxf(worst, absf(r.aside(s)))

## Ein Schiff, dessen Klammern schon halten, an der Stelle spot des Rands (Winkel vom Asteroiden aus).
func held(c: Campaign, size: String, spot: float, p := 0, claims := false, stack := SHIP) -> Array:
	var a := near(c, size, 1.0, p, claims); var f = a[1].flight; var out: Vector2 = f.rock.normal(spot).rotated(f.turn); var tip: Vector2 = Vector2.from_angle(spot + f.turn) * f.rock.edge(spot)
	f.ang = (-out).angle(); var mid: Vector2 = tip + out * f.length * 0.5; f.x = mid.x; f.y = mid.y; f.om = f.spin; f.vx = -f.spin * mid.y; f.vy = f.spin * mid.x
	f._grab(); a[0].flags["asteroid"] = f.uid; a[0].throttle_input = 0.0; a[0]._step(D); check(a[0].flags.has("asteroid"), "Klammern halten nicht"); a[0].events.clear(); return a

func shove(a: Array) -> void:
	a[0].throttle_input = 1.0; a[0]._step(D); check(a[1].load != null and "asteroid_tow" in a[0].events, "Schieben beginnt nicht: %s" % [a[0].events])

## Schiebt bis nach Hause: [geschafft, Sekunden am Steuer, m/s verbraucht, größter Winkel daneben]
func bring(a: Array, tug: Tug, most := 600.0) -> Array:
	var s = a[0]; var r = a[1]; var t := 0.0; var before: float = s.delta_v(); var id: String = r.load.rock.id
	while r.load != null and s.outcome == "" and t < most:
		var next: Dictionary = r.next_push(s)
		if not next["now"] and s.thrust_now <= 0.0 and s.throttle <= 0.0 and absf(r.load.rate) < deg_to_rad(4.0) and r.skip(s):
			s.turn_input = 0.0; s.throttle_input = 0.0
			while s.skip_left > 0.0 and r.load != null: s.update(D)
			tug.seen.clear()
			continue
		tug.steer(s, r); s.update(D); t += D
	s.throttle_input = 0.0; s.turn_input = 0.0
	return [id in r.brought, t, before - s.delta_v() if r.load != null else 0.0, tug.worst]

## Acht Runden, jedes Mal ein anderer Brocken und eine andere Stelle: [geschafft, mittlere Zeit am Steuer, größter Winkel daneben]
func tugs(title: String, size: String, setup: Callable, most := 600.0) -> Array:
	var ok := 0; var secs: Array = []; var left := INF; var worst := 0.0
	for i in 8:
		var c := Campaign.new(i + 1); yard(c); var a := held(c, size, i * TAU / 8.0); shove(a); var tug := Tug.new(); tug.rng.seed = i; setup.call(tug)
		var out := bring(a, tug, most); ok += int(out[0]); secs.append(int(out[1])); worst = maxf(worst, out[3]); left = minf(left, a[0].delta_v())
		if out[0]: check(a[1].load == null and not a[0].flags.has("asteroid") and "asteroid_home" in a[0].events and a[0].outcome == "", "%s, %s: nach der Übergabe %s" % [title, size, a[0].events])
	secs.sort(); print("  %-12s %-7s %d von 8, am Steuer %d/%d/%d s, übrig ab %d m/s, größter Winkel %d°" % [title, size, ok, secs[0], secs[4], secs[-1], left, worst]); return [ok, secs[4], worst]

func slow(t: Tug) -> void: t.late = 0.6; t.skew = 5.0
func eager(t: Tug) -> void: t.calm = false
func idle(t: Tug) -> void: t.hands = false

## Allein geht jeder, der große dauert am längsten, und ohne Lenken wird es nichts.
func t_asteroid_bremsen() -> void:
	var secs := {}
	for size in SIZES:
		var r := tugs("geübt", size, func(_t): pass); check(r[0] == 8 and r[2] < 45.0, "Geübt, %s: %s" % [size, r]); secs[size] = r[1]
		r = tugs("langsam", size, slow); check(r[0] >= 7, "Langsam, %s: %s" % [size, r]); r = tugs("Vollgas", size, eager); check(r[0] >= 6, "Vollgas, %s: %s" % [size, r])
		r = tugs("lenkt nicht", size, idle, 150.0); check(r[0] == 0, "Ohne Lenken kommt er nach Hause, %s: %s" % [size, r])
	check(secs["klein"] * 1.5 < secs["gross"] and secs["klein"] < secs["selten"], "Die großen sind nicht mühsamer: %s" % secs); verdict("ASTEROID BREMSEN")

## Vom Boden bis zur Übergabe, mit dem Treibstoff einer gewöhnlichen Rakete. Danach die Abrechnung.
func t_asteroid_heimholen() -> void:
	for size in ["klein", "gross"]:
		var c := Campaign.new(1); var y := yard(c); var id: String = Asteroid.GOAL + size; var v := Half.new(); v.camp = c; v.mission = Mission.new(c, 0)
		var s = Ship.new(SHIP + ["trenner", "tank_l", "merkur"], {"computer": 3}); s.target = id
		for h in s.challenges.values(): h.begin(s, v)
		var r = s.challenges["asteroid"]; dock_flight(s, id); check(r.flight != null, "%s: nicht angekommen" % size); if r.flight == null: continue
		var out := fly([s, r, v], Hand.new()); check(out[0], "%s: nicht gegriffen" % size); s._step(D); var before: float = s.delta_v(); shove([s, r]); var with_it: float = s.delta_v(); out = bring([s, r], Tug.new())
		print("  %s: gegriffen mit %d m/s, mit ihm %d, nach der Übergabe %d, %d s am Steuer" % [size, before, with_it, s.delta_v(), out[1]]); check(out[0] and s.delta_v() > 80.0, "%s: nicht heimgebracht, %s" % [size, out])
		check(y.ore == 0 and r.brought == [size + "1"], "Zu früh gebucht: %s" % [r.brought]); s.outcome = "crash"; var money: int = c.team.money; var lines: Array = r.result(s, v)
		check(lines == [[Shipyard.ASTEROIDS[size]["name"] + " an der Werft", "%d Ladungen Erz" % Shipyard.ASTEROIDS[size]["ore"]]] and y.ore == Shipyard.ASTEROIDS[size]["ore"] and y.is_gone(size + "1") and c.team.money == money, "Abrechnung: %s" % [lines])
	# Der seltene bringt Geld, und jede Zeile stimmt mit dem Konto überein
	var c := Campaign.new(1); yard(c); var a := held(c, "selten", 0.0); shove(a); bring(a, Tug.new()); var had: int = c.team.money; var got: Array = a[1].result(a[0], a[2]); check(got.size() == 2 and got[1][1] == "+1200 €" and c.team.money == had + 1200, "Seltenes Erz: %s" % [got])
	verdict("ASTEROID HEIMHOLEN")

## Schub in diese Richtung ohne Zittern, nur um eine Bahn einzustellen.
func force(a: Array, way: float, until: Callable) -> void:
	var s = a[0]; a[1].load.wait = false
	for i in 60 * 200:
		if until.call(s.orbit()) or a[1].load == null: break
		s.throttle = 0.4; s.ang = atan2(s.vy * way, s.vx * way); a[1].load.rate = 0.0; s._step(D)
	s.throttle = 0.0; if a[1].load != null: s._step(D)

## Unterwegs loslassen, in die Luft geraten, aufhören: Jedes Mal ist klar, was aus dem Brocken wird, und es steht im Spielstand.
func t_asteroid_unterwegs() -> void:
	var c := Campaign.new(1); var y := yard(c); c.aloft = [0, 1].map(func(_p): return {"day": 0, "start": c.time, "items": [], "claims": []}); var a := held(c, "gross", 1.0, 0, true); var s = a[0]; var r = a[1]; var id := "asteroid_gross"
	# Wer vorwärts noch vom Aufsetzen hält, schiebt nicht los. Der Druck zum Losschieben ist noch kein Schub
	r.flight.free = false; s.throttle_input = 1.0; for i in 30: s.update(D)
	check(r.load == null, "Schiebt von selbst los"); s.throttle_input = 0.0; s.update(D); s.throttle_input = 1.0; for i in 30: s.update(D)
	check(r.load != null and s.throttle == 0.0 and s.busy == null and not id in s.targets and s.target == "shipyard" and not r.wants(s, id) and r.quiet(s, "shipyard"), "Schieben beginnt falsch: %s %s" % [s.throttle, s.target])
	s.throttle_input = 0.0; s.update(D); s.throttle_input = 1.0; for i in 30: s.update(D)
	check(s.throttle > 0.5 and s.thrust_now > 0.0, "Kein Schub"); var light: float = Parts.total_mass(s.segs) - 8.0; check(light > 1.0 and light < 6.0, "Der Brocken wiegt nichts: %.1f t" % (light + 8.0))
	# Beide drehen sich um den gemeinsamen Schwerpunkt, der bleibt auf seiner Bahn
	s.throttle_input = 0.0; s.throttle = 0.0; s._step(D); var mid := func() -> Vector2: var m: Vector2 = (r.load.middle(s) + Vector2(r.load.long(s), 0.0)).rotated(s.ang); var t: Array = Ship.target_state(id, s.now()); return Vector2(s.x + m.x - t[0], s.y + m.y - t[1])
	r.load.rate = 0.5; var from: Vector2 = mid.call(); var o: Array = s.orbit(); for i in 120: s._step(D)
	check(mid.call().distance_to(from) < 3.0 and absf(s.orbit()[0] - o[0]) < 30.0, "Die Drehung verschiebt den Schwerpunkt: %s" % [mid.call() - from]); check(absf(angle_difference(s.ang, atan2(s.y, s.x))) > 0.2, "Es dreht sich nichts")
	# Die Lagehilfe lenkt nicht mit, und im Zeitraffer ruht die Drehung nur
	s.sas = 2; for i in 10: s._step(D)
	check(s.sas == 0 and r.load.rate > 0.4, "Die Lagehilfe hilft beim Schieben"); check(r.skip(s) or r.next_stop(s).is_empty(), "Vorspulen"); s.skip_left = 0.0; check(s.dock_plan().is_empty() and s.nav_plan()[0] == "Erst die Drehung anhalten", "Ansage: %s" % [s.nav_plan()])
	# Auf halbem Weg loslassen: Er kreist auf der mittleren Höhe weiter, für beide, auch nach dem Speichern
	force(a, -1.0, func(q): return q[1] < 108000.0); o = s.orbit(); check(o[1] < 108500.0 and o[0] > 140000.0, "Bahn vor dem Loslassen: %s" % [o]); s.events.clear(); r.let_go(s); var want: float = (o[0] + o[1]) * 0.5
	check(r.load == null and "asteroid_moved" in s.events and s.target == id and id in s.targets and not s.flags.has("asteroid") and absf(Parts.total_mass(s.segs) - light) < 1.5, "Losgelassen: %s" % [s.events]); check(absf(Ship.TARGETS[id]["r"] - 100000.0 - want) < 1.0 and s.target_relative(id)[4] < 0.6 * (o[0] - o[1]), "Neue Bahn: %s statt %d, %s" % [Ship.TARGETS[id], want, s.target_relative(id)])
	for i in 60: s._step(D)
	# Startet der andere, solange dieser noch fliegt, bleibt der Asteroid auf der neuen Bahn. Ein freier kommt dorthin, wo er laut Werft ist
	var now: Dictionary = Ship.TARGETS[id].duplicate(); Ship.TARGETS["asteroid_klein"]["r"] = 1.0; near(c, "klein", 1.0, 1); check(Ship.TARGETS[id] == now and Ship.TARGETS["asteroid_klein"]["r"] == Asteroid.GOALS["asteroid_klein"]["r"], "Der zweite Start versetzt ihn: %s" % [Ship.TARGETS[id]])
	check(y.drift.is_empty() and c.claimed_by("gross1") == 0, "Schon im Flug gebucht"); s.outcome = "recovered"; var lines: Array = r.result(s, a[2]); check(lines == [["Großer Asteroid", "kreist jetzt in %d km Höhe" % roundi(want / 1000.0)]] and y.ore == 0, "Abrechnung: %s" % [lines])
	var old: Dictionary = Ship.TARGETS[id].duplicate(); Ship.TARGETS[id] = Asteroid.GOALS[id]; var copy = Campaign.new(9); copy.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); var b := near(copy, "gross", 1.0)
	check(is_equal_approx(Ship.TARGETS[id]["r"], old["r"]) and is_equal_approx(Ship.TARGETS[id]["start"], old["start"]) and Ship.TARGETS[id]["name"] == "Asteroid L" and b[1].flight != null, "Nach dem Laden: %s" % [Ship.TARGETS[id]])
	# Von dort geht es weiter nach Hause
	b = held(copy, "gross", 2.0); shove(b); check(bring(b, Tug.new())[0], "Der zweite Anlauf misslingt"); near(Campaign.new(9), "klein", 1.0); 
	# Alte Spielstände kennen das alles nicht
	var before: Dictionary = c.team.projects["shipyard"].to_dict(); before.erase("drift"); var plain := Shipyard.new(); plain.from_dict(JSON.parse_string(JSON.stringify(before))); check(plain.drift == {} and plain.asteroids(c).size() == 3, "Alter Stand: %s" % [plain.drift])
	# Nur gegriffen und gleich wieder los: Es ändert sich nichts
	c = Campaign.new(1); y = yard(c); a = held(c, "klein", 1.0); shove(a); a[1].let_go(a[0]); check(a[0].events[-1] == "asteroid_off" and a[1].result(a[0], a[2]) == [] and y.drift.is_empty(), "Ohne Schub bewegt: %s" % [a[0].events])
	# In die Luft geschoben ist er weg, und auch wer ihn auf so eine Bahn loslässt, verliert ihn. Das Schiff fliegt weiter
	for early in [true, false]:
		c = Campaign.new(1); y = yard(c); a = held(c, "klein", 1.0); s = a[0]; r = a[1]; shove(a); force(a, -1.0, func(q): return q[1] < 5000.0); check(r.load != null, "Zu früh verloren")
		if early: r.let_go(s)
		else: for i in 4000: if r.load != null: s._step(0.25)
		check(r.load == null and "asteroid_burned" in s.events and s.outcome == "" and not r.rocks.has("asteroid_klein") and not "asteroid_klein" in s.targets, "In der Luft: %s" % [s.events]); check(r.result(s, a[2]) == [["Kleiner Asteroid", "verloren"]] and y.is_gone("klein1") and y.ore == 0 and y.asteroids(c).size() == 2, "Verloren: %s" % [y.drift])
		var late := near(c, "gross", 1.0); check(not "asteroid_klein" in late[0].targets, "Der verlorene ist noch ein Ziel"); copy = Shipyard.new(); copy.from_dict(JSON.parse_string(JSON.stringify(y.to_dict()))); check(copy.is_gone("klein1"), "Nach dem Laden ist er wieder da")
	# Wer den Flug mittendrin beendet, lässt dabei los
	c = Campaign.new(1); y = yard(c); a = held(c, "klein", 1.0); shove(a); force(a, -1.0, func(q): return q[1] < 120000.0); a[0].outcome = "abort"; check(a[1].result(a[0], a[2])[0][1].begins_with("kreist jetzt in 12") and y.drift.has("klein1"), "Abgebrochen: %s" % [y.drift])
	y.week(c, {}, [], []); check(y.drift.is_empty(), "Alte Bahnen bleiben liegen")
	# Im Simulator lässt sich alles üben, und nichts davon zählt
	c = Campaign.new(1); y = yard(c); a = held(c, "klein", 1.0); a[1].real = false; var orbit_was: float = Ship.TARGETS["asteroid_klein"]["r"]; shove(a); force(a, -1.0, func(q): return q[1] < 120000.0); a[1].let_go(a[0]); check(Ship.TARGETS["asteroid_klein"]["r"] == orbit_was and a[1].result(a[0], a[2]) == [], "Der Simulator verschiebt ihn")
	var gone: WeakRef = weakref(a[0]); a.clear(); b.clear(); s = null; r = null; mid = Callable(); check(gone.get_ref() == null, "Das Schiff bleibt im Speicher"); verdict("ASTEROID UNTERWEGS")
