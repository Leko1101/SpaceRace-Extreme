extends "res://tests/bots/shipyard_regeln.gd"
## Erz von Asteroiden wird zu Bauteilen und ganzen Rumpfstücken, bis nichts mehr da ist.
const Production = preload("res://scripts/production/index.gd")
const Ore = preload("res://scripts/production/shipyard.gd")

## Strom für alles, dazu Schmelze oder Gießerei. Das Baudock bleibt frei.
const SMELT := [["solar", 0, 3], ["schmelze", 0, 1]]
const FOUNDRY := [["solar", 0, 3], ["giesserei", 0, 1]]

## Eine Runde mit dieser Werft. who arbeitet am ersten Ofen, "" für niemanden.
func smeltery(plan: Array, who := "bo") -> Campaign:
	var c := round_with_yard("industrie"); var y := yard(plan, "industrie", c); c.team.base.project = {}; c.team.crew.members.clear(); c.team.crew.jobs.clear()
	for id in ["bo", "emeka"]: c.team.crew.join(id)
	if who != "": check(c.team.crew.assign(who, oven(y), y) == "", "%s darf nicht an den Ofen" % who)
	c.team.goods["bauteile"] = 0; y.dilemma_state = "schieben"      # der Asteroid der Zwickmühle stört hier nur
	return c

func oven(y: Shipyard) -> String:
	return y.built().filter(func(m): return m["type"] in Shipyard.SMELTERS)[0]["uid"]

func at_yard(c: Campaign) -> Shipyard:
	return c.team.projects["shipyard"]

func weekend(c: Campaign) -> void:
	c.news.clear(); c.next_week(); c.decide(); c.agree(0); c.agree(1)

func told(c: Campaign, what: String) -> bool:
	return c.news.any(func(n): return n[0] == -1 and what in n[1])

## Ein kleiner und ein großer Asteroid werden ganz verbraucht, mit Schmelze und mit Gießerei. Danach kommt nichts mehr.
func t_erz_verbrauch() -> void:
	for run in [[SMELT, 0, 2, 2], [SMELT, 1, 5, 2], [FOUNDRY, 0, 1, 4], [FOUNDRY, 1, 3, 4]]:
		var c := smeltery(run[0]); var y := at_yard(c); weekend(c); check(c.team.goods["bauteile"] == 0 and not told(c, "Asteroidenerz"), "Bauteile ohne Erz")
		var rock: Dictionary = y.asteroids(c)[run[1]]; y.bring_in(c, 0, rock["id"]); var weeks := 0; var had := 0
		while y.ore_left() > 0 and weeks < 12:
			var soon := Ore.pieces(c); weekend(c); weeks += 1; var got: int = c.team.goods["bauteile"] - had; had = c.team.goods["bauteile"]
			check(got == soon * Shipyard.HULL_VALUE and got > 0 and got <= run[3], "%s, Woche %d: %d Bauteile, angekündigt %d Stücke" % [rock["name"], weeks, got, soon]); check(told(c, "Rumpfstück"), "Keine Meldung: %s" % [c.news])
			check(told(c, "aufgebraucht") == (y.ore_left() == 0), "Meldung am Ende: %s" % [c.news])
		check(weeks == run[2] and had == rock["ore"], "%s: %d Bauteile nach %d Wochen" % [rock["name"], had, weeks]); print("  %s: %d Erz, %d Bauteile nach Wochenende %d" % [rock["name"], rock["ore"], had, weeks])
		weekend(c); check(c.team.goods["bauteile"] == had and not told(c, "Asteroidenerz") and not told(c, "aufgebraucht"), "Es geht ohne Erz weiter")
		check(c.team.goods["treibstoff"] == 0 and c.team.goods["schmuck"] == 0 and c.team.goods.size() == 3 and c.team.base.goods["bauteile"] == 0, "Andere Waren: %s" % [c.team.goods])
	verdict("ERZ VERBRAUCH")

