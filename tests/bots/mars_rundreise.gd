extends "res://tests/bots/marsstart.gd"
## Eine Rakete, die alles kann: von der Rampe der Erde mit einem Modul zur Marsstadt, tanken, wieder heim.
const UNTEN := ["hitzeschild", "beine", "tank_l", "luna", "trenner", "tank_l", "tank_l", "tank_l", "titan"]      # unter Kapsel, Schirm und Modul

## Von der Rampe bis in eine sichere Bahn um den Mars, so wie der Flugcomputer es ansagt.
func out(s) -> bool:
	check(orbit(s, 27000.0, 7000.0), "Kein Orbit: %s" % s.outcome); say(s, "Umlaufbahn um die Erde")
	var far := Fern.new(); far.camp = camp; far.go(s, "mars"); leave(s, Bodies.ERDE); meet(s, Bodies.MARS); far.ride(s, Bodies.MARS); bad.append_array(far.bad); if s.body != Bodies.MARS: return false
	var m = s.challenges["mars"]; wait(s, 60 * 6); if m.corridor.size() < 2 or m.corridor[1] <= 0.0: check(false, "Kein Korridor: %s" % [m.corridor]); return false
	aim(s, (m.corridor[0] + m.corridor[1]) * 0.5); wait(s, 60 * 6); say(s, "Korridor %s" % [m.corridor]); through(s)
	if s.outcome == "": settle(s)
	check(s.outcome == "", "Die Luft hält das Schiff nicht: %s" % s.outcome); return s.outcome == ""

## Fliegt, bis das Schiff aus dem Bereich von b heraus ist. Kommt ihm dabei ein Mond in die Quere, stimmt die Bahn danach nicht mehr.
func leave(s, b: int) -> void:
	for i in 6: if s.body != Bodies.SONNE and s.outcome == "": print("  ", skip(s))
	s.predict(); check(s.body == Bodies.SONNE, "Kommt nicht weg von %s: %s" % [Bodies.LIST[b]["name"], Bodies.LIST[s.body]["name"]])

## So nah kommt die Bahn dem Ziel mit so viel mehr Tempo, wie es die Karte zeigt. 0 = sie führt hin.
func gap(s, by: Vector2) -> float:
	var old := [s.vx, s.vy]; s.vx += by.x; s.vy += by.y; s.predict(); s.vx = old[0]; s.vy = old[1]
	return 0.0 if not s.encounter.is_empty() else s.far_pass[0] if not s.far_pass.is_empty() else INF

## Führt die Bahn am Ziel vorbei, hilft man nach und schaut dabei auf die Karte, bis sie hinführt.
func meet(s, b: int) -> void:
	if s.body == b or gap(s, Vector2.ZERO) == 0.0: return
	var by := Vector2.ZERO; var best := gap(s, by); var from := best; var step := 40.0
	while best > 0.0 and step > 0.5:
		var turn := 9
		for i in 8:
			var next := gap(s, by + Vector2.from_angle(i * TAU / 8.0) * step)
			if next < best: best = next; turn = i
		if turn < 9: by += Vector2.from_angle(turn * TAU / 8.0) * step
		else: step *= 0.5
	print("  nachgeholfen: %d m/s, vorher %d km daneben, jetzt %d" % [by.length(), from / 1000.0, best / 1000.0])
	var goal: float = s.delta_v() - by.length()
	while s.delta_v() > goal and s.delta_v() > 0.0: burn(s, by.angle())
	off(s); s.predict()

## Von der Umlaufbahn um den Mars bis an den Schirm über der Erde.
func back(s) -> void:
	var far := Fern.new(); far.camp = camp; far.go(s, "erde"); leave(s, Bodies.MARS); meet(s, Bodies.ERDE); far.ride(s, Bodies.ERDE); bad.append_array(far.bad); if s.body != Bodies.ERDE: return
	# Der Mond kann die Bahn unterwegs verbiegen, dann noch einmal zielen
	for i in 12:
		s.predict(); if s.outcome != "" or s.in_atmosphere(): break
		var n := 0
		while s.body == Bodies.ERDE and absf(s.orbit()[1] - 6500.0) > 500.0 and n < 60 * 120 and s.delta_v() > 0.0:
			n += 1; s.throttle = clampf(absf(s.orbit()[1] - 6500.0) / 200000.0, 0.02, 1.0); s.ang = atan2(s.vy, s.vx) + (PI / 2 if far._miss(s, PI / 2) < far._miss(s, -PI / 2) else -PI / 2); s._step(D)
		off(s); print("  ", skip(s))
	far.bad = []; far.home(s); bad.append_array(far.bad)

## Mit dem leichtesten und dem schwersten Modul.
func t_mars_rundreise() -> void:
	for type in ["solar", "baufabrik"]:
		camp = Campaign.new(3); var city: Mars = camp.team.projects["mars"]; city.start(camp, "industrie", 0); city.find("r0")["state"] = "gebaut"
		var uid := city.add(type, Vector2i(4, 2)); check(uid != "", "Kein Platz"); city.find(uid)["state"] = "bereit"; city.register(city.find(uid))
		var lv := COMP.duplicate(); lv["computer"] = 3; var s: Ship = make(["kapsel", "schirm", uid] + UNTEN, lv)[0]; s.challenges["mars"].city = city.info; s.targets.append("mars")
		print("%s: %.1f t, dv %d" % [type, s.start_mass, s.delta_v()]); if not out(s): continue
		descend(s); check(s.outcome == "" and s.flags.get("mars_down", "") == uid and Mars.rating(s.flags["mars_off"]) >= 2, "%s steht nicht: %s %s" % [type, s.outcome, s.flags]); if s.outcome != "": continue
		climb(s); say(s, "wieder oben"); check(s.outcome == "" and s.orbit()[1] >= 15000.0, "Kommt nicht hoch: %s" % s.outcome); if s.outcome == "": back(s)
	verdict("MARS RUNDREISE")
