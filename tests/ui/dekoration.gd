extends "res://tests/ui/helfer.gd"
## Module schmücken: Auswahl mit Tastatur, Controller, Ersatztasten und Maus, Speichern und Laden, alte und beschädigte Stände, gleiche Zahlen.
## Dazu, dass Raster, Station, Andocken und Mondbasis den Schmuck wirklich zeichnen: Das stehende Bild muss sich mit ihm ändern.
## lauf: takt bild
const Decor = preload("res://scripts/decor.gd")
const Craft = preload("res://scripts/craft.gd")
const Views = preload("res://scripts/views/index.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const Ship = preload("res://scripts/ship.gd")
const Base = preload("res://scripts/projects/moonbase.gd")
const Scene = preload("res://scripts/scenes/scene.gd")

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
	await _leaving()
	await _broken()
	await _pictures()
	await _drawn_grid()
	await _drawn_station()
	await _drawn_base()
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

## Schmuck jedes Moduls im gespeicherten Stand auf der Platte.
func saved(project: String) -> Array:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE_PATH))
	return d["campaign"]["team"][project]["modules"].map(func(m: Dictionary) -> Array: return [int(m["color"]), m.get("decor", {})])

## Wer beim Schmücken den Reiter oder den Bauplatz wechselt, hat seine Wahl trotzdem gespeichert.
func _leaving() -> void:
	for way in ["tab_next", "start", "leiste"]:
		await grown(); var y = yards()[0]; var st = main.camp.team.station; y.at = Vector2i(2, 1); var i: int = st.modules.find(st.at(y.at))
		if way == "leiste": main.camp.team.base.found("ebene", "industrie", 1, main.camp.week); await frames(3)
		await press(0, "ok"); await button(0, "Aussehen"); main.save_game()
		await press(0, "right"); await press(0, "down"); await press(0, "right")
		check(saved("station")[i] == [0, {}], "%s: schon vor dem Wechsel gespeichert, der Test prüft nichts" % way)
		if way == "leiste": main.views[0].hangar.front().choose("moonbase"); await frames(2)
		else: await press(0, way)
		check(y.mode == "raster" and saved("station")[i] == [1, {"fahne": "wimpel"}], "%s: Wahl fehlt im Stand: %s" % [way, saved("station")[i]])

## Steht im Stand statt des Schmucks irgendetwas, gilt das Modul als ungeschmückt, und die Werkstatt ist vollständig.
func _broken() -> void:
	await grown(); var h = main.views[0].hangar; var plain: int = h.hits.size(); main.save_game(); var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE_PATH))
	var junk := [null, "rot", [1, 2], 3.0, true, {"fahne": null, "licht": ["rot"]}]
	for i in junk.size(): d["campaign"]["team"]["station"]["modules"][i]["decor"] = junk[i]
	var f := FileAccess.open(main.SAVE_PATH, FileAccess.WRITE); f.store_string(JSON.stringify(d)); f.close()
	check(main.load_slot(main.SAVE_PATH), "Beschädigter Schmuck: Stand lädt nicht"); await frames(20)
	for v in main.views: v.hangar.set_tab(5)
	await frames(4); await shot("deko_8_beschaedigt"); var st = main.camp.team.station
	check(h.hits.size() == plain, "Werkstatt unvollständig: %d statt %d Klickflächen" % [h.hits.size(), plain])
	for i in junk.size(): for k in ["fahne", "fenster", "licht"]: check(Decor.index(st.modules[i], k) == 0, "%s gilt als Schmuck" % [junk[i]])
	yards()[0].at = Vector2i(st.modules[1]["x"], st.modules[1]["y"]); await press(0, "ok"); await button(0, "Aussehen"); await press(0, "down"); await press(0, "right")
	check(st.modules[1]["decor"] == {"fahne": "wimpel"}, "Lässt sich nicht mehr schmücken: %s" % [st.modules[1]["decor"]])

## Das Bild, wenn alles stillsteht. Nur dann kommt jeder Unterschied vom Schmuck.
func still(c: Control) -> Image:
	c.queue_redraw(); await frames(2); await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Bildpunkte, die sich in einem Feld um at (in den Koordinaten von c) unterscheiden.
func differing(a: Image, b: Image, c: Control, at: Vector2, half: float) -> int:
	var t := root.get_final_transform() * c.get_global_transform(); var r := Rect2i(Rect2(t * (at - Vector2.ONE * half), t.basis_xform(Vector2.ONE * half * 2.0))).intersection(Rect2i(Vector2i.ZERO, a.get_size())); var n := 0
	for x in range(r.position.x, r.end.x): for y in range(r.position.y, r.end.y): n += int(a.get_pixel(x, y) != b.get_pixel(x, y))
	return n

