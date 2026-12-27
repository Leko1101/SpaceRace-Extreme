extends "res://tests/bots/helfer.gd"
## Marsstadt: Kuppeln und Eis, die drei Richtungen, Startfenster, Entdeckung, Baufabrik, Staubsturm und das Speichern.
const Mars = preload("res://scripts/projects/mars.gd")
const Projects = preload("res://scripts/projects/index.gd")

## Je Richtung zwei verschiedene Städte in der Reihenfolge, in der die Module landen: [Art, Spalte, Reihe]
const PLANS := {
	"forschung": {
		"mit Labor": [["solar", 3, 1], ["kuppel", 4, 2], ["wohnen", 4, 3], ["labor", 5, 2], ["eislabor", 5, 3]],
		"nur ein Eislabor": [["solar", 3, 1], ["kuppel", 4, 2], ["wohnen", 4, 3], ["eislabor", 5, 3]]},
	"industrie": {
		"mit Garten": [["solar", 3, 1], ["kuppel", 4, 2], ["garten", 4, 3], ["dock", 2, 2], ["baufabrik", 3, 3]],
		"zwei Fabriken": [["solar", 3, 1], ["dock", 2, 2], ["baufabrik", 4, 2], ["baufabrik", 3, 3]]},
	"menschen": {
		"zwei Stadtkuppeln": [["solar", 3, 1], ["stadtkuppel", 4, 2], ["stadtkuppel", 2, 2], ["wohnen", 4, 3]],
		"Gartenstadt": [["solar", 3, 1], ["stadtkuppel", 4, 2], ["garten", 4, 3], ["wohnen", 4, 4], ["kuppel", 5, 4], ["wohnen", 5, 3]]},
}
## Ein Eislabor und eine Baufabrik mit Strom, dazu der Anfang jeder Stadt.
const LAB := [["solar", 3, 1], ["dock", 4, 2], ["labor", 5, 2], ["eislabor", 5, 3]]
const FACTORY := [["solar", 3, 1], ["baufabrik", 3, 3]]

## Eine Runde, in der ihr die Marsstadt über die Wahl der Route begonnen habt. Danach steht Parts.playable wieder wie vorher.
func round_with_city(kind: String) -> Campaign:
	var had: Dictionary = Parts.playable.duplicate()
	for k in Projects.future: Parts.playable[k] = k == "mars"
	var c := with_base("ebene"); c.decide(); c.team.station.project = {}; c.team.base.project = {}; c.team.base.finished = [["forschung", 1]]
	for guard in 5:
		c.agree(0); c.agree(1); c.next_week()
		if c.plan["stage"] == "route": break
		c.decide(); c.team.station.project = {}
	check(c.plan["stage"] == "route" and c.choices() == ["mars"], "Die Marsstadt steht nicht zur Wahl: %s" % c.plan)
	for what in ["mars", kind]: for p in 2: c.vote(p, what)
	c.team.money = 9000; Parts.playable = had
	return c

## Die Stadt der Runde c, mit diesen Modulen schon fertig.
func city(c: Campaign, list: Array) -> Mars:
	var y: Mars = c.team.projects["mars"]; y.find("r0")["state"] = "gebaut"
	for l in list: put(y, l)
	return y

func put(y: Mars, l: Array, state := "gebaut") -> String:
	var uid := y.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen geht nicht: %s, %s" % [l, y.place_problem("", Vector2i(l[1], l[2]))])
	if uid != "": y.find(uid)["state"] = state
	return uid

func again(c: Campaign) -> Campaign:
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); return e

func has(list: Array, text: String) -> bool: return list.any(func(l: Array) -> bool: return text in "%s: %s" % [l[0], l[1]])

func bare(kind := "forschung") -> Mars:
	var y := Mars.new(); y.start(Campaign.new(1), kind, 0); y.find("r0")["state"] = "gebaut"; return y

