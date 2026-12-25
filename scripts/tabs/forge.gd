extends "res://scripts/tabs/tab.gd"
## Reiter „Schmiede“: aus drei gleich seltenen Teilen wird ein besseres.

const FORGE_ROW := 64.0

var cursor := 0
var picks: Array = []               # gewählte Spezialteile


func reset() -> void:
	cursor = 0
	picks = []


func step() -> void:
	var ids: Array = view.prog.items.keys()
	picks = picks.filter(func(id: String) -> bool: return id in ids)
	if ids.is_empty():
		return
	var dir := int(view.pressed("down")) - int(view.pressed("up"))
	cursor = posmod(clampi(cursor, 0, ids.size() - 1) + dir, ids.size())
	if view.pressed("ok"):
		toggle_pick(ids[cursor])
	if view.pressed("dup"):
		forge()


func toggle_pick(id: String) -> void:
	if id in picks:
		picks.erase(id)
	elif picks.size() < 3:
		var problem: String = view.camp.forge_problem(picks + [id])
		if picks.size() < 2 and problem.begins_with("Wähle"):
			problem = ""
		if problem != "":
			hangar._say(problem, "kreuz")
			return
		picks.append(id)
	view.sound("click")


func forge() -> void:
	var problem: String = view.camp.forge_problem(picks)
	if problem != "":
		hangar._say(problem, "kreuz")
		return
	var item: Dictionary = view.camp.forge(view.player, picks)
	picks = []
	hangar.tabs["build"].slot = 0
	cursor = maxi(0, view.prog.items.size() - 1)
	view.sound("buy")
	hangar._say("Geschmiedet: %s (%s)" % [item["name"], Market.TIERS[int(item["tier"])]], "haken", 7.0)
	view.saved_state.emit()


