extends "res://tests/bots/helfer.gd"
## Fragt das Schiff jede Funktion einer Herausforderung, und wirkt die Antwort? Dazu eine erfundene, tests/attrappen/sturm.gd.
const Challenges = preload("res://scripts/challenges/index.gd")
const Sturm = preload("res://tests/attrappen/sturm.gd")

func _ship() -> Ship:
	var s := Ship.new(["kapsel", "tank_m", "funke"], {"computer": 3}); s.grounded = false; s.throttle = 0.0; s.heat_proof = true; return s

func t_herausforderungen() -> void:
	var plain := _ship(); check(not plain.challenges.has("sturm"), "Der Sturm ist schon da")
	Challenges.scripts["sturm"] = Sturm; Challenges.with_goals(Ship.TARGETS)
	var s := _ship(); var h = s.challenges["sturm"]; h.begin(s, {"hold": 1.0}); check(s.challenges["sturm"] != _ship().challenges["sturm"], "Zwei Schiffe teilen sich ein Objekt")
	# Freier Flug: schieben, lenken, heizen, ansagen
	for k in [plain, s]: k.x = 0.0; k.y = 150000.0; k.vx = 808.0; k.turn_input = 1.0
	for i in 60: plain._step(D); s._step(D)
	check(absf(s.vx - plain.vx - 0.5) < 0.01, "push() wirkt nicht: %f" % (s.vx - plain.vx)); check(absf(s.om) < absf(plain.om) - 0.1, "steer() wirkt nicht"); check(s.heat > 0.008 and plain.heat == 0.0, "warmth() wirkt nicht: %f" % s.heat)
	s.predict(); check(s.event_list.any(func(e): return e[0] == "Sturm") and s.nav_plan()[0] == "Sturm", "marks() oder plan() fehlt"); check(h.calls.has("neu") and not h.calls.has("trifft"), "forecast() bei freier Bahn: %s" % h.calls)
	s.predict(); s.sas = 0; check(s.target_relative("sturm").size() == 6 and Ship.TARGETS["sturm"]["name"] == "Sturm", "GOALS fehlen in der Liste der Ziele")
	# Am Ziel übernimmt sie den Flug, auch beim Vorspulen steht der Zeitraffer still
	var at: Array = Ship.target_state("sturm", s.now()); s.x = at[0] + 500.0; s.y = at[1]; s.vx = at[2]; s.vy = at[3]; s.target = "sturm"; var seen := [0]; s.on_step = func(_dt): seen[0] += 1
	s._step(D); check(s.busy == h and s.up_angle() == 1.25 and not s.can_warp() and s.flags.has("sturm"), "arrive() übernimmt nicht"); seen[0] = 0; var before: float = s.t; var guard := 0
	while s.busy != null and guard < 200: s._step(D); guard += 1
	check(seen[0] == guard and absf(s.t - before - guard * D) < 0.001 and guard in [60, 61], "step(): %d Schritte, %d Prüfungen" % [guard, seen[0]]); check(s.dock_plan().is_empty(), "quiet() wirkt nicht")
	# Boden: höher, schräg, und der Flug geht danach weiter
	s.x = 0.0; s.y = 100031.0; s.vx = 0.0; s.vy = -3.0; s.om = 0.0; s.ang = PI / 2.0; s.turn_input = 0.0
	guard = 0
	while not s.grounded and s.outcome == "" and guard < 300: s._step(D); guard += 1
	check(s.grounded and s.outcome == "" and absf(s.altitude() - 30.0) < 0.1 and absf(s.ang - PI / 2.0 - 0.1) < 0.01, "ground(), slope() oder landed(): %s %f %f" % [s.outcome, s.altitude(), s.ang])
	s.grounded = false; s.y = 100020.0; s.vy = -1.0; s._step(D); check(h.calls.has("wall") and s.outcome == "", "wall() kommt nicht dran")
	s.y = 100900.0; s.x = 0.0; s.vx = 0.0; s.vy = 0.0; s.predict(); check(h.calls.has("trifft"), "forecast() ohne Aufschlag")
	# Auftrag, Verlust, Abrechnung
	var m := Mission.new(Campaign.new(1), 0); check(m._check({"id": "x", "type": "sturm"}, s, D) and not m._check({"id": "x", "type": "unbekannt"}, s, D), "fulfils() wirkt nicht")
	s.y = 150000.0; s.t = 501.0; s._step(D); check(s.outcome == "crash", "check() entscheidet nichts")
	for k in ["begin", "push", "steer", "warmth", "check", "slope", "landed", "step"]: check(h.calls.has(k), "%s() wird nie gefragt" % k)
	Challenges.scripts.erase("sturm"); Ship.TARGETS.erase("sturm")
	# Schiff und Herausforderungen dürfen sich nicht gegenseitig im Speicher halten
	var gone: WeakRef = weakref(_ship()); check(gone.get_ref() == null, "Das Schiff bleibt im Speicher"); basis_schnell(); verdict("HERAUSFORDERUNGEN")

## Auch wer sehr schnell flach über die Ebene fliegt, trifft das Modul, das im Weg steht.
func basis_schnell() -> void:
	var up: float = Base.SITES["ebene"]["angle"]; var floor_at := Base.height("ebene", -40.0)
	for v in [100.0, 370.0, 900.0, 2400.0]:
		for i in 12:
			var s := _ship(); s.body = 1; s.site = "ebene"; s.moon = func(): return {"open": true, "boxes": [Vector2(-40.0, floor_at + 3.0)], "tank": 50}
			var a := up + (120.0 + i * 1.7) / 25000.0; var r := 25000.0 + floor_at + 2.0; s.x = cos(a) * r; s.y = sin(a) * r; s.vx = sin(a) * v; s.vy = -cos(a) * v; var n := 0
			while s.outcome == "" and s.site_gap() < 100.0 and n < 300: s._step(D); n += 1
			check(s.flags.has("hit_base"), "Mit %d m/s durch das Modul geflogen (%d)" % [v, i])
