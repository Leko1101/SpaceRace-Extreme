extends "res://tests/bots/swarm_regeln.gd"
## Mit dem Strom des Schwarms läuft eine Kette ohne Leute: jede einmal, die Wahl ändern, Stärken zählen nur vor Ort, speichern.
const Production = preload("res://scripts/production/index.gd")
const Goods = preload("res://scripts/goods.gd")
const Moon = preload("res://scripts/production/moon.gd")
const Choice = preload("res://scripts/choices/swarm_chain.gd")


## Eine Runde mit fertigem Schwarm und einer Kette für diese Ware, niemand arbeitet auf dem Mond.
func round_with_chain(good: String) -> Campaign:
	for site in Base.SITES:
		var c := with_base(site); var b = c.team.base; b.project = {}; c.team.station.project = {}; c.team.crew.members.clear(); c.team.crew.jobs.clear()
		for id in ["bo", "kaya", "juno"]: c.team.crew.join(id)
		var spots := []
		for x in b.cols: for y in b.rows:
			if not b.ore(x).is_empty() and b.ore(x)[0] == Moon.CHAINS[good][0]: spots.append(Vector2i(x, y))
		for at in spots:
			var mine: String = b.add("mine", at)
			if mine == "": continue
			for d in b.DIRS:
				var plant: String = b.add(Moon.CHAINS[good][1], at + d)
				if plant == "": continue
				b.find(mine)["state"] = "gebaut"; b.find(plant)["state"] = "gebaut"
				if mine in b.measure(b.built())["dark"] or plant in b.measure(b.built())["dark"]: b.modules.clear(); break
				var y: Swarm = c.team.projects["swarm"]; y.start(c, "industrie", 0); y.project = {}; y.picked = true; y.dilemma_state = "geben"; y.finished = [["industrie", c.week]]
				Production.refresh(c); return c
			if not b.modules.is_empty(): b.modules = b.modules.filter(func(m: Dictionary) -> bool: return m["uid"] != mine)
	check(false, "Kein Platz für %s" % good); return null

func swarm(c: Campaign) -> Swarm: return c.team.projects["swarm"]
func uid_of(c: Campaign, types: Array) -> String: return c.team.base.built().filter(func(m: Dictionary) -> bool: return m["type"] in types)[0]["uid"]
func rate(c: Campaign, good: String) -> float: Production.refresh(c); return c.team.base.measure(c.team.base.built(), c.team.base.here(c.team.crew.staff(c.week)), c.team.crew)["goods"][good]

## Beide wählen diese Kette, wenn danach gefragt wird.
func monday(c: Campaign, good: String) -> void:
	if c.plan["stage"] == Swarm.CHAIN_STAGE: for p in 2: c.vote(p, good)

## Eine Woche weiter. Zurück kommt, was auf dem Mond dazukam.
func weekend(c: Campaign) -> Dictionary:
	var had: Dictionary = c.team.base.goods.duplicate(); var out := {}; c.agree(0); c.agree(1); c.next_week()
	for g in had: out[g] = c.team.base.goods[g] - had[g]
	return out

## Jede Ware entsteht ohne Leute, aber nur die gewählte, und erst nach der Wahl. Die Karte sagt vorher dieselbe Menge.
func t_schwarm_kette() -> void:
	for good in Goods.KEYS:
		var c := round_with_chain(good)
		if c == null: continue
		check(rate(c, good) == 0.0, "%s läuft schon ohne Wahl" % good); var soon := Choice.preview(c, good); check(soon["then"] > 0.0 and soon["now"] == 0.0 and soon["missing"] == "" and soon["hands"] == [], "Vorschau %s: %s" % [good, soon])
		c._next_stage(); check(c.plan["stage"] == Swarm.CHAIN_STAGE, "%s: gefragt wird %s" % [good, c.plan["stage"]]); monday(c, good); check(swarm(c).chain_alone() == good and is_equal_approx(rate(c, good), soon["then"]), "%s: %s je Woche, angekündigt %s" % [good, rate(c, good), soon["then"]])
		for w in 3: weekend(c); c.decide()
		check(c.team.base.goods[good] == int(soon["then"] * 3.0 + 0.001), "%s nach drei Wochen: %s, %s je Woche" % [good, c.team.base.goods, soon["then"]])
		for g in Goods.KEYS: check(g == good or c.team.base.goods[g] == 0, "%s entsteht auch: %s" % [g, c.team.base.goods]); check(Production.chains(c)[g]["alone"] == (g == good), "Falsche Kette ohne Leute: %s" % g)
		print("  %s: %.2f je Woche ohne Leute, %d nach drei Wochen" % [good, soon["then"], c.team.base.goods[good]])
	verdict("SCHWARM KETTE")

## Umentscheiden geht einmal je Woche, bis Montag läuft die alte weiter. Uneinig gilt, wer leitet.
func t_schwarm_kette_wechseln() -> void:
	var c := round_with_chain("bauteile"); c._next_stage(); monday(c, "bauteile"); var y := swarm(c)
	check(y.ask_again() == "" and y.ask_again() != "" and rate(c, "bauteile") > 0.0, "Anmelden stoppt die Kette"); var made := weekend(c); check(c.plan["stage"] == Swarm.CHAIN_STAGE and c.choices() == Goods.KEYS, "Am Montag fragt %s" % c.plan["stage"]); check(made["bauteile"] >= 1, "Die alte Kette ruht schon: %s" % made)
	var boss: int = c.lead(); c.vote(1 - boss, "bauteile"); c.vote(boss, "schmuck"); check(y.chain_alone() == "schmuck" and rate(c, "bauteile") == 0.0 and not y.rethink, "Leitung zählt nicht: %s" % y.free_chain); c.decide(); weekend(c); check(c.plan["stage"] != Swarm.CHAIN_STAGE, "Es wird jede Woche gefragt")
	# Ohne fertigen Schwarm läuft nichts von allein, auch wenn schon eine Ware dasteht
	y.finished = []; y.free_chain = "bauteile"; check(rate(c, "bauteile") == 0.0, "Kette ohne fertigen Schwarm"); verdict("SCHWARM KETTE WECHSELN")

