extends "res://tests/ui/helfer.gd"
## Bauplatz des Luxushotels: leer, schlecht und mit fünf Sternen, Gründe je Stern, rundherum, Schmuck, Controller, Ersatztasten und Maus.
## lauf: takt bild
const Hotel = preload("res://scripts/projects/hotel.gd")
const Views = preload("res://scripts/views/index.gd")
const Craft = preload("res://scripts/craft.gd")
const Decor = preload("res://scripts/decor.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const GOOD_PLAN := [["wohnen", 2, 1], ["garten", 1, 1], ["wohnen", 0, 1], ["wohnen", 4, 1], ["bar", 5, 1]]
const BAD_PLAN := [["technik", 4, 1], ["wohnen", 4, 2], ["kueche", 4, 3], ["wohnen", 3, 2], ["dock", 3, 3], ["bar", 2, 1], ["tanzsaal", 2, 2]]

func yards() -> Array: return [main.views[0].hangar.yard, main.views[1].hangar.yard]

## Ein Hotel mit diesen Modulen, die letzten open davon sind nur eingezeichnet. Beide stehen auf seinem Bauplatz.
func grown(list: Array, kind := "menschen", open := 0) -> Hotel:
	fresh(); var c = main.camp; c.decide(); c.week = 6; c.team.station.finished = [["forschung", 1]]; c._next_stage(); c.decide(); await begin()
	c.team.money = 9000; var h: Hotel = c.team.projects["hotel"]; h.start(c, kind, 0); h.manual = 2
	for l in list: check(h.add(l[0], Vector2i(l[1], l[2])) != "", "Geht nicht: %s, %s" % [l, h.place_problem("", Vector2i(l[1], l[2]))])
	for m in h.modules.slice(0, h.modules.size() - open): m["state"] = "gebaut"
	for p in 2: main.views[p].hangar.set_tab(5); main.views[p].hangar.tabs["sites"].choose("hotel"); yards()[p].reset()
	await frames(4); return h

func names(y) -> Array: return y.actions().map(func(a: Array) -> String: return a[0])

func button(p: int, title: String) -> void:
	var y = yards()[p]; var at: int = names(y).find(title); check(at >= 0, "Knopf fehlt: %s in %s" % [title, names(y)])
	while at >= 0 and y.button != at: await press(p, "right")

## Alle Knöpfe zum gewählten Feld sind breit genug für ihre Schrift.
func fits(what: String) -> void:
	for v in main.views:
		var list := names(v.hangar.yard)
		var w: float = minf(120.0, (v.hangar.size.x - 24.0 - 20.0 + 6.0) / maxi(1, list.size())) - 6.0
		for s in list: check(W.text_width(s, Style.SMALL) <= w - 2.0, "%s: Knopf %s braucht %d von %d" % [what, s, W.text_width(s, Style.SMALL), w])
		check(W.para_lines(v.hangar.front().hint(), v.hangar.size.x - 24.0) <= 2, "%s: Hinweis zu lang" % what)
		check(W.keys_layout(v.hangar.help_entries(), v.hangar.size.x - 24.0)[-1] <= 2, "%s: Tastenhilfe zu lang" % what)

## Jeder Grund passt fast ungestaucht in seine Zeile, und zusammen ergeben sie, was an fünf Sternen fehlt.
func reasons(h: Hotel, what: String) -> void:
	var now := h.measure(h.modules); var all: Array = yards()[0].look._faults(h, now); var sum := 0.0
	for f in all:
		sum += f["wert"]; check(W.text_width(f["text"], Style.SMALL) <= 340.0, "%s: Grund zu lang (%d): %s" % [what, W.text_width(f["text"], Style.SMALL), f["text"]])
	check(is_equal_approx(maxf(0.0, 5.0 - sum), now["sterne"]), "%s: Gründe ergeben %s, Sterne %s" % [what, 5.0 - sum, now["sterne"]])

func test() -> void:
	var had: int = C.pad; Parts.moon = true; Parts.playable["hotel"] = true
	await empty(); await poor(); await five()
	for pad in [0, -1]:
		C.pad = pad; C.setup(); await keys("Controller" if pad == 0 else "Ersatztasten")
	C.pad = had; C.setup()
	await mouse(); await inside_first(); await sheet()
	Parts.playable["hotel"] = Hotel.PLAYABLE; Parts.moon = false

func empty() -> void:
	var h := await grown([]); check(yards().all(func(y) -> bool: return y.st() == h), "Nicht auf dem Bauplatz des Hotels")
	yards()[1].at = Vector2i(4, 1); await frames(3); await shot("hotel_1_leer"); reasons(h, "leer")
	await press(0, "ok"); await button(0, "Sterne"); await press(1, "ok"); await frames(3); fits("leer"); await shot("hotel_2_leer_gruende")

func poor() -> void:
	var h := await grown(BAD_PLAN, "menschen", 2); var c = main.camp
	h.trouble(c, "grob"); h.trouble(c, "gebremst"); h.dilemma_state = "ganz"; h.comfort = 0.2; h.lines = 1
	yards()[1].at = Vector2i(4, 2); await frames(3); reasons(h, "schlecht"); check(h.measure(h.modules)["sterne"] <= 1.0, "Zu gut: %s" % h.measure(h.modules)["sterne"])
	await press(0, "ok"); await button(0, "Sterne"); await press(1, "ok"); await frames(3); fits("schlecht"); await shot("hotel_3_schlecht_gruende")
	await press(0, "ok"); check(yards()[0].mode == "raster" and yards()[0].at != Hotel.LOBBY, "„Sterne“ springt nicht zum Modul: %s" % yards()[0].at)
	yards()[0].at = Vector2i(2, 2); await frames(3); await shot("hotel_4_schlecht")

func five() -> void:
	var h := await grown(GOOD_PLAN); h.welcome(1.0); main.camp.team.goods["schmuck"] = 0
	await press(0, "ok"); await button(0, "Schmücken"); await press(0, "ok"); check(h.treats["schmuck"] == 0, "Schmuck aus dem Nichts")
	main.camp.team.goods["schmuck"] = 2; await press(0, "ok"); await button(0, "Schmücken"); fits("schmücken"); await frames(3); await shot("hotel_5_schmuecken"); await press(0, "ok")
	check(h.treats["schmuck"] == Hotel.LUXURY_WEEKS and main.camp.team.goods["schmuck"] == 1, "Nicht geschmückt: %s %s" % [h.treats, main.camp.team.goods])
	await press(0, "ok"); await button(0, "Schmücken"); await press(0, "ok"); check(main.camp.team.goods["schmuck"] == 1, "Zweimal geschmückt")
	check(h.measure(h.built())["sterne"] == 5.0, "Keine fünf Sterne: %s" % [h.measure(h.built())["liste"]]); reasons(h, "fünf")
	for v in main.views: v.messages.list.clear()
	yards()[1].at = Vector2i(0, 1); await frames(3); await shot("hotel_6_fuenf")
	await press(0, "ok"); await button(0, "Sterne"); await frames(3); await shot("hotel_7_fuenf_liste")
	for i in h.modules.size(): for k in 4: Decor.choose(h.modules[i], Decor.KINDS[k], 1 + (i + k) % 4)
	await press(0, "remove"); await frames(3); await shot("hotel_8_geschmueckte_module")

## Beide bauen zugleich, gehen über den Rand und sehen ihre Gründe.
func keys(how: String) -> void:
	var h := await grown(GOOD_PLAN.slice(0, 2)); var y := yards()
	for p in 2:
		y[p].at = Vector2i(0, 1); await press(p, "left"); check(y[p].at == Vector2i(5, 1), "%s: Person %d kommt nicht über den Rand: %s" % [how, p + 1, y[p].at])
		await press(p, "right"); await press(p, "right"); check(y[p].at == Vector2i(1, 1), "%s: zurück über den Rand: %s" % [how, y[p].at])
	y[0].at = Vector2i(4, 1); y[1].at = Vector2i(0, 1)
	for p in 2:
		await press(p, "ok"); check(y[p].mode == "wahl", "%s: keine Auswahl" % how)
		while h.allowed()[y[p].pick] != ["bar", "kugelpool"][p]: await press(p, "right")
	await frames(3); await shot("hotel_9_wahl_%s" % how)
	for p in 2: await press(p, "ok")
	check(h.at(Vector2i(4, 1)).get("type", "") == "bar" and h.at(Vector2i(0, 1)).get("type", "") == "kugelpool", "%s: nicht eingezeichnet" % how)
	await press(1, "ok"); fits(how); await button(1, "Bauen %d €" % main.camp.module_price(h.at(Vector2i(0, 1))["uid"])); await press(1, "ok"); check(h.at(Vector2i(0, 1))["state"] == "bereit", "%s: nicht gebaut" % how)
	# Beide am Empfang: Schmuck und Gründe
	main.camp.team.goods["schmuck"] = 1
	for p in 2: y[p].at = Hotel.LOBBY; await press(p, "ok"); await button(p, ["Sterne", "Schmücken"][p])
	fits(how); await press(1, "ok"); check(h.treats["schmuck"] == Hotel.LUXURY_WEEKS, "%s: Person 2 schmückt nicht" % how)
	await press(0, "remove"); check(y[0].mode == "raster", "%s: Liste geht nicht zu" % how)

## Sterne anklicken öffnet die Liste, ein Grund darin führt zum Modul. Felder bleiben anklickbar.
func mouse() -> void:
	var h := await grown(BAD_PLAN); var g = main.views[0].hangar; var y = g.yard
	var cells := func() -> Array: return g.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(52, 52))
	await click(g, cells.call()[2 * 4 + 0][0].get_center()); await frames(3); check(y.at == Vector2i(2, 0) and y.mode == "raster", "Maus wählt kein Feld: %s" % y.at)
	var origin: Vector2 = cells.call()[0][0].position
	await click(g, origin + Vector2(180, 234)); await frames(3); check(y.mode == "menue" and y.at == Hotel.LOBBY and names(y)[y.button] == "Sterne", "Klick auf die Sterne: %s %s" % [y.mode, y.at])
	var rows: Array = g.hits.filter(func(q: Array) -> bool: return q[0].size.x == 364.0 and q[0].size.y <= 22.0); var all: Array = y.look._lines(h, h.measure(h.modules))
	check(rows.size() == all.size(), "Zeilen %d, Gründe %d" % [rows.size(), all.size()])
	for r in rows: check(r[0].end.y <= origin.y + 260.0 and r[0].size.y >= 16.0, "Zeile passt nicht: %s" % r[0])
	await click(g, rows[0][0].get_center()); await frames(3); check(y.mode == "raster" and Hotel.cell(h.find(all[0]["uid"])) == y.at, "Klick auf einen Grund: %s" % y.at)

