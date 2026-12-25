extends "res://tests/fotos.gd"
## Prüft die Höhepunkte: Summe der Abrechnung, geheime Gebote bis zum Umdrehen, getrennte Bildhälften und freie Eingaben.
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
	for part in (parts if not parts.is_empty() else ["summen", "viele", "verfliegen", "funken", "gebote", "haelften", "eingaben", "duell", "zufall"]):
		await call(part); print(part, " geprüft, bisher ", checks, " Prüfungen, ", errors, " Fehler")
	quit(1 if errors > 0 else 0)

## Die Summe muss genau der Gutschrift entsprechen, und die Zeilen müssen sie ergeben.
func summen() -> void:
	# Name, Rakete, Himmelskörper, Höhe, Tempo nach unten, Wette, Abbruch
	var life := {"uid": "x9", "base": "tank_s", "tier": 2, "name": "Tank S „Katze“", "traits": [{"id": "life", "value": 1.0}]}
	load("res://scripts/market.gd").register(life)
	for v in [["erfolg", LANDER, 0, 1.0, 3.0, "s_back"], ["bruch", TWO_STAGES, 0, 5.0, 60.0, "s_back"], ["abbruch", TWO_STAGES, 0, 26000.0, 0.0, "s_oret"], ["mond", ["kapsel", "beine", "messgeraet", "tank_m", "luna"], 1, 5.0, 3.0, ""], ["mondbruch", LANDER, 1, 5.0, 70.0, ""], ["leben", ["kapsel", "x9", "funke"], 0, 5.0, 40.0, "s_back"], ["verglueht", TWO_STAGES, 0, 9000.0, 150.0, "s_orbit"]]:
		await fresh(3); var camp = main.camp; camp.find("moon")["locked"] = true
		for i in 2: camp.progs[i].items["x9"] = life; camp.progs[i].money = 3000
		var s = await launch(v[1], v[1])
		for i in 2:
			if v[5] != "": camp.change_bet(i, v[5], 1); camp.change_bet(i, v[5], 1)
		# erst Höhe holen, damit es Rekord, Meilensteine und Messwerte gibt
		var had := [0, 1].map(func(i): return [main.views[i].before[0], main.views[i].before[1]])
		for i in 2: put(s[i], 0, 0.0, 121000.0, 0.0, 10.0)
		await wait(0.2)
		for i in 2: put(s[i], v[2], 0.0, [100000.0, 25000.0][v[2]] + v[3], 1100.0 if v[0] == "verglueht" else 0.0, -v[4]); s[i].heat = 0.97 if v[0] == "verglueht" else 0.0
		if v[0] == "abbruch": Input.action_press("p0_abort"); Input.action_press("p1_abort")
		var t := 0.0
		while main.views[0].mode != "ergebnis" or main.views[1].mode != "ergebnis":
			await wait(0.1); t += 0.1
			if t > 8.0: break
		Input.action_release("p0_abort"); Input.action_release("p1_abort")
		for i in 2:
			var view = main.views[i]; var p = camp.progs[i]; var sum := [0, 0]
			for l in view.result_lines:
				var a: Array = Result.amounts(l[1])
				if not a.is_empty(): sum[0] += a[0]; sum[1] += a[1]
			ok(view.mode == "ergebnis", "%s: keine Abrechnung" % v[0])
			ok(view.earned == [p.money - had[i][0], p.wissen - had[i][1]], "%s Spieler %d: Summe %s, gutgeschrieben %s" % [v[0], i + 1, view.earned, [p.money - had[i][0], p.wissen - had[i][1]]])
			ok(sum == view.earned, "%s Spieler %d: Zeilen ergeben %s, Summe %s, %s" % [v[0], i + 1, sum, view.earned, view.result_lines])
			ok(view.earned[0] > 0, "%s: Testflug bringt nichts ein" % v[0])
		print("  ", v[0], " ", s[0].outcome, " ", main.views[0].earned, " in ", main.views[0].result_lines.size(), " Zeilen")

