extends "res://tests/ui/helfer.gd"
## Das Labor mit den Zweigen der Richtungen: volles Bild ohne Überlappung, jede Forschung mit Tastatur, Controller, Ersatztasten und Maus.
## lauf: takt bild
const W = preload("res://scripts/widgets.gd")
const Lang = preload("res://scripts/lang.gd")
const STEPS := {"down": [0, 1], "up": [0, -1], "right": [1, 0], "left": [-1, 0]}

## Werkstatt im Labor, kind ist die Richtung des laufenden Projekts oder "".
func open(kind := "") -> void:
	fresh(); await begin(); var c = main.camp; c.events.clear()
	if kind != "": c.team.station.start(c, kind, 0)
	c.team.money = 90000; c.team.wissen = 900
	for v in main.views: v.hangar.set_tab(1)
	await frames(4)

func index(id: String) -> int: return Parts.RESEARCH.find(Parts.research(id))

## Geht mit echten Tasten auf dem kürzesten Weg zu einer Forschung.
func walk(p: int, to: int) -> void:
	var h = main.views[p].hangar; var from: int = h.lab_cursor; var ways := {from: []}; var todo := [from]
	while not todo.is_empty() and not ways.has(to):
		var at: int = todo.pop_front()
		for k in STEPS:
			var next: int = h.lab_move(at, STEPS[k][0], STEPS[k][1])
			if not ways.has(next): ways[next] = ways[at] + [k]; todo.append(next)
	check(ways.has(to), "Kein Weg zu %d" % to)
	for k in ways.get(to, []): await press(p, k)
	check(h.lab_cursor == to, "Tasten von Person %d führen zu %d statt %d" % [p + 1, h.lab_cursor, to])

## Alles im Bild, nichts übereinander, Zeilen hoch genug für die Schrift.
func fits(what: String) -> void:
	for v in main.views:
		var h = v.hangar; var rects: Array = []; var seen: Array = []; var lab = h.tabs["lab"]
		for b in h.lab_layout():
			for head in b["heads"]: check(W.text_width(head[0], 14) < 200.0, "Überschrift zu lang: %s" % head[0])
			for line in b["lines"]:
				for e in line:
					for r in rects: check(not r.intersects(e[1]), "%s: %s liegt auf %s" % [what, e[1], r])
					rects.append(e[1]); seen.append(e[0]); check(e[1].size.y >= 14.0 and Rect2(0, lab.TOP, h.size.x, h._bottom() - 96.0 - lab.TOP).encloses(e[1]), "%s: Feld %d passt nicht, %s" % [what, e[0], e[1]])
		seen.sort(); check(seen == range(Parts.RESEARCH.size()), "%s: nicht jede Forschung genau einmal" % what)
	var before := Lang.now
	for lang: String in Lang.LANGS: Lang.choose(lang); words(lang)
	Lang.choose(before)

## Alle Texte der Zweige sind übersetzt und passen: Name neben dem Preis, Beschreibung in zwei Zeilen, Grund der Sperre neben dem Namen.
func words(lang: String) -> void:
	var wide: float = main.views[0].hangar.size.x - 24.0; var cell := (wide + 8.0) / 3.0 - 8.0
	for group in main.views[0].hangar.tabs["lab"].LAB_BRANCHES: check(W.text_width(group[1], 14) <= cell, "%s: Überschrift zu lang: %s" % [lang, group[1]])
	for r in Parts.RESEARCH.slice(25):      # der höchste Preis steht neben dem Namen, der dafür nicht zu schmal werden darf
		var price: String = "%d%d" % [r["costs"][0][0], r["costs"][0][1]]; var room := cell - 26.0 - 6.0 - 4.0 - W.text_width(price, 14) - 2.0 * (14 * 0.84 + 4.0) - 8.0
		check(W.text_width(r["name"], 14) * W.SLIMMEST / 100.0 <= room, "%s: Name zu lang: %s braucht %.0f, Platz %.0f" % [lang, r["name"], W.text_width(r["name"], 14), room])
		check(W.para_lines(r["desc"], wide - 98.0) <= 2, "%s: Beschreibung zu lang: %s" % [lang, r["id"]])
		var reasons := ["Erst mit einem Projekt der Richtung %s" % r["branch"].capitalize()] + (["Erst %s erforschen" % Parts.research(r["after"])["name"]] if r.has("after") else [])
		for reason: String in reasons: check(86.0 + W.text_width(r["name"], 18) + 16.0 + W.value_width(reason) + 12.0 <= wide, "%s: Grund neben %s zu lang: %s" % [lang, r["id"], reason])
		if lang != "de": for s: String in [r["name"], r["desc"]] + reasons: check(Lang.t(s) != s, "%s: ohne Übersetzung: %s" % [lang, s])