func draw(_top: float, _bottom: float) -> void:
	var camp: Campaign = view.camp
	var items: Dictionary = view.prog.items
	var ids: Array = items.keys()
	Widgets.text(ci, Vector2(M, TOP + 14), "Drei gleich seltene Teile werden zu einem besseren. Das zuerst gewählte bestimmt die Art.", Style.SMALL, DIM)
	cursor = clampi(cursor, 0, maxi(0, ids.size() - 1))
	var rows := 5
	if ids.is_empty():
		_draw_forge_empty()
	var first := clampi(cursor - rows + 2, 0, maxi(0, ids.size() - rows))
	var scroll := 10.0 if ids.size() > rows else 0.0
	for k in mini(rows, ids.size() - first):
		var i := first + k
		var id: String = ids[i]
		var tier := int(items[id]["tier"])
		var tc := Market.TIER_COLORS[tier]
		var r := Rect2(M, TOP + 22 + k * FORGE_ROW, ci.size.x - 2.0 * M - scroll, FORGE_ROW - 4.0)
		var chosen := picks.find(id)
		Widgets.card(ci, r, i == cursor, PANEL.lerp(tc, 0.3 if chosen >= 0 else 0.1), Color(tc, 0.7))
		Art.tile(ci, Rect2(r.position + Vector2(6, 5), Vector2(50, 50)), id, view.color)
		Widgets.text(ci, r.position + Vector2(66, 17), items[id]["name"], Style.SMALL, tc)
		Widgets.para(ci, r.position + Vector2(66, 18), r.size.x - 74.0, trait_text(items[id], r.size.x - 74.0, 2), TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
		var note := Market.TIERS[tier]
		if chosen >= 0:
			note = "gewählt: %d.   %s" % [chosen + 1, note]
		elif id in view.prog.stack:
			note = "verbaut   " + note
		Widgets.text(ci, r.position + Vector2(0, 18), note, Style.SMALL, TEXT if chosen >= 0 else tc, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		hangar.hits.append([r, func() -> void:
			cursor = i
			toggle_pick(id)])
	if scroll > 0.0:
		var track := Rect2(ci.size.x - M - 4.0, TOP + 22, 4, rows * FORGE_ROW - 4.0)
		ci.draw_rect(track, PANEL)
		ci.draw_rect(Rect2(track.position + Vector2(0, track.size.y * first / ids.size()), Vector2(4, track.size.y * rows / ids.size())), DIM)

	# Drei Plätze und das Ergebnis, soweit die Regeln es festlegen
	var box := Rect2(M, low() - 100.0, ci.size.x - 2.0 * M, 100)
	Widgets.card(ci, box)
	var problem := camp.forge_problem(picks)
	for k in 3:
		var r := Rect2(box.position + Vector2(10 + k * 58.0, 10), Vector2(52, 52))
		var filled: bool = k < picks.size() and items.has(picks[k])
		Widgets.card(ci, r, false, Style.BACK, Market.TIER_COLORS[int(items[picks[k]]["tier"])] if filled else Style.DIVIDER)
		if filled:
			Art.tile(ci, r.grow(-6), picks[k], view.color)
		else:
			Widgets.text(ci, r.position + Vector2(0, 32), "%d" % (k + 1), Style.MEDIUM, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if not ids.is_empty():
		Widgets.text(ci, Vector2(box.position.x + 10.0, box.end.y - 14.0), "%d von %d Teilen" % [cursor + 1, ids.size()], Style.SMALL, DIM)
	var ax := box.position.x + 188.0
	ci.draw_line(Vector2(ax, box.position.y + 36), Vector2(ax + 16, box.position.y + 36), DIM, 2.0)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(ax + 24, box.position.y + 36), Vector2(ax + 14, box.position.y + 30), Vector2(ax + 14, box.position.y + 42)]), DIM)
	var bx := ax + 34.0
	var width := box.end.x - bx - 10.0
	var button := Rect2(bx, box.end.y - 48.0, width, 38)
	if problem == "":
		var next := int(items[picks[0]]["tier"]) + 1
		var tone := Market.TIER_COLORS[next]
		Widgets.text(ci, Vector2(bx, box.position.y + 24), "%s (%s)" % [Parts.PARTS[items[picks[0]]["base"]]["name"], Market.TIERS[next]], Style.MEDIUM, tone)
		Widgets.text(ci, Vector2(bx, box.position.y + 43), "Die Eigenschaften sind Glückssache.", Style.SMALL, DIM)
		Widgets.button(ci, hangar.hits, button, "", Style.MEDIUM, 25.0, Color(tone, 0.25), tone, forge)
		var label: String = view.labels()["dup"]
		var kw := Widgets.key_width(label) + 8.0
		var x := bx + (width - kw - Widgets.text_width("Schmieden", Style.MEDIUM)) * 0.5
		Widgets.key(ci, Vector2(x, button.position.y + 8.0), label, 1.0, Controls.on_pad(view.player))
		Widgets.text(ci, Vector2(x + kw, button.position.y + 25.0), "Schmieden", Style.MEDIUM)
	else:
		Widgets.text(ci, Vector2(bx, box.position.y + 32), "noch %d Teile" % (3 - picks.size()) if picks.size() < 2 else "noch 1 Teil", Style.SMALL, DIM)
		Widgets.button(ci, hangar.hits, button, problem, Style.SMALL, 24.0, Style.BACK, Style.DIVIDER, forge, DIM)


## Leere Schmiede: woher die Teile kommen.
func _draw_forge_empty() -> void:
	Widgets.text(ci, Vector2(0, TOP + 80), "Noch keine Spezialteile", Style.LARGE, TEXT, HORIZONTAL_ALIGNMENT_CENTER, ci.size.x)
	var ways := [["geld", "Markt", "Kauft ein Angebot der Woche."], ["bonus", "Schwere Aufträge", "Die Raute am Auftrag zeigt ein Spezialteil."], ["salvage", "Greifarm am Wrack", "Einmal je Woche liegt dort ein Fundstück."]]
	for k in 3:
		var r := Rect2(M + k * 208.0, TOP + 116, 200, 124)
		Widgets.card(ci, r)
		Symbols.draw(ci, ways[k][0], r.position + Vector2(100, 28), 14.0)
		Widgets.text(ci, r.position + Vector2(0, 66), ways[k][1], Style.SMALL, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		Widgets.para(ci, r.position + Vector2(10, 76), r.size.x - 20.0, ways[k][2], DIM, HORIZONTAL_ALIGNMENT_CENTER, 2)


func hint() -> String:
	return "Die drei Teile sind danach weg. In Bauplänen rückt das normale Teil nach."


func help(l: Dictionary) -> Array:
	return [[l["move"], "Teil"], [l["ok"], "wählen"], [l["dup"], "schmieden"]]
