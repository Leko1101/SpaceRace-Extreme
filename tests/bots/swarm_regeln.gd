extends "res://tests/bots/helfer.gd"
## Sonnenschwarm: Schatten, wachsende Gruppen, übriger Strom, die drei Richtungen, der Winter, die Kette ohne Leute und das Speichern.
const Swarm = preload("res://scripts/projects/swarm.gd")
const Projects = preload("res://scripts/projects/index.gd")
const FAR := Swarm.RELEASE_FAR

## Je Richtung zwei verschiedene Schwärme in der Reihenfolge, in der die Module ankommen: [Art, Spalte, Reihe]
const PLANS := {
	"forschung": {
		"drei Teleskope": [["spiegel", 3, 0], ["spiegel", 2, 0], ["teleskop", 3, 2], ["spiegel", 4, 0], ["teleskop", 2, 2], ["spiegel", 5, 0], ["teleskop", 5, 2]],
		"mit Labor": [["spiegel", 3, 0], ["spiegel", 2, 0], ["labor", 1, 2], ["spiegel", 4, 0], ["teleskop", 3, 2], ["spiegel", 5, 0], ["teleskop", 5, 2], ["spiegel", 6, 0]]},
	"industrie": {
		"drei Erdsender": [["spiegel", 3, 0], ["spiegel", 2, 0], ["erdsender", 3, 2], ["spiegel", 4, 0], ["erdsender", 2, 2], ["spiegel", 5, 0], ["erdsender", 5, 2]],
		"mit Sender": [["spiegel", 3, 0], ["spiegel", 2, 0], ["sender", 1, 2], ["spiegel", 4, 0], ["erdsender", 3, 2], ["spiegel", 5, 0], ["erdsender", 5, 2], ["spiegel", 6, 0]]},
	"menschen": {
		"zwei Städte": [["spiegel", 3, 0], ["lichtstadt", 3, 2], ["spiegel", 2, 0], ["lichtstadt", 2, 2], ["wohnen", 5, 2], ["wohnen", 6, 3], ["wohnen", 0, 2]],
		"drei Städte": [["spiegel", 3, 0], ["lichtstadt", 3, 2], ["spiegel", 2, 0], ["lichtstadt", 2, 2], ["spiegel", 4, 0], ["lichtstadt", 5, 2], ["wohnen", 0, 2]]},
}

## Eine Runde, in der ihr den Sonnenschwarm über die Wahl der Route begonnen habt.
func round_with_swarm(kind: String) -> Campaign:
	var had: Dictionary = Parts.playable.duplicate()
	for k in Projects.future: Parts.playable[k] = k == "swarm"
	var c := with_base("ebene"); c.decide(); c.team.station.project = {}; c.team.base.project = {}; c.team.base.finished = [["forschung", 1]]
	for guard in 5:
		c.agree(0); c.agree(1); c.next_week()
		if c.plan["stage"] == "route": break
		c.decide(); c.team.station.project = {}
	check(c.plan["stage"] == "route" and c.choices() == ["swarm"], "Der Schwarm steht nicht zur Wahl: %s" % c.plan)
	for what in ["swarm", kind]: for p in 2: c.vote(p, what)
	c.team.money = 9000; Parts.playable = had
	return c

func put(y: Swarm, l: Array, state := "gebaut") -> String:
	var uid := y.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen geht nicht: %s, %s" % [l, y.place_problem("", Vector2i(l[1], l[2]))])
	if uid != "": y.find(uid)["state"] = state
	return uid

func bare(kind := "forschung", list := []) -> Swarm:
	var y := Swarm.new(); y.start(Campaign.new(1), kind, 0)
	for l in list: put(y, l)
	return y

func again(c: Campaign) -> Campaign:
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); return e

func has(list: Array, text: String) -> bool: return list.any(func(l: Array) -> bool: return text in "%s: %s" % [l[0], l[1]])

