extends "res://tests/ui/helfer.gd"
## Die Frage, welche Kette ohne Leute läuft: Karten und Zahlen, einig, uneinig, gespeichert, neu gewählt, mit Tastatur, Controller,
## Ersatztasten und Maus.
## lauf: takt bild
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const Goods = preload("res://scripts/goods.gd")
const STAGE := "schwarm_kette"
var works: Dictionary = {}

func swarm(): return main.camp.team.projects["swarm"]
func asked(): return main.draft.kickoff.current()

## Fertiger Schwarm, auf dem Mond Mine und Fabrik für Bauteile, Kaya und Bo arbeiten dort, wenn staffed.
func asking(boss: int, staffed := true) -> void:
	fresh(); var c = main.camp; c.decide(); c.find("s_orbit")["done"] = 1; Parts.moon = true; c.week = 8; c.time = 7 * 7 * c.DAY; c.team.money = 3000
	c.team.station.project = {}; c.team.station.finished = [["forschung", 1], ["industrie", 3]].slice(0, 1 - boss)
	var b = c.team.base; b.picked = true; b.found("ebene", "industrie", 0, 4); b.project = {}; b.modules[0]["state"] = "gebaut"
	for x in b.cols: for y in b.rows:
		if b.built().size() < 3 and not b.ore(x).is_empty() and b.ore(x)[0] == "metall":
			var mine: String = b.add("mine", Vector2i(x, y))
			if mine == "": continue
			var plant := ""
			for d in b.DIRS: if plant == "": plant = b.add("werk", Vector2i(x, y) + d)
			if plant == "": b.modules = b.modules.filter(func(m: Dictionary) -> bool: return m["uid"] != mine); continue
			for uid in [mine, plant]: b.find(uid)["state"] = "gebaut"
			works = {"mine": mine, "werk": plant}
	for who in ["kaya", "bo"]: c.team.crew.join(who); c.team.crew.jobs[who] = works[{"kaya": "mine", "bo": "werk"}[who]] if staffed else ""
	var y = swarm(); y.picked = true; y.start(c, "industrie", boss); y.project = {}; y.dilemma_state = "geben"; y.finished = [["industrie", 7]]
	c.plan["turns"] = []; c._next_stage(); main._start(); await frames(20)
	check(c.plan["stage"] == STAGE and c.lead() == boss and asked().get_script().resource_path.ends_with("choices/swarm_chain.gd"), "Die Kette fragt nicht: %s, Leitung %d" % [c.plan, c.lead()])

## Alles steht in seiner Karte: Titel, Texte über den Zahlen, Zahlen in ihren Spalten.
func readable(how: String) -> void:
	check(main.draft.hits.size() == 3, "%d Karten, %s" % [main.draft.hits.size(), how])
	for i in 3:
		var id: String = asked().options()[i]; var r: Rect2 = main.draft.hits[i][0]; var c: Dictionary = asked().card(id); var wide := r.size.x - 40.0; var f: Array = asked().figures(id)
		check(Rect2(0, 0, main.draft.size.x, main.draft.size.y - 86.0).encloses(r), "Karte %s liegt außerhalb, %s: %s" % [id, how, r]); check(W.text_width(c["title"], 24) <= wide, "Titel zu lang: " + c["title"])
		var line := ThemeDB.fallback_font.get_height(Style.SMALL); var y: float = 48.0 + asked().TALL + 10.0 + W.para_lines(c["desc"], wide) * line + 8.0; check(W.para_lines(c["desc"], wide) <= 2, "Zu lang: " + c["desc"])
		for k in ["gain", "cost"]: if c[k] != "": check(W.para_lines(c[k], wide - 22.0) <= 2, "Zu lang: " + c[k]); y += W.para_lines(c[k], wide - 22.0) * line + 6.0
		check(y <= r.size.y - 40.0 - asked().FIGURES, "Texte laufen in die Zahlen, %s, %s" % [id, how])
		for e in f: check(W.text_width(e[0], Style.SMALL) <= wide / f.size() - 6.0 and W.text_width(e[1], Style.MEDIUM) <= wide / f.size() - 6.0, "Spalte zu schmal: %s" % [e])
	check(W.text_width(asked().NOTE, Style.SMALL) <= main.draft.size.x - 40.0, "Zeile zu lang, " + how)

func chosen(good: String, how: String) -> void:
	check(swarm().chain_alone() == good and main.camp.plan["stage"] != STAGE and main.camp.team.base.chains[good]["alone"], "%s gilt nicht, %s: %s, %s" % [good, how, swarm().free_chain, main.camp.plan["stage"]])

func test() -> void:
	Parts.playable["swarm"] = true; var had: int = C.pad
	for pad in [0, -1]:
		C.pad = pad; C.setup(); var how := "mit Controller" if pad == 0 else "mit Ersatztasten"
		for i in 3:
			await asking(0); readable(how); await frames(30)
			if i == 0: await shot("kette_1" if pad == 0 else "kette_2_ersatztasten")
			for p in 2:
				for k in i: await press(p, "right")
				await press(p, "ok"); if p == 0: check(swarm().chain_alone() == "", "Eine Stimme reicht schon, " + how)
			chosen(Goods.KEYS[i], how)
		for boss in 2:      # uneinig, mitten in der Frage gespeichert: Es gilt, wer leitet
			await asking(boss); await press(1 - boss, "ok"); main.save_game(); main.load_slot(main.SAVE_PATH); await frames(20)
			check(main.camp.plan["stage"] == STAGE and main.camp.plan["votes"][1 - boss] == "treibstoff" and main.state == "auswahl", "Nach dem Laden: %s" % main.camp.plan)
			await press(boss, "left"); await press(boss, "ok"); chosen("schmuck", "Leitung %d, %s" % [boss, how])
	C.pad = had; C.setup()
	# Karten: Bauteile laufen, für die anderen fehlt etwas
	await asking(1); var c := {}; for id in Goods.KEYS: c[id] = asked().card(id)
	check("Kaya" in c["bauteile"]["gain"] and "Bo" in c["bauteile"]["gain"] and "weniger" in c["bauteile"]["cost"] and "Raffinerie" in c["treibstoff"]["cost"] and c["treibstoff"]["gain"] == "" and "Atelier" in c["schmuck"]["cost"], "Karten: %s" % c)
	await click(main.draft, main.draft.hits[1][0].get_center()); check(main.camp.plan["votes"] == ["bauteile", ""], "Maus wählt nicht"); await press(1, "right"); await press(1, "ok"); chosen("bauteile", "Maus")
	# Neu wählen: Die Karte zeigt, was jetzt läuft
	check(swarm().ask_again() == "", "Neue Wahl geht nicht"); main.camp._next_stage(); main._start(); await frames(20); check(asked() != null and asked().project.chain_alone() == "bauteile", "Keine neue Wahl"); readable("neue Wahl"); await shot("kette_3_neue_wahl")
	await asking(0, false); check("Steht heute still" in asked().card("bauteile")["gain"] and asked().card("bauteile")["cost"] == "" and asked().figures("bauteile")[2][1] == "0", "Ohne Leute: %s" % asked().card("bauteile")); readable("ohne Leute"); await shot("kette_4_ohne_leute")
	Parts.playable["swarm"] = swarm().PLAYABLE
