extends Control
## Zwischen den Flügen: Werkstatt, Labor, Aufträge und Schwarzmarkt.

const Parts = preload("res://scripts/parts.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Market = preload("res://scripts/market.gd")
const Progress = preload("res://scripts/progress.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Art = preload("res://scripts/art.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Messages = preload("res://scripts/messages.gd")

const TABS: Array[String] = ["Werkstatt", "Labor", "Aufträge", "Schwarzmarkt", "Schmiede"]
const PANEL := Style.PANEL
const TEXT := Style.TEXT
const DIM := Style.DIM
const GOOD := Style.GOOD
const BAD := Style.BAD
const GOLD := Style.GOLD
const TOP := 144.0                  # hier beginnt der Inhalt des Reiters
const NAME_GAP := 6.0                # Abstand vom Auftragsnamen zu den Zeichen dahinter
const M := 12.0                     # Rand links und rechts
const HELP := 60.0                  # Höhe der Tastenhilfe unten
const STRIP := 50.0                 # Streifen darüber für Meldung, Haltebalken oder Hinweis, er verdeckt nie Inhalte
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
	# Ohne Eingabe steht das Bild fast still: dann wechseln sich die Hälften ab. Beim Drücken sofort.
	if Input.is_anything_pressed() or Engine.get_process_frames() % 2 == view.player:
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
			_say("Deine Woche ist schon vorbei", "warnung")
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
				_say("Einen Tag gewartet, jetzt ist %s" % Campaign.day_name(camp.clocks[p]) if not camp.is_waiting(p) else "Deine Woche ist vorbei", "haken")
				view.saved_state.emit()
		else:
			day_hold = -1.0
			Telemetry.note("day_tap", p, {})
			_say("%s halten, um einen Tag zu warten" % view.labels()["day"], "hinweis")
	if view.held("abort") and (not camp.is_waiting(p) or view.closing > 0.0):
		week_hold += delta
		if week_hold > 1.2:
			week_hold = 0.0
			Telemetry.note("skip_week", p, {"day": camp.clocks[p]})
			if camp.is_waiting(p):
				camp.tries[p] = 0           # verzichtet auf die Antwort im Duell
				return
			camp.skip_week(p)
			_say("Woche beendet. Bis Montag hast du %d Duellflüge, die nichts kosten." % camp.tries[p], "haken")
			view.saved_state.emit()
	else:
		week_hold = 0.0
	if view.pressed("start"):
		if tab != 0:
			set_tab(0)
		else:
			try_launch()


## Antwort auf eine Eingabe: ersetzt die vorige, damit sich nichts stapelt.
func _say(s: String, tone: String, secs := 5.0) -> void:
	view.toast(s, secs, Messages.ANTWORT, tone)


func try_launch() -> void:
	var camp: Campaign = view.camp
	var problem: String = view.prog.launch_problem()
	if problem != "":
		_say(problem, "kreuz")
		Telemetry.note("launch_problem", view.player, {"problem": problem})
	elif camp.launch_blocked(view.player):
		_say("Sturm: heute keine Starts", "kreuz")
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
		_say("%s zuerst im Labor erforschen" % Parts.part(id)["name"], "kreuz")
		return
	if stack.size() >= Progress.MAX_SLOTS and Parts.part(id)["kind"] != "capsule":
		_say("Die Rakete ist voll", "kreuz")
		return
	if prog.items.has(id) and id in stack:
		_say("Dieses Spezialteil gibt es nur einmal", "kreuz")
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
	var side := int(view.pressed("right")) - int(view.pressed("left"))
	if step != 0 or side != 0:
		lab_cursor = lab_move(lab_cursor, side, step)
	if view.pressed("ok"):
		buy(lab_cursor)


func buy(i: int) -> void:
	var r: Dictionary = Parts.RESEARCH[i]
	var camp: Campaign = view.camp
	if camp.buy(view.player, r):
		view.sound("buy")
		_say("%s erforscht!" % r["name"], "haken")
		view.saved_state.emit()
	elif camp.price(view.player, r).is_empty():
		_say("Schon voll ausgebaut", "hinweis")
	else:
		var cost := camp.price(view.player, r)
		_say("Nicht genug Wissen: Messgerät mitnehmen!" if view.prog.wissen < cost[1] else "Nicht genug Geld", "kreuz")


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
		# Beide sehen den Bildschirm: kein Wort vom freien Geld, das verriete ein Gebot. Dieselbe Meldung wie im Labor
		var bet_now: Dictionary = view.camp.bets[view.player]
		var full: bool = bet_now.get("id", "") == id and int(bet_now["stake"]) >= Campaign.bet_cap(view.camp.find(id))
		if full or Campaign.bet_cap(view.camp.find(id)) == 0:
			_say("Mehr geht nicht: höchstens die halbe Auftragssumme", "warnung")
		else:
			_say("Nicht genug Geld", "kreuz")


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
		_say(problem if problem != "" else "Gesehen! %s halten, um es zu lesen" % view.labels()["ok"], "kreuz" if problem != "" else "haken")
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
			_say(problem, "kreuz")
			return
		picks.append(id)
	view.sound("click")


func forge() -> void:
	var problem: String = view.camp.forge_problem(view.player, picks)
	if problem != "":
		_say(problem, "kreuz")
		return
	var item: Dictionary = view.camp.forge(view.player, picks)
	picks = []
	slot = 0
	forge_cursor = maxi(0, view.prog.items.size() - 1)
	view.sound("buy")
	_say("Geschmiedet: %s (%s)" % [item["name"], Market.TIERS[int(item["tier"])]], "haken", 7.0)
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

## Kurze Namen für Kacheln und Stapel. Der volle Name steht in der Beschreibung.
const SHORT := {
	"kapsel_l": "Kapsel L", "seitentank": "Seite", "wespe": "Wespe", "funke": "Funke", "merkur": "Merkur", "luna": "Luna", "titan": "Titan",
	"trenner": "Trenner", "booster": "Booster", "beine": "Beine", "schirm": "Schirm", "duesen": "Düsen", "hitzeschild": "Schild", "greifarm": "Arm", "messgeraet": "Messen",
}
## Marken der Reichweite: nötiges Δv in m/s
const REACH := [[1700.0, "Orbit", "für den Orbit"], [2000.0, "Station", "bis zur Station"], [2500.0, "Mond", "bis zum Mond"]]
## Forschung nach Gruppen, erst die linke, dann die rechte Spalte.
const LAB_GROUPS := [
	[["Rampe und Team", ["rampe", "crew", "sponsoren", "computer"]], ["Technik", ["schub", "leichtbau", "effizienz"]], ["Aufbau", ["trenner", "schirm", "duesen", "hitzeschild", "greifarm", "beine"]]],
	[["Tanks", ["tank_m", "seitentank", "tank_l", "tank_xl"]], ["Triebwerke und Booster", ["booster", "merkur", "wespe", "luna", "titan"]], ["Kopf und Nutzlast", ["sonde", "satellit", "fracht", "kapsel_l"]]],
]
const LAB_SIGNS := {"rampe": "rampe", "crew": "tour", "sponsoren": "geld", "computer": "computer", "schub": "schub", "leichtbau": "gewicht", "effizienz": "effizienz"}
const TONES := {"haken": Style.GOOD, "warnung": Style.GOLD, "kreuz": Style.BAD, "hinweis": Style.TEXT}


## Unterkante des Inhalts, darunter liegen Streifen und Tastenhilfe.
func _bottom() -> float:
	return size.y - HELP - STRIP - 16.0


func _draw() -> void:
	hits.clear()
	var camp: Campaign = view.camp
	var prog: Progress = view.prog
	draw_rect(Rect2(Vector2.ZERO, size), Style.BACK)
	draw_rect(Rect2(0, 0, size.x, 38), PANEL)
	draw_rect(Rect2(0, 37, size.x, 2), view.color)
	Widgets.player_sign(self, Vector2(22, 19), 7.0, view.player)
	Widgets.text(self, Vector2(38, 26), "Spieler %d" % (view.player + 1), Style.MEDIUM, view.color)
	var x := size.x - M - Widgets.value_width("%d Wissen" % prog.wissen, Style.MEDIUM)
	Widgets.value(self, x, 26, "wissen", "%d Wissen" % prog.wissen, Style.MEDIUM)
	x -= 24.0 + Widgets.value_width("%d €" % prog.money, Style.MEDIUM)
	Widgets.value(self, x, 26, "geld", "%d €" % prog.money, Style.MEDIUM)
	_draw_calendar(camp)
	var tw := (size.x - 2.0 * M + 4.0) / TABS.size()
	for i in TABS.size():
		var r := Rect2(M + i * tw, 110, tw - 4, 27)
		Widgets.button(self, hits, r, TABS[i], Style.SMALL, 19.0, Color(view.color, 0.3) if i == tab else PANEL, view.color if i == tab else Style.DIVIDER, set_tab.bind(i), TEXT if i == tab else DIM)
	match tab:
		0: _draw_build(prog)
		1: _draw_lab(camp)
		2: _draw_board(camp)
		3: _draw_market(camp)
		4: _draw_forge(camp)
	_draw_strip(camp)
	_draw_help()


func _draw_calendar(camp: Campaign) -> void:
	var p: int = view.player
	var first := (camp.week - 1) * 7
	var now := int(floorf(camp.clocks[p] + 0.0001)) - first
	var over: bool = camp.is_waiting(p)
	Widgets.text(self, Vector2(M, 60), "Woche %d" % camp.week, Style.SMALL, DIM)
	Widgets.text(self, Vector2(M, 81), "beendet" if over else Campaign.day_name(camp.clocks[p]), Style.MEDIUM)
	# Ereignistage sind breiter, damit ihre Wirkung ausgeschrieben Platz hat.
	var wide := range(7).filter(func(d: int) -> bool: return camp.events.has(first + d)).size()
	var x := 120.0
	var w := (size.x - x - M - 118.0 * wide) / (7 - wide)
	for d in 7:
		var ev: String = camp.events.get(first + d, "")
		var r := Rect2(x, 44, (w if ev == "" else 118.0) - 4.0, 44)
		x += r.size.x + 4.0
		var past := over or d < now
		var today := d == now and not over
		draw_rect(r, Style.EVENTS[ev].darkened(0.5 if past else 0.0) if ev != "" else (Style.BACK if past else PANEL))
		draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
		var tone := TEXT if today or (ev != "" and not past) else DIM
		Widgets.text(self, r.position + Vector2(6, 17), Campaign.DAYS[d], Style.SMALL, tone)
		if ev != "":
			Widgets.text(self, r.position + Vector2(12.0 + Widgets.text_width(Campaign.DAYS[d], Style.SMALL), 17), Campaign.EVENTS[ev]["name"], Style.SMALL, tone)
			Widgets.text(self, r.position + Vector2(6, 36), Campaign.EVENTS[ev]["short"], Style.SMALL, tone)
		if past:
			draw_line(r.position + Vector2(5, r.size.y - 5), r.end - Vector2(5, r.size.y - 5), Color(DIM, 0.45), 1.5)
		if today:
			draw_rect(r.grow(-1.0), view.color, false, 2.5)
		if d == int(floorf(camp.clocks[1 - p] + 0.0001)) - first:
			Widgets.player_sign(self, Vector2(r.end.x - 12.0, r.end.y - 12.0), 5.0, 1 - p)
	var line := "Jeder Start kostet einen Tag. Noch %d Start%s diese Woche." % [camp.starts_left(p), "" if camp.starts_left(p) == 1 else "s"]
	if over:
		line = "Deine Woche ist vorbei. Montag geht es weiter, sobald Spieler %d fertig ist." % (2 - p)
		if view.closing > 0.0:
			line = "Im Duell hinten! Noch %d s für einen Duellflug. %s halten: verzichten" % [ceili(view.closing), view.labels()["abort"]]
	elif camp.starts_today(p) > 1:
		line = "Heute 2 Starts möglich (Bodencrew). Noch %d Start%s diese Woche." % [camp.starts_left(p), "" if camp.starts_left(p) == 1 else "s"]
	elif camp.starts_left(p) == 1:
		line = "Letzter Start dieser Woche. Lange Flüge enden spätestens am Sonntag."
	Widgets.text(self, Vector2(M, 104), line, Style.SMALL)


## Ein fester Platz für alles Vorübergehende: Haltebalken vor Meldung vor Hinweis zum Reiter.
func _draw_strip(camp: Campaign) -> void:
	var r := Rect2(M, size.y - HELP - STRIP - 8.0, size.x - 2.0 * M, STRIP)
	var queue: Array = view.messages.ordered()
	for m in queue:
		m["visible"] = false
	if week_hold > 0.0 or day_hold > 0.1:
		var part := week_hold / 1.2 if week_hold > 0.0 else day_hold / DAY_HOLD
		draw_rect(r, PANEL)
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(part, 0.0, 1.0), r.size.y)), Style.SELECTED.lightened(0.15))
		draw_rect(r.grow(-1.0), Color.WHITE, false, 2.0)
		Widgets.text(self, r.position + Vector2(0, 32), "Woche beenden: weiter halten" if week_hold > 0.0 else "Einen Tag warten: weiter halten", Style.MEDIUM, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	elif not queue.is_empty():
		var m: Dictionary = queue[0]
		m["visible"] = true
		var fade := clampf(m["left"] * 2.0, 0.0, 1.0)
		var tone: String = m["tone"] if m["tone"] != "" else "hinweis"
		draw_rect(r, Color(Style.SELECTED, fade))
		draw_rect(r.grow(-0.5), Color(TONES[tone], fade), false, 1.0)
		draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(TONES[tone], fade))
		var c := r.position + Vector2(24, r.size.y * 0.5)
		if m["rank"] == Messages.RIVALE:
			Widgets.player_sign(self, c, 8.0, 1 - view.player)
		else:
			Symbols.draw(self, tone, c, 9.0, Color(TONES[tone], fade))
		var s := Messages.label(m)
		var width := r.size.x - 56.0
		if queue.size() > 1:
			width -= 36.0
			Widgets.text(self, r.position + Vector2(0, 30), "+%d" % (queue.size() - 1), Style.SMALL, Color(DIM, fade), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10.0)
		var h := Widgets.LINE + 2.0 if Widgets.para_lines(s, width) == 1 else 40.0
		Widgets.para(self, r.position + Vector2(44, (r.size.y - h) * 0.5), width, s, Color(TEXT, fade), HORIZONTAL_ALIGNMENT_LEFT, 2)
	else:
		var s := _hint(camp)
		if s != "":
			var h := 20.0 if Widgets.para_lines(s, r.size.x) == 1 else 40.0
			Widgets.para(self, r.position + Vector2(0, (r.size.y - h) * 0.5), r.size.x, s, DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)


