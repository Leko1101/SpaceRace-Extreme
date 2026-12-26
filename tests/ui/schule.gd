extends "res://tests/ui/helfer.gd"
## Spielt die ganze Flugschule mit echten Tasten: links die Tastatur, rechts der Controller. Beide tun nur, was die Schule ansagt.
## Dazu ein Absturz, ein abgebrochener Flug, das Überspringen und der Beweis, dass kein Spielstand sich ändert.
## Bilder: SHOTS=/ordner.

var down := [{}, {}]                # gehaltene Tasten je Person
var seen := [{}, {}]                # Schritte, die drankamen
var wait_until := [0, 0]
var tick := 0

func test() -> void:
	C.pad = 0; C.setup()            # die Ereignisse kommen aus diesem Test, ein Gerät ist nicht nötig
	main._use({}); main.camp.team.money = 777; main.camp.week = 3; main.save_game(); main.write_save(main.slot_path(0)); main.has_save = true
	main.state = "titel"; main.menu.open("titel"); await frames(20)
	var before := files(); var camp: String = JSON.stringify(main.camp.to_dict())
	await shot("schule_titel")
	await edges(before)
	await enter()
	var n := 0
	RenderingServer.render_loop_enabled = false     # gezeichnet wird nur für Bilder, das spart fast die ganze Zeit. Braucht den festen Takt
	while main.school and n < 60 * 900:
		for p in 2: act(p)
		await process_frame; n += 1; tick += 1
	RenderingServer.render_loop_enabled = true
	check(not main.school, "Die Schule endet nicht: %s, %s" % [step_of(0), step_of(1)])
	for p in 2:
		for a in down[p].keys(): hold(p, a, false)
		for s in ["bauen", "neigen", "schub", "forschen", "anheften", "kurve", "karte", "scheitel", "quer", "bremsen", "landen", "montag", "ende"]:
			check(seen[p].has(s), "Person %d hat den Schritt %s nie gesehen" % [p + 1, s])
	print("fertig nach %d s Spielzeit" % (n / 60))
	check(main.state == "titel" and main.menu.page == "titel", "Nach der Schule nicht auf dem Titelbild")
	check(files() == before, "Die Schule hat einen Spielstand verändert")
	check(main.camp.team.money == 777 and main.camp.week == 3 and JSON.parse_string(JSON.stringify(main.camp.to_dict())) == JSON.parse_string(camp), "Die Runde von vorher ist nicht zurück")
	await frames(20); await press(0, "ok"); await frames(20)
	check(main.state in ["spiel", "auswahl"] and main.camp.week == 3 and main.views[0].school == null, "Weiterspielen geht nach der Schule nicht")

func files() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at("user://"): out[f] = FileAccess.get_file_as_string("user://" + f)
	return out

func enter() -> void:
	main.menu.open("titel"); await frames(15)
	var row: int = main.menu.items.map(func(i): return i[0]).find("Flugschule")
	while main.menu.cursor != row: await press(0, "down")
	await press(0, "ok"); await frames(10)
	check(main.school and main.state == "spiel" and step_of(0) == "bauen", "Die Schule öffnet nicht")

func step_of(p: int) -> String:
	return main.views[p].school.id() if main.views[p].school != null else "zu"

## Start zu früh, Umbau vor dem Start, Absturz, Abbruch, Überspringen und das Pausenmenü.
func edges(before: Dictionary) -> void:
	await enter()
	var v = main.views[0]; var s = v.school
	await shot("schule_1_bauen")
	await press(0, "start"); check(v.mode == "hangar" and s.id() == "bauen", "Start ohne Triebwerk")
	v.prog.stack.append("funke"); await frames(3); check(s.id() == "start", "Fertig gebaut, aber nicht weiter: %s" % s.id())
	v.prog.stack.erase("schirm"); await frames(3); check(s.id() == "bauen" and s.mark == "schirm", "Fehlender Schirm fällt nicht auf")
	v.prog.stack.insert(1, "schirm"); await frames(3)
	await press(0, "start"); check(v.mode == "flug" and v.simulation, "Kein Übungsflug"); await press(0, "ok"); await frames(30); check(s.id() == "steigen", "Nach dem Zünden: %s" % s.id())
	v.ship.impact_speed = 50.0; v.ship.outcome = "crash"; await frames(130)
	check(v.mode == "ergebnis" and s.id() == "start" and s.note != "", "Nach dem Absturz: %s" % s.id()); await shot("schule_2_absturz")
	await press(0, "remove"); check(v.mode == "flug" and s.id() == "zuenden", "Nochmal nach dem Absturz: %s" % s.id())
	hold(0, "abort", true); await frames(80); hold(0, "abort", false); await frames(5); check(v.mode == "ergebnis" and s.id() == "start", "Nach dem Abbruch: %s" % s.id())
	await press(0, "ok"); await frames(3); await press(0, "payload"); check(s.id() == "labor", "Überspringen führt zu %s" % s.id())
	await press(0, "tab_next"); await press(0, "payload"); check(s.id() == "bauplan" and s.keys[0][0] == "tabs", "Lektion 3 beginnt mit %s" % s.id())
	for m in ["abort"]: hold(0, m, true); await frames(90); hold(0, m, false); check(not v.camp.ready[0], "In der Schule endet die Woche")
	await press(0, "payload"); check(s.card() and s.id() == "montag", "Lektion 4 beginnt mit %s" % s.id()); await frames(3); await shot("schule_9_karte")
	await press(0, "tab_next"); check(v.hangar.tab == 1, "Hinter der Karte wechselt der Reiter")
	await press(1, "menu"); await frames(12)
	check(main.state == "pause" and not main.menu.items.any(func(i): return i[0] in ["Speichern", "Neues Spiel", "Spielstand laden"]), "Pause in der Schule: %s" % [main.menu.items]); await shot("schule_pause")
	main.save_game(); check(files() == before, "Speichern in der Schule")
	await press(0, "up"); await press(0, "ok"); await frames(5)
	check(not main.school and main.state == "titel" and files() == before and main.camp.team.money == 777, "Beenden aus der Pause")

