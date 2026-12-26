extends "res://tests/ui/helfer.gd"
## Wer mit dem Sternenschiff fliegt: ein bis acht Leute, kein Platz, zu wenig und zu viel Platz, einig, uneinig mit beiden Leitungen,
## niemand an Bord, mitten in der Frage gespeichert, mit Tastatur, Controller, Ersatztasten und Maus. Alle Texte passen auf ihre Karte.
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const Crew = preload("res://scripts/crew.gd")
const Farewell = preload("res://scripts/choices/farewell.gd")

func ship(): return main.camp.team.projects["starship"]
func asked(): return main.draft.kickoff.current()
func crew() -> Array: return main.camp.team.crew.members

## Montag der letzten Woche, nur der Abschied ist offen. boss leitet, cabins ist die Zahl der Kabinen neben der Brücke, -1 heißt: kein Platz.
func asking(boss: int, who: Array, cabins := 0, kind := "menschen") -> void:
	fresh(); var c = main.camp; c.decide(); var z = ship()
	c.team.crew.members.clear(); for id in who: c.team.crew.join(id)
	z.start(c, kind, 0); c.week = c.WEEKS; c.time = (c.week - 1) * 7 * c.DAY
	for i in cabins: var uid: String = z.add("wohnen", Vector2i([2, 4, 3][i], [2, 2, 1][i])); check(uid != "", "Kabine %d lässt sich nicht setzen" % i); z.find(uid)["state"] = "gebaut"
	if cabins == 3: z.find(z.add("solar", Vector2i(3, 3)))["state"] = "gebaut"      # Strom für die dritte
	if cabins < 0: z.modules.clear()
	c.team.station.finished = [["forschung", 1], ["industrie", 3]].slice(0, 2 - boss)
	c._next_stage(); main._start(); await frames(20)
	check(c.plan["stage"] == "abschied" and c.lead() == boss and main.state == "auswahl" and asked() is Farewell, "Der Abschied fragt nicht: %s, Leitung %d" % [c.plan, c.lead()])

## Bringt den Zeiger von p mit echten Tasten auf Karte i, der Knopf ist die Karte nach der letzten.
func go(p: int, i: int) -> void:
	var cols: int = asked().columns()
	for tries in 12:
		var at: int = main.draft.cursors[p]
		if at == i: return
		if at == crew().size(): await press(p, "up")
		elif i == crew().size() or i / cols > at / cols: await press(p, "down")
		elif i / cols < at / cols: await press(p, "up")
		else: await press(p, "right" if i > at else "left")
	check(false, "Spieler %d kommt nicht auf Karte %d" % [p + 1, i])

func hit(p: int, i: int) -> void:
	await go(p, i); await press(p, "ok")

## Karten im Bild und ohne Überschneidung, jeder Text in seiner Karte.
func readable(how: String) -> void:
	await frames(2); var f = asked(); var n := crew().size(); var hits: Array = main.draft.hits
	check(hits.size() == n + 1, "%s: %d Flächen für %d Leute" % [how, hits.size(), n])
	for i in hits.size():
		check(Rect2(0, 190, main.draft.size.x, main.draft.size.y - 190.0 - 60.0).encloses(hits[i][0]), "%s: Fläche %d liegt außerhalb: %s" % [how, i, hits[i][0]])
		for k in i: check(not hits[i][0].intersects(hits[k][0]), "%s: Flächen %d und %d überschneiden sich" % [how, k, i])
	for i in n:
		var r: Rect2 = hits[i][0]; var id: String = crew()[i]; var lines := W.para_lines("„%s“" % f.SAYS[id], r.size.x - 32.0)
		check(lines <= 3 and 80.0 + lines * ThemeDB.fallback_font.get_height(Style.SMALL) <= r.size.y - f.STRIP - 4.0, "%s: Satz von %s passt nicht, %d Zeilen in %s" % [how, id, lines, r.size])
		check(86.0 + maxf(W.text_width(Crew.PEOPLE[id]["name"], Style.MEDIUM), W.text_width(Crew.PEOPLE[id]["role"], Style.SMALL)) <= r.size.x - 8.0, "Name zu lang: " + id)
		check(W.text_width("bleibt hier", Style.MEDIUM) + W.text_width("möchte es anders", Style.SMALL) + 60.0 <= r.size.x - 8.0, "%s: Unten ist es zu eng" % how)
	note_fits(how)
	check(W.text_width(f.title(), 22) <= 1240.0, "Titel zu lang: " + f.title())
	for p in 2:
		var l: Dictionary = C.labels(p); check(W.key_width(l["move"]) + W.key_width(l["ok"]) + W.text_width("wählen" + f.deed(p), Style.SMALL) + 28.0 <= 620.0, "Tastenhilfe zu breit, " + how)

