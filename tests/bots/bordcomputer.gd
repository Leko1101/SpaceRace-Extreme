extends "res://tests/bots/helfer.gd"
## Der Bordcomputer: Bahnrechnung, Pläne und die Flüge, die er selbst fliegt oder nach denen Menschen fliegen.

const Orbits = preload("res://scripts/orbits.gd")
const Bodies = preload("res://scripts/bodies.gd")

## Die exakte Rechnung muss zur Flugsimulation passen, vorwärts und rückwärts.
func t_bahnrechnung() -> void:
	seed(3)
	var mu: float = Ship.MU[0]; var worst := 0.0; var off := 0.0; var started := Time.get_ticks_usec()
	for i in 400:
		var r := randf_range(121000.0, 400000.0); var a := randf() * TAU; var v := sqrt(mu / r) * randf_range(0.8, 1.7); var lean := randf_range(-0.5, 0.5)
		var s := [r * cos(a), r * sin(a), v * sin(a + lean), -v * cos(a + lean)]
		var o := Orbits.shape(mu, s); var time := randf_range(60.0, 3000.0)
		var e := Orbits.coast(mu, s, time); var back := Orbits.coast(mu, e, -time)
		worst = maxf(worst, Vector2(back[0] - s[0], back[1] - s[1]).length())
		if o["a"] < 0.0 or time < TAU / o["n"] * 0.95:
			var w := Orbits.reach(mu, s, e, time)
			check(w.size() == 4, "Kein Weg gefunden"); if w.size() == 4: off = maxf(off, Vector2(w[0] - s[2], w[1] - s[3]).length())
		var low := Orbits.time_to(mu, s, true)
		if low < INF: var p := Orbits.coast(mu, s, low); check(absf(sqrt(p[0] * p[0] + p[1] * p[1]) - o["low"]) < 1.0, "Tiefster Punkt daneben")
	print("  hin und zurück %.4f m, Tempo %.5f m/s, %.0f us je Durchgang" % [worst, off, (Time.get_ticks_usec() - started) / 400.0])
	check(worst < 1.0 and off < 0.01, "Bahnrechnung ungenau")
	verdict("BAHNRECHNUNG")

const Pilot = preload("res://scripts/pilot.gd")
const CARRIER := ["kapsel", "schirm", "hitzeschild", "tank_m", "luna", "trenner", "tank_l", "merkur"]

## Ein Schiff mit Bordcomputer auf der Rampe.
func crewed(stack: Array, how: String, to: String, epoch := 0.0, lv := {"computer": 3}) -> Ship:
	var s: Ship = make(stack, lv)[0]; s.epoch = epoch; s.pilot = Pilot.new(how)
	if to != "orbit": s.pilot.choose(s, to)
	return s

## Der Autopilot fliegt, bis er angekommen ist, aufgibt oder abstürzt. Zurück kommen die Sekunden am Bildschirm.
func auto(s: Ship, most := 1500.0) -> float:
	var n := 0; var before := ""; if s.grounded and not s.ignited: s.next_stage()
	while s.outcome == "" and s.pilot.engaged and n < most * 60.0:
		frame(s, n); n += 1
		if OS.has_environment("SPUR") and not s.pilot.tell.is_empty():
			var word: String = s.pilot.tell[0].left(14)
			if word != before: before = word; print("    t%d b%d h%.1f v%.0f dv%d bahn %.1f/%.1f | %s | %s" % [s.t, s.body, s.altitude() / 1000.0, s.speed(), s.delta_v(), s.orbit()[1] / 1000.0, s.orbit()[0] / 1000.0, s.pilot.tell[0], s.pilot.tell[1]])
	return n / 60.0

## Ein einzelner Flug. Angaben: Ziel, Startzeit, zweites Ziel, Nummer der Rakete. SPUR=1 druckt jede neue Ansage.
func t_auto() -> void:
	var args := OS.get_cmdline_user_args(); var to: String = args[1] if args.size() > 1 else "orbit"
	var s := crewed(ROCKETS[int(args[4]) if args.size() > 4 else 0], Pilot.AUTO, to, float(args[2]) if args.size() > 2 else 0.0); print("dv ", int(s.delta_v()))
	var secs := auto(s); print("%s: fertig %s, ende '%s' %s, %.0f s am Bildschirm, dv %d, Körper %d, Bahn %s, Hitze %.2f, v %.1f" % [to, s.pilot.done, s.outcome, s.pilot.stuck, secs, s.delta_v(), s.body, s.orbit(), s.max_heat, s.impact_speed])
	if s.outcome == "" and args.size() > 3: s.pilot.choose(s, args[3]); s.pilot.engaged = true; secs = auto(s); print("%s: fertig %s, ende '%s' %s, %.0f s, dv %d, Hitze %.2f, v %.1f" % [args[3], s.pilot.done, s.outcome, s.pilot.stuck, secs, s.delta_v(), s.max_heat, s.impact_speed])
	check(s.pilot.done or s.outcome in ["moon", "recovered"], "Kommt nicht an: %s %s" % [s.outcome, s.pilot.stuck]); verdict("AUTO")

