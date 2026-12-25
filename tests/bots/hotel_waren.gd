extends "res://tests/bots/helfer.gd"
## Sternenwein: Der Hotelgarten macht aus Schmuck etwas Besseres, mit und ohne Kristalle vom Mond, und die Kurklinik nutzt Mondeis.
const Production = preload("res://scripts/production/index.gd")
const Wine = preload("res://scripts/production/hotel.gd")
const Hotel = preload("res://scripts/projects/hotel.gd")
const Goods = preload("res://scripts/goods.gd")

## Zimmer mit Garten und Bar, vier Sterne ohne Wein.
const HOUSE := [["wohnen", 2, 1], ["garten", 1, 1], ["wohnen", 0, 1], ["wohnen", 4, 1], ["bar", 5, 1]]
## Eine Kristallkette in der Lavahöhle, eine Eismine auf der Ebene.
const CRYSTAL := [["mine", 2, 4], ["atelier", 2, 3]]
const ICE := [["wohnen", 4, 4], ["mine", 5, 3]]

func place(c: Campaign, p, list: Array) -> void:
	for l in list:
		var uid: String = p.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen geht nicht: %s, %s" % [l, p.place_problem("", Vector2i(l[1], l[2]))])
		if uid != "": p.find(uid)["state"] = "gebaut"
	Production.refresh(c)

func uid_of(p, type: String) -> String:
	return p.modules.filter(func(m): return m["type"] == type)[0]["uid"]

## Eine Runde mit Basis und, wenn gewünscht, Hotel. Leute: bo für den Garten, emeka für den Mond.
func round_with(site: String, moon: Array, house: Array, kind := "menschen") -> Campaign:
	var c := with_base(site); c.team.base.project = {}; c.team.station.project = {}; c.team.crew.members.clear(); c.team.crew.jobs.clear()
	for id in ["bo", "emeka"]: c.team.crew.join(id)
	place(c, c.team.base, moon)
	if not house.is_empty(): hotel(c).start(c, kind, 0); place(c, hotel(c), house)
	return c

func hotel(c: Campaign) -> Hotel:
	return c.team.projects["hotel"]

func work(c: Campaign, id: String, p, type: String) -> void:
	var said: String = c.team.crew.assign(id, uid_of(p, type), p); check(said == "", "%s darf nicht an %s: %s" % [id, type, said])

func weekend(c: Campaign) -> Dictionary:
	c.news.clear(); return c.next_week()

func stars(c: Campaign) -> float:
	return hotel(c).measure(hotel(c).built())["sterne"]

## Preis einer Ware ohne besondere Nachfrage und ungerundet.
func plain_price(c: Campaign, good: String) -> float:
	return Goods.LIST[good]["price"] * Production.chains(c)[good]["price"]

## Ohne Kristalle: eine Flasche je Woche im Lager, sie lässt sich teurer verkaufen, und es bleibt bei drei Waren.
func t_wein_ohne_mond() -> void:
	var c := round_with("ebene", [], HOUSE); var before := stars(c); var jewel := plain_price(c, "schmuck")
	weekend(c); check(c.team.goods["schmuck"] == 0 and hotel(c).luxury() == "" and Production.chains(c)["schmuck"]["name"] == "Schmuck", "Wein, obwohl niemand im Garten arbeitet")
	work(c, "bo", hotel(c), "garten"); check(plain_price(c, "schmuck") == jewel, "Einteilen allein macht Schmuck schon teurer")
	var r := weekend(c); check(c.team.goods == {"treibstoff": 0, "bauteile": 0, "schmuck": 1} and c.team.base.goods["schmuck"] == 0, "Eine Flasche: %s" % c.team.goods)
	check(c.news.any(func(n): return n[0] == -1 and "Sternenwein" in n[1]) and not r["goods"].any(func(g): return "Mond" in g[0]), "Meldung: %s %s" % [c.news, r["goods"]])
	check(r["goods"].any(func(g): return g[1] == "%s von 5" % Hotel.number(before + 0.5)), "Der halbe Stern zählt nicht gleich am Wochenende: %s" % [r["goods"]])
	check(hotel(c).luxury() == "Sternenwein" and stars(c) == before + 0.5 and c.team.base.chains["schmuck"]["name"] == "Sternenwein", "Am Montag ist der Wein weg")
	check(is_equal_approx(plain_price(c, "schmuck"), jewel * Wine.PRICE), "Preis %s statt %s mal %s" % [plain_price(c, "schmuck"), jewel, Wine.PRICE])
	c.news.clear(); var money: int = c.team.money; var got := c.sell(0, "schmuck"); check(got == c.good_price("schmuck") and c.team.money == money + got and "1 Sternenwein" in c.news[0][1], "Verkauf: %d, %s" % [got, c.news])
	# Schmücken verschwendet nichts, solange die Gäste Wein haben, danach geht es wieder
	c.team.goods["schmuck"] = 1; check(hotel(c).decorate(c) == "Die Gäste haben schon Sternenwein" and c.team.goods["schmuck"] == 1 and hotel(c).treats["schmuck"] == 0, "Schmücken kostet trotz Wein: %s" % c.team.goods)
	var wine: int = hotel(c).treats["wein"]; hotel(c).treats["wein"] = 0; check(hotel(c).decorate(c) == "" and c.team.goods["schmuck"] == 0 and hotel(c).treats["schmuck"] == Hotel.LUXURY_WEEKS, "Ohne Wein lässt sich nicht schmücken"); hotel(c).treats["schmuck"] = 0; hotel(c).treats["wein"] = wine
	# Es schaukelt sich nichts auf: jede Woche dasselbe
	for i in 3: weekend(c); check(c.team.goods["schmuck"] == i + 1 and hotel(c).treats["wein"] == 1 and is_equal_approx(plain_price(c, "schmuck"), jewel * Wine.PRICE) and stars(c) == before + 0.5, "Woche %d: %s" % [i, c.team.goods])
	# Ohne Arbeit ist es nach einer Woche vorbei
	c.team.crew.assign("bo", "", hotel(c)); weekend(c); check(c.team.goods["schmuck"] == 3 and hotel(c).luxury() == "" and plain_price(c, "schmuck") == jewel and c.team.base.chains["schmuck"]["name"] == "Schmuck", "Der Wein bleibt ohne Arbeit")
	# Ein Garten, der noch nicht steht, zählt nicht
	c = round_with("ebene", [], HOUSE); work(c, "bo", hotel(c), "garten"); hotel(c).find(uid_of(hotel(c), "garten"))["state"] = "bereit"; check(Wine.bottles(c) == 0, "Garten aus der Werkstatt liefert")
	verdict("WEIN OHNE MOND")

