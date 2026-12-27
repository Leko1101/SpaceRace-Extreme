extends "res://tests/ui/helfer.gd"
## Der Asteroid: einig, uneinig, mitten in der Frage gespeichert, mit Tastatur, Controller, Ersatztasten und Maus. Die Zahlen auf den
## Karten kommen aus shipyard.gd und stimmen mit dem überein, was danach geschieht.
## lauf: takt bild
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const STAGE := "zwickmuehle_shipyard"
const WORKS := [["solar", 0, 3], ["kran", 0, 1], ["schmelze", 1, 1]]
const LAB := [["solar", 0, 3], ["pruefstand", 1, 3], ["labor", 0, 1]]

func yard(): return main.camp.team.projects["shipyard"]
func asked(): return main.draft.kickoff.current()

## Eine Besprechung, in der nur noch der Asteroid offen ist. boss leitet.
func asking(boss: int, week := 8, list: Array = WORKS, kind := "industrie") -> void:
	fresh(); var c = main.camp; c.decide(); c.find("s_orbit")["done"] = 1; c.week = week; c.time = (week - 1) * 7 * c.DAY; c.team.money = 3000
	c.team.station.finished = [["forschung", 1], ["industrie", 3]].slice(0, 2 - boss)      # die Leitung wechselt mit jedem fertigen Projekt
	var y = yard(); y.picked = true; y.start(c, kind, boss)
	for l in list: var uid: String = y.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen %s" % [l]); y.find(uid)["state"] = "gebaut"
	y.check_dilemma(c); check(y.dilemma_state == "wartet", "Zur Hälfte kommt kein Asteroid")
	c._next_stage(); main._start(); await frames(20)
	check(c.plan["stage"] == STAGE and c.lead() == boss and asked().get_script().resource_path.ends_with("choices/shipyard_dilemma.gd"), "Der Asteroid fragt nicht: %s, Leitung %d" % [c.plan, c.lead()])

## Alles steht in seiner Karte: Titel, Texte über den Zahlen, Zahlen in ihren Spalten.
func readable(how: String) -> void:
	for i in 2:
		var id: String = asked().options()[i]; var r: Rect2 = main.draft.hits[i][0]; var c: Dictionary = asked().card(id); var wide := r.size.x - 40.0; var f: Array = asked().figures(id)
		check(Rect2(0, 0, main.draft.size.x, main.draft.size.y - 86.0).encloses(r), "Karte %s liegt außerhalb, %s: %s" % [id, how, r]); check(W.text_width(c["title"], 24) <= wide, "Titel zu lang: " + c["title"])
		var line := ThemeDB.fallback_font.get_height(Style.SMALL); var y: float = 48.0 + asked().TALL + 10.0 + W.para_lines(c["desc"], wide) * line + 8.0
		for k in ["gain", "cost"]: check(W.para_lines(c[k], wide - 22.0) <= 2, "Zu lang: " + c[k]); y += W.para_lines(c[k], wide - 22.0) * line + 6.0
		check(y <= r.size.y - 40.0 - asked().FIGURES, "Texte laufen in die Zahlen, %s, %s: %d von %d" % [id, how, y, r.size.y - 40.0 - asked().FIGURES])
		for e in f: check(W.text_width(e[0], Style.SMALL) <= wide / f.size() - 6.0 and W.text_width(e[1], Style.MEDIUM) <= wide / f.size() - 6.0, "Spalte zu schmal: %s" % [e])
	check(W.text_width(asked().note(), Style.SMALL) <= main.draft.size.x - 40.0 and W.text_width(asked().title(), 22) <= main.draft.size.x - 40.0, "Zeile zu lang, " + how)

## Was die Antwort wirklich bewirkt, gegen die Zahlen auf der Karte.
func effect(id: String, money: int, hires: int, how: String) -> void:
	var c = main.camp; var y = yard(); var rare: Array = y.asteroids(c).filter(func(a: Dictionary) -> bool: return a["size"] == "selten")
	check(y.dilemma_state == id and c.plan["stage"] == "planung", "%s, %s: %s %s" % [id, how, y.dilemma_state, c.plan["stage"]])
	check(c.team.money - money == (y.THANKS if id == "schieben" else 0) and c.team.crew.hires - hires == int(id == "schieben") and rare.size() == int(id == "fangen"), "%s wirkt nicht, %s" % [id, how])