## Ein Modul vom Boden bis an seinen Platz an der Station, geflogen vom Autopiloten.
func t_auto_modul() -> void:
	var slow := 0.0
	for way in ["forschung", "industrie", "menschen"]:
		var c := Campaign.new(33); c.decide(); c.find("s_space")["done"] = 1; c.find("s_orbit")["done"] = 1; c.next_week(); c.decide(way); c.agree(0); c.agree(1)
		c.team.money = 9000; c.team.levels.merge({"fracht": 1, "rampe": 3, "tank_l": 1, "luna": 1, "computer": 3}, true)
		c.add_module(0, "dock", Vector2i(4, 2)); c.add_module(1, "solar", Vector2i(3, 1)); c.build_module(0, "m1"); c.build_module(1, "m2")
		for p in 2:
			var uid := "m%d" % (p + 1); var stack := ["kapsel", "schirm", uid, "tank_m", "luna", "trenner", "tank_l", "merkur"]; c.progs[p].stack = stack; c.launch(p, [uid])
			var s := crewed(stack, Pilot.AUTO, "station", c.aloft[p]["start"], c.team.levels.duplicate()); s.berth = c.team.station.berth; var secs := auto(s); slow = maxf(slow, secs)
			print("  %s %s: angedockt %s, %.0f s am Bildschirm, dv %d, %s %s" % [way, uid, s.flags.get("dock_module", "nein"), secs, s.delta_v(), s.outcome, s.pilot.stuck])
			check(s.flags.get("dock_module", "") == uid and s.outcome == "", "%s: %s nicht angedockt" % [way, uid])
			if s.flags.has("dock_module"): c.dock_module(p, uid, s.now(), s.flags["dock_turn"])
			c.land(p, s.t)
	check(slow < 400.0, "Das Andocken dauert zu lange: %d s" % slow); verdict("AUTO_MODUL")

const ROCKETS := [CARRIER, ["kapsel", "schirm", "messgeraet", "tank_m", "luna", "trenner", "tank_l", "merkur"], ["sonde", "schirm", "tank_m", "wespe", "trenner", "tank_l", "merkur"],
	["kapsel_l", "schirm", "hitzeschild", "tank_l", "luna", "trenner", "tank_l", "tank_l", "titan"], ["kapsel", "schirm", "tank_m", "funke", "trenner", "tank_m", "tank_m", "merkur"], ["sonde", "schirm", "hitzeschild", "beine", "tank_l", "luna", "trenner", "tank_xl", "titan"]]

## Diese Rakete hat für den Mond zu wenig Treibstoff, das muss der Computer merken und sagen.
const SHORT := 4

## Viele Flüge zu einem Ziel und wieder heim. Angaben: Ziel, Zahl der Startzeiten, Nummer der Rakete.
func t_auto_viele() -> void:
	var args := OS.get_cmdline_user_args(); var to: String = args[1] if args.size() > 1 else "station"; var many := int(args[2]) if args.size() > 2 else 1
	for r in ROCKETS.size() if args.size() < 4 else [int(args[3])]:
		for k in many:
			var s := crewed(ROCKETS[r], Pilot.AUTO, to, 977.0 * k + 131.0 * r); s.targets.append_array(["wrack", "notruf"]); var secs := auto(s, 900.0); var there: bool = s.pilot.done or s.outcome == "moon"; var left := s.delta_v()
			var o := s.orbit(); var line := "%s Rakete %d Start %d: da %s nach %.0f s, dv %d, Bahn %.1f/%.1f %s %s" % [to, r, k, there, secs, left, o[1] / 1000.0, o[0] / 1000.0, s.outcome, s.pilot.stuck]
			if s.outcome == "": s.pilot.choose(s, "heim"); s.pilot.engaged = true; secs = auto(s, 900.0); line += " | heim %s nach %.0f s, dv %d, Hitze %.2f %s" % [s.outcome, secs, s.delta_v(), s.max_heat, s.pilot.stuck]
			print("  ", line); judge(r, to, there, s, line)
	verdict("AUTO_VIELE")

