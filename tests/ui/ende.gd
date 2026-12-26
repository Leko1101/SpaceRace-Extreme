extends "res://tests/ui/helfer.gd"
## Die drei Enden: jedes Schiff, das starten kann, mit und ohne Leute, Richtung und Module, auch nach dem Laden eines alten Stands.
## Texte passen, nichts überdeckt sich, und eine festgehaltene Taste überspringt nichts.
## Bilder: SHOTS=/ordner setzen und die Datei allein starten, siehe beispiel.gd. tests/ci.sh malt keine, der Test liest keine Bildpunkte.
const Ending = preload("res://scripts/ending.gd")
const Crew = preload("res://scripts/crew.gd")
const Goods = preload("res://scripts/goods.gd")
const Schiff = preload("res://scripts/projects/starship.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")

var ending := Ending.new()
var live := false                   # läuft das Ende, wie es in main.gd laufen würde?
var went := 0                       # so oft ging es zur Bilanz weiter

func ship(): return main.camp.team.projects["starship"]

## So viele Leute gehören zur Besatzung, die ersten davon fliegen mit. Güte und Waren je Etappe wie nach einer echten Runde.
func ready_ship(kind: String, stage: int, crew := 4, flying := 2) -> void:
	fresh(); var c = main.camp; c.decide(); c.team.crew.members.clear()
	for id in Crew.PEOPLE.keys().slice(0, crew): c.team.crew.join(id)
	c.week = c.WEEKS; c.plan["stage"] = "fertig"; var z = ship()
	if kind != "": z.start(c, kind, 0)
	z.aboard = c.team.crew.members.slice(0, flying); z.farewell = true
	if stage > 1:
		for part in Schiff.PARTS: z.add_bonus(part, Schiff.need(kind, stage)[part] - 1 - stage + 1); z.loads[part] = stage - 1

## Die letzte Woche endet wirklich, und das Schiff startet dabei von selbst.
func launch() -> void:
	for p in 2: main.camp.agree(p)
	main.report = main.camp.next_week()

func frame() -> void:
	if not live: return
	ending.step(1.0 / 60.0)
	if ending.press(): went += 1; live = false

func start() -> void:
	main._pause("probe"); went = 0; ending.open(); live = true

func jump(to: float) -> void:
	ending.time = to - 1.0 / 60.0; await frames(2)

func test() -> void:
	var before: Dictionary = Parts.playable.duplicate(); var had: int = C.pad; Parts.playable["starship"] = true
	ending.main = main; process_frame.connect(frame); main.overlay.draw.connect(func(): if live: ending.draw())
	await endings(); await odd(); await keys(); await saves()
	live = false; await frames(2)
	C.pad = had; C.setup(); Parts.playable = before

## Alle drei Enden in jeder Richtung, dazu jede Zahl von Leuten an Bord.
func endings() -> void:
	for stage in [1, 2, 3]: for kind in Schiff.KINDS:
		var flying: int = [0, 2, 4, 8, 5, 3, 1, 6, 7][(stage - 1) * 3 + Schiff.KINDS.find(kind)]
		ready_ship(kind, stage, 8, flying); launch(); var name := "%d_%s" % [stage, kind]
		check(main.camp.over and Ending.due(main.camp) and ship().departed["stage"] == stage, "%s: Start mit Stufe %s" % [name, ship().departed.get("stage")])
		start(); await frames(25)
		check(ending._jobs.is_empty(), "%s: Bilder und Töne sind nicht fertig" % name)
		if kind == "industrie":
			for k in stage: await jump(3.0 if k == 0 else ending._arrival(k) + 1.0); fits(name); await shot("ende_%s_flug%d" % [name, k])
			await jump(ending._arrival(1) - 0.8); await shot("ende_%s_schnell" % name)
		await finale(name)
		check(ending.aboard().size() == flying and ending.at_home().size() == 8 - flying, "%s: %s an Bord, %s zu Hause" % [name, ending.aboard(), ending.at_home()])
		var missing: Array = ship().departed["status"]["missing"]; check(ending.lacking().size() == missing.size(), "%s: Es fehlt %s, im Bild %s" % [name, missing, ending.lacking()])
		for i in missing.size(): check(missing[i].begins_with("%s: %d von %d" % ending.lacking()[i]), "%s: %s statt %s" % [name, ending.lacking()[i], missing[i]])
		check((stage == 3) == missing.is_empty(), "%s: missing %s" % [name, missing])

func finale(name: String) -> void:
	await jump(ending.finale() + ending.READY + 0.5); fits(name); check(live and went == 0, name + ": Es ging von allein weiter"); await shot("ende_%s" % name)

