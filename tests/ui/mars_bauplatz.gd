extends "res://tests/ui/helfer.gd"
## Bauplatz der Marsstadt: jede Richtung leer, halb und fertig, Eis und Kuppeln, Staubsturm, Controller, Ersatztasten und Maus.
## lauf: takt bild
const Mars = preload("res://scripts/projects/mars.gd")
const Project = preload("res://scripts/projects/project.gd")
const Views = preload("res://scripts/views/index.gd")
const Craft = preload("res://scripts/craft.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const PLANS := {
	"forschung": [["solar", 3, 1], ["kuppel", 4, 2], ["wohnen", 4, 3], ["labor", 5, 2], ["eislabor", 5, 3]],
	"industrie": [["solar", 3, 1], ["kuppel", 4, 2], ["garten", 4, 3], ["dock", 2, 2], ["baufabrik", 3, 3]],
	"menschen": [["solar", 3, 1], ["stadtkuppel", 4, 2], ["garten", 4, 3], ["wohnen", 4, 4], ["kuppel", 5, 4], ["wohnen", 5, 3]],
}
const ICE_CITY := [["solar", 3, 1], ["solar", 2, 2], ["kuppel", 4, 2], ["garten", 4, 3], ["bohrer", 5, 3], ["fusionswerk", 3, 3]]

func yards() -> Array: return [main.views[0].hangar.yard, main.views[1].hangar.yard]
func quiet() -> void: for v in main.views: v.messages.list.clear()
func names(y) -> Array: return y.actions().map(func(a: Array) -> String: return a[0])

## Eine Stadt mit diesen Modulen, die letzten open davon sind nur eingezeichnet. Beide stehen auf ihrem Bauplatz.
func grown(list: Array, kind := "industrie", open := 0) -> Mars:
	fresh(); var c = main.camp; c.decide(); c.week = 6; c.team.station.finished = [["forschung", 1]]; c._next_stage(); c.decide(); await begin()
	c.team.money = 9000; var s: Mars = c.team.projects["mars"]; s.start(c, kind, 0); s.manual = 2; s.find("r0")["state"] = "gebaut"
	for l in list: check(s.add(l[0], Vector2i(l[1], l[2])) != "", "Geht nicht: %s, %s" % [l, s.place_problem("", Vector2i(l[1], l[2]))])
	for m in s.modules.slice(0, s.modules.size() - open): m["state"] = "gebaut"
	for p in 2: main.views[p].hangar.set_tab(5); main.views[p].hangar.tabs["sites"].choose("mars"); yards()[p].reset()
	quiet(); await frames(4); return s

func button(p: int, title: String) -> void:
	var y = yards()[p]; var at: int = names(y).find(title); check(at >= 0, "Knopf fehlt: %s in %s" % [title, names(y)])
	while at >= 0 and y.button != at: await press(p, "right")

## Knöpfe, Hinweis, Tastenhilfe und die Zeilen unter der Tabelle passen in eine Hälfte.
func fits(what: String) -> void:
	for v in main.views:
		var y = v.hangar.yard; var list := names(y); var wide: float = v.hangar.size.x; var s: Mars = y.st()
		var w: float = minf(120.0, (wide - 24.0 - 20.0 + 6.0) / maxi(1, list.size())) - 6.0
		for t in list: check(W.text_width(t, Style.SMALL) <= w - 2.0, "%s: Knopf %s braucht %d von %d" % [what, t, W.text_width(t, Style.SMALL), w])
		check(W.para_lines(v.hangar.front().hint(), wide - 24.0) <= 2, "%s: Hinweis zu lang: %s" % [what, v.hangar.front().hint()])
		check(W.keys_layout(v.hangar.help_entries(), wide - 24.0)[-1] <= 2, "%s: Tastenhilfe zu lang" % what)
		var work: Array = y.look.progress(s); check(work.is_empty() or W.text_width("%s: 100 %%" % work[0], Style.SMALL) <= 224.0, "%s: Zeile zu lang: %s" % [what, work])
		check(W.text_width(y.look.window_text(s, main.camp), Style.SMALL) <= 207.0, "%s: Zeile zu lang: %s" % [what, y.look.window_text(s, main.camp)])
		check(W.para_lines(y.look.city_text(s, main.camp), 224.0) <= 2, "%s: zu lang: %s" % [what, y.look.city_text(s, main.camp)])

