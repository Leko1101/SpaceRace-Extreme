extends "res://tests/bots/helfer.gd"
## Forschung in den Zweigen der Richtungen: Öffnen, Sperren, Preise, was jede bringt, und Spielstände.
const Kinds := ["forschung", "industrie", "menschen"]

## Runde mit laufendem Projekt dieser Richtung, vollem Konto und den genannten Forschungen.
func lab(kind: String, known := []) -> Campaign:
	Parts.moon = true; var c := Campaign.new(21); c.decide()
	for id in ["s_space", "s_orbit"]: c.find(id)["done"] = 1
	c.next_week()
	if kind != "": c.decide(kind)
	c.team.money = 90000; c.team.wissen = 900
	for id in known: c.team.levels[id] = 1
	return c

func names(kind: String) -> Array: return Parts.RESEARCH.filter(func(r: Dictionary) -> bool: return r.get("branch", "") == kind)

## Speichern und Laden wie im Spiel.
func again(c: Campaign) -> Campaign:
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); Parts.special.clear(); var out := Campaign.new(1); out.from_dict(d); return out

func t_forschung() -> void:
	# Die alten 25 stehen vorn und unverändert, damit Zeiger und alte Stände passen. Zweige dürfen nie verschenkt werden
	check(Parts.RESEARCH.size() == 31 and Parts.RESEARCH.slice(0, 25).all(func(r: Dictionary) -> bool: return not r.has("branch")), "Reihenfolge der Forschungen")
	check(Parts.RESEARCH.slice(25).all(func(r: Dictionary) -> bool: return r["branch"] in Kinds and not r.has("part")), "Zweige unvollständig oder verschenkbar")
	for k in Kinds: check(names(k).size() == 2, "%s hat %d Forschungen" % [k, names(k).size()])
	var none := lab(""); check(none.progs[0].branches().is_empty(), "Zweig ohne Projekt offen")
	for r in Parts.RESEARCH: check((none.progs[0].research_problem(r) != "") == r.has("branch"), "Sperre ohne Projekt: %s" % r["id"])
	for k in Kinds:
		var c := lab(k); var p := c.progs[0]; check(p.branches() == [k], "Offen bei %s: %s" % [k, p.branches()])
		for r in Parts.RESEARCH.slice(25):
			var problem := p.research_problem(r); check(("Richtung" in problem) == (r["branch"] != k), "%s bei %s: %s" % [r["id"], k, problem])
		# Nach dem Projekt und nach dem Laden bleibt der Zweig offen, eine zweite Richtung kommt dazu
		c.team.station.finished = [[k, 3]]; c.team.station.project = {}; c.team.station.start(c, Kinds[(Kinds.find(k) + 1) % 3], 0)
		check(p.branches().size() == 2 and again(c).progs[1].branches().size() == 2, "Zwei Richtungen: %s" % [p.branches()])
	var xl := lab("menschen"); check("Große Kapsel" in xl.progs[0].research_problem(Parts.research("kapsel_xl")), "Reisekapsel ohne Große Kapsel"); xl.team.levels["kapsel_l"] = 1; check(xl.progs[0].research_problem(Parts.research("kapsel_xl")) == "", "Reisekapsel bleibt gesperrt")
	verdict("FORSCHUNG")