## Zeichnet c mit und ohne Schmuck der Module in list. spots nennt zu jedem seine Mitte und die halbe Breite, in der sich etwas ändern muss.
func compare(where: String, c: Control, list: Array, spots: Array) -> void:
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var full := await still(c); var again := await still(c); var kept := list.map(func(m: Dictionary): return m["decor"])
	for m in list: m.erase("decor")
	var bare := await still(c)
	for i in list.size(): list[i]["decor"] = kept[i]
	main.process_mode = Node.PROCESS_MODE_INHERIT
	check(not list.is_empty() and list.size() == spots.size(), "%s: nichts zu vergleichen" % where)
	for i in spots.size():
		check(differing(full, again, c, spots[i][0], spots[i][1]) == 0, "%s: Das Bild steht nicht still" % where)
		check(differing(full, bare, c, spots[i][0], spots[i][1]) > 20, "%s: Schmuck fehlt an %s" % [where, list[i]["type"]])

func _drawn_grid() -> void:
	await grown(); var st = main.camp.team.station; dress(st.modules); var h = main.views[0].hangar; h.yard.at = Vector2i(0, 0); await frames(3)
	var boxes: Array = h.hits.filter(func(q: Array) -> bool: return q[0].size == Vector2(52, 52)).map(func(q: Array) -> Rect2: return q[0])
	await compare("Raster", h, st.modules, st.modules.map(func(m: Dictionary) -> Array: return [boxes[m["x"] * st.rows + m["y"]].get_center(), 24.0]))

## Kamera des Fluges, wie flight.gd sie den Orten gibt.
func camera(p: int) -> Array:
	var f = main.views[p].flight; var s = main.views[p].ship; var h := Parts.total_height(s.segs) * 0.5; var up: float = s.up_angle(); var own = f.stage()
	var mid: Array = own.center(s) if own != null else [s.x + cos(s.ang) * h, s.y + sin(s.ang) * h]
	return [mid[0], mid[1], cos(up), sin(up), f.cam_scale, Vector2(f.size.x * 0.5, f.cam_y)]

## Links fliegt jemand an der Station vorbei, rechts dockt jemand mit einem geschmückten Modul auf der Nase an.
func _drawn_station() -> void:
	await grown(); var c = main.camp; var st = c.team.station; dress(st.modules); c.used = [0, 0] as Array[int]
	for p in 2: main.views[p].prog.stack = ["kapsel", "schirm"] + ([] if p == 0 else ["m9"]) + ["tank_m", "luna"]; main.views[p].launch()
	await frames(3); check(main.views.all(func(v) -> bool: return v.mode == "flug"), "Fliegen nicht")
	for p in 2:
		var s = main.views[p].ship; s.target = "station"; var o = Ship.target_state("station", s.now()); var away: float = [40.0, 100.0][p]
		s.grounded = false; s.ignited = true; s.body = 0; s.max_alt = 60000.0; s.throttle = 0.0; s.x = o[0] + away; s.y = o[1]; s.vx = o[2] - p * 2.0; s.vy = o[3]
	var right = main.views[1].ship
	for i in 600: if right.docking == null: await frames(1)
	check(right.docking != null and main.views[0].ship.docking == null, "Anflug beginnt nicht"); if right.docking == null: return
	await frames(60); await shot("deko_9_flug_station")
	for p in 2:
		var f = main.views[p].flight; var cam := camera(p); var o = Ship.target_state("station", main.views[p].ship.now()); var turn: float = -f.scenes[0].turn() + main.views[p].ship.up_angle() - PI / 2.0
		var on := func(m: Dictionary) -> Vector2: return Scene.at(cam, o[0], o[1]) + (Craft.place(m) * cam[4]).rotated(turn)
		var seen: Array = st.built().filter(func(m: Dictionary) -> bool: return Rect2(Vector2.ZERO, f.size).grow(-20.0).has_point(on.call(m)) and on.call(m).y > 200.0 and on.call(m).y < f.size.y - 200.0)
		await compare("Station im Flug, Hälfte %d, %.1f Pixel je Meter" % [p + 1, cam[4]], f, seen, seen.map(func(m: Dictionary) -> Array: return [on.call(m), 3.0 * cam[4]]))
	var d = right.docking; var cam := camera(1); var o = Ship.target_state("station", right.now()); var at: Vector2 = Vector2(d.x, d.y) + Vector2.from_angle(d.ang) * (d.length - Base.CELL) * 0.5
	await compare("Modul auf der Nase", main.views[1].flight, [st.find("m9")], [[Scene.at(cam, o[0] + at.x, o[1] + at.y), 3.0 * cam[4]]])
	for v in main.views: v.ship.outcome = "abort"; v.finish_flight()
	await frames(5)