func note_fits(how: String) -> void:
	for s in [asked().note, asked().hint()]: check(W.text_width(s, Style.SMALL) <= 1240.0 - 510.0, "%s: Meldung zu lang: %s" % [how, s])

func reload() -> void:
	main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20)

func test() -> void:
	var before: Dictionary = Parts.playable.duplicate(); var had: int = C.pad
	for k in Parts.playable: Parts.playable[k] = k in ["station", "starship"]      # sonst fragt danach gleich das nächste Projekt
	check(Farewell.SAYS.keys() == Crew.PEOPLE.keys(), "Nicht jeder sagt etwas")
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		await together(how)
		for boss in 2: await quarrel(boss, how)
	C.pad = had; C.setup()
	await sizes()
	await edges()
	await mouse()
	Parts.playable = before

## Einig: Beide setzen Leute ins Schiff, jede Änderung hebt die Zustimmung auf, das Ergebnis bleibt nach dem Laden.
func together(how: String) -> void:
	await asking(0, ["juno", "rosa", "kaya", "theo"], 0); var z = ship(); var money: int = main.camp.team.money
	check(z.seats() == 2, "Brücke allein: %d Plätze" % z.seats()); await readable(how)
	await hit(0, 1); check(z.aboard == ["rosa"] and main.draft.cursors == ([1, 0] as Array[int]), "Tastatur setzt Rosa nicht ins Schiff, %s: %s" % [how, z.aboard])
	await hit(1, 3); check(z.aboard == ["rosa", "theo"], "Spieler 2 setzt Theo nicht ins Schiff, %s: %s" % [how, z.aboard])
	await hit(0, 2); check(z.aboard == ["rosa", "theo"] and "kein Platz" in asked().note, "Drei Leute auf zwei Plätzen, %s: %s" % [how, z.aboard]); note_fits(how)
	await hit(0, 4); check(main.camp.plan["votes"] == ["los", ""] and not z.farewell, "Einer allein entscheidet, " + how)
	await hit(1, 3); check(z.aboard == ["rosa"] and main.camp.plan["votes"] == ["", ""], "Änderung hebt die Zustimmung nicht auf, %s: %s" % [how, main.camp.plan])
	await hit(0, 4); await hit(0, 4); check(main.camp.plan["votes"] == ["", ""], "Zustimmung lässt sich nicht zurücknehmen, " + how)
	await hit(1, 4); await hit(0, 4)
	check(z.farewell and z.aboard == ["rosa"] and main.camp.plan["stage"] == "planung" and not main.camp.plan.has("wishes"), "Einig endet nicht, %s: %s" % [how, main.camp.plan])
	check(main.camp.taken().is_empty() and main.draft.cursors == ([0, 0] as Array[int]) and main.camp.team.money == money, "Der letzte Druck wirkt noch auf die Aufträge, " + how)
	await reload(); check(ship().farewell and ship().aboard == ["rosa"] and main.camp.plan["stage"] == "planung", "Nach dem Laden anders, %s: %s" % [how, ship().aboard])

## Uneinig: Die Leitung hat das letzte Wort, der Wunsch des anderen bleibt sichtbar und im Spielstand.
func quarrel(boss: int, how: String) -> void:
	var other := 1 - boss; how += ", Leitung %d" % (boss + 1)
	await asking(boss, ["juno", "emeka", "bo", "sanna", "ines"], 1); check(ship().seats() == 4, "Eine Kabine: %d Plätze" % ship().seats())
	await hit(boss, 0); await hit(other, 0); check(ship().aboard == ["juno"] and asked().against(other, "juno") and "leitet" in asked().note, "Der andere überstimmt die Leitung, %s: %s" % [how, ship().aboard]); note_fits(how)
	await hit(other, 4); check(ship().aboard == ["juno", "ines"], "Ohne Wort der Leitung gilt der andere nicht, " + how)
	await hit(boss, 4); check(ship().aboard == ["juno"] and asked().against(other, "ines"), "Die Leitung überstimmt nicht, %s: %s" % [how, ship().aboard]); note_fits(how)
	await hit(other, 5); await frames(2); if boss == 1: await shot("abschied_uneinig_%s" % ("pad" if C.has_pad() else "tasten"))
	await reload(); var f = asked()
	check(main.camp.plan["stage"] == "abschied" and main.state == "auswahl" and ship().aboard == ["juno"] and not ship().farewell and f.against(other, "juno") and f.against(other, "ines") and not f.against(boss, "juno"), "Mitten in der Frage geladen, %s: %s" % [how, main.camp.plan])
	check(main.camp.plan["votes"][other] == "los" and main.camp.plan["votes"][boss] == "", "Zustimmung nach dem Laden, %s: %s" % [how, main.camp.plan["votes"]])
	await hit(other, 0); check(ship().aboard == ["juno"] and not f.against(other, "juno"), "Wunsch lässt sich nicht zurücknehmen, " + how)
	await hit(boss, 5); check(ship().farewell and ship().aboard == ["juno"] and main.camp.plan["stage"] == "planung", "Uneinig endet nicht, %s: %s" % [how, main.camp.plan])

