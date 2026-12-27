extends "res://tests/bots/marslandung.gd"
## Von der Marsstadt nach Hause: tanken, durch die dünne Luft in eine Umlaufbahn, das Startfenster zur Erde treffen, landen.
## Der Bot lenkt mit Schub, Drehen und den Tasten für Lage und Stufe wie ein Mensch und richtet sich nach den Ansagen.
const Fern = preload("res://tests/bots/fernflug.gd")
const ROCKET := ["kapsel", "schirm", "hitzeschild", "beine", "tank_m", "tank_m", "luna"]

## Eine Rakete steht neben der Stadt, off Meter rechts vom Landeplatz, mit so viel Treibstoff im Tank.
func parked(stack: Array, off := 0.0, fuel := 0.0, stands := true) -> Ship:
	var s := arrive(stack, 3000.0); var city: Mars = camp.team.projects["mars"]
	if stands: city.find("r0")["state"] = "gebaut"
	set_down(s, off, fuel)
	return s

func set_down(s, off: float, fuel: float) -> void:
	var planet := Bodies.radius(Bodies.MARS); var a := Mars.ANGLE - off / planet
	s.x = cos(a) * (planet + 2.0); s.y = sin(a) * (planet + 2.0); s.vx = 0.0; s.vy = 0.0; s.ang = a
	s.bottom()["fuel"] = s.bottom()["fuel_max"] * fuel
	for i in 60 * 10: if not s.grounded and s.outcome == "": frame(s, i)

## Dreht das Schiff mit der Lenkung auf den Winkel goal zu.
func steer(s, goal: float) -> void:
	var miss := angle_difference(goal, s.ang); s.turn_input = clampf(miss * 3.0, -1.0, 1.0) if absf(miss) > 0.02 else 0.0

## Vom Landeplatz in eine sichere Umlaufbahn, nur nach den Ansagen. side -1 = falsch herum. Hört früher auf, sobald ready gilt.
## late: So viele Bilder später hört der Bot auf eine Ansage.
func climb(s, side := 1.0, ready := func(_s) -> bool: return false, late := 0) -> Array:
	var told: Array = []; var heard: Array = []; s.throttle = 1.0; s.sas = 0
	for n in 60 * 1200:
		var plan: Array = s.nav_plan(); var what: String = plan[0] if not plan.is_empty() else ""
		if late > 0: heard.append(what); what = heard[0]; if heard.size() > late: heard.pop_front()
		if ready.call(s): return told
		if s.outcome != "" or s.orbit()[1] >= s.challenges["mars"].STEADY and not "m/s in Flugrichtung" in what: break
		if what != "" and (told.is_empty() or told[-1].left(9) != what.left(9)): told.append(what)
		if s.grounded: s.throttle = 1.0
		elif what.ends_with("neigen") or what.begins_with("Senkrecht"):
			var lean := 60.0 * smoothstep(0.0, 6000.0, s.altitude()) if side < 0.0 else float(what.to_int()) if what.left(1).is_valid_int() else 0.0
			s.throttle = 1.0; steer(s, s.up_angle() - side * deg_to_rad(lean))
			if side < 0.0 and what.begins_with("Falsche"): break
		elif what.begins_with("JETZT"): steer(s, atan2(s.vy, s.vx)); s.throttle = 1.0 if absf(angle_difference(s.ang, atan2(s.vy, s.vx))) < 0.1 else 0.0
		else: s.throttle = 0.0; steer(s, atan2(s.vy, s.vx))
		frame(s, n)
	s.throttle = 0.0; s.turn_input = 0.0; frame(s, 0)
	return told

## Mit halbem Tank von der Stadt bis an den Fallschirm über der Erde.
func t_mars_heimflug() -> void:
	for stack: Array in [ROCKET, ["kapsel", "schirm", "hitzeschild", "beine", "tank_l", "luna"]]:
		var s := parked(stack)
		check(s.grounded and s.flags.has("at_mars") and s.target == "erde", "Steht nicht neben der Stadt: %s %s" % [s.outcome, s.flags])
		check(absf(s.bottom()["fuel"] / s.bottom()["fuel_max"] - 0.5) < 0.01, "Die Landestation füllt nicht halb auf"); say(s, "getankt")
		var told := climb(s); print("  ", told); say(s, "oben, Hitze %.2f" % s.max_heat)
		check(s.outcome == "" and s.orbit()[1] >= 15000.0 and s.orbit()[2] < 0.15, "Keine sichere Umlaufbahn: %s %s" % [s.outcome, s.orbit()])
		if s.outcome != "": continue
		var far := Fern.new(); far.camp = camp
		far.go(s, "erde"); far.ride(s, Bodies.ERDE); far.home(s); bad.append_array(far.bad)
	verdict("MARS HEIMFLUG")

