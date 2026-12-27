extends "res://tests/ui/helfer.gd"
## Bauplatz der Raumwerft: jede Richtung leer, halb und fertig, der wachsende Rumpf, ein verstelltes Baudock, Controller, Ersatztasten und Maus.
## lauf: takt bild
const Shipyard = preload("res://scripts/projects/shipyard.gd")
const Views = preload("res://scripts/views/index.gd")
const Craft = preload("res://scripts/craft.gd")
const Decor = preload("res://scripts/decor.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const PLANS := {
	"forschung": [["solar", 0, 3], ["pruefstand", 1, 3], ["dock", 2, 3], ["labor", 0, 1], ["pruefstand", 1, 4], ["solar", 2, 4]],
	"industrie": [["dock", 0, 3], ["kran", 0, 1], ["solar", 1, 2], ["giesserei", 1, 1], ["giesserei", 0, 0], ["solar", 0, 4], ["schmelze", 1, 0]],
	"menschen": [["kabinen", 0, 1], ["kabinen", 1, 1], ["solar", 0, 3], ["wohnen", 0, 0], ["wohnen", 1, 0], ["wohnen", 2, 0]],
}
## Zwei Module im Baudock: Es bleiben nur vier Felder am Stück.
const BLOCKED := [["solar", 0, 3], ["dock", 1, 3], ["kran", 1, 2], ["schmelze", 2, 2]]

func yards() -> Array: return [main.views[0].hangar.yard, main.views[1].hangar.yard]
func quiet() -> void: for v in main.views: v.messages.list.clear()
func names(y) -> Array: return y.actions().map(func(a: Array) -> String: return a[0])

## Eine Werft mit diesen Modulen, die letzten open davon sind nur eingezeichnet. Beide stehen auf ihrem Bauplatz.
func grown(list: Array, kind := "industrie", open := 0) -> Shipyard:
	fresh(); var c = main.camp; c.decide(); c.week = 6; c.team.station.finished = [["forschung", 1]]; c._next_stage(); c.decide(); await begin()
	c.team.money = 9000; var s: Shipyard = c.team.projects["shipyard"]; s.start(c, kind, 0); s.manual = 2
	for l in list: check(s.add(l[0], Vector2i(l[1], l[2])) != "", "Geht nicht: %s, %s" % [l, s.place_problem("", Vector2i(l[1], l[2]))])
	for m in s.modules.slice(0, s.modules.size() - open): m["state"] = "gebaut"
	for p in 2: main.views[p].hangar.set_tab(5); main.views[p].hangar.tabs["sites"].choose("shipyard"); yards()[p].reset()
	quiet(); await frames(4); return s

func button(p: int, title: String) -> void:
	var y = yards()[p]; var at: int = names(y).find(title); check(at >= 0, "Knopf fehlt: %s in %s" % [title, names(y)])
	while at >= 0 and y.button != at: await press(p, "right")

## Knöpfe, Hinweis, Tastenhilfe und die Zeilen unter der Tabelle passen in eine Hälfte.
func fits(what: String) -> void:
	for v in main.views:
		var y = v.hangar.yard; var list := names(y); var wide: float = v.hangar.size.x
		var w: float = minf(120.0, (wide - 24.0 - 20.0 + 6.0) / maxi(1, list.size())) - 6.0
		for s in list: check(W.text_width(s, Style.SMALL) <= w - 2.0, "%s: Knopf %s braucht %d von %d" % [what, s, W.text_width(s, Style.SMALL), w])
		check(W.para_lines(v.hangar.front().hint(), wide - 24.0) <= 2, "%s: Hinweis zu lang: %s" % [what, v.hangar.front().hint()])
		check(W.keys_layout(v.hangar.help_entries(), wide - 24.0)[-1] <= 2, "%s: Tastenhilfe zu lang" % what)
		check(W.text_width(y.look.hull_text(y.st(), main.camp), Style.SMALL) <= 224.0, "%s: Zeile zum Rumpf zu lang: %s" % [what, y.look.hull_text(y.st(), main.camp)])

func test() -> void:
	var had: int = C.pad; Parts.moon = true; Parts.playable["shipyard"] = true
	for kind in PLANS: await direction(kind)
	await growing(); await blocked()
	for pad in [0, -1]:
		C.pad = pad; C.setup(); await keys("Controller" if pad == 0 else "Ersatztasten")
	C.pad = had; C.setup()
	await mouse(); await sheet()
	Parts.playable["shipyard"] = Shipyard.PLAYABLE; Parts.moon = false

