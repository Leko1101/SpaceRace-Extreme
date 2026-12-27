extends "res://tests/bots/helfer.gd"
## Luxushotel: der runde Bauplatz, die fünf Sterne mit ihren Begründungen, alle Richtungen, der berühmte Gast und das Speichern.
const Hotel = preload("res://scripts/projects/hotel.gd")
const Result = preload("res://scripts/result.gd")
const Style = preload("res://scripts/style.gd")
const Projects = preload("res://scripts/projects/index.gd")

## Deutlich verschiedene Hotels, je Richtung mehrere. Jedes ist fertig und kommt ohne Schmuck und eigene Gästeflüge auf vier Sterne.
## Mit vier Zahlen: Das Modul dockt am zweiten Feld an und zieht dann um, denn an die Nabe über einem Modul führt kein Weg.
const PLANS := {
	"forschung": {
		"Bäder im Ring": [["kurbad", 2, 1], ["kurbad", 4, 1], ["kurbad", 1, 1], ["kurbad", 5, 1], ["wohnen", 2, 2], ["wohnen", 4, 2], ["wohnen", 1, 2], ["wohnen", 5, 2], ["bar", 0, 1]],
		"Bäder an der Nabe": [["kurbad", 3, 0, 2, 1], ["wohnen", 2, 0], ["wohnen", 1, 0], ["kurbad", 0, 0, 1, 1], ["tanzsaal", 5, 0], ["wohnen", 0, 1]],
		"Bar gegenüber": [["kurbad", 3, 0, 2, 1], ["wohnen", 4, 0], ["wohnen", 5, 0], ["kurbad", 0, 0, 5, 1], ["wohnen", 0, 1], ["technik", 1, 0], ["bar", 3, 2]]},
	"industrie": {
		"zwei Anleger": [["anleger", 4, 1], ["bar", 5, 1], ["anleger", 0, 1], ["wohnen", 2, 1], ["garten", 1, 1], ["wohnen", 1, 2]],
		"drei Anleger mit Tanz": [["anleger", 2, 1], ["tanzsaal", 1, 1], ["anleger", 0, 1], ["anleger", 5, 1], ["wohnen", 3, 2], ["wohnen", 4, 2]],
		"drei Anleger mit Bar": [["anleger", 2, 1], ["bar", 1, 1], ["anleger", 0, 1], ["anleger", 5, 1], ["wohnen", 3, 2], ["wohnen", 4, 2]]},
	"menschen": {
		"Gartenhotel": [["wohnen", 4, 1], ["garten", 5, 1], ["wohnen", 0, 1], ["tanzsaal", 2, 1], ["wohnen", 5, 2], ["garten", 1, 1], ["wohnen", 1, 2]],
		"Poolhotel": [["wohnen", 2, 1], ["wohnen", 1, 1], ["wohnen", 4, 1], ["wohnen", 5, 1], ["kugelpool", 0, 1], ["wohnen", 3, 2], ["wohnen", 0, 2]],
		"viele Zimmer": [["wohnen", 2, 1], ["wohnen", 1, 1], ["garten", 0, 1], ["wohnen", 5, 1], ["wohnen", 4, 1], ["wohnen", 0, 2], ["tanzsaal", 3, 2]]},
}

## Ein Ring, der nur leicht taumelt
const SLIGHT := [["wohnen", 2, 1], ["garten", 1, 1], ["wohnen", 0, 1], ["wohnen", 4, 1]]

func hotel(list: Array, kind := "forschung", c = null) -> Hotel:
	var h: Hotel = Hotel.new() if c == null else c.team.projects["hotel"]
	h.start(c if c != null else Campaign.new(1), kind, 0)
	for l in list:
		var uid := h.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen geht nicht: %s, %s" % [l, h.place_problem("", Vector2i(l[1], l[2]))])
		if uid != "": h.find(uid)["state"] = "gebaut"
	return h

func star(h: Hotel, key: String) -> Dictionary:
	return h.measure(h.built())["liste"].filter(func(s): return s["key"] == key)[0]

func values(h: Hotel) -> Array:
	return h.measure(h.built())["liste"].map(func(s): return s["wert"])