## Sehr viele Zeilen, auch mit gleichen Namen: Jede wird gezeichnet, und zusammen ergeben sie die gezeichnete Summe.
func viele() -> void:
	await fresh(3); var camp = main.camp; camp.find("moon")["locked"] = true
	for i in 2:
		for k in 6:
			var it := {"uid": "y%d" % k, "base": "tank_s", "tier": 2, "name": "Tank S „Katze“", "traits": [{"id": "fuel", "value": 1.1}]}
			load("res://scripts/market.gd").register(it); camp.progs[i].items[it["uid"]] = it
	var stack := ["kapsel", "y0", "y1", "y2", "y3", "y4", "y5", "funke"]
	var s = await launch(stack, stack)
	var had := [0, 1].map(func(i): return main.views[i].before.duplicate())
	for i in 2: s[i].max_alt = 1.2e6; put(s[i], 1, 0.0, 25001.0, 0.0, -70.0)
	for m in load("res://scripts/parts.gd").MILESTONES: for i in 2: s[i].flags[m["id"]] = true
	while main.views[0].mode != "ergebnis" or main.views[1].mode != "ergebnis": await process_frame
	for i in 2:
		var view = main.views[i]; var p = camp.progs[i]
		await drawn(view, "echter Flug, Spieler %d" % (i + 1), 15)
		ok(view.result.total == [p.money - had[i][0], p.wissen - had[i][1]], "Viele Zeilen: Summe %s nicht gutgeschrieben" % [view.result.total])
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

## Das Feuerwerk lässt Überschrift und Tafeln in Ruhe: Dort bleibt jeder Bildpunkt gleich.
func funken() -> void:
	for who in 2:
		await fresh(9); main.camp.winner = who
		while main.state != "sieg": await process_frame
		main.set_process(false); var v = main.victory; var base: Array = []; var lit := false; var whole := PackedByteArray()
		for k in 40:
			v.time = v.lead + v.READY + 1.0 + k * 0.31; main.overlay.queue_redraw()
			var got: Array = []
			for box in v.quiet(main.overlay.size): got.append(await pic(Rect2i(box)))
			var side := await pic(Rect2i(0, 60, 250, 180))
			if k == 0: base = got; whole = side
			ok(got == base, "Funken auf Schrift oder Tafel, Bild %d" % k)
			lit = lit or side != whole
		ok(lit, "Gar kein Feuerwerk zu sehen")
		main.set_process(true)

## Vor dem Umdrehen gleicht jedes Bild dem ohne Gebote, und es klingt gleich.
func gebote() -> void:
	var real = main.sfx
	var stub := Silent.new(); main.add_child(stub)
	var base := {}
	for v in [["keins", [0, 0], [0, 0]], ["eins", [450, 0], [0, 0]], ["zwei", [0, 620], [0, 900]], ["gleich", [900, 900], [900, 900]]]:
		await fresh(5); var camp = main.camp
		for i in 2: rich(camp.progs[i])
		camp.offers[0]["bids"] = v[1].duplicate(); camp.offers[2]["bids"] = v[2].duplicate()
		main.sfx = stub; stub.heard.clear()
		camp.skip_week(0); camp.skip_week(1)
		while main.state != "bericht": await process_frame
		main.set_process(false); main.sfx = stub
		var r = main.report_view
		r.time = 0.0
		var end: float = r.FIRST + r.TURN
		while r.time < end - 0.02: r.step(0.01)
		var got := [stub.heard.duplicate()]
		for t in [0.0, 0.5, 1.0, 1.4, end + r.FLIP * 0.45]:
			r.time = t; main.overlay.queue_redraw(); got.append(await pic())
		if base.is_empty(): base = {"got": got}
		for k in got.size(): ok(got[k] == base["got"][k], "Aufdecken verrät Gebote: Fall %s, Schritt %d" % [v[0], k])
		# drittes Teil allein: bis zu seinem Umdrehen darf es nichts verraten
		if v[0] in ["keins", "zwei"]:
			camp = main.camp; main.report["auctions"][0]["bids"] = [0, 0]; main.report["auctions"][0]["winner"] = -1
			r.time = end + 2.0 * r.STEP - 0.02; main.overlay.queue_redraw(); var late := await pic()
			if v[0] == "keins": base["late"] = late
			else: ok(late == base["late"], "Drittes Teil verrät ein Gebot vor dem Umdrehen")
		r.time = 99.0; main.overlay.queue_redraw(); var last := await pic()
		if v[0] == "keins": base["last"] = last
		elif v[0] == "eins": ok(last != base["last"], "Aufgedeckt sieht man kein Gebot")
		main.set_process(true)
	main.sfx = real; stub.queue_free()

