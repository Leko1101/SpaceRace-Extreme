extends SceneTree
## Prüft Titel, Pause, Nachfrage, Steuerung und Besprechung mit echten Eingaben. Endet mit 1 bei Fehlern.
## Aufruf: XDG_DATA_HOME=$(mktemp -d) godot --path . -s tests/menues.gd   (braucht einen Bildschirm, etwa 1 min)
## Mit "-- verteilung" nur die Besprechung. Mit "-- wege", "-- neu", "-- versionen" oder "-- rest" ein Teil, zum Nebeneinanderlaufen.
const Campaign = preload("res://scripts/campaign.gd")
const C = preload("res://scripts/controls.gd")
var K = load("res://scripts/controls.gd")     # ohne Typ, damit "-- verteilung" auch auf älteren Ständen läuft
const SOURCES := ["Tastatur 1", "Tastatur 2", "Maus", "Controller"]
var main
var errors := 0
var checks := 0
var fired := -1

func _initialize() -> void:
	create_timer(400.0).timeout.connect(func() -> void: print("FEHLER: Zeitgrenze, Zustand ", main.state, ", Seite ", main.menu.page, ", Punkt ", main.menu.cursor); quit(1))
	run()
func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		errors += 1
		print("FEHLER: ", what)
func frame(n := 1) -> void:
	for i in n: await process_frame
func wait(s: float) -> void: await create_timer(s).timeout; await process_frame
func drawn() -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

## Echte Taste, echter Knopf: läuft durch die Belegung in Controls.
func press(source: String, action: String) -> void:
	for down in [true, false]:
		var e: InputEvent
		if source == "Controller":
			e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]
		else:
			e = InputEventKey.new(); e.physical_keycode = C.KEYS[int(source.right(1)) - 1][action][0]
		e.pressed = down
		Input.parse_input_event(e)
		await frame(2)

func mouse(c: Control, at: Vector2, click := true, way := Vector2(20, 0)) -> void:
	var move := InputEventMouseMotion.new()
	move.relative = way
	move.position = root.get_final_transform() * c.get_global_transform() * at
	root.push_input(move)
	await frame()
	if not click: return
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = move.position
		root.push_input(e)
	await frame()

func run() -> void:
	ok(OS.get_environment("XDG_DATA_HOME") != "", "XDG_DATA_HOME fehlt")
	if errors > 0: quit(1); return
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await wait(0.4)
	if not C.has_pad(): C.pad = 0; C.setup()     # die Ereignisse kommen aus diesem Test, ein Gerät ist nicht nötig
	if OS.get_cmdline_user_args().has("verteilung"):
		await deals(); quit(1 if errors > 0 else 0); return
	var part: Array = Array(OS.get_cmdline_user_args())
	if part.is_empty() or "wege" in part: labels(); await reach()
	if part.is_empty() or "neu" in part: await new_game()
	if part.is_empty() or "versionen" in part: await versions()
	if part.is_empty() or "rest" in part: await resting(); await slow(); await pauses(); await covered()
	if part.is_empty(): await deals()
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)

## Die Seite „Steuerung“ zeigt genau die Belegung, die das Spiel wirklich benutzt, und passt zu den Kurznamen im Spiel.
func labels() -> void:
	var menu = main.menu
	var shown := {}
	for half in menu.CONTROLS: for part in half: for line in part[1]:
		for source in ["keys0", "keys1", "pad"]:
			var names: Array = K.names(source, line[1])
			for a in line[1]:
				shown[a] = true
				var real: Array = []
				for e in InputMap.action_get_events(C.name_of(0 if source == "keys0" else 1, a)):
					if e is InputEventKey and source != "pad": real.append(K.KEY_NAMES.get(e.physical_keycode, OS.get_keycode_string(e.physical_keycode)))
					elif e is InputEventJoypadButton and source == "pad": real.append(K.BUTTON_NAMES[e.button_index])
					elif e is InputEventJoypadMotion and source == "pad": real.append(K.AXIS_NAMES[e.axis])
				var all: Array = names.duplicate()
				if "Pfeile" in all: all.append_array(K.ARROWS)
				if "Ziffernblock" in all: all.append_array(K.NUMPAD)
				if source == "pad" and K.pad_ways(line[1]) != "": ok(("hoch" in K.pad_ways(line[1])) == (a.begins_with("zoom")), "Richtung am Steuerkreuz: " + a)
				for n in real: ok(n in all, "Steuerung %s %s: %s fehlt, da steht %s" % [source, a, n, names])
				ok(not real.is_empty() or (source == "pad" and a == "start"), "Steuerung %s %s: keine Belegung" % [source, a])
	for a in C.KEYS[0]: ok(shown.has(a), "Steuerung zeigt %s nicht" % a)
	hints()