## Wohnen und Garten arbeiten nur neben einer Kuppel mit Strom, Eisbohrer und Eislabor nur auf Eis.
func t_mars_kuppeln() -> void:
	var y := bare(); put(y, ["solar", 3, 1]); var dome := put(y, ["kuppel", 4, 2]); var home := put(y, ["wohnen", 4, 3]); var far := put(y, ["wohnen", 3, 3])
	var m := y.measure(y.built()); check(m["draussen"] == [far] and m["platz"] == 4 and "Kuppel" in m["notes"][far][0], "Unter der Kuppel: %s, %s" % [m["draussen"], m["platz"]])
	y.find(dome)["x"] = 2; m = y.measure(y.built()); check(home in m["draussen"] and far in m["draussen"] and m["platz"] == 2, "Kuppel weg: %s" % [m["draussen"]])
	# Schräg daneben zählt nicht, am Rand fehlt nur, was außerhalb läge
	check(y.dome_cells(Vector2i(0, 0)).size() == 2 and y.dome_cells(Vector2i(3, 2)).size() == 4 and not y.covered(y.built(), Vector2i(3, 3)) and y.covered(y.built(), Vector2i(2, 3)), "Felder der Kuppel")
	# Ohne Strom hält die Kuppel keine Wärme
	y = bare(); put(y, ["dock", 3, 3]); put(y, ["dock", 2, 3]); put(y, ["kuppel", 4, 2]); home = put(y, ["wohnen", 4, 3]); m = y.measure(y.built()); check(home in m["draussen"] and m["platz"] == 2, "Dunkle Kuppel wärmt")
	y = bare(); for l in LAB: put(y, l)
	check(y.measure(y.built())["wissen"] == 32 + 12, "Auf Eis: %d" % y.measure(y.built())["wissen"]); y.modules[-1]["y"] = 1; m = y.measure(y.built()); check(m["wissen"] == 12 and "Hier liegt kein Eis" in m["notes"][y.modules[-1]["uid"]] and m["spin"] == 0.0, "Ohne Eis: %d" % m["wissen"])
	verdict("MARS KUPPELN")

## Von der Wahl der Route bis zum Abschluss: jede Richtung mit zwei verschiedenen Städten, abwechselnd gebaut und gelandet.
func t_mars_richtungen() -> void:
	for kind in PLANS:
		for title in PLANS[kind]:
			var c := round_with_city(kind); var y: Mars = c.team.projects["mars"]; var plan: Array = PLANS[kind][title]; var where := "%s, %s" % [kind, title]
			check(y.kind == kind and y.busy() and not c.idle() and not y.open() and y.window_open(c.week), "%s: kein Baubeginn" % where); check(y.ship_part(c) == {}, "%s: Lohn vor dem Abschluss" % where)
			check(c.add_module(0, plan[0][0], Vector2i(plan[0][1], plan[0][2]), y) == "" and y.approach("r1") < 0 and y.approach("r0") == 0, "%s: Vor der Landestation" % where); check(y.land(c, 1, "r0", 5.0) != "" and y.open() and y.window_hit(c), "%s: Die Landestation steht nicht" % where)
			var money := 0; var hires: int = c.team.crew.hires; var science: int = c.team.wissen
			for i in plan.size():
				var uid := "r%d" % (i + 1); check(y.finished.is_empty(), "%s: nach %d Modulen fertig" % [where, i])
				if i > 0: check(c.add_module(i % 2, plan[i][0], Vector2i(plan[i][1], plan[i][2]), y) == "", "%s: %s passt nicht" % [where, plan[i]])
				check(c.build_module(i % 2, uid) == "" and y.approach(uid) == 0, "%s: Bau von %s" % [where, plan[i]]); money = c.team.money; check("Punktlandung" in y.land(c, i % 2, uid, 3.0) and y.land(c, 0, uid, 3.0) == "", "%s: Landung von %s" % [where, uid])
			var pay: Dictionary = Mars.PROJECTS[kind]["pay"]
			check(y.finished == [[kind, c.week]] and y.project.is_empty() and not y.busy(), "%s nicht fertig: %s" % [where, y.checklist(y.built())])
			check(c.team.money == money + pay.get("geld", 0) and c.team.crew.hires == hires + pay.get("leute", 0) and c.team.wissen == science + pay.get("wissen", 0), "%s: falsche Belohnung" % where); check(y.ship_part(c) == {"antrieb": 2}, "%s: Schiff %s" % [where, y.ship_part(c)])
			check(y.dilemma_state == "wartet", "%s: Kein Staubsturm" % where); c.agree(0); c.agree(1); c.next_week()
			if c.plan["stage"] == "leute": c.hire(c.plan["turns"][0], c.team.crew.leftover()[0])
			check(c.plan["stage"] == "zwickmuehle_mars", "%s: Am Montag fragt %s" % [where, c.plan["stage"]]); c.decide(); check(y.dilemma_state == "ruhe" and y.storm() and not c.asking(), "%s: Die Besprechung hängt" % where)
			print("  %s: %d Module, %s" % [where, plan.size(), y.summary()])
	verdict("MARS RICHTUNGEN")

