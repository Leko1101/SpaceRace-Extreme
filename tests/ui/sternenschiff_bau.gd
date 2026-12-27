extends "res://tests/ui/helfer.gd"
## Bauplatz des Sternenschiffs: kleinstes und größtes Schiff, bauen und verladen mit Tastatur, Controller, Ersatztasten und Maus, wie weit es kommt.
## lauf: takt bild
const Ship = preload("res://scripts/projects/starship.gd")
const View = preload("res://scripts/views/starship.gd")
const Views = preload("res://scripts/views/index.gd")
const Goods = preload("res://scripts/goods.gd")
const Craft = preload("res://scripts/craft.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const WIDE := 224.0                 # Breite unter der Tabelle rechts
## Alles arbeitet, der Schwerpunkt liegt an der Brücke. Das besondere Modul kommt auf (1, 1).
const PLAN := [["rumpf", 2, 2], ["rumpf", 4, 2], ["wohnen", 3, 1], ["wohnen", 3, 3], ["antrieb", 1, 2], ["antrieb", 5, 2], ["solar", 3, 0], ["solar", 3, 4]]

func yards() -> Array: return [main.views[0].hangar.yard, main.views[1].hangar.yard]
func names(y) -> Array: return y.actions().map(func(a: Array) -> String: return a[0])
func quiet() -> void:
	for v in main.views: v.messages.list.clear()
	await frames(4)

## Woche 9, die Richtung steht, beide sind auf dem Bauplatz des Schiffs. Die letzten open Module sind nur eingezeichnet.
func grown(list: Array, kind := "menschen", open := 0) -> Ship:
	fresh(); var c = main.camp; c.decide(); c.week = 9; await begin()
	c.team.money = 50000; c.team.levels["fracht"] = 1; for g in c.team.goods: c.team.goods[g] = 0
	var z: Ship = c.team.projects["starship"]; z.start(c, kind, 0)
	for l in list: check(z.add(l[0], Vector2i(l[1], l[2])) != "", "Geht nicht: %s, %s" % [l, z.place_problem("", Vector2i(l[1], l[2]))])
	for m in z.modules.slice(0, z.modules.size() - open): m["state"] = "gebaut"
	for p in 2: main.views[p].hangar.set_tab(5); main.views[p].hangar.tabs["sites"].choose("starship"); yards()[p].reset()
	await quiet(); return z

func button(p: int, title: String) -> void:
	var y = yards()[p]; var at: int = names(y).find(title); check(at >= 0, "Knopf fehlt: %s in %s" % [title, names(y)])
	while at >= 0 and y.button != at: await press(p, "right")

## Knöpfe, Hinweis, Tastenhilfe und die Hilfe unter der Tabelle passen in ihre Plätze.
func fits(what: String) -> void:
	for v in main.views:
		var y = v.hangar.yard; var list := names(y); var w: float = minf(120.0, (v.hangar.size.x - 38.0) / maxi(1, list.size())) - 6.0
		for s in list: check(W.text_width(s, Style.SMALL) <= w - 2.0, "%s: Knopf %s braucht %d von %d" % [what, s, W.text_width(s, Style.SMALL), w])
		check(W.para_lines(v.hangar.front().hint(), v.hangar.size.x - 24.0) <= 2, "%s: Hinweis zu lang: %s" % [what, v.hangar.front().hint()])
		check(W.keys_layout(v.hangar.help_entries(), v.hangar.size.x - 24.0)[-1] <= 2, "%s: Tastenhilfe zu lang" % what)
		var help := View.advice(y.st().status(main.camp)); check(W.para_lines(help, WIDE) <= 3, "%s: Hilfe zu lang: %s" % [what, help])

func test() -> void:
	var had: int = C.pad; var was: bool = Parts.playable["starship"]; var moon: bool = Parts.moon; Parts.moon = true; Parts.playable["starship"] = true
	await smallest(); await largest(); await advices()
	for pad in [0, -1]:
		C.pad = pad; C.setup(); await keys("Controller" if pad == 0 else "Ersatztasten")
	C.pad = had; C.setup()
	await mouse(); await parts(); await away(); await sheet()
	Parts.playable["starship"] = was; Parts.moon = moon

func smallest() -> void:
	var z := await grown([]); check(yards().all(func(y) -> bool: return y.st() == z), "Nicht auf dem Bauplatz des Schiffs")
	yards()[1].at = Vector2i(4, 2); fits("klein"); await frames(3); await shot("schiff_1_klein")
	await press(0, "ok"); check(names(yards()[0]) == ["Rumpf", "Antrieb", "Energie", "Passagiere", "Name", "Aussehen"], "Knöpfe der Brücke: %s" % [names(yards()[0])])
	fits("klein, verladen"); await press(1, "ok"); await frames(3); await shot("schiff_2_klein_verladen")
	await press(0, "ok"); check(z.loads["rumpf"] == 0 and yards()[0].mode == "menue", "Ohne Waren verladen")

## Ein volles Schiff auf der höchsten Stufe, dazu eins mit allen 35 Feldern.
func largest() -> void:
	for kind in Ship.KINDS:
		var z := await grown(PLAN + [[Ship.PROJECTS[kind]["special"], 1, 1], ["rumpf", 5, 1]], kind)
		z.loads = {"rumpf": 3, "antrieb": 3, "energie": 3, "passagiere": 3}
		var s := z.status(main.camp); fits(kind); await frames(3); await shot("schiff_3_%s" % kind); print(kind, " Stufe ", s["stage"], " ", s["missing"])
		check((View.advice(s) == "") == (s["stage"] == Ship.LAST), "%s: Hilfe passt nicht zur Stufe %d" % [kind, s["stage"]])
	var full := await grown([["rumpf", 2, 2], ["rumpf", 4, 2]]); full.loads = {"rumpf": 3, "antrieb": 3, "energie": 3, "passagiere": 3}
	for part in Ship.PARTS: full.add_bonus(part, 5)
	var kinds := full.allowed(); var i := 0
	for ring in range(1, 6): for x in 7: for r in 5:
		if absi(x - 3) + absi(r - 2) == ring and full.at(Vector2i(x, r)).is_empty():
			i += 1; check(full.add(kinds[i % kinds.size()], Vector2i(x, r)) != "", "Volles Schiff: %s %s" % [x, r])
	for m in full.modules: m["state"] = "gebaut"
	check(full.modules.size() == 35 and full.status(main.camp)["stage"] == Ship.LAST, "Kein größtes Schiff: %d, Stufe %d" % [full.modules.size(), full.status(main.camp)["stage"]])
	yards()[1].at = Vector2i(0, 0); await frames(3); await shot("schiff_4_groesstes"); await press(0, "ok"); await frames(3); await shot("schiff_5_groesstes_verladen")
	await press(0, "ok"); check(full.loads["rumpf"] == 3, "Zu voll beladen")

## Jeder mögliche Rat passt unter die Tabelle, und er nennt das Teil, dem am meisten fehlt.
func advices() -> void:
	check(View.first("Energie: 2 von 4. Baut Reaktor oder verladet 1 Treibstoff.") == "Energie: 2 von 4. Baut einen Reaktor.", "Artikel fehlt")
	for kind in Ship.KINDS:
		for list in [[], PLAN.slice(0, 2), PLAN.slice(0, 6), PLAN, [["antrieb", 4, 2], ["wohnen", 4, 1], ["solar", 2, 2], ["rumpf", 2, 1], ["rumpf", 2, 3], ["rumpf", 1, 2]]]:
			var z := await grown(list, kind)
			for n in 4:
				for part in Ship.PARTS: z.loads[part] = n
				var s := z.status(main.camp)
				for t in s["missing"]: check(W.para_lines(View.first(t), WIDE) <= 3, "Rat zu lang: %s" % View.first(t))
				var gaps: Array = s["parts"].values().map(func(p: Dictionary) -> int: return p["need"] - p["value"])
				for p in s["parts"].values():
					if s["next"] != 0 and gaps.max() > 0 and View.advice(s).begins_with(p["name"] + ":"): check(p["need"] - p["value"] == gaps.max(), "Falscher Rat: %s" % View.advice(s))

## Beide bauen und verladen zugleich.
func keys(how: String) -> void:
	var z := await grown([]); var y := yards(); var c = main.camp
	for p in 2:
		await press(p, ["left", "right"][p]); await press(p, "ok"); check(y[p].mode == "wahl", "%s: keine Auswahl" % how)
		while z.allowed()[y[p].pick] != ["rumpf", "wohnen"][p]: await press(p, "right")
	fits(how); await quiet(); await shot("schiff_6_wahl_%s" % how)
	var cells := [Vector2i(2, 2), Vector2i(4, 2)]
	for p in 2: await press(p, "ok"); check(z.at(cells[p]).get("state", "") == "plan", "%s: Person %d zeichnet nicht ein" % [how, p + 1])
	await quiet(); await shot("schiff_7_plan_%s" % how)
	for p in 2:
		await press(p, "ok"); check(not names(y[p]).any(func(s: String) -> bool: return s.begins_with("Von ")), "%s: Anflugseite beim Schiff" % how)
		fits(how); await button(p, "Bauen %d €" % c.module_price(z.at(cells[p])["uid"])); await press(p, "ok")
		check(z.at(cells[p])["state"] == "gebaut", "%s: Person %d baut nicht" % [how, p + 1])
		var said: String = main.views[p].messages.ordered()[0].get("text", ""); check(not "Werkstatt" in said and not "Rakete" in said, "%s: Falsche Meldung: %s" % [how, said])
	# Jeder lädt zwei Teile, das Menü bleibt offen
	for g in Goods.KEYS: c.team.goods[g] = 9
	for p in 2:
		y[p].at = Ship.CORE; await press(p, "ok")
		for part in Ship.PARTS.slice(p * 2, p * 2 + 2):
			var before: int = z.status(c)["parts"][part]["value"]; await button(p, Ship.PART_INFO[part]["name"]); await press(p, "ok")
			check(z.loads[part] == 1 and z.status(c)["parts"][part]["value"] == before + 1 and y[p].mode == "menue", "%s: Person %d verlädt nicht: %s" % [how, p + 1, part])
	fits(how); await quiet(); await shot("schiff_8_verladen_%s" % how)
	c.team.goods["schmuck"] = 0; await frames(3); check(y[1].look._price(y[1], "passagiere")[0].begins_with("Tausch"), "%s: Tausch fehlt" % how); await shot("schiff_9_tausch_%s" % how)
	for p in 2: await press(p, "remove"); check(y[p].mode == "raster", "%s: Liste geht nicht zu" % how)

func mouse() -> void:
	var z := await grown(PLAN, "menschen", 2); var g = main.views[0].hangar; var y = g.yard; main.camp.team.goods["treibstoff"] = 9
	var origin: Vector2 = g.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(52, 52))[0][0].position
	await shot("schiff_a_teils_geplant")
	for i in 2: await click(g, origin + Vector2(3.5, 2.5) * 52.0); await frames(3)
	check(y.mode == "menue" and y.at == Ship.CORE, "Klick auf die Brücke: %s" % y.mode)
	for i in 2: await click(g, origin + Vector2(180, 156 + 21 * 1.5)); await frames(3)
	check(y.button == 1 and z.loads["antrieb"] == 1, "Klick auf eine Zeile: %d %s" % [y.button, z.loads])