## Angekommen und heil daheim, außer mit zu wenig Treibstoff für den Mond. Dann muss er es sagen.
func judge(r: int, to: String, there: bool, s: Ship, line: String) -> void:
	if r == SHORT and to in ["mond", "landung"]: check(not there and s.outcome != "moon", "Reicht der Treibstoff doch? " + line)
	else: check(there and s.outcome in ["moon", "recovered"], line)

## Eine Person, die nur tut, was auf dem Schirm steht: Sie liest die Ansage mit Verzögerung, drückt ganze Tasten und trifft nie genau.
class Hand extends RefCounted:
	var late := 0.45
	var heard: Array = []
	var want := 0.0
	var rest := 0.0
	func act(s, now: float) -> void:
		var tell: Array = s.pilot.tell; heard.append([now + late, tell[0] if not tell.is_empty() else ""])
		var text := ""
		while heard.size() > 1 and heard[1][0] <= now: heard.pop_front()
		if heard[0][0] <= now: text = heard[0][1]
		rest -= 1.0 / 60.0; want = 0.0
		if text.begins_with("JETZT VOLLGAS") or text.begins_with("Vollgas") or text.begins_with("Aufstieg") or text.begins_with("Abheben"): want = 1.0
		elif text.begins_with("Zünden: noch"): var rest_dv := float(text.trim_prefix("Zünden: noch ").get_slice(" ", 0)); want = 1.0 if rest_dv > 12.0 else 0.12 if rest_dv > 1.0 else 0.0
		elif text.begins_with("Schub zurück") or text.begins_with("Wenig Schub"): want = 0.12
		elif text.begins_with("Schub auf"): want = text.to_float() if false else float(text.trim_prefix("Schub auf ").get_slice(" ", 0)) / 100.0
		elif text.begins_with("Treibstoff verbrennen") or text.begins_with("Tempo zum Ziel") or "abbremsen, bis" in text: want = s.pilot.push
		elif (text.begins_with("Stufe leer") or text.begins_with("Ballast") or text.begins_with("Schirm scharf")) and rest <= 0.0: s.next_stage(); rest = 0.8; heard.clear(); want = s.throttle
		s.throttle_input = 1.0 if want > s.throttle + 0.04 else -1.0 if want < s.throttle - 0.04 or want == 0.0 and s.throttle > 0.0 else 0.0
		if want == 0.0 and s.throttle <= 0.0 and s.skip_left <= 0.0 and s.can_warp() and not s.pilot.event.is_empty() and s.next_event().size() > 0 and s.next_event()[1] > 9.0: s.skip_to_event()
		if s.hands_off() and s.chute_armed: s.finish()
	## Stufe Flugplan: Die Ansage nennt Zeit, Tempo und Richtung. Gedreht wird selbst, auf 2° genau, gestoppt nach Gefühl der Anzeige „noch“.
	func plan(s, now: float) -> void:
		act(s, now); var aim: float = s.pilot.aim; if is_nan(aim) or s.grounded: return
		var off: float = angle_difference(s.ang, aim) - 0.03; s.turn_input = 0.0 if absf(off) < 0.02 else clampf(-(off * 2.0 - s.om * 1.2) * 2.0, -1.0, 1.0)

func by_hand(s: Ship, most := 900.0) -> float:
	var h := Hand.new(); var n := 0; var before := ""; if s.grounded and not s.ignited: s.next_stage()
	s.sas = 7 if s.pilot.mode == Pilot.NAVI else 0
	while s.outcome == "" and not s.pilot.done and s.pilot.stuck == "" and s.busy == null and n < most * 60.0:
		if s.pilot.mode == Pilot.PLAN: h.plan(s, n / 60.0)
		else: h.act(s, n / 60.0)
		frame(s, n); n += 1
		if OS.has_environment("SPUR") and not s.pilot.tell.is_empty():
			var word: String = s.pilot.tell[0].left(12)
			if word != before: before = word; print("    t%d b%d h%.1f v%.0f dv%d gas %.1f | %s | %s" % [s.t, s.body, s.altitude() / 1000.0, s.speed(), s.delta_v(), s.throttle, s.pilot.tell[0], s.pilot.tell[1]])
	s.throttle_input = 0.0; s.throttle = 0.0
	return n / 60.0

