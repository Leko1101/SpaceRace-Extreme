extends "res://tests/fotos.gd"
## Prüft die Höhepunkte: Summe der Abrechnung, getrennte Bildhälften, freie Eingaben, Wochenende und letzte Woche.
## Aufruf: XDG_DATA_HOME=$(mktemp -d) godot --path . -s tests/hoehepunkte.gd   (braucht einen Bildschirm, etwa 1 min). Endet mit 1 bei Fehlern.
const Result = preload("res://scripts/result.gd")
var errors := 0
var checks := 0

class Silent extends Node:
	var heard: Array = []
	func play(s: String) -> void: heard.append(s)
	func set_engine(_p: int, _v: float) -> void: pass

func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond: errors += 1; print("FEHLER: ", what)

func pic(r := Rect2i(0, 0, 1280, 720)) -> PackedByteArray:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(r).get_data()

func run() -> void:
	root.size = Vector2i(1280, 720)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await wait(0.5)
	var parts: Array = Array(OS.get_cmdline_user_args())      # einzelne Teile laufen auch nebeneinander
	for part in (parts if not parts.is_empty() else ["summen", "viele", "verfliegen", "haelften", "eingaben", "woche", "projekte", "zufall"]):
		await call(part); print(part, " geprüft, bisher ", checks, " Prüfungen, ", errors, " Fehler")
	quit(1 if errors > 0 else 0)

## Die Summe muss genau der Gutschrift entsprechen, und die Zeilen müssen sie ergeben.
func summen() -> void:
	# Name, Rakete, Himmelskörper, Höhe, Tempo nach unten
	var life := {"uid": "x9", "base": "tank_s", "tier": 2, "name": "Tank S „Katze“", "traits": [{"id": "life", "value": 1.0}]}
	load("res://scripts/market.gd").register(life)
	for v in [["erfolg", LANDER, 0, 1.0, 3.0], ["bruch", TWO_STAGES, 0, 5.0, 60.0], ["abbruch", TWO_STAGES, 0, 26000.0, 0.0], ["mond", ["kapsel", "beine", "messgeraet", "tank_m"], 1, 5.0, 3.0, ""], ["mondbruch", LANDER, 1, 5.0, 70.0], ["leben", ["kapsel", "x9"], 0, 5.0, 40.0, "s_back"], ["verglueht", TWO_STAGES, 0, 9000.0, 150.0]]:
		await fresh(3); var camp = main.camp
		for i in 2: camp.progs[i].items["x9"] = life; camp.progs[i].money = 3000
		var s = await launch(v[1], v[1])
		# erst Höhe holen, damit es Rekord, Meilensteine und Messwerte gibt
		var had := [camp.team.money, camp.team.wissen]
		for i in 2: put(s[i], 0, 0.0, 121000.0, 0.0, 10.0)
		await wait(0.2)
		for i in 2: put(s[i], v[2], 0.0, [100000.0, 25000.0][v[2]] + v[3], 1100.0 if v[0] == "verglueht" else 0.0, -v[4]); s[i].heat = 0.97 if v[0] == "verglueht" else 0.0
		if v[0] == "abbruch": Input.action_press("p0_abort"); Input.action_press("p1_abort")
		var t := 0.0
		while main.views[0].mode != "ergebnis" or main.views[1].mode != "ergebnis":
			await wait(0.1); t += 0.1
			if t > 8.0: break
		Input.action_release("p0_abort"); Input.action_release("p1_abort")
		# Beide zahlen auf dasselbe Konto: Zusammen müssen die Abrechnungen die Gutschrift ergeben.
		var both := [main.views[0].earned[0] + main.views[1].earned[0], main.views[0].earned[1] + main.views[1].earned[1]]
		ok(both == [camp.team.money - had[0], camp.team.wissen - had[1]], "%s: Summen %s, gutgeschrieben %s" % [v[0], both, [camp.team.money - had[0], camp.team.wissen - had[1]]])
		ok(both[0] > 0, "%s: Testflug bringt nichts ein" % v[0])
		for i in 2:
			var view = main.views[i]; var sum := [0, 0]
			for l in view.result_lines:
				var a: Array = Result.amounts(l[1])
				if not a.is_empty(): sum[0] += a[0]; sum[1] += a[1]
			ok(view.mode == "ergebnis", "%s: keine Abrechnung" % v[0])
			ok(sum == view.earned, "%s Spieler %d: Zeilen ergeben %s, Summe %s, %s" % [v[0], i + 1, sum, view.earned, view.result_lines])
		print("  ", v[0], " ", s[0].outcome, " ", main.views[0].earned, " in ", main.views[0].result_lines.size(), " Zeilen")

