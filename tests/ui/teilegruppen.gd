extends "res://tests/ui/helfer.gd"
## Über jeder Zeile der Teileauswahl steht der Name der Gruppe, in jeder Sprache, mit vier Gruppen und mit Spezialteilen als fünfter.
## Nichts überdeckt sich, und Maus und Tasten treffen das richtige Teil. Bilder: SHOTS=/ordner.
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const Market = preload("res://scripts/market.gd")

func build(p: int): return main.views[p].hangar.tabs["build"]

## Werkstatt mit allen Teilen, special gibt so viele Spezialteile dazu.
func workshop(special: int) -> void:
	fresh(); await begin(); var c = main.camp
	for q in Parts.RESEARCH: c.team.levels[q["id"]] = q["costs"].size()
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	for i in special:
		var it: Dictionary = Market.make_item("t%d" % i, ["merkur", "tank_xl", "booster"][i % 3], i % 3 + 1, rng)
		Market.register(it); c.team.items[it["uid"]] = it
	for v in main.views: v.hangar.set_tab(0); v.messages.list.clear()
	await frames(4)

func test() -> void:
	var had: int = C.pad; var before := Lang.now; C.pad = 0; C.setup()
	for special in [0, 8]:
		await workshop(special); var name := "%d Spezialteile" % special
		for lang: String in Lang.LANGS:
			Lang.choose(lang); await fits("%s, %s" % [lang, name]); await shot("teile_%s_%d" % [lang, special])
		Lang.choose("de"); await mouse(name)
		for p in 2: await keys(p, name)
	Lang.choose(before); C.pad = had; C.setup()

## Name über den Teilen, Teile über der Beschreibung, Beschreibung über der Reichweite.
func fits(name: String) -> void:
	for p in 2:
		var b = build(p); var h = main.views[p].hangar; b.on_launch = false; b.in_palette = true; b.row = 0; b.col = 0
		var rows: Array = b.palette_rows(); await frames(3); var last := 0.0
		check(b.heads.size() == rows.size(), "%s: %d Namen für %d Gruppen" % [name, b.heads.size(), rows.size()])
		for i in rows.size():
			var r: Rect2 = b.heads[i][1]; check(b.heads[i][0] == Lang.t(rows[i][0]), "%s: „%s“ ist abgeschnitten" % [name, b.heads[i][0]])
			check(W.text_width(rows[i][0], Style.SMALL) <= r.size.x and r.end.x <= h.size.x, "%s: %s passt nicht in die Breite" % [name, rows[i][0]])
			check(r.position.y >= last - 0.5, "%s: %s liegt auf der Zeile darüber" % [name, rows[i][0]])
			for id in rows[i][1].slice(0, 6):
				var tile: Rect2 = b.tiles[id]; check(tile.position.y >= r.end.y - 0.5 and tile.size.y >= 38.0, "%s: %s liegt schlecht: %s" % [name, id, tile]); last = maxf(last, tile.end.y)
		check(last <= b.low() - 78.0 - b.INFO + 0.5, name + ": Die Teile reichen in die Beschreibung")
		# Die längste Beschreibung endet vor der Reichweite
		for row in rows: for id in row[1]: check(37.0 + mini(3, W.para_lines(Parts.info(Parts.base_of(id)), h.size.x - 12.0 - 272.0)) * W.LINE <= b.INFO, "%s: Beschreibung von %s" % [name, id])

## Ein Klick auf jedes sichtbare Teil der linken Hälfte wählt und baut genau dieses.
func mouse(name: String) -> void:
	var v = main.views[0]; var b = build(0); var rows: Array = b.palette_rows()
	for i in rows.size(): for k in mini(6, rows[i][1].size()):
		var id: String = rows[i][1][k]; b.row = 0; b.col = 0; v.prog.stack = ["kapsel", "tank_m", "funke"]; await frames(2)
		await click(v.hangar, b.tiles[id].get_center()); check(b.row == i and b.col == k and id in v.prog.stack, "%s: Klick auf %s wählt %d, %d und baut %s" % [name, id, b.row, b.col, v.prog.stack])

## Jede Zeile von oben nach unten, jedes Teil von links nach rechts.
func keys(p: int, name: String) -> void:
	var v = main.views[p]; var b = build(p); var rows: Array = b.palette_rows()
	for i in rows.size():
		b.on_launch = false; b.in_palette = true; b.row = 0; b.col = 0; v.prog.stack = ["kapsel"]
		for k in i: await press(p, "down")
		for k in rows[i][1].size():
			if k > 0: await press(p, "right")
			check(b.row == i and b.col == k, "%s, Person %d: Statt %d, %d gewählt: %d, %d" % [name, p + 1, i, k, b.row, b.col])
		v.prog.stack = ["kapsel"]; await press(p, "ok"); check(rows[i][1][-1] in v.prog.stack, "%s, Person %d: %s wird nicht angebaut: %s" % [name, p + 1, rows[i][1][-1], v.prog.stack])