## Leer, halb gebaut und fertig.
func direction(kind: String) -> void:
	var plan: Array = PLANS[kind]
	var s := await grown([], kind); check(yards().all(func(y) -> bool: return y.st() == s and y.at == Shipyard.OFFICE), "Nicht auf dem Bauplatz der Werft")
	yards()[1].at = Vector2i(3, 2); await frames(3); check("Baudock" in yards()[1].hint(), "Kein Hinweis zum Dock"); fits(kind + " leer"); await shot("werft_%s_1_leer" % kind)
	s = await grown(plan, kind, 2); s.hull = 0.5; yards()[0].at = Vector2i(plan[-1][1], plan[-1][2]); yards()[1].at = Vector2i(plan[-1][1], plan[-1][2]); await press(1, "ok")
	await frames(3); check(not s.complete(), "%s: halb und doch fertig" % kind); fits(kind + " halb"); await shot("werft_%s_2_halb" % kind)
	s = await grown(plan, kind, 1); main.camp.dock_module(0, s.modules[-1]["uid"]); check(s.done(kind), "%s nicht fertig: %s" % [kind, s.checklist(s.built())]); s.hulls = 2; s.hull = 0.75; quiet()
	yards()[0].at = Vector2i(plan[1][1], plan[1][2]); yards()[1].at = Vector2i(plan[-1][1], plan[-1][2]); await frames(3); fits(kind + " fertig"); await shot("werft_%s_3_fertig" % kind)

## Der Rumpf wächst von Woche zu Woche, mit Leuten im Kran schneller. Die Zeile sagt immer, wie lange es noch dauert.
func growing() -> void:
	var s := await grown(PLANS["industrie"]); var c = main.camp; var look = yards()[0].look; var told: Array = []
	for i in 5:
		told.append(look.hull_text(s, c)); await frames(2); await shot("werft_rumpf_%d" % i); s.week(c, {}, [], [])
	check(told == ["Rumpf 1: 0 %, noch 2 Wochen", "Rumpf 1: 50 %, noch 1 Woche", "Rumpf 2: 0 %, noch 2 Wochen", "Rumpf 2: 50 %, noch 1 Woche", "Rumpf 3: 0 %, noch 2 Wochen"], "Stand des Rumpfs: %s" % [told])
	s.hull = 0.25; check(look.hull_text(s, c) == "Rumpf 3: 25 %, noch 2 Wochen" or s.hulls != 2, "Ohne Kran: %s" % look.hull_text(s, c))
	var crane: String = s.at(Vector2i(0, 1))["uid"]; check(c.team.crew.assign(c.team.crew.members[0], crane, s) == "", "Niemand darf an den Kran")
	check(look.hull_text(s, c).ends_with("noch 1 Woche"), "Der Kran hilft nicht: %s" % look.hull_text(s, c))
	s.ore = 14; await frames(2); await shot("werft_erz")

## Steht zu viel im Baudock, sagen es Hinweis, Schraffur und die Zeile unter der Tabelle. Versetzen macht es wieder frei.
func blocked() -> void:
	var s := await grown(BLOCKED); s.hull = 0.5; var y := yards()
	check(not s.hull_fits(s.modules) and "verstellt" in y[0].hint() and y[0].look.hull_text(s, main.camp).ends_with("steht still"), "Verstelltes Dock: %s" % y[0].hint())
	y[0].at = Vector2i(2, 2); y[1].at = Vector2i(2, 2); await press(1, "ok"); await button(1, "Versetzen"); await frames(3); fits("verstellt"); await shot("werft_verstellt")
	await press(1, "ok"); check(y[1].mode == "greifen" and "im Weg" in y[1].hint(), "Greifen: %s" % y[1].hint())
	await press(1, "down"); await frames(3); check(s.hull_fits(y[1].preview()) and not "im Weg" in y[1].hint(), "Vorschau bleibt verstellt: %s" % y[1].hint()); fits("greifen"); await shot("werft_versetzen")
	await press(1, "ok"); check(s.hull_fits(s.modules) and not "verstellt" in y[0].hint(), "Nach dem Umzug noch verstellt")
	# Wer ein zweites Modul hineinstellen will, wird vorher gewarnt
	y[0].at = Vector2i(2, 2); await press(0, "ok"); await frames(3); check(y[0].mode == "wahl" and "im Weg" in y[0].hint(), "Keine Warnung: %s" % y[0].hint()); fits("warnung"); await shot("werft_warnung"); await press(0, "remove")