## Dieselben Spiegel, andere Form: nebeneinander volles Licht, hintereinander immer weniger.
func t_swarm_schatten() -> void:
	var wide := bare("forschung", [["spiegel", 0, 0], ["spiegel", 1, 0], ["spiegel", 2, 0], ["spiegel", 3, 0]]); var deep := bare("forschung", [["spiegel", 0, 0], ["spiegel", 0, 1], ["spiegel", 0, 2], ["spiegel", 0, 3]])
	var a := wide.measure(wide.built()); var b := deep.measure(deep.built()); check(a["strom"] == 2 + 4 + 5 + 6 + 7, "Nebeneinander: %d Strom" % a["strom"]); check(b["strom"] == 2 + 4 + 3 + 1 + 0, "Hintereinander: %d Strom" % b["strom"])
	check("Im Schatten: 1 Modul näher" in b["notes"]["s2"][0] and "3 Module" in b["notes"]["s4"][0] and a["notes"].get("s2", []) == [], "Hinweise: %s" % b["notes"])
	# Auch andere Module werfen Schatten, aber nur auf Spiegel hinter sich. Der Rand ist keiner
	var y := bare("forschung", [["labor", 2, 0], ["spiegel", 2, 2], ["spiegel", 3, 0]]); check(is_equal_approx(y.light_at(y.built(), Vector2i(2, 2)), 0.6) and y.light_at(y.built(), Vector2i(3, 0)) == 1.0, "Schatten eines Labors"); y.find("s1")["y"] = 3; check(y.light_at(y.built(), Vector2i(2, 2)) == 1.0, "Schatten von hinten")
	check(y.walk(Vector2i(6, 0), Vector2i.RIGHT) == Vector2i(0, 0) and y.around([{"uid": "a", "x": 6, "y": 1}], {"x": 0, "y": 1}).size() == 1, "Der Rand trennt"); check(a["spin"] == 0.0 and y.connected(y.built()), "Etwas dreht sich oder hängt lose")
	# Nah an der Sonne ausgesetzt: bis doppelt so viel Licht. Verlorene Spiegel fehlen
	y = bare("forschung", [["spiegel", 3, 0]]); y.find("s1")["close"] = 1.0; check(y.measure(y.built())["strom"] == 10, "Ganz nah: %d" % y.measure(y.built())["strom"]); y.find("s1")["whole"] = 0.5; check(y.measure(y.built())["strom"] == 6 and y.mirrors() == 5, "Halb verglüht: %d" % y.mirrors())
	verdict("SWARM SCHATTEN")

## Jede Gruppe ist viermal so groß wie die davor, egal wie sie ankommt, und bleibt es beim Versetzen.
func t_swarm_wachstum() -> void:
	var c := round_with_swarm("industrie"); var y: Swarm = c.team.projects["swarm"]; var totals := []; var steps := []
	for i in 9:
		var next := y.batch(); check(c.add_module(i % 2, "spiegel", Vector2i(i % 7, int(i / 7.0) * 2), y) == "" and c.build_module(i % 2, "s%d" % (i + 1)) == "", "Gruppe %d" % i); y.gifts = 9; var before := y.mirrors()
		if i == 3: c.settle(0, "s4")
		else: check(str(next) in y.release(c, i % 2, "s%d" % (i + 1), FAR) and y.release(c, 0, "s%d" % (i + 1), FAR) == "", "Aussetzen %d" % i)
		check(y.mirrors() == before + next, "Gruppe %d: %d und %d" % [i, before, y.mirrors()]); totals.append(y.mirrors()); steps.append(y.mirror_power([y.find("s%d" % (i + 1))] + [], y.find("s%d" % (i + 1))))
	check(totals.slice(0, 7) == [10, 50, 210, 850, 3410, 13650, 54610] and totals[8] == totals[7] + 40960, "Spiegel: %s" % [totals]); check(range(9).map(func(i): return y.step_of(y.built(), y.find("s%d" % (i + 1)))) == [0, 1, 2, 3, 4, 5, 6, 6, 6], "Stufen")
	var many := y.mirrors(); check(c.move_module(0, "s7", Vector2i(3, 3)) == "" and y.mirrors() == many and y.step_of(y.built(), y.find("s7")) == 6, "Versetzen ändert die Größe"); print("  Spiegel nach jeder Gruppe: ", totals)
	# Eine eingezeichnete Gruppe zeigt schon, was sie bringen wird
	y = bare("forschung", [["spiegel", 0, 0]]); put(y, ["spiegel", 1, 0], "plan"); check(y.measure(y.modules)["strom"] == 2 + 4 + 5 and y.mirrors() == 10, "Vorschau: %d" % y.measure(y.modules)["strom"]); verdict("SWARM WACHSTUM")

