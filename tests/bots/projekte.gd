extends "res://tests/bots/helfer.gd"
## Das Verzeichnis der Bauprojekte: ein erfundenes Projekt von der Wahl bis zum Abschluss, Spielstände alter Regeln.
const Projects = preload("res://scripts/projects/index.gd")
const Turm = preload("res://tests/attrappen/leuchtturm.gd")

func next(c) -> Dictionary:
	c.agree(0); c.agree(1); return c.next_week()

func copy(c) -> Campaign:
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); return e

func t_projekte() -> void:
	var playable: Dictionary = Parts.playable.duplicate()
	for k in Projects.future: Parts.playable[k] = false      # nur der Leuchtturm steht zur Wahl
	Projects.register("leuchtturm", Turm)
	for answer in ["fangen", "zusehen"]:
		var c := with_base("ebene"); c.team.base.project = {}; next(c)
		check(c.plan["stage"] == "projekt", "Ohne fertige Mondbasis wird schon die Route gewählt: %s" % c.plan)
		c.decide(); c.team.station.project = {}; c.team.base.finished.append(["forschung", 1]); next(c)
		check(c.plan["stage"] == "route" and c.choices() == ["leuchtturm"], "Route: %s %s" % [c.plan, c.choices()])
		check(not c.vote(0, "hotel"), "Ein Projekt ohne PLAYABLE lässt sich wählen")
		var boss := c.lead(); c.vote(0, "leuchtturm"); check(copy(c).choices() == ["leuchtturm"], "Mitten in der Wahl gespeichert"); c.vote(1, "leuchtturm")
		check(c.plan["stage"] == "richtung" and c.choices().size() == 3, "Nach der Route kommt nicht die Richtung: %s" % c.plan)
		c.vote(boss, "industrie"); c.vote(1 - boss, "menschen"); var t = c.team.projects["leuchtturm"]
		check(t.kind == "industrie" and t.project["lead"] == boss and c.plan["stage"] == "planung", "Leitung entscheidet nicht: %s" % t.project)
		c.team.money = 5000; check(c.add_module(0, "solar", Vector2i(3, 1), t) == "" and c.add_module(1, "lampe", Vector2i(4, 2), t) == "" and c.add_module(1, "werk", Vector2i(2, 2), t) != "", "Bauen am Turm")
		check(c.team.home("t1") == t and c.build_module(0, "t1") == "" and c.team.has_part("t1") and c.team.money == 4900, "Modul liegt nicht in der Werkstatt")
		c.dock_module(0, "t1"); c.build_module(0, "t2"); c.dock_module(1, "t2"); check(t.manual == 2 and t.dilemma_state == "wartet", "Zwickmühle zur Hälfte: '%s' %s" % [t.dilemma_state, t.checklist(t.built())])
		c.team.crew.join("juno"); check(c.team.crew.assign("juno", "t2", t) == "", "Niemand darf in der Lampe arbeiten"); var before: int = c.team.money
		var r := next(c); check(r["lines"].has(["Leuchtturm", 70]) and c.team.money == before + r["total"], "Wocheneinkommen: %s" % [r["lines"]])
		check(c.plan["stage"] == "zwickmuehle_leuchtturm" and c.choices() == ["fangen", "zusehen"], "Zwickmühle: %s" % c.plan); before = c.team.money
		c.vote(0, answer); c.vote(1, answer); check(t.dilemma_state == answer and c.team.money == before + (300 if answer == "fangen" else 0), "Antwort %s: %s" % [answer, t.dilemma_state])
		var offer: Array = c.weekly().filter(func(k): return k["id"].begins_with("p")); check(offer.size() == 1 and c.weekly().size() <= 6 and Campaign.describe(offer[0]) == "Seht euch die Lampe aus 5 km Höhe an", "Eigener Auftrag: %s" % [offer])
		var e := copy(c); var u = e.team.projects["leuchtturm"]; check(JSON.stringify(u.to_dict()) == JSON.stringify(t.to_dict()) and u.moths == 7, "Nach dem Laden anders:\n%s\n%s" % [u.to_dict(), t.to_dict()])
		c.add_module(0, "solar", Vector2i(3, 3), t); c.add_module(0, "lampe", Vector2i(2, 2), t); before = c.team.money
		check(t.ship_part(c).is_empty(), "Beitrag zum Schiff vor dem Abschluss")
		for uid in ["t3", "t4"]: check(c.build_module(0, uid) == "", "Bau %s: %s" % [uid, c.build_problem(uid)])
		check(c.team.money == before - (300 if answer == "fangen" else 200), "Geschenktes Modul kostet Geld"); before = c.team.money
		c.dock_module(0, "t3"); c.dock_module(1, "t4"); check(t.finished.size() == 1 and t.project.is_empty() and c.team.money == before + 500 and c.lead() == (boss + 1) % 2, "Nicht fertig: %s" % [t.checklist(t.built())])
		check(t.ship_part(c) == {"energie": 1} and c.chronicle.any(func(k): return "Werbeturm" in k[2]), "Abschluss fehlt in der Chronik")
		next(c); check(c.plan["stage"] == "projekt", "Danach ist nicht wieder die Station dran: %s" % c.plan)
	Projects.unregister("leuchtturm"); Parts.playable = playable
	verdict("PROJEKTE")

