extends "res://tests/bots/helfer.gd"
## Das Sternenschiff: Bauen, Verladen, Vorschau, Start, Spielstände, und wie weit es mit keinem bis vier Zukunftsprojekten kommt.
## Die Zukunftsprojekte sind Attrappen, die nur ship_part() beantworten. Mehr darf das Schiff von ihnen auch nicht wissen.
const Projects = preload("res://scripts/projects/index.gd")
const Goods = preload("res://scripts/goods.gd")
const Schiff = preload("res://scripts/projects/starship.gd")
## Ein Grundriss, bei dem alles arbeitet. Das besondere Modul kommt auf (1, 1).
const PLAN := [["rumpf", 2, 2], ["rumpf", 4, 2], ["wohnen", 3, 1], ["wohnen", 3, 3], ["antrieb", 1, 2], ["antrieb", 5, 2], ["solar", 3, 0], ["solar", 3, 4]]
## So viel tragen die vier Zukunftsprojekte hier bei.
const GIFTS := {"werft": {"rumpf": 3}, "mars": {"antrieb": 3}, "schwarm": {"energie": 3}, "hotel": {"passagiere": 2, "geld": 2000}}

class Attrappe extends "res://scripts/projects/project.gd":
	const PLAYABLE := true
	var gives := {}
	func ship_part(_c) -> Dictionary: return gives if not finished.is_empty() else {}

func next(c) -> Dictionary:
	c.agree(0); c.agree(1); return c.next_week()

func copy(c) -> Campaign:
	var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); return e

## Runde in Woche 9 mit gewählter Richtung. have sind die fertigen Zukunftsprojekte, built heißt: der ganze Grundriss steht.
## Die echten Zukunftsprojekte sind solange aus, sonst käme vor dem Schiff die Wahl der Route.
func with_ship(kind: String, have := [], built := false) -> Campaign:
	for k in Projects.future: Parts.playable[k] = false
	var c := with_base("ebene"); c.team.base.project = {}; c.team.base.finished = [["forschung", 5]]; c.team.money = 50000; c.week = Schiff.OPENS - 1; next(c)
	check(c.plan["stage"] == "schiff" and c.choices() == Schiff.KINDS, "Woche %d fragt nicht nach dem Schiff: %s" % [c.week, c.plan])
	c.vote(0, kind); c.vote(1, kind)
	for k in have:
		var p := Attrappe.new(); p.setup(k, k, "x"); p.gives = GIFTS[k]; p.finished = [["forschung", 8]]; c.team.projects["attrappe_" + k] = p
	if c.asking(): c.decide()
	if built: build(c)
	for g in c.team.goods: c.team.goods[g] = 0
	return c

func ship(c) -> Schiff: return c.team.projects["starship"]

## Baut wie im Editor: einzeichnen und bezahlen.
func build(c) -> void:
	var z := ship(c)
	for m in PLAN + [[z.projects[z.kind]["special"], 1, 1]]:
		var problem: String = c.add_module(0, m[0], Vector2i(m[1], m[2]), z); check(problem == "", "%s lässt sich nicht einzeichnen: %s" % [m, problem])
		var uid: String = z.modules[-1]["uid"]; problem = c.build_module(0, uid); check(problem == "" and z.find(uid)["state"] == "gebaut" and not c.team.is_module(uid), "%s steht nicht: %s" % [m, problem])

## Alle 256 Arten, das Schiff zu beladen, die sparsamste zuerst: [Waren, Ladungen je Teil].
func packings() -> Array:
	var out := range(256).map(func(i): var l := {"rumpf": i & 3, "antrieb": (i >> 2) & 3, "energie": (i >> 4) & 3, "passagiere": i >> 6}; return [Goods.count(Schiff.supplies(l)), l])
	out.sort_custom(func(a, b): return a[0] < b[0]); return out

## So viele Waren braucht dieses Schiff mindestens bis zu einer Stufe. -1 heißt: gar nicht möglich.
func goods_for(c, stage: int, ways: Array) -> int:
	var z := ship(c); var out := -1
	for w in ways:
		z.loads = w[1]
		if z.status(c)["stage"] >= stage: out = w[0]; break
	z.loads = {"rumpf": 0, "antrieb": 0, "energie": 0, "passagiere": 0}
	return out

