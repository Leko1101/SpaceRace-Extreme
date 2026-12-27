extends "res://scripts/tabs/tab.gd"
## Reiter „Aufträge“: Wochenaufträge und Meilensteine, darunter die Waren, die ihr verkaufen könnt.

const Directions = preload("res://scripts/directions.gd")

const NAME_GAP := 6.0                # Abstand vom Auftragsnamen zu den Zeichen dahinter
const DETAILS := 132.0              # Höhe der Beschreibung unter dem Auftragsbrett

var cursor := 0
var names := {}                     # für den Test: zuletzt gezeichneter Auftragsname -> [Prozent, Breite, Platz bis zum ersten Zeichen, Fläche]


func reset() -> void:
	cursor = 0


## Angenommene Wochenaufträge, Sonderaufträge wie eine Rettung, dann offene Meilensteine, zuletzt der Mond.
func board() -> Array:
	var camp: Campaign = view.camp
	var list := (camp.taken() + camp.extras()).filter(camp.is_open)
	for c in camp.contracts:
		if c["expires"] == 0 and c["done"] == 0 and (c["id"] == "moon" or camp.is_open(c)):
			list.append(c)
	return list


## Waren auf Lager, sie stehen nebeneinander unter den Aufträgen. Der Zeiger läuft nach dem letzten Auftrag dort weiter.
func sales() -> Array:
	var goods: Dictionary = view.camp.team.goods
	return Goods.KEYS.filter(func(g: String) -> bool: return goods[g] > 0) if Goods.trade(view.camp) else []


func step() -> void:
	var list := board()
	var goods := sales()
	var all := list.size() + goods.size()
	if all == 0:
		return
	cursor = clampi(cursor, 0, all - 1)
	var dir := int(view.pressed("down")) - int(view.pressed("up"))
	if cursor >= list.size():
		dir += int(view.pressed("right")) - int(view.pressed("left"))
	cursor = posmod(cursor + dir, all)
	if view.pressed("ok"):
		if cursor < list.size():
			toggle_pin(list[cursor]["id"])
		else:
			sell(goods[cursor - list.size()])


func sell(good: String) -> void:
	var n: int = mini(Goods.SALE, view.camp.team.goods[good])
	var money: int = view.camp.sell(view.player, good)
	if money == 0:
		return
	hangar._say("Verkauft: %d× %s für %d €" % [n, _good_name(good), money], "haken")
	view.sound("buy")
	view.saved_state.emit()


func _good_name(good: String) -> String:
	return view.camp.team.base.chains[good]["name"]


func toggle_pin(id: String) -> void:
	var pins: Array = view.prog.pins
	if id in pins:
		pins.erase(id)
	else:
		pins.append(id)
		if pins.size() > 4:
			pins.pop_front()
	view.sound("click")


## Zustand eines Auftrags: [Symbol, Text, Farbe]
func _contract_state(c: Dictionary) -> Array:
	if c["expires"] > 0:
		return ["", "bis Sonntag, für beide offen" if c["expires"] <= view.camp.week else "bis Ende Woche %d, für beide offen" % c["expires"], DIM]
	var open: Array = view.camp.open_steps(c)
	return ["", "Meilenstein", DIM] if open.is_empty() else ["schloss", "vorher: " + " und ".join(open), DIM]


func _draw_contract(r: Rect2, c: Dictionary, i: int) -> void:
	var camp: Campaign = view.camp
	var moon: bool = c["id"] == "moon"
	var chosen := i == cursor
	Widgets.card(ci, r, chosen, Style.SELECTED if chosen else PANEL, GOLD if moon else Style.DIVIDER)
	hangar.hits.append([r, func() -> void:
		if cursor == i:
			toggle_pin(c["id"])
		cursor = i])
	var two := r.size.y >= 40.0
	var y := r.position.y + (18.0 if two else r.size.y * 0.5 + 5.0)
	Symbols.draw(ci, c["type"], Vector2(r.position.x + (15.0 if two else 11.0), r.get_center().y), 10.0 if two else minf(8.0, r.size.y * 0.5), GOLD if moon else TEXT)
	var state := _contract_state(c)
	var x := r.position.x + (30.0 if two else 25.0)
	var right := r.end.x - (8.0 if two else 5.0)
	right = Widgets.cost(ci, right, y, camp.reward(c, camp.day()))
	var tier := int(c["item"]["tier"]) if c.has("item") else 0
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
	names[c["name"]] = Widgets.slim(ci, Vector2(x, y), c["name"], Style.SMALL, GOLD if moon else TEXT, free) + [free, r]
	if two:
		var below := r.position.y + r.size.y - 7.0
		if state[0] != "":
			_draw_sign(Vector2(x + 6.0, below - 5.0), state[0], state[2])
			x += 18.0
		Widgets.text(ci, Vector2(x, below), state[1], Style.SMALL, state[2])
		if tier > 0:
			Widgets.text(ci, Vector2(r.position.x, below), "+ " + Market.TIERS[tier], Style.SMALL, Market.TIER_COLORS[tier], HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0)


