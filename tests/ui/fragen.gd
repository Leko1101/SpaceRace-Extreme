extends "res://tests/ui/helfer.gd"
## Die Fragen der Besprechung: ein erfundenes Projekt fragt, beide antworten mit Tastatur und Controller, mit Ersatztasten und Maus,
## einig und uneinig, auch nach dem Laden. Danach zeigt jede echte Frage ihre Karten.
const Projects = preload("res://scripts/projects/index.gd")
const Choices = preload("res://scripts/choices/index.gd")
const Turm = preload("res://tests/attrappen/leuchtturm.gd")
const Frage = preload("res://tests/attrappen/frage.gd")
const W = preload("res://scripts/widgets.gd")

func asked(): return main.draft.kickoff.current()

## Eine Besprechung, in der nur noch die Motten am Leuchtturm offen sind.
func moths(boss: int) -> Object:
	fresh(); main.camp.decide(); var c = main.camp
	var t = c.team.projects["leuchtturm"]; t.picked = true; t.start(c, "industrie", boss); t.dilemma_state = "wartet"
	c.team.station.finished = [["forschung", 1]].slice(0, boss)      # so viele fertige Projekte, dass boss leitet
	c._next_stage(); main._start(); await frames(30)
	check(c.plan["stage"] == "zwickmuehle_leuchtturm" and c.lead() == boss and main.state == "auswahl", "Die Motten fragen nicht: %s" % c.plan)
	return t

func test() -> void:
	Projects.register("leuchtturm", Turm)
	var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup()
		var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		# einig: gilt sofort
		var t = await moths(0); var money: int = main.camp.team.money
		await press(0, "right"); check(main.draft.cursors == ([1, 0] as Array[int]), "Die Zeiger hängen zusammen, %s: %s" % [how, main.draft.cursors]); await press(0, "left")
		await press(0, "ok"); check(main.camp.plan["votes"] == ["fangen", ""] and t.dilemma_state == "wartet", "Eine Stimme reicht schon, " + how)
		await press(0, "ok"); check(main.camp.plan["votes"] == ["", ""], "Stimme lässt sich nicht zurücknehmen, " + how); await press(0, "ok")
		await press(1, "ok"); check(t.dilemma_state == "fangen" and main.camp.plan["stage"] == "planung" and main.camp.team.money == money + 300, "Einig zählt nicht sofort, %s: %s" % [how, t.dilemma_state])
		check(main.camp.taken().is_empty() and main.draft.cursors == ([0, 0] as Array[int]), "Der letzte Druck wirkt noch auf die Aufträge, " + how)
		# uneinig: wer leitet, entscheidet
		for boss in 2:
			t = await moths(boss); await press(1 - boss, "ok"); await press(boss, "right"); await press(boss, "ok")
			check(t.dilemma_state == "zusehen", "Spieler %d leitet und verliert, %s" % [boss + 1, how])
		# mitten in der Frage gespeichert und geladen
		t = await moths(1); await press(0, "right"); await press(0, "ok")
		main.save_game(); main.load_slot(main.SAVE_PATH); await frames(30); t = main.camp.team.projects["leuchtturm"]
		check(main.camp.plan["votes"] == ["zusehen", ""] and main.camp.choices() == ["fangen", "zusehen"] and main.state == "auswahl", "Nach dem Laden: %s" % main.camp.plan)
		await press(1, "ok"); check(t.dilemma_state == "fangen", "Nach dem Laden zählt die Antwort nicht: " + t.dilemma_state)
	C.pad = had; C.setup()
	# Maus wählt für Spieler 1
	var m = await moths(0); await click(main.draft, main.draft.hits[1][0].get_center()); check(main.camp.plan["votes"] == ["zusehen", ""], "Maus wählt nicht"); await shot("f1_zwickmuehle")
	main.draft.kickoff.asked = Frage.new(); var own = main.draft.kickoff.asked; own.draft = main.draft; own.stage = main.camp.plan["stage"]; own.project = m
	await frames(3); check(asked() == own, "Eigene Datei wird ersetzt"); await shot("f2_eigene_karte")
	check(main.camp.question().get("project") == m, "Die Frage nennt ihr Projekt nicht")
	await click(main.draft, main.draft.hits[0][0].get_center()); await press(1, "ok"); check(m.dilemma_state == "fangen", "Eigene Karte antwortet nicht")
	m = await moths(1); m.asks = "signal"; main.draft.kickoff.asked = null; await frames(3)
	check(asked().get_script().resource_path.ends_with("choices/signal.gd") and main.draft.hits.size() == 2, "Die genannte Datei wird nicht benutzt: " + asked().get_script().resource_path)
	await real()
	Projects.unregister("leuchtturm")

## Jede Frage, die es im Spiel schon gibt oder geben wird: Karten im Bild, Titel und Antworten vorhanden, Überschriften passen.
func real() -> void:
	var before: Dictionary = Parts.playable.duplicate()
	for k in Projects.future: Parts.playable[k] = true
	fresh(); await look("leute", "people"); main.camp.decide(); var c = main.camp
	c.find("s_orbit")["done"] = 1; c._next_stage(); await look("projekt", "direction")
	Parts.playable["moonbase"] = true; c.team.station.finished = [["forschung", 1]]; c._next_stage(); await look("basis", "direction")
	c.plan["kind"] = "industrie"; c._next_stage(); await look("ort", "site")
	c.decide(); c.team.base.dilemma_state = "wartet"; c._next_stage(); await look("signal", "signal")
	c.decide(); c.team.base.project = {}; c.team.base.finished = [["industrie", 1]]; c._next_stage(); await look("route", "route")
	for k in Choices.FILES: check(Choices.FILES[k].new() is Choices.Choice, "Frage %s ist keine Karte" % k)
	Parts.playable = before

func look(stage: String, file: String) -> void:
	main._start(); await frames(20)
	check(main.camp.plan["stage"] == stage and asked().get_script().resource_path.get_file() == file + ".gd", "Frage %s zeigt %s" % [stage, asked().get_script().resource_path])
	var list: Array = asked().options(); check(main.draft.hits.size() == list.size() and list.size() > 0, "Frage %s hat %d Karten" % [stage, main.draft.hits.size()])
	for i in list.size():
		check(Rect2(0, 0, main.draft.size.x, main.draft.size.y - 60.0).encloses(main.draft.hits[i][0]), "Karte %s liegt außerhalb" % list[i])
		if file not in ["people", "direction"]: check(W.text_width(asked().card(list[i])["title"], 24) <= main.draft.hits[i][0].size.x - 40.0, "Titel zu lang: %s" % list[i])
	await shot("f_" + stage)