func hold(p: int, a: String, on: bool) -> void:
	if down[p].get(a, false) == on: return
	down[p][a] = on
	var e: InputEvent
	if p == 1 and a in ["thr_up", "thr_down"]:
		e = InputEventJoypadMotion.new(); e.device = 0; e.axis = C.PAD_AXES[a][0]; e.axis_value = 1.0 if on else 0.0
	elif p == 1:
		e = InputEventJoypadButton.new(); e.device = 0; e.button_index = C.PAD_BUTTONS[a]; e.pressed = on
	else:
		e = InputEventKey.new(); e.physical_keycode = C.KEYS[p][a][0]; e.pressed = on
	Input.parse_input_event(e)

## Kurzer Druck, danach eine Denkpause.
func tap(p: int, a: String) -> void:
	hold(p, a, true); wait_until[p] = tick + 20
	get_tree_later(func() -> void: hold(p, a, false))
func get_tree_later(what: Callable) -> void:
	await process_frame; await process_frame; what.call()

## Ein Mensch, der genau tut, was da steht: Er sieht nur Ansage, Tasten, Rahmen und Zeiger.
func act(p: int) -> void:
	var v = main.views[p]; var s = v.school
	if s == null: return
	if not seen[p].has(s.id()):
		seen[p][s.id()] = true
		if OS.has_environment("SHOTS"): later_shot("schule_p%d_%s_%d" % [p + 1, s.id(), s.lesson() + 1])
	if s.id() == "labor": main.camp.team.money = 0          # Übungsgeld schon ausgegeben: Forschen muss trotzdem gehen
	var want: Array = s.keys.map(func(k: Array) -> String: return k[0])
	# Lenken und Schub laufen durchgehend, ein bisschen ungenau wie von Hand
	var off := 0.0 if is_nan(s.aim) or v.mode != "flug" else s.aim - s.tilt() as float
	if tick % 12 == 0 or absf(off) < 3.0:
		hold(p, "right", off > 5.0); hold(p, "left", off < -5.0)
	if v.mode == "flug":
		var up: bool = "thr" in want and s.id() in ["kurve", "quer", "bremsen"]
		var cut: bool = "thr" in want and not up
		hold(p, "thr_up", up); hold(p, "thr_down", cut)
	if tick < wait_until[p] or tick < 30: return
	var h = v.hangar
	if "abort" in want: hold(p, "abort", true); return
	hold(p, "abort", false)
	if want.is_empty(): return
	match want[0]:
		"tabs": tap(p, "tab_next")
		"slot":
			if p == 1: hold(1, "thr_up", true); wait_until[p] = tick + 20; get_tree_later(func() -> void: hold(1, "thr_up", false))
			else: tap(p, "slot_next")
		"start", "ok", "map", "skip", "remove": tap(p, want[0])
		"move":
			if s.id() == "start": tap(p, "ok" if h.on_launch else "down")
			elif s.id() == "bauen":
				if h.on_launch: tap(p, "up")
				elif h.row != 1: tap(p, "up" if h.row > 1 else "down")
				else: tap(p, "ok" if h.col == 0 else "left")
			elif s.id() == "forschen": tap(p, "ok" if Parts.RESEARCH[h.lab_cursor]["id"] == s.mark else "down")
			else: tap(p, "ok")
		"turn", "thr": if "skip" in want: tap(p, "skip")

var painting := 0
func later_shot(name: String) -> void:
	await frames(15); painting += 1; RenderingServer.render_loop_enabled = true
	await frames(5); await shot(name); painting -= 1
	if painting == 0 and main.school: RenderingServer.render_loop_enabled = false
