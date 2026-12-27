extends Control
## Zwischen den Flügen: Reiterleiste, Kalender, Meldungen und Tastenhilfe. Jeder Reiter steht in einer Datei unter scripts/tabs/.

const Parts = preload("res://scripts/parts.gd")
const Campaign = preload("res://scripts/campaign.gd")
const Progress = preload("res://scripts/progress.gd")
const Controls = preload("res://scripts/controls.gd")
const Telemetry = preload("res://scripts/telemetry.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Goods = preload("res://scripts/goods.gd")
const Messages = preload("res://scripts/messages.gd")
const Tab = preload("res://scripts/tabs/tab.gd")
const Tabs = preload("res://scripts/tabs/index.gd")
const Yard = preload("res://scripts/yard.gd")
const Roster = preload("res://scripts/roster.gd")
const Countdown = preload("res://scripts/countdown.gd")

const PANEL := Style.PANEL
const TEXT := Style.TEXT
const DIM := Style.DIM
const GOLD := Style.GOLD
const TOP := Tab.TOP
const M := Tab.M
const HELP := Tab.HELP
const STRIP := Tab.STRIP
const DETAILS := preload("res://scripts/tabs/board.gd").DETAILS
const TONES := {"haken": Style.GOOD, "warnung": Style.GOLD, "kreuz": Style.BAD, "hinweis": Style.TEXT}

static var TABS: Array[String] = Tabs.names()

var view                            # player_view.gd (ohne Typ wegen gegenseitigem Laden)
var tabs := Tabs.fresh(self)        # Schlüssel -> Reiter
var tab := 0                        # der vorderste, als Platz in der Leiste
var tab_time := 0.0
var week_hold := 0.0
var hits: Array = []                # Mausflächen: [Rect2, Callable links, Callable rechts]

# Kurze Wege in die Reiter, für Tests und Ansichten, die einen Zeiger setzen. Neue Reiter brauchen das nicht: tabs["name"]
var in_palette: bool:
	get: return tabs["build"].in_palette
	set(v): tabs["build"].in_palette = v
var on_launch: bool:
	get: return tabs["build"].on_launch
	set(v): tabs["build"].on_launch = v
var row: int:
	get: return tabs["build"].row
	set(v): tabs["build"].row = v
var col: int:
	get: return tabs["build"].col
	set(v): tabs["build"].col = v
var slot: int:
	get: return tabs["build"].slot
	set(v): tabs["build"].slot = v
var grabbed: bool:
	get: return tabs["build"].grabbed
	set(v): tabs["build"].grabbed = v
var lab_cursor: int:
	get: return tabs["lab"].cursor
	set(v): tabs["lab"].cursor = v
var board_cursor: int:
	get: return tabs["board"].cursor
	set(v): tabs["board"].cursor = v
var market_cursor: int:
	get: return tabs["market"].cursor
	set(v): tabs["market"].cursor = v
var forge_cursor: int:
	get: return tabs["forge"].cursor
	set(v): tabs["forge"].cursor = v
var picks: Array:
	get: return tabs["forge"].picks
	set(v): tabs["forge"].picks = v
var yard: Yard:
	get: return tabs["sites"].yard
	set(v): tabs["sites"].yard = v
var roster: Roster:
	get: return tabs["crew"].roster
	set(v): tabs["crew"].roster = v
var names: Dictionary:
	get: return tabs["board"].names


## Der Reiter, der gerade zu sehen ist.
func front() -> Tab:
	return tabs.values()[tab]


func reset() -> void:
	tab = 0
	for t in tabs.values():
		t.reset()


func _process(delta: float) -> void:
	if not visible:
		return
	tab_time += delta
	view.prog.levels["montag"] = int(view.camp.is_monday())
	if view.active:
		var card: bool = view.school != null and view.school.card()     # die Karte liegt über allem und nimmt die Tasten
		if not card:
			_common(delta)
		if visible and not card:
			front().step()
	# Ohne Eingabe steht das Bild fast still: dann wechseln sich die Hälften ab. Beim Drücken sofort.
	if Input.is_anything_pressed() or Engine.get_process_frames() % 2 == view.player:
		queue_redraw()


func set_tab(t: int) -> void:
	Telemetry.note("tab", view.player, {"tab": TABS[tab], "secs": snappedf(tab_time, 0.1)})
	front().leave()
	tab = posmod(t, TABS.size())
	tab_time = 0.0
	view.sound("click")


func _common(delta: float) -> void:
	var camp: Campaign = view.camp
	var p: int = view.player
	var dir := int(view.pressed("tab_next")) - int(view.pressed("tab_prev"))
	if dir != 0:
		set_tab(tab + dir)
	if view.school == null and view.held("abort") and camp.used[p] < Campaign.STARTS and not camp.last_begun():
		week_hold += delta
		if week_hold > 1.2:
			week_hold = -INF                # erst wieder nach dem Loslassen
			camp.set_ready(p, not camp.ready[p])
			Telemetry.note("ready", p, {"on": camp.ready[p], "day": camp.day()})
			view.sound("click")
			_say("Du bist für diese Woche fertig. Nochmal halten nimmt es zurück." if camp.ready[p] else "Du fliegst doch noch weiter", "haken")
			camp.news.append([1 - p, "Spieler %d %s" % [p + 1, "ist für diese Woche fertig" if camp.ready[p] else "fliegt doch noch weiter"]])
			view.saved_state.emit()
	elif not view.held("abort"):
		week_hold = 0.0
	if view.pressed("start"):
		if tab != 0:
			set_tab(0)
		else:
			try_launch()


## Antwort auf eine Eingabe: ersetzt die vorige, damit sich nichts stapelt.
func _say(s: String, tone: String, secs := 5.0) -> void:
	view.toast(s, secs if view.school == null else 2.5, Messages.ANTWORT, tone)     # in der Schule soll die Ansage schnell wieder da sein


func try_launch() -> void:
	var problem: String = view.camp.launch_problem(view.player) if not view.may_fly_ship() else ""     # die Rakete bleibt dann stehen
	if problem == "" and not view.may_launch():
		problem = "Erst die Aufgabe oben, dann darfst du starten"
	if problem != "":
		_say(problem, "kreuz")
		Telemetry.note("launch_problem", view.player, {"problem": problem})
	else:
		Telemetry.note("tab", view.player, {"tab": TABS[tab], "secs": snappedf(tab_time, 0.1)})
		tab_time = 0.0
		view.launch()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed or not view.active:
		return
	if view.school != null and view.school.card():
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
	_draw_goods(camp, x - 16.0)
	if view.school == null or view.school.card():
		_draw_calendar(camp)
	else:
		view.school.draw_bar(self, Rect2(M, 42, size.x - 2.0 * M, 64))
	var tw := (size.x - 2.0 * M + 4.0) / TABS.size()
	var sites_at := tabs.keys().find("sites")
	for i in TABS.size():
		var r := Rect2(M + i * tw, 110, tw - 4, 27)
		Widgets.button(self, hits, r, "Bauplätze" if i == sites_at and tabs["sites"].open().size() > 1 else TABS[i], Style.SMALL, 19.0, Color(view.color, 0.3) if i == tab else PANEL, view.color if i == tab else Style.DIVIDER, set_tab.bind(i), TEXT if i == tab else DIM)
		mark("tab_" + tabs.keys()[i], r)
	front().draw(TOP, _bottom())
	_draw_strip(camp)
	_draw_help()
	if view.school != null and view.school.card():
		view.school.draw_card(self, Rect2(0, 108, size.x, size.y - 108.0))


## Rahmt ein, worum es in der Flugschule gerade geht. Die Reiter rufen das für ihre Teile auf.
func mark(what: String, r: Rect2) -> void:
	if view.school != null and view.school.marks(what):
		view.school.draw_mark(self, r)


## Die drei Waren zu Hause, sobald es eine Mondbasis gibt. Mit Geld und Wissen sind das alle Vorräte. right = hier beginnt das Geld.
func _draw_goods(camp: Campaign, right: float) -> void:
	if not Goods.trade(camp):
		return
	for g in ["schmuck", "bauteile", "treibstoff"]:
		var n: int = camp.team.goods[g]
		right -= Widgets.value_width(str(n), Style.SMALL)
		Widgets.value(self, right, 25, g, str(n), Style.SMALL, TEXT if n > 0 else DIM, TEXT if n > 0 else DIM)
		right -= 10.0


func _draw_calendar(camp: Campaign) -> void:
	var p: int = view.player
	var first := (camp.week - 1) * 7
	var now := camp.day() - first
	var all := camp.used[0] + camp.used[1] >= 2 * Campaign.STARTS
	Widgets.text(self, Vector2(M, 60), "Woche %d/%d" % [camp.week, Campaign.WEEKS], Style.SMALL, GOLD if camp.weeks_left() < 2 else DIM)
	Widgets.text(self, Vector2(M, 81), Campaign.day_name(camp.day()), Style.MEDIUM)
	# Ereignistage sind breiter, damit ihre Wirkung ausgeschrieben Platz hat.
	var wide := range(7).filter(func(d: int) -> bool: return camp.events.has(first + d)).size()
	var x := 120.0
	var w := (size.x - x - M - 118.0 * wide) / (7 - wide)
	for d in 7:
		var ev: String = camp.events.get(first + d, "")
		var r := Rect2(x, 44, (w if ev == "" else 118.0) - 4.0, 44)
		x += r.size.x + 4.0
		var past := d < now or all
		var today := d == now and not all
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
			draw_rect(r.grow(-1.0), GOLD, false, 2.5)
	# Starts beider Spieler: gefüllt = noch übrig
	var at := M
	for i in 2:
		Widgets.player_sign(self, Vector2(at + 6.0, 99), 5.0, i)
		for k in Campaign.STARTS:
			var box := Rect2(at + 16.0 + k * 11.0, 94, 8, 10)
			if k < camp.starts_left(i):
				draw_rect(box, Style.PLAYERS[i])
			else:
				draw_rect(box.grow(-0.5), DIM, false, 1.0)
		at += 62.0
	at += 4.0
	var starts := _starts_line(camp, p)
	var room := size.x - M - at
	var left := countdown_line(camp, room - (Widgets.text_width(starts, Style.SMALL) + 20.0 if starts != "" else 0.0))
	if left != "":
		var w2 := Widgets.text_width(left, Style.SMALL)
		var tone := GOLD if Countdown.near(camp) else TEXT
		Widgets.text(self, Vector2(size.x - M - w2, 104), left, Style.SMALL, tone)
		_draw_star(Vector2(size.x - M - w2 - 10.0, 99), 6.0, tone)
		room -= w2 + 20.0
	if starts != "":
		Widgets.text(self, Vector2(at, 104), Widgets.fit(starts, Style.SMALL, room), Style.SMALL)


## Der ausführlichste Countdown, der mit seinem Stern in die Breite passt. Leer, solange es kein Sternenschiff gibt.
func countdown_line(camp: Campaign, width: float) -> String:
	var all := Countdown.lines(camp, Countdown.state(camp))
	for s in all:
		if Widgets.text_width(s, Style.SMALL) <= width - 18.0:
			return s
	return all[-1] if not all.is_empty() else ""


## Vierzackiger Stern vor dem Countdown.
func _draw_star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 8:
		pts.append(c + Vector2.from_angle(TAU * k / 8.0 - PI / 2.0) * (r if k % 2 == 0 else r * 0.35))
	draw_colored_polygon(pts, col)


func _starts_line(camp: Campaign, p: int) -> String:
	var n := camp.starts_left(p)
	var ship := Countdown.running(camp)     # dann teilt sich der Satz die Zeile mit dem Countdown
	if n > 0 and ship:
		return "" if Countdown.near(camp) else "Jeder Start kostet einen Tag."
	if n > 0:
		var s := "Du hast noch %d Start%s, jeder kostet einen Tag." % [n, "" if n == 1 else "s"]
		return s + (" Letzte Woche!" if camp.weeks_left() == 0 else "")
	if camp.last_ready():
		return "Euer Sternenschiff ist startklar!"
	if camp.ready[p] and camp.used[p] < Campaign.STARTS:
		return ("Fertig. %s halten: weiterfliegen" if ship else "Du bist fertig. %s halten: doch noch fliegen") % view.labels()["abort"]
	if camp.keeps_last() and camp.used[p] < Campaign.STARTS:
		return "Der letzte Start ist fürs Schiff."
	return "Keine Starts mehr, üben geht noch." if ship else "Deine Starts sind verbraucht, bis Montag kannst du üben."


## Ein fester Platz für alles Vorübergehende: Haltebalken vor Meldung vor Hinweis zum Reiter.
func _draw_strip(camp: Campaign) -> void:
	var r := Rect2(M, size.y - HELP - STRIP - 8.0, size.x - 2.0 * M, STRIP)
	var queue: Array = view.messages.ordered()
	if view.school != null:         # Reste vom Flug sollen die Ansage nicht verdecken
		queue = queue.filter(func(m: Dictionary) -> bool: return m["rank"] == Messages.ANTWORT)
	for m in queue:
		m["visible"] = false
	if week_hold > 0.0:
		draw_rect(r, PANEL)
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(week_hold / 1.2, 0.0, 1.0), r.size.y)), Style.SELECTED.lightened(0.15))
		draw_rect(r.grow(-1.0), Color.WHITE, false, 2.0)
		Widgets.text(self, r.position + Vector2(0, 32), "Doch noch fliegen: weiter halten" if camp.ready[view.player] else "Für diese Woche fertig: weiter halten", Style.MEDIUM, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	elif not queue.is_empty():
		var m: Dictionary = queue[0]
		m["visible"] = true
		var fade := clampf(m["left"] * 2.0, 0.0, 1.0)
		var tone: String = m["tone"] if m["tone"] != "" else "hinweis"
		draw_rect(r, Color(Style.SELECTED, fade))
		draw_rect(r.grow(-0.5), Color(TONES[tone], fade), false, 1.0)
		draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(TONES[tone], fade))
		var c := r.position + Vector2(24, r.size.y * 0.5)
		if m["rank"] == Messages.PARTNER:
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
	elif view.school != null:
		view.school.draw_keys(self, r)
	elif view.may_fly_ship():
		draw_rect(r, Color(GOLD, 0.12))
		draw_rect(r.grow(-0.5), GOLD, false, 1.0)
		var s := "Jetzt startet ihr euer Sternenschiff. Drückt in der Werkstatt den Startknopf: Wer drückt, lenkt, die andere Person darf helfen."
		Widgets.para(self, r.position + Vector2(12, 4), r.size.x - 24.0, s, TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
	else:
		var s := front().hint()
		# Ab Woche 9 steht darunter, was am Sternenschiff fehlt, wenn der Hinweis eine Zeile frei lässt
		var open := Countdown.missing(camp, Countdown.state(camp))
		if open != "" and (s == "" or Widgets.para_lines(s, r.size.x) == 1):
			Widgets.text(self, r.position + Vector2(0, 20), s, Style.SMALL, DIM)
			Widgets.text(self, r.position + Vector2(0, 40 if s != "" else 30), Widgets.fit(open, Style.SMALL, r.size.x), Style.SMALL, TEXT)
		elif s != "":
			var h := 20.0 if Widgets.para_lines(s, r.size.x) == 1 else 40.0
			Widgets.para(self, r.position + Vector2(0, (r.size.y - h) * 0.5), r.size.x, s, DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)


## [Taste, Aktion] passend zu Reiter und Auswahl.
func help_entries() -> Array:
	var l: Dictionary = view.labels()
	var out: Array = front().help(l)
	out.append([l["tabs"], "Reiter"])
	if view.school == null or view.school.card():
		out.append([l["abort"], "halten: fertig für diese Woche"])
	out.append([l["menu"], "Menü"])
	return out


func _draw_help() -> void:
	draw_line(Vector2(M, size.y - HELP - 2.0), Vector2(size.x - M, size.y - HELP - 2.0), Style.DIVIDER, 1.0)
	var entries := help_entries()
	Widgets.keys(self, Vector2(M, size.y - HELP + 5.0), entries, Widgets.keys_layout(entries, size.x - 2.0 * M), 1.0, Controls.on_pad(view.player))


func palette_rows() -> Array:
	return tabs["build"].palette_rows()


func board() -> Array:
	return tabs["board"].board()


func lab_layout() -> Array:
	return tabs["lab"].lab_layout()


func lab_move(from: int, dx: int, dy: int) -> int:
	return tabs["lab"].lab_move(from, dx, dy)


static func short_name(id: String) -> String:
	return Tab.short_name(id)


static func trait_text(item: Dictionary, width: float, lines: int, lead := "") -> String:
	return Tab.trait_text(item, width, lines, lead)
