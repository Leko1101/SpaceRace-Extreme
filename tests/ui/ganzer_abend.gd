extends "res://tests/ui/helfer.gd"
## Ganze Abende im Schnelldurchlauf: zwölf Wochen von der ersten Besprechung bis zum Titelbild, mit echten Tasten für Besprechungen,
## Wochenende, Berichte, Abschied, Ende und Bilanz. Nur Flüge und Module kommen aus dem Test. Jede Runde erreicht ein anderes Ende:
## ohne jeden Erfolg den Rand des Sonnensystems, mit Station und Mondbasis den nächsten Stern, mit einem Zukunftsprojekt die Galaxis.
## Bilder: SHOTS=/ordner setzen und die Datei allein starten, siehe beispiel.gd.
const Goods = preload("res://scripts/goods.gd")
const Lang = preload("res://scripts/lang.gd")
const Projects = preload("res://scripts/projects/index.gd")
const W = preload("res://scripts/widgets.gd")
const Style = preload("res://scripts/style.gd")
const Schiff = preload("res://scripts/projects/starship.gd")
const Start = preload("res://tests/bots/sternenstart.gd")
## Ein Grundriss, bei dem alles arbeitet. Das besondere Modul kommt auf (1, 1).
const PLAN := [["rumpf", 2, 2], ["rumpf", 4, 2], ["wohnen", 3, 1], ["wohnen", 3, 3], ["antrieb", 1, 2], ["antrieb", 5, 2], ["solar", 3, 0], ["solar", 3, 4]]

var asked: Array = []               # alle Fragen dieser Runde: [Woche, Schritt]
var run := ""

func ship() -> Schiff: return main.camp.team.projects["starship"]

func test() -> void:
	var had: int = C.pad; var before: Dictionary = Parts.playable.duplicate()
	check(Parts.playable["starship"], "Das Sternenschiff ist nicht eingeschaltet"); for k in Projects.future: Parts.playable[k] = false
	C.pad = 0; C.setup(); await evening("ohne Erfolg", "menschen", 1)
	C.pad = -1; C.setup(); await evening("mit Mondbasis", "forschung", 2)
	Parts.playable["hotel"] = true; C.pad = 0; C.setup(); await evening("mit Zukunftsprojekt", "industrie", 3); Parts.playable["hotel"] = false
	await hidden_meeting(); await old_save(); narrow()
	C.pad = had; C.setup(); Parts.playable = before

func say(cond: bool, what: String) -> void: check(cond, "%s, Woche %d: %s" % [run, main.camp.week, what])

## Wartet, bis cond gilt, höchstens so viele Bilder.
func until(cond: Callable, most := 240) -> void:
	for i in most: if cond.call(): return
	else: await process_frame

func hold(p: int, action: String, secs: float) -> void:
	Input.action_press("p%d_%s" % [p, action]); await create_timer(secs).timeout; Input.action_release("p%d_%s" % [p, action]); await frames(2)

## Beendet das Spiel und öffnet es wieder: Alles kommt aus der Datei.
func reload() -> void:
	var was := JSON.stringify(main.camp.to_dict()); main.save_game(); main._use({}); check(main.load_game(), run + ": Der Stand lädt nicht")
	for v in main.views: v.camp = main.camp
	say(JSON.stringify(main.camp.to_dict()) == JSON.stringify(JSON.parse_string(was)) or main.camp.to_dict().hash() == JSON.parse_string(was).hash() or _same(main.camp.to_dict(), JSON.parse_string(was)), "Nach dem Laden ist etwas anders")
	main.state = "titel"; main.continue_game(); await frames(20)

## Gleich bis auf Komma- und ganze Zahlen, denn JSON kennt nur Kommazahlen.
func _same(a, b) -> bool:
	if a is Dictionary: return b is Dictionary and a.size() == b.size() and a.keys().all(func(k) -> bool: return b.has(str(k)) and _same(a[k], b[str(k)]))
	if a is Array: return b is Array and a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return _same(a[i], b[i]))
	return is_equal_approx(a, b) if (a is int or a is float) and (b is int or b is float) else a == b

# --- Eine Woche ----------------------------------------------------------------------------

