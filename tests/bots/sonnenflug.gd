extends "res://tests/bots/helfer.gd"
## Flug nah an die Sonne: im Schatten des eigenen Hecks bleiben, in kurzen Stücken beschleunigen, und was passiert, wenn man nicht aufpasst.
## Der Bot hat dieselben Eingaben wie ein Mensch: Lage, Lenken, Schub und Vorspulen.
const Swarm = preload("res://scripts/projects/swarm.gd")
const Sun = preload("res://scripts/challenges/sun.gd")
const Bodies = preload("res://scripts/bodies.gd")
const Fern = preload("res://tests/bots/fernflug.gd")
const SHIELDED := ["kapsel", "schirm", "hitzeschild", "modul", "tank_l", "luna"]
const BARE := ["kapsel", "schirm", "modul", "tank_l", "luna"]

## Ein Schiff weit vor der Sonne, der tiefste Punkt seiner Bahn liegt low Meter von ihrem Mittelpunkt. An Bord ist eine Gruppe Spiegel.
func arrive(stack: Array, low: float, from := 4.0e7) -> Ship:
	camp = Campaign.new(3); var swarm: Swarm = camp.team.projects["swarm"]; swarm.start(camp, "forschung", 0)
	var uid := swarm.add("spiegel", Vector2i(3, 0)); swarm.find(uid)["state"] = "bereit"; swarm.register(swarm.find(uid))
	var s: Ship = make(stack.map(func(id: String) -> String: return uid if id == "modul" else id), {"computer": 3})[0]
	s.challenges["sun"].active = true; s.targets.append("sonne"); s.target = "sonne"
	s.grounded = false; s.ignited = true; s.max_alt = 90000.0; s.body = Bodies.SONNE; s.throttle = 0.0; s.epoch = 1000.0
	var mu := Bodies.mu(Bodies.SONNE); var high := 6.0e7; var energy := -mu / (low + high); var v := sqrt(2.0 * (energy + mu / from)); var side := low * sqrt(2.0 * (energy + mu / low)) / from
	s.x = from; s.y = 0.0; s.vx = -sqrt(v * v - side * side); s.vy = -side; s.ang = s.up_angle()
	return s

func say(s, what: String) -> void: print("  %s: %d km, %d m/s, dv %d, Hitze %.2f, höchstens %.2f, Spiegel %.2f, Tag %.1f, %s" % [what, s.altitude() / 1000.0, s.speed(), s.delta_v(), s.heat, s.max_heat, s.challenges["sun"].whole, s.t / 3600.0, s.nav_plan()])

func wait(s, n: int) -> void:
	for i in n: if s.outcome == "": frame(s, i)

## Beschleunigt um dv in Flugrichtung und dreht sich nach jedem Stück in den Schatten zurück, sobald die Ansage knapp wird. Gibt die Zahl der Stücke zurück.
func pieces(s, dv: float, careful := 2.0) -> int:
	var sun = s.challenges["sun"]; var goal: float = s.delta_v() - dv; var out := 0; var n := 0
	while s.outcome == "" and s.delta_v() > goal and n < 60 * 1500:
		out += 1; s.sas = 1
		while s.outcome == "" and sun.spare(s) > careful - 2.0 and s.delta_v() > goal:
			s.throttle_input = 1.0 if absf(angle_difference(s.ang, atan2(s.vy, s.vx))) < 0.15 else -1.0; n += 1; frame(s, n)
		s.sas = 3; s.throttle_input = -1.0
		while s.outcome == "" and (s.heat > sun.goal(s.radius(), sun.shade(s)) + 0.05 or Sun.lit(s) > 0.5) and n < 60 * 1500: n += 1; frame(s, n)
		s.throttle_input = 0.0
	return out