## Module fliegen nur in Wochen mit Fenster. Frachtlinien und Bauteile kommen erst an, wenn jemand es getroffen hat.
func t_mars_fenster() -> void:
	var c := round_with_city("industrie"); var y := city(c, [["solar", 3, 1]]); var first: int = c.week; c.team.goods["bauteile"] = 9
	check([0, 1, 2, 3].map(func(i): return y.window_open(first + i)) == [true, false, true, false] and not y.window_open(first - 1) and y.next_window(first + 1) == first + 2 and y.next_window(first) == first, "Wochen mit Fenster")
	var a := put(y, ["dock", 4, 2], "plan"); put(y, ["dock", 2, 2], "plan"); check(y.flight_problem(c) == "" and c.parts_at(a) == 0 and c.parts_problem(a) != "", "Bauteile kommen ohne getroffenes Fenster an")
	y.lines = 1; var lines: Array = []; y.freight(c, lines); check(has(lines, "wartet auf ein Startfenster") and y.built().size() == 2, "Frachtlinie ohne Fenster: %s" % [lines])
	y.hit_window(c, 0); y.hit_window(c, 1); check(c.log_events.filter(func(e): return e[0] == "mars_window").size() == 1 and c.parts_at(a) == 9 and c.parts_price(a) == 1 and c.build_from_parts(1, a) == "" and y.find(a)["state"] == "gebaut" and c.team.goods["bauteile"] == 8, "Mit Fenster: %s, %d" % [y.find(a), c.team.goods["bauteile"]])
	lines = []; y.freight(c, lines); check(has(lines, "Frachtlinie bringt") and y.built().size() == 4, "Frachtlinie mit Fenster: %s" % [lines])
	# In der Woche danach startet kein Modul, alles andere schon
	var b := put(y, ["kuppel", 5, 2], "plan"); check(c.build_module(0, b) == "", "Bauen geht immer"); c.week = first + 1; c.progs[0].stack = ["kapsel", "schirm", b, "tank_l", "titan"]
	check(not y.window_hit(c) and c.launch_problem(0) == "Zum Mars geht es erst wieder in Woche %d" % (first + 2), "Start ohne Fenster: %s" % c.launch_problem(0)); c.progs[0].stack.erase(b); check(not "Mars" in c.launch_problem(0), "Ohne Modul: %s" % c.launch_problem(0))
	c.progs[0].stack.insert(2, b); c.week = first + 2; check(not "Mars" in c.launch_problem(0), "Mit Fenster: %s" % c.launch_problem(0)); y.founded = Campaign.WEEKS - 1; c.week = Campaign.WEEKS; check("Ende" in c.launch_problem(0), "Woche 12: %s" % c.launch_problem(0))
	verdict("MARS FENSTER")

