extends "res://tests/ui/helfer.gd"
## lauf: takt blind
## Der Bordcomputer im echten Spiel: Einstellung im Menü, Ziel wählen, Probeflug, Autopilot, selbst eingreifen, Navigator, Karte.
const Pilot = preload("res://scripts/pilot.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const Ship = preload("res://scripts/ship.gd")
const STACK := ["kapsel", "schirm", "hitzeschild", "tank_m", "luna", "trenner", "tank_l", "merkur"]

func ship(p: int): return main.views[p].ship

func launch(levels: Dictionary) -> void:
	fresh(); await begin()
	for p in 2:
		main.camp.team.levels.merge(levels, true); main.camp.progs[p].stack = STACK.duplicate(); main.camp.team.money = 9000
		main.views[p].launch()
	await frames(5)

## Keine Ansage darf breiter sein als das Feld einer Bildhälfte.
func fits(p: int) -> void:
	for text: Array in [ship(p).pilot.tell, ship(p).pilot.verdict(ship(p))] if ship(p).pilot != null else []:
		if not text.is_empty():
			var wide: float = W.text_width(text[0], Style.MEDIUM)
			if text.size() == 3: wide = maxf(wide, W.text_width(text[1], Style.SMALL))
			check(wide <= main.views[p].flight.size.x - 32.0, "Ansage zu breit (%d): %s" % [int(wide), text])

## Fliegt zum Mond, landet und kehrt aus der Umlaufbahn heim, ohne zu zeichnen, und misst jede Ansage in jeder Sprache.
func widths() -> void:
	var said := {}
	for flight in [["landung", Pilot.AUTO], ["mond", Pilot.AUTO], ["station", Pilot.AUTO], ["station", Pilot.PLAN]]:
		var s := Ship.new(STACK, {"computer": 3}); s.pilot = Pilot.new(Pilot.AUTO); s.pilot.choose(s, flight[0]); s.pilot.mode = flight[1]; s.next_stage(); var n := 0
		while s.outcome == "" and n < 60000:
			if s.pilot.done and s.pilot.goal != "heim": s.pilot.choose(s, "heim"); s.pilot.engaged = true
			if n % 12 == 0: s.predict()
			s.update(1.0 / 60.0); n += 1
			if n % 10 == 0 and not s.pilot.tell.is_empty(): said[RegEx.create_from_string("[0-9]").sub(s.pilot.tell[0] + "|" + s.pilot.tell[1], "8", true)] = true
		check(s.outcome in ["moon", "recovered"], "%s: %s" % [flight, s.outcome])
	print(said.size(), " verschiedene Ansagen"); var room: float = main.views[0].flight.size.x - 50.0       # Platz für mehrstellige Zahlen
	for lang in ["en", "es", "de"]:
		main.set_language(lang)
		for both: String in said:
			var wide := maxf(W.text_width(both.get_slice("|", 0), Style.MEDIUM), W.text_width(both.get_slice("|", 1), Style.SMALL))
			check(wide <= room, "%s, %d zu breit: %s" % [lang, int(wide - room), both])

## Ein Bild weiter. Der Flug läuft dabei achtmal so schnell, sonst dauert der Test eine Viertelstunde.
func fast(p: int) -> void:
	for i in 7: if ship(p) != null and ship(p).outcome == "": ship(p).update(1.0 / 60.0)
	await frames(1)

func test() -> void:
	widths()
	# Einstellung im Menü
	await frames(20)
	main.menu.open("bordcomputer"); await frames(15)
	check(main.menu.items.size() == 3 and main.computer == [Pilot.NAVI, Pilot.NAVI], "Voreinstellung: %s" % [main.computer])
	await press(0, "left"); check(main.computer == [Pilot.AUTO, Pilot.NAVI], "Links wählt nicht: %s" % [main.computer]); await shot("1_menue")
	await press(0, "down"); for i in 2: await press(0, "ok")
	check(main.computer == [Pilot.AUTO, Pilot.LEGACY], "Bestätigen wählt nicht: %s" % [main.computer])
	var cfg := ConfigFile.new(); cfg.load(main.SETTINGS_PATH); check(cfg.get_value("bordcomputer", "spieler1", "") == Pilot.AUTO and cfg.get_value("bordcomputer", "spieler2", "") == Pilot.LEGACY, "Nicht gespeichert")
	main.menu.open("titel"); await frames(3); await shot("2_titel")
	# Klassisch: kein Pilot, alles wie früher
	await launch({"computer": 3})
	check(ship(0).pilot != null and ship(0).pilot.engaged and ship(1).pilot == null and ship(1).sas == 0, "Stufen kommen nicht im Schiff an")
	main.set_computer(1, Pilot.NAVI); check(ship(1).pilot != null and ship(1).sas == 7, "Wechsel im Flug wirkt nicht")
	# Ziel wählen, Probeflug
	await press(0, "target"); check(ship(0).pilot.goal == "mond", "Zieltaste: %s" % ship(0).pilot.goal)
	for i in 9: if ship(0).pilot.goal != "station": await press(0, "target")
	check(ship(0).pilot.goal == "station" and ship(0).target == "station" and ship(0).pilot.engaged, "Station nicht gewählt")
	for i in 400: if ship(0).pilot.outlook().is_empty(): await frames(1)
	check(ship(0).pilot.outlook().size() == 2 and ship(0).pilot.outlook()[1], "Probeflug: %s" % [ship(0).pilot.outlook()]); check(ship(0).grounded and not ship(0).ignited, "Der Probeflug bewegt das Schiff"); fits(0); fits(1); main.set_language("de"); await shot("3_rampe")
	# Start. Person 1 rührt nichts mehr an, Person 2 folgt später den Ansagen.
	await press(0, "ok"); await press(1, "ok"); await frames(200); check(ship(0).altitude() > 5.0, "Der Autopilot hebt nicht ab"); await shot("4_start")
	ship(1).throttle = 1.0
	var mapped := false; var burned := false
	for i in 5000:
		if ship(0).pilot.done or ship(0).outcome != "" or not main.views[0].flight.visible: break
		if i % 10 == 0: fits(0)
		if not mapped and not ship(0).pilot.route(ship(0)).is_empty() and ship(0).pilot.burn["kind"] == "ort" and ship(0).skip_left <= 0.0:
			mapped = true; await press(0, "map"); await frames(20); await shot("5_karte"); await press(0, "map")
		if mapped and not burned and ship(0).pilot.burn.get("live", false): burned = true; await frames(20); await shot("6_zuendung")
		await fast(0)
	check(mapped and burned and ship(0).pilot.done and ship(0).outcome == "", "Nicht an der Station: %s %s" % [ship(0).outcome, ship(0).pilot.stuck])
	check(ship(0).target_relative("station")[4] < 2500.0, "Zu weit weg: %d m" % ship(0).target_relative("station")[4]); await frames(20); await shot("7_station")
	# Heim und dabei selbst eingreifen
	for i in 9: if ship(0).pilot.goal != "heim": await press(0, "target")
	check(not ship(0).pilot.engaged, "Ein neues Ziel übernimmt ungefragt das Steuer"); await frames(10); await shot("8_aus")
	await press(0, "sas"); check(ship(0).pilot.engaged, "Die Taste schaltet ihn nicht ein"); await frames(30)
	await press(0, "left"); check(not ship(0).pilot.engaged, "Lenken nimmt ihm nicht das Steuer")
	await press(0, "sas")
	for i in 5000:
		if ship(0) == null or ship(0).outcome != "": break
		if i % 10 == 0: fits(0)
		await fast(0)
	check(ship(0).outcome == "recovered", "Heimflug: %s" % ship(0).outcome)
