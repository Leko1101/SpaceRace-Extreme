extends "res://scripts/tabs/tab.gd"
## Reiter „Labor“: Forschung kaufen.

## Forschung nach Gruppen, erst die linke, dann die rechte Spalte.
const LAB_GROUPS := [
	[["Rampe und Geld", ["rampe", "sponsoren", "computer"]], ["Technik", ["schub", "leichtbau", "effizienz"]], ["Aufbau", ["trenner", "schirm", "duesen", "hitzeschild", "greifarm", "beine"]]],
	[["Tanks", ["tank_m", "seitentank", "tank_l", "tank_xl"]], ["Triebwerke und Booster", ["booster", "merkur", "wespe", "luna", "titan"]], ["Kopf und Nutzlast", ["sonde", "satellit", "fracht", "kapsel_l"]]],
]
const LAB_SIGNS := {"rampe": "rampe", "sponsoren": "geld", "computer": "computer", "schub": "schub", "leichtbau": "gewicht", "effizienz": "effizienz"}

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


func buy(i: int) -> void:
	var r: Dictionary = Parts.RESEARCH[i]
	var camp: Campaign = view.camp
	if camp.buy(view.player, r):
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


## Einzige Quelle für Bild, Mausflächen und Bewegung im Labor. Je Spalte: Überschriften und Zeilen aus [Forschung, Fläche].
## Erledigtes steht als kleine Bilder neben der Überschrift.
func lab_layout() -> Array:
	var out: Array = []
	var width := (ci.size.x - 2.0 * M - 8.0) / 2.0
	for side in 2:
		var x := M + side * (width + 8.0)
		var open := {}
		var count := 0
		for g in LAB_GROUPS[side]:
			open[g[0]] = g[1].map(_research_index).filter(func(i: int) -> bool: return not view.camp.price(Parts.RESEARCH[i]).is_empty())
			count += open[g[0]].size()
		var pitch := minf(32.0, (low() - 98.0 - TOP - 26.0 * LAB_GROUPS[side].size()) / maxf(count, 1.0))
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
	for column in lab_layout():
		for h in column["heads"]:
			Widgets.text(ci, h[1] + Vector2(2, 17), h[0], Style.SMALL, DIM)
		for line in column["lines"]:
			for e in line:
				var i: int = e[0]
				var r: Dictionary = Parts.RESEARCH[i]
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

	if Parts.RESEARCH.all(func(e: Dictionary) -> bool: return camp.price(e).is_empty()):
		Widgets.text(ci, Vector2(0, TOP + 190), "Alles erforscht", Style.LARGE, TEXT, HORIZONTAL_ALIGNMENT_CENTER, ci.size.x)

	# Beschreibung direkt unter der Auswahl
	var r: Dictionary = Parts.RESEARCH[cursor]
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
	else:
		Widgets.cost(ci, box.end.x - 12.0, box.position.y + 24.0, price, Style.MEDIUM, TEXT if _in_reach(price) else DIM, _in_reach(price))
	Widgets.para(ci, box.position + Vector2(86, 32), box.size.x - 98.0, r["desc"], TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)


func hint() -> String:
	var prog: Progress = view.prog
	return "Deine Flüge: %d   Rekordhöhe: %s   Satelliten: %d, im Netz: %d (+%d € je Woche)" % [prog.flights, view.dist(prog.best_alt), prog.sats, prog.sats_in_net(), prog.weekly_sat_income()]


func help(l: Dictionary) -> Array:
	return [[l["move"], "wählen"], [l["ok"], "erforschen"]]