## Zu jedem fehlenden halben Stern gehört ein Grund mit einem Modul, das es gibt.
func explained(h: Hotel) -> bool:
	return h.measure(h.built())["liste"].all(func(s): return s["grund"] != "" and s["fehlt"].size() == roundi((1.0 - s["wert"]) * 2.0) and s["fehlt"].all(func(f): return f["text"] != "" and not h.find(f["uid"]).is_empty()))

## Eine Runde, in der ihr das Hotel über die Wahl der Route begonnen habt.
func round_with_hotel(kind: String) -> Campaign:
	var c := with_base("ebene"); c.decide(); c.team.station.project = {}; c.team.base.project = {}; c.team.base.finished = [["forschung", 1]]
	for guard in 5:
		c.agree(0); c.agree(1); c.next_week()
		if c.plan["stage"] == "route": break
		c.decide(); c.team.station.project = {}
	check(c.plan["stage"] == "route" and "hotel" in c.choices(), "Das Hotel steht nicht zur Wahl: %s" % c.plan)
	c.vote(0, "hotel"); c.vote(1, "hotel"); c.vote(0, kind); c.vote(1, kind); c.team.money = 9000
	return c

## Links und rechts sind Nachbarn, Module kommen von außen, der Ring steht dort, wo er soll.
func t_hotel_ring() -> void:
	var h := hotel([["wohnen", 4, 1], ["garten", 5, 1]])
	check(h.place_problem("", Vector2i(0, 1)) == "" and h.place_problem("", Vector2i(1, 1)) != "" and h.place_problem("", Vector2i(5, 1)) != "" and h.place_problem("", Vector2i(3, 4)) != "" and h.place_problem("h0", Vector2i(3, 0)) != "", "Bauplatz falsch")
	check(Vector2i(5, 0) in h.beside(Vector2i(0, 0)) and h.beside(Vector2i(0, 0)).size() == 3 and h.wrap_cell(Vector2i(-1, 2)) == Vector2i(5, 2), "Rand: %s" % [h.beside(Vector2i(0, 0))])
	h = hotel([["garten", 4, 1], ["garten", 5, 1], ["wohnen", 0, 1]]); check(h.measure(h.built())["platz"] == 5, "Der Garten hilft nicht über den Rand hinweg")
	check(h.place_problem("h2", Vector2i(2, 0)) != "" and h.place_problem("h3", Vector2i(2, 1)) == "", "Ring lässt sich zerreißen")
	h.add("garten", Vector2i(1, 1)); h.add("garten", Vector2i(2, 1)); h.find("h4")["state"] = "gebaut"; h.find("h5")["state"] = "gebaut"
	check(h.place_problem("h2", Vector2i(2, 0)) == "", "Ein geschlossener Ring hält auch andersherum zusammen")
	# Anfliegen nur von außen
	h = hotel([["wohnen", 4, 1]]); var low := h.add("garten", Vector2i(4, 2)); var top := h.add("garten", Vector2i(4, 0)); var far := h.add("garten", Vector2i(5, 2))
	check(h.approaches(low) == [1] and h.approaches(top) == [] and h.approaches(far) == [] and h.berth(top) == {}, "Anflug: %s %s %s" % [h.approaches(low), h.approaches(top), h.approaches(far)])
	var b := h.berth(low); var r := h.ring_spot(Vector2i(4, 2))
	check(is_equal_approx(b["port"].length(), r.length() - 3.0) and b["normal"].is_equal_approx(r.normalized()) and b["boxes"].size() == 2 and b["angles"].size() == 2 and b["spin"] == Hotel.RING_SPIN, "Andockplatz: %s" % b)
	check(h.ring_spot(Vector2i(3, 1)).is_equal_approx(Vector2(0, -19)) and h.ring_spot(Vector2i(4, 1)).x > 0.0 and h.ring_spot(Vector2i(0, 1)).is_equal_approx(Vector2(0, 19)), "Der Empfang liegt nicht unten im Ring")
	# Docks, auch zugebaut
	h = hotel([["dock", 4, 1]]); check(h.docks().map(func(d): return d["uid"]) == ["h0", "h1"] and is_equal_approx(h.docks()[0]["port"].y, -22.0) and h.measure(h.built())["docks"] == 2, "Docks: %s" % [h.docks()])
	h = hotel([["dock", 4, 1], ["garten", 3, 2]]); var m := h.measure(h.built()); check(h.docks().size() == 1 and m["docks"] == 1 and "zugebaut" in m["notes"]["h0"][0], "Ein zugebautes Dock zählt: %s" % m)
	# Drehen, taumeln, bremsen
	var c := Campaign.new(1); h = hotel(PLANS["menschen"]["Gartenhotel"], "menschen", c); check(h.wobble() <= Hotel.STEADY and absf(h.tilt_at(3.0)) <= deg_to_rad(Hotel.STEADY), "Voller Ring taumelt: %s" % h.wobble())
	var before := h.angle_at(5000.0); var said := h.trouble(c, "gebremst", 5000.0)
	check(said != "" and h.spin() == Hotel.SLOW_SPIN and absf(angle_difference(before, h.angle_at(5000.0))) < 0.001 and h.trouble(c, "gebremst", 5000.0) == "", "Bremsen: %s" % said)
	h = hotel([["technik", 4, 1]]); check(h.wobble() > Hotel.SHAKY and h.tilt_at(3.0) > 0.1, "Schief und taumelt nicht: %s" % h.wobble())
	check(Hotel.new().measure([])["sterne"] == 0.0 and Hotel.new().summary() == [], "Ohne Hotel gibt es Sterne")
	verdict("HOTEL RING")