## Kurze Tastenhinweise in Hangar, Flug und Ergebnis: für beide Spieler, mit und ohne Controller genau die echte Belegung.
func hints() -> void:
	var had: int = C.pad
	for with_pad in [true, false]:
		C.pad = 0 if with_pad else -1; C.setup()
		for p in 2:
			var l: Dictionary = K.labels(p)
			ok(K.on_pad(p) == (with_pad and p == 1), "runde Knöpfe beim falschen Gerät")
			for k in K.SHORT:
				var n := "%s Spieler %d %s: %s" % ["mit" if with_pad else "ohne", p + 1, k, l[k]]
				var bound := 0
				for a in K.SHORT[k]:
					var hit := false
					for e in InputMap.action_get_events(C.name_of(p, a)):
						var real := ""
						if e is InputEventKey and not K.on_pad(p): real = K.KEY_NAMES.get(e.physical_keycode, OS.get_keycode_string(e.physical_keycode))
						elif e is InputEventJoypadButton and K.on_pad(p): real = K.BUTTON_NAMES[e.button_index]
						elif e is InputEventJoypadMotion and K.on_pad(p): real = K.AXIS_NAMES[e.axis]
						if real == "": continue
						bound += 1
						var said: Array = Array(l[k].split(" ")[0].split("/"))
						if k == "move" and p == 0: said = Array(l[k].split(""))
						if "Pfeile" in said: said.append_array(K.ARROWS)
						if "Ziffernblock" in said: said.append_array(K.NUMPAD)
						if l[k] == "rechter Stick": said = [l[k]]
						hit = hit or real in said
					ok(hit or bound == 0, n + " nennt die Taste für %s nicht" % a)
				ok((bound > 0) == (l[k] != "" and l[k] != "Maus"), n + ", belegt: %d" % bound)
				ok(p == 0 or not "Maus" in l[k], n + ": nur Spieler 1 hat eine Maus")
			for v in main.views:
				if v.player != p: continue
				for t in 5:
					v.hangar.tab = t
					for e in v.hangar.help_entries(): ok(e[0] in l.values() and e[0] != "", "Hangar Reiter %d zeigt %s" % [t, e])
				v.hangar.tab = 0
		var hud = load("res://scripts/hud.gd")
		for phase in hud.HELP: for e in hud.HELP[phase]: ok(K.SHORT.has(e[0]), "Flughilfe kennt %s nicht" % e[0])
	C.pad = had; C.setup()

