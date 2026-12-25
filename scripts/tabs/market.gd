extends "res://scripts/tabs/tab.gd"
## Reiter „Markt“: Spezialteile der Woche kaufen.

var cursor := 0


func reset() -> void:
	cursor = 0


func step() -> void:
	var offers: Array = view.camp.offers
	if offers.is_empty():
		return
	var dir := int(view.pressed("down")) - int(view.pressed("up"))
	cursor = posmod(clampi(cursor, 0, offers.size() - 1) + dir, offers.size())
	if view.pressed("ok"):
		buy_offer(cursor)


func buy_offer(i: int) -> void:
	cursor = i
	var problem: String = view.camp.buy_offer(view.player, i)
	if problem != "":
		hangar._say(problem, "kreuz")
		return
	view.sound("buy")
	hangar._say("Gekauft: %s. Es liegt jetzt in der Werkstatt." % view.camp.offers[i]["item"]["name"], "haken", 7.0)
	view.saved_state.emit()


func draw(_top: float, _bottom: float) -> void:
	var camp: Campaign = view.camp
	Widgets.text(ci, Vector2(M, TOP + 14), "Was ihr kauft, gehört dem Team. Jedes Teil gibt es nur einmal.", Style.SMALL, DIM)
	cursor = clampi(cursor, 0, maxi(0, camp.offers.size() - 1))
	for i in 3:
		var r := Rect2(M, TOP + 22 + i * 124.0, ci.size.x - 2.0 * M, 118)
		if i >= camp.offers.size():
			ci.draw_rect(r.grow(-0.5), Style.DIVIDER, false, 1.0)
			Widgets.text(ci, r.position + Vector2(0, 64), "Diese Woche kein weiteres Angebot", Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			continue
		var o: Dictionary = camp.offers[i]
		var item: Dictionary = o["item"]
		var tier := int(item["tier"])
		var tc := Market.TIER_COLORS[tier]
		Widgets.card(ci, r, i == cursor, PANEL.lerp(tc, 0.12), Color(tc, 0.7))
		var ir := Rect2(r.position + Vector2(8, 8), Vector2(92, 102))
		ci.draw_rect(ir, Style.BACK)
		Market.register(item)
		Art.tile(ci, ir.grow(-8), item["uid"], view.color)
		Widgets.text(ci, r.position + Vector2(110, 21), item["name"], Style.MEDIUM, tc)
		Widgets.text(ci, r.position + Vector2(0, 21), Market.TIERS[tier], Style.SMALL, tc, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		var lines := Market.trait_lines(item)
		for k in lines.size():
			_draw_trait(r.position + Vector2(110, 40 + k * 17), lines[k])
		if item.has("story"):
			Widgets.text(ci, r.position + Vector2(110, 108), item["story"], Style.SMALL, DIM)
		if o["sold"] >= 0:
			var note := "gekauft"
			Widgets.value(ci, r.end.x - 10.0 - Widgets.value_width(note, Style.MEDIUM), r.position.y + 106.0, "haken", note, Style.MEDIUM, GOOD, GOOD)
			ci.draw_rect(r.grow(-1.0), Color(Style.BACK, 0.45))
		else:
			var can: bool = view.prog.money >= o["price"]
			var cost := "%d €" % o["price"]
			Widgets.value(ci, r.end.x - 10.0 - Widgets.value_width(cost, Style.MEDIUM), r.position.y + 106.0, "geld", cost, Style.MEDIUM, TEXT if can else DIM, Color.TRANSPARENT if can else DIM)
		hangar.hits.append([r, func() -> void:
			if cursor == i:
				buy_offer(i)
			cursor = i])
	if camp.weeks_left() == 0:
		return
	var top: Dictionary = camp.upcoming(camp.week + 1)[-1]
	var top_tier := int(top["item"]["tier"])
	var y := TOP + 22 + 3 * 124.0 + 26.0
	var lead := "Nächste Woche dabei: "
	Widgets.text(ci, Vector2(M, y), lead, Style.SMALL, DIM)
	Widgets.text(ci, Vector2(M + Widgets.text_width(lead, Style.SMALL), y), "%s (%s), %d €" % [top["item"]["name"], Market.TIERS[top_tier], top["price"]], Style.SMALL, Market.TIER_COLORS[top_tier])


## Eigenschaft mit Plus oder Minus davor, pos ist die Grundlinie.
func _draw_trait(pos: Vector2, line: Array) -> void:
	var tone := GOOD if line[1] else BAD
	ci.draw_line(pos + Vector2(0, -5), pos + Vector2(8, -5), tone, 2.0)
	if line[1]:
		ci.draw_line(pos + Vector2(4, -9), pos + Vector2(4, -1), tone, 2.0)
	Widgets.text(ci, pos + Vector2(14, 0), line[0], Style.SMALL, TEXT)


func hint() -> String:
	return "Verlorene Teile kommen nur mit Glück zurück: der Peilsender zeigt die Chance."


func help(l: Dictionary) -> Array:
	return [[l["move"], "Teil"], [l["ok"], "für das Team kaufen"]]