## Beide zeichnen, bauen und schmücken zugleich.
func keys(how: String) -> void:
	var s := await grown(PLANS["industrie"].slice(0, 2)); var y := yards()
	for p in 2:
		await press(p, "right"); check(y[p].at == Vector2i(1, 2), "%s: Person %d steht auf %s" % [how, p + 1, y[p].at])
		await press(p, ["up", "down"][p]); check(y[p].at == Vector2i(1, [1, 3][p]), "%s: Person %d steht auf %s" % [how, p + 1, y[p].at])
		await press(p, "ok"); check(y[p].mode == "wahl", "%s: keine Auswahl" % how)
		while s.allowed()[y[p].pick] != ["giesserei", "schmelze"][p]: await press(p, "right")
	await frames(3); fits(how); await shot("werft_wahl_%s" % how)
	for p in 2: await press(p, "ok")
	check(s.at(Vector2i(1, 1)).get("type", "") == "giesserei" and s.at(Vector2i(1, 3)).get("type", "") == "schmelze", "%s: nicht eingezeichnet" % how)
	for p in 2:
		var m := s.at(y[p].at); await press(p, "ok"); fits(how); await button(p, "Bauen %d €" % main.camp.module_price(m["uid"])); await press(p, "ok"); check(m["state"] == "bereit", "%s: Person %d hat nicht gebaut" % [how, p + 1])
	await press(1, "ok"); await button(1, "Aussehen"); await press(1, "ok"); check(y[1].mode == "schmuck", "%s: kein Schmuck" % how); await press(1, "right"); await press(1, "ok"); await press(1, "remove"); check(y[1].mode == "raster" and Decor.index(s.at(y[1].at), Decor.KINDS[0]) == 1, "%s: Farbe bleibt" % how)

## Ein Klick wählt ein Feld, der zweite öffnet es, auch im Baudock.
func mouse() -> void:
	var s := await grown(PLANS["industrie"]); var g = main.views[0].hangar; var y = g.yard
	var cells := func() -> Array: return g.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(52, 52))
	for want in [Vector2i(2, 2), Vector2i(1, 1)]:
		var at: Vector2 = cells.call()[want.x * s.rows + want.y][0].get_center(); await click(g, at); await frames(2); check(y.at == want and y.mode == "raster", "Maus wählt %s: %s" % [want, y.at])
		await click(g, at); await frames(2); check(y.mode == ("wahl" if want.y == 2 else "menue"), "Zweiter Klick auf %s: %s" % [want, y.mode]); await press(0, "remove")

## Alle Module groß, im Editor, dunkel und klein, dazu der Rumpf in jedem Zustand.
class Sheet extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
		var look := Views.of("shipyard"); var types: Array = ["kern"] + Shipyard.ORDER
		for i in types.size():
			for r in [[70.0, 18.0, 0.0, true, 1], [180.0, 8.7, 0.0, true, 0], [250.0, 8.7, 0.0, false, 2], [330.0, 10.0, 0.7, true, 3], [390.0, 4.0, 0.0, true, 5]]:
				draw_set_transform(Vector2(70.0 + i * 124.0, r[0]), r[2], Vector2.ONE * r[1]); look.module(self, types[i], Craft.PAINT[r[4]], r[3])
		draw_set_transform(Vector2.ZERO)
		var parts := [0.0, 0.02, 0.05, 0.25, 0.5, 0.75, 0.9, 0.99, 1.0]
		for i in parts.size(): look.hull(self, Rect2(40.0 + (i % 3) * 420.0, 450.0 + (i / 3) * 80.0, 380.0, 50.0), parts[i], 0.4 if i == 6 else 1.0)

func sheet() -> void:
	var layer := CanvasLayer.new(); layer.layer = 100; root.add_child(layer); var page := Sheet.new(); page.size = Vector2(1280, 720); layer.add_child(page)
	await frames(2); check(page.is_visible_in_tree(), "Blatt fehlt"); await shot("werft_blatt"); layer.queue_free()
