extends SceneTree
## Prüft die Bedienung des Hangars: jede Klickfläche, Tastenwege, Textlängen, geheime Gebote. Endet mit 1 bei Fehlern.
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
	return var_to_str([h.tab, h.row, h.col, h.slot, h.in_palette, h.lab_cursor, h.board_cursor, h.market_cursor, h.forge_cursor, h.picks, p.slot, p.stack, p.levels, p.money, p.pins, p.items.keys(), main.camp.bets[0], h.view.mode])

func rich(p) -> void:
	p.money = 90000; p.wissen = 900
	for id in ["rampe", "tank_m", "tank_l", "merkur", "trenner", "schirm", "booster", "computer", "satellit", "sonde"]: p.levels[id] = 1

func setup(kind: int) -> void:
	main.camp = Campaign.new(5 + kind)
	var camp = main.camp
	if kind > 0:
		camp.week = kind * 3; camp.clocks = [(camp.week - 1) * 7.0, (camp.week - 1) * 7.0] as Array[float]; camp._plan_week()
	for v in main.views: v.camp = camp; v.reset(); v.messages.list.clear()
	while camp.picker() >= 0: camp.pick(camp.picker(), camp.weekly(-1)[0]["id"])
	camp.draft["stage"] = "fertig"
	var rng := RandomNumberGenerator.new(); rng.seed = 8
	if kind > 0:
		for i in 2: rich(camp.progs[i])
		for id in ["s_weather", "s_space", "s_orbit"]: camp.find(id)["done"] = [1, 1]
	if kind > 1:
		for r in Parts.RESEARCH: camp.progs[1].levels[r["id"]] = r["costs"].size()
		for id in ["s_station", "s_wreck", "s_sat", "s_flyby"]: camp.find(id)["done"] = [2, 3]
		for k in 9: camp._give_item(0, M.make_item("u%d" % k, ["merkur", "tank_m", "booster", "tank_l", "schirm", "beine", "satellit", "titan", "seitentank"][k], 1 + k % 3, rng))
	main._close_menu(); main._start()
	await frame(4)

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frame(5)
	var only: PackedStringArray = OS.get_cmdline_user_args()
	if only.has("texte"):
		await setup(2); texts(); await names(); await setup(2); await secret(); print("%d Fehler" % errors); quit(1 if errors > 0 else 0); return
	# Teile für mehrere Fenster nebeneinander: klicks0 bis klicks2, wege, wild (und texte)
	if only.size() > 0:
		if only[0].begins_with("klicks"):
			for px in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
				root.size = px; await frame(6)
				for tab in 5: await clicks(int(only[0].right(1)), tab, px)
		elif only[0] == "wege":
			for kind in 3: await ways(kind)
		else: await monkeys()
		print("%s: %d Prüfungen, %d Fehler" % [only[0], checks, errors]); quit(1 if errors > 0 else 0); return
	for px in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = px; await frame(6)
		for kind in 3:
			for tab in 5: await clicks(kind, tab, px)
	root.size = Vector2i(1280, 720); await frame(6)
	print("Klicks geprüft, Fenster ", root.size, ", bisher ", checks, " Prüfungen, ", errors, " Fehler")
	for kind in 3: await ways(kind)
	print("Wege geprüft, ", errors, " Fehler")
	await names()
	texts()
	print("Texte gemessen, ", errors, " Fehler")
	await secret()
	print("Gebote geprüft, ", errors, " Fehler")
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
		for t in 5: h.set_tab(t); await tap("p%d_tab_next" % p); ok(h.tab == (t + 1) % 5, n + "Reiter")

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

