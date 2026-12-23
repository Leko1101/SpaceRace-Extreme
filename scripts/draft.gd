extends Control
## Auftragsvergabe am Montag: reihum wählen, dann geheime Ausschreibung, dann das Ergebnis.

const Campaign = preload("res://scripts/campaign.gd")
const Controls = preload("res://scripts/controls.gd")
const Market = preload("res://scripts/market.gd")

const TEXT := Color("e8edf5")
const DIM := Color("8b97ab")
const GOLD := Color("ffd866")
const GOOD := Color("7be08a")
const BAD := Color("ff6b6b")
const PANEL := Color("151b28")
const EVENT_COLORS := {"sturm": Color("5a2b35"), "messe": Color("4a431f"), "rabatt": Color("1f4a35"), "forschung": Color("223d63")}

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
	draw_string(ThemeDB.fallback_font, pos, s, align, w, px, col)


func _draw() -> void:
	hits.clear()
	var camp: Campaign = main.camp
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a0e17"))
	var center := HORIZONTAL_ALIGNMENT_CENTER
	_text(Vector2(0, 40), "Woche %d: Aufträge vergeben" % camp.week, 30, TEXT, center, size.x)
	_draw_week(camp)
	match camp.draft["stage"]:
		"wahl": _draw_pick(camp)
		"gebote": _draw_tender(camp)
		"ergebnis": _draw_result(camp)


## Die Woche mit ihren Ereignissen.
func _draw_week(camp: Campaign) -> void:
	var w := minf(1100.0, size.x - 40.0) / 7.0
	var x := (size.x - w * 7.0) * 0.5
	for d in 7:
		var r := Rect2(x + d * w, 84, w - 5, 44)
		var ev: String = camp.events.get((camp.week - 1) * 7 + d, "")
		draw_rect(r, PANEL if ev == "" else EVENT_COLORS[ev])
		_text(r.position + Vector2(8, 17), Campaign.DAY_NAMES[d], 13, DIM if ev == "" else TEXT)
		if ev != "":
			_text(r.position + Vector2(8, 35), "%s: %s" % [Campaign.EVENTS[ev]["name"], Campaign.EVENTS[ev]["short"]], 13, GOLD)


func _reward(c: Dictionary) -> String:
	return "%d €  %d Wissen" % [c["money"], c["wissen"]]


func _item(c: Dictionary) -> String:
	return "+ %s (%s)" % [c["item"]["name"], Market.TIERS[int(c["item"]["tier"])]] if c.has("item") else ""