## Sehr viele Zeilen, auch mit gleichen Namen: Jede wird gezeichnet, und zusammen ergeben sie die gezeichnete Summe.
func viele() -> void:
	await fresh(3); var camp = main.camp
	for i in 2:
		for k in 6:
			var it := {"uid": "y%d" % k, "base": "tank_s", "tier": 2, "name": "Tank S „Katze“", "traits": [{"id": "fuel", "value": 1.1}]}
			load("res://scripts/market.gd").register(it); camp.progs[i].items[it["uid"]] = it
	var stack := ["kapsel", "y0", "y1", "y2", "y3", "y4", "y5", "funke"]
	var s = await launch(stack, stack)
	var had := [camp.team.money, camp.team.wissen]
	var longest: Array = []
	for i in 2: s[i].max_alt = 1.2e6; put(s[i], 1, 0.0, 25001.0, 0.0, -70.0)
	for m in load("res://scripts/parts.gd").MILESTONES: for i in 2: s[i].flags[m["id"]] = true
	while main.views[0].mode != "ergebnis" or main.views[1].mode != "ergebnis": await process_frame
	var real: Array = [main.views[0].earned.duplicate(), main.views[1].earned.duplicate()]
	for i in 2:
		var view = main.views[i]
		await drawn(view, "echter Flug, Spieler %d" % (i + 1), [15, 0][i])
		if i == 1:
			var both: Array = [real[0][0] + real[1][0], real[0][1] + real[1][1]]
			ok(both == [camp.team.money - had[0], camp.team.wissen - had[1]], "Viele Zeilen: Summe %s nicht gutgeschrieben" % [both])
		if i == 0: longest = view.result_lines.duplicate()
		view.result_lines = longest.duplicate()
		# dieselben Zeilen doppelt, wie sie bei gleichen Namen aussehen
		view.result_lines = (view.result_lines + view.result_lines).slice(0, 26) + [["Nachschub für die Station", "+1080 €  +40 Wissen"], ["Nachschub für die Station", "+1080 €  +40 Wissen"], ["Wette", "-150 €"]]
		view.earned = many_sum(view.result_lines)
		await drawn(view, "doppelte Namen, Spieler %d" % (i + 1), 29)

func drawn(view, what: String, least: int) -> void:
	view.queue_redraw(); await pic()
	var sum := [0, 0]; var y := 0.0
	for r in view.result.rows:
		sum[0] += r[0]; sum[1] += r[1]
		ok(r[2] > y and r[2] < view.size.y - 128.0, "%s: Zeile liegt falsch" % what); y = r[2]
	ok(view.result_lines.size() >= least, "%s: nur %d Zeilen" % [what, view.result_lines.size()])
	ok(sum == view.result.total, "%s: sichtbare Zeilen ergeben %s, darunter steht %s" % [what, sum, view.result.total])
	print("  ", what, " ", view.result_lines.size(), " Zeilen, Summe ", view.result.total)

