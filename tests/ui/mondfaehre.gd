extends "res://tests/ui/helfer.gd"
## Mondfähre: zweimal Waren von Hand geholt, dann einrichten, Waren kommen an, ohne Geld wartet sie und der Bericht sagt es. Die Linie der Station bleibt.
## lauf: takt bild
const W = preload("res://scripts/widgets.gd")

func test() -> void:
	Parts.moon = true; var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var p := 0 if pad == 0 else 1
		fresh(); var c = main.camp; c.decide(); c.team.station.finished = [["forschung", 1]]; c.week = 4; c.time = 21.0; c._next_stage(); c.decide("industrie", "ebene"); await begin()
		var b = c.team.base; b.find("l0")["state"] = "gebaut"; c.team.money = 5000; var v = main.views[p]; var y = v.hangar.yard
		v.hangar.set_tab(5); await press(p, "slot_next"); y.at = b.core(); var wide: float = v.hangar.size.x - 24.0 - 98.0 - 12.0
		# Vor zwei Abholungen sagt die Karte, wie viele fehlen
		for left in [2, 1]:
			check(y.look.line_text(y).contains("noch %s" % ["", "einmal", "2-mal"][left]) and W.text_width(y.look.line_text(y), 14) <= wide, "Karte: %s" % y.look.line_text(y))
			await press(p, "ok"); check(y.actions()[0][0] == "Fähre einrichten", "Knopf: %s" % [y.actions()]); await press(p, "ok"); check(b.lines == 0, "Fähre ohne Abholungen")
			if left == 2 and pad == 0: await shot("faehre_1_fehlt")
			b.goods["bauteile"] = 4; c.launch(left % 2, []); var got: Dictionary = c.load_goods(left % 2, 8); check(got["goods"] == {"bauteile": 4}, "Laden: %s" % got); c.bring_home(left % 2, got["goods"]); c.land(left % 2, 100.0)
		check(W.text_width(y.look.line_text(y), 14) <= wide, "Karte zu lang: " + y.look.line_text(y))
		await press(p, "ok"); await press(p, "ok"); check(b.lines == 1, "Fähre steht nicht"); await frames(4)
		check(W.text_width(y.look.line_text(y), 14) <= wide, "Karte zu lang: " + y.look.line_text(y))
		if pad == 0: await shot("faehre_2_steht")
		await press(p, "ok"); await press(p, "ok"); check(b.lines == 1, "Zweite Fähre ohne Rampe"); y.mode = "raster"
		# Wochenende: Waren kommen an und kosten 300 €
		b.goods["bauteile"] = 9; var home: int = c.team.goods["bauteile"]; c.used = [3, 3] as Array[int]; await frames(20); check(main.state == "bericht", "Kein Bericht")
		check(c.team.goods["bauteile"] == home + 6 and b.goods["bauteile"] == 3 and main.report["lines"].any(func(l: Array) -> bool: return l == ["Mondfähre", -300]), "Fähre bringt nichts: %s %s" % [c.team.goods, main.report["lines"]])
		if pad == 0: await shot("faehre_3_bericht")
		# Ohne Geld wartet sie. Zwei Beträge, weil Förderung und Fähre in derselben Woche zählen
		await begin(); c.team.money = -5000; home = c.team.goods["bauteile"]; c.used = [3, 3] as Array[int]; await frames(20)
		check(c.team.goods["bauteile"] == home and main.report["lines"].any(func(l: Array) -> bool: return l[0].begins_with("Mondfähre wartet")), "Fähre fliegt ohne Geld: %s" % [main.report["lines"]])
		if pad == 0: await shot("faehre_4_wartet")
		await begin(); await press(p, "ok"); await press(p, "right"); await press(p, "ok"); check(b.lines == 0, "Fähre lässt sich nicht beenden: %s" % [y.actions()])
		# Die Frachtlinie der Station arbeitet wie bisher
		y.mode = "raster"; await press(p, "slot_next"); var st = c.team.station; y.at = st.core(); st.manual = 2; await press(p, "ok"); check(y.actions()[0][0] == "Linie einrichten", "Station: %s" % [y.actions()]); await press(p, "ok"); check(st.lines == 1 and b.lines == 0, "Linie der Station")
	C.pad = had; C.setup(); Parts.moon = false
