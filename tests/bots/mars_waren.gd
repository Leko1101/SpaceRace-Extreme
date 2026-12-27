extends "res://tests/bots/mars_regeln.gd"
## Fusionstreibstoff vom Mars: wann er entsteht, wie weit er trägt, wer ihn verbraucht und das Speichern.
const Production = preload("res://scripts/production/index.gd")
const Goods = preload("res://scripts/goods.gd")
const Fusion = preload("res://scripts/production/mars.gd")

## Strom für alles. Auf dem Feld des Bohrers liegen 2 Eis, das Fusionswerk steht daneben.
const CHAIN := [["solar", 3, 1], ["fusionswerk", 4, 2], ["dock", 4, 1], ["dock", 5, 1], ["bohrer", 5, 0], ["solar", 2, 2]]

## Eine Runde mit dieser Kette. at ist das Modul, in dem Bo arbeitet, "" für niemanden.
func plant(at := "bohrer", list: Array = CHAIN) -> Campaign:
	var c := round_with_city("industrie"); var y := city(c, list); y.project = {}; y.dilemma_state = "ruhe"; c.team.base.project = {}; c.team.crew.members.clear(); c.team.crew.jobs.clear()
	for id in ["bo", "emeka"]: c.team.crew.join(id)
	if at != "": check(c.team.crew.assign("bo", y.built().filter(func(m): return m["type"] == at)[0]["uid"], y) == "", "Bo darf nicht an %s" % at)
	return c

func town(c: Campaign) -> Mars: return c.team.projects["mars"]

func weekend(c: Campaign) -> void: c.news.clear(); c.next_week(); c.decide(); c.agree(0); c.agree(1)

func told(c: Campaign, what: String) -> bool: return c.news.any(func(n): return n[0] == -1 and what in n[1])

## Die Kette braucht Bohrer, Fusionswerk, Strom und jemanden an einem von beiden. Die alten Stücke bleiben normal.
func t_fusion_kette() -> void:
	for at in ["bohrer", "fusionswerk"]:
		var c := plant(at); c.team.goods["treibstoff"] = 3; check(Fusion.pieces(c) == 1 and Fusion.left(c.team) == 0, "%s: %d Stück" % [at, Fusion.pieces(c)])
		for i in 3: weekend(c); check(c.team.goods["treibstoff"] == 4 + i and Fusion.left(c.team) == 1 + i and told(c, "1 Fusionstreibstoff vom Mars"), "%s, Woche %d: %s, %d besser" % [at, i, c.team.goods, Fusion.left(c.team)])
		check(c.team.goods.size() == 3 and c.team.base.goods["treibstoff"] == 0, "Andere Vorräte: %s" % [c.team.goods])
	for list in [CHAIN.slice(0, 4) + [["solar", 2, 2]], [["solar", 3, 1], ["dock", 4, 2], ["dock", 4, 1], ["dock", 5, 1], ["bohrer", 5, 0], ["solar", 2, 2]], [["dock", 4, 2], ["dock", 4, 1], ["dock", 5, 1], ["bohrer", 5, 0], ["fusionswerk", 3, 3]]]:
		var c := plant("", list); var y := town(c); for m in y.built(): if m["type"] in ["bohrer", "fusionswerk"]: c.team.crew.assign("bo", m["uid"], y)
		weekend(c); check(c.team.goods["treibstoff"] == 0 and Fusion.left(c.team) == 0, "Halbe oder dunkle Kette liefert: %s" % [list])
	var d := plant(""); weekend(d); check(d.team.goods["treibstoff"] == 0, "Ohne Leute"); d = plant(); town(d).modules.filter(func(m): return m["type"] == "bohrer")[0]["x"] = 4; check(Fusion.pieces(d) == 0, "Bohrer ohne Eis")
	# Der Sturm hält die Kette an oder verdoppelt sie, Anzeigen verbraucht nichts
	d = plant(); town(d).solve(d, "ruhe"); check(Fusion.pieces(d) == 0, "Im Sturm abgeschaltet"); town(d).dilemma_state = "voll"; check(Fusion.pieces(d) == 2, "Im Sturm auf Hochtouren: %d" % Fusion.pieces(d))
	d = plant(); var before := JSON.stringify(Production.chains(d)); Production.refresh(d); check(JSON.stringify(Production.chains(d)) == before and d.team.goods["treibstoff"] == 0, "Anzeigen verändert etwas"); verdict("FUSION KETTE")

