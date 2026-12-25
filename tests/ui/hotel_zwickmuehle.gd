extends "res://tests/ui/helfer.gd"
## Der berühmte Gast: einig, uneinig, mitten in der Frage gespeichert, mit Tastatur, Controller, Ersatztasten und Maus. Die Zahlen auf den
## Karten kommen aus hotel.gd und stimmen mit den Wochen danach überein. Dazu die Aufträge der Hotelgäste auf Tafel und Brett.
## lauf: takt bild
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const Guests = preload("res://scripts/projects/hotel_guests.gd")
const HOUSE := [["wohnen", 2, 1], ["wohnen", 4, 1], ["bar", 5, 1]]

func hotel(): return main.camp.team.projects["hotel"]
func asked(): return main.draft.kickoff.current()

## Eine Besprechung, in der nur noch der Star offen ist. boss leitet.
func asking(boss: int, week := 8, list: Array = HOUSE, kind := "menschen") -> void:
	fresh(); var c = main.camp; c.decide(); c.find("s_orbit")["done"] = 1; c.week = week; c.time = (week - 1) * 7 * c.DAY; c.team.money = 3000
	c.team.station.finished = [["forschung", 1], ["industrie", 3]].slice(0, 2 - boss)      # die Leitung wechselt mit jedem fertigen Projekt
	var h = hotel(); h.picked = true; h.start(c, kind, boss)
	for l in list: var uid: String = h.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen %s" % [l]); h.find(uid)["state"] = "gebaut"
	h.check_dilemma(c); check(h.dilemma_state == "wartet", "Zur Hälfte fragt kein Star")
	c._next_stage(); main._start(); await frames(20)
	check(c.plan["stage"] == "zwickmuehle_hotel" and c.lead() == boss and asked().get_script().resource_path.ends_with("choices/hotel_guest.gd"), "Der Star fragt nicht: %s, Leitung %d" % [c.plan, c.lead()])

## Alles steht in seiner Karte: Titel, Texte über den Zahlen, Zahlen in ihren Spalten.
func readable(how: String) -> void:
	for i in 2:
		var id: String = asked().options()[i]; var r: Rect2 = main.draft.hits[i][0]; var c: Dictionary = asked().card(id); var wide := r.size.x - 40.0; var f: Array = asked().figures(id)
		check(Rect2(0, 0, main.draft.size.x, main.draft.size.y - 86.0).encloses(r), "Karte %s liegt außerhalb, %s: %s" % [id, how, r]); check(W.text_width(c["title"], 24) <= wide, "Titel zu lang: " + c["title"])
		var line := ThemeDB.fallback_font.get_height(Style.SMALL); var y: float = 48.0 + asked().TALL + 10.0 + W.para_lines(c["desc"], wide) * line + 8.0
		for k in ["gain", "cost"]: check(W.para_lines(c[k], wide - 22.0) <= 2, "Zu lang: " + c[k]); y += W.para_lines(c[k], wide - 22.0) * line + 6.0
		check(y <= r.size.y - 92.0, "Texte laufen in die Zahlen, %s, %s: %d von %d" % [id, how, y, r.size.y - 92.0])
		for e in f: check(W.text_width(e[0], Style.SMALL) <= wide / f.size() - 6.0 and W.text_width(e[1], Style.MEDIUM) <= wide / f.size() - 6.0, "Spalte zu schmal: %s" % [e])

## Die Rechnung gegen das Spiel: Die Wochen laufen ab, das Hotel bleibt, wie es ist.
func sums(week: int) -> void:
	for id in ["ganz", "stamm"]:
		await asking(0, week); var c = main.camp; var b: Dictionary = asked().bill(id); var money: int = c.team.money
		c.vote(0, id); c.vote(1, id); check(hotel().dilemma_state == id and c.team.money - money == b["sofort"], "%s zahlt %d sofort, angesagt %d" % [id, c.team.money - money, b["sofort"]])
		var got: int = b["sofort"]
		while not c.over:
			c.decide(); var report: Dictionary = c.next_week(); for s in report["shares"]: if s["name"] == hotel().name: for l in s["lines"]: got += l[1]
		check(got == b["summe"], "Woche %d, %s bringt %d, angesagt %d" % [week, id, got, b["summe"]])