## Ohne Leute bleibt das Erz liegen, ein verstelltes Baudock halbiert, Stromsparer helfen, und ein Rest reicht für ein Stück.
func t_erz_bedingungen() -> void:
	var c := smeltery(SMELT, ""); var y := at_yard(c); y.ore = 4; weekend(c); check(y.ore == 4 and c.team.goods["bauteile"] == 0, "Erz schmilzt ohne Leute")
	c = smeltery(SMELT + [["solar", 1, 1], ["solar", 2, 1], ["solar", 3, 1], ["solar", 3, 2]]); y = at_yard(c); y.ore = 4; check(not y.hull_fits(y.built()), "Das Baudock ist frei")
	weekend(c); check(y.ore == 2 and c.team.goods["bauteile"] == 1 and told(c, "Aus Asteroidenerz: 1 Bauteil."), "Verstelltes Baudock: %s, %s" % [c.team.goods, c.news])
	c = smeltery(SMELT); y = at_yard(c); y.ore = 3; weekend(c); weekend(c); check(y.ore == 0 and c.team.goods["bauteile"] == 4, "Der Rest Erz verfällt: %s" % c.team.goods)
	# Anzeigen verbraucht nichts, und die Ketten auf dem Mond bleiben, wie sie sind
	c = smeltery(SMELT); y = at_yard(c); var before := JSON.stringify(Production.chains(c)); y.ore = 10; Production.refresh(c); for i in 3: Ore.pieces(c)
	check(y.ore == 10 and JSON.stringify(Production.chains(c)) == before, "Anzeigen verändert etwas")
	# Eine Schmelze braucht 2 Strom, die Leitstelle gibt 2. Mit dem Wohnmodul davor bleibt 1 zu wenig, außer jemand spart
	c = smeltery([["wohnen", 0, 3], ["schmelze", 0, 1]]); y = at_yard(c); y.ore = 4; check(y.ore_rate(c) == 0, "Schmelze läuft ohne Strom"); c.team.crew.picks["bo"]["modul"] = ["spar"]
	check(y.ore_rate(c) == 2, "Stromsparer hilft nicht an der Schmelze"); y = yard([["wohnen", 0, 3], ["wohnen", 0, 4], ["kran", 0, 1]]); check(y.hull_rate({"y3": "bo"}) == 0.5 and y.hull_rate({"y3": "bo"}, c.team.crew) == 0.75, "Stromsparer hilft nicht am Kran")
	verdict("ERZ BEDINGUNGEN")

## Mitten im Asteroiden gespeichert geht es genauso weiter. Bauteile aus Erz bauen Module ohne Flug und lassen sich verkaufen.
func t_erz_speichern() -> void:
	var c := smeltery(SMELT); var y := at_yard(c); y.bring_in(c, 1, y.asteroids(c)[1]["id"]); weekend(c); var e := again(c); check(at_yard(e).ore == 8 and e.team.goods["bauteile"] == 2, "Nach dem Laden: %d Erz, %s" % [at_yard(e).ore, e.team.goods])
	for k in [c, e]: for i in 4: weekend(k)
	check(c.team.goods == e.team.goods and at_yard(c).ore == 0 and at_yard(e).ore == 0 and c.team.goods["bauteile"] == 10, "Nach dem Laden geht es anders weiter: %s, %s" % [c.team.goods, e.team.goods])
	y.project = {"kind": "industrie", "lead": 0, "week": 1}; var uid: String = y.add("kran", Vector2i(0, 0)); check(c.build_from_parts(0, uid) == "" and y.find(uid)["state"] == "gebaut" and c.team.goods["bauteile"] == 10 - c.parts_price(uid), "Bau aus Erz geht nicht")
	var money: int = c.team.money; check(c.sell(1, "bauteile") > 0 and c.team.money > money, "Bauteile aus Erz lassen sich nicht verkaufen")
	verdict("ERZ SPEICHERN")