## Ein gutes und ein schlechtes Hotel, und jeder Stern einzeln.
func t_hotel_sterne() -> void:
	var good := hotel(PLANS["menschen"]["Gartenhotel"], "menschen")
	check(values(good) == [1.0, 1.0, 1.0, 0.5, 0.5] and good.measure(good.built())["sterne"] == 4.0 and explained(good), "Gutes Hotel: %s" % [good.measure(good.built())["liste"]])
	good.welcome(1.0); good.serve("wein", 1); check(good.measure(good.built())["sterne"] == 5.0 and good.luxury() == "Sternenwein" and explained(good), "Fünf Sterne: %s" % [values(good)])
	var poor := hotel([["wohnen", 4, 1], ["kueche", 4, 2], ["wohnen", 4, 0], ["technik", 5, 1]]); poor.welcome(0.4)
	check(poor.measure(poor.built())["sterne"] == 0.5 and explained(poor), "Schlechtes Hotel: %s" % [poor.measure(poor.built())["liste"]])
	check(star(poor, "aussicht")["fehlt"][0]["uid"] == "h1" and "Küche" in star(poor, "aussicht")["fehlt"][0]["text"] and star(poor, "schwerkraft")["fehlt"][0]["uid"] == "h4", "Falsches Modul genannt: %s" % [poor.measure(poor.built())["liste"]])
	for s in poor.measure(poor.built())["liste"]: print("  %s %s: %s. Es fehlt: %s" % [Hotel.number(s["wert"]), s["name"], s["grund"], s["fehlt"].map(func(f): return f["text"])])
	check(good.measure(good.built())["geld"] > poor.measure(poor.built())["geld"] * 2, "Sterne bringen kaum Geld")
	# Aussicht und Ruhe
	var h := hotel([["wohnen", 4, 1], ["wohnen", 2, 1]]); check([star(h, "aussicht")["wert"], star(h, "ruhe")["wert"]] == [1.0, 1.0], "Freie, ruhige Zimmer")
	h = hotel([["wohnen", 4, 1], ["wohnen", 2, 1], ["garten", 4, 2]]); check(star(h, "aussicht")["wert"] == 0.5 and star(h, "aussicht")["fehlt"][0]["uid"] == "h1", "Garten verstellt die Sicht")
	for loud in ["dock", "kueche", "technik", "tanzsaal", "anleger"]: h = hotel([["wohnen", 4, 1], ["wohnen", 2, 1], [loud, 5, 1]], "industrie"); check(star(h, "ruhe")["wert"] == 0.5 and star(h, "ruhe")["fehlt"][0]["uid"] == "h1", "%s ist nicht laut" % loud)
	for quiet in ["garten", "bar", "kugelpool", "kurbad"]: h = hotel([["wohnen", 4, 1], ["wohnen", 2, 1], [quiet, 5, 1]], "menschen" if quiet == "kugelpool" else "forschung"); check(star(h, "ruhe")["wert"] == 1.0, "%s ist laut" % quiet)
	# Schwerkraft: rund ein ganzer Stern, leichtes Taumeln ein halber, starkes keiner
	for k in [[PLANS["menschen"]["Gartenhotel"], 1.0], [SLIGHT, 0.5], [[["technik", 4, 1]], 0.0]]: h = hotel(k[0], "menschen"); check(star(h, "schwerkraft")["wert"] == k[1], "Taumelt %s Grad: %s Sterne statt %s" % [h.wobble(), star(h, "schwerkraft")["wert"], k[1]])
	h = hotel([["wohnen", 4, 1]]); check([star(h, "aussicht")["wert"], star(h, "ruhe")["wert"]] == [0.5, 0.5] and explained(h), "Ein Zimmer ist schon ein Hotel")
	h = hotel([["wohnen", 4, 1], ["wohnen", 5, 1], ["garten", 0, 1]]); var crew := Crew.new(); crew.join("emeka"); var snore: Dictionary = h.measure(h.built(), {"h3": "emeka"}, crew)
	check(star(h, "ruhe")["wert"] == 1.0 and snore["liste"][1]["wert"] == 0.5 and snore["liste"][1]["fehlt"][0]["uid"] == "h2", "Emeka schnarcht nicht: %s" % snore["liste"][1])
	# Etwas Besonderes
	h = hotel([["bar", 4, 1]]); check(star(h, "besonderes")["wert"] == 0.5, "Sternenbar zählt nicht"); h.add("garten", Vector2i(4, 2)); h.find("h2")["state"] = "gebaut"
	check(star(h, "besonderes")["wert"] == 0.0 and star(h, "besonderes")["fehlt"][0]["uid"] == "h1", "Bar ohne Aussicht zählt"); h.serve("schmuck", 2); check(star(h, "besonderes")["wert"] == 0.5 and explained(h), "Schmuck zählt nicht")
	for a in ["tanzsaal", "kugelpool"]: h = hotel([[a, 4, 1]], "menschen"); check(star(h, "besonderes")["wert"] == 0.5, "%s zählt nicht" % a)
	# Anreise, wie Mission.comfort() sie misst
	for k in [[1.0, 1.0], [0.8, 0.5], [0.6, 0.0]]: h.welcome(k[0]); check(star(h, "anreise")["wert"] == k[1] and explained(h), "Komfort %s: %s" % [k[0], star(h, "anreise")])
	# Ärger beim Andocken zieht ab und ist nächste Woche vergessen
	var c := Campaign.new(1); h = hotel(PLANS["menschen"]["Gartenhotel"], "menschen", c); var full: float = h.measure(h.built())["sterne"]
	check(h.trouble(c, "grob") != "" and h.trouble(c, "gebremst") != "" and h.measure(h.built())["sterne"] == full - 1.0 and h.measure(h.built())["abzug"].size() == 2 and h.complete(), "Ärger: %s" % [h.measure(h.built())["abzug"]])
	h.week(c, {}, [], []); check(h.measure(h.built())["sterne"] == full and h.spin() == Hotel.RING_SPIN, "Ärger bleibt über den Sonntag")
	# Schwerelos nur an der Nabe
	h = hotel([["kurbad", 3, 0]]); check(h.measure(h.built())["wissen"] == 30, "Schwebebad an der Nabe"); h = hotel([["kurbad", 4, 1]]); check(h.measure(h.built())["wissen"] == 15, "Schwebebad im Ring")
	# Abzüge und Verlorenes sind in der Abrechnung schlechte Nachrichten
	for k in [["Grob angedockt", "bis Sonntag −0,5 Stern", Style.BAD], ["Garten", "verloren, Ersatz zum halben Preis", Style.BAD], ["Angedockt", "Garten", Style.GOOD], ["Komfort eurer Gäste", "100 %", Style.GOOD]]: check(Result.tone(k[0], k[1]) == k[2], "Falsche Farbe: %s" % [k])
	# Schmuck aus dem Lager
	c.team.goods["schmuck"] = 1; check(h.decorate(c) == "" and c.team.goods["schmuck"] == 0 and h.decorate(c) != "" and h.luxury() == "Schmuck", "Schmücken")
	for i in Hotel.LUXURY_WEEKS: check(h.luxury() != "", "Schmuck hält nur %d Wochen" % i); h.week(c, {}, [], [])
	check(h.luxury() == "", "Schmuck hält ewig")
	verdict("HOTEL STERNE")