func _draw_pick(camp: Campaign) -> void:
	var p := camp.picker()
	var col: Color = main.COLORS[p]
	var left := 0
	for i in range(camp.draft["turn"], camp.draft["order"].size()):
		left += int(camp.draft["order"][i] == p)
	_text(Vector2(0, 70), "Spieler %d wählt, noch %s. Der Auftrag gehört dir bis Sonntag." % [p + 1, "ein Auftrag" if left == 1 else "%d Aufträge" % left], 18, col, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var list := camp.weekly()
	var w := minf(1100.0, size.x - 40.0)
	var x := (size.x - w) * 0.5
	var h := minf(74.0, (size.y - 270.0) / list.size())
	for i in list.size():
		var c: Dictionary = list[i]
		var r := Rect2(x, 142 + i * h, w, h - 6)
		var holder: int = c["holder"]
		draw_rect(r, PANEL if holder < 0 else Color(main.COLORS[holder], 0.16))
		if cursors[p] == i:
			draw_rect(r, col, false, 2.5)
		_text(r.position + Vector2(14, 25), c["name"], 19, TEXT if holder < 0 else DIM)
		_text(r.position + Vector2(14, h - 20), Campaign.describe(c), 14, DIM, HORIZONTAL_ALIGNMENT_LEFT, w - 330)
		_text(r.position + Vector2(230, 25), _item(c), 14, Market.TIER_COLORS[int(c["item"]["tier"])] if c.has("item") else DIM)
		_text(r.position + Vector2(0, 25), _reward(c), 17, GOOD, HORIZONTAL_ALIGNMENT_RIGHT, w - 14)
		if holder >= 0:
			_text(r.position + Vector2(0, h - 20), "Spieler %d" % (holder + 1), 15, main.COLORS[holder], HORIZONTAL_ALIGNMENT_RIGHT, w - 14)
		else:
			for k in 2:
				var gap: String = missing[c["id"]][k]
				_text(r.position + Vector2(w - 300 + k * 150, h - 20), "S%d: %s" % [k + 1, "machbar" if gap == "" else gap], 12, main.COLORS[k] if gap == "" else DIM, HORIZONTAL_ALIGNMENT_RIGHT, 142)
		hits.append([r, func() -> void:
			if p == 0:
				if cursors[0] == i:
					choose(i)
				cursors[0] = i])
	var pass_rect := Rect2(x, 142 + list.size() * h, w, 32)
	draw_rect(pass_rect, PANEL)
	if cursors[p] == list.size():
		draw_rect(pass_rect, col, false, 2.5)
	_text(pass_rect.position + Vector2(14, 22), "Passen: keinen weiteren Auftrag wählen", 15, DIM)
	hits.append([pass_rect, func() -> void:
		if p == 0:
			choose(list.size())])
	var l: Dictionary = Controls.labels(p)
	_text(Vector2(0, size.y - 60), "%s: Auftrag suchen   %s: nehmen" % [l["move"], l["ok"]], 16, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var why := "Wer weniger verdient hat, wählt zuerst. Bleibt ein Auftrag liegen, wählst du nächste Woche als Zweiter."
	if camp.lazy[0] != camp.lazy[1]:
		why = "Spieler %d hat letzte Woche einen Auftrag liegen lassen und wählt deshalb als Zweiter." % (1 if camp.lazy[0] else 2)
	_text(Vector2(0, size.y - 36), why, 14, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0, size.y - 14), "Meilensteine wie der erste Orbit stehen immer beiden offen." if camp.week == 1 else "Was übrig bleibt, geht gleich in die geheime Ausschreibung.", 14, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_tender(camp: Campaign) -> void:
	_text(Vector2(0, 70), "Geheime Ausschreibung: Für wie viel Geld fliegst du? Der günstigere Preis bekommt den Auftrag.", 18, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var rest := camp.weekly(-1)
	var h := minf(100.0, (size.y - 250.0) / rest.size())
	for p in 2:
		var col: Color = main.COLORS[p]
		var x := size.x * 0.5 * p + 20.0
		var w := size.x * 0.5 - 40.0
		var ready: bool = camp.draft["ready"][p]
		var l: Dictionary = Controls.labels(p)
		_text(Vector2(x, 158), "Spieler %d" % (p + 1), 20, col)
		for i in rest.size():
			var c: Dictionary = rest[i]
			var r := Rect2(x, 170 + i * h, w, h - 6)
			draw_rect(r, PANEL)
			if cursors[p] == i and not ready:
				draw_rect(r, col, false, 2.5)
			_text(r.position + Vector2(12, 23), c["name"], 18)
			_text(r.position + Vector2(0, 23), _reward(c), 15, GOOD, HORIZONTAL_ALIGNMENT_RIGHT, w - 12)
			_text(r.position + Vector2(12, 42), Campaign.describe(c), 13, DIM, HORIZONTAL_ALIGNMENT_LEFT, w - 24)
			if c.has("item") and h > 75.0:
				_text(r.position + Vector2(12, 60), _item(c), 13, Market.TIER_COLORS[int(c["item"]["tier"])])
			var gap: String = missing[c["id"]][p]
			_text(r.position + Vector2(12, h - 15), "machbar" if gap == "" else gap, 13, GOOD if gap == "" else BAD)
			var shown := "Preis: ●●●"
			if cursors[p] == i and not ready and Controls.held(p, "ok"):
				var price := camp.tender_price(p, c["id"])
				shown = "Preis: %d %% = %d €" % [price, int(c["money"] * price / 100.0)] if price > 0 else "kein Angebot"
			_text(r.position + Vector2(0, h - 15), shown, 16, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, w - 12)
			if p == 0 and not ready:
				hits.append([r, func() -> void: cursors[0] = i])
		var done := Rect2(x, 170 + rest.size() * h, w, 34)
		draw_rect(done, Color(col, 0.35) if ready else PANEL)
		if cursors[p] == rest.size() and not ready:
			draw_rect(done, col, false, 2.5)
		_text(done.position + Vector2(0, 23), "Fertig, warte auf Spieler %d" % (2 - p) if ready else "Fertig", 17, TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
		if p == 0 and not ready:
			hits.append([done, func() -> void: finish_bids(0)])
		_text(Vector2(x, size.y - 40), "%s: Auftrag und Preis   %s halten: Preis zeigen" % [l["move"], l["ok"]], 14, DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
	_text(Vector2(0, size.y - 14), "Rechts beginnt bei 100 %%, dann in Schritten von 10 zwischen %d und %d %%. Darunter oder darüber: kein Angebot." % [Campaign.PRICE_MIN, Campaign.PRICE_MAX], 14, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_result(camp: Campaign) -> void:
	_text(Vector2(0, 70), "So fliegt ihr diese Woche", 18, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var y := 164.0
	var results: Array = camp.draft["results"]
	if not results.is_empty():
		_text(Vector2(0, y), "Ausschreibung", 20, TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		y += 30.0
		for r in results:
			var c := camp.find(r["id"])
			_text(Vector2(0, y), c["name"], 17, TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
			for k in 2:
				var price := int(r["prices"][k])
				var won: bool = int(r["winner"]) == k
				_text(Vector2(size.x * 0.5 - 420 + 540 * k, y), ("GEWINNT: " if won else "") + ("%d %%" % price if price > 0 else ("kein Angebot" if int(r["winner"]) >= 0 else "verfällt")), 17, main.COLORS[k] if won else DIM, HORIZONTAL_ALIGNMENT_CENTER, 300)
			y += 28.0
		y += 20.0
	for p in 2:
		var x := size.x * 0.5 * p + 60.0
		var w := size.x * 0.5 - 120.0
		_text(Vector2(x, y), "Spieler %d" % (p + 1), 20, main.COLORS[p])
		var mine := camp.weekly(p)
		for i in mine.size():
			var c: Dictionary = mine[i]
			_text(Vector2(x, y + 32 + i * 46), c["name"], 17)
			_text(Vector2(x, y + 32 + i * 46), "%d €" % int(c["money"] * c["price"] / 100.0), 17, GOOD, HORIZONTAL_ALIGNMENT_RIGHT, w)
			_text(Vector2(x, y + 50 + i * 46), Campaign.describe(c), 12, DIM, HORIZONTAL_ALIGNMENT_LEFT, w + 50)
		if mine.is_empty():
			_text(Vector2(x, y + 32), "keine Wochenaufträge", 16, DIM)
	_text(Vector2(0, size.y - 40), "Jeder Start kostet einen Tag. Dazu könnt ihr jederzeit Meilensteine und das Duell fliegen.", 16, DIM, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if age > 1.0:
		_text(Vector2(0, size.y - 14), "Leertaste oder A: los geht's", 18, GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