## Jeder Punkt jeder Seite ist mit jedem Eingabegerät erreichbar und löst genau sich selbst aus.
func reach() -> void:
	var menu = main.menu
	main.has_save = true; main.save_game()
	for page in ["titel", "steuerung", "neu", "laden", "pause", "speichern", "ersetzen"]:
		if page == "pause": main.menu.open(""); main._start(); await frame(2); main.pause_game()
		if page == "ersetzen": menu._ask("Platz 1", main.SAVE_PATH, func() -> void: pass)
		menu.open(page)
		var count: int = menu.items.size()
		ok(menu.items[0][0] not in ["Neues Spiel", "Ja, neu anfangen"], page + ": Riskantes ist vorausgewählt")
		for source in SOURCES:
			for i in count:
				menu.open(page); fired = -1
				for k in count: menu.items[k][1] = func() -> void: fired = k
				await wait(0.18)
				if source == "Maus": await mouse(menu, menu._row_rect(i).get_center())
				else:
					for k in i: await press(source, "down")
					ok(menu.cursor == i, "%s %s: Zeile %d nicht erreicht" % [page, source, i])
					await press(source, "ok")
				ok(fired == i, "%s %s: Zeile %d löst %d aus" % [page, source, i, fired])
				ok(Rect2(Vector2.ZERO, menu.size).encloses(menu._row_rect(i)), "%s: Zeile %d liegt außerhalb" % [page, i])
				if i > 0: ok(not menu._row_rect(i).intersects(menu._row_rect(i - 1)), "%s: Zeile %d überlappt" % [page, i])
	# Zurück mit Menü- und Entfernen-Taste
	for source in ["Tastatur 1", "Tastatur 2", "Controller"]:
		for action in ["menu", "remove"]:
			menu.open("steuerung"); await wait(0.18); await press(source, action)
			ok(menu.page == "pause", "%s: %s führt nicht zurück" % [source, action])
	# Lautstärke mit links und rechts
	menu.open("pause"); await wait(0.18)
	for k in 4: await press("Tastatur 1", "down")
	var loud: int = main.volume
	await press("Tastatur 1", "left"); ok(main.volume == loud - 10, "Lautstärke leiser"); await press("Controller", "right"); ok(main.volume == loud, "Lautstärke lauter")
	print("Wege geprüft, ", errors, " Fehler")

func files() -> Dictionary:
	var out := {}
	for p in [main.SAVE_PATH, main.BACKUP_PATH, main.slot_path(0), main.slot_path(1), main.slot_path(2)]:
		out[p] = FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else ""
	return out

## „Neues Spiel“ ändert ohne Bestätigung nichts, auch nicht bei doppeltem Druck. Bestätigt behält es den Stand davor.
func new_game() -> void:
	for home in ["titel", "pause"]:
		for source in SOURCES:
			main.menu.open(""); main._use({}); main.camp.progs[0].money = 777; main.save_game(); main._keep_backup()
			main.camp.progs[0].money = 888; main.save_game(); main.write_save(main.slot_path(1)); main.has_save = true
			if home == "pause": main._start(); await frame(2); main.pause_game()
			else: main.state = "titel"; main.menu.open("titel")
			var before := files()
			var camp = main.camp
			for answer in ["Abbrechen", "Menü", "Ja"]:
				main.menu.open(home); await wait(0.18)
				var row := -1
				for i in main.menu.items.size(): if main.menu.items[i][0] == "Neues Spiel": row = i
				ok(row > 0 and main.menu.risky(row), "Neues Spiel ist nicht gekennzeichnet")
				if source == "Maus": await mouse(main.menu, main.menu._row_rect(row).get_center())
				else:
					for k in row: await press(source, "down")
					await press(source, "ok")
				var n := "%s %s %s" % [home, source, answer]
				ok(main.menu.page == "neu", n + ": keine Nachfrage")
				ok(main.menu.cursor == 0 and main.menu.items[0][0] == "Abbrechen", n + ": Abbrechen ist nicht vorausgewählt")
				ok(main.menu.loss.any(func(l): return "Stand davor" in l[1] and "verloren" in l[3]), n + ": der Verlust steht nicht da")
				ok(files() == before and main.camp == camp, n + ": schon vor der Antwort geändert")
				await wait(0.18)
				if answer == "Menü":
					await press("Tastatur 1" if source == "Maus" else source, "menu")
				elif source == "Maus": await mouse(main.menu, main.menu._row_rect(0 if answer == "Abbrechen" else 1).get_center())
				else:
					if answer == "Ja": await press(source, "down")
					await press(source, "ok")
				if answer != "Ja":
					ok(main.menu.page == home and files() == before and main.camp == camp, n + ": hat etwas geändert")
			await frame(3)
			var after := files()
			ok(main.camp != camp and main.camp.week == 1, "%s %s: kein neues Spiel" % [home, source])
			ok(after[main.BACKUP_PATH] == before[main.SAVE_PATH], "%s %s: Stand davor stimmt nicht" % [home, source])
			ok(after[main.slot_path(1)] == before[main.slot_path(1)], "%s %s: Platz 2 geändert" % [home, source])
	print("Neues Spiel geprüft, ", errors, " Fehler")