## Kaya hilft nur vor Ort, zu zweit geht es schneller, und Juno macht es nie schlechter, als wenn niemand da wäre.
func t_schwarm_kette_leute() -> void:
	var c := round_with_chain("bauteile"); var b = c.team.base; var crew = c.team.crew; var mine := uid_of(c, Moon.MINES); var plant := uid_of(c, ["werk"]); swarm(c).free_chain = "bauteile"; var alone := rate(c, "bauteile")
	check(alone > 0.0 and Choice.preview(c, "bauteile")["now"] == alone, "Ohne Leute: %s" % alone)
	check(crew.assign("juno", plant, b) == "" and rate(c, "bauteile") == alone, "Juno bremst die Kette: %s statt %s" % [rate(c, "bauteile"), alone])
	check(crew.assign("bo", mine, b) == "" and is_equal_approx(rate(c, "bauteile"), alone * Moon.PAIR), "Zu zweit: %s" % rate(c, "bauteile"))
	crew.assign("bo", "", b); crew.assign("juno", "", b); check(crew.assign("kaya", mine, b) == "" and is_equal_approx(rate(c, "bauteile"), alone * 1.5), "Kaya an der Mine: %s" % rate(c, "bauteile"))
	var p := Choice.preview(c, "bauteile"); check(p["hands"] == ["kaya"] and is_equal_approx(p["now"], alone * 1.5) and is_equal_approx(p["then"], alone), "Vorschau mit Kaya: %s" % p); crew.assign("kaya", "", b); check(rate(c, "bauteile") == alone, "Kayas Stärke bleibt, obwohl sie weg ist")
	# Ohne Schwarm gilt weiter, was vorher galt: Juno schafft weniger
	swarm(c).free_chain = ""; crew.assign("juno", plant, b); check(is_equal_approx(rate(c, "bauteile"), alone * 0.7), "Juno ohne Schwarm: %s" % rate(c, "bauteile"))
	# Was fehlt, sagt die Vorschau, und ansehen verändert nichts
	var before := JSON.stringify(c.to_dict()); check(Choice.preview(c, "schmuck")["missing"] == "Atelier", "Es fehlt: %s" % Choice.preview(c, "schmuck")); check(JSON.stringify(c.to_dict()) == before, "Ansehen verändert den Stand"); b.find(mine)["type"] = "wohnen"; check(Choice.preview(c, "bauteile")["missing"] == "Mine über Metall", "Ohne Mine: %s" % Choice.preview(c, "bauteile")); b.find(mine)["type"] = "mine"
	# Ein Meteorit hat das Werk getroffen: Heute steht es, aber zum Wochenende ist es repariert. Ohne Strom fehlt wirklich etwas
	b.find(plant)["hit"] = 1; p = Choice.preview(c, "bauteile"); check(p["now"] == 0.0 and is_equal_approx(p["then"], alone) and p["missing"] == "" and b.find(plant)["hit"] == 1, "Getroffenes Werk: %s" % p)
	b.modules[0]["state"] = "bereit"; check(Choice.preview(c, "bauteile")["missing"] == "Strom auf dem Mond", "Ohne Strom: %s" % Choice.preview(c, "bauteile")); verdict("SCHWARM KETTE LEUTE")

## Gespeichert und geladen geht es genauso weiter, auch mitten in der Frage. Ältere Stände haben noch keine Wahl und werden gefragt.
func t_schwarm_kette_speichern() -> void:
	var c := round_with_chain("treibstoff"); c._next_stage(); c.vote(0, "treibstoff"); var e := again(c); check(e.plan["stage"] == Swarm.CHAIN_STAGE and e.plan["votes"] == ["treibstoff", ""] and e.choices() == Goods.KEYS, "Mitten in der Frage: %s" % e.plan)
	for k in [c, e]: k.vote(1, "treibstoff")
	e = again(e); check(is_equal_approx(rate(e, "treibstoff"), rate(c, "treibstoff")) and rate(e, "treibstoff") > 0.0, "Nach dem Laden: %s" % rate(e, "treibstoff"))
	for w in 2: var a := weekend(c); var b := weekend(e); check(a == b, "Woche %d: %s und %s" % [w, a, b]); c.decide(); e.decide()
	var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); for k in ["free_chain", "rethink"]: old["team"]["projects"]["swarm"].erase(k)
	e = Campaign.new(1); e.from_dict(old); check(swarm(e).chain_alone() == "" and rate(e, "treibstoff") == 0.0, "Alter Stand hat schon eine Kette"); weekend(e); check(e.plan["stage"] == Swarm.CHAIN_STAGE, "Alter Stand wird nicht gefragt: %s" % e.plan["stage"]); verdict("SCHWARM KETTE SPEICHERN")
