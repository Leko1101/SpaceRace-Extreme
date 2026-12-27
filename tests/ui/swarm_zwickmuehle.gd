extends "res://tests/ui/helfer.gd"
## Der kalte Winter auf der Erde: einig, uneinig, mitten in der Frage gespeichert, mit Tastatur, Controller, Ersatztasten und Maus. Die
## Zahlen auf den Karten kommen aus swarm.gd und stimmen mit dem überein, was der Schwarm danach wirklich bringt.
## lauf: takt bild
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const STAGE := "zwickmuehle_swarm"
const HALF := [["spiegel", 3, 0], ["spiegel", 2, 0], ["erdsender", 3, 2]]
const BIG := [["spiegel", 3, 0], ["spiegel", 2, 0], ["spiegel", 4, 0], ["spiegel", 5, 0], ["spiegel", 1, 0], ["erdsender", 3, 2], ["labor", 1, 2], ["sender", 5, 2], ["wohnen", 0, 3], ["dock", 6, 3]]

func swarm(): return main.camp.team.projects["swarm"]
func asked(): return main.draft.kickoff.current()

## Eine Besprechung, in der nur noch der Winter offen ist. boss leitet.
func asking(boss: int, week := 8, list: Array = HALF) -> void:
	fresh(); var c = main.camp; c.decide(); c.find("s_orbit")["done"] = 1; c.week = week; c.time = (week - 1) * 7 * c.DAY; c.team.money = 3000
	c.team.station.finished = [["forschung", 1], ["industrie", 3]].slice(0, 2 - boss)      # die Leitung wechselt mit jedem fertigen Projekt
	var y = swarm(); y.picked = true; y.start(c, "industrie", boss)
	for l in list: var uid: String = y.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen %s" % [l]); y.find(uid)["state"] = "gebaut"
	y.check_dilemma(c); check(y.dilemma_state == "wartet", "Zur Hälfte kommt kein Winter")
	c._next_stage(); main._start(); await frames(20)
	check(c.plan["stage"] == STAGE and c.lead() == boss and asked().get_script().resource_path.ends_with("choices/swarm_dilemma.gd"), "Der Winter fragt nicht: %s, Leitung %d" % [c.plan, c.lead()])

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

## Die Antwort gilt: Geben bringt Geld und Verstärkung und zwei Wochen ohne Ertrag, Behalten zwei Module umsonst.
func effect(id: String, how: String, money := 3000) -> void:
	var y = swarm(); var give := id == "geben"; var c = main.camp
	check(y.dilemma_state == id and c.plan["stage"] == "planung", "%s, %s: %s %s" % [id, how, y.dilemma_state, c.plan["stage"]])
	check(y.lent == (2 if give else 0) and y.gifts == (0 if give else 2) and c.team.crew.hires == int(give) and c.team.money == money + (1500 if give else 0), "%s wirkt nicht, %s: %d Wochen, %d geschenkt, %d Leute, %d €" % [id, how, y.lent, y.gifts, c.team.crew.hires, c.team.money])

func test() -> void:
	Parts.playable["swarm"] = true; var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		for answer in ["geben", "behalten"]:
			await asking(0); readable(how); await frames(70)
			if answer == "geben": await shot("winter_1" if pad == 0 else "winter_2_ersatztasten")
			for p in 2:
				if answer == "behalten": await press(p, "right")
				await press(p, "ok"); if p == 0: check(swarm().dilemma_state == "wartet" and main.camp.plan["votes"] == [answer, ""], "Eine Stimme reicht schon, " + how)
			effect(answer, how)
		# uneinig: Es gilt, wer leitet. Mitten in der Frage gespeichert, die Stimme bleibt
		for boss in 2:
			await asking(boss); await press(1 - boss, "ok"); main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20)
			check(main.camp.plan["stage"] == STAGE and main.camp.plan["votes"][1 - boss] == "geben" and swarm().dilemma_state == "wartet" and main.state == "auswahl" and asked().project == swarm(), "Nach dem Laden: %s" % main.camp.plan)
			await press(boss, "right"); await press(boss, "ok"); effect("behalten", "Leitung %d, %s" % [boss, how])
		# Die Antwort und der Winter bleiben im Spielstand
		await asking(1); for p in 2: await press(p, "ok")
		main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); effect("geben", "nach dem Laden, " + how)
	C.pad = had; C.setup()
	await asking(1); await click(main.draft, main.draft.hits[1][0].get_center()); check(main.camp.plan["votes"] == ["behalten", ""], "Maus wählt nicht"); await shot("winter_3_stimme")
	await promises()
	Parts.playable["swarm"] = swarm().PLAYABLE

## Was auf den Karten steht, kommt auch: Geld und Wissen je Woche, und wo niemand mehr kommt, steht es da.
func promises() -> void:
	for id in ["geben", "behalten"]:
		await asking(0, 8, BIG); var c = main.camp; var y = swarm(); var list: Array = c.team.crew.members; var jobs: Array = y.modules.filter(func(m: Dictionary) -> bool: return m["type"] in ["erdsender", "labor"])
		for i in mini(list.size(), jobs.size()): c.team.crew.jobs[list[i]] = jobs[i]["uid"]
		var before: int = y.measure(y.built(), y.here(c.team.crew.staff(c.week)), c.team.crew)["geld"]; var f := {}; for e in asked().figures(id): f[e[0]] = e[1]
		readable("großer Schwarm"); if id == "geben": await frames(60); await shot("winter_4_gross")
		var staff: Dictionary = c.team.crew.staff(c.week); for p in 2: c.vote(p, id)
		var lines: Array = []; var science: int = y.week(c, staff, lines, [])
		var money: int = lines.filter(func(l: Array) -> bool: return l[0] == "Sonnenschwarm").reduce(func(sum: int, l: Array) -> int: return sum + l[1], 0)
		check(f["Geld je Woche"] == ("%d → 0 €" % before if id == "geben" else "%d €" % money) and f["Wissen je Woche"].ends_with("%d" % science), "%s: Karte %s, Woche %d €, %d Wissen" % [id, f, money, science])
		check((money > 0) == (id == "behalten"), "%s bringt %d €" % [id, money])
		if id == "geben": c.next_week(); check(c.plan["stage"] == "leute" and c.plan["turns"].size() == 1, "Am Montag kommt niemand: %s" % c.plan)
		if id == "behalten": check(f["gespart"] == "bis 840 €", "Gespart: %s" % f)
	# Alle acht sind schon da, oder es kommt kein Montag mehr
	await asking(0); check(asked().newcomer() == "+1 am Montag" and "Verstärkung" in asked().card("geben")["gain"] and "Ende von Woche 9." in asked().note(), "Woche 8: %s" % asked().note())
	for who in main.camp.team.crew.PEOPLE: main.camp.team.crew.join(who)
	check(asked().newcomer() == "schon alle da" and asked().card("geben")["gain"] == "1500 € sofort", "Alle da: %s" % asked().card("geben")); readable("alle da"); await frames(3); await shot("winter_5_alle_da")
	await asking(0, 12); check(asked().newcomer() == "zu spät" and "Ende der Runde" in asked().note(), "Letzte Woche: %s, %s" % [asked().newcomer(), asked().note()]); readable("letzte Woche"); await shot("winter_6_letzte_woche")