## Nach dem Verglühen darf die helle Triebwerksspur Feuer und Trümmer nicht zudecken.
func verfliegen() -> void:
	for v in [[1120.0, -140.0], [-1120.0, -140.0], [400.0, -1300.0], [1700.0, 300.0]]:
		await fresh(3)
		var s = await launch(["kapsel_l", "tank_l", "merkur"], ["kapsel_l", "tank_l", "merkur"])
		for i in 2: put(s[i], 0, 0.0, 109000.0, v[0], v[1], atan2(v[1], v[0]) + PI * i); s[i].heat = 0.7; s[i].throttle = 1.0
		while s[0].outcome == "" or s[1].outcome == "": await process_frame
		await wait(0.4)
		for i in 2:
			var big := 0.0
			for p in main.views[i].flight.effects.puffs: if not p.fire: big = maxf(big, p.size)
			ok(s[i].burned and big < 6.0, "Spur nach dem Verglühen %.1f m groß, Tempo %s" % [big, v])
		await wait(0.3)

## Explosion und Landung ändern in der anderen Hälfte keinen Bildpunkt.
func haelften() -> void:
	for who in 2:
		for where in 2:
			await fresh(3)
			var rest := Rect2i(638, 0, 642, 720) if who == 0 else Rect2i(0, 0, 642, 720)
			rich(main.camp.progs[who]); main.camp.progs[who].stack = LANDER.duplicate(); main.views[who].launch()
			await wait(0.2)
			var s = main.views[who].ship
			put(s, where, 0.0, [100000.0, 25000.0][where] + 60.0, 0.0, -50.0)
			await wait(0.4)   # Meldungen über erfüllte Aufträge kommen vorher an
			var clean := await pic(rest)
			while s.outcome == "": await process_frame
			for k in 14: ok(await pic(rest) == clean, "Explosion von Spieler %d ändert die andere Hälfte, Bild %d" % [who + 1, k])
			ok(main.views[who].flight.effects.blast >= 0.0, "Keine Explosion")
			await wait(0.5); ok(main.views[who].flight.position == Vector2.ZERO and main.views[who].flight.scale == Vector2.ONE, "Bild bleibt nach dem Wackeln verschoben")

func eingaben() -> void:
	# Spieler 1 explodiert oder landet, Spieler 2 bedient den Hangar und umgekehrt
	for who in 2:
		for way in ["absturz", "mond"]:
			await fresh(3)
			var other: int = 1 - who
			rich(main.camp.progs[who]); main.camp.progs[who].stack = LANDER.duplicate(); main.views[who].launch(); await wait(0.2)
			var s = main.views[who].ship
			if way == "mond": put(s, 1, 0.0, 25001.0, 0.0, -3.0)
			else: put(s, 0, 0.0, 100005.0, 0.0, -50.0)
			while s.outcome == "": await process_frame
			var tab: int = main.views[other].hangar.tab
			await tap("p%d_tab_next" % other); ok(main.views[other].hangar.tab == tab + 1, "%s von Spieler %d hält den anderen auf" % [way, who + 1])
			await tap("p%d_menu" % other); await wait(0.3); ok(main.state == "pause", "Pause geht nicht während %s" % way)
			await tap("p%d_menu" % other); await wait(0.3); ok(main.state == "spiel", "Weiter geht nicht")
			var t := 0.0
			while main.views[who].mode == "flug" and t < 4.0: await wait(0.1); t += 0.1
			ok(main.views[who].mode == "ergebnis", "Keine Abrechnung nach %s" % way)
			await wait(0.1); await tap("p%d_ok" % who); ok(main.views[who].mode == "hangar", "Abrechnung lässt sich nicht schließen")
	# Zweites Leben: Schub und Lenken gehen weiter
	await fresh(3)
	var life := {"uid": "x9", "base": "tank_s", "tier": 2, "name": "Tank S „Katze“", "traits": [{"id": "life", "value": 1.0}]}
	load("res://scripts/market.gd").register(life)
	for i in 2: main.camp.progs[i].items["x9"] = life
	var s = await launch(["kapsel", "x9", "funke"], ["kapsel", "x9", "funke"])
	for i in 2: put(s[i], 0, 0.0, 109000.0, 1150.0, -150.0, PI); s[i].heat = 0.99
	while s[0].life_used == "" or s[1].life_used == "": await process_frame
	for i in 2:
		ok(main.views[i].flight.effects.saved >= 0.0 and main.views[i].flight.effects.blast < 0.0, "Zweites Leben sieht falsch aus")
		await hold("p%d_thr_up" % i, 0.15); ok(s[i].throttle > 0.1, "Kein Schub während des Zweiten Lebens")
	# Wochenbericht: ein Druck geht weiter, für beide Spieler
	for i in 2:
		await fresh(5); week_over()
		while main.state != "bericht": await process_frame
		await tap("p%d_ok" % i); ok(main.state == "bericht", "Bericht verschwindet zu früh")
		await wait(1.0); await tap("p%d_ok" % i); ok(main.state == "auswahl", "Nach dem Bericht kommt keine Besprechung")
	# Die Mondlandung ist ein Meilenstein, das Spiel geht weiter
	await fresh(3); var camp = main.camp
	for id in ["s_flyby", "s_probe"]: camp.find(id)["done"] = 2
	s = await launch(LANDER, LANDER); put(s[0], 1, 0.0, 25001.0, 0.0, -3.0)
	while main.views[0].mode == "flug": await process_frame
	ok(camp.find("moon")["done"] == 3 and main.state == "spiel" and main.views[1].mode == "flug" and not camp.over, "Mondlandung beendet das Spiel")
	await wait(0.2); await tap("p0_ok"); ok(main.views[0].mode == "hangar", "Nach dem Mond geht es nicht weiter")