func test() -> void:
	Parts.playable["hotel"] = true; var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		# einig
		for answer in ["ganz", "stamm"]:
			await asking(0); readable(how); var money: int = main.camp.team.money; var due: int = hotel().rent(main.camp)
			if pad == 0 and answer == "ganz": await frames(20); await shot("star_1")
			if pad == -1 and answer == "ganz": await shot("star_2_ersatztasten")
			for p in 2:
				if answer == "stamm": await press(p, "right")
				await press(p, "ok"); if p == 0: check(hotel().dilemma_state == "wartet" and main.camp.plan["votes"] == [answer, ""], "Eine Stimme reicht schon, " + how)
			check(hotel().dilemma_state == answer and main.camp.team.money - money == (due if answer == "ganz" else 0) and hotel().closed == (hotel().RENT_WEEKS if answer == "ganz" else 0) and main.camp.plan["stage"] == "planung", "Einig für %s, %s: %s" % [answer, how, hotel().dilemma_state])
			check(main.camp.taken().is_empty(), "Der letzte Druck wirkt noch auf die Aufträge, " + how)
		# uneinig: Es gilt, wer leitet. Mitten in der Frage gespeichert, die Stimme bleibt
		for boss in 2:
			await asking(boss); await press(1 - boss, "ok"); main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20)
			check(main.camp.plan["stage"] == "zwickmuehle_hotel" and main.camp.plan["votes"][1 - boss] == "ganz" and hotel().dilemma_state == "wartet" and main.state == "auswahl" and asked().project == hotel(), "Nach dem Laden: %s" % main.camp.plan)
			await press(boss, "right"); await press(boss, "ok"); check(hotel().dilemma_state == "stamm" and hotel().closed == 0, "Leitung %d entscheidet nicht, %s: %s" % [boss, how, hotel().dilemma_state])
		# Die Antwort bleibt im Spielstand
		await asking(1); for p in 2: await press(p, "ok")
		main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); check(hotel().dilemma_state == "ganz" and hotel().closed == hotel().RENT_WEEKS, "Antwort nach dem Laden weg, " + how)
	C.pad = had; C.setup()
	await asking(1); await click(main.draft, main.draft.hits[1][0].get_center()); check(main.camp.plan["votes"] == ["stamm", ""], "Maus wählt nicht"); await shot("star_3_stimme")
	for week in [8, 11, 12]: await sums(week)
	# Große und kleine Zahlen, letzte Wochen, volles Haus
	for s in [["letzte_woche", 12, HOUSE, "menschen"], ["zwei_wochen", 11, HOUSE, "menschen"], ["ohne_zimmer", 6, [["bar", 4, 1], ["bar", 5, 1], ["technik", 2, 1]], "forschung"],
			["gross", 5, [["wohnen", 2, 1], ["wohnen", 1, 1], ["bar", 0, 1], ["kueche", 0, 0], ["anleger", 4, 1], ["wohnen", 1, 2], ["wohnen", 2, 2], ["tanzsaal", 3, 0]], "industrie"]]:
		await asking(0, s[1], s[2], s[3]); readable(s[0]); await frames(20); await shot("star_4_" + s[0])
	await board()
	Parts.playable["hotel"] = false

## Die Aufträge der Gäste auf dem vollsten Brett: Jeder Name steht ganz da, auch mit Nadel und doppeltem Lohn.
func board() -> void:
	await asking(0, 11); var c = main.camp; c.vote(0, "stamm"); c.vote(1, "stamm"); c.week = 12; c.events.clear(); c.team.levels["sponsoren"] = 4
	var all: Array = Guests.GUESTS.map(func(g: Array) -> Dictionary: return Guests.guest_flight(c, g[0])) + [Guests.health_flight(c, 5.0), Guests.cruise(c, 5.0)]
	for turn in 2:
		c.plan["stage"] = "planung"; c.contracts = c.contracts.filter(func(k: Dictionary) -> bool: return k["expires"] == 0); var mine := all.slice(turn * 2, turn * 2 + 3)
		for i in mine.size(): c.contracts.append(c._open(mine[i].merged({"id": "p12_%d" % i, "expires": 12, "req": []})))
		for i in 3: c.contracts.append(c._make_weekly(RandomNumberGenerator.new(), "high", [], i))
		main.draft.open(); await frames(12); await shot("gaeste_tafel_%d" % turn)
		for i in mine.size(): check(c.toggle(0, "p12_%d" % i), "Annehmen")
		c.agree(0); c.agree(1); main.draft.close(); await frames(6)
		for v in main.views: v.hangar.set_tab(2); v.prog.pins = ["p12_0", "p12_1", "p12_2"]
		await frames(6); await shot("gaeste_brett_%d" % turn)
		var names: Dictionary = main.views[0].hangar.tabs["board"].names
		for k in mine: check(names.has(k["name"]) and names[k["name"]][1] <= names[k["name"]][2], "Name passt nicht aufs Brett: %s %s" % [k["name"], names.get(k["name"], [])])
