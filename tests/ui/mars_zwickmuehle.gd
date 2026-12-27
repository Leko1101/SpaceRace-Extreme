extends "res://tests/ui/helfer.gd"
## Der Staubsturm auf dem Mars: einig, uneinig, mitten in der Frage gespeichert, mit Tastatur, Controller, Ersatztasten und Maus. Die
## Zahlen auf den Karten kommen aus mars.gd und stimmen mit dem überein, was die Stadt danach wirklich bringt.
## lauf: takt bild
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const STAGE := "zwickmuehle_mars"
const ICE_CITY := [["solar", 3, 1], ["solar", 2, 2], ["kuppel", 4, 2], ["garten", 4, 3], ["bohrer", 5, 3], ["fusionswerk", 6, 3], ["labor", 5, 2]]
const FEW := [["solar", 3, 1], ["solar", 2, 2], ["dock", 4, 2]]

func city(): return main.camp.team.projects["mars"]
func asked(): return main.draft.kickoff.current()

## Eine Besprechung, in der nur noch der Sturm offen ist. boss leitet, founded ist die Woche des Baubeginns.
func asking(boss: int, week := 8, founded := 6, list: Array = ICE_CITY) -> void:
	fresh(); var c = main.camp; c.decide(); c.find("s_orbit")["done"] = 1; c.week = week; c.time = (week - 1) * 7 * c.DAY; c.team.money = 3000
	c.team.station.finished = [["forschung", 1], ["industrie", 3]].slice(0, 2 - boss)      # die Leitung wechselt mit jedem fertigen Projekt
	var y = city(); y.picked = true; y.start(c, "industrie", boss); y.founded = founded; y.find("r0")["state"] = "gebaut"
	for l in list: var uid: String = y.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen %s" % [l]); y.find(uid)["state"] = "gebaut"
	y.check_dilemma(c); check(y.dilemma_state == "wartet", "Zur Hälfte kommt kein Sturm")
	c._next_stage(); main._start(); await frames(20)
	check(c.plan["stage"] == STAGE and c.lead() == boss and asked().get_script().resource_path.ends_with("choices/mars_dilemma.gd"), "Der Sturm fragt nicht: %s, Leitung %d" % [c.plan, c.lead()])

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

## Die Antwort gilt: zwei Wochen Sturm, und nur wer abschaltet, bekommt ein Modul geschenkt.
func effect(id: String, how: String) -> void:
	var y = city()
	check(y.dilemma_state == id and main.camp.plan["stage"] == "planung", "%s, %s: %s %s" % [id, how, y.dilemma_state, main.camp.plan["stage"]])
	check(y.storm_left == 2 and y.gifts == int(id == "ruhe") and y.storm_factor() == (2.0 if id == "voll" else 0.0), "%s wirkt nicht, %s: %d Wochen, %d geschenkt" % [id, how, y.storm_left, y.gifts])

func test() -> void:
	Parts.playable["mars"] = true; var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		for answer in ["ruhe", "voll"]:
			await asking(0); readable(how); await frames(70)
			if answer == "ruhe": await shot("sturm_1" if pad == 0 else "sturm_2_ersatztasten")
			for p in 2:
				if answer == "voll": await press(p, "right")
				await press(p, "ok"); if p == 0: check(city().dilemma_state == "wartet" and main.camp.plan["votes"] == [answer, ""], "Eine Stimme reicht schon, " + how)
			effect(answer, how); check(main.camp.taken().is_empty(), "Der letzte Druck wirkt noch auf die Aufträge, " + how)
		# uneinig: Es gilt, wer leitet. Mitten in der Frage gespeichert, die Stimme bleibt
		for boss in 2:
			await asking(boss); await press(1 - boss, "ok"); main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20)
			check(main.camp.plan["stage"] == STAGE and main.camp.plan["votes"][1 - boss] == "ruhe" and city().dilemma_state == "wartet" and main.state == "auswahl" and asked().project == city(), "Nach dem Laden: %s" % main.camp.plan)
			await press(boss, "right"); await press(boss, "ok"); effect("voll", "Leitung %d, %s" % [boss, how])
		# Die Antwort und der Sturm bleiben im Spielstand
		await asking(1); for p in 2: await press(p, "ok")
		main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); effect("ruhe", "nach dem Laden, " + how)
	C.pad = had; C.setup()
	await asking(1); await click(main.draft, main.draft.hits[1][0].get_center()); check(main.camp.plan["votes"] == ["voll", ""], "Maus wählt nicht"); await shot("sturm_3_stimme")
	await promises()
	Parts.playable["mars"] = city().PLAYABLE

## Was auf den Karten steht, kommt auch: Geld, Wissen und Fusionstreibstoff je Woche, und wo nichts mehr kommt, steht es da.
func promises() -> void:
	for id in ["ruhe", "voll"]:
		await asking(0); var c = main.camp; var y = city()
		var worker: String = c.team.crew.members[0]; c.team.crew.jobs[worker] = y.modules.filter(func(m: Dictionary) -> bool: return m["type"] == "bohrer")[0]["uid"]
		var f := {}; for e in asked().figures(id): f[e[0]] = e[1]
		readable("mit Arbeit"); if id == "voll": await frames(110); await shot("sturm_4_mit_arbeit")
		var staff: Dictionary = c.team.crew.staff(c.week); for p in 2: c.vote(p, id)
		var fuel: int = y.fusion_rate(c)
		var lines: Array = []; var made: Array = []; var science: int = y.week(c, staff, lines, made)
		var money: int = lines.filter(func(l: Array) -> bool: return l[0] == "Marsstadt").reduce(func(sum: int, l: Array) -> int: return sum + l[1], 0)
		check(f["Geld je Woche"].ends_with("→ %d €" % money) and f["Wissen je Woche"].ends_with("→ %d" % science), "%s: Karte %s, Woche %d €, %d Wissen" % [id, f, money, science])
		check((money > 0 and science > 0) == (id == "voll"), "Die Stadt bringt nichts: %s" % f)
		if id == "voll": check(f["Fusionstreibstoff"] == "%d → %d" % [fuel / 2, fuel] and fuel > 0 and f["Modul kaputt"] == "50 %", "Treibstoff %d: %s" % [fuel, f])
		else: check(f["nächstes Modul"] == "0 €" and f["Schaden"] == "keiner", "Abschalten: %s" % f)
	# Wann wieder etwas zum Mars fliegt: diese Woche, nächste, gar nicht mehr
	await asking(0); check("bis zum Ende von Woche 9." in asked().note() and "Diese Woche" in asked().note(), asked().note())
	await asking(0, 9); check("Zum Mars fliegt ihr wieder in Woche 10." in asked().note(), asked().note()); readable("Woche 9")
	await asking(0, 12, 7, FEW); check("fliegt nichts mehr" in asked().note() and asked().figures("ruhe")[0][1] == "zu spät" and asked().figures("voll")[3][1] == "zu spät", "Letzte Woche: %s %s" % [asked().note(), asked().figures("voll")]); readable("letzte Woche"); await frames(100); await shot("sturm_5_letzte_woche")
