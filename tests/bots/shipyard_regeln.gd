extends "res://tests/bots/helfer.gd"
## Raumwerft: das Baudock, die drei Richtungen, der Rumpf, die Asteroiden, der Start von der Werft und das Speichern.
const Shipyard = preload("res://scripts/projects/shipyard.gd")
const Projects = preload("res://scripts/projects/index.gd")

## Je Richtung zwei verschiedene Werften in der Reihenfolge, in der die Module ankommen: [Art, Spalte, Reihe]
const PLANS := {
	"forschung": {
		"mit Labor": [["solar", 0, 3], ["pruefstand", 1, 3], ["dock", 2, 3], ["labor", 0, 1], ["pruefstand", 1, 4], ["solar", 2, 4]],
		"drei Prüfstände": [["pruefstand", 0, 1], ["solar", 0, 3], ["dock", 1, 1], ["pruefstand", 0, 0], ["pruefstand", 1, 3], ["solar", 1, 4]]},
	"industrie": {
		"mit Kran": [["dock", 0, 3], ["kran", 0, 1], ["solar", 1, 2], ["giesserei", 1, 1], ["giesserei", 0, 0], ["solar", 0, 4], ["schmelze", 1, 0]],
		"drei Gießereien": [["giesserei", 0, 3], ["solar", 1, 3], ["dock", 0, 4], ["giesserei", 0, 1], ["giesserei", 1, 1], ["solar", 0, 0]]},
	"menschen": {
		"mit Wohnen": [["kabinen", 0, 1], ["kabinen", 1, 1], ["solar", 0, 3], ["wohnen", 0, 0], ["wohnen", 1, 0], ["wohnen", 2, 0]],
		"mit Dock und Kran": [["kabinen", 0, 1], ["solar", 0, 3], ["kabinen", 1, 1], ["solar", 1, 3], ["kran", 2, 3], ["wohnen", 0, 0], ["wohnen", 1, 0], ["wohnen", 2, 0]]},
}
## Eine Werft mit Kran und Schmelze, die Strom für beide hat.
const WORKS := [["solar", 0, 3], ["kran", 0, 1], ["schmelze", 1, 1]]

func yard(list: Array, kind := "industrie", c = null) -> Shipyard:
	var y: Shipyard = Shipyard.new() if c == null else c.team.projects["shipyard"]
	y.start(c if c != null else Campaign.new(1), kind, 0)
	for l in list:
		var uid := y.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen geht nicht: %s, %s" % [l, y.place_problem("", Vector2i(l[1], l[2]))])
		if uid != "": y.find(uid)["state"] = "gebaut"
	return y

func line(y: Shipyard, key: String) -> Array:
	return y.checklist(y.built()).filter(func(r): return r[0] == key)[0]

## Eine Runde, in der ihr die Raumwerft über die Wahl der Route begonnen habt. Danach steht Parts.playable wieder wie vorher.
func round_with_yard(kind: String) -> Campaign:
	var had: Dictionary = Parts.playable.duplicate()
	for k in Projects.future: Parts.playable[k] = k == "shipyard"
	var c := with_base("ebene"); c.decide(); c.team.station.project = {}; c.team.base.project = {}; c.team.base.finished = [["forschung", 1]]
	for guard in 5:
		c.agree(0); c.agree(1); c.next_week()
		if c.plan["stage"] == "route": break
		c.decide(); c.team.station.project = {}
	check(c.plan["stage"] == "route" and c.choices() == ["shipyard"], "Die Raumwerft steht nicht zur Wahl: %s" % c.plan)
	for what in ["shipyard", kind]: for p in 2: c.vote(p, what)
	c.team.money = 9000; Parts.playable = had
	return c

func again(c: Campaign) -> Campaign:
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	return e