func _hint(camp: Campaign) -> String:
	var prog: Progress = view.prog
	match tab:
		0:
			var out: Array = []
			if camp.is_waiting(view.player):
				var n: int = camp.tries[view.player]
				out.append("Duell: %s. Noch %d Duellfl%s ohne Kosten." % [Campaign.duel_text(camp.duel), n, "ug" if n == 1 else "üge"] if n > 0 else "Deine Woche ist vorbei. Üben ist kostenlos, bis dein Rivale fertig ist.")
			if prog.levels.get("montag", 0) > 0 and prog.stack.any(func(id: String) -> bool: return Parts.part(id).has("monday")):
				out.append("Heute ist Montag: dein Montagsmodell hat weniger Schub.")
			if out.is_empty() and not on_launch:
				return "Links steht der Stapel, dort lassen sich Teile verschieben. Unter allem kommt der Startknopf." if in_palette else "Rechts geht es zur Teileauswahl. Unter dem Stapel kommt der Startknopf."
			return " ".join(out)
		1: return "Flüge: %d   Rekordhöhe: %s   Satelliten: %d, im Netz: %d (+%d € je Woche)" % [prog.flights, view.dist(prog.best_alt), prog.sats, prog.sats_in_net(), prog.weekly_sat_income()]
		2: return _station_text()
		3: return "Verlorene Teile kommen nur mit Glück zurück: der Peilsender zeigt die Chance."
	return "Die drei Teile sind danach weg. In Bauplänen rückt das normale Teil nach."