## Wochenende: wartet auf laufende Flüge und auf die Abrechnung, Üben kostet nichts, nach Woche 12 kommt die Bilanz.
func woche() -> void:
	await fresh(3); var camp = main.camp
	for i in 2: rich(camp.progs[i]); camp.progs[i].stack = LANDER.duplicate()
	for k in 3: camp.launch(0, []); camp.land(0, 100.0)
	ok(camp.starts_left(0) == 0 and camp.is_waiting(0), "Nach drei Starts nicht fertig")
	var had := [camp.team.money, camp.progs[0].flights, camp.day()]
	main.views[0].launch(); await wait(0.1); ok(main.views[0].simulation, "Vierter Start ist keine Übung")
	put(main.views[0].ship, 0, 0.0, 100001.0, 0.0, -2.0); main.views[0].ship.max_alt = 9000.0
	while main.views[0].mode == "flug": await process_frame
	ok(had == [camp.team.money, camp.progs[0].flights, camp.day()] and main.views[0].earned == [0, 0], "Übung kostet oder bringt etwas")
	# Spieler 2 fliegt den letzten Start: Woche wartet auf Landung und Abrechnung
	for k in 2: camp.launch(1, []); camp.land(1, 100.0)
	main.views[1].launch(); await wait(0.3); ok(main.state == "spiel" and not main.views[1].simulation, "Woche endet mitten im Flug")
	put(main.views[1].ship, 0, 0.0, 100001.0, 0.0, -2.0); main.views[1].ship.max_alt = 9000.0
	while main.views[1].mode == "flug": await process_frame
	await wait(0.4); ok(main.state == "spiel", "Bericht verdeckt die letzte Abrechnung"); await tap("p1_ok"); await wait(0.2); ok(main.state == "bericht" and camp.week == 4, "Nach der Abrechnung kommt kein Bericht")
	# Letzte Woche: Bericht, Bilanz, Titelbild. Der Stand zeigt nach dem Laden wieder die Bilanz.
	for i in 2:
		await fresh(12); week_over()
		while main.state != "bericht": await process_frame
		ok(main.camp.over, "Nach Woche 12 geht es weiter")
		await wait(1.0); await tap("p%d_ok" % i); await sail("", i); ok(main.state == "bilanz", "Keine Bilanz, sondern " + main.state)
		await tap("p%d_ok" % i); ok(main.state == "bilanz", "Bilanz verschwindet zu früh")
		main.save_game(); main._use(main._read(main.SAVE_PATH)); ok(main.camp.over, "Ende nicht gespeichert")
		await wait(1.8); await tap("p%d_ok" % i); ok(main.state == "titel", "Bilanz lässt sich nicht schließen")
		await wait(0.4); await tap("p%d_ok" % i); await wait(0.1); await sail("", i); ok(main.state == "bilanz", "Fortsetzen zeigt die Bilanz nicht: " + main.state)
	# Überschrift sagt, was wirklich gelang
	var S = load("res://scripts/summary.gd"); var c = Campaign.new(3); var seen: Array = [S.verdict(c)[0]]
	for id in ["s_space", "s_orbit", "s_station", "s_flyby", "s_probe", "moon"]: c.find(id)["done"] = 2; seen.append(S.verdict(c)[0])
	for k in seen.size(): ok(seen.count(seen[k]) == 1, "Gleiche Überschrift für Verschiedenes")