## Mit und ohne eigenes Gebot muss jeder Bildpunkt gleich sein. Das Labor zeigt freies Geld und ist hier ausgenommen, wie bisher.
func secret() -> void:
	await setup(2)
	main.camp.progs[0].money = 5000
	for t in [0, 2, 3, 4]:
		for v in main.views: v.hangar.set_tab(t); v.messages.list.clear()
		main.camp.offers[0]["bids"] = [0, 0]; await drawn(); var a := root.get_texture().get_image()
		main.camp.offers[0]["bids"] = [main.camp.offers[0]["min"], main.camp.offers[0]["min"]]; await drawn(); var b := root.get_texture().get_image()
		ok(a.get_data() == b.get_data(), "Reiter %d verrät ein Gebot" % t)
	main.camp.offers[0]["bids"] = [0, 0]
	await secret_lab()
	await secret_bets()
	for v in main.views: v.hangar.set_tab(3); v.messages.list.clear()
	await tap("p0_right"); await tap("p0_left"); await tap("p0_left"); ok(main.views[0].messages.list.is_empty(), "Bieten erzeugt eine Meldung")

## Das Labor richtet sich nach dem ganzen Geld: Mit und ohne Gebot sieht jede Auswahl gleich aus. Der Kauf wird trotzdem abgelehnt.
func secret_lab() -> void:
	var camp = main.camp
	for v in main.views: v.hangar.set_tab(1); v.messages.list.clear()
	for i in 2: camp.progs[i].money = 5000; camp.progs[i].wissen = 60; camp.progs[i].levels = {"rampe": 1, "tank_m": 1}
	for i in Parts.RESEARCH.size():
		for v in main.views: v.hangar.lab_cursor = i
		var seen: Array = []
		for bid in [0, 4990]:
			camp.offers[0]["bids"] = [bid, bid]; await drawn(); seen.append(root.get_texture().get_image().get_data())
		ok(seen[0] == seen[1], "Labor verrät ein Gebot bei %s" % Parts.RESEARCH[i]["id"])
	for p in 2:
		var h = main.views[p].hangar
		var tried := 0
		for i in Parts.RESEARCH.size():
			var price: Array = camp.price(p, Parts.RESEARCH[i])
			if price.is_empty() or price[0] > 5000 or price[1] > 60: continue
			camp.offers[0]["bids"] = [4990, 4990]; main.views[p].messages.list.clear(); h.lab_cursor = i; tried += 1
			var before := var_to_str([camp.progs[p].money, camp.progs[p].wissen, camp.progs[p].levels, camp.offers[0]["bids"]])
			await tap("p%d_ok" % p)
			ok(var_to_str([camp.progs[p].money, camp.progs[p].wissen, camp.progs[p].levels, camp.offers[0]["bids"]]) == before, "Kauf trotz Gebot ändert etwas: Spieler %d %s" % [p + 1, Parts.RESEARCH[i]["id"]])
			ok(main.views[p].messages.list.map(func(m): return m["text"]) == ["Nicht genug Geld"], "Ablehnung sagt etwas anderes: %s" % [main.views[p].messages.list])
		ok(tried > 5, "Labor: zu wenig geprüft")
		camp.offers[0]["bids"] = [0, 0]; h.lab_cursor = 0
		var money: int = camp.progs[p].money
		h.buy(range(Parts.RESEARCH.size()).filter(func(i): var c: Array = camp.price(p, Parts.RESEARCH[i]); return not c.is_empty() and c[0] <= 5000 and c[1] <= 60)[0])
		ok(camp.progs[p].money < money, "Ohne Gebot klappt der Kauf nicht")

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

