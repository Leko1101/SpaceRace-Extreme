extends "res://tests/ui/helfer.gd"
## Die Wahl des Zukunftsprojekts: ein, zwei und vier spielbare Projekte, die zweite Wahl danach, einig und uneinig,
## mit Tastatur, Controller, Ersatztasten und Maus, mitten in der Frage gespeichert, alte Stände, Texte passen in die Karten.
## lauf: takt bild
const Projects = preload("res://scripts/projects/index.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const Turm = preload("res://tests/attrappen/leuchtturm.gd")

func asked(): return main.draft.kickoff.current()

func playable(list: Array) -> void:
	for k in Projects.future: Parts.playable[k] = k in list

## Projekte, die noch leer sind, leihen sich die Richtungen vom Leuchtturm, damit die Frage nach der Wahl etwas zeigen kann.
func fill() -> void:
	for k in Projects.future:
		var p = main.camp.team.projects[k]
		if p.projects.is_empty(): p.types = Turm.TYPES; p.projects = Turm.PROJECTS

## Mondbasis fertig, diese Projekte sind spielbar, done sind schon geschafft, boss leitet.
func asking(list: Array, boss := 0, done := [], week := 7) -> void:
	playable(list); fresh(); fill(); var c = main.camp; c.decide(); c.find("s_orbit")["done"] = 1; c.week = week; var t = c.team
	t.base.found("ebene", "industrie", 0, 5); t.base.project = {}; t.base.finished = [["industrie", 6]]
	for k in done: t.projects[k].picked = true; t.projects[k].kind = "forschung"; t.projects[k].finished = [["forschung", week - 1]]
	t.station.finished = [["forschung", 3], ["menschen", 4]].slice(0, 1 + (boss + done.size()) % 2)      # die Leitung wechselt mit jedem fertigen Projekt
	c._next_stage(); main._start(); await frames(20)
	check(c.lead() == boss and main.state == "auswahl", "Leitung %d statt %d, %s" % [c.lead(), boss, main.state])

func reload() -> void:
	main.save_game(); main.load_slot(main.SAVE_PATH); fill(); await frames(20)

func picked() -> Array: return Projects.future.filter(func(k): return main.camp.team.projects[k].picked)

func test() -> void:
	var before: Dictionary = Parts.playable.duplicate(); var had: int = C.pad
	Parts.playable["starship"] = false      # sonst fragt die Besprechung ab Woche 9 auch danach
	for pad in [0, -1]:
		C.pad = pad; C.setup(); await inputs("mit Controller" if pad == 0 else "mit Ersatztasten")
	C.pad = had; C.setup()
	await counts(); await second(); await old()
	Parts.playable = before

func inputs(how: String) -> void:
	# einig: Eine Stimme reicht nicht, zwei gleiche gelten sofort. Die Zeiger springen über gesperrte Karten.
	await asking(["hotel", "mars"]); var c = main.camp
	check(c.plan["stage"] == "route" and c.choices() == ["hotel", "mars"], "Route, %s: %s" % [how, c.plan])
	for p in 2: await press(p, "right")
	check(main.draft.cursors == ([1, 1] as Array[int]), "Zeiger, %s: %s" % [how, main.draft.cursors])
	await press(1, "right"); check(main.draft.cursors == ([1, 0] as Array[int]), "Zeiger läuft nicht um, " + how); await press(1, "left")
	await press(0, "ok"); check(picked() == [] and c.plan["votes"] == ["mars", ""], "Eine Stimme reicht schon, " + how)
	await press(0, "ok"); check(c.plan["votes"] == ["", ""], "Stimme lässt sich nicht zurücknehmen, " + how); await press(0, "ok")
	await press(1, "ok"); check(picked() == ["mars"] and c.plan["stage"] == "richtung" and c.question()["project"] == c.team.projects["mars"], "Einig, %s: %s %s" % [how, picked(), c.plan])
	# uneinig: Es gilt, wer leitet. Dazwischen gespeichert, danach auch
	for boss in 2:
		await asking(["hotel", "mars"], boss); await press(1 - boss, "ok"); await reload(); c = main.camp
		check(c.plan["stage"] == "route" and c.plan["votes"][1 - boss] == "hotel" and c.choices() == ["hotel", "mars"] and picked() == [], "Nach dem Laden, %s: %s" % [how, c.plan])
		await press(boss, "right"); await press(boss, "ok"); check(picked() == ["mars"], "Leitung %d entscheidet nicht, %s: %s" % [boss, how, picked()])
		await reload(); check(picked() == ["mars"] and main.camp.plan["stage"] == "richtung", "Die Wahl ist nach dem Laden weg, %s: %s" % [how, picked()])

## Ein, zwei und vier spielbare Projekte: Alle Karten sind zu sehen, nur die spielbaren lassen sich wählen.
func counts() -> void:
	for list in [["hotel"], ["hotel", "swarm"], ["hotel", "shipyard", "mars", "swarm"]]:
		await asking(list, 1); var q = asked()
		check(q.options() == list and main.draft.hits.size() == list.size(), "%d spielbar: %s, %d Klickflächen" % [list.size(), q.options(), main.draft.hits.size()])
		for k in Projects.future: check(q.state(k) == ("wahl" if k in list else "gesperrt"), "%s: %s" % [k, q.state(k)])
		check(("Luxushotel" in q.title()) == (list.size() == 1), "Überschrift: " + q.title())
		fits(q); await shot("route_%d" % list.size())
	# Maus: eine gesperrte Karte tut nichts, eine offene stimmt ab
	await asking(["hotel", "swarm"]); var a: Rect2 = main.draft.hits[0][0]; var b: Rect2 = main.draft.hits[1][0]
	await click(main.draft, (a.get_center() + b.get_center()) * 0.5); check(main.camp.plan["votes"] == ["", ""], "Eine gesperrte Karte lässt sich wählen")
	await click(main.draft, b.get_center()); check(main.camp.plan["votes"] == ["swarm", ""], "Maus wählt nicht: %s" % main.camp.plan)
	await press(1, "ok"); check(picked() == ["swarm"], "Leitung 0 mit der Maus")
	# nur eins spielbar: Pfeiltasten schaden nicht, beide stimmen zu
	await asking(["hotel"]); await press(0, "right"); await press(1, "down"); await press(0, "ok"); await shot("route_stimme"); await press(1, "ok"); check(picked() == ["hotel"], "Ein Projekt lässt sich nicht wählen")
	# keins spielbar: Die Besprechung fragt nicht danach und geht weiter
	await asking([]); check(main.camp.plan["stage"] == "projekt", "Ohne spielbares Projekt: %s" % main.camp.plan)

## Nach dem ersten Zukunftsprojekt fragt die Besprechung wieder, das geschaffte ist zu sehen und nicht mehr wählbar.
func second() -> void:
	await asking(["hotel", "shipyard", "mars", "swarm"], 1, ["hotel"], 10); var q = asked()
	check(q.options() == ["shipyard", "mars", "swarm"] and q.state("hotel") == "geschafft" and q.path().has(["Luxushotel", "fertig"]), "Zweite Wahl: %s %s" % [q.options(), q.path()])
	fits(q); await shot("route_zweite")
	await reload(); check(asked().state("hotel") == "geschafft" and main.camp.choices().size() == 3, "Zweite Wahl nach dem Laden: %s" % [main.camp.choices()])
	for p in 2: await press(p, "right"); await press(p, "ok")
	check(picked() == ["hotel", "mars"] and main.camp.question()["project"] == main.camp.team.projects["mars"], "Zweite Wahl zählt nicht: %s" % [picked()])
	await asking(["hotel", "swarm"], 0, ["hotel"], 11); check(asked().options() == ["swarm"] and asked().time_left() == "diese und noch eine Woche", "Letztes Projekt: %s" % asked().time_left()); fits(asked())
	await asking(["mars"], 0, [], 12); check(asked().time_left() == "nur noch diese Woche", "Woche 12: " + asked().time_left()); fits(asked()); await shot("route_woche12")
	await asking(["hotel"], 0, ["hotel"], 9); check(main.camp.plan["stage"] == "projekt", "Alles gewählt, trotzdem: %s" % main.camp.plan)

## Ein Stand, der noch keine Zukunftsprojekte kennt, lädt und fragt.
func old() -> void:
	await asking(["hotel", "mars"]); var d: Dictionary = JSON.parse_string(JSON.stringify(main.camp.to_dict())); d["team"].erase("projects")
	main.camp.from_dict(d); fill(); main._start(); await frames(20); check(main.camp.choices() == ["hotel", "mars"] and picked() == [] and asked().state("swarm") == "gesperrt", "Alter Stand: %s" % main.camp.plan)

## Jeder Text passt in seine Karte, Karten überdecken weder einander noch die Tastenhilfe, der Weg bleibt im Bild.
func fits(q) -> void:
	var wide: float = main.draft.hits[0][0].size.x - 40.0; var font := ThemeDB.fallback_font
	for h in main.draft.hits: check(Rect2(0, q.TOP, main.draft.size.x, main.draft.size.y - 60.0 - q.TOP).encloses(h[0]) and h[0].size.y >= q.ROWS_TOP + 3 * q.ROW + 40.0 + 34.0, "Karte zu klein: %s" % h[0])
	for k in Projects.future:
		check(W.text_width(q.card(k)["title"], 24) <= wide, "Titel zu lang: " + k)
		for row in q.ROWS:
			var lines := roundi(font.get_multiline_string_size(q.INFO[k][row[0]], HORIZONTAL_ALIGNMENT_LEFT, wide, Style.MEDIUM).y / font.get_height(Style.MEDIUM))
			check(lines <= (1 if row[0] == "ship" else 2), "%s, %s: %d Zeilen" % [k, row[0], lines])
	check(W.text_width(q.time_left(), Style.MEDIUM) <= wide, "Zeit zu lang: " + q.time_left())
	var end := 20.0
	for s in q.path(): end += W.text_width(s[0], Style.SMALL) + 62.0
	check(end - 24.0 <= main.draft.size.x - 20.0, "Der Weg ist zu lang: %d" % end)
