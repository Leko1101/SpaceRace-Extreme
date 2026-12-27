extends "res://tests/ui/helfer.gd"
## Aus einer laufenden Runde über die Pause auf das Titelbild, in die Flugschule und zurück in dieselbe Runde. Mit Tastatur, Controller,
## Ersatztasten und Maus, aus der Werkstatt, mitten im Flug, aus Besprechung und Wochenbericht. Nichts geht verloren.
## Bilder: SHOTS=/ordner.
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")

func test() -> void:
	var had: int = C.pad; var before := Lang.now
	for who in [[0, false, 0], [1, false, 0], [1, false, -1], [0, true, 0]]:      # Person, Maus, Controller
		C.pad = who[2]; C.setup()
		await workshop(who[0], who[1], "%s, Person %d" % ["Maus" if who[1] else ("Controller" if who[2] == 0 and who[0] == 1 else "Tasten"), who[0] + 1])
	C.pad = 0; C.setup()
	await flight(); await elsewhere(); await failed()
	for lang: String in Lang.LANGS: Lang.choose(lang); await fits(lang)
	Lang.choose(before); C.pad = had; C.setup()

func row(what: String) -> int: return main.menu.items.find_custom(func(i: Array) -> bool: return i[0] == what)

func choose(what: String, p: int, mouse := false) -> void:
	await frames(15); var at := row(what); check(at >= 0, "Kein Punkt „%s“ auf %s" % [what, main.menu.page])
	if at < 0: return
	if mouse: await click(main.menu, main.menu._row_rect(at).get_center())
	else:
		while main.menu.cursor != at: await press(p, "down")
		await press(p, "ok")
	await frames(10)

func to_title(p: int, mouse := false) -> void:
	await press(p, "menu"); await frames(10); check(main.state == "pause", "Keine Pause: %s" % main.state)
	await choose("Zum Titelbild", p, mouse)
	check(main.state == "titel" and main.menu.page == "titel" and main.menu.items[main.menu.cursor][0] == "Weiterspielen", "Nicht auf dem Titelbild: %s, %s" % [main.state, main.menu.page])

func state_of(c) -> String: return JSON.stringify(JSON.parse_string(JSON.stringify(c.to_dict())))

func school(p: int, mouse := false) -> void:
	await choose("Flugschule", p, mouse); check(main.school and main.state == "spiel", "Die Flugschule öffnet nicht")
	await press(p, "menu"); await choose("Flugschule beenden", p, mouse); check(main.state == "titel" and not main.school, "Aus der Schule geht es nicht zurück")

## Hin, in die Schule, zurück und weiter. Dann noch einmal ohne Schule.
func workshop(p: int, mouse: bool, name: String) -> void:
	main.menu.open(""); fresh(); await begin(); main.camp.team.money = 777; main.camp.used[0] = 1; await frames(4); main.play_time = 600.0; var was := state_of(main.camp); var c = main.camp
	await to_title(p, mouse); check(state_of(main.camp) == was and JSON.stringify(main._read(main.SAVE_PATH)["campaign"]) == was, name + ": Nicht gespeichert")
	await school(p, mouse); check(state_of(main.camp) == was, name + ": Die Schule verändert die Runde")
	await choose("Weiterspielen", p, mouse); check(main.state == "spiel" and state_of(main.camp) == was and main.views[0].active and int(main.play_time) == 600, name + ": Nach der Schule geht die Runde nicht weiter")
	c = main.camp; await to_title(p, mouse); await choose("Weiterspielen", p, mouse); check(main.state == "spiel" and main.camp == c and main.views.all(func(v): return v.active and v.can_process()), name + ": Ohne Schule geht die Runde nicht weiter")

## Mitten im Flug: Auf dem Titelbild steht er still, danach geht er weiter. Die Schule bricht ihn ab, wie es dort steht, und der Start ist wieder da.
func flight() -> void:
	fresh(); await begin(); var v = main.views[0]; v.launch(); await frames(10); await press(0, "ok"); await frames(30); var s = v.ship
	await to_title(1); var t: float = s.t; await frames(30); check(v.ship == s and s.t == t, "Der Flug läuft hinter dem Titelbild weiter"); check(main.menu.items[row("Flugschule")][2] == "bricht euren laufenden Flug ab" and main.menu.items[0][2] == "mitten im Flug", "Das Titelbild warnt nicht")
	await shot("titelbild_im_flug"); await choose("Weiterspielen", 0); await frames(20); check(v.ship == s and v.mode == "flug" and s.t > t, "Der Flug geht nicht weiter")
	await to_title(0); await choose("Neues Spiel", 0); check(main.menu.page == "neu" and main.menu.loss.any(func(l): return l[1] == "Laufender Flug"), "Neues Spiel nennt den Flug nicht"); await choose("Abbrechen", 0); check(main.menu.page == "titel" and v.ship == s, "Abbrechen führt nicht zurück")
	await school(0); await choose("Weiterspielen", 0); check(main.views[0].mode == "hangar" and main.camp.starts_left(0) == 3, "Nach der Schule fehlt der Start: %s" % [main.camp.used])
	# Wer auf dem Titelbild etwas anderes lädt oder neu anfängt, bekommt nicht die alte Runde
	await to_title(0); main.start_new(); await frames(10); check(main.state == "auswahl" and main.camp.week == 1 and not main.parked, "Neues Spiel: %s" % main.state)

## Besprechung und Wochenbericht: Es geht genau dort weiter.
func elsewhere() -> void:
	fresh(); main.state = "titel"; main._start(); await frames(15); await to_title(0); await choose("Weiterspielen", 1); check(main.state == "auswahl" and main.draft.visible, "Besprechung: %s" % main.state)
	fresh(); await begin(); for p in 2: main.camp.set_ready(p, true)
	await frames(20); check(main.state == "bericht", "Kein Bericht"); await to_title(1); await choose("Weiterspielen", 0); check(main.state == "bericht", "Bericht: %s" % main.state); main._start()

## Lässt sich nicht speichern, bleibt die Pause offen und sagt es.
func failed() -> void:
	fresh(); await begin(); await press(0, "menu"); await frames(10)
	DirAccess.remove_absolute(main.SAVE_PATH); DirAccess.make_dir_absolute(main.SAVE_PATH)
	await choose("Zum Titelbild", 0); check(main.state == "pause" and main.menu.message == "Speichern hat nicht geklappt!", "Trotz Fehler auf dem Titelbild: %s" % main.state)
	DirAccess.remove_absolute(main.SAVE_PATH); main.save_game()

## Jeder Punkt liegt im Bild, Text und Zusatz berühren sich nicht.
func fits(lang: String) -> void:
	for what in ["pause", "titel"]:
		fresh(); await begin(); main.pause_game()
		if what == "titel": main.to_title()
		var m = main.menu; await frames(5); await shot("%s_%s" % [what, lang])
		for i in m.items.size():
			var r: Rect2 = m._row_rect(i); var it: Array = m.items[i]; var extra: String = it[2] if it.size() > 2 else ("ersetzt euren jetzigen Stand" if m.risky(i) else "")
			check(Rect2(Vector2.ZERO, m.size).encloses(r.grow(4.0)) and r.size.y >= 32.0, "%s %s: Zeile %d liegt schlecht: %s" % [lang, what, i, r])
			check(44.0 + (30.0 if m.risky(i) else 0.0) + W.text_width(it[0], 22) + 16.0 + W.text_width(extra, Style.MEDIUM) + 18.0 <= r.size.x, "%s %s: „%s“ und „%s“ stoßen zusammen" % [lang, what, it[0], extra])