## Übriger Strom geht an genau ein Modul: Teleskop vor Erdsender vor Stadt vor Sender. Ein dunkles nutzt nichts.
func t_swarm_rest() -> void:
	var y := bare("industrie", [["spiegel", 0, 0], ["spiegel", 1, 0], ["sender", 3, 2]]); var m := y.measure(y.built()); check(m["frei"] == 8 and m["geld"] == 200 + 8 * 8 and m["rest"] == ["s3", "geld", 64], "Sender: %s" % m)
	put(y, ["spiegel", 2, 0]); put(y, ["erdsender", 5, 2]); m = y.measure(y.built()); check(m["frei"] == 6 and m["geld"] == 620 + 6 * 20 and m["rest"][0] == "s5" and "6 Strom übrig: +120 €" in m["notes"]["s5"], "Erdsender: %s" % m)
	put(y, ["wohnen", 1, 2]); check(y.measure(y.built())["geld"] == 620 + 5 * 20, "Wer Strom braucht, nimmt ihn vom Rest"); y.find("s2")["y"] = 1; y.find("s2")["x"] = 0; check(y.measure(y.built())["geld"] == 620 + 3 * 20, "Schatten kostet keinen Rest: %d" % y.measure(y.built())["geld"])
	y = bare("forschung", [["teleskop", 3, 2]]); m = y.measure(y.built()); check(m["dark"] == ["s1"] and m["wissen"] == 0 and m["rest"] == [], "Dunkles Teleskop: %s" % m); y = bare(); check(y.measure(y.built())["rest"] == [] and y.measure(y.built())["frei"] == 2, "Nur die Sammelstation")
	# Wo niemand arbeitet, bringt auch der Rest weniger
	var c := round_with_swarm("forschung"); y = c.team.projects["swarm"]; for l in [["spiegel", 0, 0], ["spiegel", 1, 0], ["teleskop", 3, 2]]: put(y, l)
	var full := y.measure(y.built()); m = y.measure(y.built(), {}, c.team.crew); check(full["wissen"] == 46 and m["wissen"] == roundi(46 * 0.4), "Ohne Leute: %d statt %d" % [m["wissen"], full["wissen"]]); verdict("SWARM REST")

## Von der Wahl der Route bis zum Abschluss: jede Richtung mit zwei verschiedenen Schwärmen, abwechselnd gebaut und ausgesetzt.
func t_swarm_richtungen() -> void:
	for kind in PLANS:
		for title in PLANS[kind]:
			var c := round_with_swarm(kind); var y: Swarm = c.team.projects["swarm"]; var plan: Array = PLANS[kind][title]; var where := "%s, %s" % [kind, title]; var money := 0; var hires: int = c.team.crew.hires; var science: int = c.team.wissen
			check(y.kind == kind and y.busy() and y.ship_part(c) == {} and y.remove_problem("s0") != "" and y.place_problem("s0", Vector2i(0, 0)) != "", "%s: kein Baubeginn" % where)
			for i in plan.size():
				var uid := "s%d" % (i + 1); check(y.finished.is_empty(), "%s: nach %d Modulen fertig" % [where, i])
				check(c.add_module(i % 2, plan[i][0], Vector2i(plan[i][1], plan[i][2]), y) == "" and c.build_module(i % 2, uid) == "" and y.approach(uid) == 0, "%s: %s passt nicht" % [where, plan[i]]); money = c.team.money; check(y.release(c, i % 2, uid, FAR) != "", "%s: Aussetzen von %s" % [where, uid])
			var pay: Dictionary = Swarm.PROJECTS[kind]["pay"]
			check(y.finished == [[kind, c.week]] and not y.busy(), "%s nicht fertig: %s" % [where, y.checklist(y.built())])
			check(c.team.money == money + pay.get("geld", 0) and c.team.crew.hires == hires + pay.get("leute", 0) and c.team.wissen == science + pay.get("wissen", 0), "%s: falsche Belohnung" % where); check(y.ship_part(c)["energie"] == (3 if y.mirrors() >= Swarm.SHIP_MIRRORS else 2), "%s: Schiff %s" % [where, y.ship_part(c)])
			check(y.dilemma_state == "wartet", "%s: Kein Winter" % where); c.agree(0); c.agree(1); c.next_week()
			if c.plan["stage"] == "leute": c.hire(c.plan["turns"][0], c.team.crew.leftover()[0])
			check(c.plan["stage"] == "zwickmuehle_swarm", "%s: Am Montag fragt %s" % [where, c.plan["stage"]]); for p in 2: c.vote(p, "geben")
			check(c.plan["stage"] == Swarm.CHAIN_STAGE and c.choices() == ["treibstoff", "bauteile", "schmuck"], "%s: Keine Frage nach der Kette: %s" % [where, c.plan]); for p in 2: c.vote(p, "bauteile")
			check(y.chain_alone() == "bauteile" and y.lent == 2 and y.ask_again() == "" and y.ask_again() != "" and y.chain_alone() == "bauteile", "%s: Kette %s" % [where, y.free_chain]); print("  %s: %d Module, %s" % [where, plan.size(), y.summary()])
	# Lauter Spiegel im Schatten reichen nicht: Die Form entscheidet
	var y := bare("industrie"); for l in PLANS["industrie"]["drei Erdsender"]: put(y, [l[0], 6, int(l[1]) - 2] if l[0] == "spiegel" else l)
	check(not y.complete(), "Auch ein Turm aus Spiegeln genügt"); verdict("SWARM RICHTUNGEN")