## Eine bis acht Personen: Jede Karte ist mit Tasten erreichbar, alles passt.
func sizes() -> void:
	for n in range(1, 9):
		await asking(0, Crew.PEOPLE.keys().slice(0, n), 3); await readable("%d Leute" % n)
		check(ship().seats() >= 8, "Drei Kabinen: %d Plätze" % ship().seats())
		for i in n: await hit(i % 2, i)
		check(ship().aboard == crew(), "%d Leute: an Bord sind %s" % [n, ship().aboard]); await readable("%d Leute an Bord" % n)
		await frames(6); await shot("abschied_%d_leute" % n)
		await hit(0, n); await hit(1, n); check(ship().farewell and ship().aboard.size() == n, "%d Leute fliegen nicht mit" % n)
	await asking(0, Crew.PEOPLE.keys().slice(4) + Crew.PEOPLE.keys().slice(0, 4), 3); await readable("Reihen getauscht")
	# Der Zeiger kommt vom Knopf dahin zurück, wo er war, und geht über den Rand
	await go(1, 6); await press(1, "down"); check(main.draft.cursors[1] == 8, "Unter der letzten Reihe liegt kein Knopf"); await press(1, "right"); check(main.draft.cursors[1] == 8, "Der Knopf wandert"); await press(1, "up"); check(main.draft.cursors[1] == 6, "Zurück vom Knopf: %d" % main.draft.cursors[1])
	await press(1, "right"); await press(1, "right"); check(main.draft.cursors[1] == 4, "Am Ende der Reihe: %d" % main.draft.cursors[1])

## Niemand an Bord, gar kein Platz, zu viele an Bord, ein Stand ohne die Wünsche, jede Richtung.
func edges() -> void:
	await asking(1, ["kaya", "theo", "rosa", "ines"]); await hit(1, 4); await hit(0, 4)
	check(ship().farewell and ship().aboard.is_empty() and main.camp.plan["stage"] == "planung", "Niemand an Bord ist keine Antwort: %s" % main.camp.plan)
	await asking(0, ["kaya", "theo", "rosa", "ines"], -1); check(ship().seats() == 0, "Plätze ohne Schiff"); await readable("kein Platz"); await shot("abschied_kein_platz")
	await hit(0, 0); check(ship().aboard.is_empty() and "keine Plätze" in asked().note, "Jemand fliegt ohne Platz mit"); note_fits("kein Platz")
	await hit(0, 4); await hit(1, 4); check(ship().farewell, "Ohne Platz endet die Frage nicht")
	await asking(0, ["kaya", "theo", "rosa", "ines"]); ship().aboard = ["kaya", "theo", "rosa"]; await hit(0, 4)
	check(main.camp.plan["votes"] == ["", ""] and "mehr Leute" in asked().note, "Zu viele an Bord fliegen los"); note_fits("zu viele"); await shot("abschied_zu_viele")
	await hit(0, 0); await hit(0, 4); await hit(1, 4); check(ship().farewell and ship().aboard == ["theo", "rosa"], "Nach dem Aussteigen geht es nicht weiter: %s" % [ship().aboard])
	await asking(0, ["kaya", "theo"]); await hit(0, 0); main.camp.plan.erase("wishes"); await reload(); await hit(1, 0); check(ship().aboard.is_empty(), "Stand ohne Wünsche")
	for kind in ship().projects: await asking(0, ["bo", "emeka", "sanna", "juno"], 0, kind); await readable(kind)

func mouse() -> void:
	await asking(0, ["bo", "rosa", "sanna", "juno"]); await click(main.draft, main.draft.hits[2][0].get_center())
	check(ship().aboard == ["sanna"] and main.draft.cursors[0] == 2, "Maus wählt nicht: %s" % [ship().aboard])
	await click(main.draft, main.draft.hits[4][0].get_center()); check(main.camp.plan["votes"] == ["los", ""], "Maus stimmt nicht zu"); await frames(6); await shot("abschied_maus")
	await hit(1, 4); check(ship().farewell and ship().aboard == ["sanna"], "Nach der Maus endet die Frage nicht")
