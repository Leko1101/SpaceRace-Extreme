extends SceneTree
## Prüft die Bedienung des Hangars: jede Klickfläche, Tastenwege, Textlängen, gemeinsame Käufe. Endet mit 1 bei Fehlern.
## Aufruf: XDG_DATA_HOME=$(mktemp -d) godot --path . -s tests/hangar.gd   (braucht einen Bildschirm, etwa 2 min; mit "-- texte" nur die Textlängen)
const Campaign = preload("res://scripts/campaign.gd")
const Parts = preload("res://scripts/parts.gd")
const M = preload("res://scripts/market.gd")
const C = preload("res://scripts/controls.gd")
const W = preload("res://scripts/widgets.gd")
var main
var errors := 0
var checks := 0

func _initialize() -> void: run()
func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		errors += 1
		if errors < 40: print("FEHLER: ", what)
func frame(n := 1) -> void:
	for i in n: await process_frame
func drawn() -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
func tap(a: String) -> void:
	await process_frame
	Input.action_press(a); await process_frame
	Input.action_release(a); await process_frame

func click(h: Control, at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button; e.pressed = down
		e.position = root.get_final_transform() * h.get_global_transform() * at
		root.push_input(e)

## Was sich an diesem Spieler durch einen Klick ändern kann.
func state(h) -> String:
	var p = h.view.prog
	return var_to_str([h.tab, h.row, h.col, h.slot, h.in_palette, h.lab_cursor, h.board_cursor, h.market_cursor, h.forge_cursor, h.picks, p.slot, p.stack, p.levels, p.money, p.pins, p.items.keys(), main.camp.offers, main.camp.ready, h.view.mode, h.yard.mode, h.yard.at, h.yard.button, h.yard.pick, h.yard.held, h.roster.mode, h.roster.cursor, h.roster.job, main.camp.team.station.to_dict(), main.camp.team.crew.to_dict()])

## Halbfertige Station mit laufendem Projekt, allen acht Leuten und jemandem, der etwas lernen kann.
func grow(camp) -> void:
	var st = camp.team.station
	st.project = {"kind": "forschung", "lead": 1, "week": 2}
	for l in [["solar", 2, 2], ["labor", 3, 1], ["dock", 4, 2], ["werk", 5, 2], ["wohnen", 2, 1], ["sternwarte", 4, 1]]: st.add(l[0], Vector2i(l[1], l[2]))
	for uid in ["m1", "m2", "m3", "m4", "m5"]: st.find(uid)["state"] = "gebaut"
	st.add("solar", Vector2i(3, 3)); st.add("garten", Vector2i(1, 1)); camp.team.levels["fracht"] = 1; camp.build_module(0, "m7"); st.manual = 2
	for id in camp.Crew.PEOPLE: camp.team.crew.join(id)
	camp.team.crew.assign("sanna", "m2", st); camp.team.crew.xp["emeka"]["flug"] = 3

func rich(p) -> void:
	p.money = 90000; p.wissen = 900
	for id in ["rampe", "tank_m", "tank_l", "merkur", "trenner", "schirm", "booster", "computer", "satellit", "sonde"]: p.levels[id] = 1

func setup(kind: int) -> void:
	main.camp = Campaign.new(5 + kind)
	var camp = main.camp
	camp.decide()
	if kind > 0:
		camp.week = kind * 3; camp._plan_week()
	for v in main.views: v.camp = camp; v.reset(); v.messages.list.clear()
	for c in camp.weekly().slice(0, 4): camp.toggle(0, c["id"])
	for p in 2: camp.agree(p)
	var rng := RandomNumberGenerator.new(); rng.seed = 8
	if kind > 0:
		for i in 2: rich(camp.progs[i])
		for id in ["s_weather", "s_space", "s_orbit"]: camp.find(id)["done"] = 1
	if kind > 1:
		for r in Parts.RESEARCH.slice(0, 12): camp.team.levels[r["id"]] = r["costs"].size()
		for id in ["s_station", "s_wreck", "s_sat", "s_flyby"]: camp.find(id)["done"] = 2
		grow(camp)
		for k in 9: camp._give_item(0, M.make_item("u%d" % k, ["merkur", "tank_m", "booster", "tank_l", "schirm", "beine", "satellit", "titan", "seitentank"][k], 1 + k % 3, rng))
	main._close_menu(); main._start()
	await frame(4)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frame(5)
	var only: PackedStringArray = OS.get_cmdline_user_args()
	if only.has("texte"):
		await setup(2); texts(); await names(); await shared(); print("%d Fehler" % errors); quit(1 if errors > 0 else 0); return
	# Teile für mehrere Fenster nebeneinander: klicks0 bis klicks2, wege, wild, team (und texte)
	if only.size() > 0:
		if only[0].begins_with("klicks"):
			for px in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
				root.size = px; await frame(6)
				for tab in 7: await clicks(int(only[0].right(1)), tab, px)
		elif only[0] == "wege":
			for kind in 3: await ways(kind)
		elif only[0] == "team": await shared()
		elif only[0] == "plaetze": await sites()
		else: await monkeys()
		print("%s: %d Prüfungen, %d Fehler" % [only[0], checks, errors]); quit(1 if errors > 0 else 0); return
	for px in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = px; await frame(6)
		for kind in 3:
			for tab in 7: await clicks(kind, tab, px)
	root.size = Vector2i(1280, 720); await frame(6)
	print("Klicks geprüft, Fenster ", root.size, ", bisher ", checks, " Prüfungen, ", errors, " Fehler")
	for kind in 3: await ways(kind)
	print("Wege geprüft, ", errors, " Fehler")
	await names()
	texts()
	print("Texte gemessen, ", errors, " Fehler")
	await shared()
	print("Gemeinsame Käufe geprüft, ", errors, " Fehler")
	await sites()
	print("Bauplätze geprüft, ", errors, " Fehler")
	await monkeys()
	print("%d Prüfungen, %d Fehler" % [checks, errors])
	quit(1 if errors > 0 else 0)

## Jede Fläche einmal links und, wenn belegt, rechts anklicken. Die Wirkung muss dieselbe sein wie der direkte Aufruf.
func clicks(kind: int, tab: int, px: Vector2i) -> void:
	await setup(kind)
	var h = main.views[0].hangar
	h.set_tab(tab); await drawn()
	var count: int = h.hits.size()
	for i in count:
		for button in ([1, 2] if h.hits[i].size() > 2 else [1]):
			var results: Array = []
			for direct in [true, false]:
				await setup(kind); h.set_tab(tab); await drawn()
				var r: Rect2 = h.hits[i][0]
				var name := "%s Stand %d Reiter %d Fläche %d Taste %d" % [px, kind, tab, i, button]
				if direct:
					ok(Rect2(Vector2.ZERO, h.size).encloses(r), name + " liegt außerhalb " + str(r))
					var on_top := -1
					for k in h.hits.size():
						if h.hits[k][0].has_point(r.get_center()): on_top = k
					ok(on_top == i, name + " ist verdeckt")
					h.on_launch = false; h.hits[i][button].call()
				else: click(h, r.get_center(), button)
				await frame(1)
				results.append(state(h) + str(main.views[0].messages.list.map(func(m): return m["text"])))
			ok(results[0] == results[1], "%s Stand %d Reiter %d Fläche %d: Klick wirkt anders" % [px, kind, tab, i])

## Mit Tasten ist jedes Element erreichbar, für beide Spieler.
func ways(kind: int) -> void:
	await setup(kind)
	for p in 2:
		var h = main.views[p].hangar
		var n := "Stand %d Spieler %d " % [kind, p + 1]
		# Labor: alle Forschungen über die vier Richtungen, jede kommt genau einmal im Bild vor
		h.set_tab(1); await drawn()
		var shown: Array = []
		for column in h.lab_layout():
			var last := 0.0
			for line in column["lines"]:
				ok(line[0][1].position.y >= last, n + "Labor: Reihenfolge"); last = line[0][1].position.y
				for e in line: shown.append(e[0])
			ok(last < h._bottom() - 90.0, n + "Labor: Liste läuft in die Beschreibung")
		shown.sort(); ok(shown == range(Parts.RESEARCH.size()), n + "Labor zeigt nicht alles")
		var seen := {0: true}; var todo := [0]
		while not todo.is_empty():
			var at: int = todo.pop_back()
			for d in [[0, 1], [0, -1], [1, 0], [-1, 0]]:
				var to: int = h.lab_move(at, d[0], d[1])
				if not seen.has(to): seen[to] = true; todo.append(to)
		ok(seen.size() == Parts.RESEARCH.size(), n + "Labor: nur %d erreichbar" % seen.size())
		# Aufträge, Markt, Schmiede: hoch und runter läuft einmal reihum
		for t in [[2, "board_cursor", h.board().size()], [3, "market_cursor", main.camp.offers.size()], [4, "forge_cursor", h.view.prog.items.size()]]:
			h.set_tab(t[0]); h.set(t[1], 0); seen = {}
			for k in t[2]:
				await tap("p%d_down" % p); seen[h.get(t[1])] = true
			ok(seen.size() == t[2] and (t[2] == 0 or h.get(t[1]) == 0), n + t[1])
		# Werkstatt: vom Startknopf durch die Auswahl und den Stapel und zurück
		h.set_tab(0); h.on_launch = true
		await tap("p%d_up" % p); ok(not h.on_launch and h.in_palette, n + "hoch vom Startknopf")
		var tiles := {}
		for ry in range(h.palette_rows().size() - 1, -1, -1):
			for cx in h.palette_rows()[ry][1].size():
				tiles[[h.row, h.col]] = true
				if cx < h.palette_rows()[ry][1].size() - 1: await tap("p%d_right" % p)
			while h.col > 0: await tap("p%d_left" % p)
			if ry > 0: await tap("p%d_up" % p)
		ok(tiles.size() == h.palette_rows().reduce(func(a, r): return a + r[1].size(), 0), n + "Teileauswahl %d" % tiles.size())
		await tap("p%d_left" % p); ok(not h.in_palette, n + "nach links in den Stapel")
		for k in 20: await tap("p%d_down" % p)
		ok(h.on_launch, n + "aus dem Stapel zum Startknopf")
		for t in 7: h.set_tab(t); await tap("p%d_tab_next" % p); ok(h.tab == (t + 1) % 7, n + "Reiter")

## Alle sieben Projekte haben einen Bauplatz: Die Reiter bleiben lesbar, umgeschaltet wird mit Tasten und Maus, jeder für sich.
func sites() -> void:
	await setup(2)
	var keys: Array = main.camp.team.projects.keys()
	var before: Dictionary = Parts.playable.duplicate()
	for v in main.views:
		v.hangar.set_tab(5); ok(v.hangar.tabs["sites"].open() == ["station"], "Bauplätze ohne passenden Editor")
		var y = preload("res://tests/attrappen/bauplatz.gd").new()
		y.hangar = v.hangar; v.hangar.tabs["sites"].yard = y
	for k in keys:
		Parts.playable[k] = true
		if main.camp.team.projects[k].modules.is_empty(): main.camp.team.projects[k].modules = [{"uid": "x1", "state": "gebaut"}]
	await drawn()
	for v in main.views:
		var h = v.hangar
		var s = h.tabs["sites"]
		var p := "p%d_" % v.player
		ok(s.open() == keys and h.TABS.size() == 7, "Nicht alle Bauplätze offen: %s" % [s.open()])
		for name in h.TABS + (["Bauplätze"] as Array[String]): ok(W.text_width(name, 14) <= (h.size.x - 24.0) / h.TABS.size() - 8.0, "Reiter zu schmal für " + name)
		for k in keys: ok(W.text_width(s.title(k), 14) <= h.hits[7 + keys.find(k)][0].size.x - 6.0, "Bauplatz zu schmal für " + s.title(k))
		for k in keys.size():
			ok(s.site == keys[k] and s.yard.site == keys[k], "Umschalten auf %s zeigt %s" % [keys[k], s.site]); await tap(p + "slot_next")
		ok(s.site == "station", "Umschalten läuft nicht reihum")
		s.yard.mode = "greifen"; s.yard.held = "m1"; await tap(p + "slot_next"); ok(s.site == "station", "Umschalten verliert das getragene Modul"); s.yard.mode = "raster"
		ok(W.keys_layout(h.help_entries(), h.size.x - 24.0)[-1] <= 2, "Tastenhilfe zu lang mit Bauplätzen")
	var h = main.views[0].hangar
	await drawn()
	for k in keys.size():
		await click(h, h.hits[7 + k][0].get_center()); await frame(1); ok(h.tabs["sites"].site == keys[k] and main.views[1].hangar.tabs["sites"].site == "station", "Klick auf Bauplatz %s" % keys[k]); await drawn()
	if OS.get_environment("SHOTS") != "": await drawn(); root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/bauplaetze.png")
	# Neues Spiel und Verschwinden eines Projekts führen zurück zur Station
	Parts.playable[keys[-1]] = false; await drawn(); await frame(2); ok(h.tabs["sites"].site == "station", "Bauplatz ohne Projekt bleibt offen")
	Parts.playable = before
	for v in main.views: v.hangar.reset(); v.hangar.tabs["sites"].yard = v.hangar.Yard.new(); v.hangar.yard.hangar = v.hangar

## Die längsten Texte passen in ihre Felder.
func texts() -> void:
	var h = main.views[0].hangar
	var full: float = h.size.x - 24.0
	for r in Parts.RESEARCH: ok(W.para_lines(r["desc"], full - 98.0) <= 2, "Forschung zu lang: " + r["id"])
	for id in Parts.INFO: ok(W.para_lines(Parts.INFO[id], h.size.x - 12.0 - 272.0) <= 3, "Beschreibung zu lang: " + id)
	for id in Parts.PARTS: ok(W.text_width(h.short_name(id), 14) <= 58.0, "Kurzname zu lang: " + id)
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	var worst := [0, 0, 0]
	for k in 4000:
		var item: Dictionary = M.make_item("t", M.BASE_PRICE.keys()[k % M.BASE_PRICE.size()], 1 + k % 3, rng)
		for f in [[0, h.size.x - 284.0, 3, ""], [1, full - 84.0, 2, ""], [2, full - 24.0, 2, "Belohnung: %s (%s): " % [item["name"], M.TIERS[item["tier"]]]]]:
			if W.para_lines(h.trait_text(item, f[1], f[2], f[3]), f[1]) > f[2]: print("zu lang: ", h.trait_text(item, f[1], f[2], f[3]))
			worst[f[0]] = maxi(worst[f[0]], W.para_lines(h.trait_text(item, f[1], f[2], f[3]), f[1]))
	print("Zeilen für Eigenschaften in Werkstatt, Schmiede, Auftrag: ", worst); ok(worst[0] <= 3 and worst[1] <= 2 and worst[2] <= 2, "Eigenschaften zu lang")
	for week in range(1, 12):
		var camp = Campaign.new(week * 7); camp.week = week; camp._plan_week()
		for c in camp.contracts: ok(W.para_lines(Campaign.describe(c), full - 24.0) <= 2, "Auftrag zu lang: " + c["id"] + " " + Campaign.describe(c))
	# Tastenhilfe höchstens zwei Zeilen, mit jeder Beschriftung
	var old: int = C.pad
	for pad in [-1, 0]:
		C.pad = pad
		for v in main.views:
			for t in 5:
				for mode in 4:
					v.hangar.tab = t; v.hangar.on_launch = mode == 0; v.hangar.in_palette = mode == 1; v.hangar.grabbed = mode == 3
					ok(W.keys_layout(v.hangar.help_entries(), full)[-1] <= 2, "Tastenhilfe zu lang: Spieler %d Reiter %d Modus %d" % [v.player + 1, t, mode])
	C.pad = old

## Ein Konto: Was einer kauft, haben beide. Drücken beide im selben Bild und das Geld reicht einmal, kauft genau einer.
func shared() -> void:
	await setup(2)
	var camp = main.camp
	camp.team.levels = {"rampe": 1}; var r: Dictionary = Parts.RESEARCH.filter(func(q): return q["id"] == "tank_m")[0]
	for v in main.views: v.hangar.set_tab(1); v.hangar.lab_cursor = Parts.RESEARCH.find(r); v.messages.list.clear()
	var cost: Array = camp.price(r); camp.team.money = cost[0]; camp.team.wissen = cost[1]
	await both("ok"); ok(camp.team.level("tank_m") == 1 and camp.team.money == 0 and camp.team.wissen == 0, "Labor: gleichzeitig gekauft, Konto %d, Stufe %d" % [camp.team.money, camp.team.level("tank_m")])
	# derselbe Kauf auf dem Markt
	for v in main.views: v.hangar.set_tab(3); v.hangar.market_cursor = 0; v.messages.list.clear()
	camp.team.money = camp.offers[0]["price"] * 2; await both("ok")
	ok(camp.offers[0]["sold"] >= 0 and camp.team.money == camp.offers[0]["price"], "Markt: dasselbe Teil zweimal bezahlt")
	for i in 2: ok(camp.progs[i].items.has(camp.offers[0]["item"]["uid"]), "Gekauftes Teil fehlt Spieler %d" % (i + 1))
	# zwei verschiedene Teile, Geld nur für eines
	for i in 2: main.views[i].hangar.market_cursor = 1 + i
	if camp.offers.size() > 2:
		camp.team.money = maxi(camp.offers[1]["price"], camp.offers[2]["price"]); await both("ok")
		ok(camp.team.money >= 0 and int(camp.offers[1]["sold"] >= 0) + int(camp.offers[2]["sold"] >= 0) == 1, "Markt: Konto überzogen, %d" % camp.team.money)
	# beide schmieden dieselben drei Teile
	var rng := RandomNumberGenerator.new(); rng.seed = 2
	camp.team.items.clear()
	for k in 3: camp._give_item(0, M.make_item("z%d" % k, "tank_m", 1, rng))
	for v in main.views: v.hangar.set_tab(4); v.hangar.picks = ["z0", "z1", "z2"]
	await both("dup"); ok(camp.team.items.size() == 1, "Schmiede: aus drei Teilen wurden %d" % camp.team.items.size())
	# beide melden sich fertig und nehmen es zurück, der andere erfährt es
	for v in main.views: v.messages.list.clear()
	Input.action_press("p0_abort"); await create_timer(1.5).timeout; Input.action_release("p0_abort"); await frame(3)
	ok(camp.ready == [true, false] and main.state == "spiel", "Fertig melden: %s %s" % [camp.ready, main.state])
	ok(main.views[1].messages.list.any(func(m): return "fertig" in m["text"]), "Der andere erfährt nichts")
	Input.action_press("p0_abort"); await create_timer(1.5).timeout; Input.action_release("p0_abort"); await frame(3)
	ok(camp.ready == [false, false], "Fertig lässt sich nicht zurücknehmen")
	# dieselbe Rakete mit demselben Spezialteil: einer fliegt, der andere bekommt den Grund
	var uid: String = camp.team.items.keys()[0]
	for i in 2: rich(camp.progs[i]); camp.progs[i].stack = ["kapsel", uid, "merkur"]; main.views[i].hangar.set_tab(0); main.views[i].hangar.on_launch = true; main.views[i].messages.list.clear()
	await both("start"); ok([main.views[0].mode, main.views[1].mode].count("flug") == 1, "Dasselbe Teil fliegt zweimal")
	ok(main.views[1].messages.list.any(func(m): return "fliegt gerade" in m["text"]), "Kein Grund genannt: %s" % [main.views[1].messages.list])

func both(action: String) -> void:
	await process_frame
	for p in 2: Input.action_press("p%d_%s" % [p, action])
	await process_frame
	for p in 2: Input.action_release("p%d_%s" % [p, action])
	await frame(2)

## Zwischen dem Bild links und dem Namen bleiben mindestens 5 Bildpunkte leer, gemessen am fertigen Bild.
func gaps(h, title: String, r: Rect2) -> void:
	var img := root.get_texture().get_image()
	var at: Vector2 = h.get_global_transform_with_canvas() * r.position
	var last := -1
	var best := 0
	var line := int(r.size.y)
	for x in range(3, 40):
		var ink := false
		for y in range(3, line - 3):
			ink = ink or img.get_pixel(int(at.x) + x, int(at.y) + y).get_luminance() > 0.45
		if ink:
			if last >= 0 and x > 14: best = maxi(best, x - last - 1)
			last = x
	ok(best >= 5, "%s klebt am Bild: %d Bildpunkte" % [title, best])

## Jeder Auftragsname, den es gibt, steht ganz auf dem Brett, auch mit Nadel, Spezialteil und dem höchsten Lohn.
func names() -> void:
	await setup(2)
	var camp = main.camp
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	var found := {}
	for tier in ["easy", "low", "mid", "high"]:
		for k in 300:
			var c: Dictionary = camp._make_weekly(rng, tier, [], k)
			if not found.has(c["name"]) or c["money"] > found[c["name"]]["money"]: found[c["name"]] = c
	var story: Array = camp.contracts.filter(func(c): return c["expires"] == 0)
	var moon: Array = story.filter(func(c): return c["id"] == "moon")
	story = story.filter(func(c): return c["id"] != "moon")
	moon[0]["req"] = []                          # die Landeprobe steht nicht auf jedem dieser Bretter
	var weekly: Array = found.values()
	print("Auftragsnamen: %d Meilensteine, %d Wochenaufträge" % [story.size(), weekly.size()])
	for i in story.size(): story[i]["req"] = []; story[i]["done"] = 0
	var item: Dictionary = M.make_item("n1", "luna", 3, rng)
	for c in weekly + story: c["item"] = item
	for i in weekly.size(): weekly[i]["id"] = "n%d" % i; weekly[i]["expires"] = camp.week
	camp.events[camp.day()] = "messe"
	for i in 2: camp.progs[i].levels["sponsoren"] = 3; camp.progs[i].pins = (weekly + story).map(func(c): return c["id"])
	var least := 100
	var seen := {}
	# Dazu das Signal als Auftrag und alle drei Waren mit den höchsten Preisen: voller wird es nie
	Parts.moon = true; camp.team.base.found("ebene", "forschung", 0, 4); camp.team.base.find("l0")["state"] = "gebaut"
	for g in camp.team.goods: camp.team.goods[g] = 88
	camp.team.base.goods["schmuck"] = 88
	var signal_job: Dictionary = weekly[0].duplicate(); signal_job.merge({"id": "signal", "type": "signal", "name": "Das Signal", "taken": true}, true)
	for start in range(0, maxi(weekly.size(), 19), 4):
		# vier angenommene Wochenaufträge, dreizehn offene Meilensteine sind das Meiste, was im Spiel vorkommt
		for part in [story.slice(0, 13), story.slice(6, 19), story.slice(start, start + 3)]:
			var some: Array = weekly.slice(start, start + 4)
			camp.contracts = some + [signal_job] + part + moon
			for p in 2:
				for c in some: c["taken"] = true
				var h = main.views[p].hangar
				h.names = {}; h.set_tab(2)
				for v in main.views: v.queue_redraw(); v.hangar.queue_redraw()
				await drawn()
				var rows: Array = h.board().filter(func(c): return h.names.has(c["name"])).map(func(c): return h.names[c["name"]][3])
				for i in rows.size():
					ok(rows[i].end.y <= h._bottom() - h.DETAILS, "Zeile %d liegt unter der Beschreibung" % i)
					for k in i: ok(not rows[i].intersects(rows[k]), "Zeilen %d und %d überlappen" % [k, i])
				var wares: Array = h.hits.slice(-3).map(func(b): return b[0])
				ok(h.tabs["board"].sales().size() == 3 and wares.all(func(r): return r.end.y <= h._bottom() - h.DETAILS and r.size.y >= 14.0 and not rows.any(func(o): return o.intersects(r))), "Waren passen nicht aufs volle Brett: %s" % [wares])
				for c in h.board():
					seen[c["name"]] = true
					ok(h.names.has(c["name"]), "%s fehlt auf dem Brett" % c["name"])
					if not h.names.has(c["name"]): continue
					var got: Array = h.names[c["name"]]
					least = mini(least, got[0])
					ok(got[1] <= got[2], "%s stößt an die Zeichen dahinter: %s" % [c["name"], got])
					ok(got[0] == 100 or W.text_width(c["name"], 14) > got[2], "%s ist ohne Not schmaler: %s" % [c["name"], got])
					ok(h.hits.any(func(b): return b[0] == got[3]), "%s hat keine Klickfläche" % c["name"])
					if start < 8 and part.size() == 13: gaps(h, c["name"], got[3])
	ok(seen.size() == weekly.size() + story.size() + 2, "Nicht jeder Name geprüft: %d" % seen.size())
	for v in main.views:
		for i in 3: v.hangar.board_cursor = v.hangar.board().size() + i; await drawn(); ok(W.keys_layout(v.hangar.help_entries(), v.hangar.size.x - 24.0)[-1] <= 2, "Tastenhilfe zu lang beim Verkaufen")
	if OS.get_environment("SHOTS") != "": root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/brett_voll.png")
	Parts.moon = false
	print("Auftragsnamen geprüft, schmalster %d %%, %d Fehler" % [least, errors])

## Beide Spieler drücken gleichzeitig wild durcheinander.
func monkeys() -> void:
	await setup(2)
	seed(4)
	var keys := ["up", "down", "left", "right", "ok", "tab_next", "tab_prev", "remove", "dup", "slot_next", "slot_prev"]
	for k in 1500:
		var now: Array = [0, 1].map(func(p): return "p%d_%s" % [p, keys[randi() % keys.size()]])
		for a in now: Input.action_press(a)
		await process_frame
		for a in now: Input.action_release(a)
		await process_frame
		for v in main.views:
			var h = v.hangar
			if v.mode != "hangar": v.set_mode("hangar"); v.ship = null
			ok(h.slot >= 0 and h.slot < v.prog.stack.size() + 1 and h.lab_cursor >= 0 and h.lab_cursor < Parts.RESEARCH.size() and v.messages.list.filter(func(m): return m["rank"] == 0).size() <= 1, "Zustand nach %s" % [now])
			var st = main.camp.team.station
			ok(st.connected(st.modules) and st.connected(st.built()) and h.yard.at.x in range(st.COLS) and h.yard.at.y in range(st.ROWS), "Station zerfällt nach %s" % [now])