## Daneben gelandet: Der Rover bringt es am Wochenende, und das kann ein Projekt abschließen. Zu weit weg muss es wieder mit.
func t_mars_rover() -> void:
	var c := round_with_city("industrie"); var plan: Array = PLANS["industrie"]["zwei Fabriken"]; var y := city(c, plan.slice(0, 3)); var uid := put(y, plan[3], "plan"); check(c.build_module(0, uid) == "", "Bau")
	check(y.land(c, 0, uid, Mars.FAR + 1.0) == "" and y.find(uid)["state"] == "bereit" and not y.window_hit(c), "Zu weit weg"); check("Rover" in y.land(c, 0, uid, -900.0) and y.find(uid)["state"] == "unterwegs" and y.finished.is_empty() and y.remove_problem(uid) != "", "Rover")
	var made: Array = []; y.week(c, {}, [], made); check(has(made, "Der Rover hat gebracht") and y.finished == [["industrie", c.week]], "Der Rover schließt nichts ab: %s" % [y.finished]); verdict("MARS ROVER")

## Leben unter dem Eis: mit Leuten nach ein bis zwei Wochen, ohne später, genau einmal. Im Sturm ruht die Suche.
func t_mars_entdeckung() -> void:
	for staffed in [true, false]:
		var c := round_with_city("forschung"); var y := city(c, LAB); y.dilemma_state = "ruhe"; var lab: String = y.modules[-1]["uid"]; var who: Dictionary = {lab: c.team.crew.members[0]} if staffed else {}; var when := 0
		for i in 12:
			var made: Array = []; var plain := int(y.measure(y.built(), who, c.team.crew)["wissen"]); var got := y.week(c, who, [], made); var hit := has(made, "Leben unter dem Eis"); check(got == plain + (Mars.DISCOVERY if hit else 0) and not (hit and when > 0), "Woche %d: %d statt %d" % [i, got, plain])
			if hit: when = i + 1
		check(y.found_life() and (when in [1, 2] if staffed else when in [3, 4]), "Gefunden in Woche %d, jemand da: %s" % [when, staffed]); print("  Entdeckung nach %d Wochen, jemand da: %s" % [when, staffed])
	var c := round_with_city("forschung"); var y := city(c, LAB); y.solve(c, "ruhe"); y.week(c, {}, [], []); check(y.search == 0.0, "Im Sturm wird gesucht"); y = city(round_with_city("forschung"), LAB); y.modules[-1]["y"] = 1; check(y.search_rate(y.measure(y.built())) == 0.0, "Suche ohne Eis"); verdict("MARS ENTDECKUNG")

## Die Baufabrik stellt jede zweite Woche ein eingezeichnetes Modul auf, kostenlos und ohne Fenster. Sonst verschenkt sie das nächste.
func t_mars_baufabrik() -> void:
	var c := round_with_city("industrie"); var y := city(c, FACTORY); y.dilemma_state = "ruhe"; var ready := put(y, ["dock", 2, 2], "plan"); check(c.build_module(0, ready) == "", "Bau"); var plan := put(y, ["dock", 4, 2], "plan"); var money: int = c.team.money
	var made: Array = []; y.week(c, {}, [], made); check(made == [] and y.growth == 0.5 and y.built().size() == 3, "Nach einer Woche: %s" % [made]); y.week(c, {}, [], made)
	check(has(made, "Die Baufabrik hat gebaut") and y.find(plan)["state"] == "gebaut" and y.find(ready)["state"] == "bereit" and c.team.money == money and y.gifts == 0 and y.finished.is_empty(), "Nach zwei Wochen: %s" % [made])
	made = []; for i in 2: y.week(c, {}, [], made)
	check(has(made, "kostet nichts") and y.gifts == 1, "Ohne Plan: %s" % [made]); var gift := put(y, ["solar", 5, 2], "plan"); money = c.team.money; check(c.build_module(0, gift) == "" and c.team.money == money and y.gifts == 0, "Das Geschenk kostet")
	# Ein Modul der Fabrik kann das Projekt am Wochenende abschließen. Zwei Fabriken bauen nicht schneller, eine dunkle gar nicht
	c = round_with_city("industrie"); y = city(c, FACTORY + [["baufabrik", 4, 2]]); put(y, ["dock", 2, 2], "plan"); y.growth = 0.5; money = c.team.money; var lines: Array = []; y.week(c, {}, lines, []); check(y.finished.size() == 1 and c.team.money == money + Mars.PROJECTS["industrie"]["pay"]["geld"] and y.growth == 0.0, "Abschluss am Wochenende: %s" % [y.finished])
	y = bare("industrie"); put(y, ["dock", 4, 2]); put(y, ["baufabrik", 3, 3]); check(y.growth_rate(y.measure(y.built())) == 0.0 and y.search_rate(y.measure(y.built())) == 0.0, "Dunkle Fabrik baut"); verdict("MARS BAUFABRIK")