## [Taste, Aktion] passend zu Reiter und Auswahl.
func help_entries() -> Array:
	var l: Dictionary = view.labels()
	var out: Array = []
	match tab:
		0:
			if on_launch:
				out = [[l["ok"], "Start"], [l["move"], "umbauen"]]
			elif in_palette:
				out = [[l["move"], "wählen"], [l["ok"], "anbauen"], [l["remove"], "entfernen"]]
			else:
				out = [[l["ok"], "ablegen" if grabbed else "verschieben"], [l["remove"], "entfernen"], [l["dup"], "doppeln"]]
			out.append([l["slot"], "Bauplan"])
		1: out = [[l["move"], "wählen"], [l["ok"], "erforschen"]]
		2: out = [[l["move"], "wählen, wetten"], [l["ok"], "im Flug anzeigen"]]
		3: out = [[l["move"], "Teil, Gebot"], [l["ok"], "halten: Gebot zeigen"], [l["dup"], "Spion"]]
		4: out = [[l["move"], "Teil"], [l["ok"], "wählen"], [l["dup"], "schmieden"]]
	out.append_array([[l["tabs"], "Reiter"], [l["day"], "halten: Tag warten"], [l["abort"], "halten: Woche beenden"], [l["menu"], "Menü"]])
	return out


func _draw_help() -> void:
	draw_line(Vector2(M, size.y - HELP - 2.0), Vector2(size.x - M, size.y - HELP - 2.0), Style.DIVIDER, 1.0)
	var entries := help_entries()
	Widgets.keys(self, Vector2(M, size.y - HELP + 5.0), entries, Widgets.keys_layout(entries, size.x - 2.0 * M), 1.0, Controls.on_pad(view.player))


static func short_name(id: String) -> String:
	var base := Parts.base_of(id)
	return SHORT.get(base, Parts.PARTS[base]["name"])


## Eigenschaften in einer Zeile. Passt sie nicht in lines Zeilen, werden die langen Erklärungen gekürzt, der Schwarzmarkt zeigt sie immer ganz.
static func trait_text(item: Dictionary, width: float, lines: int, lead := "") -> String:
	var s: String = lead + " · ".join(Market.trait_lines(item).map(func(t: Array) -> String: return t[0])).replace(" Bergungschance", "")
	if Widgets.para_lines(s, width) > lines:
		s = s.replace("Zweites Leben: übersteht einen Absturz auf der Erde", "Zweites Leben auf der Erde").replace("Spion: zeigt einmal je Woche ein Gebot des Rivalen", "Spion: ein Gebot je Woche").replace("Glücksbringer: Auftragsgeld", "Auftragsgeld").replace("Belohnung: ", "").replace("Nachbrenner 10 s: Schub", "Nachbrenner")
	return s


# --- Werkstatt zeichnen ------------------------------------------------------------------

func _draw_build(prog: Progress) -> void:
	var stack: Array = prog.stack
	slot = clampi(slot, 0, stack.size() - 1)
	var bottom := _bottom()
	var stats := Parts.stage_stats(stack, prog.levels)
	_draw_pad(Rect2(M, TOP, 248, bottom - TOP - 54.0), prog, stats[0]["mass"])
	_draw_launch(Rect2(M, bottom - 48.0, 248, 48), prog)

	# Teileauswahl: je Zeile eine Gruppe, alle Teile auf einen Blick
	var rows := palette_rows()
	var px := 272.0
	var tile := (size.x - M - px + 4.0) / 6.0
	var pitch := 270.0 / rows.size()
	var described: String = stack[slot] if not in_palette and not on_launch else ""
	for ry in rows.size():
		var ids: Array = rows[ry][1]
		var offset := maxi(0, col - 5) if ry == row and in_palette else 0
		for cx in mini(6, ids.size() - offset):
			var id: String = ids[cx + offset]
			var r := Rect2(px + cx * tile, TOP + ry * pitch, tile - 4, pitch - 4)
			var chosen := in_palette and not on_launch and ry == row and cx + offset == col
			if chosen:
				described = id
			_draw_tile(r, id, chosen, prog)
			hits.append([r, func() -> void: row = ry; col = cx + offset; in_palette = true; add_part(id)])
		if ids.size() > offset + 6:
			Widgets.text(self, Vector2(size.x - M + 1.0, TOP + ry * pitch + pitch * 0.5), "›", Style.SMALL)
	_draw_part_info(Rect2(px, TOP + 270.0, size.x - M - px, 88), described, prog)
	_draw_reach(Rect2(px, bottom - 78.0, size.x - M - px, 78), stats, prog.launch_problem() == "")