## Das Baudock: Ein Feld am Rand darf fehlen, eins in der Mitte nicht. Ohne Platz für einen Rumpf ist keine Werft fertig.
func t_werft_baudock() -> void:
	var y := yard([]); check(y.hull_cells().size() == 6 and y.hull_bay(y.built()).size() == 6 and y.hull_fits(y.built()), "Leeres Baudock: %s" % [y.hull_bay(y.built())])
	check(not y.complete() and line(y, "bucht") == ["bucht", 6, 5, true] and not y.half(), "Leere Werft: %s" % [y.checklist(y.built())])
	y = yard([["solar", 1, 2]]); check(y.hull_fits(y.built()) and y.measure(y.built())["bucht"] == 5 and y.hull_blocks(y.built()).size() == 1, "Ein Feld am Rand stört schon")
	y = yard([["solar", 1, 2], ["solar", 2, 2]]); var m := y.measure(y.built()); check(not y.hull_fits(y.built()) and m["bucht"] == 4 and not m["passt"] and y.hull_rate() == 0.0, "Zwei Felder stören nicht")
	check(m["notes"]["y1"].any(func(t): return "Baudock" in t) and m["spin"] == 0.0 and y.basics.contains(str(Shipyard.HULL_LENGTH)), "Kein Grund genannt: %s" % m["notes"])
	# Dieselbe Werft, einmal frei und einmal mit einem Modul mitten im Dock
	for kind in PLANS:
		var plan: Array = PLANS[kind][PLANS[kind].keys()[0]]; y = yard(plan, kind); check(y.complete(), "%s nicht fertig: %s" % [kind, y.checklist(y.built())])
		y = yard(plan + [["solar", 2, 1], ["solar", 3, 1], ["solar", 3, 2]] if y.at(Vector2i(1, 1)) != {} else plan + [["solar", 1, 1], ["solar", 2, 1], ["solar", 3, 1], ["solar", 3, 2]], kind)
		check(not y.complete() and not line(y, "bucht")[3], "%s: Mitten im Baudock steht ein Modul, trotzdem fertig" % kind); y.find(y.modules[-1]["uid"])["y"] = 0; check(line(y, "bucht")[3], "%s: Nach dem Umzug noch verstellt" % kind)
	verdict("WERFT BAUDOCK")

## Von der Wahl der Route bis zum Abschluss: jede Richtung mit zwei verschiedenen Werften, abwechselnd gebaut und angedockt.
func t_werft_richtungen() -> void:
	for kind in PLANS:
		for title in PLANS[kind]:
			var c := round_with_yard(kind); var y: Shipyard = c.team.projects["shipyard"]; var plan: Array = PLANS[kind][title]; var where := "%s, %s" % [kind, title]
			check(y.kind == kind and y.built().size() == 1 and y.busy() and not c.idle(), "%s: kein Baubeginn" % where); check(y.ship_part(c) == {} and not y.engine_earned() and y.orbit_start_problem(c) != "", "%s: Lohn vor dem Abschluss" % where)
			var money := 0; var hires: int = c.team.crew.hires; var science: int = c.team.wissen
			for i in plan.size():
				var uid := "y%d" % (i + 1); check(y.finished.is_empty(), "%s: nach %d Modulen fertig" % [where, i])
				check(c.add_module(i % 2, plan[i][0], Vector2i(plan[i][1], plan[i][2]), y) == "" and c.build_module(i % 2, uid) == "" and y.approach(uid) >= 0, "%s: Bau von %s, Weg %d" % [where, plan[i], y.approach(uid)])
				money = c.team.money; c.dock_module(i % 2, uid)
			check(y.finished == [[kind, c.week]] and y.project.is_empty() and not y.busy(), "%s nicht fertig: %s" % [where, y.checklist(y.built())])
			check(c.team.money == money + Shipyard.PROJECTS[kind]["pay"].get("geld", 0) and c.team.crew.hires == hires + Shipyard.PROJECTS[kind]["pay"].get("leute", 0) and c.team.wissen == science + Shipyard.PROJECTS[kind]["pay"].get("wissen", 0), "%s: falsche Belohnung" % where)
			check(y.engine_earned() == (kind == "forschung") and y.ship_part(c) == {"rumpf": 1}, "%s: Triebwerk %s, Schiff %s" % [where, y.engine_earned(), y.ship_part(c)])
			check(y.dilemma_state == "wartet", "%s: Der Asteroid meldet sich nicht" % where)
			c.agree(0); c.agree(1); c.next_week()
			if c.plan["stage"] == "leute": c.hire(c.plan["turns"][0], c.team.crew.leftover()[0])
			check(c.plan["stage"] == "zwickmuehle_shipyard", "%s: Am Montag fragt %s" % [where, c.plan["stage"]]); c.decide(); check(y.dilemma_state == "fangen" and not c.asking(), "%s: Die Besprechung hängt" % where)
			print("  %s: %d Module, %s" % [where, plan.size(), y.summary()])
	verdict("WERFT RICHTUNGEN")

