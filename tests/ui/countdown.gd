extends "res://tests/ui/helfer.gd"
## Countdown zum Sternenschiff in der Werkstatt: Woche 1, 8, 9, 11 und 12, alle Enden, ohne Schiff unsichtbar, alles passt in die Breite.
## lauf: takt bild
const Countdown = preload("res://scripts/countdown.gd")
const Schiff = preload("res://scripts/projects/starship.gd")
const Goods = preload("res://scripts/goods.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")

func test() -> void:
	var was: bool = Parts.playable["starship"]; var had: int = C.pad
	await off()
	Parts.playable["starship"] = true
	await early(); await late(); await done(); widest(); await old()
	Parts.playable["starship"] = was; C.pad = had; C.setup()

func ship() -> Schiff: return main.camp.team.projects["starship"]
func line() -> String: var c = main.camp; return Countdown.lines(c, Countdown.state(c))[0]
func open() -> String: var c = main.camp; return Countdown.missing(c, Countdown.state(c))

## Werkstatt in dieser Woche, ab Woche 9 mit gewählter Richtung.
func at_week(week: int, kind := "menschen") -> void:
	fresh(); main.camp.decide(); main.camp.week = week; main.camp._plan_week(); main.camp.plan["stage"] = "planung"
	if week >= Schiff.OPENS and kind != "": ship().start(main.camp, kind, 0)
	await begin(); quiet(); await frames(4)
	check(main.state == "spiel" and main.camp.week == week, "Woche %d: keine Werkstatt, sondern %s in Woche %d" % [week, main.state, main.camp.week])

func quiet() -> void:
	for v in main.views: v.messages.list.clear()

## In jeder Lage der Starts passen Satz und Countdown ungekürzt nebeneinander, mit jeder Beschriftung der Tasten.
func fits(what: String) -> void:
	var c = main.camp; var used: Array = c.used.duplicate(); var ready: Array = c.ready.duplicate()
	for pad in [0, -1]:
		C.pad = pad; C.setup()
		for v in main.views:
			var h = v.hangar; var room: float = h.size.x - 12.0 - 140.0
			for state in ["frei", "fertig", "verbraucht"]:
				c.used[v.player] = Campaign.STARTS if state == "verbraucht" else 1; c.ready[v.player] = state == "fertig"
				var s: String = h._starts_line(c, v.player); var used_up := W.text_width(s, Style.SMALL) + 20.0 if s != "" else 0.0
				var left: String = h.countdown_line(c, room - used_up)
				check(left != "" and used_up + 18.0 + W.text_width(left, Style.SMALL) <= room, "%s, %s, Person %d: zu breit: %s | %s" % [what, state, v.player + 1, s, left])
				if state == "frei": check(left == line(), "%s: nur der kurze Countdown: %s" % [what, left])
			check(W.text_width(open(), Style.SMALL) <= h.size.x - 24.0, "%s: Fehlendes zu lang: %s" % [what, open()])
	for i in 2: c.used[i] = used[i]; c.ready[i] = ready[i]

## Person 1 hat keine Starts mehr oder noch zwei, Person 2 fliegt oder ist fertig. Nie beide zugleich, sonst endet die Woche.
func starts(name: String) -> void:
	var c = main.camp
	c.used[0] = 3; c.used[1] = 1; await frames(4); await shot(name + "_verbraucht")
	c.used[0] = 1; c.ready[1] = true; await frames(4); await shot(name + "_fertig")
	c.used[0] = 0; c.used[1] = 0; c.ready[1] = false

## Ausgeschaltet bleibt alles, wie es war.
func off() -> void:
	Parts.playable["starship"] = false
	for week in [1, 9, 12]:
		await at_week(week); var c = main.camp
		check(Countdown.lines(c, Countdown.state(c)).is_empty() and open() == "" and main.views[0].hangar.countdown_line(c, 999.0) == "", "Woche %d: Countdown ohne Schiff" % week)
		check(main.views[0].hangar._starts_line(c, 0).begins_with("Du hast noch 3 Starts, jeder kostet einen Tag."), "Woche %d: Satz zu den Starts geändert" % week)
	await shot("countdown_0_aus")