## Aus Bauteilen statt für Geld, und ein Feld, das ringsum zugebaut ist, sagt auf der Karte, warum es nicht geht.
func parts() -> void:
	var z := await grown([["rumpf", 2, 2], ["arche", 1, 2]], "menschen", 1); var y = yards()[0]; main.camp.team.goods["bauteile"] = 6
	y.at = Vector2i(1, 2); await press(0, "ok"); fits("Bauteile"); check(names(y).size() == 6, "Knöpfe: %s" % [names(y)]); await shot("schiff_d_bauteile")
	await button(0, "6 Bauteile"); await press(0, "ok"); check(z.at(Vector2i(1, 2))["state"] == "gebaut" and main.camp.team.goods["bauteile"] == 0, "Nicht aus Bauteilen gebaut")
	z = await grown([["rumpf", 2, 2], ["rumpf", 2, 1], ["rumpf", 1, 1], ["rumpf", 0, 1], ["rumpf", 0, 2], ["rumpf", 0, 3], ["rumpf", 1, 3], ["rumpf", 1, 2]], "menschen", 1)
	y.at = Vector2i(1, 2); await quiet(); check(z.approach(z.at(y.at)["uid"]) < 0, "Feld ist nicht zugebaut"); check(W.text_width(y.look.words()["blocked"], Style.SMALL) <= 490.0, "Grund zu lang"); await shot("schiff_e_zugebaut")