## Ein Rumpf dauert zwei Wochen. Mit Leuten im Kran geht es schneller, und was übrig ist, zählt schon für den nächsten.
func t_werft_rumpf() -> void:
	var c := round_with_yard("industrie"); var y := yard(WORKS, "industrie", c); y.finished = [["industrie", 1]]; y.project = {}
	var crane: String = y.built().filter(func(m): return m["type"] == "kran")[0]["uid"]
	check(y.hull_rate() == 0.5 and y.hull_rate({crane: "mara"}) == 0.75, "Tempo ohne und mit Kran: %s, %s" % [y.hull_rate(), y.hull_rate({crane: "mara"})])
	for run in [[{}, [0, 1, 1, 2, 2, 3]], [{crane: c.team.crew.members[0]}, [0, 1, 2, 3, 3, 4]]]:
		y.hull = 0.0; y.hulls = 0; var got: Array = []; var told := 0
		for w in 6:
			var made: Array = []; y.week(c, run[0], [], made); got.append(y.hulls); told += made.size(); check(y.hull >= 0.0 and y.hull < 1.0, "Rumpf bei %s" % y.hull)
		check(got == run[1] and told == y.hulls, "Rümpfe je Woche mit %s: %s, gemeldet %d" % [run[0], got, told])
	check(y.ship_part(c) == {"rumpf": Shipyard.SHIP_HULL} and "4 Rümpfe" in y.summary()[0], "Schiff %s, Bilanz %s" % [y.ship_part(c), y.summary()])
	# Steht etwas im Weg oder fehlt der Strom, hilft auch der Kran nicht
	var was := y.hull; for l in [[2, 1], [3, 1], [3, 2]]: y.find(y.add("solar", Vector2i(l[0], l[1])))["state"] = "gebaut"
	y.week(c, {}, [], []); check(y.hull == was and y.hull_rate({crane: "mara"}) == 0.0, "Im verstellten Dock wächst ein Rumpf")
	y = yard([["schmelze", 0, 1], ["kran", 0, 3]]); check(y.hull_rate({"y2": "mara"}) == 0.5, "Ein Kran ohne Strom hilft"); check(yard([]).hull_rate() == 0.5 and Shipyard.new().hull_rate() == 0.0, "Leere Werft")
	verdict("WERFT RUMPF")

## Asteroiden: jeder nur einmal, der seltene nur in seiner Woche, Erz nur mit Leuten und nie mehr, als da ist.
func t_werft_erz() -> void:
	var c := round_with_yard("industrie"); var y: Shipyard = c.team.projects["shipyard"]; var sizes := func() -> Array: return y.asteroids(c).map(func(a): return a["size"])
	check(sizes.call() == ["klein", "gross"] and Shipyard.new().asteroids(c) == [], "Zu fangen: %s" % [sizes.call()]); var first: String = y.asteroids(c)[0]["id"]
	check(y.asteroids(c)[0]["seed"] == y.asteroids(c)[0]["seed"] and y.asteroids(c)[0]["seed"] != y.asteroids(c)[1]["seed"], "Formen")
	check(y.bring_in(c, 0, first) != "" and y.bring_in(c, 1, first) == "" and y.ore_left() == 4 and sizes.call() == ["gross"], "Zweimal derselbe Asteroid: %s" % y.ore_left())
	var money: int = c.team.money; y.solve(c, "fangen"); check(sizes.call() == ["gross", "selten"] and c.team.money == money, "Der seltene fehlt"); y.bring_in(c, 1, y.asteroids(c)[1]["id"]); check(c.team.money == money + 1200 and y.ore_left() == 18, "Lohn für den seltenen")
	c.agree(0); c.agree(1); c.next_week(); check(sizes.call() == ["klein", "gross"], "Nächste Woche: %s" % [sizes.call()])
	money = c.team.money; var hires: int = c.team.crew.hires; y.solve(c, "schieben"); check(c.team.money == money + Shipyard.THANKS and c.team.crew.hires == hires + 1 and sizes.call() == ["klein", "gross"], "Wegschieben")
	# Verbrauch
	for l in WORKS: y.find(y.add(l[0], Vector2i(l[1], l[2])))["state"] = "gebaut"
	var smelter: String = y.built()[-1]["uid"]; check(y.ore_rate(c) == 0, "Erz schmilzt ohne Leute"); var who: String = c.team.crew.members[0]; check(c.team.crew.assign(who, smelter, y) == "", "Niemand darf an die Schmelze")
	check(y.ore_rate(c) == Shipyard.SMELTERS["schmelze"] and y.ore_left() == 18, "Schmelze schafft %d" % y.ore_rate(c)); y.ore = 1; check(y.ore_rate(c) == 1 and y.use_ore(5) == 1 and y.use_ore(1) == 0 and y.ore_left() == 0 and y.use_ore(-3) == 0, "Mehr Erz verbraucht als da ist")
	verdict("WERFT ERZ")

