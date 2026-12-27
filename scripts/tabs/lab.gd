extends "res://scripts/tabs/tab.gd"
## Reiter „Labor“: Forschung kaufen.

## Forschung nach Gruppen, erst die linke, dann die rechte Spalte.
const LAB_GROUPS := [
	[["Rampe und Geld", ["rampe", "sponsoren", "computer"]], ["Technik", ["schub", "leichtbau", "effizienz"]], ["Aufbau", ["trenner", "schirm", "duesen", "hitzeschild", "greifarm", "beine"]]],
	[["Tanks", ["tank_m", "seitentank", "tank_l", "tank_xl"]], ["Triebwerke und Booster", ["booster", "merkur", "wespe", "luna", "titan"]], ["Kopf und Nutzlast", ["sonde", "satellit", "fracht", "kapsel_l"]]],
]
## Darunter über die ganze Breite: je Richtung ein Zweig. Gesperrte bleiben sichtbar, so sieht man, was ein anderer Abend brächte.
const LAB_BRANCHES := [["forschung", "Richtung Forschung", ["prototyp", "eigenbau"]], ["industrie", "Richtung Industrie", ["serienbau", "container"]], ["menschen", "Richtung Menschen", ["bordschule", "kapsel_xl"]]]
const BRANCH_HEAD := 21.0
const BRANCH_ROW := 24.0
const LAB_SIGNS := {"prototyp": "rampe", "eigenbau": "wissen", "serienbau": "bauteile", "container": "dock", "bordschule": "tour", "rampe": "rampe", "sponsoren": "geld", "computer": "computer", "schub": "schub", "leichtbau": "gewicht", "effizienz": "effizienz"}

var cursor := 0


func reset() -> void:
	cursor = 0


func step() -> void:
	var dir := int(view.pressed("down")) - int(view.pressed("up"))
	var side := int(view.pressed("right")) - int(view.pressed("left"))
	if dir != 0 or side != 0:
		cursor = lab_move(cursor, side, dir)
	if view.pressed("ok"):
		buy(cursor)


## Forschung an dieser Stelle zu eurem Preis.
func entry(i: int) -> Dictionary:
	return view.prog.offer(Parts.RESEARCH[i])


func buy(i: int) -> void:
	var r := entry(i)
	var camp: Campaign = view.camp
	var problem: String = view.prog.research_problem(r)
	if problem != "":
		hangar._say(problem, "kreuz")
	elif camp.buy(view.player, r):
		view.sound("buy")
		hangar._say("%s erforscht!" % r["name"], "haken")
		view.saved_state.emit()
	elif camp.price(r).is_empty():
		hangar._say("Schon voll ausgebaut", "hinweis")
	else:
		var cost := camp.price(r)
		hangar._say("Nicht genug Wissen: Messgerät mitnehmen!" if view.prog.wissen < cost[1] else "Nicht genug Geld", "kreuz")


func _research_index(id: String) -> int:
	for i in Parts.RESEARCH.size():
		if Parts.RESEARCH[i]["id"] == id:
			return i
	return -1


## Einzige Quelle für Bild, Mausflächen und Bewegung im Labor: die zwei Spalten, dann das Band mit den Zweigen der Richtungen.
## Je Block Überschriften [Text, Ort, Richtung] und Zeilen aus [Forschung, Fläche]. Erledigtes steht in den Spalten als kleine
## Bilder neben der Überschrift, im Band bleibt es an seinem Platz.
func lab_layout() -> Array:
	var out: Array = []
	var width := (ci.size.x - 2.0 * M - 8.0) / 2.0
	var bottom := _band_top() - 4.0
	for side in 2:
		var x := M + side * (width + 8.0)
		var open := {}
		var count := 0
		var heads_high := 0.0
		for g in LAB_GROUPS[side]:
			open[g[0]] = g[1].map(_research_index).filter(func(i: int) -> bool: return not view.camp.price(Parts.RESEARCH[i]).is_empty())
			count += open[g[0]].size()
			heads_high += _head(open[g[0]].size() < g[1].size())
		var pitch := minf(32.0, (bottom - TOP - heads_high) / maxf(count, 1.0))
		var y := TOP
		var heads: Array = []
		var lines: Array = []
		for g in LAB_GROUPS[side]:
			var done: Array = g[1].map(_research_index).filter(func(i: int) -> bool: return not i in open[g[0]])
			heads.append([g[0], Vector2(x, y - (3.0 if done.is_empty() else 0.0)), ""])
			var chips: Array = []
			for k in done.size():
				chips.append([done[k], Rect2(x + width - (done.size() - k) * 24.0 + 1.0, y, 23, 22)])
			if not chips.is_empty():
				lines.append(chips)
			y += _head(not chips.is_empty()) - 2.0
			for i in open[g[0]]:
				lines.append([[i, Rect2(x, y, width, pitch - 2.0)]])
				y += pitch
			y += 2.0
		out.append({"heads": heads, "lines": lines})
	out.append(_band())
	return out


