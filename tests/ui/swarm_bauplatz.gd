extends "res://tests/ui/helfer.gd"
## Bauplatz des Sonnenschwarms: jede Richtung, Schatten und Strom je Gruppe, der Rand rundherum, Winter und Kette, Tempo mit vollem Feld, Controller, Ersatztasten, Maus.
## lauf: takt bild
const Swarm = preload("res://scripts/projects/swarm.gd")
const Views = preload("res://scripts/views/index.gd")
const Craft = preload("res://scripts/craft.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const PLANS := {
	"forschung": [["spiegel", 3, 0], ["spiegel", 2, 0], ["teleskop", 3, 2], ["spiegel", 4, 0], ["teleskop", 2, 2], ["spiegel", 5, 0], ["teleskop", 5, 2]],
	"industrie": [["spiegel", 3, 0], ["spiegel", 2, 0], ["erdsender", 3, 2], ["spiegel", 4, 0], ["erdsender", 2, 2], ["spiegel", 5, 0], ["erdsender", 5, 2]],
	"menschen": [["spiegel", 3, 0], ["lichtstadt", 3, 2], ["spiegel", 2, 0], ["lichtstadt", 2, 2], ["wohnen", 5, 2], ["wohnen", 6, 3], ["wohnen", 0, 2]],
}
const DEEP := [["spiegel", 3, 0], ["spiegel", 3, 1], ["spiegel", 3, 2], ["labor", 0, 2], ["sender", 6, 2]]

func yards() -> Array: return [main.views[0].hangar.yard, main.views[1].hangar.yard]
func quiet() -> void: for v in main.views: v.messages.list.clear()
func names(y) -> Array: return y.actions().map(func(a: Array) -> String: return a[0])

## Ein Schwarm mit diesen Modulen, die letzten open davon sind nur eingezeichnet. Beide stehen auf ihrem Bauplatz.
func grown(list: Array, kind := "industrie", open := 0) -> Swarm:
	fresh(); var c = main.camp; c.decide(); c.week = 6; c.team.station.finished = [["forschung", 1]]; c._next_stage(); c.decide(); await begin()
	c.team.money = 9000; var s: Swarm = c.team.projects["swarm"]; s.start(c, kind, 0); s.manual = 2
	for l in list: check(s.add(l[0], Vector2i(l[1], l[2])) != "", "Geht nicht: %s, %s" % [l, s.place_problem("", Vector2i(l[1], l[2]))])
	for m in s.modules.slice(0, s.modules.size() - open): m["state"] = "gebaut"
	for p in 2: main.views[p].hangar.set_tab(5); main.views[p].hangar.tabs["sites"].choose("swarm"); yards()[p].reset()
	quiet(); await frames(4); return s

func button(p: int, title: String) -> void:
	var y = yards()[p]; var at: int = names(y).find(title); check(at >= 0, "Knopf fehlt: %s in %s" % [title, names(y)])
	while at >= 0 and y.button != at: await press(p, "right")

## Knöpfe, Hinweis, Tastenhilfe und die Zeilen unter der Tabelle passen in eine Hälfte.
func fits(what: String) -> void:
	for v in main.views:
		var y = v.hangar.yard; var list := names(y); var wide: float = v.hangar.size.x; var s: Swarm = y.st(); var then: Dictionary = s.measure(y.preview())
		var w: float = minf(120.0, (wide - 24.0 - 20.0 + 6.0) / maxi(1, list.size())) - 6.0
		for t in list: check(W.text_width(t, Style.SMALL) <= w - 2.0, "%s: Knopf %s braucht %d von %d" % [what, t, W.text_width(t, Style.SMALL), w])
		check(W.para_lines(v.hangar.front().hint(), wide - 24.0) <= 2, "%s: Hinweis zu lang: %s" % [what, v.hangar.front().hint()])
		check(W.keys_layout(v.hangar.help_entries(), wide - 24.0)[-1] <= 2, "%s: Tastenhilfe zu lang" % what)
		check(W.text_width(y.look.spare_text(then), Style.SMALL) <= 207.0 * 1.15, "%s: Zeile zu lang: %s" % [what, y.look.spare_text(then)])
		check(W.para_lines(y.look.news_text(s), 224.0) <= 2, "%s: zu lang: %s" % [what, y.look.news_text(s)])

func test() -> void:
	var had: int = C.pad; Parts.moon = true; Parts.playable["swarm"] = true
	for kind in PLANS: await direction(kind)
	await shade(); await news(); await speed()
	for pad in [0, -1]:
		C.pad = pad; C.setup(); await keys("Controller" if pad == 0 else "Ersatztasten")
	C.pad = had; C.setup()
	await mouse(); await sheet()
	Parts.playable["swarm"] = Swarm.PLAYABLE; Parts.moon = false

