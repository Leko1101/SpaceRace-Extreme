extends "res://tests/ui/helfer.gd"
## Countdown zum Sternenschiff im Wochenbericht nach Woche 1, 8, 9, 11 und 12: der richtige Satz, was noch fehlt, ohne Schiff wie früher,
## und alles passt auch bei 640 Pixeln Breite, in jeder Sprache.
## lauf: takt bild
const Report = preload("res://scripts/report.gd")
const Countdown = preload("res://scripts/countdown.gd")
const Schiff = preload("res://scripts/projects/starship.gd")
const Goods = preload("res://scripts/goods.gd")
const Lang = preload("res://scripts/lang.gd")
const W = preload("res://scripts/widgets.gd")
const SMALLEST := 640.0 - 24.0      # so viel Platz bleibt bei 640 Pixeln Breite

func test() -> void:
	var was: bool = Parts.playable["starship"]; var had: int = C.pad; Parts.playable["starship"] = true
	await after(1); expect(["Sternenschiff startet nach Woche 12"])
	await after(7); expect(["Sternenschiff startet nach Woche 12"])
	await after(8, ""); expect(["Sternenschiff startet nach Woche 12. Noch 3 Wochen!", "Am Montag wählt ihr die Richtung für euer Sternenschiff."])
	await after(9); expect(["Noch 2 Wochen, dann fliegt das Schiff zum Rand des Sonnensystems", "Für den nächsten Stern fehlt: Rumpf 1/3, Antrieb 1/2, Energie 1/4, Passagiere 1/5, Waren"])
	await after(11); expect(["Letzte Woche, dann fliegt das Schiff zum Rand des Sonnensystems", "Für den nächsten Stern fehlt: Rumpf 1/3, Antrieb 1/2, Energie 1/4, Passagiere 1/5, Waren"])
	await after(11, "menschen", true); expect(["Letzte Woche, dann fliegt das Schiff quer durch die Galaxis", "Euer Sternenschiff hat alles für die Reise quer durch die Galaxis."])
	await after(12); expect([]); check(main.camp.over, "Nach Woche 12 geht es weiter")
	Parts.playable["starship"] = false
	await after(9, ""); expect([])
	Parts.playable["starship"] = true; widest()
	Parts.playable["starship"] = was; C.pad = had; C.setup()

func ship() -> Schiff: return main.camp.team.projects["starship"]
func texts(wide := 1240.0) -> Array: return Report.outlook(main.camp, wide).map(func(l: Array) -> String: return l[0])

func expect(want: Array) -> void:
	check(texts() == want, "Bericht nach Woche %d: %s statt %s" % [main.report["week"], texts(), want])

## Beendet diese Woche im echten Spiel, mit beiden fertig, und zeigt den Bericht dazu. full: Dem Schiff fehlt nichts mehr.
func after(week: int, kind := "menschen", full := false) -> void:
	fresh(); var c = main.camp; c.decide(); c.week = week; c._plan_week(); c.plan["stage"] = "planung"
	if week >= Schiff.OPENS and kind != "": ship().start(c, kind, 0)
	if full: for p in Schiff.PARTS: ship().loads[p] = 3; ship().bonus[p] = 5
	await begin()
	for p in 2: c.set_ready(p, true)
	if c.last_ready(): c.launch_last(0); c.land(0, 150.0)
	for i in 120:
		if main.state == "bericht": break
		await process_frame
	check(main.state == "bericht" and main.report["week"] == week, "Kein Bericht nach Woche %d: %s" % [week, main.state])
	await frames(4); await shot("bericht_%d%s%s" % [week, "_alles_da" if full else "", "" if Parts.playable["starship"] else "_ohne_schiff"])

## Jeder Text, der vorkommen kann, passt ungekürzt in 640 Pixel Breite.
func widest() -> void:
	var before := Lang.now
	for lang: String in Lang.LANGS:
		Lang.choose(lang)
		for week in range(2, 13):
			for kind: String in [""] + Schiff.NEED.keys():
				for stage in [1, 2, 3]:
					fresh(); var c = main.camp; c.week = week; ship().kind = kind; var need: Dictionary = Schiff.need(kind, stage) if kind != "" else {}
					for p in need: ship().bonus[p] = need[p] - 1     # jedes Teil hat von allein schon 1
					var lines: Array = Report.outlook(c, SMALLEST)
					check(lines.size() == int(week >= Schiff.OPENS and Countdown.missing(c, Countdown.state(c)) != "") + 1, "%s, Woche %d, %s: %s" % [lang, week, kind, lines])
					for l in lines: check(W.text_width(l[0], l[1]) <= SMALLEST, "%s, Woche %d: zu breit (%d): %s" % [lang, week, W.text_width(l[0], l[1]), l[0]])
	Lang.choose(before)