## Kein, ein, zwei und vier Zukunftsprojekte in jeder Richtung: Mehr Projekte sparen Waren, und keine Richtung ist klar die beste.
func t_sternenschiff() -> void:
	Parts.playable["starship"] = true
	for stage in [2, 3]:
		var sums: Array = Schiff.KINDS.map(func(k): return Schiff.NEED[k][stage].values().reduce(func(a, b): return a + b, 0)); check(sums.min() == sums.max(), "Stufe %d verlangt nicht überall gleich viel: %s" % [stage, sums])
	var ways := packings(); var names := GIFTS.keys(); var total := {}
	for kind in Schiff.KINDS:
		var by_count := {}; var by_set := {}; total[kind] = 0
		var bare := with_ship(kind); var s := ship(bare).status(bare)
		check(s["stage"] == 1 and s["parts"].values().all(func(p): return p["value"] == 1 and p["look"] == "einfach") and s["missing"].size() >= 4, "%s: Das leere Schiff: %s" % [kind, s])
		for set in 16:
			var have: Array = range(4).filter(func(i): return set & (1 << i)).map(func(i): return names[i])
			var c := with_ship(kind, have, true); var z := ship(c); s = z.status(c)
			check(s["next"] == s["stage"] + 1 and not s["missing"].is_empty() and s["stage"] < 3, "%s mit %s ohne Waren: Stufe %d, %s" % [kind, have, s["stage"], s["missing"]])
			var two := goods_for(c, 2, ways); var three := goods_for(c, 3, ways); check(two >= 0 and three > two, "%s mit %s: Stufe 2 braucht %d Waren, Stufe 3 %d" % [kind, have, two, three])
			by_count.get_or_add(have.size(), []).append(three); by_set[set] = three; total[kind] += three
			for i in 4: if set & (1 << i): check(three <= by_set[set - (1 << i)], "%s: %s macht das Schiff schlechter: %d statt %d Waren" % [kind, have, three, by_set[set - (1 << i)]])
			if have.size() in [0, 4]: print("%s, %d Projekte: Stufe 2 mit %d Waren, Stufe 3 mit %d. %s" % [kind, have.size(), two, three, s["parts"].values().map(func(p): return "%s %d" % [p["name"], p["value"]])])
		by_count.sort()
		print("%s, Waren bis Stufe 3 im Schnitt je Zahl der Projekte: %s" % [kind, by_count.keys().map(func(n): return "%d: %.1f" % [n, by_count[n].reduce(func(a, b): return a + b, 0.0) / by_count[n].size()])])
		check(by_count[0][0] > by_count[1].max() and by_count[4][0] < by_count[1].min(), "%s: Projekte helfen kaum: %s" % [kind, by_count])
	print("Summe der Waren über alle 16 Fälle: %s" % total)
	check(total.values().max() <= total.values().min() * 1.1, "Eine Richtung ist klar die beste: %s" % total)
	verdict("STERNENSCHIFF")