## Hitze nach Abstand und Lage, unabhängig davon, wie lang die Schritte beim Vorspulen sind.
func t_sonnenflug_hitze() -> void:
	print("  Abstand  voll  hinter Schild  hinter Triebwerk  Sekunden bis Spiegel und Schiff")
	var last := 0.0
	for r: float in [2.4e7, 1.9e7, 1.56e7, 1.2e7, 1.0e7, 8.0e6]:
		var full := Sun.goal(r, 1.0); print("  %5d km  %.2f  %.2f  %.2f  %.0f  %.0f" % [r / 1000.0, full, Sun.goal(r, Sun.BEHIND_SHIELD), Sun.goal(r, Sun.BEHIND_TAIL), Sun.seconds(r, Sun.goal(r, Sun.BEHIND_SHIELD)), Sun.seconds(r, Sun.goal(r, Sun.BEHIND_SHIELD), 1.0)]); check(full > last, "Näher ist nicht heißer"); last = full
	check(Sun.seconds(2.4e7, 0.0) == INF and Sun.seconds(8.0e6, 0.3) > 2.0, "Weit draußen brennt es, oder ganz nah bleibt keine Zeit")
	var ends := []
	for step: float in [1.0 / 60.0, 1.0, 20.0]:
		var s := arrive(SHIELDED, 1.4e7, 1.7e7); s.sas = 0; s.ang = s.up_angle() + 1.5; var r0: float = s.radius()
		for i in roundi(60.0 / step): s.x = r0; s.y = 0.0; s.vx = 0.0; s.vy = 0.0; s.ang = 1.5; s._step(step)
		ends.append(s.heat)
	print("  Hitze nach 60 s mit Schritten von 1/60, 1 und 20 s: ", ends); check(absf(ends[0] - ends[1]) < 0.01 and absf(ends[0] - ends[2]) < 0.03, "Die Hitze hängt an der Schrittlänge: %s" % [ends])
	# Ohne Sonnenschwarm bleibt alles, wie es war
	var s := arrive(SHIELDED, 1.4e7, 1.7e7); s.challenges["sun"].active = false; s.ang = 1.5; wait(s, 600); check(s.heat == 0.0 and s.challenges["sun"].plan(s).is_empty(), "Hitze ohne Sonnenschwarm")
	verdict("SONNENFLUG HITZE")

## Weit weg darf man sich lange wegdrehen: ein einziger langer Schub, nichts verbrennt.
func t_sonnenflug_fern() -> void:
	var s := arrive(SHIELDED, 1.56e7); s.sas = 3; s.predict(); say(s, "Anflug"); check("Zur Sonne" in s.nav_plan()[0], "Ansage: %s" % [s.nav_plan()])
	print("  ", skip(s), " ", s.event_list); check(absf(s.radius() / Sun.hot_zone() - 1.0) < 0.02, "Das Vorspulen hält nicht an der heißen Zone: %d" % s.radius()); skip(s, "Periapsis"); s.predict(); say(s, "tiefster Punkt")
	var n := pieces(s, 100.0); s.predict(); say(s, "nach dem Schub in %d Stücken" % n); check(n <= 2 and s.challenges["sun"].whole == 1.0 and s.outcome == "", "Weit weg ging etwas schief")
	verdict("SONNENFLUG FERN")

## Ganz nah: Im Schatten vorspulen und in vielen kurzen Stücken beschleunigen.
func t_sonnenflug_nah() -> void:
	for low: float in [1.2e7, 8.0e6]:
		var s := arrive(SHIELDED, low); s.sas = 3; s.predict(); say(s, "Anflug"); skip(s, "Heiße"); skip(s, "Periapsis"); s.predict(); say(s, "tiefster Punkt")
		check(s.outcome == "" and s.max_heat < Sun.SCORCH, "Im Schatten zu heiß: %.2f" % s.max_heat); check("Im Schatten" in s.nav_plan()[0], "Ansage: %s" % [s.nav_plan()])
		var t0: float = s.t; var n := pieces(s, 60.0, 2.5); s.predict(); say(s, "60 m/s in %d Stücken, %d s" % [n, s.t - t0]); check(s.outcome == "" and s.challenges["sun"].whole > 0.95, "Vorsichtig und doch verbrannt: %.2f" % s.challenges["sun"].whole)
		check(low > 1.0e7 or n >= 3, "Ganz nah genügte ein Stück"); s.sas = 3; skip(s, "Apoapsis"); check(s.outcome == "" and s.radius() > 5.0e7, "Kommt nicht wieder weg")
	verdict("SONNENFLUG NAH")