func test() -> void:
	var had: int = C.pad; Parts.moon = true; Parts.playable["mars"] = true
	for kind in PLANS: await direction(kind)
	await ice(); await domes(); await weeks()
	for pad in [0, -1]:
		C.pad = pad; C.setup(); await keys("Controller" if pad == 0 else "Ersatztasten")
	C.pad = had; C.setup()
	await mouse(); await sheet()
	Parts.playable["mars"] = Mars.PLAYABLE; Parts.moon = false

## Leer, halb gebaut und fertig.
func direction(kind: String) -> void:
	var plan: Array = PLANS[kind]
	var s := await grown([], kind); check(yards().all(func(y) -> bool: return y.st() == s and y.at == Project.CORE), "Nicht auf dem Bauplatz der Stadt")
	yards()[1].at = Vector2i(5, 3); await frames(3); check("Eis für 2" in yards()[1].hint(), "Kein Hinweis zum Eis: " + yards()[1].hint()); fits(kind + " leer"); await shot("mars_%s_1_leer" % kind)
	s = await grown(plan, kind, 2); for p in 2: yards()[p].at = Vector2i(plan[-1][1], plan[-1][2])
	await press(1, "ok"); await frames(3); check(not s.complete(), "%s: halb und doch fertig" % kind); fits(kind + " halb"); await shot("mars_%s_2_halb" % kind)
	s = await grown(plan, kind); s.search = 0.5; s.growth = 0.5; yards()[0].at = Vector2i(plan[1][1], plan[1][2]); yards()[1].at = Vector2i(plan[-1][1], plan[-1][2])
	check(s.complete(), "%s nicht fertig: %s" % [kind, s.checklist(s.built())])
	await frames(3); fits(kind + " fertig"); await shot("mars_%s_3_fertig" % kind)

## Ein Bohrer neben dem Eis bekommt einen Hinweis und ein Zeichen, auf dem Eis bringt er Fusionstreibstoff.
func ice() -> void:
	var s := await grown(ICE_CITY); var c = main.camp; var y := yards(); var drill: Dictionary = s.at(Vector2i(5, 3))
	check(c.team.crew.assign(c.team.crew.members[0], drill["uid"], s) == "", "Niemand darf an den Bohrer")
	check(y[0].look.city_text(s, c) == "Linien: 0. Fusionstreibstoff je Woche: %d" % s.fusion_rate(c) and s.fusion_rate(c) > 0, "Treibstoff: " + y[0].look.city_text(s, c)); fits("Eis")
	for p in 2: y[p].at = Vector2i(5, 3)
	await shot("mars_eis"); await press(1, "ok"); await button(1, "Versetzen"); await press(1, "ok"); await press(1, "up"); await frames(3)
	check(y[1].mode == "greifen" and "kein Eis" in y[1].hint(), "Keine Warnung ohne Eis: " + y[1].hint()); fits("ohne Eis"); await shot("mars_ohne_eis"); await press(1, "remove")

## Wohnen ohne Kuppel ist zu kalt, daneben nicht. Fehlt der Kuppel der Strom, wird es wieder kalt.
func domes() -> void:
	var s := await grown([["solar", 3, 1], ["kuppel", 4, 2]]); var y := yards()
	for want in [[Vector2i(4, 3), false], [Vector2i(2, 2), true]]:
		for p in 2: y[p].at = want[0]
		await press(1, "ok"); while s.allowed()[y[1].pick] != "wohnen": await press(1, "right")
		await frames(3); check(("zu kalt" in y[1].hint()) == want[1], "Kuppel auf %s: %s" % [want[0], y[1].hint()]); fits("Kuppel"); await shot("mars_kuppel_%s" % ("fern" if want[1] else "nah")); await press(1, "remove")
	check(y[0].look.bond(s, {"type": "kuppel"}, {"type": "wohnen"}) == 1 and y[0].look.bond(s, {"type": "garten"}, {"type": "stadtkuppel"}) == 1 and y[0].look.bond(s, {"type": "kuppel"}, {"type": "solar"}) == 0, "Kuppeln helfen den Falschen")
	s = await grown([["kuppel", 4, 2], ["garten", 4, 3], ["labor", 2, 2], ["labor", 3, 3], ["labor", 3, 1]]); check(not s.measure(s.built())["dark"].is_empty(), "Alles hat Strom"); await frames(3); await shot("mars_dunkel")