## Nach dem Start bleibt das Schiff zu sehen, ändern lässt es sich nicht mehr.
func away() -> void:
	var z := await grown(PLAN); main.camp.team.goods["bauteile"] = 9; z.depart(main.camp); fits("unterwegs"); await press(0, "ok"); await press(0, "ok")
	check(z.loads["rumpf"] == 0 and main.camp.team.goods["bauteile"] == 9, "Nach dem Start verladen")
	yards()[0].mode = "raster"; yards()[0].at = Ship.CORE; await press(0, "ok"); check(names(yards()[0]) == ["Name", "Aussehen"], "Unterwegs noch Verladeknöpfe: %s" % [names(yards()[0])])
	fits("unterwegs, Brücke"); await quiet(); await shot("schiff_b_unterwegs")

## Alle Module groß, im Editor, dunkel und klein.
class Sheet extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
		var look := Views.of("starship"); var types: Array = ["kern"] + Ship.ORDER
		for i in types.size():
			for r in [[110.0, 24.0, true, 1], [290.0, 8.7, true, 0], [380.0, 8.7, false, 2], [460.0, 4.0, true, 4]]:
				draw_set_transform(Vector2(90.0 + i * 157.0, r[0]), 0.0, Vector2.ONE * r[1]); look.module(self, types[i], Craft.PAINT[r[3]], r[2])
		draw_set_transform(Vector2.ZERO)

func sheet() -> void:
	var layer := CanvasLayer.new(); layer.layer = 100; root.add_child(layer); var page := Sheet.new(); page.size = Vector2(1280, 720); layer.add_child(page)
	await frames(2); check(page.is_visible_in_tree(), "Blatt fehlt"); await shot("schiff_c_blatt"); layer.queue_free()