## Spielstände mit Regeln 11 (Etappe 3) und 12 ohne die neuen Projekte laden vollständig.
func t_altestaende() -> void:
	var c := with_base("suedpol", "menschen"); c.team.base.signal_state = "bauen"; c.team.base.gifts = 1; c.team.money = 777
	for rules in [11, 12]:
		var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); old["rules"] = rules; old["team"].erase("projects")
		for k in ["picked", "kind", "dilemma", "gifts"]: old["team"]["station"].erase(k)
		old["team"]["base"].erase("dilemma"); old["team"]["base"].erase("picked"); old["team"]["base"]["signal"] = "bauen"
		if rules == 11: old["team"].erase("base"); old["team"].erase("goods"); old["team"]["supplies"] = 1
		var e := Campaign.new(1); e.from_dict(old); var t := e.team
		check(t.money == 777 and t.station.modules.size() == c.team.station.modules.size() and t.station.finished == c.team.station.finished and t.projects.size() == Projects.scripts.size(), "Regeln %d: Station" % rules)
		check(t.base.site == ("" if rules == 11 else "suedpol") and t.base.signal_state == ("" if rules == 11 else "bauen") and t.base.gifts == (0 if rules == 11 else 1) and t.goods["bauteile"] == (2 if rules == 11 else 0), "Regeln %d: Basis %s" % [rules, t.base.to_dict()])
		if e.plan["stage"] != "planung": e.decide()
		next(e); check(e.week == c.week + 1, "Regeln %d: Die nächste Woche beginnt nicht" % rules)
	verdict("ALTESTAENDE")

## Eine Runde aus der Zeit vor der Mondbasis geht weiter: Nichts geht verloren, und der Mond ist dran, sobald an der Station nichts mehr läuft.
func t_einschalten() -> void:
	for was in ["läuft", "frage", "tafel", "zweites", "erreicht", "ende"]:
		Parts.moon = false; var c := Campaign.new(21); c.decide()
		for id in ["s_space", "s_orbit"]: c.find(id)["done"] = 1
		c.team.money = 777; c.team.goods["bauteile"] = 2; next(c); c.decide("industrie"); var st := c.team.station
		for l in [["dock", 4, 2], ["raffinerie", 5, 2], ["tank", 2, 2], ["solar", 3, 1], ["solar", 3, 3]]: c.add_module(0, l[0], Vector2i(l[1], l[2]))
		for uid in ["m1", "m2", "m3"]: st.find(uid)["state"] = "gebaut"
		if was == "erreicht": for uid in ["m4", "m5"]: st.find(uid)["state"] = "gebaut"      # Ziele waren früher höher, deshalb läuft das Projekt noch
		if was in ["frage", "tafel", "zweites", "ende"]: st.finished = [["industrie", 2]]; st.project = {}
		if was == "ende": c.week = Campaign.WEEKS
		if was != "läuft" and was != "erreicht": c._next_stage()
		if was == "frage": check(c.plan["stage"] == "projekt", "Alter Stand fragt %s" % c.plan); c.vote(0, "menschen")
		if was == "zweites": c.decide("menschen")
		if was == "tafel": c.plan["stage"] = "planung"
		var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); Parts.moon = true; var e := Campaign.new(1); e.from_dict(old); var t := e.team
		check(t.money == c.team.money and t.goods["bauteile"] == 2 and JSON.stringify(t.station.to_dict()) == JSON.stringify(st.to_dict()) and t.base.site == "" and e.week == c.week, "%s: Beim Laden geht etwas verloren" % was)
		check((e.plan["stage"] == "basis") == (was in ["frage", "ende"]), "%s: Gleich nach dem Laden fragt die Besprechung %s" % [was, e.plan["stage"]])
		check(not e.asking() or not e.choices().is_empty(), "%s: Die Besprechung hängt" % was)
		if was == "ende": e.decide(); next(e); check(e.over, "Letzte Woche endet nicht"); continue
		if was != "frage": next(e); check((e.plan["stage"] == "basis") == (was in ["tafel", "erreicht"]), "%s: Am Montag danach %s" % [was, e.plan["stage"]])
		if was == "erreicht": check(t.station.finished.size() == 1, "Das erreichte Projekt schließt nicht ab")
		if was in ["läuft", "zweites"]: check(t.base.site == "" and not t.station.project.is_empty(), "%s: Das laufende Projekt bricht ab" % was)
		var guard := 0
		while not e.over and guard < 20: e.decide(); next(e); guard += 1
		check(e.over, "%s: Die Runde kommt nicht ans Ende" % was)
	verdict("EINSCHALTEN")