## Fliegen: doppelter Bonus, das bessere Stück zuerst. Ein echter Flug kommt damit höher als mit Mondtreibstoff und ohne.
func t_fusion_flug() -> void:
	for kind in ["industrie", "forschung"]:
		var c := plant(); c.team.base.kind = kind; var plain := 0.12 if kind == "forschung" else 0.08; var p = c.progs[0]; c.team.goods["treibstoff"] = 1; check(is_equal_approx(p.fuel_bonus(), plain), "Normal"); weekend(c)
		check(is_equal_approx(p.fuel_bonus(), plain * 2.0) and is_equal_approx(c.progs[1].fuel_bonus(), plain * 2.0), "Fusion: %.2f" % p.fuel_bonus()); p.moon_fuel = true; check(is_equal_approx(p.ship_levels()["sparsam"] - p.levels.get("sparsam", 0.0), plain * 2.0), "Werkstatt"); p.moon_fuel = false
		Fusion.tank(c.team); check(c.team.goods["treibstoff"] == 1 and Fusion.left(c.team) == 0 and is_equal_approx(p.fuel_bonus(), plain), "Danach ist es normaler: %s" % [c.team.goods]); Fusion.tank(c.team); check(c.team.goods["treibstoff"] == 0 and town(c).fusion == 0, "Alles getankt")
	var high: Array = []
	for bonus in [0.0, 0.08, 0.16]:
		var a = make(["kapsel", "schirm", "tank_m", "funke"], {"sparsam": bonus}); var s = a[0]; s.next_stage()
		while s.bottom()["fuel"] > 0.0: burn(s, s.up_angle())
		off(s); while s.vy * s.y + s.vx * s.x > 0.0: s.update(D)
		high.append(s.max_alt)
	check(high[1] > high[0] * 1.03 and high[2] - high[1] > (high[1] - high[0]) * 0.9, "Höhen: %s" % [high]); print("  Höhe ohne, mit Mondtreibstoff und mit Fusionstreibstoff: %d, %d, %d m" % high); verdict("FUSION FLUG")

## Verkauft und verladen werden die besseren Stücke zuletzt. Was weg ist, kommt mit neuem Mondtreibstoff nicht zurück.
func t_fusion_verkauf() -> void:
	var c := plant(); c.team.goods["treibstoff"] = 3; town(c).fusion = 0; weekend(c); weekend(c); check(c.team.goods["treibstoff"] == 5 and Fusion.left(c.team) == 2, "Lager"); var each: int = c.good_price("treibstoff"); var money: int = c.team.money
	check(c.sell(0, "treibstoff") == 3 * each and c.team.money == money + 3 * each and Fusion.left(c.team) == 2, "Verkauf nimmt die besseren zuerst"); c.sell(1, "treibstoff"); check(town(c).fusion == 0 and c.team.goods["treibstoff"] == 0, "Alles verkauft")
	Goods.put(c.team.goods, {"treibstoff": 4}); check(Fusion.left(c.team) == 0 and is_equal_approx(c.progs[0].fuel_bonus(), 0.08 if c.team.base.kind != "forschung" else 0.12), "Verkaufter Fusionstreibstoff ist wieder da")
	verdict("FUSION VERKAUF")

## Speichern mitten in der Produktion, ältere Stände ohne den Wert haben keinen.
func t_fusion_speichern() -> void:
	var c := plant(); c.team.goods["treibstoff"] = 1; weekend(c); var e := again(c); check(town(e).fusion is int and Fusion.left(e.team) == 1 and e.team.goods["treibstoff"] == 2, "Nach dem Laden: %d" % town(e).fusion)
	for k in [c, e]: weekend(k)
	check(c.team.goods == e.team.goods and town(c).fusion == town(e).fusion and town(c).fusion == 2, "Nach dem Laden geht es anders weiter")
	var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); old["team"]["projects"]["mars"].erase("fusion"); e = Campaign.new(1); e.from_dict(old); check(Fusion.left(e.team) == 0 and e.team.goods["treibstoff"] == 3, "Alter Stand"); verdict("FUSION SPEICHERN")