func t_forschung_wirkung() -> void:
	# Prototypen: ein fremdes Teil je Rakete, Landebeine und Luna nie, Teile anderer Zweige auch nicht
	var c := lab("forschung"); var p := c.progs[0]; var top := ["kapsel", "schirm"]
	p.stack = top + ["tank_l", "merkur"]; check("nicht erforscht" in p.launch_problem(), "Tank L ohne Forschung: %s" % p.launch_problem())
	check(c.buy(0, Parts.research("prototyp")) and p.launch_problem() == "" and p.has_part("tank_l") and not c.team.has_part("tank_l"), "Prototyp fliegt nicht: %s" % p.launch_problem())
	p.stack = top + ["tank_l", "wespe", "trenner", "tank_m", "merkur"]; check("Nur ein Prototyp" in p.launch_problem(), "Zwei Prototypen: %s" % p.launch_problem())
	p.stack = top + ["tank_l", "tank_l", "merkur"]; check("zweimal Tank L" in p.launch_problem(), "Zweimal derselbe: %s" % p.launch_problem())
	for id in ["beine", "luna", "kapsel_xl", "modul"]: check(not p.has_part(id), "%s als Prototyp" % id)
	p.stack = top + ["tank_l", "merkur"]; var l := again(c); check(l.progs[0].stack == p.stack and l.progs[0].launch_problem() == "" and l.team.level("prototyp") == 1, "Prototyp nach dem Laden: %s" % [l.progs[0].stack])
	# Eigenbau: Teile billiger in Geld, teurer in Wissen, alles andere gleich
	c = lab("forschung", ["eigenbau"]); p = c.progs[0]; c.events.clear()
	check(c.price(p.offer(Parts.research("tank_l"))) == [2660, 68] and c.price(p.offer(Parts.research("booster"))) == [210, 0], "Eigenbau: %s" % [c.price(p.offer(Parts.research("tank_l")))])
	for id in ["schub", "rampe", "kapsel_xl"]: check(p.offer(Parts.research(id)) == Parts.research(id), "Eigenbau ändert %s" % id)
	check(c.buy(1, p.offer(Parts.research("tank_l"))) and c.team.money == 87340 and c.team.wissen == 832 and c.price(p.offer(Parts.research("tank_l"))).is_empty(), "Kauf mit Eigenbau: %d €, %d" % [c.team.money, c.team.wissen])
	# Industrie: Bauteile zurück, dort wo das Modul steht. Ohne Forschung bringt derselbe Flug nichts
	var freight := {"dock_station": true, "dock_netz": true}; var module := {"dock_station": true, "dock_module": "m1"}; var down := {"module_down": "l1"}
	for known in [[], ["serienbau", "container"]]:
		c = lab("industrie", known); p = c.progs[0]; var on := int(not known.is_empty()); p.settle_flight(0.0, freight); check(c.team.goods["bauteile"] == 2 * on, "Container %s: %s" % [known, c.team.goods])
		p.settle_flight(0.0, module); check(c.team.goods["bauteile"] == 3 * on and c.team.base.goods["bauteile"] == 0, "Serienbau an der Station %s: %s" % [known, c.team.goods]); p.settle_flight(0.0, down); check(c.team.base.goods["bauteile"] == on and c.team.goods["bauteile"] == 3 * on, "Serienbau auf dem Mond %s" % [known])
		p.settle_flight(0.0, {"ring_module": "h1", "dock_hotel": true}); check(c.team.goods["bauteile"] == 4 * on and c.team.base.goods["bauteile"] == on, "Serienbau am Hotel %s: %s" % [known, c.team.goods])
		check(p.settle_flight(0.0, {}).is_empty(), "Zeilen ohne Lieferung")
	check(again(c).team.goods["bauteile"] == 4, "Bauteile nach dem Laden")
	# Menschen: Unterricht nur für Leute in Modulen, nur beim Andocken
	c = lab("menschen", ["bordschule"]); p = c.progs[0]; var who: Array = c.team.crew.members; c.team.crew.jobs[who[0]] = "m1"; c.team.crew.jobs[who[1]] = "flug0"; c.team.crew.jobs[who[2]] = ""
	c.team.crew.jobs[who[3]] = "l2"; p.settle_flight(0.0, {"orbit": true}); check(c.team.crew.xp[who[0]]["modul"] == 0, "Unterricht ohne Andocken")
	var lines := p.settle_flight(0.0, module); check(who.map(func(id: String) -> int: return c.team.crew.xp[id]["modul"]) == [1, 0, 0, 1] and lines[-1][1] == "2 Leute lernen dazu", "Unterricht: %s %s" % [c.team.crew.xp, lines])
	p.settle_flight(0.0, freight); check(c.team.crew.waiting(who[0]) == "modul" and again(c).team.crew.xp[who[0]]["modul"] == 2, "Zwei Besuche reichen nicht für eine Verbesserung")
	# Reisekapsel: zählt als Große Kapsel, mehr Geld, mehr Gewicht, bleibt im Bauplan
	c = lab("menschen", ["kapsel_l", "kapsel_xl"]); p = c.progs[0]; p.stack = ["kapsel_xl", "schirm", "tank_m", "merkur"]; check(p.launch_problem() == "" and again(c).progs[0].stack[0] == "kapsel_xl", "Reisekapsel im Bauplan: %s" % p.launch_problem())
	var s := Ship.new(p.stack, c.team.levels); check(s.crewed() and s.free_seats() == 5 and absf(s.luck() - 0.2) < 0.001, "Reisekapsel: %d Plätze, %.2f" % [s.free_seats(), s.luck()])
	verdict("FORSCHUNG WIRKUNG")

## Stände von früher kennen die Zweige nicht und haben vielleicht schon Projekte hinter sich.
func t_forschung_alt() -> void:
	var c := lab("industrie"); c.team.station.finished = [["menschen", 2]]; var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	for r in Parts.RESEARCH.slice(25): check(not d["team"]["levels"].has(r["id"]), "Zweig steht ungekauft im Stand")
	var l := again(c); check(l.progs[0].branches() == ["menschen", "industrie"] and Parts.RESEARCH.slice(25).all(func(r: Dictionary) -> bool: return l.team.level(r["id"]) == 0), "Alter Stand: %s" % [l.progs[0].branches()])
	d["team"]["station"].erase("kind"); d["team"]["station"]["finished"] = []
	var o := Campaign.new(1); o.from_dict(d); check(o.progs[0].branches() == ["industrie"], "Stand ohne Richtung neben dem Projekt: %s" % [o.progs[0].branches()])
	verdict("FORSCHUNG ALT")