## Wer die Lage vergisst, verliert erst die Spiegel und dann das Schiff. Ohne Hitzeschild reicht der Schatten nicht bis ganz nah heran.
func t_sonnenflug_leichtsinn() -> void:
	var s := arrive(SHIELDED, 8.0e6); var sun = s.challenges["sun"]; s.sas = 3; skip(s, "Periapsis"); s.sas = 1; var steps := []; var n := 0
	while s.outcome == "" and n < 60 * 120:
		frame(s, n); n += 1; var now: String = s.nav_plan()[0] if not s.nav_plan().is_empty() else ""
		var mark: String = "verbrennen" if s.heat >= Sun.SCORCH else "Schatten" if "Im Schatten" in now else "Sonne"
		if steps.is_empty() or steps[-1][0] != mark: steps.append([mark, snappedf(n / 60.0, 0.1), now, snappedf(sun.whole, 0.01)])
	print("  ", steps, " Ende ", s.outcome, " nach ", n / 60, " s, Spiegel %.2f " % sun.whole, sun.loss(s)); check(s.burned and s.outcome == "crash" and sun.whole < 1.0 and not sun.loss(s).is_empty(), "Leichtsinn blieb ohne Folgen"); check(steps.map(func(e: Array) -> String: return e[0]) == ["Schatten", "Sonne", "verbrennen"], "Stufen: %s" % [steps])
	# Rechtzeitig zurückgedreht: Ein Teil der Spiegel fehlt, das Schiff bleibt
	s = arrive(SHIELDED, 8.0e6); sun = s.challenges["sun"]; s.sas = 3; skip(s, "Periapsis"); s.sas = 1
	while s.heat < 0.75 and s.outcome == "": frame(s, 1)
	s.sas = 3; wait(s, 60 * 60); say(s, "gerade noch zurück"); check(s.outcome == "" and sun.whole < 1.0 and sun.whole > 0.2 and s.heat < Sun.SCORCH, "Zurückdrehen hilft nicht: %.2f" % sun.whole)
	# Mit eingefrorener Lage vorspulen
	s = arrive(SHIELDED, 8.0e6); s.sas = 0; n = 0; skip(s, "Heiße"); s.skip_to_event(); while s.skip_left > 0.0: s.update(D)
	print("  vorgespult ohne Lage: Hitze %.2f, %d km, %s" % [s.heat, s.radius() / 1000.0, s.outcome]); check(s.outcome == "" and s.radius() > 1.5e7 and s.heat < 0.8 and not s.can_warp(), "Vorspulen hält nicht an, bevor es zu spät ist")
	# In voller Sonne geht weder Vorspulen noch Zeitraffer, im Schatten beides
	for low: float in [8.0e6, 1.2e7]:
		for mode in [1, 2, 0]:
			s = arrive(SHIELDED, low); s.sas = 3; skip(s, "Periapsis"); s.sas = mode; if mode == 0: s.ang = s.up_angle() + 1.5
			var hot: float = s.heat; check(not s.skip_to_event(), "Vorspulen in voller Sonne, Lage %d" % mode); s.hold_warp = true; s.update(D); s.hold_warp = false
			check(s.outcome == "" and s.heat < hot + 0.05, "Ein Bild Zeitraffer bei %d km, Lage %d: Hitze %.2f nach %.2f" % [low / 1000.0, mode, s.heat, hot])
		s = arrive(SHIELDED, low); s.sas = 3; skip(s, "Periapsis"); s.heat = 0.6; s.hold_warp = true; for i in 40: s.update(D)
		s.hold_warp = false; print("  Zeitraffer im Schatten bei %d km: Hitze 0.60 auf %.2f" % [low / 1000.0, s.heat]); check(s.heat < 0.35, "Abkühlen im Zeitraffer geht nicht: %.2f" % s.heat)
	# Ohne Hitzeschild
	s = arrive(BARE, 8.0e6); s.sas = 3; s.predict(); say(s, "ohne Schild, zu nah"); check("Zu nah" in s.nav_plan()[0], "Keine Warnung: %s" % [s.nav_plan()]); skip(s, "Periapsis"); wait(s, 60 * 60); check(s.challenges["sun"].whole < 1.0 or s.outcome != "", "Ohne Schild ganz nah und nichts passiert")
	s = arrive(BARE, 1.05e7); s.sas = 3; skip(s, "Periapsis"); wait(s, 600); say(s, "ohne Schild, weiter weg"); check(s.outcome == "" and s.challenges["sun"].whole == 1.0, "Auch weiter weg zu heiß")
	s = arrive(SHIELDED, 3.0e6); s.predict(); check("stürzt" in s.nav_plan()[0], "Keine Warnung vor dem Sturz: %s" % [s.nav_plan()])
	verdict("SONNENFLUG LEICHTSINN")

## Der ganze Weg von der Erde, dann im Schatten an der Sonne vorbei.
func t_sonnenflug_reise() -> void:
	camp = Campaign.new(3); var f := Fern.new(); f.camp = camp; var s: Ship = f.start("sonne"); s.challenges["sun"].active = true
	f.go(s, "sonne"); skip(s); s.predict(); say(s, "unterwegs"); s.sas = 3
	while s.delta_v() > 100.0 and s.orbit()[1] + 4.0e6 > 1.2e7: burn(s, atan2(-s.vy, -s.vx))
	off(s); s.sas = 3; s.predict(); say(s, "näher heran"); skip(s, "Heiße"); s.predict(); say(s, "heiße Zone"); skip(s, "Periapsis"); s.predict(); say(s, "an der Sonne")
	bad.append_array(f.bad); check(s.outcome == "" and s.radius() < 1.6e7 and s.max_heat < Sun.SCORCH, "Kam nicht heil an"); verdict("SONNENFLUG REISE")