## Höhe einer Überschrift samt Abstand. Ohne kleine Bilder daneben reicht weniger.
static func _head(chips: bool) -> float:
	return 26.0 if chips else 21.0


func _band_top() -> float:
	return low() - 98.0 - BRANCH_HEAD - BRANCH_ROW * LAB_BRANCHES[0][2].size()


## Die Zweige nebeneinander, jede Zeile eine Forschung je Richtung.
func _band() -> Dictionary:
	var wide := (ci.size.x - 2.0 * M + 8.0) / LAB_BRANCHES.size()
	var y := _band_top()
	var heads: Array = []
	var lines: Array = LAB_BRANCHES[0][2].map(func(_id: String) -> Array: return [])
	for k in LAB_BRANCHES.size():
		var x := M + k * wide
		heads.append([LAB_BRANCHES[k][1], Vector2(x, y), LAB_BRANCHES[k][0]])
		for n in lines.size():
			lines[n].append([_research_index(LAB_BRANCHES[k][2][n]), Rect2(x, y + BRANCH_HEAD + n * BRANCH_ROW, wide - 8.0, BRANCH_ROW - 2.0)])
	return {"heads": heads, "lines": lines}


## Hoch und runter durch eine Spalte, dann ins Band darunter und von dort wieder nach oben. Links und rechts zum Nachbarn auf gleicher Höhe.
func lab_move(from: int, dx: int, dy: int) -> int:
	var blocks := lab_layout()
	for b in blocks.size():
		var lines: Array = blocks[b]["lines"]
		for n in lines.size():
			for k in lines[n].size():
				if lines[n][k][0] != from:
					continue
				if dy != 0:
					if n + dy >= 0 and n + dy < lines.size():
						return lines[n + dy][mini(k, lines[n + dy].size() - 1)][0]
					return _leave(blocks, b, lines[n][k][1].get_center().x, dy)
				if k + dx >= 0 and k + dx < lines[n].size():
					return lines[n][k + dx][0]
				if b == 2:
					return lines[n][posmod(k + dx, lines[n].size())][0]
				var y: float = lines[n][k][1].get_center().y
				var best: Array = blocks[1 - b]["lines"].reduce(func(a: Array, line: Array) -> Array: return line if absf(line[0][1].get_center().y - y) < absf(a[0][1].get_center().y - y) else a)
				return best[0 if dx > 0 else -1][0]
	return from


## Über den Rand eines Blocks hinaus: aus den Spalten ins Band, aus dem Band in die Spalte an dieser Stelle.
func _leave(blocks: Array, b: int, x: float, dy: int) -> int:
	var to: Array = blocks[2 if b < 2 else int(x > ci.size.x * 0.5)]["lines"]
	var line: Array = to[0 if dy > 0 else -1]
	return line.reduce(func(a: Array, e: Array) -> Array: return e if absf(e[1].get_center().x - x) < absf(a[1].get_center().x - x) else a)[0]


func _research_sign(id: String, r: Rect2, bright: bool) -> void:
	if LAB_SIGNS.has(id):
		Symbols.draw(ci, LAB_SIGNS[id], r.get_center(), minf(r.size.x, r.size.y) * 0.4, TEXT if bright else DIM)
	else:
		Art.tile(ci, r, id, view.color)
		if not bright:
			ci.draw_rect(r, Color(PANEL, 0.5))


func _in_reach(price: Array) -> bool:
	return view.prog.money >= price[0] and view.prog.wissen >= price[1]


