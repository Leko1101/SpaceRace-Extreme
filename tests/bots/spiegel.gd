extends "res://tests/bots/sonnenflug.gd"
## Spiegel an der Sonne aussetzen: Klammern auf, aus dem Schatten drehen, stillhalten, zurück. Fern und nah, vorsichtig und leichtsinnig.
## Der Bot hat nur Lage, Lenken, Schub und die Frachttaste (toggle).

func sun(s) -> Sun: return s.challenges["sun"]

## Bucht wie das Spiel, sobald das Schiff das Aussetzen meldet. Gibt das Modul im Schwarm zurück.
func book(s) -> Dictionary:
	if not s.flags.has("swarm_out"): return {}
	var y: Swarm = camp.team.projects["swarm"]; var said := y.release(camp, 0, s.flags["swarm_out"], s.flags["swarm_dist"], s.flags["swarm_whole"]); print("  ", said); return y.find(s.flags["swarm_out"])

## Setzt am tiefsten Punkt aus. by_hand: ohne Lagehilfe, nur mit der Lenkung. Gibt die höchste Hitze dabei zurück.
func drop(s, by_hand := false) -> float:
	var c := sun(s); check(c.toggle(s) == "" and c.clamps, "Klammern: %s" % c.release_problem(s)); check(not s.can_warp(), "Vorspulen mit offenen Klammern"); var top := 0.0; s.sas = 0 if by_hand else 1
	for i in 60 * 40:
		if s.flags.has("swarm_out") or s.outcome != "" or s.flags.has("swarm_burned"): break
		if by_hand: var off := angle_difference(s.ang, atan2(s.vy, s.vx)); s.turn_input = 0.0 if absf(off) < 0.12 else -signf(off)
		frame(s, i); top = maxf(top, s.heat)
	s.turn_input = 0.0; s.sas = 3
	for i in 60 * 20: if s.outcome == "": frame(s, i); top = maxf(top, s.heat)
	return top

## Fern, mittel und ganz nah: Näher bringt mehr Strom, und wer gleich zurückdreht, verliert nichts.
func t_spiegel_aussetzen() -> void:
	var last := -1.0; var power := 0
	for low: float in [2.3e7, 1.56e7, 1.2e7, 8.0e6]:
		var s := arrive(SHIELDED, low); s.sas = 3; check(sun(s).release_problem(s) != "" and sun(s).toggle(s) != "" and not sun(s).clamps, "Aussetzen geht schon weit draußen: %d" % s.radius()); skip(s, "Periapsis"); s.predict()
		var top := drop(s); var m := book(s); var y: Swarm = camp.team.projects["swarm"]; check(not m.is_empty() and m["state"] == "gebaut" and s.outcome == "", "Bei %d km nicht ausgesetzt" % (low / 1000.0))
		if m.is_empty(): continue
		var strom: int = y.measure(y.built())["strom"]; print("  %5d km: Hitze %.2f, nah %.2f, heil %.2f, %d Strom" % [low / 1000.0, top, m["close"], m["whole"], strom])
		check(top < Sun.SCORCH and m["whole"] == 1.0, "Ohne Fehler verbrannt: %.2f" % top); check(m["close"] > last and strom >= power, "Näher bringt nicht mehr"); last = m["close"]; power = strom
		check(s.find_payload("modul") == "" and sun(s).toggle(s) != "", "Noch etwas an Bord"); check(skip(s, "Apoapsis") != "" and s.outcome == "", "Danach geht es nicht weiter")
	# Ohne Flugcomputer, nur mit den Tasten zum Drehen: ganz oder gar nicht
	var h := arrive(SHIELDED, 1.2e7); h.sas = 3; skip(h, "Periapsis"); var hot := drop(h, true); check(book(h).get("state", "") == "gebaut" and hot < Sun.SCORCH, "Von Hand gedreht: %.2f Hitze, %s" % [hot, h.flags]); print("  von Hand bei 8000 km Höhe: Hitze %.2f" % hot)
	check(power >= 10, "Ganz nah nur %d Strom" % power); verdict("SPIEGEL AUSSETZEN")