## Der Weg im Spiel: Frage ab Woche 9, bauen, verladen, Vorschau, Abschied, Start am Ende von Woche 12.
func t_schiffbau() -> void:
	Parts.playable["starship"] = false; var off := with_base("ebene"); off.team.base.project = {}; off.week = 10; next(off)
	check(off.plan["stage"] != "schiff" and ship(off).question(off).is_empty(), "Ohne PLAYABLE fragt das Schiff"); off.decide(); off.week = 12; next(off)
	check(off.over and ship(off).departed.is_empty() and ship(off).summary().is_empty(), "Ohne PLAYABLE startet das Schiff")
	Parts.playable["starship"] = true
	# Läuft noch ein anderes Projekt, kommt die Frage trotzdem, und das andere läuft weiter
	var both := with_base("ebene"); both.week = 8; check(ship(both).question(both).is_empty(), "Frage vor Woche 9"); next(both)
	check(both.plan["stage"] == "schiff", "Laufendes Projekt hält das Schiff auf: %s" % both.plan); both.decide(); check(not both.team.base.project.is_empty() and not ship(both).busy(), "Das Schiff stört die Mondbasis")
	for kind in Schiff.KINDS:
		var c := with_ship(kind); var z := ship(c); var main: String = {"forschung": "antrieb", "industrie": "rumpf", "menschen": "passagiere"}[kind]
		check(z.kind == kind and z.modules.size() == 1, "%s: Baubeginn" % kind)
		var list: Array = z.modules + [{"uid": "neu", "type": "rumpf", "x": 2, "y": 2, "name": "", "color": 0, "state": "plan"}]
		var p := z.preview(c, {"modules": list}); check(p["changes"] == {"rumpf": [1, 2]} and z.status(c)["parts"]["rumpf"]["value"] == 1, "%s: Vorschau Modul %s" % [kind, p["changes"]])
		build(c); var s := z.status(c); var values := z.measure(z.built())
		check(s["parts"][main]["value"] == 5 and Schiff.PARTS.all(func(k): return k == main or s["parts"][k]["value"] == 3), "%s: Güte nach dem Bau %s" % [kind, s["parts"]])
		check(Schiff.PARTS.all(func(k): return values[k] == s["parts"][k]["value"]) and values["dark"].is_empty() and values["spin"] == 0.0 and z.goal(kind) == Schiff.need(kind, 2), "%s: Der Editor sieht andere Werte: %s" % [kind, values])
		check(z.equip_problem(c, "rumpf") != "" and z.equip(c, 0, "rumpf") != "" and z.loads["rumpf"] == 0, "Verladen ohne Waren")
		c.team.goods["bauteile"] = 5; p = z.preview(c, {"load": "energie"}); check(p["changes"] == {"energie": [3, 4]}, "%s: Vorschau Ladung %s" % [kind, p["changes"]])
		check(z.payment(c, "energie") == {"treibstoff": 0, "bauteile": 5, "schmuck": 0} and z.equip(c, 0, "energie") == "" and c.team.goods["bauteile"] == 0, "Tausch: Fünf Bauteile ersetzen Treibstoff und Schmuck nicht: %s" % c.team.goods)
		s = z.status(c); check(s["stage"] == 2 and s["next"] == 3 and s["parts"] == p["then"]["parts"] and s["supplies"] == {"treibstoff": 1, "bauteile": 1, "schmuck": 1}, "%s: Nach der Ladung Stufe %d, es fehlt %s" % [kind, s["stage"], s["missing"]])
		print("%s: bis Stufe 3 fehlt %s" % [kind, s["missing"]])
		p = z.preview(c, {"projects": {"energie": 3}, "bonus": {"rumpf": -9}}); check(p["then"]["parts"]["energie"]["value"] == 7 and p["then"]["parts"]["rumpf"]["value"] == 1 and p["then"]["stage"] == 1 and z.bonus["rumpf"] == 0, "Vorschau Projekt und Bonus: %s" % p["changes"])
		z.add_bonus("rumpf", 1); check(z.status(c)["parts"]["rumpf"]["value"] == s["parts"]["rumpf"]["value"] + 1, "Bonus zählt nicht")
		# Spielstand mitten im Bau
		z.board(c, c.team.crew.members[0], true); var e := copy(c); check(JSON.stringify(ship(e).to_dict()) == JSON.stringify(z.to_dict()) and JSON.stringify(ship(e).status(e)) == JSON.stringify(z.status(c)), "%s: Nach dem Laden anders:\n%s\n%s" % [kind, ship(e).to_dict(), z.to_dict()])
		check(ship(e).loads["energie"] is int and ship(e).aboard == z.aboard, "%s: Zahlen nach dem Laden" % kind)
		var guard := 0
		while c.week < Campaign.WEEKS and guard < 9: guard += 1; next(c); while c.asking() and c.plan["stage"] != "abschied": c.decide()
		check(c.plan["stage"] == "abschied" and c.choices() == ["los"], "Kein Abschied in Woche 12: %s" % c.plan); c.decide(); check(z.farewell and c.plan["stage"] == "planung", "Abschied endet nicht")
		var r := next(c); check(c.over and z.departed["stage"] == 2 and r["goods"].any(func(g): return g[1] == "Der nächste Stern") and z.summary().size() == 2, "%s: Kein Start: %s %s" % [kind, z.departed, r["goods"]])
		print("Bilanz: %s" % [z.summary()])
		# Geld und Waren sind reichlich da, also kann nur der Start der Grund sein
		c.team.money = 9000; for g in c.team.goods: c.team.goods[g] = 30
		z.modules.append({"uid": "spaet", "type": "rumpf", "x": 2, "y": 1, "name": "Spät", "color": 0, "state": "plan", "side": 0}); var had: Dictionary = c.team.goods.duplicate()
		var away := "Das Sternenschiff ist schon unterwegs"
		check(z.approach("spaet") >= 0 and c.build_module(0, "spaet") == away and c.build_from_parts(0, "spaet") == away and z.equip(c, 0, "rumpf") == away and z.place_problem("", Vector2i(1, 3)) == away, "Nach dem Start geht noch etwas: %s, %s, %s" % [c.build_problem("spaet"), c.parts_problem("spaet"), z.equip_problem(c, "rumpf")])
		check(c.team.money == 9000 and c.team.goods == had and z.find("spaet")["state"] == "plan" and z.depart(c) == z.departed and z.question(c).is_empty(), "Nach dem Start ändert sich noch etwas")
		z.modules.pop_back()
		e = copy(c); check(JSON.stringify(ship(e).departed) == JSON.stringify(z.departed) and ship(e).departed["stage"] is int and ship(e).summary() == z.summary(), "%s: Ergebnis nach dem Laden" % kind)
	verdict("SCHIFFBAU")