## Jede Richtung lässt sich mit mehreren ganz verschiedenen Grundrissen fertig bauen, auch mit verärgerten Stammgästen, und auf fünf Sterne bringen.
func t_hotel_grundrisse() -> void:
	for kind in PLANS:
		var looks := {}
		for title in PLANS[kind]:
			var h := hotel(PLANS[kind][title], kind); var m := h.measure(h.built()); var many := {}
			for q in h.built(): many[q["type"]] = many.get(q["type"], 0) + 1
			looks[JSON.stringify(many)] = true
			check(h.complete() and m["sterne"] >= 4.0 and explained(h), "%s, %s: %s Sterne, %s" % [kind, title, m["sterne"], h.checklist(h.built())])
			h.dilemma_state = "ganz"; check(h.complete(), "%s, %s: Nach dem Star nicht mehr zu schaffen" % [kind, title]); h.dilemma_state = ""
			h.welcome(1.0); h.serve("schmuck", 1); check(h.measure(h.built())["sterne"] == 5.0, "%s, %s: keine fünf Sterne: %s" % [kind, title, values(h)])
			print("  %s, %s: %d Module, %s Sterne, %d Gäste, %d € je Woche, taumelt %s Grad" % [kind, title, h.built().size() - 1, m["sterne"], m["gaeste"], m["geld"], m["taumeln"]])
			var bare := hotel([], kind); check(not bare.complete() and not bare.half() and explained(bare), "%s ist ohne Module fertig" % kind)
		check(looks.size() == PLANS[kind].size(), "%s: Zwei Grundrisse haben dieselben Module" % kind)
	verdict("HOTEL GRUNDRISSE")