## Dieselben Flüge nach den Ansagen des Navigators. Angaben: Ziel, Zahl der Startzeiten, Nummer der Rakete oder nichts.
func t_navi_viele() -> void:
	var args := OS.get_cmdline_user_args(); var to: String = args[1] if args.size() > 1 else "station"; var many := int(args[2]) if args.size() > 2 else 1
	var how: String = args[4] if args.size() > 4 else Pilot.NAVI
	for r in ROCKETS.size() if args.size() < 4 else [int(args[3])]:
		for k in many:
			var s := crewed(ROCKETS[r], how, to, 977.0 * k + 131.0 * r); var secs := by_hand(s); var there: bool = s.pilot.done or s.outcome == "moon"; var o := s.orbit()
			var line := "%s %s Rakete %d Start %d: da %s nach %.0f s, dv %d, Bahn %.1f/%.1f %s v %.1f %s" % [how, to, r, k, there, secs, s.delta_v(), o[1] / 1000.0, o[0] / 1000.0, s.outcome, s.impact_speed, s.pilot.stuck]
			if s.outcome == "" and there: s.pilot.choose(s, "heim"); secs = by_hand(s); line += " | heim %s nach %.0f s, dv %d, Hitze %.2f %s" % [s.outcome, secs, s.delta_v(), s.max_heat, s.pilot.stuck]
			print("  ", line); judge(r, to, there, s, line)
	verdict("NAVI_VIELE")

## Kleine Raketen vom ersten Abend: Für die Umlaufbahn reicht es nicht. Der Probeflug sagt das vorher, und der Autopilot bringt alle heil herunter.
func t_auto_klein() -> void:
	for stack in [["kapsel", "schirm", "tank_s", "funke"], ["kapsel", "schirm", "tank_s", "tank_s", "funke"], ["kapsel", "schirm", "tank_s", "funke", "trenner", "tank_s", "tank_s", "funke"], ["kapsel", "schirm", "tank_m", "tank_s", "funke"]]:
		var s := crewed(stack, Pilot.AUTO, "orbit", 0.0, {}); while s.pilot.outlook().is_empty(): s.pilot.look_ahead(s)
		var said: Array = s.pilot.outlook(); var dv := s.delta_v(); auto(s, 600.0); print("  %s dv %d: %s, %s, höchstens %d m, v %.1f, Hitze %.2f %s" % [stack, dv, said, s.outcome, s.max_alt, s.impact_speed, s.max_heat, s.pilot.stuck])
		check(s.outcome == "recovered" or s.pilot.done, "%s: %s" % [stack, s.outcome]); check(said[1] == s.pilot.done, "Probeflug irrt: %s" % [said])
	var s := crewed(CARRIER, Pilot.NAVI, "orbit", 0.0, {}); var seen := {}
	for i in 12: s.pilot.cycle(s); seen[s.pilot.goal] = [s.pilot.knows(s), s.sas]
	check(seen.get("station", []) == [false, 0] and seen.get("mond", []) == [false, 0] and seen.get("orbit", []) == [true, 7], "Ziele ohne Forschung: %s" % seen)
	verdict("AUTO_KLEIN")

## Die Stufe Flugplan: Drehen und Schub macht die Person selbst.
func t_flugplan() -> void:
	for flight in [[0, "station"], [3, "station"], [5, "mond"]]:
		var s := crewed(ROCKETS[flight[0]], Pilot.PLAN, flight[1], 300.0); var secs := by_hand(s); print("  %s: %s nach %.0f s, dv %d" % [flight, s.pilot.done, secs, s.delta_v()])
		check(s.pilot.done and s.outcome == "", "%s kommt nicht an: %s %s" % [flight, s.outcome, s.pilot.stuck])
		s.pilot.choose(s, "heim"); by_hand(s); check(s.outcome == "recovered", "%s nicht heim: %s" % [flight, s.outcome])
	verdict("FLUGPLAN")

## Der Probeflug muss sagen, was dann wirklich passiert.
func t_probeflug() -> void:
	var args := OS.get_cmdline_user_args()
	for r in ROCKETS.size() if args.size() < 2 else [int(args[1])]:
		for to in ["station", "mond", "landung"]:
			var s := crewed(ROCKETS[r], Pilot.AUTO, to, 500.0); var frames := 0; var started := Time.get_ticks_msec()
			while s.pilot.outlook().is_empty() and frames < 3000: s.pilot.look_ahead(s); frames += 1
			print("  Rakete %d %s: %s nach %d Bildern, %.1f ms je Bild" % [r, to, s.pilot.outlook(), frames, (Time.get_ticks_msec() - started) / float(frames)])
			check(s.grounded and s.t == 0.0, "Der Probeflug bewegt das echte Schiff")
			var said: Array = s.pilot.outlook(); check(said.size() == 2 and said[1] == (r != SHORT or to == "station"), "Rakete %d %s: %s" % [r, to, said])
	verdict("PROBEFLUG")