## Wer die Lage nicht trifft, schiebt oder wackelt, setzt nichts aus. Die Frachttaste schließt die Klammern wieder.
func t_spiegel_lage() -> void:
	var s := arrive(SHIELDED, 2.0e7); s.sas = 3; skip(s, "Periapsis"); s.predict(); var c := sun(s); c.toggle(s); wait(s, 300); check(c.clamps and c.held == 0.0 and s.has_payload("modul"), "Im Schatten ausgesetzt"); c.toggle(s); check(not c.clamps and s.can_warp(), "Klammern gehen nicht zu")
	c.toggle(s); s.sas = 1
	while c.held <= 0.0 and s.outcome == "": frame(s, 1)
	s.sas = 2; wait(s, 120); check(c.held == 0.0 and s.has_payload("modul"), "Wackeln zählt nicht: %.2f" % c.held); s.sas = 1; s.throttle_input = 1.0; wait(s, 240); check(s.has_payload("modul"), "Mit Schub ausgesetzt"); s.throttle_input = -1.0; wait(s, 240); check(s.flags.has("swarm_out"), "Danach nicht ausgesetzt")
	# Bahnen, auf denen nichts bleiben würde, und alles, was kein Modul für den Schwarm ist
	s = arrive(SHIELDED, 3.0e6, 2.0e7); check("stürzt" in sun(s).toggle(s), "Sturz: %s" % sun(s).release_problem(s)); s = arrive(SHIELDED, 1.5e7, 2.0e7); s.vx *= 1.6; s.vy *= 1.6; check("davon" in sun(s).toggle(s), "Flucht: %s" % sun(s).release_problem(s))
	s = arrive(["kapsel", "schirm", "satellit", "tank_l", "luna"], 1.5e7, 1.6e7); check(sun(s).toggle(s) != "", "Ein Satellit zählt als Modul"); verdict("SPIEGEL LAGE")

## Zu lange in der Sonne: erst fehlen Spiegel, dann ist die Gruppe weg, zuletzt das Schiff.
func t_spiegel_leichtsinn() -> void:
	var s := arrive(SHIELDED, 8.0e6); s.sas = 3; skip(s, "Periapsis"); s.sas = 1; while s.heat < 0.8 and s.outcome == "": frame(s, 1)
	sun(s).toggle(s); wait(s, 1); while not s.flags.has("swarm_out") and s.outcome == "": frame(s, 1)
	s.sas = 3; wait(s, 600); var m := book(s); check(s.outcome == "" and m["whole"] < 1.0 and m["whole"] > 0.3, "Teil der Spiegel: %s" % m); var y: Swarm = camp.team.projects["swarm"]; check(y.mirrors() < y.batch() and y.mirrors() < Swarm.size_of(0), "Verbrannte zählen mit: %d" % y.mirrors())
	# So nah, dass es selbst hinter dem Schild zu heiß ist: Nach und nach verbrennen alle
	s = arrive(["kapsel", "schirm", "modul", "tank_l", "luna"], 9.0e6); s.sas = 3; skip(s, "Periapsis"); var uid: String = s.find_payload("modul")
	for i in 60 * 600: if not s.flags.has("swarm_burned") and s.outcome == "": s.heat = maxf(s.heat, 0.75); frame(s, i)
	print("  ohne Schild: ", s.flags, " Hitze %.2f, %s" % [s.heat, s.outcome]); check(s.flags.get("swarm_burned", "") == uid and not s.has_payload("modul") and s.outcome == "" and sun(s).toggle(s) != "", "Verbrannte Gruppe ist noch an Bord"); verdict("SPIEGEL LEICHTSINN")

## Was ausgesetzt ist, übersteht das Speichern. Ältere Stände ohne die Werte gelten als fern und heil.
func t_spiegel_speichern() -> void:
	var s := arrive(SHIELDED, 1.2e7); s.sas = 3; skip(s, "Periapsis"); drop(s); var m := book(s); var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(camp.to_dict()))); var y: Swarm = e.team.projects["swarm"]; var n: Dictionary = y.find(m["uid"])
	check(is_equal_approx(n["close"], m["close"]) and n["whole"] == 1.0 and y.measure(y.built())["strom"] == camp.team.projects["swarm"].measure(camp.team.projects["swarm"].built())["strom"], "Nach dem Laden: %s" % n)
	var old: Dictionary = JSON.parse_string(JSON.stringify(camp.to_dict())); for o in old["team"]["projects"]["swarm"]["modules"]: o.erase("close"); o.erase("whole")
	e = Campaign.new(1); e.from_dict(old); y = e.team.projects["swarm"]; check(y.mirrors() == 10 and y.measure(y.built())["strom"] == 6, "Alter Stand: %d Strom" % y.measure(y.built())["strom"]); verdict("SPIEGEL SPEICHERN")