## Ein Rat nennt nur Zukunftsprojekte, die eingeschaltet sind. Fällt der letzte Vorschlag weg, bleibt ein ganzer Satz.
func t_schiffrat() -> void:
	var before: Dictionary = Parts.playable.duplicate(); Parts.playable["starship"] = true
	var c := with_ship("menschen"); var z := ship(c)
	for part in Schiff.PARTS:
		var key: String = Schiff.PART_INFO[part]["project"]; var hint := "ier hilft %s" % Schiff.PART_INFO[part]["from"]
		check(key in Projects.future, "%s: Projekt %s gibt es nicht" % [part, key])
		z.loads[part] = Schiff.LOADS_MAX                   # nichts mehr zu verladen, der Hinweis steht also weit vorn
		for on in [false, true]:
			for k in Projects.future: Parts.playable[k] = on == (k == key)     # an ist nur das eine, oder alle außer ihm
			var layout := z.measure([]); var full := {"schief": 0, "module": Schiff.MODULES_MAX, "besonders": Schiff.SPECIAL, "projekte": 0}
			var some: String = z._advice(part, [], layout, full.merged({"module": 0}, true), z.loads, z.kind)
			var last: String = z._advice(part, [], layout, full, z.loads, z.kind)
			check((hint in some) == on and some.begins_with("Baut ") and some.ends_with(".") and not "oder ." in some, "%s, Projekt an: %s: %s" % [part, on, some])
			check(last == ("H%s." % hint if on else "Mehr geht hier nicht."), "%s, Projekt an: %s, letzter Vorschlag: %s" % [part, on, last])
	Parts.playable = before
	verdict("SCHIFFRAT")