## Ein Modul zur Mondbasis: aus der Mondumlaufbahn auf den Platz, danach wieder hoch und heim. Angaben: Ort, Stufe
func t_auto_basis() -> void:
	var args := OS.get_cmdline_user_args(); var how: String = args[2] if args.size() > 2 else Pilot.AUTO
	for site in (Array(Base.SITE_KEYS) if args.size() < 2 else [args[1]]):
		for k in 2:
			var c := with_base(site); var a := moon_ship(c, 0, ["kapsel", "schirm", "hitzeschild", "trenner", "beine", "tank_m", "tank_m", "luna"]); var s = a[0]; moon_orbit(s, 9000.0 + k * 5000.0, k * 2.1)
			s.pilot = Pilot.new(how); s.pilot.choose(s, "landung"); s.pilot.engaged = how == Pilot.AUTO; var secs := auto(s, 900.0) if how == Pilot.AUTO else by_hand(s)
			var line := "%s %d: %s nach %.0f s, %.0f m daneben, v %.1f, dv %d %s" % [site, k, s.outcome if s.outcome != "" else "gelandet" if s.grounded else "nicht unten", secs, s.site_gap(), s.impact_speed, s.delta_v(), s.pilot.stuck]
			check(s.grounded and s.outcome == "" and s.at_base() and absf(s.site_gap()) < (60.0 if how == Pilot.AUTO else 400.0), line)
			if s.grounded and s.outcome == "":
				s.refuel_at_base(true); s.pilot.choose(s, "heim"); s.pilot.engaged = how == Pilot.AUTO; secs = auto(s, 900.0) if how == Pilot.AUTO else by_hand(s)
				line += " | heim %s nach %.0f s, dv %d, Hitze %.2f %s" % [s.outcome, secs, s.delta_v(), s.max_heat, s.pilot.stuck]; check(s.outcome == "recovered", line)
			print("  ", line)
	verdict("AUTO_BASIS")

## Der Probeflug darf nichts versprechen: Was er über den Heimweg sagt, muss der Autopilot danach auch fliegen.
## Schwere Kapseln ohne Trenner, und die Mondbasis, solange es dort noch keinen Treibstoff gibt.
func t_probeflug_heim() -> void:
	var trips: Array = []
	for stack in [["kapsel", "schirm", "hitzeschild", "tank_l", "tank_l", "titan"], ["kapsel", "schirm", "tank_l", "tank_l", "merkur"], ["kapsel", "schirm", "tank_xl", "titan"], ["kapsel", "tank_m", "luna", "trenner", "tank_l", "merkur"]]:
		trips.append([crewed(stack, Pilot.AUTO, "orbit", 400.0), stack.has("schirm")])
	for part in [1.0, 0.4, 0.3]:
		var s = moon_ship(with_base("ebene"), 0, ["kapsel", "schirm", "beine", "tank_m", "luna"])[0]; moon_orbit(s, 9000.0, 1.0); s.moon = func() -> Dictionary: return {"open": false, "boxes": [], "tank": 50}
		s.bottom()["fuel"] *= part; s.pilot = Pilot.new(Pilot.AUTO); s.pilot.choose(s, "landung"); s.pilot.engaged = true; trips.append([s, part == 1.0])
	for trip in trips:
		var s = trip[0]
		while s.pilot.outlook().is_empty(): s.pilot.look_ahead(s)
		var said: Array = s.pilot.outlook(); auto(s, 900.0); check(s.outcome == "", "Kommt nicht an: %s" % s.pilot.stuck)
		s.pilot.choose(s, "heim"); s.pilot.engaged = true; auto(s, 900.0)
		var line := "%s | heim '%s' v %.1f %s" % [said, s.outcome, s.impact_speed, s.pilot.stuck]; print("  ", line); check(said[1] == trip[1] and (s.outcome == "recovered") == trip[1], line)
	verdict("PROBEFLUG_HEIM")

## Am Mars gibt es nur Ziele, die dort auch etwas bewirken.
func t_ziele_fern() -> void:
	var s := crewed(CARRIER, Pilot.NAVI, "orbit"); check("heim" not in s.pilot.goals(s) and "landung" in s.pilot.goals(s), "Rampe: %s" % [s.pilot.goals(s)])
	s.grounded = false; s.body = Bodies.MARS; s.targets.append("erde"); check("erde" in s.pilot.goals(s) and not s.pilot.goals(s).any(func(id: String) -> bool: return Pilot.GOALS.has(id)), "Mars: %s" % [s.pilot.goals(s)])
	verdict("ZIELE_FERN")