## Der Winter: zwei Wochen kein Ertrag, dafür sofort Geld und jemand für die Besatzung, oder zwei geschenkte Module.
func t_swarm_winter() -> void:
	var c := round_with_swarm("industrie"); var y: Swarm = c.team.projects["swarm"]; for l in PLANS["industrie"]["mit Sender"]: put(y, l)
	var plain: int = y.measure(y.built(), {}, c.team.crew)["geld"]; var money: int = c.team.money; var hires: int = c.team.crew.hires; y.dilemma_state = "geben"; y.solve(c, "geben"); check(c.team.money == money + 1500 and c.team.crew.hires == hires + 1 and y.gifts == 0, "Geben")
	for w in 3: var lines: Array = []; var got := y.week(c, {}, lines, []); check(got == 0 and (has(lines, "Strom für den Winter") if w < 2 else lines == [["Sonnenschwarm", plain]]), "Woche %d: %s" % [w, lines])
	y.solve(c, "behalten"); put(y, ["wohnen", 0, 3], "plan"); money = c.team.money; check(y.gifts == 2 and c.build_module(0, y.modules[-1]["uid"]) == "" and c.team.money == money and y.gifts == 1, "Behalten"); verdict("SWARM WINTER")

## Alle eigenen Werte überstehen das Speichern, ältere Stände ohne sie laden weiter.
func t_swarm_speichern() -> void:
	var c := round_with_swarm("forschung"); var y: Swarm = c.team.projects["swarm"]; for l in PLANS["forschung"]["mit Labor"]: put(y, l)
	y.find("s2")["close"] = 0.7; y.find("s4")["whole"] = 0.9; put(y, ["spiegel", 0, 0], "bereit"); y.lent = 1; y.free_chain = "schmuck"; y.rethink = true; y.finished = [["forschung", 8]]
	var e := again(c); var z: Swarm = e.team.projects["swarm"]; check(JSON.stringify(z.to_dict()) == JSON.stringify(y.to_dict()), "Nach dem Laden anders"); check(z.mirrors() == y.mirrors() and z.mirrors() == 10 + 40 + 144 + 640 + 2560 and z.measure(z.built()) == y.measure(y.built()) and z.lent is int and z.chain_alone() == "schmuck" and Parts.special.has("s9"), "Werte nach dem Laden: %d" % z.mirrors())
	var old: Dictionary = JSON.parse_string(JSON.stringify(y.to_dict())); for k in ["lent", "free_chain", "rethink"]: old.erase(k)
	for m in old["modules"]: m.erase("close"); m.erase("whole")
	z = Swarm.new(); z.from_dict(old); check(z.mirrors() == 3410 and z.lent == 0 and z.chain_alone() == "", "Alter Stand mit Schwarm"); z = Swarm.new(); z.from_dict({}); check(z.modules == [] and z.week(c, {}, [], []) == 0 and z.summary() == [], "Alter Stand ohne Schwarm")
	var plain: Dictionary = c.to_dict(); plain["team"]["projects"].erase("swarm"); e = Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(plain))); check(e.week == c.week and e.team.projects["swarm"].modules == [], "Runde ohne Schwarm lädt nicht"); verdict("SWARM SPEICHERN")
