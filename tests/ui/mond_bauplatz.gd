extends "res://tests/ui/helfer.gd"
## Bauplatz der Mondbasis: Gelände an allen drei Orten, leer und mit zehn Modulen, beide zeichnen zugleich, bauen aus Bauteilen.
## lauf: takt bild
const Base = preload("res://scripts/projects/moonbase.gd")
const FULL := {
	"suedpol": ["forschung", [["solar", 3, 3], ["solar", 3, 2], ["mine", 4, 4], ["raffinerie", 2, 4], ["wohnen", 2, 3], ["mine", 1, 3], ["solar", 2, 2], ["sternwarte", 4, 3], ["solar", 1, 2]]],
	"ebene": ["industrie", [["solar", 3, 2], ["mine", 2, 3], ["werk", 1, 3], ["wohnen", 2, 2], ["bergwerk", 0, 3], ["labor", 3, 1], ["solar", 1, 2], ["atelier", 4, 4], ["dock", 4, 3]]],
	"hoehle": ["menschen", [["mine", 2, 4], ["atelier", 1, 4], ["wohnen", 2, 3], ["mine", 4, 4], ["solar", 5, 4], ["siedlung", 1, 3], ["solar", 5, 3], ["labor", 3, 3], ["dock", 4, 3]]]}
var had: int

func yards() -> Array: return [main.views[0].hangar.yard, main.views[1].hangar.yard]

func open(site: String, kind: String) -> void:
	fresh(); var c = main.camp; c.decide(); c.team.station.finished = [["forschung", 1]]; c.week = 4; c.time = 21.0; c._next_stage(); c.decide(kind, site); await begin()
	c.team.levels["fracht"] = 1; c.team.money = 9000; c.team.base.find("l0")["state"] = "gebaut"
	for p in 2: main.views[p].hangar.set_tab(5); await press(p, "slot_next")
	await frames(3)

func test() -> void:
	Parts.moon = true; had = C.pad
	for site in Base.SITE_KEYS:
		await open(site, FULL[site][0]); var b = main.camp.team.base; var y := yards()
		for i in 2: check(y[i].st() == b, "Spieler %d ist nicht auf dem Mond" % (i + 1))
		await shot("%s_1_leer" % site)
		for l in FULL[site][1]: check(b.add(l[0], Vector2i(l[1], l[2])) != "", "%s: %s geht nicht: %s" % [site, l, b.place_problem("", Vector2i(l[1], l[2]))])
		for m in b.modules.slice(0, 7): m["state"] = "gebaut"
		b.modules[4]["hit"] = 1; b.modules[7]["state"] = "unterwegs"; b.goods["bauteile"] = 9
		y[0].at = Base.cell(b.modules[8]); y[1].at = Base.cell(b.modules[7]); await press(0, "ok"); await frames(3)
		check(b.modules.size() == 10 and y[0].actions().any(func(a: Array) -> bool: return a[0].contains("Bauteil")), "%s: kein Knopf für Bauteile" % site)
		for v in main.views:
			var w: float = (v.hangar.size.x - 24.0 - 20.0 + 6.0) / maxi(1, v.hangar.yard.actions().size()) - 6.0
			for a in v.hangar.yard.actions(): check(preload("res://scripts/widgets.gd").text_width(a[0], 14) <= minf(114.0, w), "%s: Knopf zu schmal für %s" % [site, a[0]])
		await shot("%s_2_voll" % site)
	# Beide im selben Bild, einmal mit Controller und einmal mit Ersatztasten
	for pad in [0, -1]:
		C.pad = pad; C.setup(); await open("ebene", "industrie"); var b = main.camp.team.base; var y := yards()
		y[0].at = Vector2i(3, 2); y[1].at = Vector2i(2, 3)
		for p in 2: await press(p, "ok"); check(y[p].mode == "wahl", "Keine Auswahl, Spieler %d" % (p + 1))
		while b.allowed()[y[0].pick] != "solar": await press(0, "right")
		while b.allowed()[y[1].pick] != "mine": await press(1, "right")
		for a in ["p0_ok", "p1_ok"]: Input.action_press(a)
		await frames(1)
		for a in ["p0_ok", "p1_ok"]: Input.action_release(a)
		await frames(3); check(b.at(Vector2i(3, 2)).get("type", "") == "solar" and b.at(Vector2i(2, 3)).get("type", "") == "mine", "Zugleich gezeichnet: %s" % [b.modules])
		# Aus Bauteilen steht das Modul sofort, ohne genug Bauteile nennt das Spiel den Grund
		b.goods["bauteile"] = 1; await press(0, "ok"); var list: Array = y[0].actions().map(func(a: Array) -> String: return a[0]); var at: int = list.find("2 Bauteile"); check(at >= 0, "Knopf fehlt: %s" % [list])
		for k in at: await press(0, "right")
		await press(0, "ok"); check(b.at(Vector2i(3, 2))["state"] == "plan" and main.views[0].messages.list.any(func(m: Dictionary) -> bool: return "2 Bauteile" in m["text"]), "Baut mit zu wenig Bauteilen")
		b.goods["bauteile"] = 3; await press(0, "ok"); for k in at: await press(0, "right")
		await press(0, "ok"); check(b.at(Vector2i(3, 2))["state"] == "gebaut" and b.goods["bauteile"] == 1, "Aus Bauteilen: %s, %s" % [b.at(Vector2i(3, 2))["state"], b.goods])
		y[1].at = Vector2i(5, 4); await press(1, "ok"); check(y[1].mode == "raster", "Baut im Fels")
	# Maus: Feld wählen, nochmal klicken, Modul nehmen
	var h = main.views[0].hangar; await open("hoehle", "menschen"); await frames(4); var y0 = h.yard; var grid := func(c: Vector2i) -> Vector2: return h.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(52, 52))[c.x * 5 + c.y][0].get_center()
	await click(h, grid.call(Vector2i(2, 4))); await frames(3); await click(h, grid.call(Vector2i(2, 4))); await frames(3); check(y0.at == Vector2i(2, 4) and y0.mode == "wahl", "Maus wählt nicht: %s %s" % [y0.at, y0.mode])
	C.pad = had; C.setup(); Parts.moon = false