## Auch die Raute für ein Spezialteil, deren Farbe die Seltenheit zeigt.
func _draw_sign(c: Vector2, kind: String, tone: Color) -> void:
	if kind == "teil":
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(6, 0), c + Vector2(0, 7), c + Vector2(-6, 0)]), tone)
	else:
		Symbols.draw(ci, kind, c, 6.0, tone)


func draw(_top: float, _bottom: float) -> void:
	var camp: Campaign = view.camp
	var list := board()
	var goods := sales()
	var trade := Goods.trade(camp)
	cursor = clampi(cursor, 0, maxi(0, list.size() + goods.size() - 1))
	var own := list.filter(func(c: Dictionary) -> bool: return c["expires"] > 0).size()
	var stones := list.size() - own
	var width := (ci.size.x - 2.0 * M - 8.0) / 2.0
	var weekly_rows := maxi(1, ceili(own / 2.0))
	var rows := ceili(stones / 2.0)
	var pitch := clampf((low() - DETAILS - 6.0 - TOP - (66.0 if trade else 44.0)) / (weekly_rows + rows + int(trade)), 17.0, 46.0)
	var high := pitch - (3.0 if pitch >= 19.0 else 2.0)

	var all := camp.taken().size()
	var left := camp.taken().filter(camp.is_open).size()
	Widgets.text(ci, Vector2(M + 2, TOP + 15), "Diese Woche angenommen: %d von %d erfüllt" % [all - left, all] if all > 0 else "Diese Woche", Style.SMALL, DIM)
	if own == 0:
		Widgets.text(ci, Vector2(M + 2, TOP + 38), "Alle Wochenaufträge erledigt" if all > 0 else "Ihr habt keine Wochenaufträge angenommen", Style.SMALL, DIM)
	var y := TOP + 22.0
	for i in own:
		_draw_contract(Rect2(M + (width + 8.0) * (i / weekly_rows), y + (i % weekly_rows) * pitch, width, high), list[i], i)
	y += weekly_rows * pitch

	# Meilensteine spaltenweise, damit hoch und runter der Reihe nach läuft
	Widgets.text(ci, Vector2(M + 2, y + 16), "Meilensteine, jeder kann sie für das Team schaffen", Style.SMALL, DIM)
	y += 22.0
	for k in stones:
		_draw_contract(Rect2(M + (width + 8.0) * (k / rows), y + (k % rows) * pitch, width, high), list[own + k], own + k)
	if stones == 0:
		Widgets.text(ci, Vector2(0, y + 80.0), "Alle Meilensteine geschafft!", Style.LARGE, GOLD, HORIZONTAL_ALIGNMENT_CENTER, ci.size.x)
	if trade:
		_draw_sales(y + (rows * pitch if stones > 0 else 100.0), minf(high, 30.0), goods, list.size())
	if cursor >= list.size() and not goods.is_empty():
		_draw_good(Rect2(M, low() - DETAILS, ci.size.x - 2.0 * M, DETAILS), goods[cursor - list.size()])
	elif not list.is_empty():
		_draw_details(Rect2(M, low() - DETAILS, ci.size.x - 2.0 * M, DETAILS), list[cursor])


## Bis zu drei Waren nebeneinander. Was noch auf dem Mond liegt, steht rechts daneben in der Überschrift.
func _draw_sales(y: float, high: float, goods: Array, first: int) -> void:
	var moon := Goods.count(view.camp.team.base.goods)
	Widgets.text(ci, Vector2(M + 2, y + 16), "Verkaufen, bis zu %d Stück auf einmal" % Goods.SALE if not goods.is_empty() else "Keine Waren im Lager", Style.SMALL, DIM)
	if moon > 0:
		Widgets.text(ci, Vector2(M, y + 16), "Auf dem Mond warten %d Waren: holt sie ab" % moon if moon > 1 else "Auf dem Mond wartet eine Ware: holt sie ab", Style.SMALL, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, ci.size.x - 2.0 * M)
	var wide := (ci.size.x - 2.0 * M - 16.0) / 3.0
	for i in goods.size():
		var g: String = goods[i]
		var r := Rect2(M + (wide + 8.0) * i, y + 22.0, wide, high)
		var on := cursor == first + i
		Widgets.card(ci, r, on, Style.SELECTED if on else PANEL)
		var hot: bool = view.camp.wanted() == g
		var base := r.get_center().y + 5.0
		var n: int = mini(Goods.SALE, view.camp.team.goods[g])
		Symbols.draw(ci, g, Vector2(r.position.x + 12.0, r.get_center().y), minf(8.0, high * 0.4))
		Widgets.text(ci, Vector2(r.position.x + 25.0, base), "%d× %s" % [n, _good_name(g)], Style.SMALL)
		Widgets.cost(ci, r.end.x - 6.0, base, [n * view.camp.good_price(g), 0], Style.SMALL, GOLD if hot else TEXT)
		hangar.hits.append([r, func() -> void:
			if cursor == first + i:
				sell(g)
			cursor = first + i])