## Mit Kristallen: gleich viel Ware vom Mond wie ohne Hotel, aber alles ist mehr wert, und die Flasche kommt dazu.
func t_wein_mit_mond() -> void:
	var bare := round_with("hoehle", CRYSTAL, []); var c := round_with("hoehle", CRYSTAL, HOUSE)
	for k in [bare, c]: work(k, "emeka", k.team.base, "mine")
	work(c, "bo", hotel(c), "garten")
	for i in 3: weekend(bare); weekend(c)
	var made: int = bare.team.base.goods["schmuck"]; check(made > 3 and c.team.base.goods["schmuck"] == made and c.team.goods["schmuck"] == 3, "Mond %d und %d, Lager %s" % [made, c.team.base.goods["schmuck"], c.team.goods])
	check(is_equal_approx(plain_price(c, "schmuck"), plain_price(bare, "schmuck") * Wine.PRICE), "Preis mit Kristallen")
	for g in ["treibstoff", "bauteile"]: check(plain_price(c, g) == plain_price(bare, g), "%s wird auch teurer" % g)
	# Überall derselbe Name: beim Laden, in der Abrechnung, beim Abliefern und im Wochenbericht, auch mit der Mondfähre
	var got := c.load_goods(0, 2, false); check(got["goods"]["schmuck"] == 2 and c.team.base.list_text(got["goods"]) == "2 Sternenwein", "Beim Laden heißt es: %s" % c.team.base.list_text(got["goods"]))
	c.news.clear(); var said := c.bring_home(0, got["goods"]); check("2 Sternenwein" in said and c.news.any(func(n): return "2 Sternenwein" in n[1]) and "Sternenwein" in c.week_log[-1][1], "Beim Abliefern heißt es: %s, %s" % [said, c.news])
	var first := round_with("hoehle", CRYSTAL, HOUSE); work(first, "emeka", first.team.base, "mine"); weekend(first); check(weekend(first)["goods"].any(func(g): return "Schmuck" in g[1]), "Ohne Wein fehlt der Schmuck im Bericht")
	work(first, "bo", hotel(first), "garten"); first.team.base.pickups = Goods.PICKUPS; first.team.base.lines = 1; first.team.money = 5000
	var rows: Array = weekend(first)["goods"].filter(func(g): return "Mond" in g[0]); check(rows.size() == 2 and rows.all(func(g): return "Sternenwein" in g[1] and not "Schmuck" in g[1]), "In der ersten Woche mit Wein nennt der Bericht zwei Namen: %s" % [rows])
	verdict("WEIN MIT MOND")

## Die fertige Kurklinik macht aus Mondeis eine zweite Flasche. Fehlt eins davon, bleibt es bei einer.
func t_wein_kurklinik() -> void:
	for k in [["forschung", true, true, 2], ["forschung", true, false, 1], ["forschung", false, true, 1], ["menschen", true, true, 1]]:
		var c := round_with("ebene", ICE, HOUSE, k[0]); var h := hotel(c)
		if k[1]: h.finished = [[k[0], 3]]; h.project = {}
		if k[2]: work(c, "emeka", c.team.base, "mine")
		work(c, "bo", h, "garten"); check(Wine.bottles(c) == k[3], "%s: %d Flaschen" % [k, Wine.bottles(c)])
		weekend(c); check(c.team.goods["schmuck"] == k[3], "%s: im Lager %s" % [k, c.team.goods])
		c.team.base.find(uid_of(c.team.base, "mine"))["hit"] = 1; check(Wine.bottles(c) == 1, "Eis aus einer getroffenen Mine")
	verdict("WEIN KURKLINIK")

