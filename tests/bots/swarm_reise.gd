extends "res://tests/bots/spiegel.gd"
## Der ganze Flug für den Sonnenschwarm: von der Rampe der Erde zur Sonne, dort aussetzen und wieder heim, mit leichter und mit schwerer Ladung.
const OBEN := ["hitzeschild", "trenner", "tank_l", "luna"]
const UNTEN := ["trenner", "tank_l", "tank_l", "tank_l", "titan"]

func t_swarm_reise() -> void:
	for type in ["spiegel", "erdsender"]:
		camp = Campaign.new(3); var y: Swarm = camp.team.projects["swarm"]; y.start(camp, "industrie", 0); var uid := y.add(type, Vector2i(3, 0)); y.find(uid)["state"] = "bereit"; y.register(y.find(uid))
		var lv := COMP.duplicate(); lv["computer"] = 3; var s: Ship = make(["kapsel", "schirm", uid] + OBEN + UNTEN, lv)[0]; s.challenges["sun"].active = true; s.targets.append("sonne")
		out(s); check(s.radius() < 1.7e7 and sun(s).release_problem(s) == "", "%s: Aussetzen geht nicht: %s" % [type, sun(s).release_problem(s)]); drop(s); var m := book(s); say(s, "ausgesetzt")
		check(m.get("state", "") == "gebaut" and m.get("whole", 1.0) == 1.0 and s.max_heat < Sun.SCORCH, "%s: %s, Hitze %.2f" % [type, m, s.max_heat]); back(s)
	verdict("SWARM REISE")

## Von der Rampe bis zum tiefsten Punkt an der Sonne, so wie der Flugcomputer es ansagt.
func out(s) -> void:
	check(orbit(s, 27000.0, 7000.0), "Kein Orbit: %s" % s.outcome); say(s, "im Orbit"); var f := Fern.new(); f.camp = camp; f.go(s, "sonne"); bad.append_array(f.bad); skip(s); s.predict(); s.sas = 3; say(s, "unterwegs")
	skip(s, "Periapsis"); s.predict(); say(s, "an der Sonne")

## So nah kommt die Bahn der Erde, wie es die Karte zeigt. 0 = sie führt hin.
func gap(s, by := 0.0) -> float:
	var old := [s.vx, s.vy]; var way: Vector2 = Vector2(s.vx, s.vy).normalized() * by; s.vx += way.x; s.vy += way.y; s.predict(); s.vx = old[0]; s.vy = old[1]
	return 0.0 if not s.encounter.is_empty() else s.far_pass[0] if not s.far_pass.is_empty() else INF

## So nah führt der Vorbeiflug an die Erde heran, wie hud.gd es ansagt.
func passing(s) -> float:
	var low := INF
	for q in s.path_next: low = minf(low, q.length())
	return low

func nudge(s, side: float) -> void:
	s.throttle = 0.3; for i in 10: s.ang = atan2(s.vy, s.vx) + side; s._step(D)
	s.predict()

## Zurück zur Erde. Weit draußen zeigt die Karte, wie nah man ihr kommt: in oder gegen die Flugrichtung nachhelfen, bis die Bahn hinführt.
## Dann vorspulen, bis sie da ist, und quer zu ihr schieben, bis der tiefste Punkt in der Luft liegt.
func back(s) -> void:
	s.target = "erde"; skip(s, "Apoapsis"); var had: float = s.delta_v(); var far := gap(s); var side := 0.0 if gap(s, 2.0) < gap(s, -2.0) else PI; var n := 0
	while gap(s) > 0.0 and s.delta_v() > 200.0 and n < 1500: n += 1; nudge(s, side)
	# Gerade so am Rand reicht nicht: weiter, solange der Vorbeiflug noch näher rückt
	var low := INF
	while passing(s) < low and s.delta_v() > 200.0: low = passing(s); nudge(s, side)
	off(s); s.sas = 3; s.predict(); print("  nachgeholfen: %d m/s %s, vorher %d km daneben" % [had - s.delta_v(), "gegen die Flugrichtung" if side > 0.0 else "in Flugrichtung", far / 1000.0])
	for i in 12: if s.body != Bodies.ERDE: skip(s)
	s.predict(); say(s, "zurück bei der Erde"); check(s.body == Bodies.ERDE, "Nicht zurück bei der Erde: %s" % s.body); if s.body != Bodies.ERDE: return
	var way := signf(s.x * s.vy - s.y * s.vx)
	while s.orbit()[1] < 6000.0 and s.delta_v() > 0.0: burn(s, atan2(s.y, s.x) + way * PI / 2)
	while s.orbit()[1] > 7000.0 and s.delta_v() > 0.0: s.throttle = 0.1; s.ang = atan2(s.y, s.x) - way * PI / 2; s._step(D)
	off(s); skip(s, "Atmos"); while not s.chute_armed: s.next_stage()
	s.throttle = 0.0; s.finish(); var g := 0
	while s.outcome == "" and g < 300000: s.update(D); g += 1
	print("  %s mit %.1f m/s, Hitze %.2f, Tag %.1f" % [s.outcome, s.impact_speed, s.max_heat, s.t / 3600.0]); check(s.outcome == "recovered", "Nicht heil zu Hause: " + s.outcome)

## Zu früh oder zu spät abgeschaltet, dann führt die Bahn nicht von selbst heim. Mit der Karte findet man trotzdem zurück.
func t_swarm_ungenau() -> void:
	for over: float in [-12.0, 40.0]:
		camp = Campaign.new(3); var lv := COMP.duplicate(); lv["computer"] = 3; var s: Ship = make(["kapsel", "schirm"] + OBEN + UNTEN, lv)[0]; s.challenges["sun"].active = true; s.targets.append("sonne"); s.target = "sonne"
		check(orbit(s, 27000.0, 7000.0), "Kein Orbit"); s.predict(); skip(s, "Startfenster"); for i in 600: if not s.nav_burn: frame(s, i)
		while s.nav_burn and s.transfer_dv() > maxf(0.0, -over): burn(s, atan2(s.vy, s.vx))
		var left: float = s.delta_v() - maxf(0.0, over)
		while s.delta_v() > left: burn(s, atan2(s.vy, s.vx))
		off(s); s.sas = 3; skip(s); skip(s, "Periapsis"); say(s, "%d m/s daneben" % over)
		var told: Array = s.nav_plan(); check(not s.nav_burn and (told.is_empty() or not "JETZT VOLLGAS" in told[0]), "%d m/s daneben: Der Flugcomputer will an der Sonne noch den Abflug zu Ende bringen: %s" % [over, told]); back(s)
	verdict("SWARM UNGENAU")