## Leer, halb gebaut und fertig.
func direction(kind: String) -> void:
	var plan: Array = PLANS[kind]
	var s := await grown([], kind); check(yards().all(func(y) -> bool: return y.st() == s and y.at == Swarm.STATION), "Nicht auf dem Bauplatz des Schwarms")
	yards()[1].at = Vector2i(3, 0); await frames(3); check("100 % Licht" in yards()[1].hint(), "Hinweis: " + yards()[1].hint()); fits(kind + " leer"); await shot("swarm_%s_1_leer" % kind)
	s = await grown(plan, kind, 2); for p in 2: yards()[p].at = Vector2i(plan[-1][1], plan[-1][2])
	await press(1, "ok"); await frames(3); check(not s.complete(), "%s: halb und doch fertig" % kind); fits(kind + " halb"); await shot("swarm_%s_2_halb" % kind)
	s = await grown(plan, kind); yards()[0].at = Vector2i(plan[1][1], plan[1][2]); yards()[1].at = Vector2i(plan[-1][1], plan[-1][2])
	check(s.complete(), "%s nicht fertig: %s" % [kind, s.checklist(s.built())])
	await frames(3); fits(kind + " fertig"); await shot("swarm_%s_3_fertig" % kind)

## Hinweis und Zahlen stimmen mit den Regeln überein. Der Rand gehört zusammen: Labor und Sender stehen nebeneinander.
func shade() -> void:
	var s := await grown(DEEP); var y := yards(); var look = y[0].look
	var told := []
	for row in 3:
		var m := s.at(Vector2i(3, row)); y[0].at = Vector2i(3, row); told.append([look.percent(s, s.modules, m), s.mirror_power(s.modules, m), y[0].hint()])
	check(told[0][0] == 100 and told[0][1] == 4 and "10 Spiegel, 100 % Licht: 4 Strom" in told[0][2], "Erste Gruppe: %s" % [told[0]])
	check(told[1][0] == 60 and told[1][1] == 3 and "Der Schatten kostet 40 %" in told[1][2], "Zweite Gruppe: %s" % [told[1]]); check(told[2][0] == 20 and told[2][1] == 1, "Dritte Gruppe: %s" % [told[2]])
	y[1].at = Vector2i(0, 2); fits("Schatten"); await frames(3); await shot("swarm_schatten")
	check(look.bond(s, s.at(Vector2i(0, 2)), s.at(Vector2i(6, 2))) == -1 and "Lärm" in str(s.measure(s.modules)["notes"][s.at(Vector2i(0, 2))["uid"]]), "Kein Lärm über den Rand")
	# Nah ausgesetzt und halb verbrannt
	var near := s.at(Vector2i(3, 0)); near["close"] = 0.6; near["whole"] = 0.5; y[0].at = Vector2i(3, 0); check("5 Spiegel, 160 % Licht: 3 Strom" in y[0].hint(), "Nah: " + y[0].hint())
	# Ein Modul über Spiegeln warnt, ein freies Feld im Schatten sagt es
	s = await grown([["spiegel", 3, 1], ["spiegel", 3, 2]]); y = yards(); y[1].at = Vector2i(3, 3); y[0].at = Vector2i(3, 0); check("20 % Licht" in y[1].hint(), "Im Schatten: " + y[1].hint())
	await press(0, "ok"); while s.allowed()[y[0].pick] != "wohnen": await press(0, "right")
	await frames(3); check("2 Gruppen Spiegel" in y[0].hint(), "Keine Warnung: " + y[0].hint()); fits("davor"); await shot("swarm_davor"); await press(0, "remove")
	# Links hinaus kommt man rechts wieder herein
	y[1].at = Vector2i(0, 1); await press(1, "left"); check(y[1].at == Vector2i(6, 1), "Der Rand hält auf: %s" % y[1].at)

## Der Winter auf der Erde und die Kette ohne Leute, samt neuer Wahl an der Sammelstation.
func news() -> void:
	var s := await grown(PLANS["menschen"], "menschen"); var look = yards()[0].look
	s.lent = 2; check("noch 2 Wochen ohne Ertrag" in look.news_text(s), look.news_text(s)); fits("Winter"); await frames(3); await shot("swarm_winter"); s.lent = 1; check("noch 1 Woche ohne" in look.news_text(s), look.news_text(s)); s.lent = 0
	check(not "Neue Kette" in names(yards()[1]), "Neue Kette, obwohl keine läuft"); s.finished = [["menschen", 1]]; s.free_chain = "bauteile"; s.lines = 1
	check("Ohne Leute läuft: Bauteile" in look.news_text(s), look.news_text(s)); await press(1, "ok"); await button(1, "Neue Kette"); fits("Kette"); await frames(2); await shot("swarm_kette"); await press(1, "ok"); check(s.rethink, "Keine neue Wahl angemeldet")