## Bericht und Bilanz mit Bauprojekten: Die Zeilen ergeben genau, was auf das Konto kam, auch mit Waren, Fähren, einem Lohn zum
## Wochenende und zusammengefasst. Der längste Bericht passt auf den Schirm.
func projekte() -> void:
	const Report = preload("res://scripts/report.gd")
	var Parts = load("res://scripts/parts.gd")
	var before: Dictionary = Parts.playable.duplicate()
	for k in Parts.playable: Parts.playable[k] = true
	var goods := false; var bonus := 0
	for kind in ["forschung", "industrie", "menschen"]:
		await fresh(3); var camp = main.camp; var st = camp.team.station
		for id in ["emeka", "ines", "bo", "juno"]: camp.team.crew.join(id)
		# Der Station fehlt zum Ziel nur noch ein Modul, das eine Frachtlinie bringt
		camp.team.sats = 3; camp.team.money = 30000; st.kind = kind; st.project = {"kind": kind, "lead": 0, "week": 2}; st.manual = 2; st.lines = 1
		for l in [["solar", 2, 2], ["dock", 4, 2], ["labor", 3, 1], ["wohnen", 2, 1], ["werk", 5, 2], ["solar", 3, 3]]: st.add(l[0], Vector2i(l[1], l[2]))
		for m in st.modules: m["state"] = "gebaut"
		st.projects = st.projects.duplicate(true); st.projects[kind]["goal"] = {"platz": st.measure(st.built())["platz"] + 1}; st.projects[kind]["extra"] = {}
		st.add("wohnen", Vector2i(4, 1))
		var b = camp.team.base; b.found("ebene", "industrie", 0, 2); b.modules[0]["state"] = "gebaut"; b.pickups = 2; b.lines = 1; b.goods = {"treibstoff": 2, "bauteile": 5, "schmuck": 1}
		for week in 3:
			var had := [camp.team.money, camp.team.wissen]; var r: Dictionary = camp.next_week()
			var real := [camp.team.money - had[0], camp.team.wissen - had[1]]
			for most in [99, 6, 1]:
				var sum := [0, 0]
				for l in Report.rows(r, most): sum[0] += l[1]; sum[1] += l[2]
				ok(sum == real, "%s Woche %d, höchstens %d Zeilen: %s, auf dem Konto %s" % [kind, r["week"], most, sum, real])
			goods = goods or not Report.events(r).is_empty(); bonus += r["shares"].filter(func(s): return s["bonus"] != [0, 0]).size()
			ok(Report.events(r).size() == r["goods"].size(), "Waren fehlen im Bericht")
			if camp.asking() if camp.has_method("asking") else camp.plan["stage"] != "planung": camp.decide(kind)
	ok(goods, "Kein Bericht mit Waren geprüft"); ok(bonus >= 3, "Kein Projekt wurde am Wochenende fertig: %d" % bonus)
	# Der längste Bericht: sieben Projekte mit allem, was passieren kann
	await fresh(5); var camp = main.camp; var names: Array = camp.team.projects.values().map(func(p): return p.name); var ferry := ["Mit der Mondfähre angekommen", "3 Treibstoff, 4 Bauteile, 2 Mondschmuck"]
	for many in [1, 3, 7]:
		var r := {"week": 11, "own": [["Förderung", 900], ["Satelliten (12, 8 im Netz)", 1440], ["Ines kauft einen aufblasbaren Mond", -60]], "shares": [], "missed": ["Nachschub für die Station", "Tief über dem Mond", "Sanfte Landung", "Wrack bergen"], "done": []}
		for k in many: r["shares"].append({"name": names[k], "lines": [[names[k], 800], ["Frachtlinie bringt Wohnmodul", -650], ["Frachtlinie bringt Sternwarte", -600], ["Frachtlinie wartet: zu wenig Geld", 0]], "made": [["Hergestellt", "3 Treibstoff, 4 Bauteile"], ferry, ["Meteorit! Eine Woche still", "Sternwarte"]], "wissen": 45, "bonus": [2500, 80]})
		for k in 5 + many * 2: r["done"].append([k % 2, "Modul angedockt: Sternwarte"])
		main.report = r; main.report_view.open(); main.state = "bericht"; main.overlay.queue_redraw(); await wait(0.1); await pic()
		ok(main.report_view.ends[0] <= -8.0 and main.report_view.ends[1] <= 1.0 and main.report_view.ends[0] > -400.0, "Bericht mit %d Projekten ragt hinaus: %s" % [many, main.report_view.ends])
		await shot("bericht_%d" % many)
	# Bilanz mit allen Projekten
	var last: Dictionary = {}
	for p in camp.team.projects.values():
		last = p.projects if not p.projects.is_empty() else last
		if p.projects.is_empty(): p.projects = last
		p.modules = [{"uid": "q0", "type": "solar" if p.order.is_empty() else p.order[0], "state": "gebaut", "x": 1, "y": 1, "name": "Modul"}]; p.finished = [["forschung", 4], ["menschen", 9]]
	var ship = camp.team.projects["starship"]; ship.kind = "forschung"; ship.project = {"kind": "forschung", "lead": 0, "week": 9}; ship.depart(camp)     # es steht erst nach dem Start in der Bilanz
	var list: Array = load("res://scripts/summary.gd").projects(camp)
	ok(list.size() == camp.team.projects.size() and list.all(func(l): return l[1].begins_with("1 Modul, 2 Projekte") or l[0] == "Sternenschiff" and l[1].begins_with("Rumpf")), "Bilanz fragt nicht jedes Projekt: %s" % [list])
	camp.over = true; main._start(); await sail(); ok(main.state == "bilanz", "Nach dem Ende kommt " + main.state); await wait(2.0); await pic(); await shot("bilanz_alle")
	Parts.playable = before

## Effekte dürfen den gemeinsamen Zufall nicht anfassen, sonst fallen Fundstücke und zickige Triebwerke anders aus.
func zufall() -> void:
	await fresh(3)
	var s = await launch(TWO_STAGES, LANDER)
	for i in 2: put(s[i], 0, 0.0, 100000.3, 0.0, -50.0)
	seed(77); var want := randi(); seed(77)
	for i in 2: main.views[i].flight.effects.explode(); main.views[i].flight.effects._touch(s[i])
	for k in 30:
		for i in 2: s[i].thrust_now = 50.0; main.views[i].flight.effects.step(0.016)
	ok(randi() == want, "Effekte verbrauchen gemeinsamen Zufall")