## Wetten: mit und ohne Gebot dasselbe Bild für jeden Auftrag, mit und ohne Einsatz. Mehr als das freie Geld geht trotzdem nicht.
func secret_bets() -> void:
	var camp = main.camp
	for p in 2:
		var h = main.views[p].hangar
		for v in main.views: v.hangar.set_tab(2); v.messages.list.clear()
		camp.progs[p].money = 5000
		var list: Array = h.board().map(func(c): return c["id"])
		for stake in [0, 50]:
			for i in list.size():
				var cap: int = Campaign.bet_cap(camp.find(list[i]))
				h.board_cursor = i; camp.bets[p] = {"id": list[i], "stake": stake} if stake > 0 and cap > 0 else {}
				var seen: Array = []
				for bid in [0, 4950 - stake]:
					camp.offers[0]["bids"] = [0, 0]; camp.offers[0]["bids"][p] = bid; await drawn(); seen.append(root.get_texture().get_image().get_data())
				ok(seen[0] == seen[1], "Wette verrät ein Gebot: Spieler %d %s Einsatz %d" % [p + 1, list[i], stake])
				# freies Geld 20: Einsatz wird abgelehnt, nichts ändert sich
				camp.offers[0]["bids"][p] = 4980 - stake; main.views[p].messages.list.clear()
				var before := var_to_str([camp.progs[p].money, camp.bets, camp.offers[0]["bids"]])
				await tap("p%d_right" % p)
				ok(var_to_str([camp.progs[p].money, camp.bets, camp.offers[0]["bids"]]) == before, "Wette über das freie Geld hinaus")
				var want := "Mehr geht nicht: höchstens die halbe Auftragssumme" if cap <= stake else "Nicht genug Geld"
				ok(main.views[p].messages.list.map(func(m): return m["text"]) == [want], "Wette abgelehnt mit %s statt %s" % [main.views[p].messages.list, want])
				main.views[p].messages.list.clear()
		camp.bets[p] = {}; camp.offers[0]["bids"] = [0, 0]
		h.board_cursor = 0; await tap("p%d_right" % p); ok(camp.bets[p].get("stake", 0) == 50, "Wetten geht nicht mehr")
		camp.bets[p] = {}; main.views[p].messages.list.clear()

## Jeder Auftragsname, den es gibt, steht ganz auf dem Brett, auch mit Nadel, Wette, Spezialteil und dem höchsten Lohn.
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
	var weekly: Array = found.values()
	print("Auftragsnamen: %d Meilensteine, %d Wochenaufträge" % [story.size(), weekly.size()])
	for i in story.size(): story[i]["req"] = []; story[i]["done"] = [0, 0]
	var item: Dictionary = M.make_item("n1", "luna", 3, rng)
	for c in weekly + story: c["item"] = item
	for i in weekly.size(): weekly[i]["id"] = "n%d" % i; weekly[i]["expires"] = camp.week
	camp.events[int(camp.clocks[0])] = "messe"; camp.events[int(camp.clocks[1])] = "messe"
	for i in 2: camp.progs[i].levels["sponsoren"] = 3; camp.progs[i].pins = (weekly + story).map(func(c): return c["id"])
	var least := 100
	var seen := {}
	for start in range(0, maxi(weekly.size(), 19), 4):
		# zwei gewählte und zwei ersteigerte Wochenaufträge, dreizehn offene Meilensteine sind das Meiste, was im Spiel vorkommt
		for part in [story.slice(0, 13), story.slice(6, 19), story.slice(start, start + 3)]:
			var some: Array = weekly.slice(start, start + 4)
			camp.contracts = some + part + moon
			for p in 2:
				for c in some: c["holder"] = p
				var h = main.views[p].hangar
				h.names = {}; h.set_tab(2)
				for v in main.views: v.queue_redraw(); v.hangar.queue_redraw()
				await drawn()
				var rows: Array = h.board().filter(func(c): return h.names.has(c["name"])).map(func(c): return h.names[c["name"]][3])
				for i in rows.size():
					ok(rows[i].end.y <= h._bottom() - 150.0, "Zeile %d liegt unter der Beschreibung" % i)
					for k in i: ok(not rows[i].intersects(rows[k]), "Zeilen %d und %d überlappen" % [k, i])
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
	ok(seen.size() == weekly.size() + story.size() + 1, "Nicht jeder Name geprüft: %d" % seen.size())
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