func _draw_good(box: Rect2, good: String) -> void:
	Widgets.card(ci, box)
	var camp: Campaign = view.camp
	var x := box.position.x + 12.0
	var width := box.size.x - 24.0
	Widgets.text(ci, box.position + Vector2(12, 21), _good_name(good), Style.MEDIUM)
	Widgets.text(ci, Vector2(x, box.position.y + 20), "%d im Lager, %d auf dem Mond" % [camp.team.goods[good], camp.team.base.goods[good]], Style.SMALL, DIM, HORIZONTAL_ALIGNMENT_RIGHT, width)
	var use: String = {"treibstoff": "Ein Stück im Tank bringt eine Rakete weiter, ihr schaltet es über dem Startknopf ein.", "bauteile": "Damit baut ihr Module für die Station ohne Geld.", "schmuck": "Nur zum Verkaufen, dafür am meisten wert."}[good]
	if good == "schmuck" and view.camp.team.projects["hotel"].treats["wein"] > 0:
		use = "Die Hälfte mehr wert als Schmuck, solange in eurem Hotelgarten jemand arbeitet."
	if good == "treibstoff" and Goods.Fusion.left(camp.team) > 0:
		use = "%d davon Fusionstreibstoff: Im Tank bringt er doppelt so viel. Raketen nehmen ihn zuerst, verkauft wird er zuletzt." % Goods.Fusion.left(camp.team)
	var y := box.position.y + 30.0
	y += Widgets.para(ci, Vector2(x, y), width, use, TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2) + 4.0
	var hot: bool = camp.wanted() == good
	y += 4.0 + Widgets.para(ci, Vector2(x, y), width, ("Diese Woche gefragt: %d € je Stück, die Hälfte mehr als sonst." if hot else "Diese Woche %d € je Stück. Gefragt ist gerade: " + _good_name(camp.wanted()) + ".") % camp.good_price(good), GOLD if hot else DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)
	for p in Directions.pairs(camp):
		if p["good"] in ["", good]:
			Widgets.para(ci, Vector2(x, y), width, "%s: %s" % [p["name"], p["desc"]], GOOD, HORIZONTAL_ALIGNMENT_LEFT, 1)
			break


func _draw_details(box: Rect2, c: Dictionary) -> void:
	Widgets.card(ci, box)
	var x := box.position.x + 12.0
	var width := box.size.x - 24.0
	var state := _contract_state(c)
	Widgets.text(ci, box.position + Vector2(12, 21), c["name"], Style.MEDIUM)
	Widgets.text(ci, Vector2(x, box.position.y + 20), state[1], Style.SMALL, state[2], HORIZONTAL_ALIGNMENT_RIGHT, width)
	var y := box.position.y + 30.0
	y += Widgets.para(ci, Vector2(x, y), width, Campaign.describe(c), TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2) + 4.0
	if c.has("item"):
		var item: Dictionary = c["item"]
		var tier := int(item["tier"])
		Widgets.para(ci, Vector2(x, y), width, trait_text(item, width, 2, "Belohnung: %s (%s): " % [item["name"], Market.TIERS[tier]]), Market.TIER_COLORS[tier], HORIZONTAL_ALIGNMENT_LEFT, 2)


## Stand des Bauprojekts, steht im Streifen unter dem Brett.
func hint() -> String:
	var all: Array = view.camp.team.projects.values()
	# Das Sternenschiff läuft nebenher und soll das eigentliche Projekt nicht verdecken
	var busy: Array = all.filter(func(p) -> bool: return not p.project.is_empty())
	busy.sort_custom(func(a, b) -> bool: return not a.busy() and b.busy())
	if busy.is_empty():
		return "Euer Bauprojekt ist fertig. Das nächste wählt ihr in der Besprechung." if all.any(func(p) -> bool: return not p.finished.is_empty()) else "Nach dem ersten Orbit wählt ihr in der Besprechung euer erstes Bauprojekt für die Station."
	var st = busy[-1]
	var list: Array = st.checklist(st.built())
	return "Bauprojekt %s: %d von %d Zielen erreicht. Mehr dazu im Reiter %s." % [st.PROJECTS[st.project["kind"]]["title"], list.filter(func(r: Array) -> bool: return r[3]).size(), list.size(), "Bauplätze" if view.camp.team.base.site != "" else "Station"]


func help(l: Dictionary) -> Array:
	return [[l["move"], "wählen"], [l["ok"], "verkaufen" if cursor >= board().size() and not sales().is_empty() else "im Flug anzeigen"]]