## Das volle Feld mit den größten Gruppen, zusammen fast eine Million Spiegel, kostet kaum mehr als ein leeres.
func speed() -> void:
	var cost := []
	for full in [false, true]:
		var list := []
		if full:
			for row in 5: for x in 7: if Vector2i(x, row) != Swarm.STATION: list.append(["spiegel", x, row])
		var s := await grown(list); await frames(3)
		var t := Time.get_ticks_usec(); for i in 20: s.measure(s.modules)
		var rules := (Time.get_ticks_usec() - t) / 20000.0
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME); t = Time.get_ticks_usec(); await frames(20); cost.append([calls, rules, (Time.get_ticks_usec() - t) / 20000.0])
		if full: check(s.mirrors() > 900000, "Nur %d Spiegel" % s.mirrors()); fits("voll"); await shot("swarm_voll")
	print("Tempo leer/voll [Zeichenbefehle, ms Regeln, ms je Bild]: ", cost)

## Beide zeichnen, bauen und schmücken zugleich.
func keys(how: String) -> void:
	var s := await grown([["spiegel", 3, 0]]); var y := yards()
	for p in 2:
		y[p].at = Vector2i(3, 1); await press(p, ["left", "down"][p]); var at: Vector2i = [Vector2i(2, 1), Vector2i(3, 2)][p]; check(y[p].at == at, "%s: Person %d steht auf %s" % [how, p + 1, y[p].at])
		await press(p, "ok"); check(y[p].mode == "wahl", "%s: keine Auswahl" % how)
		while s.allowed()[y[p].pick] != ["spiegel", "erdsender"][p]: await press(p, "right")
	await frames(3); fits(how); await shot("swarm_wahl_%s" % how)
	for p in 2: await press(p, "ok")
	check(s.at(Vector2i(2, 1)).get("type", "") == "spiegel" and s.at(Vector2i(3, 2)).get("type", "") == "erdsender", "%s: nicht eingezeichnet" % how)
	for p in 2:
		var m := s.at(y[p].at); await press(p, "ok"); fits(how); await button(p, "Bauen %d €" % main.camp.module_price(m["uid"])); await press(p, "ok"); check(m["state"] == "bereit", "%s: Person %d hat nicht gebaut" % [how, p + 1])

## Ein Klick wählt ein Feld, der zweite öffnet es.
func mouse() -> void:
	var s := await grown(PLANS["industrie"]); var g = main.views[0].hangar; var y = g.yard
	for want in [Vector2i(1, 2), Vector2i(4, 0)]:
		var cells: Array = g.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(52, 52)); var at: Vector2 = cells[want.x * s.rows + want.y][0].get_center(); await click(g, at); await frames(2); check(y.at == want and y.mode == "raster", "Maus wählt %s: %s" % [want, y.at])
		await click(g, at); await frames(2); check(y.mode == ("wahl" if want.x == 1 else "menue"), "Zweiter Klick auf %s: %s" % [want, y.mode]); await press(0, "remove")

## Alle Module groß, im Editor, dunkel und klein, darunter die Gruppen Spiegel von der ersten bis zur größten.
class Sheet extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
		var look := Views.of("swarm"); var types: Array = ["kern"] + Swarm.ORDER
		for i in types.size():
			for r in [[70.0, 16.0, 0.0, true, 1], [180.0, 8.7, 0.0, true, 0], [250.0, 8.7, 0.0, false, 2], [330.0, 10.0, 0.7, true, 3], [390.0, 4.0, 0.0, true, 5]]:
				draw_set_transform(Vector2(65.0 + i * 135.0, r[0]), r[2], Vector2.ONE * r[1]); look.module(self, types[i], Craft.PAINT[r[4]], r[3])
		for i in look.DOTS.size():
			for r in [[480.0, 14.0, 1.0, 1.0], [580.0, 8.7, 0.4, 1.0], [650.0, 8.7, 1.0, 0.5]]:
				draw_set_transform(Vector2(80.0 + i * 170.0, r[0]), 0.0, Vector2.ONE * r[1]); look.group(self, i, Craft.PAINT[i % 6], r[2], r[3])
		draw_set_transform(Vector2.ZERO)

func sheet() -> void:
	var layer := CanvasLayer.new(); layer.layer = 100; root.add_child(layer); var page := Sheet.new(); page.size = Vector2(1280, 720); layer.add_child(page)
	await frames(2); check(page.is_visible_in_tree(), "Blatt fehlt"); await shot("swarm_blatt"); layer.queue_free()
