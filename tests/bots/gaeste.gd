extends "res://tests/bots/helfer.gd"
## Gästeflüge und Kreuzfahrten fürs Luxushotel: wann sie kommen, was sie zahlen, sanft und wild geflogen, gespeichert und geladen.
const Hotel = preload("res://scripts/projects/hotel.gd")
const Guests = preload("res://scripts/projects/hotel_guests.gd")
const Advisor = preload("res://scripts/advisor.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")

const HOUSE := [["wohnen", 2, 1], ["wohnen", 4, 1], ["bar", 5, 1]]
const FULL := {
	"forschung": [["wohnen", 2, 1], ["kurbad", 1, 1], ["bar", 0, 1], ["wohnen", 4, 1], ["kurbad", 5, 1]],
	"industrie": [["wohnen", 2, 1], ["wohnen", 1, 1], ["bar", 0, 1], ["kueche", 0, 0], ["anleger", 4, 1]],
	"menschen": [["wohnen", 2, 1], ["garten", 1, 1], ["wohnen", 0, 1], ["wohnen", 4, 1], ["bar", 5, 1]]}
const GENTLE := ["kapsel", "tank_m", "wespe", "trenner", "tank_l", "merkur"]
const ROUGH := ["kapsel", "tank_m", "luna", "trenner", "tank_l", "titan"]

## Eine Runde mit Mondbasis, dazu ein Hotel aus diesen Modulen.
func round_with(kind: String, list: Array) -> Campaign:
	var c := with_base("ebene"); furnish(c, kind, list)
	return c

func furnish(c: Campaign, kind: String, list: Array) -> Hotel:
	var h: Hotel = c.team.projects["hotel"]; h.start(c, kind, 0)
	for l in list:
		var uid := h.add(l[0], Vector2i(l[1], l[2])); check(uid != "", "Setzen geht nicht: %s" % [l])
		if uid != "": h.find(uid)["state"] = "gebaut"
	return h

func targets(c: Campaign) -> Array:
	return c.team.projects["hotel"].offers(c).map(func(o: Dictionary) -> String: return o["target"])

func next(c: Campaign) -> void:
	c.used = [3, 3] as Array[int]; c.next_week()

## Wer wann kommt, und wer nicht.
func t_gaeste_wer() -> void:
	var c := round_with("menschen", []); var h: Hotel = c.team.projects["hotel"]; check(targets(c) == [], "Gäste ohne Zimmer")
	h = furnish(c, "menschen", HOUSE); check(targets(c) == ["hotel"], "Keine Gäste trotz Zimmern: %s" % [targets(c)])
	h.closed = 1; check(targets(c) == [], "Der Star hat das Haus, und trotzdem kommen Gäste"); h.closed = 0
	h.dilemma_state = "wartet"; check(targets(c) == [], "Der Star wartet auf die Antwort, und trotzdem kommen Gäste")
	h.dilemma_state = "stamm"; check(targets(c) == ["hotel"], "Nach der Antwort kommt niemand mehr"); h.dilemma_state = ""
	h.add("garten", Vector2i(3, 2)); h.modules[-1]["state"] = "gebaut"; check(h.docks().is_empty() and targets(c) == [], "Gäste trotz zugebautem Dock")
	# Kurgäste mit dem Schwebebad, Kreuzfahrten mit dem Anleger, solange sein Weg nach außen frei ist
	c = round_with("forschung", FULL["forschung"]); var o: Array = c.team.projects["hotel"].offers(c); check(o.size() == 1 and o[0]["g"] == Guests.HEALTH_G and o[0]["name"].begins_with("Kurgäste"), "Kurgäste: %s" % [o])
	c = round_with("industrie", FULL["industrie"]); h = c.team.projects["hotel"]; check(targets(c) == ["hotel", "kreuzfahrt"], "Kreuzfahrt: %s" % [targets(c)])
	h.add("garten", Vector2i(4, 2)); h.modules[-1]["state"] = "gebaut"; check(targets(c) == ["hotel"], "Kreuzfahrt vom zugebauten Anleger")
	# Bessere Hotels ziehen reichere Gäste an
	var last := 0; var seen := {}
	for stars in range(0, 11):
		var f := Guests.guest_flight(c, stars * 0.5); check(f["money"] > last, "%s Sterne zahlen nicht mehr" % (stars * 0.5)); last = f["money"]; seen[f["name"]] = true
		check(Guests.health_flight(c, stars * 0.5)["money"] > f["money"] and Guests.health_flight(c, stars * 0.5)["g"] < f["g"], "Kurgäste zahlen nicht mehr")
		check(Guests.cruise(c, stars * 0.5)["money"] > f["money"], "Die Kreuzfahrt lohnt sich nicht")
	check(seen.size() == Guests.GUESTS.size(), "Arten von Gästen: %s" % [seen.keys()])
	verdict("GÄSTE WER")

