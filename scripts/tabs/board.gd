extends "res://scripts/tabs/tab.gd"
## Reiter „Aufträge“: Wochenaufträge und Meilensteine.

const NAME_GAP := 6.0                # Abstand vom Auftragsnamen zu den Zeichen dahinter
const DETAILS := 132.0              # Höhe der Beschreibung unter dem Auftragsbrett

var cursor := 0
var names := {}                     # für den Test: zuletzt gezeichneter Auftragsname -> [Prozent, Breite, Platz bis zum ersten Zeichen, Fläche]


func reset() -> void:
	cursor = 0


## Angenommene Wochenaufträge, dann offene Meilensteine, zuletzt der Mond.
func board() -> Array:
	var camp: Campaign = view.camp
	var list := camp.taken().filter(camp.is_open)
	for c in camp.contracts:
		if c["expires"] == 0 and c["done"] == 0 and (c["id"] == "moon" or camp.is_open(c)):
			list.append(c)
	return list


func step() -> void:
	var list := board()
	if list.is_empty():
		return
	var dir := int(view.pressed("down")) - int(view.pressed("up"))
	cursor = posmod(clampi(cursor, 0, list.size() - 1) + dir, list.size())
	if view.pressed("ok"):
		toggle_pin(list[cursor]["id"])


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
		return ["", "bis Sonntag, für beide offen", DIM]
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
	cursor = clampi(cursor, 0, maxi(0, list.size() - 1))
	var own := list.filter(func(c: Dictionary) -> bool: return c["expires"] > 0).size()
	var stones := list.size() - own
	var width := (ci.size.x - 2.0 * M - 8.0) / 2.0
	var weekly_rows := maxi(1, ceili(own / 2.0))
	var rows := ceili(stones / 2.0)
	var pitch := clampf((low() - DETAILS - 6.0 - TOP - 44.0) / (weekly_rows + rows), 17.0, 46.0)
	var high := pitch - (3.0 if pitch >= 19.0 else 2.0)

	var all := camp.taken().size()
	Widgets.text(ci, Vector2(M + 2, TOP + 15), "Diese Woche angenommen: %d von %d erfüllt" % [all - own, all] if all > 0 else "Diese Woche", Style.SMALL, DIM)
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
	if not list.is_empty():
		_draw_details(Rect2(M, low() - DETAILS, ci.size.x - 2.0 * M, DETAILS), list[cursor])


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
	var st = view.camp.team.station
	if st.project.is_empty():
		return "Nach dem ersten Orbit wählt ihr in der Besprechung euer erstes Bauprojekt für die Station."
	var list: Array = st.checklist(st.built())
	return "Bauprojekt %s: %d von %d Zielen erreicht. Mehr dazu im Reiter Station." % [st.PROJECTS[st.project["kind"]]["title"], list.filter(func(r: Array) -> bool: return r[3]).size(), list.size()]


func help(l: Dictionary) -> Array:
	return [[l["move"], "wählen"], [l["ok"], "im Flug anzeigen"]]
