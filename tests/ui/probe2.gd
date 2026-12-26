extends "res://tests/ui/probe.gd"

func menue(p: int, wort: String) -> void:
	var g := 0
	while main.menu.items[main.menu.cursor][0] != wort and g < 12: g += 1; await press(p, "down")
	check(main.menu.items[main.menu.cursor][0] == wort, "Kein Menüpunkt %s: %s" % [wort, main.menu.items]); await press(p, "ok"); await frames(12)

func test() -> void:
	C.pad = 0; C.setup()
	# fertige Runde auf Platz 1, dann aus der Besprechung einer neuen laden
	await menue(0, "Neues Spiel"); main.camp.decide(); main.camp.week = 12; main.camp.agree(0); main.camp.agree(1); main.draft.close(); await frames(5)
	for p in 2: main.camp.set_ready(p, true)
	await frames(10); say("Woche 12 aus"); await frames(60)
	await press(1, "menu"); await frames(12); say("Pause im Bericht"); await menue(1, "Speichern"); await press(1, "ok"); await frames(12); await menue(1, "Zurück"); await menue(1, "Weiterspielen"); say("zurück im Bericht")
	await frames(60); await press(1, "ok"); await frames(100); say("Bilanz"); await press(1, "ok"); await frames(20); say("Titel")
	await menue(0, "Neues Spiel"); await menue(0, "Ja, neu anfangen"); say("neue Runde"); await press(0, "menu"); await frames(12); await menue(0, "Spielstand laden"); await menue(0, "Platz 1"); await frames(100)
	say("geladen aus der Besprechung: over %s, Besprechung sichtbar %s" % [main.camp.over, main.draft.visible]); await shot("a_verdeckt"); check(not main.draft.visible, "Die Besprechung verdeckt die Bilanz")
	await press(0, "ok"); await frames(20); say("weiter")
	# Übungsflug läuft, wenn die Woche endet
	await menue(0, "Neues Spiel"); await menue(0, "Ja, neu anfangen"); main.camp.decide(); await besprechung(0); main.camp.set_ready(0, true); await press(0, "start"); await frames(5); say("Übung %s" % main.views[0].simulation); await press(0, "ok"); await frames(60)
	main.camp.set_ready(1, true); await frames(10); say("Bericht trotz Übung"); await frames(60); await press(0, "ok"); await frames(20); await besprechung(0); say("neue Woche, Ansicht %s, aktiv %s, simuliert %s" % [main.views[0].mode, main.views[0].active, main.views[0].simulation])
	await hold(0, "abort", 90); await until(func(): return main.views[0].mode == "ergebnis", 200); await frames(20); await press(0, "ok"); say("danach %s, Starts %s" % [main.views[0].mode, main.camp.used])
	# Schließen im Flug
	await press(0, "start"); await frames(5); await press(0, "ok"); await frames(30); say("fliegt %s, Starts %s Tag %d" % [main.views[0].mode, main.camp.used, main.camp.day()]); await neustart(); say("nach Neustart %s Starts %s Tag %d" % [main.views[0].mode, main.camp.used, main.camp.day()])
	# Schließen in der letzten Abrechnung
	main.camp.used = [3, 2] as Array[int]; await press(1, "start"); await frames(3); say("p2 %s tab %d" % [main.views[1].mode, main.views[1].hangar.tab]); await press(1, "ok"); await frames(3); say("p2 %s" % main.views[1].mode); await hold(1, "abort", 90); await until(func(): return main.views[1].mode == "ergebnis", 200)
	say("Abrechnung Starts %s" % [main.camp.used]); await neustart(); await frames(60); say("nach Neustart in der letzten Abrechnung")