func _draw_tile(r: Rect2, id: String, chosen: bool, prog: Progress) -> void:
	var have := prog.has_part(id)
	var tier: int = Parts.part(id).get("tier", 0)
	var used: bool = tier > 0 and id in prog.stack
	Widgets.card(self, r, chosen, PANEL if have else Style.BACK, Market.TIER_COLORS[tier] if tier > 0 else Style.DIVIDER)
	Art.tile(self, Rect2(r.position + Vector2(5, 4), Vector2(r.size.x - 10.0, r.size.y - 24.0)), id, view.color)
	if not have or used:
		draw_rect(r.grow(-2.0), Color(Style.BACK, 0.68))
	Widgets.text(self, Vector2(r.position.x, r.end.y - 5.0), short_name(id), Style.SMALL, TEXT if have and not used else DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if not have:
		Symbols.draw(self, "schloss", r.position + Vector2(r.size.x - 11.0, 12), 7.0)
	elif used:
		Symbols.draw(self, "haken", r.position + Vector2(r.size.x - 11.0, 11), 6.0, GOOD)


## Startrampe mit der Rakete, davor der Stapel. Die Rampe ist zugleich die Waage.
func _draw_pad(r: Rect2, prog: Progress, mass: float) -> void:
	var stack: Array = prog.stack
	var segs := Parts.build_segments(stack, prog.levels)
	var over := mass > prog.pad_limit() + 0.0001
	var storm: bool = view.camp.launch_blocked(view.player)
	var ground := r.end.y - 44.0
	var high := Style.SKY.darkened(0.62)
	var low := Style.SKY.darkened(0.3)
	if storm:
		high = Style.SCRAP_DARK.darkened(0.6)
		low = Style.SCRAP_DARK
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, ground), Vector2(r.position.x, ground)]), PackedColorArray([high, high, low, low]))
	var left := Rect2(r.position + Vector2(0, 28), Vector2(114, ground - r.position.y - 28.0))
	var base := Vector2(left.get_center().x + 6.0, ground)
	# Turm wie im Flug
	for k in 2:
		draw_rect(Rect2(left.position.x + 4.0 + 12.0 * k, left.position.y + 12.0, 3, left.size.y - 12.0), Color("b04a3a"))
	for k in int(left.size.y / 24.0):
		draw_line(Vector2(left.position.x + 5.0, ground - k * 24.0), Vector2(left.position.x + 18.0, ground - (k + 1) * 24.0), Color("8f3a2d"), 1.5)
	var tall := Parts.total_height(segs)
	var s := minf(minf((left.size.y - 10.0) / maxf(tall, 1.0), 88.0 / (2.0 * Art.half_width(segs))), 56.0)
	var c := Vector2(base.x + 4.0, ground - tall * s * 0.5)
	Art.outline(self, c, 0.0, s, segs, 0.0, Style.BACK)
	Art.rocket(self, c, 0.0, s, segs, 0.0, 0.0, view.color)
	if storm:
		for k in 26:
			var h := absi(hash(k * 97 + 5))
			var at := left.position + Vector2(h % 110, (h >> 8) % int(left.size.y - 20.0))
			draw_line(at, at + Vector2(-4, 14), Color(TEXT, 0.35), 1.5)

	# Waage
	var tone := BAD if over else TEXT
	draw_rect(Rect2(r.position.x, ground, r.size.x, 44), Color("8a8f99").darkened(0.62) if not over else Style.EVENTS["sturm"])
	draw_rect(Rect2(r.position.x, ground, r.size.x, 4), Color("8a8f99") if not over else BAD)
	Widgets.value(self, r.position.x + 8.0, ground + 24.0, "gewicht", "%.2f / %d t" % [mass, int(prog.pad_limit())], Style.MEDIUM, TEXT, tone)
	if over:
		Symbols.draw(self, "warnung", Vector2(r.end.x - 84.0, ground + 18.0), 8.0, BAD)
		Widgets.text(self, Vector2(r.end.x - 72.0, ground + 23.0), "zu schwer", Style.SMALL)
	Widgets.bar(self, Rect2(r.position.x + 8.0, ground + 32.0, r.size.x - 16.0, 6), mass / prog.pad_limit(), tone)

	# Baupläne
	draw_rect(Rect2(r.position, Vector2(r.size.x, 28)), Style.FIELD)
	Widgets.text(self, r.position + Vector2(0, 20), "Bauplan %d/%d" % [prog.slot + 1, Progress.BLUEPRINTS], Style.SMALL, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	for side in 2:
		var x := r.position.x + (16.0 if side == 0 else r.size.x - 16.0)
		var d := -5.0 if side == 0 else 5.0
		draw_colored_polygon(PackedVector2Array([Vector2(x + d, r.position.y + 14), Vector2(x - d, r.position.y + 7), Vector2(x - d, r.position.y + 21)]), TEXT)
		hits.append([Rect2(r.position + Vector2(side * r.size.x * 0.5, 0), Vector2(r.size.x * 0.5, 28)), func() -> void:
			prog.slot = posmod(prog.slot + (1 if side == 1 else -1), Progress.BLUEPRINTS)])

	# Stapel
	var list := Rect2(left.end.x + 2.0, r.position.y + 28.0, r.end.x - left.end.x - 2.0, ground - r.position.y - 28.0)
	draw_rect(list, Style.FIELD)
	var pitch := minf(24.0, (list.size.y - 4.0) / stack.size())
	var spans := Art.spans(stack)
	for i in stack.size():
		var p := Parts.part(stack[i])
		var rr := Rect2(list.position.x + 2.0, list.position.y + 2.0 + i * pitch, list.size.x - 4.0, pitch - 1.0)
		var tier: int = p.get("tier", 0)
		var selected := i == slot and not on_launch
		if selected:
			draw_rect(rr, Color(view.color, 0.6 if grabbed else 0.25))
			draw_rect(rr.grow(-0.5), Color.WHITE if not in_palette else view.color, false, 2.0 if grabbed else 1.0)
			# Klammer an der Rakete zeigt, welches Teil gemeint ist
			var x := c.x + Art.half_width(segs) * s + 5.0
			var a: float = c.y - tall * s * 0.5 + spans[i][0] * s
			var b: float = c.y - tall * s * 0.5 + spans[i][1] * s
			b = maxf(b, a + 8.0)
			draw_polyline(PackedVector2Array([Vector2(x - 4, a), Vector2(x, a), Vector2(x, b), Vector2(x - 4, b)]), Color.WHITE, 2.0)
			draw_line(Vector2(x, (a + b) * 0.5), Vector2(rr.position.x, rr.get_center().y), Color(1, 1, 1, 0.7), 1.0)
		if p["kind"] == "decoupler":
			draw_line(rr.position, rr.position + Vector2(rr.size.x, 0), GOLD, 2.0)
		var y := rr.get_center().y + 5.0
		Art.tile(self, Rect2(rr.position + Vector2(2, 1), Vector2(18, rr.size.y - 2.0)), stack[i], view.color)
		Widgets.text(self, Vector2(rr.position.x + 23.0, y), short_name(stack[i]), Style.SMALL, Market.TIER_COLORS[tier] if tier > 0 else TEXT)
		Widgets.text(self, Vector2(rr.position.x, y), "%.2f t" % (p["mass"] + p.get("fuel", 0.0)), Style.SMALL, TEXT if selected else DIM, HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 4.0)
		hits.append([rr, func() -> void: slot = i; in_palette = false, remove_part.bind(i)])


func _draw_launch(r: Rect2, prog: Progress) -> void:
	var l: Dictionary = view.labels()
	var waiting: bool = view.camp.is_waiting(view.player)
	var problem := prog.launch_problem()
	if problem == "" and view.camp.launch_blocked(view.player):
		problem = "Sturm: heute keine Starts"
	var tone := BAD if problem != "" else (GOLD if waiting else GOOD)
	draw_rect(r, Color(tone, 0.25))
	draw_rect(r.grow(-1.0), Color.WHITE if on_launch else tone, false, 3.0 if on_launch else 1.5)
	if problem != "":
		Symbols.draw(self, "kreuz", r.position + Vector2(20, r.size.y * 0.5), 8.0, BAD)
		var h := 20.0 * mini(2, Widgets.para_lines(problem, r.size.x - 48.0))
		Widgets.para(self, r.position + Vector2(38, (r.size.y - h) * 0.5), r.size.x - 48.0, problem, TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
	else:
		var word := ("DUELLFLUG" if view.camp.tries[view.player] > 0 else "SIMULATOR") if waiting else "STARTEN"
		var label: String = l["ok"] if on_launch else l["start"]
		var w := Widgets.text_width(word, Style.LARGE)
		var kw := Widgets.key_width(label) + 10.0 if label != "" else 0.0
		var x := r.position.x + (r.size.x - w - kw) * 0.5
		if label != "":
			Widgets.key(self, Vector2(x, r.position.y + 13.0), label, 1.0, Controls.on_pad(view.player))
		elif not on_launch:
			# Ohne eigene Taste: ganz nach unten gehen
			Widgets.text(self, r.position + Vector2(0, 41), "ganz nach unten", Style.SMALL, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		Widgets.text(self, Vector2(x + kw, r.position.y + (33.0 if label != "" else 24.0)), word, Style.LARGE)
	hits.append([r, try_launch])


func _draw_part_info(r: Rect2, id: String, prog: Progress) -> void:
	if id == "":
		return
	var p := Parts.part(id)
	var tier: int = p.get("tier", 0)
	var info: String = Parts.INFO.get(Parts.base_of(id), "")
	# Erste Zeile: Name und Werte, darunter was das Teil kann
	var numbers: Array = [["gewicht", "%.2f t" % (p["mass"] + p.get("fuel", 0.0))]]
	if p.has("thrust"):
		numbers.append(["schub", "%d kN" % int(p["thrust"])])
		numbers.append(["effizienz", "%d m/s" % int(p["ve"])])
	if p.has("fuel"):
		numbers.append(["treibstoff", "%.2f t" % p["fuel"]])
	var title: String = p["name"].replace(" (Vakuum)", "")
	var y := r.position.y + 15.0
	Widgets.text(self, Vector2(r.position.x, y), title, Style.SMALL, Market.TIER_COLORS[tier] if tier > 0 else TEXT)
	if tier > 0:
		Widgets.text(self, Vector2(r.position.x, y), Market.TIERS[tier], Style.SMALL, Market.TIER_COLORS[tier], HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
	elif not prog.has_part(id):
		Widgets.value(self, r.end.x - Widgets.value_width("im Labor"), y, "schloss", "im Labor", Style.SMALL, DIM)
	var x := r.position.x
	for n in numbers:
		x += Widgets.value(self, x, y + 18.0, n[0], n[1], Style.SMALL, DIM, DIM) + 14.0
	if tier > 0:
		var traits := trait_text({"traits": p["traits"]}, r.size.x, 3)
		info = traits if Widgets.para_lines(traits + " · " + info, r.size.x) > 3 else traits + " · " + info
	Widgets.para(self, r.position + Vector2(0, 37), r.size.x, info, TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3)


## Δv als Reichweite: Marken aus den bekannten Richtwerten, jede Stufe ein Abschnitt.
func _draw_reach(r: Rect2, stats: Array, ready: bool) -> void:
	var total := 0.0
	for st in stats:
		total += st["dv"]
	var words := "Noch %d m/s bis zum Orbit" % ceili(REACH[0][0] - total)
	for m in REACH:
		if total >= m[0]:
			words = "Reicht " + m[2] if ready else "Würde reichen: " + m[1]
	Widgets.value(self, r.position.x, r.position.y + 14.0, "dv", "Δv %d m/s" % int(total), Style.MEDIUM)
	Widgets.text(self, Vector2(r.position.x, r.position.y + 14.0), words, Style.SMALL, TEXT if ready else DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
	var full := 3000.0
	var b := Rect2(r.position.x, r.position.y + 22.0, r.size.x, 10)
	draw_rect(b, Color(1, 1, 1, 0.16))
	var x := b.position.x
	for i in stats.size():
		var w: float = minf(b.size.x * stats[i]["dv"] / full, b.end.x - x)
		draw_rect(Rect2(x, b.position.y, maxf(w - 1.0, 0.0), b.size.y), TEXT.darkened(0.12 * (i % 2)))
		x += w
	for m in REACH:
		var mx: float = b.position.x + b.size.x * m[0] / full
		var got: bool = total >= m[0]
		draw_line(Vector2(mx, b.position.y - 3.0), Vector2(mx, b.end.y + 3.0), Style.BACK, 4.0)
		draw_line(Vector2(mx, b.position.y - 3.0), Vector2(mx, b.end.y + 3.0), GOOD if got else DIM, 2.0)
		var tw := Widgets.text_width(m[1], Style.SMALL)
		var tx: float = {"Orbit": mx - tw, "Station": mx - tw * 0.5 + 6.0, "Mond": mx - 4.0}[m[1]]
		Widgets.text(self, Vector2(minf(tx, r.end.x - tw), b.end.y + 16.0), m[1], Style.SMALL, TEXT if got else DIM)
	x = r.position.x
	Widgets.text(self, Vector2(x, r.end.y - 4.0), "Stufen", Style.SMALL, DIM)
	x += 54.0
	for i in mini(3, stats.size()):
		var weak: bool = stats[i]["twr"] < (1.05 if i == 0 else 0.4)
		# Je weniger Stufen, desto mehr steht ausgeschrieben da.
		var s := ("%d: %d m/s" if stats.size() < 3 else "%d: %d") % [i + 1, int(stats[i]["dv"])] + (", Schub/Gewicht" if stats.size() == 1 else "")
		Widgets.text(self, Vector2(x, r.end.y - 4.0), s, Style.SMALL, DIM)
		x += Widgets.text_width(s, Style.SMALL) + 6.0
		x += 12.0 + Widgets.value(self, x, r.end.y - 4.0, "warnung" if weak else "schub", "%.1f" % stats[i]["twr"], Style.SMALL, BAD if weak else DIM, BAD if weak else DIM)


# --- Labor zeichnen ----------------------------------------------------------------------

func _research_index(id: String) -> int:
	for i in Parts.RESEARCH.size():
		if Parts.RESEARCH[i]["id"] == id:
			return i
	return -1


## Einzige Quelle für Bild, Mausflächen und Bewegung im Labor. Je Spalte: Überschriften und Zeilen aus [Forschung, Fläche].
## Erledigtes steht als kleine Bilder neben der Überschrift.
func lab_layout() -> Array:
	var out: Array = []
	var width := (size.x - 2.0 * M - 8.0) / 2.0
	for side in 2:
		var x := M + side * (width + 8.0)
		var open := {}
		var count := 0
		for g in LAB_GROUPS[side]:
			open[g[0]] = g[1].map(_research_index).filter(func(i: int) -> bool: return not view.camp.price(view.player, Parts.RESEARCH[i]).is_empty())
			count += open[g[0]].size()
		var pitch := minf(32.0, (_bottom() - 98.0 - TOP - 26.0 * LAB_GROUPS[side].size()) / maxf(count, 1.0))
		var y := TOP
		var heads: Array = []
		var lines: Array = []
		for g in LAB_GROUPS[side]:
			var done: Array = g[1].map(_research_index).filter(func(i: int) -> bool: return not i in open[g[0]])
			heads.append([g[0], Vector2(x, y), done.size() == g[1].size()])
			var chips: Array = []
			for k in done.size():
				chips.append([done[k], Rect2(x + width - (done.size() - k) * 24.0 + 1.0, y, 23, 22)])
			if not chips.is_empty():
				lines.append(chips)
			y += 24.0
			for i in open[g[0]]:
				lines.append([[i, Rect2(x, y, width, pitch - 2.0)]])
				y += pitch
			y += 2.0
		out.append({"heads": heads, "lines": lines})
	return out


## Hoch und runter durch die Spalten, links und rechts zum Nachbarn auf gleicher Höhe.
func lab_move(from: int, dx: int, dy: int) -> int:
	var columns := lab_layout()
	for side in 2:
		var lines: Array = columns[side]["lines"]
		for n in lines.size():
			for k in lines[n].size():
				if lines[n][k][0] != from:
					continue
				if dy != 0:
					var all: Array = columns[0]["lines"] + columns[1]["lines"]
					var at: int = posmod(n + (columns[0]["lines"].size() if side == 1 else 0) + dy, all.size())
					return all[at][mini(k, all[at].size() - 1)][0]
				if k + dx >= 0 and k + dx < lines[n].size():
					return lines[n][k + dx][0]
				var y: float = lines[n][k][1].get_center().y
				var best: Array = []
				for line in columns[1 - side]["lines"]:
					if best.is_empty() or absf(line[0][1].get_center().y - y) < absf(best[0][1].get_center().y - y):
						best = line
				return best[0 if dx > 0 else -1][0] if not best.is_empty() else from
	return from


func _research_sign(id: String, r: Rect2, bright: bool) -> void:
	if LAB_SIGNS.has(id):
		Symbols.draw(self, LAB_SIGNS[id], r.get_center(), minf(r.size.x, r.size.y) * 0.4, TEXT if bright else DIM)
	else:
		Art.tile(self, r, id, view.color)
		if not bright:
			draw_rect(r, Color(PANEL, 0.5))


## Zeigt das Labor diesen Preis als bezahlbar? Zählt das ganze Geld, das oben steht: Beide sehen den Bildschirm,
## das freie Geld würde ein geheimes Gebot verraten. Ob der Kauf klappt, entscheidet erst Campaign.can_buy().
func _in_reach(price: Array) -> bool:
	return view.prog.money >= price[0] and view.prog.wissen >= price[1]


func _draw_lab(camp: Campaign) -> void:
	var p: int = view.player
	var pick := func(i: int) -> void:
		if lab_cursor == i:
			buy(i)
		lab_cursor = i
	for column in lab_layout():
		for h in column["heads"]:
			Widgets.text(self, h[1] + Vector2(2, 17), h[0], Style.SMALL, DIM)
		for line in column["lines"]:
			for e in line:
				var i: int = e[0]
				var r: Dictionary = Parts.RESEARCH[i]
				var rect: Rect2 = e[1]
				var price := camp.price(p, r)
				var chosen := i == lab_cursor
				hits.append([rect, pick.bind(i)])
				if price.is_empty():
					Widgets.card(self, rect, chosen, Style.BACK)
					_research_sign(r["id"], rect.grow(-3.0), false)
					Symbols.draw(self, "haken", rect.end - Vector2(6, 6), 4.0, GOOD)
					continue
				var can := _in_reach(price)
				Widgets.card(self, rect, chosen, Style.SELECTED if can else PANEL, Style.DIM if can else Style.DIVIDER)
				var y := rect.get_center().y + 5.0
				_research_sign(r["id"], Rect2(rect.position + Vector2(4, 2), Vector2(22, rect.size.y - 4.0)), can)
				var label: String = r["name"].replace("Triebwerk ", "").replace("-Paar", "")
				var x := rect.position.x + 32.0
				Widgets.text(self, Vector2(x, y), label, Style.SMALL, TEXT if can else DIM)
				x += Widgets.text_width(label, Style.SMALL) + 8.0
				if r["costs"].size() > 1:
					x += Widgets.pips(self, Vector2(x, y - 10.0), view.prog.level(r["id"]), r["costs"].size(), TEXT if can else DIM) + 5.0
				var left := Widgets.cost(self, rect.end.x - 6.0, y, price, Style.SMALL, TEXT if can else DIM, can)
				if camp.progs[1 - p].level(r["id"]) > view.prog.level(r["id"]):
					Widgets.player_sign(self, Vector2(x + 5.0, y - 5.0), 4.5, 1 - p)
					if left - x > 58.0:
						Widgets.text(self, Vector2(x + 14.0, y), "-25 %", Style.SMALL, TEXT if can else DIM)

	if Parts.RESEARCH.all(func(e: Dictionary) -> bool: return camp.price(p, e).is_empty()):
		Widgets.text(self, Vector2(0, TOP + 190), "Alles erforscht", Style.LARGE, TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)

	# Beschreibung direkt unter der Auswahl
	var r: Dictionary = Parts.RESEARCH[lab_cursor]
	var lv: int = view.prog.level(r["id"])
	var price := camp.price(p, r)
	var box := Rect2(M, _bottom() - 90.0, size.x - 2.0 * M, 90)
	Widgets.card(self, box)
	_research_sign(r["id"], Rect2(box.position + Vector2(10, 12), Vector2(64, 66)), true)
	var at := box.position + Vector2(86, 24)
	Widgets.text(self, at, r["name"], Style.MEDIUM)
	if r["costs"].size() > 1:
		at.x += Widgets.text_width(r["name"], Style.MEDIUM) + 14.0
		at.x += Widgets.pips(self, at - Vector2(0, 11), lv, r["costs"].size()) + 4.0
		Widgets.text(self, at, "%d/%d" % [lv, r["costs"].size()], Style.SMALL, DIM)
	if price.is_empty():
		Widgets.value(self, box.end.x - 12.0 - Widgets.value_width("erledigt"), box.position.y + 23.0, "haken", "erledigt", Style.SMALL, TEXT, GOOD)
	else:
		Widgets.cost(self, box.end.x - 12.0, box.position.y + 24.0, price, Style.MEDIUM, TEXT if _in_reach(price) else DIM, _in_reach(price))
	var h := Widgets.para(self, box.position + Vector2(86, 32), box.size.x - 98.0, r["desc"], TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
	if camp.progs[1 - p].level(r["id"]) > lv and not price.is_empty():
		Widgets.text(self, box.position + Vector2(86, 47.0 + h), "Rivale hat es: 25 % günstiger", Style.SMALL, DIM)


# --- Aufträge zeichnen -------------------------------------------------------------------

## Zustand eines eigenen Auftrags: [Symbol, Text, Farbe]
func _contract_state(c: Dictionary) -> Array:
	var camp: Campaign = view.camp
	var p: int = view.player
	if camp.bets[p].get("id", "") == c["id"]:
		return ["wette", "Wette %d €" % int(camp.bets[p]["stake"]), GOLD]
	if c["id"] == "moon":
		if c["owner"] < 0:
			var open := camp.moon_steps(p).size()
			return ["", "Wettrennen", DIM] if open == 0 else ["schloss", "Etappen %d/%d" % [c["req"].size() - open, c["req"].size()], DIM]
		return ["haken", "vorläufig deiner", GOOD] if c["owner"] == p else ["warnung", "schlag %s!" % Campaign.date_text(c["time"]), BAD]
	if c["expires"] > 0:
		return ["", "deiner bis Sonntag", DIM]
	if camp.is_first(c, p):
		return ["bonus", "Bonus +50 %" if c["done"][1 - p] == 0 else "Bonus bis Sonntag", GOLD]
	return ["", "Meilenstein", DIM]


var names := {}                     # für den Test: zuletzt gezeichneter Auftragsname -> [Prozent, Breite, Platz bis zum ersten Zeichen, Fläche]


func _draw_contract(r: Rect2, c: Dictionary, i: int) -> void:
	var camp: Campaign = view.camp
	var p: int = view.player
	var moon: bool = c["id"] == "moon"
	var chosen := i == board_cursor
	Widgets.card(self, r, chosen, Style.SELECTED if chosen else PANEL, GOLD if moon else Style.DIVIDER)
	hits.append([r, func() -> void:
		if board_cursor == i:
			toggle_pin(c["id"])
		board_cursor = i, func() -> void:
		board_cursor = i
		bet(c["id"], 1)])
	var two := r.size.y >= 40.0
	var y := r.position.y + (18.0 if two else r.size.y * 0.5 + 5.0)
	Symbols.draw(self, c["type"], Vector2(r.position.x + (15.0 if two else 11.0), r.get_center().y), 10.0 if two else minf(8.0, r.size.y * 0.5), GOLD if moon else TEXT)
	var state := _contract_state(c)
	var x := r.position.x + (30.0 if two else 25.0)
	var right := r.end.x - (8.0 if two else 5.0)
	if moon:
		Widgets.text(self, Vector2(r.position.x, y), "Sieg", Style.SMALL, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0)
		right -= Widgets.text_width("Sieg", Style.SMALL)
	else:
		right = Widgets.cost(self, right, y, camp.reward(c, p, camp.clocks[p]))
	var tier := int(c["item"]["tier"]) if c.has("item") and (c["expires"] > 0 or camp.is_first(c, p)) else 0
	# Zeichen vor dem Lohn: angeheftet, Zustand, Spezialteil
	var signs: Array = []
	if tier > 0 and not two:
		signs.append(["teil", Market.TIER_COLORS[tier]])
	if state[0] != "" and not two:
		signs.append([state[0], state[2]])
	if c["id"] in view.prog.pins:
		signs.append(["nadel", GOLD])
	for s in signs:
		right -= 13.0
		_draw_sign(Vector2(right + 5.0, y - 5.0), s[0], s[1])
	# Der Name steht immer ganz da, nur die längsten werden etwas schmaler
	var free := right - x - NAME_GAP
	names[c["name"]] = Widgets.slim(self, Vector2(x, y), c["name"], Style.SMALL, GOLD if moon else TEXT, free) + [free, r]
	if two:
		var below := r.position.y + r.size.y - 7.0
		if state[0] != "":
			_draw_sign(Vector2(x + 6.0, below - 5.0), state[0], state[2])
			x += 18.0
		Widgets.text(self, Vector2(x, below), state[1], Style.SMALL, state[2])
		if tier > 0:
			Widgets.text(self, Vector2(r.position.x, below), "+ " + Market.TIERS[tier], Style.SMALL, Market.TIER_COLORS[tier], HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0)
	elif moon:
		Widgets.text(self, Vector2(x + 124.0, y), Widgets.fit(state[1], Style.SMALL, right - x - 130.0), Style.SMALL, state[2])


## Auch die Raute für ein Spezialteil, deren Farbe die Seltenheit zeigt.
func _draw_sign(c: Vector2, kind: String, tone: Color) -> void:
	if kind == "teil":
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(6, 0), c + Vector2(0, 7), c + Vector2(-6, 0)]), tone)
	else:
		Symbols.draw(self, kind, c, 6.0, tone)


func _draw_board(camp: Campaign) -> void:
	var p: int = view.player
	var list := board()
	board_cursor = clampi(board_cursor, 0, maxi(0, list.size() - 1))
	_draw_duel(camp)
	var own := list.filter(func(c: Dictionary) -> bool: return c["expires"] > 0).size()
	var stones := list.size() - own - 1
	var rival := camp.weekly(1 - p)
	var width := (size.x - 2.0 * M - 8.0) / 2.0
	var top := TOP + 66.0
	var weekly_rows := maxi(1, maxi(own, rival.size()))
	var rows := ceili(stones / 2.0)
	var details := 150.0
	var beside := stones % 2 == 1        # neben der letzten Zeile ist noch Platz für die Mondlandung
	var pitch := clampf((_bottom() - details - 6.0 - top - 44.0) / (weekly_rows + rows + int(not beside)), 17.0, 46.0)
	var high := pitch - (3.0 if pitch >= 19.0 else 2.0)        # bei vier Wochenaufträgen und zwölf Meilensteinen wird es eng

	# Eigene Wochenaufträge links, die des Rivalen rechts
	Widgets.text(self, Vector2(M + 2, top + 15), "Deine Woche", Style.SMALL, DIM)
	if own == 0:
		Widgets.text(self, Vector2(M + 2, top + 38), "Alle Wochenaufträge erledigt" if not camp.weekly(p).is_empty() else "Keine Wochenaufträge", Style.SMALL, DIM)
	var rx := M + width + 8.0
	Widgets.player_sign(self, Vector2(rx + 7, top + 10), 5.0, 1 - p)
	Widgets.text(self, Vector2(rx + 18, top + 15), "Spieler %d fliegt diese Woche" % (2 - p), Style.SMALL, DIM)
	var y := top + 22.0
	if rival.is_empty():
		Widgets.text(self, Vector2(rx + 2, top + 38), "keine Wochenaufträge", Style.SMALL, DIM)
	for k in rival.size():
		var r := Rect2(rx, y + k * minf(pitch, 28.0), width, minf(pitch, 28.0) - 3.0)
		draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
		Symbols.draw(self, rival[k]["type"], Vector2(r.position.x + 16.0, r.get_center().y), 7.0, DIM)
		Widgets.text(self, Vector2(r.position.x + 34.0, r.get_center().y + 5.0), rival[k]["name"], Style.SMALL, DIM)
		if rival[k]["done"][1 - p] > 0:
			Widgets.value(self, r.end.x - 8.0 - Widgets.value_width("erfüllt"), r.get_center().y + 5.0, "haken", "erfüllt", Style.SMALL, DIM, GOOD)
	for i in own:
		_draw_contract(Rect2(M, y + i * pitch, width, high), list[i], i)
	y += weekly_rows * pitch

	# Meilensteine spaltenweise, damit hoch und runter der Reihe nach läuft
	Widgets.text(self, Vector2(M + 2, y + 16), "Meilensteine, für beide offen", Style.SMALL, DIM)
	y += 22.0
	for k in stones:
		_draw_contract(Rect2(M + (width + 8.0) * (k / rows), y + (k % rows) * pitch, width, high), list[own + k], own + k)
	if not list.is_empty():
		var moon := Rect2(M, y + rows * pitch, size.x - 2.0 * M, high)
		if beside:
			moon = Rect2(M + width + 8.0, y + (rows - 1) * pitch, width, high)
		_draw_contract(moon, list[-1], list.size() - 1)
		_draw_details(Rect2(M, _bottom() - details, size.x - 2.0 * M, details), list[board_cursor])


func _draw_details(box: Rect2, c: Dictionary) -> void:
	var camp: Campaign = view.camp
	var p: int = view.player
	Widgets.card(self, box)
	var x := box.position.x + 12.0
	var width := box.size.x - 24.0
	var state := _contract_state(c)
	Widgets.text(self, box.position + Vector2(12, 19), c["name"], Style.SMALL)
	Widgets.text(self, Vector2(x, box.position.y + 19), state[1], Style.SMALL, state[2], HORIZONTAL_ALIGNMENT_RIGHT, width)
	var y := box.position.y + 24.0
	y += Widgets.para(self, Vector2(x, y), width, Campaign.describe(c), TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
	if c.has("item") and (c["expires"] > 0 or camp.is_first(c, p)):
		var item: Dictionary = c["item"]
		var tier := int(item["tier"])
		y += Widgets.para(self, Vector2(x, y), width, trait_text(item, width, 2, "Belohnung: %s (%s): " % [item["name"], Market.TIERS[tier]]), Market.TIER_COLORS[tier], HORIZONTAL_ALIGNMENT_LEFT, 2)
	var rule := "Für beide offen. Vor dem Rivalen oder in derselben Woche: +50 % Geld" + (" und das Teil." if c.has("item") else ".")
	if c["id"] == "moon":
		var open := camp.moon_steps(p)
		rule = "Das Rennen um den Sieg: hier zählt, wer zuerst landet." if open.is_empty() else "Vorher nötig: %s." % " und ".join(open)
	elif c["expires"] > 0:
		rule = "Nur für dich." + (" Dein Preis: %d %%." % c["price"] if c["price"] != 100 else "") + " Bleibt er liegen, wählst du nächste Woche als Zweiter."
	y += Widgets.para(self, Vector2(x, y), width, rule, DIM, HORIZONTAL_ALIGNMENT_LEFT, 1)
	if Campaign.bet_cap(c) > 0:
		var stake := int(camp.bets[p].get("stake", 0)) if camp.bets[p].get("id", "") == c["id"] else 0
		var line := "Wette auf den nächsten Flug: links/rechts, höchstens %d €, Gewinn %d %%" % [Campaign.bet_cap(c), roundi((Campaign.bet_odds(c) - 1.0) * 100.0)]
		if stake > 0:
			line = "Wette auf den nächsten Flug: %d € Einsatz, %d € Gewinn (links/rechts ändern)" % [stake, int(stake * (Campaign.bet_odds(c) - 1.0))]
		Symbols.draw(self, "wette", Vector2(x + 6.0, y + 11.0), 6.0, GOLD if stake > 0 else DIM)
		Widgets.para(self, Vector2(x + 18.0, y), width - 18.0, line, TEXT if stake > 0 else DIM, HORIZONTAL_ALIGNMENT_LEFT, 1)


func _station_text() -> String:
	var n := mini(view.prog.supplies, Parts.MODULES.size())
	if n == Parts.MODULES.size():
		return "Deine Station ist voll ausgebaut."
	var m: Dictionary = Parts.MODULES[n]
	return "Deine Station: %d/%d Module. Nächste Fracht bringt: %s (%s)" % [n, Parts.MODULES.size(), m["name"], m["desc"]]


func _draw_duel(camp: Campaign) -> void:
	var d: Dictionary = camp.duel
	var r := Rect2(M, TOP, size.x - 2.0 * M, 62)
	draw_rect(r, Style.DUEL_BACK)
	draw_rect(r.grow(-0.5), Style.DUEL_EDGE, false, 1.0)
	Symbols.draw(self, d["kind"], r.position + Vector2(24, 31), 12.0, Style.DUEL)
	Widgets.text(self, r.position + Vector2(48, 18), "Duell der Woche: " + Campaign.DUELS[d["kind"]]["name"], Style.SMALL, Style.DUEL)
	Widgets.cost(self, r.end.x - 8.0, r.position.y + 18.0, [d["money"], d["wissen"]])
	Widgets.text(self, r.position + Vector2(48, 36), Campaign.duel_text(d), Style.SMALL)
	for i in 2:
		var at := r.position + Vector2(54 + i * 260, 49)
		Widgets.player_sign(self, at, 5.0, i)
		Widgets.text(self, at + Vector2(12, 5), "Spieler %d: %s" % [i + 1, Campaign.duel_score(d, d["scores"][i])], Style.SMALL)


# --- Schwarzmarkt und Schmiede zeichnen --------------------------------------------------

func _draw_market(camp: Campaign) -> void:
	var p: int = view.player
	var reveal: bool = view.held("ok")
	Widgets.text(self, Vector2(M, TOP + 14), "Geheime Gebote: am Sonntag bekommt der Höchste das Teil, der andere behält sein Geld.", Style.SMALL, DIM)
	market_cursor = clampi(market_cursor, 0, maxi(0, camp.offers.size() - 1))
	for i in 3:
		var r := Rect2(M, TOP + 22 + i * 124.0, size.x - 2.0 * M, 118)
		if i >= camp.offers.size():
			draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
			Widgets.text(self, r.position + Vector2(0, 64), "Diese Woche kein weiteres Angebot", Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			continue
		var o: Dictionary = camp.offers[i]
		var item: Dictionary = o["item"]
		var tier := int(item["tier"])
		var tc := Market.TIER_COLORS[tier]
		Widgets.card(self, r, i == market_cursor, PANEL.lerp(tc, 0.12), Color(tc, 0.7))
		var ir := Rect2(r.position + Vector2(8, 8), Vector2(92, 102))
		draw_rect(ir, Style.BACK)
		Market.register(item)
		Art.tile(self, ir.grow(-8), item["uid"], view.color)
		Widgets.text(self, r.position + Vector2(110, 21), item["name"], Style.MEDIUM, tc)
		Widgets.text(self, r.position + Vector2(0, 21), Market.TIERS[tier], Style.SMALL, tc, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		var lines := Market.trait_lines(item)
		for k in lines.size():
			_draw_trait(r.position + Vector2(110, 40 + k * 17), lines[k])
		if item.has("story"):
			Widgets.text(self, r.position + Vector2(110, 108), item["story"], Style.SMALL, DIM)
		Widgets.text(self, r.position + Vector2(0, 62), "ab %d €" % o["min"], Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		var hidden := "Gebot: ●●●"
		if reveal and i == market_cursor:
			hidden = "Gebot: %d €" % o["bids"][p] if o["bids"][p] > 0 else "kein Gebot"
			if camp.spied[p].has(str(i)):
				var seen := int(camp.spied[p][str(i)])
				Widgets.text(self, r.position + Vector2(0, 82), "Rivale bot: %d €" % seen if seen > 0 else "Rivale: kein Gebot", Style.SMALL, Style.DUEL, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		Widgets.text(self, r.position + Vector2(0, 106), hidden, Style.MEDIUM, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		hits.append([r, func() -> void: market_cursor = i])
	var top: Dictionary = camp.upcoming(camp.week + 1)[-1]
	var top_tier := int(top["item"]["tier"])
	var y := TOP + 22 + 3 * 124.0 + 26.0
	var lead := "Nächste Woche dabei: "
	Widgets.text(self, Vector2(M, y), lead, Style.SMALL, DIM)
	Widgets.text(self, Vector2(M + Widgets.text_width(lead, Style.SMALL), y), "%s (%s), ab %d €" % [top["item"]["name"], Market.TIERS[top_tier], top["min"]], Style.SMALL, Market.TIER_COLORS[top_tier])


## Eigenschaft mit Plus oder Minus davor, pos ist die Grundlinie.
func _draw_trait(pos: Vector2, line: Array) -> void:
	var tone := GOOD if line[1] else BAD
	draw_line(pos + Vector2(0, -5), pos + Vector2(8, -5), tone, 2.0)
	if line[1]:
		draw_line(pos + Vector2(4, -9), pos + Vector2(4, -1), tone, 2.0)
	Widgets.text(self, pos + Vector2(14, 0), line[0], Style.SMALL, TEXT)


const FORGE_ROW := 64.0


func _draw_forge(camp: Campaign) -> void:
	var items: Dictionary = view.prog.items
	var ids: Array = items.keys()
	Widgets.text(self, Vector2(M, TOP + 14), "Drei gleich seltene Teile werden zu einem besseren. Das zuerst gewählte bestimmt die Art.", Style.SMALL, DIM)
	forge_cursor = clampi(forge_cursor, 0, maxi(0, ids.size() - 1))
	var rows := 5
	if ids.is_empty():
		_draw_forge_empty()
	var first := clampi(forge_cursor - rows + 2, 0, maxi(0, ids.size() - rows))
	var scroll := 10.0 if ids.size() > rows else 0.0
	for k in mini(rows, ids.size() - first):
		var i := first + k
		var id: String = ids[i]
		var tier := int(items[id]["tier"])
		var tc := Market.TIER_COLORS[tier]
		var r := Rect2(M, TOP + 22 + k * FORGE_ROW, size.x - 2.0 * M - scroll, FORGE_ROW - 4.0)
		var chosen := picks.find(id)
		Widgets.card(self, r, i == forge_cursor, PANEL.lerp(tc, 0.3 if chosen >= 0 else 0.1), Color(tc, 0.7))
		Art.tile(self, Rect2(r.position + Vector2(6, 5), Vector2(50, 50)), id, view.color)
		Widgets.text(self, r.position + Vector2(66, 17), items[id]["name"], Style.SMALL, tc)
		Widgets.para(self, r.position + Vector2(66, 18), r.size.x - 74.0, trait_text(items[id], r.size.x - 74.0, 2), TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
		var note := Market.TIERS[tier]
		if chosen >= 0:
			note = "gewählt: %d.   %s" % [chosen + 1, note]
		elif id in view.prog.stack:
			note = "verbaut   " + note
		Widgets.text(self, r.position + Vector2(0, 18), note, Style.SMALL, TEXT if chosen >= 0 else tc, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		hits.append([r, func() -> void:
			forge_cursor = i
			toggle_pick(id)])
	if scroll > 0.0:
		var track := Rect2(size.x - M - 4.0, TOP + 22, 4, rows * FORGE_ROW - 4.0)
		draw_rect(track, PANEL)
		draw_rect(Rect2(track.position + Vector2(0, track.size.y * first / ids.size()), Vector2(4, track.size.y * rows / ids.size())), DIM)

	# Drei Plätze und das Ergebnis, soweit die Regeln es festlegen
	var box := Rect2(M, _bottom() - 100.0, size.x - 2.0 * M, 100)
	Widgets.card(self, box)
	var problem := camp.forge_problem(view.player, picks)
	for k in 3:
		var r := Rect2(box.position + Vector2(10 + k * 58.0, 10), Vector2(52, 52))
		var filled: bool = k < picks.size() and items.has(picks[k])
		Widgets.card(self, r, false, Style.BACK, Market.TIER_COLORS[int(items[picks[k]]["tier"])] if filled else Style.DIVIDER)
		if filled:
			Art.tile(self, r.grow(-6), picks[k], view.color)
		else:
			Widgets.text(self, r.position + Vector2(0, 32), "%d" % (k + 1), Style.MEDIUM, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if not ids.is_empty():
		Widgets.text(self, Vector2(box.position.x + 10.0, box.end.y - 14.0), "%d von %d Teilen" % [forge_cursor + 1, ids.size()], Style.SMALL, DIM)
	var ax := box.position.x + 188.0
	draw_line(Vector2(ax, box.position.y + 36), Vector2(ax + 16, box.position.y + 36), DIM, 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(ax + 24, box.position.y + 36), Vector2(ax + 14, box.position.y + 30), Vector2(ax + 14, box.position.y + 42)]), DIM)
	var bx := ax + 34.0
	var width := box.end.x - bx - 10.0
	var button := Rect2(bx, box.end.y - 48.0, width, 38)
	if problem == "":
		var next := int(items[picks[0]]["tier"]) + 1
		var tone := Market.TIER_COLORS[next]
		Widgets.text(self, Vector2(bx, box.position.y + 24), "%s (%s)" % [Parts.PARTS[items[picks[0]]["base"]]["name"], Market.TIERS[next]], Style.MEDIUM, tone)
		Widgets.text(self, Vector2(bx, box.position.y + 43), "Die Eigenschaften sind Glückssache.", Style.SMALL, DIM)
		Widgets.button(self, hits, button, "", Style.MEDIUM, 25.0, Color(tone, 0.25), tone, forge)
		var label: String = view.labels()["dup"]
		var kw := Widgets.key_width(label) + 8.0
		var x := bx + (width - kw - Widgets.text_width("Schmieden", Style.MEDIUM)) * 0.5
		Widgets.key(self, Vector2(x, button.position.y + 8.0), label, 1.0, Controls.on_pad(view.player))
		Widgets.text(self, Vector2(x + kw, button.position.y + 25.0), "Schmieden", Style.MEDIUM)
	else:
		Widgets.text(self, Vector2(bx, box.position.y + 32), "noch %d Teile" % (3 - picks.size()) if picks.size() < 2 else "noch 1 Teil", Style.SMALL, DIM)
		Widgets.button(self, hits, button, problem, Style.SMALL, 24.0, Style.BACK, Style.DIVIDER, forge, DIM)


## Leere Schmiede: woher die Teile kommen.
func _draw_forge_empty() -> void:
	Widgets.text(self, Vector2(0, TOP + 80), "Noch keine Spezialteile", Style.LARGE, TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var ways := [["geld", "Schwarzmarkt", "Biete auf ein Angebot der Woche."], ["bonus", "Schwere Aufträge", "Die Raute am Auftrag zeigt ein Spezialteil."], ["salvage", "Greifarm am Wrack", "Einmal je Woche liegt dort ein Fundstück."]]
	for k in 3:
		var r := Rect2(M + k * 208.0, TOP + 116, 200, 124)
		Widgets.card(self, r)
		Symbols.draw(self, ways[k][0], r.position + Vector2(100, 28), 14.0)
		Widgets.text(self, r.position + Vector2(0, 66), ways[k][1], Style.SMALL, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		Widgets.para(self, r.position + Vector2(10, 76), r.size.x - 20.0, ways[k][2], DIM, HORIZONTAL_ALIGNMENT_CENTER, 2)