## Ein Schiff steht neben der Basis, in jedem Modul arbeitet jemand. Der Schmuck ist da, und keine Lampe verdeckt eine andere.
func _drawn_base() -> void:
	await grown(); var c = main.camp; var b = c.team.base; b.found("ebene", "industrie", 1, c.week); b.find("l0")["state"] = "gebaut"; c.team.items.erase("l0"); c.used = [0, 0] as Array[int]
	for l in [["solar", 3, 2], ["mine", 2, 3], ["werk", 1, 3], ["wohnen", 2, 2]]: check(b.add(l[0], Vector2i(l[1], l[2])) != "", "Geht nicht: %s" % [l])
	for m in b.modules: m["state"] = "gebaut"; m["decor"] = {"fahne": "stern", "fenster": "rund", "licht": "violett"}
	var crew = c.team.crew; var at_work: Array = b.modules.filter(func(m: Dictionary) -> bool: return m["type"] in ["mine", "werk"])
	for i in at_work.size(): check(crew.assign(crew.members[i], at_work[i]["uid"], b) == "", "Lässt sich nicht einteilen: %s" % at_work[i]["type"])
	var v = main.views[0]; v.prog.stack = ["sonde", "beine", "tank_m", "luna"]; v.launch(); await frames(3); v.flight.zoom = 0.22; var s = v.ship; var r: float = Base.MOON + Base.height("ebene", -50.0) + 0.5; var a: float = Base.SITES["ebene"]["angle"] + 50.0 / Base.MOON
	s.body = 1; s.grounded = false; s.ignited = true; s.max_alt = 1.2e6; s.x = cos(a) * r; s.y = sin(a) * r; s.ang = a; s.om = 0.0; s.throttle = 0.0; s.vx = -cos(a) * 0.5; s.vy = -sin(a) * 0.5; s.predict()
	await frames(90); check(s.grounded, "Steht nicht auf dem Mond: %s" % s.outcome); await shot("deko_10_flug_mond")
	var f = v.flight; var cam := camera(0); var sc = f.scenes[1]
	var on := func(m: Dictionary) -> Vector2: return sc._spot(cam, (m["x"] - 3) * Base.CELL - Base.PAD, (b.core().y - m["y"] + 0.5) * Base.CELL)
	var seen: Array = b.built().filter(func(m: Dictionary) -> bool: return on.call(m).x > 3.0 * cam[4] and on.call(m).x < f.size.x - 3.0 * cam[4])
	await compare("Mondbasis im Flug, %.1f Pixel je Meter" % cam[4], f, seen, seen.map(func(m: Dictionary) -> Array: return [on.call(m), 3.0 * cam[4]]))
	check(at_work.all(func(m: Dictionary) -> bool: return m in seen and b.here(crew.staff(c.week)).has(m["uid"])), "Es arbeitet niemand im Bild")
	main.process_mode = Node.PROCESS_MODE_DISABLED; var img := await still(f); main.process_mode = Node.PROCESS_MODE_INHERIT; var t: Transform2D = root.get_final_transform() * f.get_global_transform()
	for m in at_work:
		var lamps: Vector2 = Decor._place(m["type"], "lamps")
		for x in [-lamps.x, lamps.x]:
			# Ein Bildpunkt Spielraum, weil die Lampe hier nur fünf breit ist
			var mid := Vector2i(t * (on.call(m) + Vector2(x, lamps.y) * cam[4])); var want: Color = Decor.LIGHTS["violett"]; var off := INF
			for i in 9: var got := img.get_pixelv(mid + Vector2i(i % 3 - 1, i / 3 - 1)); off = minf(off, absf(got.r - want.r) + absf(got.g - want.g) + absf(got.b - want.b))
			check(off < 0.05, "%s: Lampe bei %.1f verdeckt, Abstand zur Farbe %.2f" % [m["type"], x, off])
	s.outcome = "abort"; v.finish_flight(); await frames(5)