## Der Wein übersteht das Speichern, alte Stände ohne ihn laden weiter, und ohne Hotel bleiben die Ketten, wie sie sind.
func t_wein_speichern() -> void:
	var c := round_with("hoehle", CRYSTAL, HOUSE); work(c, "bo", hotel(c), "garten"); weekend(c)
	var text := JSON.stringify(c.to_dict()); var e := Campaign.new(1); e.from_dict(JSON.parse_string(text))
	check(e.team.goods == c.team.goods and e.good_price("schmuck") == c.good_price("schmuck") and e.team.base.chains == c.team.base.chains and hotel(e).luxury() == "Sternenwein", "Nach dem Laden anders: %s" % e.team.base.chains)
	weekend(c); weekend(e); check(e.team.goods["schmuck"] == 2 and e.team.goods == c.team.goods and e.team.money == c.team.money, "Eine Woche nach dem Laden anders: %s %s" % [e.team.goods, c.team.goods])
	var old: Dictionary = JSON.parse_string(text); old["team"]["projects"]["hotel"].erase("treats"); e = Campaign.new(1); e.from_dict(old)
	check(e.team.base.chains["schmuck"] == Production.Moon.chains("forschung")["schmuck"], "Stand ohne Wein: %s" % e.team.base.chains)
	old = JSON.parse_string(text); old["team"].erase("projects"); e = Campaign.new(1); e.from_dict(old); weekend(e); check(hotel(e).modules == [] and Wine.bottles(e) == 0, "Stand ohne Hotel")
	# Ohne Hotel: genau dasselbe wie ohne diese Stufe
	var a := round_with("hoehle", CRYSTAL, []); var b := round_with("hoehle", CRYSTAL, [])
	for k in [a, b]: work(k, "emeka", k.team.base, "mine")
	for i in 2: weekend(a)
	Production.stages.erase(Wine); for i in 2: weekend(b)
	var same: bool = JSON.stringify(a.to_dict()) == JSON.stringify(b.to_dict()); Production.stages.insert(0, Wine); check(same, "Ohne Hotel ändert sich etwas")
	verdict("WEIN SPEICHERN")

## Was eine Woche bringt, zum Vergleichen. Alle Waren zum Preis ohne besondere Nachfrage, ohne Abholen.
func t_wein_ertrag() -> void:
	var sums := {}
	for k in [["Schmuck ohne Hotel", CRYSTAL, [], ""], ["Hotel, Garten leer", [], HOUSE, ""], ["Hotel, jemand im Garten, ohne Mondkette", [], HOUSE, "garten"], ["Hotel, jemand in der Bar", [], HOUSE, "bar"], ["Hotel und Mondkette ohne Wein", CRYSTAL, HOUSE, ""], ["Hotel und Mondkette mit Wein", CRYSTAL, HOUSE, "garten"]]:
		var c := round_with("hoehle", k[1], k[2]); var weeks := 4; var income := 0
		if not k[1].is_empty(): work(c, "emeka", c.team.base, "mine")
		if k[3] != "": work(c, "bo", hotel(c), k[3])
		for i in weeks:
			for s in weekend(c)["shares"]: if s["name"] == "Luxushotel": income += s["lines"].reduce(func(n, l): return n + l[1], 0)
		var pile: int = c.team.goods["schmuck"] + c.team.base.goods["schmuck"]; var goods := int(pile * plain_price(c, "schmuck")); sums[k[0]] = float(income + goods) / weeks
		print("  %s: je Woche %d € Waren (%.2f Stück) und %d € Hotel, %s Sterne" % [k[0], goods / weeks, float(pile) / weeks, income / weeks, Hotel.number(stars(c)) if not k[2].is_empty() else "keine"])
	var pay: Array = []
	for i in 40:
		var c := Campaign.new(i); c.week = 8
		for r in Parts.RESEARCH: c.team.levels[r["id"]] = maxi(1, c.team.level(r["id"]))      # sonst kämen nur leichte Aufträge
		c._plan_week(); pay.append_array(c.weekly().map(func(o): return o["money"]))
	pay.sort(); print("  Wochenaufträge in Woche 8: Mitte %d €, ein Viertel unter %d €, ein Viertel über %d €" % [pay[pay.size() / 2], pay[pay.size() / 4], pay[pay.size() * 3 / 4]])
	var small: float = sums["Hotel, jemand im Garten, ohne Mondkette"] - sums["Hotel, Garten leer"]; var big: float = sums["Hotel und Mondkette mit Wein"] - sums["Hotel und Mondkette ohne Wein"]
	print("  Wein bringt je Woche %d € ohne und %d € mit Mondkette" % [small, big]); check(small > 0.0 and big > small * 1.5, "Ohne Mondkette bringt der Wein nicht spürbar weniger")
	check(sums["Hotel, jemand im Garten, ohne Mondkette"] > sums["Hotel, jemand in der Bar"], "In der Bar arbeiten lohnt sich mehr")
	verdict("WEIN ERTRAG")