## Wann es zum Mars geht und wie lange der Sturm dauert. Der Rover ist unterwegs.
func weeks() -> void:
	var s := await grown(PLANS["industrie"]); var c = main.camp; var look = yards()[0].look; var told := [look.window_text(s, c)]
	c.week = 7; told.append(look.window_text(s, c)); s.founded = 7; c.week = 12; told.append(look.window_text(s, c)); check(told == ["Flug zum Mars: diese Woche", "Flug zum Mars: erst Woche 8", "Kein Flug zum Mars mehr"], "Flugwochen: %s" % [told]); fits("letzte Woche")
	c.week = 7; s.founded = 6
	for answer in ["ruhe", "voll"]:
		s.dilemma_state = answer; s.storm_left = 2; check(look.city_text(s, c) == "Staubsturm: noch 2 Wochen, " + ("alles bringt das Doppelte" if answer == "voll" else "alles ist abgeschaltet"), look.city_text(s, c)); fits("Sturm " + answer)
		s.storm_left = 1; check("noch 1 Woche," in look.city_text(s, c), look.city_text(s, c)); fits("Sturm " + answer)
	s.modules[-1]["state"] = "unterwegs"; await frames(3); await shot("mars_sturm")

## Beide zeichnen, bauen und schmücken zugleich.
func keys(how: String) -> void:
	var s := await grown([["solar", 3, 1], ["kuppel", 4, 2]]); var y := yards()
	for p in 2:
		y[p].at = Vector2i(3, 2); await press(p, ["left", "down"][p]); var at: Vector2i = [Vector2i(2, 2), Vector2i(3, 3)][p]; check(y[p].at == at, "%s: Person %d steht auf %s" % [how, p + 1, y[p].at])
		await press(p, "ok"); check(y[p].mode == "wahl", "%s: keine Auswahl" % how)
		while s.allowed()[y[p].pick] != ["dock", "baufabrik"][p]: await press(p, "right")
	await frames(3); fits(how); await shot("mars_wahl_%s" % how)
	for p in 2: await press(p, "ok")
	check(s.at(Vector2i(2, 2)).get("type", "") == "dock" and s.at(Vector2i(3, 3)).get("type", "") == "baufabrik", "%s: nicht eingezeichnet" % how)
	for p in 2:
		var m := s.at(y[p].at); await press(p, "ok"); fits(how); await button(p, "Bauen %d €" % main.camp.module_price(m["uid"])); await press(p, "ok"); check(m["state"] == "bereit", "%s: Person %d hat nicht gebaut" % [how, p + 1])

## Ein Klick wählt ein Feld, der zweite öffnet es.
func mouse() -> void:
	var s := await grown(PLANS["industrie"]); var g = main.views[0].hangar; var y = g.yard
	for want in [Vector2i(1, 2), Vector2i(4, 2)]:
		var cells: Array = g.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(52, 52)); var at: Vector2 = cells[want.x * s.rows + want.y][0].get_center(); await click(g, at); await frames(2); check(y.at == want and y.mode == "raster", "Maus wählt %s: %s" % [want, y.at])
		await click(g, at); await frames(2); check(y.mode == ("wahl" if want.x == 1 else "menue"), "Zweiter Klick auf %s: %s" % [want, y.mode]); await press(0, "remove")

## Alle Module groß, im Editor, dunkel und klein.
class Sheet extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Style.MARS_FAR.darkened(0.12))
		var look := Views.of("mars"); var types: Array = ["kern"] + Mars.ORDER
		for i in types.size():
			for r in [[70.0, 16.0, 0.0, true, 1], [180.0, 8.7, 0.0, true, 0], [250.0, 8.7, 0.0, false, 2], [330.0, 10.0, 0.7, true, 3], [390.0, 4.0, 0.0, true, 5]]:
				draw_set_transform(Vector2(55.0 + i * 106.0, r[0]), r[2], Vector2.ONE * r[1]); look.module(self, types[i], Craft.PAINT[r[4]], r[3])
		draw_set_transform(Vector2.ZERO)

func sheet() -> void:
	var layer := CanvasLayer.new(); layer.layer = 100; root.add_child(layer); var page := Sheet.new(); page.size = Vector2(1280, 720); layer.add_child(page)
	await frames(2); check(page.is_visible_in_tree(), "Blatt fehlt"); await shot("mars_blatt"); layer.queue_free()