## Spielstände anderer Versionen: einmal übernehmen, neuere ablehnen, nichts ohne Nachfrage ersetzen.
func versions() -> void:
	var own := OS.get_user_data_dir()
	var other: String = own.get_base_dir().path_join(main.PLAYERS_FOLDER)
	ok(own != other, "Entwicklungsversion schreibt in den Ordner der Spieler"); if own == other: return
	var all: Array = [main.SAVE_PATH, main.BACKUP_PATH, main.SETTINGS_PATH, main.slot_path(0), main.slot_path(1), main.slot_path(2)]
	var clear := func() -> void:
		for p in all + [main.old_path(10), main.old_path(main.known_rules() - 1)]: if FileAccess.file_exists(p): DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var put := func(path: String, rules: int, week: int) -> void:
		main._use({}); main.camp.week = week; var d: Dictionary = main.camp.to_dict(); d["rules"] = rules
		var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(JSON.stringify({"time": 60.0, "saved": "2026-12-24 20:15:00", "campaign": d})); f.close()
	var read := func(path: String) -> PackedByteArray: return FileAccess.get_file_as_bytes(path)
	# Übernehmen: genau einmal, die Quelle bleibt Byte für Byte gleich
	clear.call(); DirAccess.make_dir_recursive_absolute(other)
	put.call(other.path_join("kampagne.json"), main.known_rules(), 5); put.call(other.path_join("speicherplatz_2.json"), main.known_rules(), 3)
	var source := [read.call(other.path_join("kampagne.json")), read.call(other.path_join("speicherplatz_2.json")), DirAccess.get_files_at(other)]
	main._adopt()
	ok(read.call(main.SAVE_PATH) == source[0] and read.call(main.slot_path(1)) == source[1] and not FileAccess.file_exists(main.BACKUP_PATH), "Stände nicht übernommen")
	ok(main.load_game() and main.camp.week == 5 and not main.too_new, "Übernommener Stand lädt nicht")
	main.camp.week = 7; main.save_game(); main._adopt(); ok(main.load_game() and main.camp.week == 7, "Zweimal übernommen")
	ok([read.call(other.path_join("kampagne.json")), read.call(other.path_join("speicherplatz_2.json")), DirAccess.get_files_at(other)] == source, "Ordner der Spieler verändert")
	# Neuerer automatischer Stand: nicht laden, nicht verändern, „Neues Spiel“ fragt
	clear.call(); put.call(main.SAVE_PATH, 99, 4); var bytes: PackedByteArray = read.call(main.SAVE_PATH)
	main._use({}); main.has_save = main.load_game(); main.state = "titel"; main.menu.open("titel"); await frame(3)
	ok(not main.has_save and main.too_new and main.menu.items[0][0] == "Neues Spiel" and main.menu.risky(0) and main.menu.cursor == 1, "Neuerer Stand nicht erkannt")
	await wait(0.18); await press("Tastatur 1", "up"); await press("Tastatur 1", "ok"); ok(main.menu.page == "neu" and "neuere Version" in main.menu.loss[0][3], "Neuer Stand ohne Nachfrage ersetzt: %s" % [main.menu.loss])
	await wait(0.18); await press("Controller", "ok"); ok(main.menu.page == "titel" and read.call(main.SAVE_PATH) == bytes, "Neuerer Stand verändert")
	# Im Menü abgelehnt, mit jedem Eingabegerät
	put.call(main.slot_path(0), 99, 4); main._use({}); bytes = read.call(main.slot_path(0)); var camp = main.camp
	for source_name in SOURCES:
		main.menu.open("laden"); await wait(0.18); var row := -1
		for i in main.menu.items.size(): if main.menu.items[i][0] == "Platz 1": row = i
		if source_name == "Maus": await mouse(main.menu, main.menu._row_rect(row).get_center())
		else:
			for k in row: await press(source_name, "down")
			await press(source_name, "ok")
		ok("neueren Version" in main.menu.message and main.menu.page == "laden" and main.camp == camp and read.call(main.slot_path(0)) == bytes, source_name + ": neuerer Stand nicht abgelehnt: " + main.menu.message)
		ok(load("res://scripts/widgets.gd").text_width(main.menu.message, 18) < 820.0, "Absage zu breit")
	# Speichern auf einem fremden Platz fragt erst
	main.menu.open("speichern"); main.menu._save(0); ok(main.menu.page == "ersetzen" and main.menu.cursor == 0 and read.call(main.slot_path(0)) == bytes, "Platz ohne Nachfrage ersetzt")
	await wait(0.18); await press("Tastatur 2", "menu"); ok(main.menu.page == "speichern" and read.call(main.slot_path(0)) == bytes, "Abbrechen ersetzt den Platz")
	main.menu._save(0); await wait(0.18); await press("Controller", "down"); await press("Controller", "ok"); ok(main.menu.page == "speichern" and main.menu.message.begins_with("Gespeichert") and not main.is_foreign(main.slot_path(0)), "Ja ersetzt den Platz nicht")
	# Laden würde einen neueren „Stand davor“ verdrängen
	put.call(main.BACKUP_PATH, 99, 4); main._use({}); main.save_game(); bytes = read.call(main.BACKUP_PATH); main.state = "titel"; main.menu.open("laden"); main.menu._load(main.slot_path(0))
	ok(main.menu.page == "ersetzen" and read.call(main.BACKUP_PATH) == bytes, "Stand davor ohne Nachfrage verdrängt")
	main.menu.items[1][1].call(); await frame(3); ok(main.menu.page == "" and not main.is_foreign(main.BACKUP_PATH), "Laden nach Ja klappt nicht")
	# Ältere Regeln: lädt, und der alte Stand bleibt daneben liegen
	clear.call(); put.call(main.SAVE_PATH, 10, 6); main._use({}); ok(main.load_game() and main.camp.week == 6, "Älterer Stand lädt nicht")
	main.save_game(); ok(main._rules(main._read(main.old_path(10))) == 10 and main.last_old() == main.old_path(10), "Stand vor dem Update fehlt")
	main.has_save = true; main.menu.open("laden"); ok(main.menu.items.any(func(i): return i[0] == "Vor dem Update"), "Stand vor dem Update nicht im Menü")
	clear.call(); print("Versionen geprüft, ", errors, " Fehler")