## Beantwortet alle Fragen der Besprechung mit Tasten und stimmt dem Plan zu. want: Schritt -> Antwort, sonst gilt die erste.
func meeting(want: Dictionary) -> void:
	await until(func() -> bool: return main.draft.age > 0.3); var c = main.camp; var guard := 0
	while c.asking() and guard < 20:
		guard += 1; var stage: String = c.plan["stage"]; asked.append([c.week, stage])
		if stage == "leute": await press(c.plan["turns"][0], "ok"); await frames(4); continue
		if stage == "abschied": await farewell(); c = main.camp; continue
		var i: int = c.choices().find(want.get(stage, c.choices()[0])); say(i >= 0, "%s kennt die Antwort nicht: %s" % [stage, c.choices()])
		for p in 2:
			for k in 6: if main.draft.cursors[p] != i: await press(p, "right")
			await press(p, "ok")
		await frames(6); say(c.plan["stage"] != stage, "Die Frage %s bleibt offen" % stage)
	say(c.plan["stage"] == "planung", "Nach den Fragen kommt %s" % c.plan["stage"])
	await until(func() -> bool: return main.draft.age > 0.3)
	await contracts()
	for p in 2:
		for i in 8: if main.draft.cursors[p] != c.weekly().size(): await press(p, "down")
		await press(p, "ok")
	await until(func() -> bool: return main.state == "spiel" and main.views[0].active); say(main.state == "spiel" and not main.draft.visible, "Die Werkstatt öffnet nicht: %s" % main.state)

## Hier nimmt das Team Wochenaufträge an, bevor beide zustimmen. Diese Abende kommen ohne aus, ganze_runde.gd nicht.
func contracts() -> void: pass

## Zwei Leute an Bord, falls Platz ist, mitten in der Frage gespeichert. Dann stimmen beide zu.
func farewell() -> void:
	await shot("%s_abschied" % run); var many: int = main.camp.team.crew.members.size()
	for p in mini(2, many):
		for i in p: await press(p, "right")
		await press(p, "ok")
	say(ship().aboard.size() == mini(2, many), "An Bord sind %s" % [ship().aboard])
	var aboard: Array = ship().aboard.duplicate(); await reload(); say(main.state == "auswahl" and main.camp.plan["stage"] == "abschied" and ship().aboard == aboard, "Der Abschied geht nach dem Laden nicht weiter: %s" % main.state)
	await until(func() -> bool: return main.draft.age > 0.3)
	for p in 2:
		for i in 4: if main.draft.cursors[p] != many: await press(p, "down")
		await press(p, "ok")
	await frames(6); say(ship().farewell, "Der Abschied endet nicht")

## p startet das Sternenschiff mit echten Tasten. Den Flug selbst rechnet der Test schnell durch, mit echten Tasten fliegt ihn sternenstart_ganz.gd.
func liftoff(p: int) -> void:
	var c = main.camp; var v = main.views[p]; await frames(4); say(c.last_ready() and main.state == "spiel", "Das Startfenster ist nicht offen: %s, %s" % [main.state, c.used])
	v.hangar.set_tab(0); await frames(4); await shot("%s_startfenster" % run); await press(p, "ok"); await frames(4); say(v.mode == "flug" and v.last and v.ship.busy != null, "Das Sternenschiff startet nicht: %s" % v.mode)
	if v.mode != "flug": return
	var hand := Start.Hand.new(); hand.rng.seed = 1; var s = v.ship; var l = s.challenges["launch"]
	while s.outcome == "": hand.fly(s, l, 1.0 / 60.0); s.update(1.0 / 60.0)
	await until(func() -> bool: return v.mode == "ergebnis"); say(v.mode == "ergebnis" and s.outcome == "away", "Keine Abrechnung nach dem Start: %s, %s" % [v.mode, s.outcome]); await shot("%s_startflug" % run); await press(p, "ok")

## Beide beenden die Woche mit der echten Taste und lesen den Bericht.
func week_end() -> void:
	var c = main.camp; var now: int = c.week
	for p in 2: await hold(p, "abort", 1.4)
	if now == c.WEEKS and ship().kind != "": await liftoff(c.lead())
	await until(func() -> bool: return main.state == "bericht"); say(main.state == "bericht", "Die Woche endet nicht: %s, fertig %s" % [main.state, c.ready])
	say(c.over if now == c.WEEKS else c.week == now + 1, "Nach Woche %d kommt %d, vorbei %s" % [now, c.week, c.over])
	if now == c.WEEKS: await shot("%s_bericht" % run)
	for i in 12: if main.state == "bericht": await create_timer(0.4).timeout; await press(i % 2, "ok")
	await frames(6)