## Wer 3 Sekunden zu spät reagiert, kommt in eine schiefe Bahn. Der Rechner sagt weiter an, bis es ein Startfenster gibt.
func t_mars_spaet() -> void:
	var lopsided := 0
	for late in [120, 180, 240]:
		var s := parked(ROCKET); climb(s, 1.0, func(_s) -> bool: return false, late); say(s, "%d Bilder später, schief %.2f" % [late, s.orbit()[2]]); if s.orbit()[2] > 0.14: lopsided += 1
		check(s.outcome == "" and s.orbit()[1] >= 15000.0, "Keine sichere Bahn: %s" % s.outcome); if s.outcome != "": continue
		s.predict(); var plan: Array = s.nav_plan(); check(not plan.is_empty(), "Der Rechner schweigt in einer schiefen Bahn")
		if s.orbit()[2] > 0.14: check("höchsten Punkt" in plan[0] or plan[0].begins_with("JETZT"), "Niemand sagt, wie die Bahn rund wird: %s" % [plan])
		for i in 3: if s.orbit()[2] > 0.14: climb(s)
		s.predict(); plan = s.nav_plan(); say(s, "rund, schief %.2f" % s.orbit()[2]); check(s.orbit()[2] < 0.15 and not plan.is_empty() and plan[0].begins_with("Startfenster Erde"), "Kein Startfenster: %s" % [plan])
	check(lopsided > 0, "Keine Bahn wurde schief, der Test prüft nichts"); verdict("MARS SPÄT")

## Ohne offene Stadt und zu weit weg gibt es nichts zu tanken. Wer mehr hat, dem nimmt sie nichts weg.
func t_mars_tanken() -> void:
	var none := parked(ROCKET, 0.0, 0.1, false); check(none.flags.has("at_mars") and none.bottom()["fuel"] < none.bottom()["fuel_max"] * 0.11, "Tankt ohne Landestation")
	var away := parked(ROCKET, 900.0, 0.1); check(away.flags.has("at_mars") and away.bottom()["fuel"] < away.bottom()["fuel_max"] * 0.11, "Tankt 900 m neben dem Platz")
	var full := parked(ROCKET, 0.0, 0.8); check(full.bottom()["fuel"] > full.bottom()["fuel_max"] * 0.75, "Die Stadt nimmt Treibstoff weg")
	# Ein Fusionswerk füllt den Rest
	var s := parked(ROCKET, 0.0, 0.0, false); var city: Mars = camp.team.projects["mars"]; city.find("r0")["state"] = "gebaut"
	for m: Array in [["fusionswerk", 4, 1], ["solar", 2, 1], ["solar", 3, 0]]: city.modules.append({"uid": "t%d" % city.modules.size(), "type": m[0], "x": m[1], "y": m[2], "state": "gebaut", "name": m[0], "color": 0})
	print("  Tank mit Fusionswerk: ", city.info()["tank"]); s.challenges["mars"].refuel(s); check(s.bottom()["fuel"] > s.bottom()["fuel_max"] * 0.95, "Das Fusionswerk füllt nicht ganz auf")
	verdict("MARS TANKEN")

## Falsch herum warnt der Rechner, und wer wieder herunterfällt, bekommt die Ansagen zum Landen.
func t_mars_start_fehler() -> void:
	var s := parked(ROCKET); var told := climb(s, -1.0); print("  ", told); check(not told.is_empty() and told[-1].begins_with("Falsche Seite"), "Keine Warnung vor der falschen Seite: %s" % [told])
	s = parked(ROCKET); s.throttle = 1.0
	for i in 60 * 20: frame(s, i)
	s.throttle = 0.0; var seen := {}
	for i in 60 * 400:
		if s.grounded or s.outcome != "": break
		s.sas = 2 if s.vertical_speed() < 0.0 else 0; frame(s, i); var plan: Array = s.nav_plan()
		if not plan.is_empty(): seen[plan[0].left(12)] = true
	print("  ", seen.keys(), " ", s.outcome); check(seen.keys().any(func(k: String) -> bool: return k.begins_with("Langsam genu") or k.begins_with("JETZT VOLL") or k.begins_with("Bremsen in")), "Beim Zurückfallen fehlen die Ansagen: %s" % [seen.keys()])
	verdict("MARS START FEHLER")