## Wer außen zeichnet, während innen noch frei ist, bekommt den Hinweis. Ein versperrtes Feld sagt, wie es trotzdem geht.
func inside_first() -> void:
	var h := await grown([["wohnen", 4, 1], ["wohnen", 4, 2]]); var y = yards()[0]
	for v in main.views: v.messages.list.clear()
	y.at = Vector2i(5, 2); await press(0, "ok"); await frames(3)
	check(y.mode == "wahl" and "Weiter innen" in y.hint(), "Kein Hinweis: %s" % y.hint()); await shot("hotel_a_innen_zuerst"); await press(0, "remove")
	y.at = Vector2i(5, 1); await press(0, "ok"); check(not "innen" in y.hint(), "Hinweis auch innen: %s" % y.hint()); await press(0, "remove")
	y.at = Vector2i(4, 3); await press(0, "ok"); await frames(2); var told: String = y.look._told(y, h.measure(y.preview()))[0]
	check("Das neue Modul" in told or "Zimmer" in told, "Grund ohne Namen: %s" % told)
	for f in y.look._faults(h, h.measure(y.preview())): check(not "  " in f["text"] and not f["text"].begins_with(" ") and not f["text"].ends_with(" "), "Name fehlt: %s" % f["text"])
	await press(0, "remove"); y.at = Vector2i(4, 0); check("kein Flug" in y.hint(), "Schloss ohne Erklärung: %s" % y.hint())
	await press(0, "ok"); await press(0, "ok"); await press(0, "ok"); for v in main.views: v.messages.list.clear()
	await frames(3); check(h.approach(h.at(Vector2i(4, 0))["uid"]) < 0, "Weg nach innen frei"); check(W.text_width(y.look.words()["blocked"], Style.SMALL) <= 490.0, "Hinweis läuft über: %d" % W.text_width(y.look.words()["blocked"], Style.SMALL)); await shot("hotel_b_versperrt")
	# Ein fertiges Modul lässt sich trotzdem an die Nabe versetzen, dabei gibt es keine Schlösser
	await press(0, "remove"); y.at = Vector2i(4, 2); await press(0, "ok"); await button(0, "Versetzen"); await press(0, "ok"); y.at = Vector2i(5, 1); await frames(2); check(not "kein Flug" in y.hint(), "Fertiges Modul gesperrt")
	await press(0, "ok"); check(h.at(Vector2i(5, 1)).get("state", "") == "gebaut", "Nicht versetzt")

