extends "res://tests/ui/helfer.gd"
## Die Zwickmühle des Sternenschiffs: einig, uneinig, mitten in der Frage gespeichert, mit Tastatur, Controller, Ersatztasten und Maus.
## Die Zahlen auf den Karten stimmen mit dem überein, was danach gilt, und alles passt in jeder Sprache auf die Karte.
## Im Spiel fragt das Schiff noch nicht. Bis dahin steht hier ein Schiff, das die Zwickmühle schon hat.
## lauf: takt bild
const Lang = preload("res://scripts/lang.gd")
const Message = preload("res://scripts/projects/starship_message.gd")
const Projects = preload("res://scripts/projects/index.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
## Vier Module: Damit ist das Schiff halb fertig.
const HALF := [["rumpf", 2, 2], ["wohnen", 3, 1], ["antrieb", 1, 2], ["solar", 3, 3]]
const FULL := [["rumpf", 2, 2], ["rumpf", 4, 2], ["wohnen", 3, 1], ["wohnen", 3, 3], ["antrieb", 1, 2], ["antrieb", 5, 2], ["solar", 3, 0], ["solar", 3, 4], ["arche", 1, 1]]

class Gefragt extends "res://scripts/projects/starship.gd":
	const Botschaft = preload("res://scripts/projects/starship_message.gd")
	func _init() -> void: super(); dilemma = Botschaft.ANSWERS; dilemma_news = Botschaft.NEWS
	func solve(c, choice: String) -> void: Botschaft.solve(self, c, choice)

func ship(): return main.camp.team.projects["starship"]
func asked(): return main.draft.kickoff.current()

## Die Besprechung in dieser Woche, in der nur noch die Botschaft offen ist. boss leitet.
func asking(boss: int, week := 10, list: Array = HALF, kind := "menschen", loads := {}) -> void:
	fresh(); var c = main.camp; c.decide(); c.week = week - 1; c.time = (week - 2) * 7 * c.DAY; c.team.money = 9000
	c.team.station.finished = [["forschung", 1], ["industrie", 3]].slice(0, 2 - boss); check(c.lead() == boss, "Leitung")      # sie wechselt mit jedem fertigen Projekt
	var z = ship(); z.start(c, kind, boss); z.farewell = true
	for p in z.PARTS: z.loads[p] = loads.get(p, 0)
	for m in list:
		check(z.dilemma_state == "", "Die Frage kommt zu früh"); var problem: String = c.add_module(0, m[0], Vector2i(m[1], m[2]), z); check(problem == "", "Einzeichnen %s: %s" % [m, problem])
		problem = c.build_module(0, z.modules[-1]["uid"]); check(problem == "", "Bauen %s: %s" % [m, problem])
	c.next_week(); c.team.money = 1000
	check(c.news.any(func(n: Array) -> bool: return n[1] == Message.NEWS), "Keine Meldung")
	while c.plan["stage"] == "leute": c.hire(c.plan["turns"][0], c.team.crew.leftover()[0])
	main._start(); await frames(20)
	check(c.week == week and c.plan["stage"] == "zwickmuehle_starship" and c.lead() == boss and asked().get_script().resource_path.ends_with("choices/starship_dilemma.gd"), "Woche %d fragt nicht nach der Botschaft: %s, Leitung %d" % [week, c.plan, c.lead()])

## Alles steht in seiner Karte: Titel, Texte über den Zahlen, Zahlen in ihren Spalten, in jeder Sprache.
func readable(how: String) -> void:
	var before := Lang.now
	for lang: String in Lang.LANGS:
		Lang.choose(lang); var where := "%s, %s" % [how, lang]; check(W.text_width(asked().title(), 22) <= main.draft.size.x - 40.0, "Überschrift zu lang, " + where)
		for i in 2:
			var id: String = asked().options()[i]; var r: Rect2 = main.draft.hits[i][0]; var c: Dictionary = asked().card(id); var wide := r.size.x - 40.0; var f: Array = asked().figures(id)
			check(Rect2(0, 0, main.draft.size.x, main.draft.size.y - 86.0).encloses(r), "Karte %s liegt außerhalb, %s: %s" % [id, where, r]); check(W.text_width(c["title"], 24) <= wide, "Titel zu lang, %s: %s" % [where, c["title"]])
			var y: float = 48.0 + asked().TALL + 10.0 + W.para_lines(c["desc"], wide) * W.LINE + 8.0; check(W.para_lines(c["desc"], wide) <= 2, "Zu lang, %s: %s" % [where, c["desc"]])
			for k in ["gain", "cost"]: check(W.para_lines(c[k], wide - 22.0) <= 2, "Zu lang, %s: %s" % [where, c[k]]); y += W.para_lines(c[k], wide - 22.0) * W.LINE + 6.0
			check(y <= r.size.y - 40.0 - asked().FIGURES, "Texte laufen in die Zahlen, %s, %s: %d von %d" % [id, where, y, r.size.y - 40.0 - asked().FIGURES])
			for k in f.size():
				var room: float = (asked().COLUMNS[k + 1] - asked().COLUMNS[k]) * wide - 6.0
				check(W.text_width(f[k][0], Style.SMALL) <= room and W.text_width(f[k][1], Style.MEDIUM) <= room, "Spalte zu schmal, %s: %s" % [where, f[k]])
	Lang.choose(before)

## Was die Antwort ändert und was auf der Karte stand. Nur das Angesagte darf sich ändern.
func effect(id: String, how: String) -> void:
	await asking(0); var c = main.camp; var f: Array = asked().figures(id); var money: int = c.team.money; var science: int = c.team.wissen; var parts: Dictionary = ship().status(c)["parts"]
	c.vote(0, id); c.vote(1, id); var now: Dictionary = ship().status(c); var better: bool = id == "platz"
	check(c.team.money == money + (0 if better else Message.MONEY) and c.team.wissen == science + (0 if better else Message.SCIENCE), "%s, %s: Geld %d, Wissen %d" % [id, how, c.team.money - money, c.team.wissen - science])
	for p in parts: check(now["parts"][p]["value"] - parts[p]["value"] == (Message.ROOM.get(p, 0) if better else 0), "%s: %s ändert sich um %d" % [id, p, now["parts"][p]["value"] - parts[p]["value"]])
	if better: for i in 2: check(f[i][1].ends_with("→ %d" % now["parts"][Message.ROOM.keys()[i]]["value"]), "Die Karte sagt %s" % [f[i]])
	else: check(f[0][1] == "%d → %d €" % [money, c.team.money] and f[1][1] == "%d → %d" % [science, c.team.wissen], "Die Karte sagt %s" % [f])
	check(f[2][1] == now["name"], "Die Karte verspricht %s, es wird %s" % [f[2][1], now["name"]])

func test() -> void:
	var plain = Projects.scripts["starship"]; var playable: Dictionary = Parts.playable.duplicate(); var had: int = C.pad
	Projects.scripts["starship"] = Gefragt; Parts.playable["starship"] = true
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		# einig
		for answer in ["archiv", "platz"]:
			await asking(0); if answer == "archiv": readable(how); await shot("botschaft_%s" % ("pad" if pad == 0 else "ersatz"))
			for p in 2:
				if answer == "platz": await press(p, "right")
				await press(p, "ok"); if p == 0: check(ship().dilemma_state == "wartet" and main.camp.plan["votes"] == [answer, ""], "Eine Stimme reicht schon, " + how)
			check(ship().dilemma_state == answer and main.camp.plan["stage"] != "zwickmuehle_starship", "Einig für %s, %s: %s" % [answer, how, ship().dilemma_state]); check(main.camp.taken().is_empty(), "Der letzte Druck wirkt noch auf die Aufträge, " + how)
		# uneinig: Es gilt, wer leitet. Mitten in der Frage gespeichert, die Stimme bleibt
		for boss in 2:
			await asking(boss); await press(1 - boss, "ok"); main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20)
			check(main.camp.plan["stage"] == "zwickmuehle_starship" and main.camp.plan["votes"][1 - boss] == "archiv" and ship().dilemma_state == "wartet" and main.state == "auswahl" and asked().project == ship(), "Nach dem Laden: %s" % main.camp.plan)
			await press(boss, "right"); await press(boss, "ok"); check(ship().dilemma_state == "platz" and ship().bonus["passagiere"] == 1, "Leitung %d entscheidet nicht, %s: %s" % [boss, how, ship().dilemma_state])
			# Die Antwort und ihre Folgen bleiben im Spielstand, gefragt wird nur einmal
			main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20); check(ship().dilemma_state == "platz" and ship().bonus == {"rumpf": 0, "antrieb": 0, "energie": 1, "passagiere": 1}, "Nach dem Laden weg, %s: %s" % [how, ship().bonus])
			main.camp.decide(); main.camp.next_week(); check(ship().dilemma_state == "platz" and main.camp.plan["stage"] != "zwickmuehle_starship", "Die Frage kommt noch einmal")
	C.pad = had; C.setup()
	await asking(1); await click(main.draft, main.draft.hits[1][0].get_center()); check(main.camp.plan["votes"] == ["platz", ""], "Maus wählt nicht"); await shot("botschaft_stimme")
	for id in Message.ANSWERS: await effect(id, "Folgen")
	check(str(Message.MONEY) in Message.ANSWERS["archiv"]["gain"] and str(Message.SCIENCE) in Message.ANSWERS["archiv"]["gain"], "Die Karte nennt andere Zahlen als die Regel")
	# Letzte Woche, großes und fast volles Schiff
	for s in [["letzte_woche", 12, HALF, "forschung", {}], ["gross", 11, FULL, "menschen", {"rumpf": 3, "antrieb": 3, "energie": 3, "passagiere": 3}], ["knapp", 11, FULL, "menschen", {"rumpf": 3, "antrieb": 1, "energie": 2, "passagiere": 2}]]:
		await asking(0, s[1], s[2], s[3], s[4]); readable(s[0]); await shot("botschaft_" + s[0])
	# Bei diesem Schiff fehlt genau das, was der freie Raum bringt: Die Karte zeigt es, und es stimmt
	check(asked().figures("archiv")[2] == ["So weit reicht es", "Der nächste Stern", false] and asked().figures("platz")[2] == ["So weit reicht es", "Quer durch die Galaxis", true], "Das Ziel auf den Karten: %s" % [asked().figures("platz")])
	for lang in ["en", "es"]: Lang.choose(lang); await frames(3); await shot("botschaft_" + lang)
	Lang.choose("de"); older()
	Projects.scripts["starship"] = plain; Parts.playable = playable

## Ein Stand von früher kennt die Frage nicht. Ist das Schiff darin schon halb fertig, kommt sie am nächsten Wochenende.
func older() -> void:
	var c = main.camp; c.vote(0, "archiv"); c.vote(1, "archiv"); c.week = 10; var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); d["team"]["projects"]["starship"].erase("dilemma")
	var e := Campaign.new(1); e.from_dict(d); e.decide(); e.next_week(); check(e.plan["stage"] == "zwickmuehle_starship" or e.team.projects["starship"].dilemma_state == "wartet", "Alter Stand: %s" % e.plan)
