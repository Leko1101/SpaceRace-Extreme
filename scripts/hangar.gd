extends Control
## Zwischen den Flügen: Werkstatt, Labor, Aufträge und Schwarzmarkt.

const Parts = preload("res://scripts/parts.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Market = preload("res://scripts/market.gd")
const Progress = preload("res://scripts/progress.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Art = preload("res://scripts/art.gd")

const TABS: Array[String] = ["Werkstatt", "Labor", "Aufträge", "Schwarzmarkt", "Schmiede"]
const PANEL := Color("151b28")
const TEXT := Color("e8edf5")
const DIM := Color("8b97ab")
const GOOD := Color("7be08a")
const BAD := Color("ff6b6b")
const GOLD := Color("ffd866")
const TOP := 144.0
const DAY_HOLD := 0.6               # so lange halten, um einen Tag zu warten

var view                            # player_view.gd (ohne Typ wegen gegenseitigem Laden)
var tab := 0
var tab_time := 0.0
var in_palette := true
var on_launch := true               # der Knopf STARTEN ist gewählt
var row := 0
var col := 0
var slot := 3                       # gewähltes Teil in der Rakete
var grabbed := false
var lab_cursor := 0
var board_cursor := 0
var market_cursor := 0
var forge_cursor := 0
var picks: Array = []               # für die Schmiede gewählte Spezialteile
var week_hold := 0.0
var day_hold := -1.0                # unter 0: Taste nicht neu gedrückt. Je Druck höchstens ein Tag
var hits: Array = []                # Mausflächen: [Rect2, Callable links, Callable rechts]


func reset() -> void:
	tab = 0
	in_palette = true
	on_launch = true
	row = 0
	col = 0
	slot = 3
	grabbed = false
	lab_cursor = 0
	board_cursor = 0
	market_cursor = 0
	forge_cursor = 0
	picks = []


func _process(delta: float) -> void:
	if not visible:
		return
	tab_time += delta
	view.prog.levels["montag"] = int(view.camp.is_monday(view.player))
	if view.active:
		_common(delta)
		if visible:
			match tab:
				0: _process_build()
				1: _process_lab()
				2: _process_board()
				3: _process_market()
				4: _process_forge()
	queue_redraw()


func set_tab(t: int) -> void:
	Telemetry.note("tab", view.player, {"tab": TABS[tab], "secs": snappedf(tab_time, 0.1)})
	tab = posmod(t, TABS.size())
	tab_time = 0.0
	grabbed = false
	view.sound("click")


func _common(delta: float) -> void:
	var camp: Campaign = view.camp
	var p: int = view.player
	var dir := int(view.pressed("tab_next")) - int(view.pressed("tab_prev"))
	if dir != 0:
		set_tab(tab + dir)
	if view.pressed("day"):
		if camp.is_waiting(p):
			view.toast("Deine Woche ist schon vorbei")
		else:
			day_hold = 0.0
	if day_hold >= 0.0:
		if view.held("day"):
			day_hold += delta
			if day_hold > DAY_HOLD:
				day_hold = -1.0
				camp.wait_day(p)
				Telemetry.note("wait_day", p, {"day": camp.clocks[p]})
				view.sound("click")
				view.toast("Einen Tag gewartet, jetzt ist %s" % Campaign.day_name(camp.clocks[p]) if not camp.is_waiting(p) else "Deine Woche ist vorbei")
				view.saved_state.emit()
		else:
			day_hold = -1.0
			Telemetry.note("day_tap", p, {})
			view.toast("%s halten, um einen Tag zu warten" % view.labels()["day"])
	if view.held("abort") and not camp.is_waiting(p):
		week_hold += delta
		if week_hold > 1.2:
			week_hold = 0.0
			Telemetry.note("skip_week", p, {"day": camp.clocks[p]})
			camp.skip_week(p)
			view.toast("Woche beendet. Du kannst bis Montag im Simulator üben.")
			view.saved_state.emit()
	else:
		week_hold = 0.0
	if view.pressed("start"):
		if tab != 0:
			set_tab(0)
		else:
			try_launch()


func try_launch() -> void:
	var camp: Campaign = view.camp
	var problem: String = view.prog.launch_problem()
	if problem != "":
		view.toast(problem)
		Telemetry.note("launch_problem", view.player, {"problem": problem})
	elif camp.launch_blocked(view.player):
		view.toast("Sturm: heute keine Starts")
	else:
		Telemetry.note("tab", view.player, {"tab": TABS[tab], "secs": snappedf(tab_time, 0.1)})
		tab_time = 0.0
		day_hold = -1.0
		view.launch()


# --- Werkstatt -----------------------------------------------------------------

func palette_rows() -> Array:
	var rows: Array = Parts.PALETTE.duplicate()
	var items: Array = view.prog.items.keys()
	if not items.is_empty():
		rows.append(["Spezialteile", items])
	return rows


func _process_build() -> void:
	var prog: Progress = view.prog
	var stack: Array = prog.stack
	var step := int(view.pressed("slot_next")) - int(view.pressed("slot_prev"))
	if step != 0:
		prog.slot = posmod(prog.slot + step, Progress.BLUEPRINTS)
		stack = prog.stack
		slot = stack.size() - 1
		grabbed = false
		view.sound("click")
	slot = clampi(slot, 0, stack.size() - 1)
	var dx := int(view.pressed("right")) - int(view.pressed("left"))
	var dy := int(view.pressed("down")) - int(view.pressed("up"))
	if on_launch:
		if dy < 0:
			on_launch = false
			row = palette_rows().size() - 1
			slot = stack.size() - 1
			view.sound("click")
		elif view.pressed("ok"):
			try_launch()
		return
	if dy > 0 and not grabbed and (row >= palette_rows().size() - 1 if in_palette else slot >= stack.size() - 1):
		on_launch = true
		view.sound("click")
		return
	if in_palette:
		var rows := palette_rows()
		row = clampi(row + dy, 0, rows.size() - 1)
		col = mini(col, rows[row][1].size() - 1)
		if dx < 0 and col == 0:
			in_palette = false
		else:
			col = clampi(col + dx, 0, rows[row][1].size() - 1)
		if view.pressed("ok"):
			add_part(rows[row][1][col])
	else:
		if dx > 0:
			in_palette = true
			grabbed = false
		var to := clampi(slot + dy, 1 if grabbed else 0, stack.size() - 1)
		if grabbed and to != slot:
			var id: String = stack[slot]
			stack.remove_at(slot)
			stack.insert(to, id)
			view.edits += 1
		slot = to
		if view.pressed("ok") and slot > 0:
			grabbed = not grabbed
			view.sound("click")
	if view.pressed("remove"):
		remove_part(slot)
	if view.pressed("dup") and slot > 0:
		add_part(stack[slot])


func add_part(id: String) -> void:
	var prog: Progress = view.prog
	var stack: Array = prog.stack
	if not prog.has_part(id):
		view.toast("%s zuerst im Labor erforschen" % Parts.part(id)["name"])
		return
	if stack.size() >= Progress.MAX_SLOTS and Parts.part(id)["kind"] != "capsule":
		view.toast("Die Rakete ist voll")
		return
	if prog.items.has(id) and id in stack:
		view.toast("Dieses Spezialteil gibt es nur einmal")
		return
	# Schirm, Beine und Nutzlast gehören in die oberste Stufe, alles andere hinter das gewählte Teil.
	var kind: String = Parts.part(id)["kind"]
	if kind == "capsule":
		if stack[0] != id:
			stack[0] = id
			view.edits += 1
			view.sound("click")
		return
	var at := 1 if kind in ["chute", "legs", "payload", "rcs", "arm", "shield"] else slot + 1
	stack.insert(at, id)
	slot = at if kind not in ["chute", "legs", "payload", "rcs", "arm", "shield"] else slot + 1
	view.edits += 1
	view.sound("click")


func remove_part(i: int) -> void:
	var stack: Array = view.prog.stack
	if i <= 0 or i >= stack.size():
		return
	stack.remove_at(i)
	slot = clampi(i - 1 if i >= stack.size() else i, 0, stack.size() - 1)
	grabbed = false
	view.edits += 1
	view.sound("click")


# --- Labor, Aufträge, Markt --------------------------------------------------------

func _process_lab() -> void:
	var step := int(view.pressed("down")) - int(view.pressed("up"))
	lab_cursor = posmod(lab_cursor + step, Parts.RESEARCH.size())
	if view.pressed("ok"):
		buy(lab_cursor)


func buy(i: int) -> void:
	var r: Dictionary = Parts.RESEARCH[i]
	var camp: Campaign = view.camp
	if camp.buy(view.player, r):
		view.sound("buy")
		view.toast("%s erforscht!" % r["name"])
		view.saved_state.emit()
	elif camp.price(view.player, r).is_empty():
		view.toast("Schon voll ausgebaut")
	else:
		var cost := camp.price(view.player, r)
		view.toast("Nicht genug Wissen: Messgerät mitnehmen!" if view.prog.wissen < cost[1] else "Nicht genug Geld")


## Eigene Wochenaufträge, dann offene Meilensteine, zuletzt der Mond.
func board() -> Array:
	var camp: Campaign = view.camp
	var list := camp.weekly(view.player).filter(func(c: Dictionary) -> bool: return c["done"][view.player] == 0)
	for c in camp.contracts:
		if c["expires"] == 0 and (c["id"] == "moon" or camp.is_open(c, view.player)):
			list.append(c)
	return list


func _process_board() -> void:
	var list := board()
	if list.is_empty():
		return
	var step := int(view.pressed("down")) - int(view.pressed("up"))
	board_cursor = posmod(clampi(board_cursor, 0, list.size() - 1) + step, list.size())
	if view.pressed("ok"):
		toggle_pin(list[board_cursor]["id"])
	var dir := int(view.pressed("right")) - int(view.pressed("left"))
	if dir != 0:
		bet(list[board_cursor]["id"], dir)


func bet(id: String, dir: int) -> void:
	if view.camp.change_bet(view.player, id, dir):
		view.sound("click")
	elif dir > 0:
		view.toast("Mehr geht nicht: halbe Auftragssumme oder dein freies Geld")


func toggle_pin(id: String) -> void:
	var pins: Array = view.prog.pins
	if id in pins:
		pins.erase(id)
	else:
		pins.append(id)
		if pins.size() > 4:
			pins.pop_front()
	view.sound("click")


func _process_market() -> void:
	var offers: Array = view.camp.offers
	if offers.is_empty():
		return
	var step := int(view.pressed("down")) - int(view.pressed("up"))
	market_cursor = posmod(clampi(market_cursor, 0, offers.size() - 1) + step, offers.size())
	var dir := int(view.pressed("right")) - int(view.pressed("left"))
	if dir != 0:
		# Klingt immer gleich, damit der Rivale nichts heraushört.
		view.camp.change_bid(view.player, market_cursor, dir)
		view.sound("click")
	if view.pressed("dup"):
		var problem: String = view.camp.spy(view.player, market_cursor)
		view.toast(problem if problem != "" else "Gesehen! %s halten, um es zu lesen" % view.labels()["ok"])
		view.sound("click" if problem != "" else "buy")


func _process_forge() -> void:
	var ids: Array = view.prog.items.keys()
	picks = picks.filter(func(id: String) -> bool: return id in ids)
	if ids.is_empty():
		return
	var step := int(view.pressed("down")) - int(view.pressed("up"))
	forge_cursor = posmod(clampi(forge_cursor, 0, ids.size() - 1) + step, ids.size())
	if view.pressed("ok"):
		toggle_pick(ids[forge_cursor])
	if view.pressed("dup"):
		forge()


func toggle_pick(id: String) -> void:
	if id in picks:
		picks.erase(id)
	elif picks.size() < 3:
		var problem: String = view.camp.forge_problem(view.player, picks + [id])
		if picks.size() < 2 and problem.begins_with("Wähle"):
			problem = ""
		if problem != "":
			view.toast(problem)
			return
		picks.append(id)
	view.sound("click")


func forge() -> void:
	var problem: String = view.camp.forge_problem(view.player, picks)
	if problem != "":
		view.toast(problem)
		return
	var item: Dictionary = view.camp.forge(view.player, picks)
	picks = []
	slot = 0
	forge_cursor = maxi(0, view.prog.items.size() - 1)
	view.sound("buy")
	view.toast("Geschmiedet: %s (%s)" % [item["name"], Market.TIERS[int(item["tier"])]], 7.0)
	view.saved_state.emit()


# --- Maus (nur Spieler 1) --------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed or not view.active:
		return
	on_launch = false
	for i in range(hits.size() - 1, -1, -1):
		if hits[i][0].has_point(event.position):
			if event.button_index == MOUSE_BUTTON_LEFT:
				hits[i][1].call()
			elif event.button_index == MOUSE_BUTTON_RIGHT and hits[i].size() > 2:
				hits[i][2].call()
			accept_event()
			return


# --- Zeichnen ----------------------------------------------------------------------------

func _draw() -> void:
	hits.clear()
	var camp: Campaign = view.camp
	var prog: Progress = view.prog
	draw_rect(Rect2(Vector2.ZERO, size), Color("0c111b"))
	draw_rect(Rect2(0, 0, size.x, 40), PANEL)
	draw_rect(Rect2(0, 39, size.x, 2), view.color)
	view.text(self, Vector2(12, 28), "Spieler %d" % (view.player + 1), 20, view.color)
	view.text(self, Vector2(0, 28), "%d €" % prog.money, 20, GOOD, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 150)
	view.text(self, Vector2(0, 28), "%d Wissen" % prog.wissen, 18, Color("9ec5ff"), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 12)
	_draw_calendar(camp)
	var tw := (size.x - 24.0) / TABS.size()
	for i in TABS.size():
		var r := Rect2(12 + i * tw, 113, tw - 4, 25)
		draw_rect(r, Color(view.color, 0.3) if i == tab else PANEL)
		view.text(self, r.position + Vector2(0, 18), TABS[i], 15, TEXT if i == tab else DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		hits.append([r, set_tab.bind(i)])
	match tab:
		0: _draw_build(prog)
		1: _draw_lab(camp)
		2: _draw_board(camp)
		3: _draw_market(camp)
		4: _draw_forge(camp)
	if week_hold > 0.0:
		var r := Rect2(size.x * 0.25, size.y * 0.5, size.x * 0.5, 24)
		draw_rect(r, Color(0, 0, 0, 0.8))
		draw_rect(Rect2(r.position, Vector2(r.size.x * week_hold / 1.2, r.size.y)), Color(BAD, 0.7))
		view.text(self, r.position + Vector2(0, 17), "Woche beenden", 15, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	elif day_hold > 0.1:
		var r := Rect2(size.x * 0.25, size.y * 0.5, size.x * 0.5, 24)
		draw_rect(r, Color(0, 0, 0, 0.8))
		draw_rect(Rect2(r.position, Vector2(r.size.x * day_hold / DAY_HOLD, r.size.y)), Color(GOLD, 0.6))
		view.text(self, r.position + Vector2(0, 17), "Einen Tag warten", 15, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	view.draw_toasts(self, size.y - 62)


func _draw_calendar(camp: Campaign) -> void:
	var p: int = view.player
	var first := (camp.week - 1) * 7
	var now := int(floorf(camp.clocks[p] + 0.0001)) - first
	var over: bool = camp.is_waiting(p)
	view.text(self, Vector2(12, 61), "Woche %d" % camp.week, 15, DIM)
	view.text(self, Vector2(12, 82), "beendet" if over else Campaign.day_name(camp.clocks[p]), 16)
	var x0 := 104.0
	var w := (size.x - x0 - 12.0) / 7.0
	for d in 7:
		var r := Rect2(x0 + d * w, 46, w - 3, 44)
		var ev: String = camp.events.get(first + d, "")
		var past := over or d < now
		var fade := 0.4 if past else 1.0
		draw_rect(r, Color(PANEL if ev == "" else {"sturm": Color("5a2b35"), "messe": Color("4a431f"), "rabatt": Color("1f4a35"), "forschung": Color("223d63")}[ev], fade))
		view.text(self, r.position + Vector2(5, 13), Campaign.DAYS[d], 12, Color(TEXT if d == now and not over else DIM, fade))
		if ev != "":
			view.text(self, r.position + Vector2(5, 27), Campaign.EVENTS[ev]["name"], 12, Color(TEXT, fade))
			view.text(self, r.position + Vector2(5, 40), Campaign.EVENTS[ev]["short"], 11, Color(GOLD, fade), HORIZONTAL_ALIGNMENT_LEFT, w - 8)
		if d == now and not over:
			draw_rect(r, view.color, false, 2.5)
		if d == int(floorf(camp.clocks[1 - p] + 0.0001)) - first:
			draw_circle(r.position + Vector2(r.size.x - 9, 9), 4.5, view.COLORS[1 - p])
	var line := "Jeder Start kostet einen Tag. Noch %d Starts diese Woche." % camp.starts_left(p)
	if over:
		line = "Deine Woche ist vorbei. Montag geht es weiter, sobald Spieler %d fertig ist." % (2 - p)
	elif camp.starts_today(p) > 1:
		line = "Heute 2 Starts möglich (Bodencrew). Noch %d Starts diese Woche." % camp.starts_left(p)
	elif camp.starts_left(p) == 1:
		line = "Letzter Start dieser Woche. Lange Flüge enden spätestens am Sonntag."
	view.text(self, Vector2(12, 106), line, 13, GOLD, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)


func _help(a: String, b: String) -> void:
	view.text(self, Vector2(12, size.y - 28), a, 13, DIM)
	view.text(self, Vector2(12, size.y - 9), b, 13, DIM)


func _draw_build(prog: Progress) -> void:
	var l: Dictionary = view.labels()
	var stack: Array = prog.stack
	var segs := Parts.build_segments(stack, prog.levels)
	var panel := Rect2(12, TOP, 150, 340)
	draw_rect(panel, PANEL)
	view.text(self, panel.position + Vector2(0, 20), "Bauplan %d/%d" % [prog.slot + 1, Progress.BLUEPRINTS], 14, TEXT, HORIZONTAL_ALIGNMENT_CENTER, panel.size.x)
	hits.append([Rect2(panel.position, Vector2(75, 28)), func() -> void: prog.slot = posmod(prog.slot - 1, Progress.BLUEPRINTS)])
	hits.append([Rect2(panel.position + Vector2(75, 0), Vector2(75, 28)), func() -> void: prog.slot = posmod(prog.slot + 1, Progress.BLUEPRINTS)])
	var s := minf(34.0, 290.0 / maxf(Parts.total_height(segs), 1.0))
	Art.rocket(self, panel.get_center() + Vector2(0, 10), 0.0, s, segs, 0.0, 0.0, view.color)

	var stage := 1
	for id in stack:
		if Parts.part(id)["kind"] == "decoupler":
			stage += 1
	for i in stack.size():
		var p := Parts.part(stack[i])
		var r := Rect2(168, TOP + i * 21.2, 176, 19.5)
		var selected := i == slot and not on_launch
		if selected:
			draw_rect(r, Color(view.color, 0.45 if grabbed else (0.15 if in_palette else 0.3)))
			draw_rect(r, view.color, false, 1.0 if in_palette else 2.0)
		if p["kind"] == "decoupler":
			draw_line(r.position + Vector2(0, 1), r.position + Vector2(r.size.x, 1), GOLD, 2.0)
		var tier: int = p.get("tier", 0)
		view.text(self, r.position + Vector2(6, 15), p["name"].replace("Triebwerk ", "").replace("-Paar", ""), 13, Market.TIER_COLORS[tier] if tier > 0 else TEXT, HORIZONTAL_ALIGNMENT_LEFT, 122)
		view.text(self, r.position + Vector2(0, 15), "%.2f t" % (p["mass"] + p.get("fuel", 0.0)), 12, DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 5)
		hits.append([r, func() -> void: slot = i; in_palette = false, remove_part.bind(i)])

	var px := 352.0
	var tile := minf((size.x - px - 8.0) / 6.0, 90.0)
	var rows := palette_rows()
	slot = clampi(slot, 0, stack.size() - 1)
	var described: String = stack[slot] if not in_palette and not on_launch else ""
	for ry in rows.size():
		var y := TOP + ry * 68.0
		var ids: Array = rows[ry][1]
		view.text(self, Vector2(px, y + 11), rows[ry][0], 12, DIM)
		var offset := maxi(0, col - 5) if ry == row and in_palette else 0
		for cx in mini(6, ids.size() - offset):
			var id: String = ids[cx + offset]
			var r := Rect2(px + cx * tile, y + 14, tile - 4, 50)
			var have := prog.has_part(id)
			var tier: int = Parts.part(id).get("tier", 0)
			draw_rect(r, PANEL)
			Art.icon(self, r.grow(-3), id, view.color)
			if not have or (tier > 0 and id in stack):
				draw_rect(r, Color(0.05, 0.07, 0.11, 0.78))
				view.text(self, r.position + Vector2(0, 30), "Labor" if not have else "drin", 12, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			if tier > 0:
				draw_rect(r, Market.TIER_COLORS[tier], false, 1.5)
			if in_palette and not on_launch and ry == row and cx + offset == col:
				draw_rect(r.grow(1), Color.WHITE, false, 2.5)
				described = id
			hits.append([r, func() -> void: row = ry; col = cx + offset; in_palette = true; add_part(id)])

	var y := TOP + 352.0
	if described != "":
		var p := Parts.part(described)
		var info: String = p["name"] + ": " + Parts.INFO.get(Parts.base_of(described), "")
		view.text(self, Vector2(12, y), info, 14, TEXT, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
		var numbers: Array = ["%.2f t" % (p["mass"] + p.get("fuel", 0.0))]
		if p.has("thrust"):
			numbers.append("Schub %d kN" % int(p["thrust"]))
			numbers.append("Effizienz %d m/s" % int(p["ve"]))
		if p.has("fuel"):
			numbers.append("Treibstoff %.2f t" % p["fuel"])
		if p.has("traits"):
			numbers = Market.trait_lines({"traits": p["traits"]}).map(func(t: Array) -> String: return t[0])
		view.text(self, Vector2(12, y + 19), "   ".join(numbers), 13, DIM, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)

	y += 46.0
	var stats := Parts.stage_stats(stack, prog.levels)
	var mass: float = stats[0]["mass"]
	var total := 0.0
	for i in stats.size():
		total += stats[i]["dv"]
	var over := mass > prog.pad_limit() + 0.0001
	view.text(self, Vector2(12, y), "Masse %.2f / %d t" % [mass, int(prog.pad_limit())], 17, BAD if over else TEXT)
	view.text(self, Vector2(200, y), "Δv %d m/s" % int(total), 17)
	view.text(self, Vector2(340, y), "Orbit 1700   Station 2000   Mond 2500", 13, DIM)
	for i in mini(3, stats.size()):
		var weak: bool = stats[i]["twr"] < (1.05 if i == 0 else 0.4)
		view.text(self, Vector2(12, y + 19 + i * 17), "Stufe %d: %d m/s, Schub/Gewicht %.1f" % [i + 1, int(stats[i]["dv"]), stats[i]["twr"]], 13, BAD if weak else DIM)
	var problem := prog.launch_problem()
	var waiting: bool = view.camp.is_waiting(view.player)
	var button := Rect2(size.x - 262, y + 10, 250, 38)
	draw_rect(button, Color(BAD if problem != "" else (GOLD if waiting else GOOD), 0.25))
	draw_rect(button, BAD if problem != "" else (GOLD if waiting else GOOD), false, 1.5)
	if on_launch:
		draw_rect(button.grow(3), Color.WHITE, false, 3.0)
	var word := "SIMULATOR" if waiting else "STARTEN"
	if on_launch:
		word = "%s: %s" % [l["ok"], word]
	elif l["start"] != "":
		word = "%s: %s" % [l["start"], word]
	else:
		word += " (ganz nach unten)"
	view.text(self, button.position + Vector2(0, 25), problem if problem != "" else word, 14 if problem != "" else 18, TEXT, HORIZONTAL_ALIGNMENT_CENTER, button.size.x)
	hits.append([button, try_launch])
	if prog.levels.get("montag", 0) > 0 and stack.any(func(id: String) -> bool: return Parts.part(id).has("monday")):
		view.text(self, Vector2(12, y + 74), "Heute ist Montag: dein Montagsmodell hat weniger Schub.", 14, GOLD)
	if waiting:
		view.text(self, Vector2(12, y + 74), "Deine Woche ist vorbei. Üben ist kostenlos, bis dein Rivale fertig ist.", 14, GOLD)
	if on_launch:
		_help("%s: Rakete starten   hoch: Rakete umbauen   %s: Bauplan" % [l["ok"], l["slot"]],
			"%s: Reiter   %s halten: Tag warten   %s halten: Woche beenden   %s: Menü" % [l["tabs"], l["day"], l["abort"], l["menu"]])
	elif in_palette:
		_help("%s: wählen   %s: anbauen   %s: entfernen   %s: Bauplan   links: Teile verschieben" % [l["move"], l["ok"], l["remove"], l["slot"]],
			"%s: Reiter   %s halten: Tag warten   %s halten: Woche beenden   %s: Menü" % [l["tabs"], l["day"], l["abort"], l["menu"]])
	else:
		_help("%s: %s   %s: entfernen   %s: verdoppeln   rechts: Teileauswahl" % [l["ok"], "ablegen" if grabbed else "Teil verschieben", l["remove"], l["dup"]],
			"%s: Reiter   %s halten: Tag warten   %s halten: Woche beenden   %s: Menü" % [l["tabs"], l["day"], l["abort"], l["menu"]])


func _cost_text(cost: Array) -> String:
	return "%d €" % cost[0] + ("  %d W" % cost[1] if cost[1] > 0 else "")


func _draw_lab(camp: Campaign) -> void:
	var p: int = view.player
	var row_h := minf(27.0, (size.y - TOP - 130.0) / Parts.RESEARCH.size())
	for i in Parts.RESEARCH.size():
		var r: Dictionary = Parts.RESEARCH[i]
		var rect := Rect2(12, TOP + i * row_h, size.x - 24, row_h - 2)
		if i == lab_cursor:
			draw_rect(rect, Color(view.color, 0.25))
			draw_rect(rect, view.color, false, 1.5)
		var lv: int = view.prog.level(r["id"])
		var cost := camp.price(p, r)
		var y := rect.position.y + row_h * 0.68
		view.text(self, Vector2(22, y), r["name"], 15, DIM if cost.is_empty() else TEXT)
		if r["costs"].size() > 1:
			view.text(self, Vector2(210, y), "%d/%d" % [lv, r["costs"].size()], 13, DIM)
		if camp.progs[1 - p].level(r["id"]) > lv:
			view.text(self, Vector2(270, y), "Rivale hat es: -25 %", 13, GOLD)
		view.text(self, Vector2(12, y), "erledigt" if cost.is_empty() else _cost_text(cost), 15, DIM if cost.is_empty() else (GOOD if camp.can_buy(p, r) else BAD), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 34)
		hits.append([rect, func() -> void:
			if lab_cursor == i:
				buy(i)
			lab_cursor = i])
	view.text(self, Vector2(12, size.y - 98), Parts.RESEARCH[lab_cursor]["desc"], 15, TEXT, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
	var l: Dictionary = view.labels()
	_help("%s: wählen   %s: kaufen   %s: Reiter" % [l["move"], l["ok"], l["tabs"]],
		"Flüge: %d   Rekordhöhe: %s   Satelliten: %d, im Netz: %d (+%d € je Woche)" % [view.prog.flights, view.dist(view.prog.best_alt), view.prog.sats, view.prog.sats_in_net(), view.prog.weekly_sat_income()])


func _draw_board(camp: Campaign) -> void:
	var p: int = view.player
	var list := board()
	board_cursor = clampi(board_cursor, 0, maxi(0, list.size() - 1))
	_draw_duel(camp)
	var rival := camp.weekly(1 - p).map(func(c: Dictionary) -> String: return c["name"] + (" (erfüllt)" if c["done"][1 - p] > 0 else ""))
	view.text(self, Vector2(12, TOP + 76), "Spieler %d fliegt diese Woche: %s" % [2 - p, ", ".join(rival) if not rival.is_empty() else "keine Wochenaufträge"], 12, view.COLORS[1 - p], HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
	var top := TOP + 84.0
	var row_h := minf(27.0, (size.y - top - 190.0) / maxf(list.size(), 1.0))
	for i in list.size():
		var c: Dictionary = list[i]
		var rect := Rect2(12, top + i * row_h, size.x - 24, row_h - 2)
		if i == board_cursor:
			draw_rect(rect, Color(view.color, 0.25))
			draw_rect(rect, view.color, false, 1.5)
		var y := rect.position.y + row_h * 0.68
		if c["id"] in view.prog.pins:
			draw_circle(Vector2(24, y - 5), 4.5, GOLD)
		var tier := int(c["item"]["tier"]) if c.has("item") and (c["expires"] > 0 or camp.is_first(c, p)) else 0
		view.text(self, Vector2(36, y), c["name"], 15, GOLD if c["id"] == "moon" else (view.color if c["expires"] > 0 else TEXT))
		if tier > 0:
			view.text(self, Vector2(228, y), "+ " + Market.TIERS[tier], 13, Market.TIER_COLORS[tier])
		var state := "Meilenstein"
		var col2 := DIM
		if c["id"] == "moon":
			state = "Wettrennen"
			if c["owner"] >= 0:
				state = "vorläufig deiner" if c["owner"] == p else "schlag %s!" % Campaign.date_text(c["time"])
				col2 = GOOD if c["owner"] == p else BAD
		elif c["expires"] > 0:
			state = "deiner bis Sonntag"
		elif camp.is_first(c, p):
			state = "Bonus +50 %" if c["done"][1 - p] == 0 else "Bonus bis Sonntag"
			col2 = GOLD
		if camp.bets[p].get("id", "") == c["id"]:
			state = "Wette %d €" % int(camp.bets[p]["stake"])
			col2 = GOLD
		view.text(self, Vector2(322, y), state, 13, col2)
		view.text(self, Vector2(12, y), "Sieg" if c["id"] == "moon" else _cost_text(camp.reward(c, p, camp.clocks[p])), 14, GOOD, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 34)
		hits.append([rect, func() -> void:
			if board_cursor == i:
				toggle_pin(c["id"])
			board_cursor = i, func() -> void:
			board_cursor = i
			bet(c["id"], 1)])
	if not list.is_empty():
		var c: Dictionary = list[board_cursor]
		var y := size.y - 170.0
		draw_rect(Rect2(12, y - 20, size.x - 24, 2), PANEL)
		draw_multiline_string(ThemeDB.fallback_font, Vector2(12, y), Campaign.describe(c), HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, 15, 2, TEXT)
		if c.has("item") and (c["expires"] > 0 or camp.is_first(c, p)):
			var item: Dictionary = c["item"]
			view.text(self, Vector2(12, y + 42), "Belohnung: %s (%s)" % [item["name"], Market.TIERS[int(item["tier"])]], 15, Market.TIER_COLORS[int(item["tier"])])
			draw_multiline_string(ThemeDB.fallback_font, Vector2(12, y + 60), " · ".join(Market.trait_lines(item).map(func(t: Array) -> String: return t[0])), HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, 12, 2, DIM)
		var rule := "Für beide offen. In einer früheren Woche als der Rivale: +50 % Geld" + (" und das Spezialteil" if c.has("item") else "") + ", in derselben auch."
		if c["id"] == "moon":
			rule = "Das Rennen um den Sieg: hier zählt, wer zuerst landet."
		elif c["expires"] > 0:
			rule = "Nur für dich." + (" Dein Preis: %d %%." % c["price"] if c["price"] != 100 else "") + " Bleibt er liegen, wählst du nächste Woche als Zweiter."
		view.text(self, Vector2(12, y + 94), rule, 13, DIM, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
		if Campaign.bet_cap(c) > 0:
			var stake := int(camp.bets[p].get("stake", 0)) if camp.bets[p].get("id", "") == c["id"] else 0
			var line := "Wette, dass es beim nächsten Flug klappt: links/rechts, höchstens %d €, Gewinn %d %%" % [Campaign.bet_cap(c), roundi((Campaign.bet_odds(c) - 1.0) * 100.0)]
			if stake > 0:
				line = "Wette auf den nächsten Flug: %d € Einsatz, %d € Gewinn (links/rechts ändern)" % [stake, int(stake * (Campaign.bet_odds(c) - 1.0))]
			view.text(self, Vector2(12, y + 112), line, 13, GOLD if stake > 0 else DIM, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
	var l: Dictionary = view.labels()
	_help("%s: wählen   %s: für die Fluganzeige anheften   %s: Reiter" % [l["move"], l["ok"], l["tabs"]], _station_text())


func _station_text() -> String:
	var n := mini(view.prog.supplies, Parts.MODULES.size())
	if n == Parts.MODULES.size():
		return "Deine Station ist voll ausgebaut."
	var m: Dictionary = Parts.MODULES[n]
	return "Deine Station: %d/%d Module. Nächste Fracht bringt: %s (%s)" % [n, Parts.MODULES.size(), m["name"], m["desc"]]


func _draw_duel(camp: Campaign) -> void:
	var d: Dictionary = camp.duel
	var r := Rect2(12, TOP, size.x - 24, 60)
	draw_rect(r, Color("2a2140"))
	draw_rect(r, Color("8f6bff"), false, 1.0)
	view.text(self, r.position + Vector2(10, 18), "Duell der Woche: " + Campaign.DUELS[d["kind"]]["name"], 15, Color("c9b5ff"))
	view.text(self, r.position + Vector2(0, 18), "%d €  %d W" % [d["money"], d["wissen"]], 14, GOOD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
	view.text(self, r.position + Vector2(10, 36), Campaign.duel_text(d), 13, TEXT, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20)
	for i in 2:
		view.text(self, r.position + Vector2(10 + i * 240, 53), "Spieler %d: %s" % [i + 1, Campaign.duel_score(d, d["scores"][i])], 13, view.COLORS[i])


func _draw_market(camp: Campaign) -> void:
	var p: int = view.player
	var l: Dictionary = view.labels()
	var reveal: bool = view.held("ok")
	view.text(self, Vector2(12, TOP + 14), "Geheime Gebote: am Sonntag bekommt der Höchste das Teil, der andere behält sein Geld.", 13, DIM, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
	market_cursor = clampi(market_cursor, 0, maxi(0, camp.offers.size() - 1))
	for i in camp.offers.size():
		var o: Dictionary = camp.offers[i]
		var item: Dictionary = o["item"]
		var tier := int(item["tier"])
		var tc := Market.TIER_COLORS[tier]
		var r := Rect2(12, TOP + 24 + i * 124.0, size.x - 24, 118)
		draw_rect(r, Color(tc, 0.10))
		draw_rect(r, Color.WHITE if i == market_cursor else Color(tc, 0.6), false, 2.5 if i == market_cursor else 1.0)
		var ir := Rect2(r.position + Vector2(8, 8), Vector2(84, 102))
		draw_rect(ir, PANEL)
		Market.register(item)
		Art.icon(self, ir.grow(-10), item["uid"], view.color)
		view.text(self, r.position + Vector2(102, 22), item["name"], 17, tc)
		view.text(self, r.position + Vector2(0, 22), Market.TIERS[tier], 14, tc, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		var lines := Market.trait_lines(item)
		for k in lines.size():
			view.text(self, r.position + Vector2(102, 42 + k * 17), ("+ " if lines[k][1] else "- ") + lines[k][0], 13, GOOD if lines[k][1] else BAD)
		if item.has("story"):
			view.text(self, r.position + Vector2(102, 108), item["story"], 13, DIM)
		view.text(self, r.position + Vector2(0, 62), "ab %d €" % o["min"], 14, DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		var hidden := "Gebot: ●●●"
		if reveal and i == market_cursor:
			hidden = "Gebot: %d €" % o["bids"][p] if o["bids"][p] > 0 else "kein Gebot"
			if camp.spied[p].has(str(i)):
				var seen := int(camp.spied[p][str(i)])
				view.text(self, r.position + Vector2(0, 80), "Rivale bot: %d €" % seen if seen > 0 else "Rivale: kein Gebot", 14, Color("c9b5ff"), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		view.text(self, r.position + Vector2(0, 100), hidden, 17, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		hits.append([r, func() -> void: market_cursor = i])
	var y := TOP + 24 + 3 * 124.0 + 18.0
	var top: Dictionary = camp.upcoming(camp.week + 1)[-1]
	var top_tier := int(top["item"]["tier"])
	view.text(self, Vector2(12, y), "Nächste Woche dabei: %s (%s), ab %d €" % [top["item"]["name"], Market.TIERS[top_tier], top["min"]], 14, Market.TIER_COLORS[top_tier], HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
	_help("%s: Teil und Gebot wählen   %s halten: Gebot zeigen   %s: Spion losschicken" % [l["move"], l["ok"], l["dup"]],
		"Verlorene Teile kommen nur mit Glück zurück: der Peilsender zeigt die Chance.   %s: Reiter" % l["tabs"])


func _draw_forge(camp: Campaign) -> void:
	var l: Dictionary = view.labels()
	var items: Dictionary = view.prog.items
	var ids: Array = items.keys()
	view.text(self, Vector2(12, TOP + 14), "Drei gleich seltene Teile werden zu einem besseren. Das zuerst gewählte bestimmt die Art.", 13, DIM, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24)
	if ids.is_empty():
		view.text(self, Vector2(0, TOP + 120), "Noch keine Spezialteile. Es gibt sie auf dem Schwarzmarkt,", 16, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		view.text(self, Vector2(0, TOP + 144), "für schwere Aufträge und mit dem Greifarm am Wrack.", 16, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	forge_cursor = clampi(forge_cursor, 0, maxi(0, ids.size() - 1))
	var rows := 7
	var first := clampi(forge_cursor - rows + 2, 0, maxi(0, ids.size() - rows))
	for k in mini(rows, ids.size() - first):
		var i := first + k
		var id: String = ids[i]
		var tier := int(items[id]["tier"])
		var tc := Market.TIER_COLORS[tier]
		var r := Rect2(12, TOP + 24 + k * 50.0, size.x - 24, 46)
		var chosen := picks.find(id)
		draw_rect(r, Color(tc, 0.3 if chosen >= 0 else 0.08))
		draw_rect(r, Color.WHITE if i == forge_cursor else Color(tc, 0.5), false, 2.5 if i == forge_cursor else 1.0)
		Art.icon(self, Rect2(r.position + Vector2(4, 3), Vector2(44, 40)), id, view.color)
		view.text(self, r.position + Vector2(56, 19), items[id]["name"], 15, tc)
		view.text(self, r.position + Vector2(56, 37), " · ".join(Market.trait_lines(items[id]).map(func(t: Array) -> String: return t[0])).replace(" Bergungschance", ""), 12, DIM, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 66)
		var note := "gewählt: %d." % (chosen + 1) if chosen >= 0 else ("verbaut" if id in view.prog.stack else Market.TIERS[tier])
		view.text(self, r.position + Vector2(0, 19), note, 13, GOLD if chosen >= 0 else tc, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		hits.append([r, func() -> void:
			forge_cursor = i
			toggle_pick(id)])
	if ids.size() > rows:
		view.text(self, Vector2(12, TOP + 24 + rows * 50.0 + 12), "%d von %d Teilen" % [forge_cursor + 1, ids.size()], 12, DIM)
	var problem := camp.forge_problem(view.player, picks)
	var button := Rect2(size.x * 0.5 - 220, size.y - 152, 440, 40)
	var col := DIM
	var caption := problem
	if problem == "":
		var next := int(items[picks[0]]["tier"]) + 1
		col = Market.TIER_COLORS[next]
		caption = "%s: %s (%s) schmieden" % [l["dup"], Parts.PARTS[items[picks[0]]["base"]]["name"], Market.TIERS[next]]
	draw_rect(button, Color(col, 0.2))
	draw_rect(button, col, false, 1.5)
	view.text(self, button.position + Vector2(0, 26), caption, 16, TEXT, HORIZONTAL_ALIGNMENT_CENTER, button.size.x)
	hits.append([button, forge])
	_help("%s: Teil   %s: wählen   %s: schmieden   %s: Reiter" % [l["move"], l["ok"], l["dup"], l["tabs"]], "Die drei Teile sind danach weg. In Bauplänen rückt das normale Teil nach.")