## Von der Route bis zum Abschluss in jeder Richtung, dazu der berühmte Gast mit beiden Antworten und das Speichern.
func t_hotel_projekt() -> void:
	Parts.playable["hotel"] = true
	for run in [["forschung", "Bäder im Ring", "ganz"], ["forschung", "Bäder an der Nabe", "ganz"], ["industrie", "zwei Anleger", "stamm"], ["menschen", "Poolhotel", "ganz"], ["menschen", "Gartenhotel", "stamm"]]:
		var c := round_with_hotel(run[0]); var h: Hotel = c.team.projects["hotel"]; check(h.kind == run[0] and h.built().size() == 1 and h.offers(c) == [], "Kein Baubeginn: %s" % h.to_dict())
		check(h.ship_part(c) == {}, "Beitrag zum Schiff vor dem Abschluss"); var plan: Array = PLANS[run[0]][run[1]]; var asked := 0; var money := 0
		for i in plan.size():
			var moves: bool = plan[i].size() > 3; var at := Vector2i(plan[i][3], plan[i][4]) if moves else Vector2i(plan[i][1], plan[i][2])
			var uid := "h%d" % (i + 1); check(c.add_module(i % 2, plan[i][0], at, h) == "" and c.build_module(i % 2, uid) == "" and Parts.part(uid)["place"] == "h", "Bau %s" % [plan[i]])
			check(h.approach(uid) >= 0, "Kein Weg für %s" % [plan[i]]); c.dock_module(i % 2, uid)
			if moves: check(c.move_module(i % 2, uid, Vector2i(plan[i][1], plan[i][2])) == "", "Umzug an die Nabe geht nicht: %s" % [plan[i]])
			if h.dilemma_state != "wartet": continue
			asked = i + 1; c.agree(0); c.agree(1); c.next_week(); check(c.plan["stage"] == "zwickmuehle_hotel" and c.choices() == ["ganz", "stamm"], "Der Star fragt nicht: %s" % c.plan)
			var due := h.rent(c); var usual: int = h.measure(h.built())["geld"]; money = c.team.money; var stars: float = h.measure(h.built())["sterne"]
			c.vote(0, run[2]); c.vote(1, run[2]); var now := h.measure(h.built())
			if run[2] == "ganz":
				check(c.team.money == money + due and due > 0 and h.closed == 2 and now["sterne"] == maxf(0.0, stars - 0.5) and now["abzug"].size() == 1, "Hotel vermietet: %s" % now["abzug"])
				var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); check(e.team.projects["hotel"].closed == 2 and e.team.projects["hotel"].measure(h.built())["sterne"] == now["sterne"], "Star nach dem Laden vergessen")
			else: check(c.team.money == money and absi(now["geld"] - roundi(usual * Hotel.REGULARS)) <= 1, "Stammgäste: %s statt %s" % [now["geld"], usual * Hotel.REGULARS])
		check(asked > 1 and asked < plan.size(), "Der Star kommt nicht mittendrin, sondern nach %d Modulen" % asked)
		check(h.finished.size() == 1 and h.project.is_empty() and h.measure(h.built())["abzug"].is_empty(), "%s nicht fertig: %s" % [run[0], h.checklist(h.built())])
		var gift := h.ship_part(c); check(gift["geld"] > 0 and gift["passagiere"] > 0, "Kein Beitrag zum Schiff: %s" % gift)
		# Bis 3 Sterne eine Person, dann zwei, ab 4,5 drei. Mehr gibt kein Projekt
		for k in [[0.0, 1], [2.0, 1], [3.0, 1], [3.5, 2], [4.0, 2], [4.5, 3], [5.0, 3]]: check(Hotel.seats(k[0]) == k[1], "%s Sterne bringen %d Passagiere statt %d" % [k[0], Hotel.seats(k[0]), k[1]])
		check(gift["passagiere"] == Hotel.seats(h.measure(h.built())["sterne"]), "Passagiere: %s" % gift); h.welcome(1.0); check(h.ship_part(c)["geld"] > gift["geld"], "Mehr Sterne bringen nicht mehr")
		print("  %s: Star nach %d von %d Modulen, Beitrag %s, %s" % [run[0], asked, plan.size(), gift, h.summary()])
		for w in 3:
			c.agree(0); c.agree(1); var rent := h.closed > 0; var before: int = c.team.money; var r := c.next_week(); var own: Array = r["shares"].filter(func(s): return s["name"] == "Luxushotel")[0]["lines"]
			check(own[0][1] == 0 if rent else own[0][1] > 0, "Einnahmen vermietet %s: %s" % [rent, own]); check(c.team.money - before >= r["total"], "Wochensumme"); c.decide()
		check(h.closed == 0, "Der Star bleibt für immer")
	verdict("HOTEL PROJEKT")
	Parts.playable["hotel"] = Hotel.PLAYABLE

