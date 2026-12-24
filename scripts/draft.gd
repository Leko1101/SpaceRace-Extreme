extends Control
## Auftragsvergabe am Montag: reihum wählen, dann geheime Ausschreibung, dann das Ergebnis.

const Campaign = preload("res://scripts/campaign.gd")
const Controls = preload("res://scripts/controls.gd")
const Market = preload("res://scripts/market.gd")
const Parts = preload("res://scripts/parts.gd")
const Art = preload("res://scripts/art.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Style = preload("res://scripts/style.gd")
const Widgets = preload("res://scripts/widgets.gd")

const TEXT := Style.TEXT
const DIM := Style.DIM
const GOLD := Style.GOLD
const GOOD := Style.GOOD
const BAD := Style.BAD
const PANEL := Style.PANEL
const SIDE := 206.0                 # Breite der Spalte je Spieler bei der Wahl
const TOP := 168.0

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var cursors: Array[int] = [0, 0]
var age := 0.0
var missing := {}                   # Auftrag -> je Spieler, was ihm fehlt
var hits: Array = []


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func open() -> void:
	visible = true
	age = 0.0
	cursors = [0, 0]
	missing = {}
	for c in main.camp.weekly():
		missing[c["id"]] = range(2).map(func(p: int) -> String: return Campaign.Advisor.missing(main.camp.progs[p], c))
	queue_redraw()


func step(delta: float) -> void:
	age += delta
	queue_redraw()
	if age < 0.25:
		return
	var camp: Campaign = main.camp
	match camp.draft["stage"]:
		"wahl":
			var p := camp.picker()
			var n: int = camp.weekly().size() + 1
			_move(p, n)
			if Controls.pressed(p, "ok"):
				choose(cursors[p])
		"gebote":
			for p in 2:
				if camp.draft["ready"][p]:
					continue
				var rest := camp.weekly(-1)
				_move(p, rest.size() + 1)
				var dir := int(Controls.pressed(p, "right")) - int(Controls.pressed(p, "left"))
				if cursors[p] < rest.size():
					if dir != 0:
						camp.change_price(p, rest[cursors[p]]["id"], dir)
						main.sfx.play("click")
				elif Controls.pressed(p, "ok"):
					finish_bids(p)
		"ergebnis":
			if age > 1.0 and (Controls.pressed(0, "ok") or Controls.pressed(1, "ok")):
				close()


func _move(p: int, n: int) -> void:
	var dy := int(Controls.pressed(p, "down")) - int(Controls.pressed(p, "up"))
	if dy != 0:
		cursors[p] = posmod(cursors[p] + dy, n)
		main.sfx.play("click")


## Der Spieler, der dran ist, nimmt Zeile i. Die letzte Zeile heißt passen.
func choose(i: int) -> void:
	var camp: Campaign = main.camp
	var list := camp.weekly()
	if camp.pick(camp.picker(), list[i]["id"] if i < list.size() else ""):
		main.sfx.play("buy")
		_next()
	else:
		main.sfx.play("click")


func finish_bids(p: int) -> void:
	var camp: Campaign = main.camp
	camp.draft["ready"][p] = true
	main.sfx.play("click")
	if camp.draft["ready"][0] and camp.draft["ready"][1]:
		camp.resolve_tender()
		main.sfx.play("buy")
		_next()


func _next() -> void:
	age = 0.0
	cursors = [0, 0]
	main.save_game()


func close() -> void:
	main.camp.draft["stage"] = "fertig"
	visible = false
	main.save_game()
	main.leave_draft()


func _gui_input(event: InputEvent) -> void:
	if not visible or age < 0.25 or not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	for h in hits:
		if h[0].has_point(event.position):
			h[1].call()
			accept_event()
			return


# --- Zeichnen ----------------------------------------------------------------------------

func _text(pos: Vector2, s: String, px := 15, col := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	Widgets.text(self, pos, s, px, col, align, w)


func _draw() -> void:
	hits.clear()
	var camp: Campaign = main.camp
	draw_rect(Rect2(Vector2.ZERO, size), Style.BACK_MENU)
	_text(Vector2(0, 38), "Woche %d: Aufträge vergeben" % camp.week, 28, TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_draw_week(camp)
	match camp.draft["stage"]:
		"wahl": _draw_pick(camp)
		"gebote": _draw_tender(camp)
		"ergebnis": _draw_result(camp)


## Die Woche mit ihren Ereignissen.
func _draw_week(camp: Campaign) -> void:
	var w := minf(1240.0, size.x - 40.0) / 7.0
	var x := (size.x - w * 7.0) * 0.5
	for d in 7:
		var r := Rect2(x + d * w, 52, w - 4, 44)
		var ev: String = camp.events.get((camp.week - 1) * 7 + d, "")
		draw_rect(r, PANEL if ev == "" else Style.EVENTS[ev])
		draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
		_text(r.position + Vector2(8, 17), Campaign.DAY_NAMES[d], Style.SMALL, DIM if ev == "" else TEXT)
		if ev != "":
			_text(r.position + Vector2(8, 36), "%s: %s" % [Campaign.EVENTS[ev]["name"], Campaign.EVENTS[ev]["short"]], Style.SMALL, GOLD)


## Teil für diesen Auftrag als [Wort davor, Teil], leer wenn jede Rakete reicht. Sanft landen geht auch ohne Fallschirm.
static func part_for(c: Dictionary) -> Array:
	if c["type"] in ["measure", "space"]:
		return ["braucht", "messgeraet"]
	var id: String = Campaign.Advisor.need(c)[3]
	if id == "":
		return []
	return ["hilft:" if id == "schirm" else "braucht", id]


## Kopf einer Auftragskarte: Symbol der Art, Name, Spezialteil und Lohn. Gibt den linken Rand des Textes zurück.
func _head(r: Rect2, c: Dictionary, tone: Color, px: int) -> float:
	var x := r.position.x + 58.0
	Symbols.draw(self, c["type"], Vector2(r.position.x + 30.0, r.get_center().y), 14.0, tone)
	var y := r.position.y + 25.0
	var left := Widgets.cost(self, r.end.x - 14.0, y, [c["money"], c["wissen"]], px, tone, tone == TEXT)
	_text(Vector2(x, y), c["name"], px, tone)
	if c.has("item"):
		var tier := int(c["item"]["tier"])
		var at := x + Widgets.text_width(c["name"], px) + 22.0
		var col: Color = Market.TIER_COLORS[tier] if tone == TEXT else DIM
		var m := Vector2(at, y - 5.0)
		draw_colored_polygon(PackedVector2Array([m + Vector2(0, -7), m + Vector2(6, 0), m + Vector2(0, 7), m + Vector2(-6, 0)]), col)
		_text(Vector2(at + 12.0, y), Widgets.fit("%s (%s)" % [c["item"]["name"], Market.TIERS[tier]], Style.SMALL, left - at - 22.0), Style.SMALL, col)
	return x


## Machbar oder was fehlt, mit Symbol. Gibt die Breite zurück.
func _gap(pos: Vector2, gap: String) -> float:
	var col := GOOD if gap == "" else BAD
	Symbols.draw(self, "haken" if gap == "" else "kreuz", pos + Vector2(6, -5), 6.0, col)
	var s := "machbar" if gap == "" else gap
	_text(pos + Vector2(18, 0), s, Style.SMALL, col)
	return 18.0 + Widgets.text_width(s, Style.SMALL)


static func _part_text(need: Array) -> String:
	return "%s %s" % [need[0], Parts.PARTS[need[1]]["name"]]


## Nötiges Teil mit Bild. Rechtsbündig bis right, gibt die linke Kante zurück.
func _part(right: float, y: float, c: Dictionary, col: Color, dim: bool) -> float:
	var need := part_for(c)
	if need.is_empty():
		return right
	var id: String = need[1]
	var s := _part_text(need)
	var x := right - Widgets.text_width(s, Style.SMALL)
	_text(Vector2(x, y), s, Style.SMALL, DIM if dim else TEXT)
	if not dim:
		Art.icon(self, Rect2(x - 28.0, y - 17.0, 24, 24), id, col)
	return x - 28.0


func _draw_pick(camp: Campaign) -> void:
	var p := camp.picker()
	var col: Color = main.COLORS[p]
	var wide := minf(1240.0, size.x - 40.0)
	var x0 := (size.x - wide) * 0.5
	for i in 2:
		_draw_side(camp, i, Rect2(x0 if i == 0 else x0 + wide - SIDE, 106.0, SIDE, size.y - 106.0 - 92.0), i == p)
	# Wer dran ist, steht groß über den Karten und rutscht beim Wechsel kurz von seiner Seite herein
	var slide := (1.0 - smoothstep(0.0, 0.2, age)) * 60.0 * (p * 2 - 1)
	var title := "SPIELER %d WÄHLT" % (p + 1)
	var tw := Widgets.text_width(title, 32)
	Widgets.player_sign(self, Vector2((size.x - tw) * 0.5 - 14.0 + slide, 122.0), 13.0, p)
	_text(Vector2((size.x - tw) * 0.5 + 14.0 + slide, 134), title, 32, col)
	var left := 0
	for i in range(camp.draft["turn"], camp.draft["order"].size()):
		left += int(camp.draft["order"][i] == p)
	_text(Vector2(0, 155), "noch %s. Der Auftrag gehört dir bis Sonntag." % ("ein Auftrag" if left == 1 else "%d Aufträge" % left), 16, TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var list := camp.weekly()
	var x := x0 + SIDE + 12.0
	var w := wide - 2.0 * (SIDE + 12.0)
	var h := minf(84.0, (size.y - TOP - 92.0 - 40.0) / list.size())
	for i in list.size():
		var c: Dictionary = list[i]
		var r := Rect2(x, TOP + i * h, w, h - 6)
		var holder: int = c["holder"]
		var chosen: bool = cursors[p] == i
		draw_rect(r, (Style.SELECTED if chosen else PANEL) if holder < 0 else Color(main.COLORS[holder], 0.14))
		draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
		if chosen:
			draw_rect(r.grow(1.0), col, false, 3.0)
		var tx := _head(r, c, TEXT if holder < 0 else DIM, 19)
		var low := r.end.y - 12.0
		if holder >= 0:
			var s := "gehört Spieler %d" % (holder + 1)
			var at := r.end.x - 14.0 - Widgets.text_width(s, Style.SMALL)
			Widgets.player_sign(self, Vector2(at - 12.0, low - 5.0), 6.0, holder)
			_text(Vector2(at, low), s, Style.SMALL, main.COLORS[holder])
			_text(Vector2(tx, low), Widgets.fit(Campaign.describe(c), Style.SMALL, at - 30.0 - tx), Style.SMALL, DIM)
		else:
			# Bedingung in der Mitte, darunter das nötige Teil und wer es schon kann
			var many := h >= 80.0
			_text(Vector2(tx, r.position.y + (46.0 if many else 43.0)), Campaign.describe(c), Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_LEFT, r.end.x - tx - 10.0)
			if not many:
				low = r.end.y - 5.0
			_part(r.end.x - 14.0, low, c, col, false)
			var at := tx
			for k in 2:
				Widgets.player_sign(self, Vector2(at + 6.0, low - 5.0), 5.0, k)
				at += 18.0 + _gap(Vector2(at + 18.0, low), missing[c["id"]][k]) + 22.0
		hits.append([r, func() -> void:
			if p == 0:
				# erst merken, dann wählen: choose() setzt den Zeiger für die nächste Stufe zurück
				var again := cursors[0] == i
				cursors[0] = i
				if again:
					choose(i)])
	var pass_rect := Rect2(x, TOP + list.size() * h, w, 34)
	draw_rect(pass_rect, Style.SELECTED if cursors[p] == list.size() else PANEL)
	draw_rect(pass_rect.grow(-0.5), Style.DIVIDER, false, 1.0)
	if cursors[p] == list.size():
		draw_rect(pass_rect.grow(1.0), col, false, 3.0)
	_text(pass_rect.position + Vector2(58, 23), "Passen: keinen weiteren Auftrag wählen", 16, TEXT if cursors[p] == list.size() else DIM)
	hits.append([pass_rect, func() -> void:
		if p == 0:
			choose(list.size())])
	var l: Dictionary = Controls.labels(p)
	_draw_keys(0.0, size.x, size.y - 82.0, [[l["move"], "Auftrag suchen"], [l["ok"], "nehmen"]])
	var why := "Wer weniger verdient hat, wählt zuerst. Bleibt ein Auftrag liegen, wählst du nächste Woche als Zweiter."
	if camp.lazy[0] != camp.lazy[1]:
		why = "Spieler %d hat letzte Woche einen Auftrag liegen lassen und wählt deshalb als Zweiter." % (1 if camp.lazy[0] else 2)
	_text(Vector2(0, size.y - 34), why, Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0, size.y - 13), "Meilensteine wie der erste Orbit stehen immer beiden offen." if camp.week == 1 else "Was übrig bleibt, geht gleich in die geheime Ausschreibung.", Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Seite eines Spielers: hell und mit „ist dran“, wenn er wählt. Darunter, was er schon hat.
func _draw_side(camp: Campaign, i: int, r: Rect2, active: bool) -> void:
	var col: Color = main.COLORS[i]
	var grow := smoothstep(0.0, 0.2, age) if active else 0.0
	draw_rect(r, PANEL if not active else PANEL.lerp(Color(col, 1.0), 0.16 * grow))
	draw_rect(r.grow(-1.0), col if active else Style.DIVIDER, false, 3.0 if active else 1.0)
	Widgets.player_sign(self, r.position + Vector2(26, 28), 12.0, i, active)
	_text(r.position + Vector2(48, 36), "Spieler %d" % (i + 1), 22, col)
	_text(r.position + Vector2(14, 66), "ist dran" if active else ("hat gepasst" if camp.draft["passed"][i] else "wartet"), Style.MEDIUM, TEXT if active else DIM)
	var mine := camp.weekly(i)
	_text(r.position + Vector2(14, 100), "Diese Woche:" if not mine.is_empty() else "noch kein Auftrag", Style.SMALL, DIM)
	var y := r.position.y + 110.0
	for c in mine:
		var box := Rect2(r.position.x + 8.0, y, r.size.x - 16.0, 74)
		draw_rect(box, Color(col, 0.16))
		draw_rect(box.grow(-0.5), Color(col, 0.6), false, 1.0)
		Symbols.draw(self, c["type"], box.position + Vector2(19, 21), 9.0, TEXT)
		Widgets.para(self, box.position + Vector2(36, 11), box.size.x - 42.0, c["name"], TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
		Widgets.cost(self, box.end.x - 8.0, box.end.y - 9.0, [c["money"], c["wissen"]])
		y += 80.0


## Tasten mit Text, mittig zwischen x und x + width.
func _draw_keys(x: float, width: float, y: float, entries: Array) -> void:
	var layout := Widgets.keys_layout(entries, 9999.0)
	var last: Array = entries[-1]
	var all: float = layout[entries.size() - 1].x + Widgets.key_width(last[0]) + 6.0 + Widgets.text_width(last[1], Style.SMALL)
	Widgets.keys(self, Vector2(x + (width - all) * 0.5, y), entries, layout)


func _draw_tender(camp: Campaign) -> void:
	_text(Vector2(0, 122), "Geheime Ausschreibung: Für wie viel Geld fliegst du? Der günstigere Preis bekommt den Auftrag.", Style.MEDIUM, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var rest := camp.weekly(-1)
	var top := 164.0
	var h := minf(104.0, (size.y - top - 110.0) / rest.size())
	draw_rect(Rect2(size.x * 0.5 - 1.0, 136.0, 2.0, size.y - 136.0 - 34.0), Style.DIVIDER)
	for p in 2:
		var col: Color = main.COLORS[p]
		var x := size.x * 0.5 * p + 20.0
		var w := size.x * 0.5 - 40.0
		var ready: bool = camp.draft["ready"][p]
		var l: Dictionary = Controls.labels(p)
		Widgets.player_sign(self, Vector2(x + 11.0, 146.0), 9.0, p)
		_text(Vector2(x + 30.0, 154), "Spieler %d" % (p + 1), 22, col)
		for i in rest.size():
			var c: Dictionary = rest[i]
			var r := Rect2(x, top + i * h, w, h - 6)
			var chosen: bool = cursors[p] == i and not ready
			draw_rect(r, Style.SELECTED if chosen else PANEL)
			draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
			if chosen:
				draw_rect(r.grow(1.0), col, false, 3.0)
			var tx := _head(r, c, TEXT, Style.MEDIUM)
			var lines := 2 if h >= 90.0 else 1
			var desc := Campaign.describe(c)
			Widgets.para(self, Vector2(tx, r.position.y + 30.0), r.end.x - tx - 12.0, desc if lines == 2 else Widgets.fit(desc, Style.SMALL, r.end.x - tx - 14.0), DIM, HORIZONTAL_ALIGNMENT_LEFT, lines)
			var low := r.end.y - 9.0
			var used := _gap(Vector2(tx, low), missing[c["id"]][p])
			var shown := "Preis: ●●●"
			if cursors[p] == i and not ready and Controls.held(p, "ok"):
				var price := camp.tender_price(p, c["id"])
				shown = "Preis: %d %% = %d €" % [price, int(c["money"] * price / 100.0)] if price > 0 else "kein Angebot"
			_text(Vector2(r.position.x, low), shown, 17, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, w - 14.0)
			var need := part_for(c)
			# Fehlt das Teil, steht es schon als Grund da
			if not need.is_empty() and Parts.PARTS[need[1]]["name"] not in missing[c["id"]][p]:
				_part(tx + used + 50.0 + Widgets.text_width(_part_text(need), Style.SMALL), low, c, col, false)
			if p == 0 and not ready:
				hits.append([r, func() -> void: cursors[0] = i])
		var done := Rect2(x, top + rest.size() * h, w, 36)
		var on: bool = cursors[p] == rest.size() and not ready
		draw_rect(done, Color(col, 0.35) if ready else (Style.SELECTED if on else PANEL))
		draw_rect(done.grow(-0.5), Style.DIVIDER, false, 1.0)
		if on:
			draw_rect(done.grow(1.0), col, false, 3.0)
		_text(done.position + Vector2(0, 25), "Fertig, warte auf Spieler %d" % (2 - p) if ready else "Fertig", Style.MEDIUM, TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
		if p == 0 and not ready:
			hits.append([done, func() -> void: finish_bids(0)])
		_draw_keys(x, w, size.y - 60.0, [[l["move"], "Auftrag und Preis"], [l["ok"], "halten: Preis zeigen"]])
	_text(Vector2(0, size.y - 13), "Rechts beginnt bei 100 %%, dann in Schritten von 10 zwischen %d und %d %%. Darunter oder darüber: kein Angebot." % [Campaign.PRICE_MIN, Campaign.PRICE_MAX], Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_result(camp: Campaign) -> void:
	_text(Vector2(0, 124), "So fliegt ihr diese Woche", 24, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var y := 140.0
	var mid := size.x * 0.5
	var results: Array = camp.draft["results"]
	if not results.is_empty():
		_text(Vector2(0, y + 16.0), "Ausschreibung", Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		y += 24.0
		for r in results:
			var c := camp.find(r["id"])
			var row := Rect2(mid - 440.0, y, 880.0, 30)
			draw_rect(row, PANEL)
			var tw := Widgets.text_width(c["name"], Style.MEDIUM)
			Symbols.draw(self, c["type"], Vector2(mid - tw * 0.5 - 6.0, y + 15.0), 8.0, TEXT)
			_text(Vector2(mid - tw * 0.5 + 10.0, y + 21.0), c["name"], Style.MEDIUM)
			for k in 2:
				var price := int(r["prices"][k])
				var won: bool = int(r["winner"]) == k
				var s := "%d %%" % price if price > 0 else ("kein Angebot" if int(r["winner"]) >= 0 else "verfällt")
				var side := k * 2 - 1
				if won:
					draw_rect(Rect2(mid + (150.0 if k == 1 else -440.0), y, 290.0, 30), Color(main.COLORS[k], 0.25))
					Widgets.player_sign(self, Vector2(mid + side * 420.0, y + 15.0), 7.0, k)
					Symbols.draw(self, "bonus", Vector2(mid + side * 172.0, y + 15.0), 8.0)
					s = "GEWINNT: " + s
				_text(Vector2(mid + side * 295.0 - 120.0, y + 21.0), s, Style.MEDIUM, TEXT if won else DIM, HORIZONTAL_ALIGNMENT_CENTER, 240)
			y += 33.0
		y += 8.0
	for p in 2:
		var x := mid * p + 20.0
		var w := mid - 40.0
		var mine := camp.weekly(p)
		Widgets.player_sign(self, Vector2(x + 11.0, y + 14.0), 9.0, p)
		_text(Vector2(x + 30.0, y + 22.0), "Spieler %d" % (p + 1), 22, main.COLORS[p])
		var h := minf(74.0, (size.y - 96.0 - y - 30.0) / maxi(mine.size(), 1))
		for i in mine.size():
			var c: Dictionary = mine[i]
			var r := Rect2(x, y + 32.0 + i * h, w, h - 5.0)
			draw_rect(r, Color(main.COLORS[p], 0.12))
			draw_rect(r.grow(-0.5), Color(main.COLORS[p], 0.5), false, 1.0)
			Symbols.draw(self, c["type"], Vector2(x + 26.0, r.get_center().y), 12.0, TEXT)
			_text(Vector2(x + 50.0, r.position.y + 21.0), c["name"], Style.MEDIUM)
			Widgets.cost(self, r.end.x - 12.0, r.position.y + 21.0, [int(c["money"] * c["price"] / 100.0), c["wissen"]], Style.MEDIUM)
			var lines := 2 if h >= 66.0 else 1
			var desc := Campaign.describe(c)
			Widgets.para(self, Vector2(x + 50.0, r.position.y + 25.0), w - 60.0, desc if lines == 2 else Widgets.fit(desc, Style.SMALL, w - 64.0), DIM, HORIZONTAL_ALIGNMENT_LEFT, lines)
		if mine.is_empty():
			_text(Vector2(x, y + 54.0), "keine Wochenaufträge", 16, DIM)
	_text(Vector2(0, size.y - 52), "Jeder Start kostet einen Tag. Dazu könnt ihr jederzeit Meilensteine und das Duell fliegen.", 16, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if age > 1.0:
		var a: String = Controls.labels(0)["ok"]
		var b: String = Controls.labels(1)["ok"]
		_draw_keys(0.0, size.x, size.y - 36.0, [[a, "oder"], [b, "los geht's"]])