## Explosion und Landung ändern in der anderen Hälfte keinen Bildpunkt.
func haelften() -> void:
	for who in 2:
		for where in 2:
			await fresh(3); main.camp.find("moon")["locked"] = true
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
			await fresh(3); main.camp.find("moon")["locked"] = true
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
	# Aufdecken: der erste Druck deckt auf, der zweite geht weiter, für beide Spieler
	for i in 2:
		await fresh(5); main.camp.skip_week(0); main.camp.skip_week(1)
		while main.state != "bericht": await process_frame
		await wait(1.1); await tap("p%d_ok" % i); ok(main.state == "bericht" and main.report_view.done(), "Erster Druck deckt nicht auf")
		await wait(0.4); await tap("p%d_ok" % i); ok(main.state == "auswahl", "Zweiter Druck geht nicht weiter")
	# Sieg: Landung bleibt kurz stehen, ein Druck holt das Siegbild, der nächste startet neu
	for i in 2:
		await fresh(3); main.camp.clocks[1] = 21.0
		for id in ["s_probe", "s_mret"]: main.camp.find(id)["done"] = [2, 2]
		rich(main.camp.progs[0]); main.camp.progs[0].stack = LANDER.duplicate(); main.views[0].launch(); await wait(0.2)
		put(main.views[0].ship, 1, 0.0, 25001.0, 0.0, -3.0)
		while main.state != "sieg": await process_frame
		ok(not main.victory.covers(), "Siegbild verdeckt die Landung")
		await wait(0.7); await tap("p%d_ok" % i); ok(main.state == "sieg" and main.victory.covers(), "Druck holt das Siegbild nicht")
		await tap("p%d_ok" % i); ok(main.state == "sieg", "Neues Spiel startet zu früh")
		await wait(2.7); await tap("p%d_ok" % i); ok(main.state == "auswahl", "Neues Spiel startet nicht")

## Duellflüge nach dem letzten Kalendertag: drei je Spieler, kosten nichts, und wer hinten liegt, darf noch antworten.
func duell() -> void:
	await fresh(3); var camp = main.camp
	camp.duel = {"kind": "spot", "limit": 2.0, "money": 500, "wissen": 12, "scores": [-1.0, -1.0], "pos": 3000.0}
	for i in 2: rich(camp.progs[i]); camp.progs[i].stack = LANDER.duplicate()
	var money: Array = camp.progs.map(func(p): return p.money)
	camp.skip_week(0); await wait(0.1)
	main.views[0].launch(); await wait(0.1)
	ok(main.views[0].duel_flight and main.views[0].simulation and camp.tries == [2, 3], "Kein Duellflug: %s" % [camp.tries])
	put(main.views[0].ship, 0, 0.0, 100001.0, 0.0, -2.0); main.views[0].ship.max_alt = 500.0
	camp.skip_week(1)
	while main.views[0].mode == "flug": ok(main.state == "spiel", "Der Wochenbericht bricht den Duellflug ab"); await process_frame
	ok(absf(camp.duel["scores"][0] - 3000.0) < 5.0, "Duellflug zählt nicht: %s" % [camp.duel["scores"]])
	ok(camp.progs[0].money == money[0] and main.views[0].earned == [0, 0] and camp.progs[0].flights == 0, "Duellflug kostet oder bringt etwas")
	await shot("d1_duell_ergebnis_und_antwort")
	ok(main.state == "spiel" and main.views[1].closing > 5.0 and main.views[0].closing == 0.0, "Der Zweite kann nicht antworten")
	main.views[1].launch(); await wait(0.1)
	put(main.views[1].ship, 0, 100000.0 * sin(0.03), 100000.0 * cos(0.03) + 1.0, 0.0, -2.0, PI / 2 - 0.03); main.views[1].ship.max_alt = 500.0
	while main.views[1].mode == "flug": await process_frame
	await wait(0.1); ok(main.views[0].closing > 5.0 and main.views[1].closing == 0.0, "Der Erste darf nicht zurückschlagen: %s" % [camp.duel["scores"]])
	await shot("d2_duell_gekontert")
	await tap("p0_ok"); await wait(0.1); await shot("d3_duell_hangar")
	main.closing = 0.2; await wait(0.5); ok(main.state == "bericht" and main.report["duel"]["winner"] == 1, "Nach der Frist kommt kein Bericht")
	ok(camp.tries == [3, 3], "Neue Woche ohne neue Duellflüge")
	# Wer hinten liegt, kann verzichten
	await fresh(3); main.camp.duel["scores"] = [-1.0, 5.0]; main.camp.skip_week(0); main.camp.skip_week(1); await wait(0.2)
	ok(main.state == "spiel", "Keine Frist im offenen Duell"); await hold("p0_abort", 1.5); await wait(0.2); ok(main.state == "bericht", "Verzichten beendet die Woche nicht")
	# Ohne offenes Duell wartet niemand
	await fresh(3); main.camp.skip_week(0); main.camp.skip_week(1); await wait(0.1); ok(main.state == "bericht", "Wochenende wartet ohne Grund")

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
