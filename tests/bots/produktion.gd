extends "res://tests/bots/helfer.gd"
## Wie spätere Projekte eine Kette ändern: Menge, Preis, Name, Rohstoff ohne Mine und Arbeit ohne Leute.
const Production = preload("res://scripts/production/index.gd")
const Zauber = preload("res://tests/attrappen/zauberkette.gd")

func t_produktion() -> void:
	var c := with_base("ebene"); var b := c.team.base; c.week = 4; c.team.money = 50000
	for k in [["werk", 2, 3], ["solar", 3, 2]]: check(c.add_module(0, k[0], Vector2i(k[1], k[2]), b) == "", "Setzen %s" % [k])
	for uid in ["l1", "l2"]: b.find(uid)["state"] = "gebaut"
	var price := c.good_price("bauteile"); check(b.measure(b.built())["goods"]["bauteile"] == 0.0, "Werk ohne Mine liefert")
	Production.stages.append(Zauber); Zauber.used = 0; Production.refresh(c)
	check(absi(c.good_price("bauteile") - 2 * price) <= 5, "Preis %d statt doppelt %d" % [c.good_price("bauteile"), price])
	c.used = [3, 3] as Array[int]; c.next_week(); check(b.goods["bauteile"] == 6 and Zauber.used == 6, "Zwei Rohstoffe mal drei, ohne Mine und ohne Leute: %s" % b.goods)
	Production.stages.erase(Zauber); Production.refresh(c); check(b.measure(b.built())["goods"]["bauteile"] == 0.0, "Die Stufe wirkt nach")
	verdict("PRODUKTION")