# --- Eine Runde ------------------------------------------------------------------------------

func finish(p, what: String) -> void:
	if p.kind == "": p.start(main.camp, what, 0)
	p.finished.append([what, main.camp.week]); p.project = {}

## Zwölf Wochen bis zu diesem Ende.
func evening(name: String, kind: String, stage: int) -> void:
	run = name; asked = []; fresh(stage); main._start(); await frames(20); var c = main.camp
	for week in range(1, c.WEEKS + 1):
		say(c.week == week and main.state == "auswahl", "Keine Besprechung in Woche %d: %s" % [week, main.state])
		await meeting({"schiff": kind, "route": "hotel", "richtung": "menschen", "ort": "ebene"}); c = main.camp
		if stage > 1:
			if week == 3: c.find("s_orbit")["done"] = 3; finish(c.team.station, "forschung")
			if week == 6: finish(c.team.base, "industrie")
			if week == 9 and stage == 3: stars(); finish(c.team.projects["hotel"], "menschen")
			if week == 10: c.team.money = 50000; build(PLAN + [[ship().projects[kind]["special"], 1, 1]])
			if week == 11: pack(stage)
		if week in [11, 12]:                    # in der Werkstatt schließen, vor und nach dem Abschied
			await reload(); c = main.camp; say(main.state == "spiel" and c.week == week and ship().kind == kind and ship().farewell == (week == 12), "Nach dem Laden: %s, %s" % [main.state, ship().kind]); await until(func() -> bool: return main.views[0].active); await frames(4)
		if week == 12:
			for p in 2: main.views[p].hangar.set_tab(5); main.views[p].hangar.tabs["sites"].choose("starship")
			await frames(4); await shot("%s_werkstatt" % run); say(ship().status(c)["stage"] == stage, "Das Schiff schafft Stufe %d: %s" % [ship().status(c)["stage"], ship().status(c)["missing"]])
		await week_end()
	await finale(stage)
	var steps: Array = asked.map(func(a: Array) -> String: return a[1])
	say(asked.has([9, "schiff"]) and steps.count("schiff") == 1 and steps.count("abschied") == 1 and asked.has([12, "abschied"]), "Fragen: %s" % [asked]); say(steps.has("route") == (stage == 3), "Zukunftsprojekt: %s" % [asked])
	print("%s: Fragen %s" % [run, asked])

## Das Hotel bekommt Module, damit es etwas zum Schiff beiträgt.
func stars() -> void:
	var h = main.camp.team.projects["hotel"]; say(h.picked and not h.modules.is_empty(), "Das Hotel beginnt nicht")
	for m in h.modules: m["state"] = "gebaut"

func build(list: Array) -> void:
	var c = main.camp; var z := ship()
	for m in list:
		var problem: String = c.add_module(0, m[0], Vector2i(m[1], m[2]), z); say(problem == "", "%s: %s" % [m, problem])
		problem = c.build_module(0, z.modules[-1]["uid"]); say(problem == "", "%s: %s" % [m, problem])
	z.add("rumpf", Vector2i(2, 1)); var uid: String = z.modules[-1]["uid"]; say(z.build_problem(uid) == "", "Freies Feld gesperrt: %s" % z.build_problem(uid)); z.modules.pop_back()

## Verlädt so lange, bis das Schiff diese Stufe schafft, mit den Regeln des Spiels.
func pack(stage: int) -> void:
	var c = main.camp; var z := ship()
	for g in Goods.KEYS: c.team.goods[g] = 40
	for i in 12:
		var now := z.status(c)
		if now["stage"] >= stage: break
		var open := Schiff.PARTS.filter(func(p: String) -> bool: return z.equip_problem(c, p) == "")
		open.sort_custom(func(a: String, b: String) -> bool: return now["parts"][a]["need"] - now["parts"][a]["value"] > now["parts"][b]["need"] - now["parts"][b]["value"])
		if open.is_empty(): break
		z.equip(c, 0, open[0])

