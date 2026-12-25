extends "res://tests/ui/helfer.gd"
## Module schmücken: Auswahl mit Tastatur, Controller, Ersatztasten und Maus, Speichern und Laden, alte Stände, gleiche Zahlen.
## lauf: takt bild
const Decor = preload("res://scripts/decor.gd")
const Craft = preload("res://scripts/craft.gd")
const Views = preload("res://scripts/views/index.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")

func yards() -> Array: return [main.views[0].hangar.yard, main.views[1].hangar.yard]

## Eine Station mit neun fertigen Modulen und je einem im Plan und in der Werkstatt.
func grown() -> void:
	fresh(); var c = main.camp; c.decide(); c.find("s_orbit")["done"] = 1; c.week = 3; c._plan_week(); c.decide("forschung"); await begin()
	c.team.money = 9000; var st = c.team.station
	for l in [["solar", 2, 2], ["labor", 3, 1], ["dock", 4, 2], ["werk", 5, 2], ["wohnen", 2, 1], ["sternwarte", 4, 1], ["garten", 1, 1], ["tank", 5, 1], ["solar", 3, 3], ["wohnen", 4, 3]]: st.add(l[0], Vector2i(l[1], l[2]))
	for m in st.modules.slice(0, 9): m["state"] = "gebaut"
	c.build_module(0, "m9")
	for v in main.views: v.hangar.set_tab(5)
	await frames(3)

## Drückt sich im Menü bis zu einem Knopf vor und löst ihn aus.
func button(p: int, name: String) -> void:
	var y = yards()[p]; var at: int = y.actions().map(func(a: Array) -> String: return a[0]).find(name)
	check(at >= 0, "Knopf fehlt: " + name)
	while y.button != at: await press(p, "right")
	await press(p, "ok")

func dress(list: Array) -> void:
	for i in list.size():
		for k in 4: Decor.choose(list[i], Decor.KINDS[k], [i, 1 + i % 5, 1 + i % 4, 1 + (i * 2) % 5][k])

func test() -> void:
	var had: int = C.pad; Parts.moon = true
	check(Decor.PAINTS.size() == Craft.PAINT.size(), "Farben ohne Namen")
	check(Decor.LIGHTS.keys() == Decor.CHOICES["licht"].keys().slice(1), "Lichter ohne Farbe")
	for pad in [0, -1]:
		C.pad = pad; C.setup(); await grown(); await _keys(pad)
	C.pad = had; C.setup()
	await _mouse()
	await _saving()
	await _pictures()
	Parts.moon = false

## Beide schmücken zugleich ein eigenes Modul, eines davon liegt in der Werkstatt.
func _keys(pad: int) -> void:
	var st = main.camp.team.station; var y := yards(); var before := str(st.measure(st.modules)); var money: int = main.camp.team.money
	y[0].at = Vector2i(2, 1); y[1].at = Vector2i(3, 3); var m = [st.at(y[0].at), st.at(y[1].at)]
	for p in 2:
		await press(p, "ok"); await button(p, "Aussehen"); check(y[p].mode == "schmuck", "Person %d schmückt nicht" % (p + 1))
		await press(p, "right"); await press(p, "down"); await press(p, "left"); await press(p, "down")
		for i in p + 2: await press(p, "right")
		await press(p, "down"); await press(p, "right"); await press(p, "right")
		check(m[p]["color"] == 1 and m[p].get("decor", {}) == {"fahne": "herz", "fenster": ["bogen", "raute"][p], "licht": "rot"}, "Person %d, Gerät %d: %s" % [p + 1, pad, m[p]])
	check(Parts.special["m9"]["color"] == 1, "Farbe fehlt im Teilekatalog")
	for v in main.views: check(W.keys_layout(v.hangar.help_entries(), v.hangar.size.x - 24.0)[-1] <= 2, "Tastenhilfe zu lang")
	await frames(2); await shot("deko_1_auswahl_%s" % ("pad" if pad == 0 else "ersatz"))
	check(str(st.measure(st.modules)) == before and main.camp.team.money == money, "Schmuck ändert Zahlen")
	# Zurück auf nichts hinterlässt keine Spur
	await press(0, "right"); await press(0, "right"); await press(0, "right"); await press(0, "right"); check(not m[0]["decor"].has("licht"), "„wie gebaut“ bleibt gespeichert: %s" % m[0]["decor"])
	await press(0, "ok"); check(y[0].mode == "menue", "OK beendet das Schmücken nicht"); await shot("deko_2_menue_%s" % ("pad" if pad == 0 else "ersatz"))
	# Der andere nimmt das Modul weg
	main.camp.remove_module(0, "m9"); await frames(2); check(st.at(Vector2i(3, 3)).is_empty() and y[1].mode == "raster", "Schmücken ohne Modul: %s" % y[1].mode)

func _mouse() -> void:
	await grown(); var h = main.views[0].hangar; var y = h.yard; y.at = Vector2i(5, 2); await press(0, "ok"); await button(0, "Aussehen"); await frames(3)
	var tiles: Array = h.hits.filter(func(b: Array) -> bool: return b[0].size.x == 34.0); check(tiles.size() == 23, "Klickflächen: %d" % tiles.size())
	for b in tiles: check(b[0].end.x < h.size.x - 12.0 and b[0].end.y <= h._bottom() and b[0].size.y >= 20.0, "Fläche passt nicht: %s" % b[0])
	await click(h, tiles[6 + 3][0].get_center()); check(Decor.pick(main.camp.team.station.at(y.at), "fahne") == "stern" and y.trim == 1, "Maus wählt keine Fahne")
	await click(h, h.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(52, 52))[2 * 5 + 1][0].get_center()); check(y.mode == "raster" and y.at == Vector2i(2, 1), "Klick aufs Raster beendet nicht: %s %s" % [y.mode, y.at])