## Alle Module groß, im Editor, dunkel, gedreht und klein.
class Sheet extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
		var look := Views.of("hotel"); var types: Array = ["kern"] + Hotel.ORDER
		for i in types.size():
			var x := 60.0 + i * 114.0
			for r in [[70.0, 18.0, 0.0, true, 1], [180.0, 8.7, 0.0, true, 0], [250.0, 8.7, 0.0, false, 2], [330.0, 10.0, 0.7, true, 3], [400.0, 4.0, 2.2, true, 4], [440.0, 2.0, 2.2, true, 5]]:
				draw_set_transform(Vector2(x, r[0]), r[2], Vector2.ONE * r[1]); look.module(self, types[i], Craft.PAINT[r[4]], r[3])
			draw_set_transform(Vector2.ZERO)
		for i in 6:
			for d in 3:
				var h := Hotel.new(); var at := h.ring_spot(Vector2i(i, d)) * 3.2; draw_set_transform(Vector2(640 + at.x, 590 - at.y), -h.column_angle(i) - PI / 2.0, Vector2.ONE * 3.2)
				look.module(self, types[(i * 3 + d) % types.size()], Craft.PAINT[d], true)
		draw_set_transform(Vector2.ZERO)

func sheet() -> void:
	var layer := CanvasLayer.new(); layer.layer = 100; root.add_child(layer); var page := Sheet.new(); page.size = Vector2(1280, 720); layer.add_child(page)
	await frames(2); check(page.is_visible_in_tree(), "Blatt fehlt"); await shot("hotel_c_blatt"); layer.queue_free()
