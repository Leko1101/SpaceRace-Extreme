extends "res://tests/ui/helfer.gd"
## Waren in der Werkstatt: verkaufen und Mondtreibstoff tanken mit Tasten, Controller, Ersatztasten und Maus, volles Brett.
## lauf: takt bild
const Goods = preload("res://scripts/goods.gd")

func open(kind := "industrie") -> void:
	fresh(); var c = main.camp; c.decide(); c.team.station.finished = [["forschung", 1]]; c.week = 4; c.time = 21.0; c._next_stage(); c.decide(kind, "ebene"); await begin(); c.team.money = 1000

func test() -> void:
	var had: int = C.pad
	# Ohne Mondbasis ist nichts davon zu sehen
	await open(); main.camp.team.goods["bauteile"] = 3
	Parts.moon = false; var h = main.views[0].hangar; check(h.tabs["board"].sales().is_empty() and not h.tabs["build"].has_fuel(), "Waren ohne Mondbasis")
	for pad in [0, -1]:
		C.pad = pad; C.setup(); Parts.moon = true; await open(); var c = main.camp; var p := 0 if pad == 0 else 1
		var v = main.views[p]; h = v.hangar; var b = h.tabs["board"]; var n: int = b.board().size()
		check(b.sales().is_empty(), "Verkauf ohne Waren"); c.team.goods = {"treibstoff": 2, "bauteile": 7, "schmuck": 1}; c.team.base.find("l0")["state"] = "gebaut"; c.team.base.goods["schmuck"] = 4
		for i in 2: main.views[i].hangar.set_tab(2)
		for i in n + 1: await press(p, "down")
		check(b.cursor == n + 1, "Weg zu den Waren: %d von %d" % [b.cursor, n]); await press(p, "right"); check(b.cursor == n + 2, "Nach rechts"); await press(p, "left"); await frames(3)
		if pad == 0: await shot("waren_1_brett")
		# Bauteile: drei Stück, dann drei, dann das letzte. Danach rückt der Zeiger nach
		for left in [4, 1, 0]:
			var money: int = c.team.money; var many: int = c.team.goods["bauteile"] - left; await press(p, "ok")
			check(c.team.goods["bauteile"] == left and c.team.money == money + many * c.good_price("bauteile"), "Verkauf: %s, %d €" % [c.team.goods, c.team.money - money])
		check(b.sales() == ["treibstoff", "schmuck"] and v.messages.list.any(func(m: Dictionary) -> bool: return m["text"].begins_with("Verkauft: 1× Bauteile")), "Nach dem Verkauf: %s" % [b.sales()])
		# Treibstoff: Der Schalter bringt Reichweite und kostet beim Start ein Stück
		h.set_tab(0); h.on_launch = true; await frames(2); var t = h.tabs["build"]; check(t.has_fuel(), "Schalter fehlt"); await press(p, "dup"); check(v.prog.moon_fuel, "Schalter geht nicht an"); await frames(3)
		var far := func(l: Dictionary) -> float: return Parts.stage_stats(v.prog.stack, l).reduce(func(s: float, st: Dictionary) -> float: return s + st["dv"], 0.0)
		check(absf(far.call(v.prog.ship_levels()) / far.call(v.prog.levels) - 1.08) < 0.01, "8 Prozent: %.3f" % (far.call(v.prog.ship_levels()) / far.call(v.prog.levels)))
		if pad == 0: await shot("waren_2_treibstoff")
		await press(p, "ok"); await frames(3); check(v.mode == "flug" and c.team.goods["treibstoff"] == 1 and absf(v.ship.delta_v() / far.call(v.prog.levels) - 1.08 - c.team.crew.thrift(v.pilot)) < 0.03, "Start: %s %s, %.2f" % [v.mode, c.team.goods, v.ship.delta_v() / far.call(v.prog.levels)])
		# Der andere nimmt den letzten: Der Start nennt den Grund, ausschalten geht noch
		var o = main.views[1 - p]; o.hangar.set_tab(0); o.hangar.on_launch = true; await press(1 - p, "dup"); c.team.goods["treibstoff"] = 0; await frames(2)
		check(c.launch_problem(1 - p).contains("Treibstoff") and o.hangar.tabs["build"].has_fuel(), "Kein Grund: %s" % c.launch_problem(1 - p)); await press(1 - p, "dup"); check(not o.prog.moon_fuel and not o.hangar.tabs["build"].has_fuel(), "Schalter bleibt an")
	# Maus: Ware anklicken, nochmal verkauft
	C.pad = had; C.setup(); await open("forschung"); h = main.views[0].hangar; main.camp.team.goods = {"treibstoff": 5, "bauteile": 0, "schmuck": 0}; h.set_tab(2); await frames(4)
	var at: Rect2 = h.hits[-1][0]; await click(h, at.get_center()); check(main.camp.team.goods["treibstoff"] == 5 and h.board_cursor == h.board().size(), "Erster Klick verkauft schon"); await click(h, at.get_center()); check(main.camp.team.goods["treibstoff"] == 2, "Zweiter Klick verkauft nicht")
	h.set_tab(0); await frames(4); at = h.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(248, 27))[0][0]; await click(h, at.get_center()); check(main.views[0].prog.moon_fuel and absf(main.views[0].prog.fuel_bonus() - 0.12) < 0.001, "Maus schaltet nicht, oder Forschung bringt keine 12 Prozent")
	Parts.moon = false