## Einzelne Regeln: Strom, Lärm, Hitze, Schwerpunkt, Geld der Passagiere, Obergrenzen, Plätze, alte Spielstände, Start ohne Bau.
func t_schiffregeln() -> void:
	Parts.playable["starship"] = true
	var c := with_ship("menschen"); var z := ship(c)
	var value := func(list: Array, part: String) -> int: return z.status(c, {"modules": z.modules + list.map(func(l): return {"uid": "p%d%d" % [l[1], l[2]], "type": l[0], "x": l[1], "y": l[2], "name": l[0], "color": 0, "state": "plan"})})["parts"][part]["value"]
	check(value.call([["antrieb", 2, 2], ["antrieb", 4, 2]], "antrieb") == 1, "Triebwerke ohne Strom zählen")
	check(value.call([["antrieb", 2, 2], ["antrieb", 4, 2], ["solar", 3, 1], ["solar", 3, 3]], "antrieb") == 3, "Triebwerke mit Strom zählen nicht")
	check(value.call([["antrieb", 4, 2], ["antrieb", 5, 2], ["solar", 4, 1], ["solar", 4, 3]], "antrieb") == 2, "Schiefer Schub kostet nichts")
	check(value.call([["wohnen", 3, 1]], "passagiere") == 2 and value.call([["wohnen", 3, 1], ["antrieb", 2, 1], ["solar", 4, 2]], "passagiere") == 1, "Lärm neben den Kabinen")
	check(value.call([["solar", 3, 1]], "energie") == 2 and value.call([["solar", 3, 1], ["rumpf", 2, 1], ["rumpf", 4, 1]], "energie") == 1, "Eingebauter Reaktor")
	check(value.call([["rumpf", 2, 2], ["rumpf", 4, 2], ["rumpf", 3, 1]], "rumpf") == 3, "Mehr als zwei Rumpfstücke zählen")
	check(z.status(c, {"projects": {"rumpf": 9}})["parts"]["rumpf"]["value"] == 4, "Beiträge ohne Obergrenze")
	var rich := z.status(c, {"projects": {"geld": 99999}}); check(rich["parts"].values().reduce(func(n, p): return n + p["value"], 0) == 4 + Schiff.MONEY_MAX and rich["parts"]["passagiere"]["value"] > 1, "Geld hilft nicht dem schwächsten Teil: %s" % rich["parts"])
	var odd := Attrappe.new(); odd.setup("odd", "Seltsam", "x"); odd.finished = [["forschung", 1]]; odd.gives = {"unsinn": 5, "antrieb": -4, "energie": 1.0}; c.team.projects["odd"] = odd
	var s := z.status(c); check(s["parts"]["energie"]["value"] == 2 and s["parts"]["antrieb"]["value"] == 1 and s["parts"].size() == 4, "Seltsame Beiträge: %s" % s["parts"]); c.team.projects.erase("odd")
	# Bezahlte Teile stehen sofort, also brauchen sie Halt wie die aus Bauteilen: z2 hängt nur am eingezeichneten z1
	var loose := with_ship("menschen"); var y := ship(loose); for l in [["rumpf", 2, 2], ["solar", 1, 2]]: check(loose.add_module(0, l[0], Vector2i(l[1], l[2]), y) == "", "Einzeichnen %s" % [l])
	loose.team.goods["bauteile"] = 30; var purse: int = loose.team.money; var need := "Erst muss der Nachbar fertig sein"
	check(loose.build_module(0, "z2") == need and loose.build_from_parts(0, "z2") == need and loose.team.money == purse and loose.team.goods["bauteile"] == 30 and y.find("z2")["state"] == "plan", "Der Reaktor schwebt frei: %s, %s" % [loose.build_problem("z2"), loose.parts_problem("z2")])
	check(loose.build_module(0, "z1") == "" and loose.build_module(0, "z2") == "" and y.connected(y.built()), "Mit Halt geht es auch nicht")
	# Bauteile statt Geld geht ohne Flug und ohne Änderung an der Kampagne
	c.add_module(0, "rumpf", Vector2i(2, 2), z); c.team.goods["bauteile"] = c.parts_price("z1"); var trouble: String = c.build_from_parts(0, "z1"); check(trouble == "" and z.find("z1")["state"] == "gebaut" and c.team.goods["bauteile"] == 0, "Bau aus Bauteilen: %s" % trouble)
	check(c.line_problem(z) != "" and z.place_problem("z0", Vector2i(1, 1)) != "", "Frachtlinie oder Brücke")
	var who: Array = c.team.crew.members.duplicate(); check(who.size() >= 3 and z.board(c, who[0], true) == "" and z.board(c, who[1], true) == "" and z.board(c, who[2], true) != "" and z.board(c, who[0], false) == "" and z.board(c, who[2], true) == "" and z.aboard == [who[1], who[2]] and z.board(c, "niemand", true) != "", "Plätze an Bord: %s von %d" % [z.aboard, z.seats()])
	# Stand ohne Sternenschiff, auch mitten in Woche 11: lädt, fragt am Montag und startet
	var old: Dictionary = JSON.parse_string(JSON.stringify(with_base("ebene").to_dict())); old["team"]["projects"].erase("starship"); old["week"] = 11
	var e := Campaign.new(1); e.from_dict(old); check(ship(e).loads == {"rumpf": 0, "antrieb": 0, "energie": 0, "passagiere": 0} and ship(e).departed.is_empty(), "Alter Stand"); next(e); check(e.plan["stage"] == "schiff", "Alter Stand fragt nicht: %s" % e.plan)
	e.decide("industrie"); next(e); check(e.over and ship(e).departed["stage"] == 1 and ship(e).departed["kind"] == "industrie", "Alter Stand startet nicht: %s" % ship(e).departed)
	var bare: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); for k in ["loads", "bonus", "given", "aboard", "farewell", "departed"]: bare["team"]["projects"]["starship"].erase(k)
	e = Campaign.new(1); e.from_dict(bare); check(ship(e).kind == "menschen" and ship(e).loads["rumpf"] == 0 and ship(e).aboard == [] and ship(e).status(e)["stage"] == 1, "Stand ohne die neuen Werte")
	# Ganz ohne Richtung, etwa nach dem Laden in Woche 12: Das einfache Schiff startet trotzdem
	old["week"] = 12; old["plan"]["stage"] = "planung"; e = Campaign.new(1); e.from_dict(old); next(e); check(e.over and ship(e).departed["stage"] == 1 and "Euer Sternenschiff" in ship(e).summary()[1], "Start ohne Richtung: %s" % ship(e).departed)
	verdict("SCHIFFREGELN")