## Jede Fläche liegt im Bild und über der Tastenhilfe, keine überdeckt eine andere, alle Zeilen passen in ihre Spalten.
func fits(name: String) -> void:
	var s: Vector2 = main.overlay.size; var all: Array = ending.boxes
	check(not all.is_empty(), name + ": Kein Text")
	for i in all.size():
		check(Rect2(0, 0, s.x, s.y - 58.0).encloses(all[i]), "%s: Fläche %s ragt hinaus" % [name, all[i]])
		for j in i: check(not all[i].intersects(all[j]), "%s: %s überdeckt %s" % [name, all[i], all[j]])
	for t in [[ending.title(), 44], [ending.sentence(), 20]]: check(W.text_width(t[0], t[1]) < s.x - 80.0, "Zu lang: " + t[0])
	if ending.stage < 3: check(W.text_width("Für %s hat noch gefehlt" % Schiff.STAGES[ending.stage + 1]["to"], Style.MEDIUM) <= 480.0, name + ": Überschrift zu lang")
	for id in Crew.PEOPLE: check(W.text_width(Crew.first_name(id), Style.SMALL) <= 60.0, "Name zu lang: " + id)

## Ohne Richtung, ohne Besatzung, mit einem Modul und als Ergebnis ohne die Einzelheiten. Nur was gestartet ist, hat ein Ende.
func odd() -> void:
	ready_ship("", 1, 0, 0); check(not Ending.due(main.camp), "Vor dem Start gibt es schon ein Ende"); launch()
	check(ship().departed["kind"] == "" and "Sternenschiff" in ending_our(), "Ohne Richtung: %s" % ship().departed); start(); await frames(25); await jump(3.0); await shot("ende_ohne_flug"); await finale("ohne_alles")
	check(ending.aboard().is_empty() and ending.at_home().is_empty() and ending.lacking().size() == 7, "Ohne alles: %s" % [ending.lacking()])
	# Wer an Bord ist, bleibt es, auch wenn die Plätze nicht mehr reichen
	ready_ship("menschen", 1, 4, 4); check(ship().seats() < 4, "Zu viele Plätze für diesen Test"); launch(); start(); await finale("voll"); check(ending.aboard().size() == 4 and ending.at_home().is_empty(), "Mehr Leute als Plätze")
	ship().departed = {"stage": 2}; ship().aboard = ["niemand"]; start(); await finale("karg"); check(ending.aboard().is_empty() and ending.lacking().is_empty(), "Ergebnis ohne Einzelheiten")
	# Das Projekt war aus: kein Schiff, kein Ende
	Parts.playable["starship"] = false; ready_ship("", 1); launch(); check(main.camp.over and not Ending.due(main.camp), "Ohne Projekt gibt es ein Ende"); Parts.playable["starship"] = true

func ending_our() -> String: ending.open(); return ending._our()

func hold(p: int, down: bool) -> void:
	var e: InputEvent
	if p == 1 and C.has_pad(): e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS["ok"]
	else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[p]["ok"][0]
	e.pressed = down; Input.parse_input_event(e); await frames(2)

## Tastatur, Controller und Ersatztasten: Der erste Druck springt zur Ankunft, der zweite zur Bilanz.
func keys() -> void:
	ready_ship("forschung", 2); launch()
	for pad in [0, -1]:
		C.pad = pad; C.setup()
		for p in 2:
			var who := "Person %d, %s" % [p + 1, "Controller" if pad == 0 else "Ersatztasten"]
			await hold(p, true); start(); await frames(4); ending.time = 2.0; await frames(20)
			check(ending.time < 3.0 and not ending.free[p], who + ": Die gehaltene Taste überspringt")
			await press(1 - p, "ok"); check(ending.time >= ending.finale(), who + " hält, und die andere Person kann nicht überspringen")
			await jump(ending.finale() + 2.0); check(live, who + ": Die gehaltene Taste führt zur Bilanz")
			await hold(p, false); check(live, who + ": Loslassen führt zur Bilanz"); await press(p, "ok"); check(went == 1 and not live, who + ": Es geht nicht zur Bilanz")
			start(); await frames(4); await press(p, "ok"); check(ending.time < 1.0, who + ": Zu früh übersprungen"); ending.time = 2.0
			await press(p, "ok"); await press(p, "ok"); check(ending.time >= ending.finale() and live, who + ": Zweimal schnell drücken überspringt den Text")

## Nach dem Laden sieht es gleich aus. Ein alter Stand ohne Schiff spielt die letzte Woche und bekommt auch ein Ende.
func saves() -> void:
	ready_ship("menschen", 2, 6, 3); launch(); start(); var a := [ending.title(), ending.sentence(), ending.aboard(), ending.at_home(), ending.lacking()]; live = false
	main.save_game(); main.load_game(); check(Ending.due(main.camp), "Nach dem Laden gibt es kein Ende"); start(); await finale("geladen")
	check(a == [ending.title(), ending.sentence(), ending.aboard(), ending.at_home(), ending.lacking()], "Nach dem Laden anders: %s" % [a])
	ready_ship("", 1); var d: Dictionary = JSON.parse_string(JSON.stringify(main.camp.to_dict())); d["team"].erase("projects"); live = false
	main.camp.from_dict(d); check(not Ending.due(main.camp), "Alter Stand hat schon ein Ende"); launch(); check(Ending.due(main.camp) and main.camp.over, "Alter Stand startet nicht"); start(); await finale("alter_stand")