func test() -> void:
	Parts.playable["shipyard"] = true; var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		# einig
		for answer in ["fangen", "schieben"]:
			await asking(0); readable(how); var money: int = main.camp.team.money; var hires: int = main.camp.team.crew.hires
			if answer == "fangen": await frames(20); await shot("asteroid_1" if pad == 0 else "asteroid_2_ersatztasten")
			for p in 2:
				if answer == "schieben": await press(p, "right")
				await press(p, "ok"); if p == 0: check(yard().dilemma_state == "wartet" and main.camp.plan["votes"] == [answer, ""], "Eine Stimme reicht schon, " + how)
			effect(answer, money, hires, how); check(main.camp.taken().is_empty(), "Der letzte Druck wirkt noch auf die Aufträge, " + how)
		# uneinig: Es gilt, wer leitet. Mitten in der Frage gespeichert, die Stimme bleibt
		for boss in 2:
			await asking(boss); await press(1 - boss, "ok"); main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20)
			check(main.camp.plan["stage"] == STAGE and main.camp.plan["votes"][1 - boss] == "fangen" and yard().dilemma_state == "wartet" and main.state == "auswahl" and asked().project == yard(), "Nach dem Laden: %s" % main.camp.plan)
			await press(boss, "right"); await press(boss, "ok"); effect("schieben", 3000, 0, "Leitung %d, %s" % [boss, how])
		# Die Antwort und der Asteroid bleiben im Spielstand
		await asking(1); for p in 2: await press(p, "ok")
		main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); effect("fangen", 3000, 0, "nach dem Laden, " + how)
	C.pad = had; C.setup()
	await asking(1); await click(main.draft, main.draft.hits[1][0].get_center()); check(main.camp.plan["votes"] == ["schieben", ""], "Maus wählt nicht"); await shot("asteroid_3_stimme")
	await promises()
	Parts.playable["shipyard"] = yard().PLAYABLE

## Was auf den Karten steht, kommt auch: das Geld an der Werft, das Erz, der Neue am Montag. Und wo nichts mehr kommt, steht es da.
func promises() -> void:
	await asking(0); var c = main.camp; var y = yard(); var f: Array = asked().figures("fangen"); for p in 2: c.vote(p, "fangen")
	var rare: Dictionary = y.asteroids(c).filter(func(a: Dictionary) -> bool: return a["size"] == "selten")[0]; y.bring_in(c, 0, rare["id"])
	check(f[0][1] == "+%d €" % (c.team.money - 3000) and f[1][1] == "%d Ladungen" % y.ore_left(), "Gefangen: %s, Konto %d, Erz %d" % [f, c.team.money, y.ore_left()])
	await asking(0); c = main.camp; check(asked().figures("schieben")[2][1] == "+1 am Montag" and "jemand Neues" in asked().card("schieben")["gain"], "Neue Person fehlt"); for p in 2: c.vote(p, "schieben")
	c.agree(0); c.agree(1); c.next_week(); check(c.plan["stage"] == "leute", "Am Montag kommt niemand: %s" % c.plan["stage"])
	await asking(0, 8, LAB, "forschung"); check("keine Schmelze" in asked().note(), "Ohne Schmelze: " + asked().note()); readable("ohne Schmelze")
	for id in main.camp.team.crew.PEOPLE: main.camp.team.crew.join(id)
	check(asked().figures("schieben")[2][1] == "schon alle da" and asked().card("schieben")["gain"] == "600 € sofort", "Alle da: %s" % [asked().figures("schieben")]); readable("alle da"); await frames(200); await shot("asteroid_4_alle_da")
	await asking(0, 12); check(asked().figures("schieben")[2][1] == "keine Zeit mehr" and asked().card("schieben")["gain"] == "600 € sofort", "Letzte Woche: %s" % [asked().figures("schieben")]); main.camp.team.money = 123456; readable("letzte Woche"); await frames(100); await shot("asteroid_5_letzte_woche")