func test() -> void:
	var had: int = C.pad; await open(); check(not "kapsel_xl" in main.views[0].hangar.tabs["build"].palette_rows()[3][1], "Reisekapsel ohne Forschung in der Werkstatt"); fits("Anfang"); await shot("forschung_1_anfang")
	main.camp.team.levels = {}; await frames(4); fits("nichts erforscht"); await shot("forschung_2_voll")
	for lang in ["en", "es"]: Lang.choose(lang); await frames(4); await shot("forschung_2_voll_" + lang)
	Lang.choose("de")
	for run in [[0, 0, "Tastatur"], [1, 0, "Controller"], [1, -1, "Ersatztasten"]]:
		C.pad = run[1]; C.setup(); await open("industrie"); var p: int = run[0]; var c = main.camp; var h = main.views[p].hangar
		for b in h.lab_layout():
			for line in b["lines"]:
				for e in line: await walk(p, e[0])
		# Gesperrt heißt: kostet nichts und nennt den Grund
		await walk(p, index("eigenbau")); await press(p, "ok"); check(c.team.money == 90000 and c.team.level("eigenbau") == 0, "%s kauft Gesperrtes" % run[2])
		check(main.views[p].messages.list.any(func(m: Dictionary) -> bool: return "Richtung Forschung" in m["text"]), "%s: kein Grund genannt" % run[2]); if p == 0: await shot("forschung_3_gesperrt")
		await walk(p, index("container")); await press(p, "ok"); check(c.team.level("container") == 1 and c.team.money == 88600 and c.team.wissen == 870, "%s kauft nicht: %d €" % [run[2], c.team.money])
		await press(p, "ok"); check(c.team.money == 88600, "%s zahlt zweimal" % run[2]); await frames(3); if p == 0: await shot("forschung_4_gekauft")
		check(W.keys_layout(h.help_entries(), h.size.x - 24.0)[-1] <= 2, "%s: Tastenhilfe zu lang" % run[2])
	# Maus: erster Klick wählt, zweiter kauft. Jede Fläche trifft ihre Forschung
	await open("menschen"); var h = main.views[0].hangar; var c = main.camp
	for b in h.lab_layout():
		for line in b["lines"]:
			for e in line:
				if h.lab_cursor != e[0]: await click(h, e[1].get_center()); check(h.lab_cursor == e[0], "Klick auf %d wählt %d" % [e[0], h.lab_cursor])
	check(c.team.money == 90000, "Wählen kostet Geld")
	await walk(0, index("schub")); await spot_click(h, "kapsel_xl"); await spot_click(h, "kapsel_xl"); check(c.team.level("kapsel_xl") == 0 and main.views[0].messages.list.any(func(m: Dictionary) -> bool: return "Erst Große Kapsel" in m["text"]), "Reisekapsel ohne Große Kapsel"); await shot("forschung_5_reisekapsel")
	c.team.levels["kapsel_l"] = 1; await frames(3); await spot_click(h, "kapsel_xl"); check(c.team.level("kapsel_xl") == 1, "Maus kauft nicht")
	await spot_click(h, "bordschule"); await spot_click(h, "bordschule"); check(c.team.level("bordschule") == 1, "Maus kauft Bordschule nicht")
	# Werkstatt: Die Reisekapsel lässt sich aufsetzen, ein Prototyp anbauen
	h.set_tab(0); h.tabs["build"].add_part("kapsel_xl"); h.on_launch = false; h.in_palette = true; h.row = 3; h.col = 6; await frames(4); check(h.tabs["build"].palette_rows()[3][1][-1] == "kapsel_xl" and main.views[0].prog.stack[0] == "kapsel_xl", "Reisekapsel fehlt in der Werkstatt"); await shot("forschung_6_werkstatt")
	await open("forschung"); c = main.camp; c.team.levels["eigenbau"] = 1; c.team.levels["prototyp"] = 1; await walk(0, index("tank_l")); await frames(3); await shot("forschung_7_eigenbau")
	check(main.views[0].hangar.tabs["lab"].entry(index("tank_l"))["costs"][0] == [2660, 68], "Eigenbau steht nicht im Labor"); await press(0, "ok"); check(c.team.money == 87340 and c.team.level("tank_l") == 1, "Eigenbau: %d €" % c.team.money)
	for r in Parts.RESEARCH.slice(0, 25): c.team.levels[r["id"]] = r["costs"].size()
	await frames(4); fits("alles erforscht"); await shot("forschung_8_fertig")
	C.pad = had; C.setup()

func spot_click(h, id: String) -> void:
	for b in h.lab_layout():
		for line in b["lines"]:
			for e in line:
				if e[0] == index(id): await click(h, e[1].get_center())