## Staubsturm: abgeschaltet bringt die Stadt nichts, beim Weiterarbeiten das Doppelte. Danach fehlt höchstens ein Modul, und das kostet die Hälfte.
func t_mars_sturm() -> void:
	var broken := 0
	for choice in Mars.STORM:
		for i in 12:
			var c := round_with_city("industrie"); c.seed_value = i; var y := city(c, FACTORY + [["dock", 4, 2]]); y.growth = -9.0; var plain: int = y.measure(y.built(), {}, c.team.crew)["geld"]; y.dilemma_state = choice; y.solve(c, choice); check(y.gifts == int(choice == "ruhe") and y.storm(), "Geschenk"); var made: Array = []
			for w in 2: var lines: Array = []; y.week(c, {}, lines, made); check(lines == ([] if choice == "ruhe" else [["Marsstadt", plain * 2]]), "%s, Woche %d: %s" % [choice, w, lines])
			var gone := y.modules.filter(func(m): return m["state"] == "plan"); broken += gone.size(); check(not y.storm() and gone.size() <= 1 and (choice == "voll" or gone.is_empty()) and y.connected(y.built()) and has(made, "Der Staubsturm"), "%s: %s" % [choice, made]); y.gifts = 0
			for m in gone: check(m["again"] and y.price(m["uid"]) == int(Mars.TYPES[m["type"]]["cost"] * 0.5), "Ersatz kostet %d" % y.price(m["uid"]))
	check(broken in range(2, 11), "Kaputt nach dem Sturm: %d von 12" % broken); print("  Weitergearbeitet: %d von 12 Städten verlieren ein Modul" % broken); verdict("MARS STURM")

## Alle eigenen Werte überstehen das Speichern, ältere Stände ohne sie laden weiter.
func t_mars_speichern() -> void:
	var c := round_with_city("forschung"); var y := city(c, LAB); put(y, ["kuppel", 2, 2], "bereit"); y.hit_window(c, 0); y.solve(c, "voll"); y.dilemma_state = "voll"; y.search = 0.4; y.growth = 0.5; y.finished = [["forschung", 8]]
	var e := again(c); var z: Mars = e.team.projects["mars"]; check(JSON.stringify(z.to_dict()) == JSON.stringify(y.to_dict()), "Nach dem Laden anders:\n%s\n%s" % [z.to_dict(), y.to_dict()])
	check(z.founded is int and z.window_week is int and z.storm_left is int and z.window_hit(e) and z.storm_factor() == 2.0 and z.search == 0.4 and z.open() and Parts.special.has("r5"), "Falsche Werte nach dem Laden")
	var old: Dictionary = JSON.parse_string(JSON.stringify(y.to_dict())); for k in ["founded", "window_week", "storm_left", "search", "growth"]: old.erase(k)
	z = Mars.new(); z.from_dict(old); check(z.built().size() == y.built().size() and z.search == 0.0 and z.growth == 0.0 and not z.storm() and not z.window_open(8) and z.next_window(8) == 8, "Alter Stand mit Stadt")
	z = Mars.new(); z.from_dict({}); check(z.modules == [] and z.week(c, {}, [], []) == 0 and z.summary() == [] and z.fusion_rate(c) == 0, "Alter Stand ohne Stadt")
	var plain: Dictionary = c.to_dict(); plain["team"]["projects"].erase("mars"); e = Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(plain))); check(e.week == c.week and e.team.projects["mars"].modules == [], "Runde ohne Marsstadt lädt nicht"); verdict("MARS SPEICHERN")