## Das Ende, die Bilanz und zurück zum Titelbild. Danach geht es vom Titel aus noch einmal.
func finale(stage: int) -> void:
	say(main.state == "ende" and ship().departed["stage"] == stage and main.ending.stage == stage, "Statt Ende %d kommt %s: %s" % [stage, main.state, ship().departed.get("stage")])
	await create_timer(1.2).timeout; await press(0, "ok"); await frames(4); say(main.state == "ende" and main.ending.time >= main.ending.finale(), "Der Flug lässt sich nicht überspringen"); await create_timer(1.7).timeout; await shot("%s_ende" % run)
	await press(1, "ok"); await frames(4); say(main.state == "bilanz", "Nach dem Ende kommt %s" % main.state); await create_timer(1.7).timeout; await shot("%s_bilanz" % run)
	await reload(); say(main.state == "ende", "Eine fertige Runde zeigt nach dem Laden %s" % main.state); await create_timer(1.2).timeout; await press(1, "ok"); await create_timer(1.7).timeout; await press(0, "ok"); await frames(4); say(main.state == "bilanz", "Nach dem zweiten Ende kommt %s" % main.state)
	await create_timer(1.7).timeout; await press(0, "ok"); await frames(4); say(main.state == "titel", "Nach der Bilanz kommt %s" % main.state)

# --- Laden ---------------------------------------------------------------------------------------

## Eine fertige Runde aus der Besprechung einer neuen heraus laden: Nichts darf über dem Ende und der Bilanz liegen.
func hidden_meeting() -> void:
	run = "Laden aus der Besprechung"; say(main.write_save(main.slot_path(0)), "Speichern"); main.start_new(); await frames(20); say(main.state == "auswahl" and main.draft.visible, "Keine neue Runde: %s" % main.state)
	await press(0, "menu"); await frames(4); say(main.state == "pause", "Keine Pause"); say(main.load_slot(main.slot_path(0)), "Platz 1 lädt nicht"); await frames(6)
	say(main.state == "ende" and not main.draft.visible, "Die Besprechung liegt über dem Ende"); await create_timer(1.2).timeout; await press(0, "ok"); await create_timer(1.7).timeout; await press(0, "ok"); await frames(4)
	say(main.state == "bilanz" and not main.draft.visible, "Die Besprechung liegt über der Bilanz: %s" % main.state)
	# Dasselbe ohne Schiff: eine Runde aus der Zeit davor geht gleich zur Bilanz
	ship().departed = {}; main.write_save(main.slot_path(1)); main.start_new(); await frames(20); await press(0, "menu"); await frames(4); main.load_slot(main.slot_path(1)); await frames(6)
	say(main.state == "bilanz" and not main.draft.visible, "Alte fertige Runde: %s, Besprechung sichtbar %s" % [main.state, main.draft.visible])

## Ein Stand aus Woche 12 ohne Sternenschiff spielt zu Ende und bekommt das erste Ende.
func old_save() -> void:
	run = "Alter Stand"; fresh(5); main.camp.week = 12; main.camp.decide(); for p in 2: main.camp.agree(p)
	main.save_game(); var data: Dictionary = main._read(main.SAVE_PATH); data["campaign"]["team"]["projects"].erase("starship")
	main._use(data); main.state = "titel"; main.continue_game(); await until(func() -> bool: return main.state == "spiel" and main.views[0].active); await frames(4); say(ship().kind == "", "Der alte Stand hat schon eine Richtung")
	await week_end(); say(main.state == "ende" and ship().departed["stage"] == 1, "Kein Ende: %s" % main.state)

## Im letzten Bild ist es eng, in jeder Sprache: „ihr beide“ steht vor dem ersten Gesicht, Name, Kästchen und Zahl stehen in einer Zeile.
func narrow() -> void:
	var before := Lang.now
	for lang: String in Lang.LANGS:
		Lang.choose(lang); check(W.text_width("ihr beide", Style.SMALL) <= 70.0, lang + ": „ihr beide“ ragt in das nächste Gesicht")
		var names: Array = Schiff.PARTS.map(func(p: String) -> String: return Schiff.PART_INFO[p]["name"]) + Goods.KEYS.map(func(g: String) -> String: return Goods.LIST[g]["name"])
		for n: String in names: check(W.text_width(n, Style.SMALL) <= 90.0, "%s: %s ist zu breit" % [lang, n])
	Lang.choose(before)