## Eine ruhende oder nur angestoßene Maus verstellt nichts, echtes Zeigen schon.
func resting() -> void:
	for page in ["titel", "neu"]:
		main.has_save = true; main.state = "titel"; main.menu.open(page); await wait(0.18)
		var target: Vector2 = main.menu._row_rect(1).get_center()
		await mouse(main.menu, target, false, Vector2.ZERO); ok(main.menu.cursor == 0, page + ": ruhende Maus verstellt die Wahl")
		await mouse(main.menu, target, false, Vector2(3, 0)); ok(main.menu.cursor == 0, page + ": angestoßene Maus verstellt die Wahl")
		await mouse(main.menu, target, false); ok(main.menu.cursor == 1, page + ": Zeigen wählt nicht")
		await press("Tastatur 1", "up"); await mouse(main.menu, target, false, Vector2.ZERO); ok(main.menu.cursor == 0, page + ": Maus nimmt die Wahl nach einer Taste zurück")

## Kurzer Druck: gedrückt und losgelassen im selben Bild, wie bei wenigen Bildern je Sekunde üblich.
func quick(source: String, action: String) -> void:
	for down in [true, false]:
		var e: InputEvent
		if source == "Controller": e = InputEventJoypadButton.new(); e.device = C.pad; e.button_index = C.PAD_BUTTONS[action]
		else: e = InputEventKey.new(); e.physical_keycode = C.KEYS[int(source.right(1)) - 1][action][0]
		e.pressed = down; Input.parse_input_event(e)
	await frame(2)