## Auf der Tafel: an Stelle gewöhnlicher Aufträge, voll beschriftet, gespeichert und geladen, der Star räumt sie ab.
func t_gaeste_tafel() -> void:
	var c := round_with("industrie", FULL["industrie"]); var h: Hotel = c.team.projects["hotel"]; h.dilemma_state = "stamm"; next(c); c.decide()
	var mine := c.weekly().filter(func(k: Dictionary) -> bool: return k.has("g")); check(mine.size() == 2 and c.weekly().size() == 6 and mine.all(func(k: Dictionary) -> bool: return k["expires"] == c.week and k["done"] == 0), "Tafel: %s" % [c.weekly().map(func(k): return k["name"])])
	for k in mine:
		check(Advisor.missing(c.team, k) == "" and Campaign.describe(k) == k["text"], "Machbar: %s, %s" % [k["name"], Advisor.missing(c.team, k)]); check(c.toggle(0, k["id"]), "Lässt sich nicht annehmen: %s" % k["name"])
	c.agree(0); c.agree(1); var e := Campaign.new(1); e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	for k in mine:
		var again: Dictionary = e.find(k["id"]); check(again.get("g", 0.0) == k["g"] and again["target"] == k["target"] and again["money"] == k["money"] and again["taken"], "Nach dem Laden anders: %s" % again)
	check(JSON.stringify(e.team.projects["hotel"].offers(e)) == JSON.stringify(h.offers(c)), "Nach dem Laden kommen andere Gäste")
	# Stand aus der Zeit vor den Gästen: ihre Aufträge fehlen, die nächste Woche bringt sie
	var old: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())); old["contracts"] = old["contracts"].filter(func(k: Dictionary) -> bool: return not k.has("g"))
	e = Campaign.new(1); e.from_dict(old); check(e.taken().is_empty(), "Alter Stand lädt nicht"); next(e); check(e.weekly().filter(func(k): return k.has("g")).size() == 2, "Alter Stand bekommt keine Gäste")
	# Der Star: eine Woche warten auf die Antwort, zwei Wochen vermietet, dann wieder Gäste
	h.dilemma_state = "wartet"; next(c); check(c.plan["stage"] == "zwickmuehle_hotel" and not c.weekly().any(func(k): return k.has("g")), "Gäste, während der Star fragt"); c.vote(0, "ganz"); c.vote(1, "ganz")
	next(c); c.decide(); check(h.closed == 1 and not c.weekly().any(func(k): return k.has("g")), "Gäste im vermieteten Hotel"); next(c); check(h.closed == 0 and c.weekly().any(func(k): return k.has("g")), "Nach dem Star kommt niemand wieder")
	# Die Namen passen: Karte auf dem Brett mit Lohn, Wissen, Spezialteil und Nadel. Der Text passt in eine Zeile der Besprechung
	c.week = 12
	for k in Guests.GUESTS.map(func(g: Array) -> Dictionary: return Guests.guest_flight(c, g[0])) + [Guests.health_flight(c, 5.0), Guests.cruise(c, 5.0)]:
		var free := 300.0 - 25.0 - 5.0 - W.value_width("%d" % (k["money"] * 2)) - W.value_width("%d" % k["wissen"]) - 8.0 - 26.0 - 6.0
		check(W.text_width(k["name"], Style.SMALL) * W.SLIMMEST / 100.0 <= free, "Name zu lang: %s, %d von %d" % [k["name"], W.text_width(k["name"], Style.SMALL), free]); check(W.text_width(k["text"], Style.SMALL) <= 832.0, "Text zu lang, %d: %s" % [W.text_width(k["text"], Style.SMALL), k["text"]])
	verdict("GÄSTE TAFEL")

## Der Lohn neben den übrigen Aufträgen, aus vielen Runden. Ein Gästeflug zahlt mehr als Nachschub für die Station, aber weniger als Nachschub und Mondflug zusammen.
func t_gaeste_lohn() -> void:
	var c := Campaign.new(1); var rng := RandomNumberGenerator.new(); rng.seed = 3
	for w in [6, 8, 10, 12]:
		c.week = w; var usual := {}
		for i in 60:
			var k := c._make_weekly(rng, "high", [], i); usual[k["name"]] = k["money"]
		var row := [0.0, 2.0, 3.0, 4.0, 5.0].map(func(s: float) -> Array: return [Guests.guest_flight(c, s)["money"], Guests.health_flight(c, s)["money"], Guests.cruise(c, s)["money"]])
		print("  Woche %d: üblich %s | Gäste, Kurgäste, Kreuzfahrt bei 0, 2, 3, 4, 5 Sternen: %s" % [w, usual, row])
		check(row[1][0] >= usual["Stationsnachschub"] * 0.9 and row[4][0] <= usual["Notruf aus dem All"], "Gästeflug in Woche %d: %s" % [w, row]); check(row[4][2] <= usual["Stationsnachschub"] + usual["Mondaufnahmen"] and row[4][2] > usual["Notruf aus dem All"], "Kreuzfahrt in Woche %d: %s" % [w, row])
	verdict("GÄSTE LOHN")