func early() -> void:
	await at_week(1); check(line() == "Sternenschiff startet nach Woche 12" and open() == "", "Woche 1: %s | %s" % [line(), open()]); fits("Woche 1"); await frames(4); await shot("countdown_1")
	await at_week(8); check(line() == "Sternenschiff startet nach Woche 12" and open() == "", "Woche 8: %s | %s" % [line(), open()])
	fits("Woche 8"); await starts("countdown_2_woche8")

func late() -> void:
	await at_week(9); check(line() == "Noch 3 Wochen, dann fliegt das Schiff zum Rand des Sonnensystems", "Woche 9: " + line())
	check(open() == "Für den nächsten Stern fehlt: Rumpf 1/3, Antrieb 1/2, Energie 1/4, Passagiere 1/5, Waren", "Woche 9: " + open())
	fits("Woche 9"); await frames(4); await shot("countdown_3_woche9")
	main.views[0].hangar.set_tab(1); main.views[1].hangar.set_tab(2); quiet(); await frames(4); await shot("countdown_4_woche9_reiter")
	# Verladen und Boni ändern beide Zeilen sofort
	await at_week(11); ship().loads = {"rumpf": 2, "antrieb": 1, "energie": 3, "passagiere": 2}; ship().bonus["passagiere"] = 2
	check(line() == "Noch eine Woche, dann fliegt das Schiff zum nächsten Stern", "Woche 11: " + line())
	check(open() == "Für die Galaxis fehlt: Rumpf 3/6, Antrieb 2/4, Energie 4/6, Passagiere 5/8", "Woche 11: " + open())
	fits("Woche 11"); await frames(4); await shot("countdown_5_woche11")
	await at_week(12); check(line() == "Letzte Woche, dann fliegt das Schiff zum Rand des Sonnensystems", "Woche 12: " + line())
	fits("Woche 12"); await starts("countdown_6_woche12"); check(not main.camp.over, "Woche 12 ist schon vorbei")

func done() -> void:
	await at_week(12); for p in Schiff.PARTS: ship().loads[p] = 3; ship().bonus[p] = 5
	check("quer durch die Galaxis" in line() and open() == "Euer Sternenschiff hat alles für die Reise quer durch die Galaxis.", "Alles da: %s | %s" % [line(), open()])
	fits("Alles da"); await frames(4); await shot("countdown_8_alles_da")
	ship().depart(main.camp); check(Countdown.lines(main.camp, {}).is_empty() and open() == "", "Nach dem Start zählt es weiter")

## Der längste Text für jede Richtung und Stufe, der vorkommen kann, passt in den Streifen.
func widest() -> void:
	var c = main.camp; ship().departed = {}; var full: float = main.views[0].hangar.size.x - 24.0
	for kind in Schiff.NEED: for stage in [1, 2]:
		var parts := {}
		for p in Schiff.PARTS: var n: int = Schiff.need(kind, stage + 1)[p]; parts[p] = {"name": Schiff.PART_INFO[p]["name"], "value": n - 1, "need": n}
		for some in [["treibstoff"], Goods.KEYS]:
			var stock := {}
			for g in Goods.KEYS: stock[g] = 0 if g in some else 2
			var s := Countdown.missing(c, {"stage": stage, "next": stage + 1, "parts": parts, "supplies": stock, "supply_need": stage})
			check(W.text_width(s, Style.SMALL) <= full, "Zu lang (%d von %d): %s" % [W.text_width(s, Style.SMALL), full, s])
	check(Countdown.REACH.keys() == Schiff.STAGES.keys() and Countdown.AIM.size() == Schiff.LAST - 1, "Eine Stufe hat keinen Text")

## Ein Spielstand mitten in Woche 10 kennt noch keine Richtung, in Woche 12 kommt kein Montag mehr.
func old() -> void:
	await at_week(10, ""); var d: Dictionary = JSON.parse_string(JSON.stringify(main.camp.to_dict())); d["team"]["projects"].erase("starship")
	var c := Campaign.new(1); c.from_dict(d); main.camp = c
	for v in main.views: v.camp = c
	await frames(4); quiet(); check(line() == "Sternenschiff startet nach Woche 12. Noch 2 Wochen!" and open().begins_with("Am Montag wählt ihr"), "Alter Stand: %s | %s" % [line(), open()]); fits("Alter Stand"); await frames(4); await shot("countdown_9_alter_stand")
	c.week = 12; check(line() == "Sternenschiff startet nach Woche 12. Letzte Woche!" and open() == "", "Alter Stand in Woche 12: %s | %s" % [line(), open()])