## Ruckelt das Spiel, geht kein Druck verloren und keiner zählt doppelt.
func slow() -> void:
	for fps in [10, 15]:
		Engine.max_fps = fps
		main._close_menu(); main._use({}); main.save_game(); main.has_save = true; main.state = "titel"; main.menu.open("titel"); await wait(0.4)
		for i in main.menu.items.size():
			ok(main.menu.cursor == i, "%d Bilder: Punkt %d statt %d" % [fps, main.menu.cursor, i])
			await quick(["Tastatur 1", "Tastatur 2", "Controller"][i % 3], "down")
		ok(main.menu.cursor == 0, "%d Bilder: Runde endet falsch" % fps)
		await quick("Controller", "down"); await quick("Controller", "ok"); ok(main.menu.page == "neu", "%d Bilder: keine Nachfrage" % fps)
		await wait(0.4); await quick("Controller", "down"); await quick("Controller", "ok"); await wait(0.5)
		ok(main.state == "auswahl", "%d Bilder: kein neues Spiel" % fps)
		main.camp.decide(); main.draft.open(); await wait(0.5)      # die Auswahl der Leute prüft tests/station.gd
		var list: Array = main.camp.weekly()
		for k in 3:
			await quick(["Tastatur 1", "Controller"][k % 2], "ok"); ok(main.camp.taken().size() == [1, 0, 1][k], "%d Bilder: Druck %d zählt nicht genau einmal" % [fps, k])
		for source in ["Tastatur 1", "Controller"]:
			await quick(source, "up"); await quick(source, "ok")
		await wait(0.3); ok(main.state == "spiel" and main.camp.taken() == [list[0]], "%d Bilder: nicht im Spiel, sondern %s" % [fps, main.state])
		await quick("Controller", "menu"); await wait(0.4); ok(main.state == "pause", "%d Bilder: keine Pause" % fps)
		await quick("Tastatur 1", "menu"); await wait(0.3); ok(main.state == "spiel", "%d Bilder: Pause endet nicht" % fps)
	Engine.max_fps = 0
	print("Wenige Bilder geprüft, ", errors, " Fehler")

func world() -> String:
	var out: Array = [main.play_time, main.camp.to_dict(), main.draft.cursors, main.camp.plan]
	for v in main.views:
		out.append(v.mode)
		if v.ship: out.append([v.ship.t, v.ship.x, v.ship.y, v.ship.vx, v.ship.vy, v.ship.ang, v.ship.throttle, v.ship.outcome])
	return var_to_str(out)

## Vor und nach einer Pause ist alles gleich, in Besprechung, Hangar und Flug.
func pauses() -> void:
	main.menu.open(""); main._close_menu(); main._use({}); main._start()
	for where in ["auswahl", "hangar", "flug"]:
		if where == "hangar":
			main.camp.plan["stage"] = "fertig"; main._start(); await wait(0.2)
		if where == "flug":
			for v in main.views: v.launch(); v.ship.next_stage(); v.ship.throttle = 1.0
			await wait(1.0)
		var state: String = main.state
		main.pause_game()
		var before := world()
		await wait(0.8)
		main.menu.open("steuerung"); await wait(0.2); main.menu._back(); await wait(0.1)
		ok(world() == before, where + ": in der Pause hat sich etwas geändert")
		main.resume()
		ok(world() == before and main.state == state, where + ": nach der Pause ist etwas anders")
		if where == "flug":
			var t: float = main.views[0].ship.t; await wait(0.3); ok(main.views[0].ship.t > t, "Flug geht nicht weiter")
	print("Pause geprüft, ", errors, " Fehler")