## Alle eigenen Werte überstehen das Speichern, ältere Stände ohne sie laden weiter.
func t_hotel_speichern() -> void:
	var c := Campaign.new(1); var h := hotel(PLANS["industrie"]["zwei Anleger"], "industrie", c)
	h.welcome(0.9); h.serve("wein", 3); h.trouble(c, "grob"); h.trouble(c, "gebremst", 777.0); h.closed = 1; h.dilemma_state = "ganz"
	var text := JSON.stringify(h.to_dict()); var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))); var g: Hotel = e.team.projects["hotel"]
	check(JSON.stringify(g.to_dict()) == text and g.closed is int and g.treats["wein"] is int, "Nach dem Laden anders:\n%s\n%s" % [g.to_dict(), text]); check(g.measure(g.built()) == h.measure(h.built()) and is_equal_approx(g.angle_at(900.0), h.angle_at(900.0)), "Nach dem Laden andere Sterne")
	var old: Dictionary = JSON.parse_string(text); for k in ["closed", "comfort", "troubles", "treats"]: old.erase(k)
	g = Hotel.new(); g.from_dict(old); check(g.built().size() == h.built().size() and g.closed == 0 and g.comfort == -1.0 and g.troubles == [] and g.luxury() == "", "Alter Stand mit Hotel")
	g = Hotel.new(); g.from_dict({}); check(g.modules == [] and g.week(c, {}, [], []) == 0, "Alter Stand ohne Hotel")
	g = Hotel.new(); g.from_dict(JSON.parse_string(JSON.stringify(preload("res://scripts/projects/project.gd").new().to_dict()))); check(g.modules == [] and g.offers(c) == [], "Stand mit leerem Gerüst")
	verdict("HOTEL SPEICHERN")