func _saving() -> void:
	await grown(); var st = main.camp.team.station; dress(st.modules); st.modules[1]["name"] = "HEIM"
	var want := str(st.modules.map(func(m: Dictionary) -> Array: return [m["uid"], m["color"], m.get("decor", {})]))
	main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); st = main.camp.team.station
	check(str(st.modules.map(func(m: Dictionary) -> Array: return [m["uid"], m["color"], m.get("decor", {})])) == want, "Nicht gleich geladen")
	# Ein alter Stand kennt keinen Schmuck, ein neuerer vielleicht einen fremden
	var d: Dictionary = JSON.parse_string(JSON.stringify(main.camp.to_dict()))
	for m in d["team"]["station"]["modules"]: m.erase("decor")
	d["team"]["station"]["modules"][2]["decor"] = {"fahne": "drache"}
	var old := Campaign.new(1); old.from_dict(d); st = old.team.station
	check(st.modules.size() == 11 and Decor.KINDS.all(func(k: String) -> bool: return k == "farbe" or Decor.index(st.modules[2], k) == 0), "Alter Stand: %s" % [st.modules[2]])
	main.camp = old
	for v in main.views: v.camp = old; v.hangar.set_tab(5)
	await frames(4); await shot("deko_3_alter_stand")

## Ein Blatt mit allen Arten und Größen, wie Editor und Flug sie zeichnen.
class Sheet extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
		var types := ["kern", "solar", "dock", "wohnen", "labor", "werk", "tank", "garten", "sternwarte", "raffinerie", "kuppel", "mine", "bergwerk", "atelier", "siedlung", "neu"]
		var look := Views.of("moonbase")
		for i in types.size():
			for row in 3:
				var m := {"uid": "x", "type": types[i], "color": (i + row) % 6}
				for k in 3: Decor.choose(m, Decor.KINDS[k + 1], 1 + (i + row * 2 + k) % (Decor.names(Decor.KINDS[k + 1]).size() - 1))
				one(look, m, Vector2(42 + i * 78, 42 + row * 80), 11.0, 0.0, row < 2)
			for row in 5: one(look, {"uid": "x", "type": types[i], "color": 1, "decor": {"fahne": "team", "fenster": "rund", "licht": "tuerkis"}}, Vector2(42 + i * 78, 290 + row * 60), [8.7, 6.0, 4.0, 2.5, 1.6][row], 0.5, true)
	func one(look, m: Dictionary, pos: Vector2, k: float, turn: float, lit: bool) -> void:
		draw_set_transform(pos, turn, Vector2.ONE * k); look.module(self, m["type"], Craft.PAINT[m["color"]], lit); draw_set_transform(Vector2.ZERO)
		Decor.draw(self, Decor.field(pos, k), m, turn, lit)

## Eine drehende Station, wie der Flug sie zeichnet.
class Turned extends Control:
	var list: Array
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Style.SPACE)
		for t in [[Vector2(330, 330), 14.0, 0.5], [Vector2(850, 200), 7.0, -0.9], [Vector2(850, 480), 4.0, 2.0], [Vector2(1130, 480), 2.0, 2.0]]:
			Craft.station(self, list, t[0], t[1], t[2], ["m4"]); Decor.station(self, list, t[0], t[1], t[2], ["m4"])

func _pictures() -> void:
	await grown(); var st = main.camp.team.station; dress(st.modules)
	yards()[0].at = Vector2i(2, 1); yards()[1].at = Vector2i(1, 1); await press(1, "ok"); await frames(3); await shot("deko_4_station")
	# Mondbasis: dieselbe Karte, wegen der Leiste enger
	var b = main.camp.team.base; b.found("ebene", "industrie", 1, main.camp.week); b.find("l0")["state"] = "gebaut"
	for l in [["solar", 3, 2], ["mine", 2, 3], ["werk", 1, 3], ["wohnen", 2, 2], ["bergwerk", 0, 3], ["atelier", 4, 4]]: check(b.add(l[0], Vector2i(l[1], l[2])) != "", "Geht nicht: %s" % [l])
	dress(b.modules); await press(1, "remove")
	for p in 2: await press(p, "slot_next"); await press(p, "ok"); await button(p, "Aussehen")
	await frames(3); await shot("deko_5_mondbasis")
	var h = main.views[0].hangar
	for t in h.hits.filter(func(q: Array) -> bool: return q[0].size.x == 34.0): check(t[0].end.y <= h._bottom() and t[0].size.y >= 20.0, "Zu eng auf dem Mond: %s" % t[0])
	for page in [Sheet.new(), Turned.new()]:
		if page is Turned: page.list = st.built()
		var layer := CanvasLayer.new(); layer.layer = 100; root.add_child(layer); page.size = Vector2(1280, 720); layer.add_child(page); await frames(2)
		await shot("deko_6_blatt" if page is Sheet else "deko_7_drehend"); layer.queue_free()