## Eine Rakete je Woche startet von der fertigen Werft, egal wer von beiden. Das gilt auch nach dem Laden, und am Montag wieder neu.
func t_werft_start() -> void:
	var c := round_with_yard("menschen"); var y: Shipyard = c.team.projects["shipyard"]
	check(y.use_orbit_start(c) != "" and y.orbit_used == 0, "Start von einer Werft, die es noch nicht gibt")
	for l in PLANS["menschen"]["mit Wohnen"]: c.dock_module(0, y.add(l[0], Vector2i(l[1], l[2])))
	check(y.done() and y.orbit_start_problem(c) == "" and y.orbit_used == 0, "Fragen allein verbraucht den Start"); check(y.use_orbit_start(c) == "" and y.orbit_start_problem(c) != "" and y.use_orbit_start(c) != "" and y.orbit_used == 1, "Zweiter Start in einer Woche")
	var e := again(c); var z: Shipyard = e.team.projects["shipyard"]; check(z.orbit_start_problem(e) != "" and z.done("menschen"), "Nach dem Laden ist der Start wieder frei")
	for k in [c, e]:
		k.agree(0); k.agree(1); k.next_week(); k.decide(); var p: Shipyard = k.team.projects["shipyard"]; check(p.orbit_start_problem(k) == "" and p.use_orbit_start(k) == "" and p.use_orbit_start(k) != "", "Am Montag kein neuer Start")
	verdict("WERFT START")

## Alle eigenen Werte überstehen das Speichern, ältere Stände ohne sie laden weiter.
func t_werft_speichern() -> void:
	var c := round_with_yard("forschung"); var y := yard(WORKS, "forschung", c)
	y.bring_in(c, 0, y.asteroids(c)[1]["id"]); y.solve(c, "fangen"); y.dilemma_state = "fangen"; y.hull = 0.75; y.hulls = 2; y.finished = [["forschung", 8]]; y.use_orbit_start(c)
	var e := again(c); var z: Shipyard = e.team.projects["shipyard"]; check(JSON.stringify(z.to_dict()) == JSON.stringify(y.to_dict()), "Nach dem Laden anders:\n%s\n%s" % [z.to_dict(), y.to_dict()])
	check(z.ore is int and z.hulls is int and z.rare_week is int and z.orbit_week is int and z.orbit_used is int and z.hull == 0.75 and z.engine_earned(), "Falsche Zahlen nach dem Laden")
	check(z.asteroids(e).map(func(a): return a["id"]) == y.asteroids(c).map(func(a): return a["id"]) and z.asteroids(e).size() == 2, "Der gefangene Asteroid ist wieder da: %s" % [z.asteroids(e)]); check(Parts.special.has("y1") or z.ready_modules().is_empty(), "Module fehlen im Katalog")
	var old: Dictionary = JSON.parse_string(JSON.stringify(y.to_dict())); for k in ["ore", "hull", "hulls", "rare_week", "caught", "orbit_week", "orbit_used"]: old.erase(k)
	z = Shipyard.new(); z.from_dict(old); check(z.built().size() == y.built().size() and z.ore == 0 and z.hull == 0.0 and z.hulls == 0 and z.caught == [], "Alter Stand mit Werft")
	z = Shipyard.new(); z.from_dict({}); check(z.modules == [] and z.week(c, {}, [], []) == 0 and z.summary() == [], "Alter Stand ohne Werft")
	var plain: Dictionary = c.to_dict(); plain["team"]["projects"].erase("shipyard"); e = Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(plain))); check(e.week == c.week and e.team.projects["shipyard"].modules == [], "Runde ohne Raumwerft lädt nicht")
	verdict("WERFT SPEICHERN")