## In den Orbit wie orbit() aus helfer.gd, aber mit so viel Gas, dass die Gäste höchstens limit g spüren.
func climb(s, limit: float) -> void:
	var push := func(a: float) -> void:
		s.throttle = minf(1.0, limit * 9.81 / maxf(s._full_accel(), 0.1)); s.ang = a; s._step(D)
		if Parts.seg_fuel(s.bottom()) <= 0.0 and s.segs.size() > 1: s.next_stage()
	s.next_stage()
	while s.outcome == "" and s.orbit()[0] < 27000.0 and s.t < 600.0 and s.delta_v() > 0.0: push.call(s.up_angle() - pow(clampf((s.altitude() - 400.0) / 13000.0, 0, 1), 0.6) * deg_to_rad(85))
	off(s)
	while s.outcome == "" and s.vertical_speed() > 0.0 and s.altitude() < s.orbit()[0] - 60.0: s._step(0.05)
	while s.outcome == "" and s.orbit()[1] < 23000.0 and s.delta_v() > 0.0: push.call(s.up_angle() - PI / 2 + clampf(-s.vertical_speed() * 0.02, 0.0, 0.8))      # schwache Oberstufen halten sich so oben
	off(s)

## Fliegt einen Auftrag bis in den Orbit und legt dort an. Das Andocken am Ring gehört zu einer anderen Herausforderung, hier nur die Meldung.
func guest_run(c: Campaign, id: String, stack: Array, flag: String, limit := 99.0) -> Array:
	c.used = [0, 0] as Array[int]; var a := moon_ship(c, 0, stack); climb(a[0], limit); check(a[0].flags.has("orbit"), "%s kommt nicht in den Orbit: %s" % [stack, a[0].outcome]); check(c.find(id)["done"] == 0, "Bezahlt ohne Andocken")
	a[0].flags[flag] = true; a[0]._step(D); c.land(0, a[0].t)
	return a

## Sanft und wild geflogen: Lohn und Bewertung.
func t_gaeste_flug() -> void:
	var stars := {}
	for run in [["sanft", GENTLE, "menschen"], ["wild", ROUGH, "menschen"], ["Kurgäste sanft", GENTLE, "forschung"], ["Kurgäste wild", ROUGH, "forschung"], ["Große Kapsel", ["kapsel_l", "tank_m", "luna", "trenner", "tank_l", "merkur"], "menschen"]]:
		var c := round_with(run[2], FULL[run[2]]); c.events.clear(); var h: Hotel = c.team.projects["hotel"]; h.dilemma_state = "stamm"; next(c); c.decide(); c.events.clear()
		var job: Dictionary = c.weekly().filter(func(k: Dictionary) -> bool: return k.has("g"))[0]; c.toggle(0, job["id"]); c.agree(0); c.agree(1)
		var before: float = h.measure(h.built())["sterne"]; var a := guest_run(c, job["id"], run[1], "dock_hotel", 99.0 if run[1] == ROUGH else job["g"] - 0.2); var how := Mission.comfort(a[0], job["g"]); h.welcome(how)
		var paid: int = a[1].pays.get(job["id"], [0])[0]; var now: float = h.measure(h.built())["sterne"]; stars[run[0]] = now - before
		print("  %s: höchstens %.1f g, erlaubt %.0f, Komfort %.2f, %d von %d €, Sterne %s statt %s" % [run[0], a[0].max_g, job["g"], how, paid, job["money"], now, before])
		check(job["done"] == c.week and absf(paid - c.reward(job, 0.0)[0] * how * (1.5 if run[0] == "Große Kapsel" else 1.0)) <= 1.0, "%s: %d von %d € bei Komfort %.2f" % [run[0], paid, job["money"], how])
		check(how == 1.0 if run[1] != ROUGH else how < Hotel.GENTLE, "%s: Komfort %.2f" % [run[0], how])
	check(stars["sanft"] == 0.5 and stars["wild"] == -0.5 and stars["Kurgäste sanft"] == 0.5 and stars["Kurgäste wild"] == -0.5, "Bewertung: %s" % stars)
	# Ohne Besatzung nimmt niemand Gäste mit. Die Kreuzfahrt zählt erst nach dem zweiten Anlegen
	var c := round_with("industrie", FULL["industrie"]); c.team.projects["hotel"].dilemma_state = "stamm"; next(c); c.decide()
	var jobs := c.weekly().filter(func(k: Dictionary) -> bool: return k.has("g")); for k in jobs: c.toggle(0, k["id"])
	c.agree(0); c.agree(1); var cruise: Dictionary = jobs.filter(func(k): return k["target"] == "kreuzfahrt")[0]; var visit: Dictionary = jobs.filter(func(k): return k["target"] == "hotel")[0]
	guest_run(c, visit["id"], ["sonde"] + GENTLE.slice(1), "dock_hotel"); check(visit["done"] == 0, "Gäste fliegen mit einer Sonde")
	var a := guest_run(c, cruise["id"], GENTLE, "dock_hotel"); check(cruise["done"] == 0 and visit["done"] > 0, "Die Kreuzfahrt zählt schon beim ersten Anlegen")
	a[0].flags["dock_kreuzfahrt"] = true; a[0]._step(D); check(cruise["done"] == c.week and a[1].pays[cruise["id"]][0] >= cruise["money"], "Kreuzfahrt nicht bezahlt: %s" % a[1].pays)
	verdict("GÄSTE FLUG")