## Hinter der Pause darf nichts durchscheinen: Das Bild ist gleich, egal was im Hangar steht.
func covered() -> void:
	main._close_menu(); main._use({})
	main.camp.plan["stage"] = "fertig"; main._start(); await wait(0.2)
	for page in ["pause", "speichern", "laden", "neu", "steuerung"]:
		var seen: Array = []
		for tab in [0, 3]:
			main._close_menu(); main.state = "spiel"
			for v in main.views: v.hangar.set_tab(tab)
			await frame(2)      # erst zeichnen lassen, in der Pause steht der Hangar still
			main.pause_game(); main.menu.open(page); await wait(0.1); await drawn()
			seen.append(root.get_texture().get_image().get_data())
		ok(seen[0] == seen[1], page + ": der Hangar scheint durch")
	print("Deckung geprüft, ", errors, " Fehler")

## Beide bedienen die Tafel durcheinander mit echten Tasten, Maus und Controller. Danach gilt genau, was die Regeln sagen.
func deals() -> void:
	for week in [1, 2, 4, 6, 9, 12]:
		var camps: Array = []
		for k in 2:
			var c = Campaign.new(100 + week)
			c.decide()
			if week > 1: c.week = week; c._plan_week(); c.decide()
			camps.append(c)
		var plain = camps[1]
		main._close_menu(); main.camp = camps[0]
		for v in main.views: v.camp = main.camp; v.reset()
		main._start(); await wait(0.3)
		var rng := RandomNumberGenerator.new(); rng.seed = week
		var draft = main.draft
		var ids: Array = main.camp.weekly().map(func(c): return c["id"])
		for k in 14:
			var p := rng.randi_range(0, 1); var i := rng.randi_range(0, ids.size() - 1)
			var source: String = [["Tastatur 1", "Maus"], ["Tastatur 2", "Controller"]][p][rng.randi_range(0, 1)]
			var other: int = draft.cursors[1 - p]
			if source == "Maus": await drawn(); await mouse(draft, draft.hits[i][0].get_center())
			else:
				while draft.cursors[p] != i: await press(source, "down")
				await press(source, "ok")
			plain.toggle(p, ids[i])
			ok(draft.cursors[1 - p] == other, "Woche %d: Spieler %d verstellt den Zeiger des anderen" % [week, p + 1])
			ok(main.camp.taken().map(func(c): return c["id"]) == plain.taken().map(func(c): return c["id"]) and main.camp.taken().size() <= 4, "Woche %d: anders als die Regeln nach %s auf %d" % [week, source, i])
		# beide im selben Bild auf demselben Auftrag: an und wieder aus, nichts geht verloren
		draft.cursors = [0, 0] as Array[int]; var before: int = main.camp.taken().size()
		for a in ["p0_ok", "p1_ok"]: Input.action_press(a)
		await frame(1)
		for a in ["p0_ok", "p1_ok"]: Input.action_release(a)
		await frame(2); ok(main.camp.taken().size() == before, "Woche %d: gleichzeitiger Druck" % week)
		# Einer allein beginnt die Woche nicht, eine Änderung hebt seine Zustimmung auf
		draft.cursors = [ids.size(), 0] as Array[int]; await press("Tastatur 1", "ok"); ok(main.state == "auswahl" and main.camp.plan["ready"] == [true, false], "Woche %d: einer allein" % week)
		draft.cursors = [ids.size(), ids.find(main.camp.taken()[0]["id"])] as Array[int]; await press("Controller", "ok"); ok(main.camp.plan["ready"] == [false, false], "Woche %d: Zustimmung bleibt trotz Änderung" % week)
		draft.cursors = [ids.size(), ids.size()] as Array[int]; await drawn(); await mouse(draft, draft.hits[ids.size()][0].get_center()); await press("Controller", "ok"); await frame(3)
		ok(main.state == "spiel" and main.camp.plan["stage"] == "fertig", "Woche %d: nach der Zustimmung nicht im Spiel" % week)
	print("Besprechung geprüft, ", errors, " Fehler")