func draw(_top: float, _bottom: float) -> void:
	var camp: Campaign = view.camp
	var pick := func(i: int) -> void:
		if cursor == i:
			buy(i)
		cursor = i
	var blocks := lab_layout()
	for column in blocks.slice(0, 2):
		for h in column["heads"]:
			Widgets.text(ci, h[1] + Vector2(2, 17), h[0], Style.SMALL, DIM)
		for line in column["lines"]:
			for e in line:
				var i: int = e[0]
				var r := entry(i)
				var rect: Rect2 = e[1]
				var price := camp.price(r)
				var chosen := i == cursor
				hangar.hits.append([rect, pick.bind(i)])
				if price.is_empty():
					Widgets.card(ci, rect, chosen, Style.BACK)
					_research_sign(r["id"], rect.grow(-3.0), false)
					Symbols.draw(ci, "haken", rect.end - Vector2(6, 6), 4.0, GOOD)
					continue
				var can := _in_reach(price)
				Widgets.card(ci, rect, chosen, Style.SELECTED if can else PANEL, Style.DIM if can else Style.DIVIDER)
				var y := rect.get_center().y + 5.0
				_research_sign(r["id"], Rect2(rect.position + Vector2(4, 2), Vector2(22, rect.size.y - 4.0)), can)
				var label: String = r["name"].replace("Triebwerk ", "").replace("-Paar", "")
				var x := rect.position.x + 32.0
				Widgets.text(ci, Vector2(x, y), label, Style.SMALL, TEXT if can else DIM)
				x += Widgets.text_width(label, Style.SMALL) + 8.0
				if r["costs"].size() > 1:
					x += Widgets.pips(ci, Vector2(x, y - 10.0), view.prog.level(r["id"]), r["costs"].size(), TEXT if can else DIM) + 5.0
				Widgets.cost(ci, rect.end.x - 6.0, y, price, Style.SMALL, TEXT if can else DIM, can)
				hangar.mark(r["id"], rect)
	_draw_band(blocks[2], pick)

	var left := Parts.RESEARCH.filter(func(e: Dictionary) -> bool: return not camp.price(e).is_empty())
	if left.all(func(e: Dictionary) -> bool: return view.prog.research_problem(e) != ""):
		Widgets.text(ci, Vector2(0, TOP + 190), "Alles erforscht" if left.is_empty() else "Alles Offene ist erforscht", Style.LARGE, TEXT, HORIZONTAL_ALIGNMENT_CENTER, ci.size.x)

	# Beschreibung direkt unter der Auswahl
	var r := entry(cursor)
	var problem: String = view.prog.research_problem(r)
	var lv: int = view.prog.level(r["id"])
	var price := camp.price(r)
	var box := Rect2(M, low() - 90.0, ci.size.x - 2.0 * M, 90)
	Widgets.card(ci, box)
	_research_sign(r["id"], Rect2(box.position + Vector2(10, 12), Vector2(64, 66)), true)
	var at := box.position + Vector2(86, 24)
	Widgets.text(ci, at, r["name"], Style.MEDIUM)
	if r["costs"].size() > 1:
		at.x += Widgets.text_width(r["name"], Style.MEDIUM) + 14.0
		at.x += Widgets.pips(ci, at - Vector2(0, 11), lv, r["costs"].size()) + 4.0
		Widgets.text(ci, at, "%d/%d" % [lv, r["costs"].size()], Style.SMALL, DIM)
	if price.is_empty():
		Widgets.value(ci, box.end.x - 12.0 - Widgets.value_width("erledigt"), box.position.y + 23.0, "haken", "erledigt", Style.SMALL, TEXT, GOOD)
	elif problem != "":
		Widgets.value(ci, box.end.x - 12.0 - Widgets.value_width(problem), box.position.y + 23.0, "schloss", problem, Style.SMALL, TEXT, TEXT)
	else:
		Widgets.cost(ci, box.end.x - 12.0, box.position.y + 24.0, price, Style.MEDIUM, TEXT if _in_reach(price) else DIM, _in_reach(price))
	Widgets.para(ci, box.position + Vector2(86, 32), box.size.x - 98.0, r["desc"], TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)


## Das Band der Richtungen. Offene Zweige sehen aus wie die übrige Forschung, gesperrte sind dunkel und tragen ein Schloss.
func _draw_band(band: Dictionary, pick: Callable) -> void:
	var camp: Campaign = view.camp
	var open: Array = view.prog.branches()
	for h in band["heads"]:
		var on: bool = h[2] in open
		Widgets.text(ci, h[1] + Vector2(2, 15), h[0], Style.SMALL, TEXT if on else DIM)
	for line in band["lines"]:
		for e in line:
			var r := entry(e[0])
			var rect: Rect2 = e[1]
			var price := camp.price(r)
			var locked: bool = view.prog.research_problem(r) != ""
			var can := not locked and not price.is_empty() and _in_reach(price)
			var y := rect.get_center().y + 5.0
			hangar.hits.append([rect, pick.bind(e[0])])
			Widgets.card(ci, rect, e[0] == cursor, Style.SELECTED if can else (Style.BACK if locked or price.is_empty() else PANEL), Style.DIM if can else Style.DIVIDER)
			if price.is_empty():
				Symbols.draw(ci, "haken", Vector2(rect.position.x + 13.0, rect.get_center().y), 5.0, GOOD)
			elif locked:
				Symbols.draw(ci, "schloss", Vector2(rect.position.x + 13.0, rect.get_center().y), 6.0, DIM)
			else:
				_research_sign(r["id"], Rect2(rect.position + Vector2(3, 2), Vector2(20, rect.size.y - 4.0)), can)
			var end := rect.end.x - 6.0
			if not price.is_empty():
				end = Widgets.cost(ci, end, y, price, Style.SMALL, TEXT if can else DIM, can) - 4.0
			Widgets.slim(ci, Vector2(rect.position.x + 26.0, y), r["name"], Style.SMALL, TEXT if can or price.is_empty() else DIM, end - rect.position.x - 26.0)
			hangar.mark(r["id"], rect)


func hint() -> String:
	var prog: Progress = view.prog
	return "Deine Flüge: %d   Rekordhöhe: %s   Satelliten: %d, im Netz: %d (+%d € je Woche)" % [prog.flights, view.dist(prog.best_alt), prog.sats, prog.sats_in_net(), prog.weekly_sat_income()]


func help(l: Dictionary) -> Array:
	return [[l["move"], "wählen"], [l["ok"], "erforschen"]]
