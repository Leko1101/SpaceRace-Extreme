extends "res://scripts/tabs/tab.gd"
## Reiter „Werkstatt“: Teile wählen, stapeln und starten.

## Marken der Reichweite: nötiges Δv in m/s
const REACH := [[1700.0, "Orbit", "für den Orbit"], [2000.0, "Station", "bis zur Station"], [2500.0, "Mond", "bis zum Mond"]]

const HEAD := 15.0                  # Platz für den Namen über jeder Gruppe
const SPACE := 3.0                  # Abstand unter den Teilen
const INFO := 91.0                  # Name, Werte und drei Zeilen zum gewählten Teil

var in_palette := true
var on_launch := true               # der Knopf STARTEN ist gewählt
var row := 0
var col := 0
var slot := 3                       # gewähltes Teil in der Rakete
var grabbed := false
var heads: Array = []               # gezeichnete Gruppennamen: [Text, Rect2], für den Test
var tiles := {}                     # gezeichnete Teile: Kennung -> Rect2, für den Test


func reset() -> void:
	in_palette = true
	on_launch = true
	row = 0
	col = 0
	slot = 3
	grabbed = false


func leave() -> void:
	grabbed = false


func palette_rows() -> Array:
	# Die Reisekapsel erscheint erst mit ihrer Forschung, vorher steht sie nur im Labor. Das Triebwerk Nova bringt erst die Raumwerft.
	var rows: Array = Parts.PALETTE.map(func(g: Array) -> Array: return [g[0], g[1].filter(func(id: String) -> bool: return not id in ["kapsel_xl", "testtriebwerk"] or view.prog.has_part(id))])
	# Fertige Module aller Projekte stehen vor den Spezialteilen, beide gibt es nur einmal.
	var items: Array = []
	for p in view.camp.team.projects.values():
		items.append_array(p.ready_modules())
	items.append_array(view.prog.items.keys())
	if not items.is_empty():
		rows.append(["Spezialteile", items])
	return rows


func step() -> void:
	var prog: Progress = view.prog
	var stack: Array = prog.stack
	var dir := int(view.pressed("slot_next")) - int(view.pressed("slot_prev"))
	if dir != 0:
		prog.slot = posmod(prog.slot + dir, Progress.BLUEPRINTS)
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
			hangar.try_launch()
		elif view.pressed("dup") and has_fuel():
			switch_fuel()
		elif view.pressed("remove") and has_yard():
			switch_yard()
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


## Gibt es Mondtreibstoff für den nächsten Start? Ausschalten geht immer, auch wenn der andere den letzten genommen hat.
func has_fuel() -> bool:
	return Goods.trade(view.camp) and (view.prog.moon_fuel or view.camp.team.goods["treibstoff"] > 0)


func switch_fuel() -> void:
	view.prog.moon_fuel = not view.prog.moon_fuel
	view.sound("click")


## Gibt es die Wahl zwischen Boden und Raumwerft? Erst, wenn die Werft fertig ist.
func has_yard() -> bool:
	return view.school == null and view.camp.team.projects["shipyard"].done()


## Nächster Start von der Raumwerft oder vom Boden. Geht es nicht, sagt eine Meldung den Grund. Zurück zum Boden geht immer.
func switch_yard() -> void:
	var problem: String = view.camp.team.projects["shipyard"].orbit_start_problem(view.camp)
	if not view.prog.from_yard and problem != "":
		hangar._say(problem, "kreuz")
		return
	view.prog.from_yard = not view.prog.from_yard
	view.sound("click")


func add_part(id: String) -> void:
	var prog: Progress = view.prog
	var stack: Array = prog.stack
	if not prog.has_part(id):
		hangar._say("%s zuerst im Labor erforschen" % Parts.part(id)["name"], "kreuz")
		return
	if stack.size() >= Progress.MAX_SLOTS and Parts.part(id)["kind"] != "capsule":
		hangar._say("Die Rakete ist voll", "kreuz")
		return
	if Parts.special.has(id) and id in stack:
		hangar._say("Dieses Teil gibt es nur einmal", "kreuz")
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


func draw(_top: float, _bottom: float) -> void:
	var prog: Progress = view.prog
	var stack: Array = prog.stack
	slot = clampi(slot, 0, stack.size() - 1)
	var bottom := low()
	var stats := Parts.stage_stats(stack, prog.ship_levels())
	# Schalter stehen über dem Startknopf, jeder nimmt der Rampe eine Zeile
	var row_y := bottom - 80.0
	if has_yard():
		_draw_yard(Rect2(M, row_y, 248, 27))
		row_y -= 32.0
	if has_fuel():
		_draw_fuel(Rect2(M, row_y, 248, 27))
		row_y -= 32.0
	_draw_pad(Rect2(M, TOP, 248, row_y + 26.0 - TOP), prog, stats[0]["mass"])
	_draw_launch(Rect2(M, bottom - 48.0, 248, 48))

	# Teileauswahl: je Zeile eine Gruppe mit ihrem Namen darüber, alle Teile auf einen Blick
	var rows := palette_rows()
	var px := 272.0
	var tile := (ci.size.x - M - px + 4.0) / 6.0
	var info := bottom - 78.0 - INFO
	var pitch := (info - TOP) / rows.size()
	var described: String = stack[slot] if not in_palette and not on_launch else ""
	heads.clear()
	tiles.clear()
	for ry in rows.size():
		var ids: Array = rows[ry][1]
		var offset := maxi(0, col - 5) if ry == row and in_palette else 0
		var y := TOP + ry * pitch
		var head := Rect2(px, y, ci.size.x - M - px, HEAD)
		heads.append([Widgets.fit(rows[ry][0], Style.SMALL, head.size.x), head])
		Widgets.text(ci, Vector2(px, y + 12.0), heads[-1][0], Style.SMALL, TEXT if ry == row and in_palette and not on_launch else DIM)
		for cx in mini(6, ids.size() - offset):
			var id: String = ids[cx + offset]
			var r := Rect2(px + cx * tile, y + HEAD, tile - 4, pitch - HEAD - SPACE)
			var chosen := in_palette and not on_launch and ry == row and cx + offset == col
			if chosen:
				described = id
			_draw_tile(r, id, chosen, prog)
			tiles[id] = r
			hangar.mark(id, r)
			hangar.hits.append([r, func() -> void: row = ry; col = cx + offset; in_palette = true; add_part(id)])
		if ids.size() > offset + 6:
			Widgets.text(ci, Vector2(ci.size.x - M + 1.0, y + (HEAD + pitch) * 0.5 + 4.0), "›", Style.SMALL)
	_draw_part_info(Rect2(px, info, ci.size.x - M - px, INFO), described, prog)
	_draw_reach(Rect2(px, bottom - 78.0, ci.size.x - M - px, 78), stats, view.camp.launch_problem(view.player) == "")


func _draw_tile(r: Rect2, id: String, chosen: bool, prog: Progress) -> void:
	var have := prog.has_part(id)
	var tier: int = Parts.part(id).get("tier", 0)
	var used: bool = Parts.special.has(id) and id in prog.stack
	Widgets.card(ci, r, chosen, PANEL if have else Style.BACK, Market.TIER_COLORS[tier] if tier > 0 else Style.DIVIDER)
	Art.tile(ci, Rect2(r.position + Vector2(5, 3), Vector2(r.size.x - 10.0, r.size.y - 21.0)), id, view.color)
	if not have or used:
		ci.draw_rect(r.grow(-2.0), Color(Style.BACK, 0.68))
	Widgets.text(ci, Vector2(r.position.x, r.end.y - 5.0), Widgets.fit(short_name(id), Style.SMALL, r.size.x - 2.0), Style.SMALL, TEXT if have and not used else DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if not have:
		Symbols.draw(ci, "schloss", r.position + Vector2(r.size.x - 11.0, 12), 7.0)
	elif used:
		Symbols.draw(ci, "haken", r.position + Vector2(r.size.x - 11.0, 11), 6.0, GOOD)


## Startrampe mit der Rakete, davor der Stapel. Die Rampe ist zugleich die Waage.
func _draw_pad(r: Rect2, prog: Progress, mass: float) -> void:
	var stack: Array = prog.stack
	var segs := Parts.build_segments(stack, prog.levels)
	var space := prog.from_yard          # an der Werft gibt es weder Turm noch Waage
	var over := not space and mass > prog.pad_limit() + 0.0001
	var ground := r.end.y - 44.0
	var high := Style.SKY.darkened(0.62) if not space else Style.BACK
	var low := Style.SKY.darkened(0.3 if not space else 0.72)
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, ground), Vector2(r.position.x, ground)]), PackedColorArray([high, high, low, low]))
	var left := Rect2(r.position + Vector2(0, 28), Vector2(114, ground - r.position.y - 28.0))
	var base := Vector2(left.get_center().x + 6.0, ground)
	# Turm wie im Flug
	for k in 0 if space else 2:
		ci.draw_rect(Rect2(left.position.x + 4.0 + 12.0 * k, left.position.y + 12.0, 3, left.size.y - 12.0), Color("b04a3a"))
	for k in 0 if space else int(left.size.y / 24.0):
		ci.draw_line(Vector2(left.position.x + 5.0, ground - k * 24.0), Vector2(left.position.x + 18.0, ground - (k + 1) * 24.0), Color("8f3a2d"), 1.5)
	var tall := Parts.total_height(segs)
	var s := minf(minf((left.size.y - 10.0) / maxf(tall, 1.0), 88.0 / (2.0 * Art.half_width(segs))), 56.0)
	var c := Vector2(base.x + 4.0, ground - tall * s * 0.5)
	Art.outline(ci, c, 0.0, s, segs, 0.0, Style.BACK)
	Art.rocket(ci, c, 0.0, s, segs, 0.0, 0.0, view.color)

	# Waage
	var tone := BAD if over else TEXT
	ci.draw_rect(Rect2(r.position.x, ground, r.size.x, 44), Color("8a8f99").darkened(0.62) if not over else Style.EVENTS["sturm"])
	ci.draw_rect(Rect2(r.position.x, ground, r.size.x, 4), Color("8a8f99") if not over else BAD)
	Widgets.value(ci, r.position.x + 8.0, ground + 24.0, "gewicht", "%.2f / %d t" % [mass, int(prog.pad_limit())] if not space else "%.2f t" % mass, Style.MEDIUM, TEXT, tone)
	if over:
		Symbols.draw(ci, "warnung", Vector2(r.end.x - 84.0, ground + 18.0), 8.0, BAD)
		Widgets.text(ci, Vector2(r.end.x - 72.0, ground + 23.0), "zu schwer", Style.SMALL)
	if space:
		Widgets.text(ci, Vector2(r.position.x, ground + 24.0), "schon im Orbit", Style.SMALL, GOOD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0)
	else:
		Widgets.bar(ci, Rect2(r.position.x + 8.0, ground + 32.0, r.size.x - 16.0, 6), mass / prog.pad_limit(), tone)

	# Baupläne
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 28)), Style.FIELD)
	Widgets.text(ci, r.position + Vector2(0, 20), "Bauplan %d/%d" % [prog.slot + 1, Progress.BLUEPRINTS], Style.SMALL, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	for side in 2:
		var x := r.position.x + (16.0 if side == 0 else r.size.x - 16.0)
		var d := -5.0 if side == 0 else 5.0
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x + d, r.position.y + 14), Vector2(x - d, r.position.y + 7), Vector2(x - d, r.position.y + 21)]), TEXT)
		hangar.hits.append([Rect2(r.position + Vector2(side * r.size.x * 0.5, 0), Vector2(r.size.x * 0.5, 28)), func() -> void:
			prog.slot = posmod(prog.slot + (1 if side == 1 else -1), Progress.BLUEPRINTS)])

	hangar.mark("bauplan", Rect2(r.position, Vector2(r.size.x, 28)))

	# Stapel
	var list := Rect2(left.end.x + 2.0, r.position.y + 28.0, r.end.x - left.end.x - 2.0, ground - r.position.y - 28.0)
	ci.draw_rect(list, Style.FIELD)
	var pitch := minf(24.0, (list.size.y - 4.0) / stack.size())
	var spans := Art.spans(stack)
	for i in stack.size():
		var p := Parts.part(stack[i])
		var rr := Rect2(list.position.x + 2.0, list.position.y + 2.0 + i * pitch, list.size.x - 4.0, pitch - 1.0)
		var tier: int = p.get("tier", 0)
		var selected := i == slot and not on_launch
		if selected:
			ci.draw_rect(rr, Color(view.color, 0.6 if grabbed else 0.25))
			ci.draw_rect(rr.grow(-0.5), Color.WHITE if not in_palette else view.color, false, 2.0 if grabbed else 1.0)
			# Klammer an der Rakete zeigt, welches Teil gemeint ist
			var x := c.x + Art.half_width(segs) * s + 5.0
			var a: float = c.y - tall * s * 0.5 + spans[i][0] * s
			var b: float = c.y - tall * s * 0.5 + spans[i][1] * s
			b = maxf(b, a + 8.0)
			ci.draw_polyline(PackedVector2Array([Vector2(x - 4, a), Vector2(x, a), Vector2(x, b), Vector2(x - 4, b)]), Color.WHITE, 2.0)
			ci.draw_line(Vector2(x, (a + b) * 0.5), Vector2(rr.position.x, rr.get_center().y), Color(1, 1, 1, 0.7), 1.0)
		if p["kind"] == "decoupler":
			ci.draw_line(rr.position, rr.position + Vector2(rr.size.x, 0), GOLD, 2.0)
		var y := rr.get_center().y + 5.0
		Art.tile(ci, Rect2(rr.position + Vector2(2, 1), Vector2(18, rr.size.y - 2.0)), stack[i], view.color)
		Widgets.text(ci, Vector2(rr.position.x + 23.0, y), Widgets.fit(short_name(stack[i]), Style.SMALL, rr.size.x - 72.0), Style.SMALL, Market.TIER_COLORS[tier] if tier > 0 else TEXT)
		Widgets.text(ci, Vector2(rr.position.x, y), "%.2f t" % (p["mass"] + p.get("fuel", 0.0)), Style.SMALL, TEXT if selected else DIM, HORIZONTAL_ALIGNMENT_RIGHT, rr.size.x - 4.0)
		hangar.hits.append([rr, func() -> void: slot = i; in_palette = false, remove_part.bind(i)])


## Schalter über dem Startknopf: Der nächste Flug tankt ein Stück Treibstoff vom Mond.
func _draw_fuel(r: Rect2) -> void:
	var left := str(view.camp.team.goods["treibstoff"])
	_draw_switch(r, view.prog.moon_fuel, ("Fusionstreibstoff +%d %%" if Goods.Fusion.left(view.camp.team) > 0 else "Mondtreibstoff +%d %%") % roundi(view.prog.fuel_bonus() * 100.0), switch_fuel)
	Widgets.value(ci, r.end.x - 7.0 - Widgets.value_width(left), r.position.y + 19.0, "treibstoff", left)


## Der nächste Flug beginnt an der Raumwerft. Ist ihr Start für diese Woche weg, steht das da.
func _draw_yard(r: Rect2) -> void:
	var free: bool = view.camp.team.projects["shipyard"].orbit_start_problem(view.camp) == ""
	_draw_switch(r, view.prog.from_yard, "Start von der Raumwerft", switch_yard, free)
	if not free:
		Symbols.draw(ci, "kreuz", Vector2(r.end.x - 14.0, r.get_center().y), 5.0, DIM)


func _draw_switch(r: Rect2, on: bool, words: String, flip: Callable, free := true) -> void:
	Widgets.card(ci, r, on, Color(GOLD, 0.18) if on else PANEL, GOLD if on else Style.DIVIDER)
	var box := Rect2(r.position + Vector2(7, 7), Vector2(13, 13))
	ci.draw_rect(box, GOLD if on else DIM, false, 1.5)
	if on:
		Symbols.draw(ci, "haken", box.get_center(), 5.0, GOLD)
	Widgets.text(ci, r.position + Vector2(27, 19), words, Style.SMALL, TEXT if free or on else DIM)
	hangar.hits.append([r, flip])


func _draw_launch(r: Rect2) -> void:
	var l: Dictionary = view.labels()
	var waiting: bool = view.camp.starts_left(view.player) <= 0
	var ship: bool = view.may_fly_ship()
	var problem: String = view.camp.launch_problem(view.player) if not ship else ""
	var tone := BAD if problem != "" else (GOLD if waiting else GOOD)
	ci.draw_rect(r, Color(tone, 0.25))
	ci.draw_rect(r.grow(-1.0), Color.WHITE if on_launch else tone, false, 3.0 if on_launch else 1.5)
	if problem != "":
		Symbols.draw(ci, "kreuz", r.position + Vector2(20, r.size.y * 0.5), 8.0, BAD)
		var h := 20.0 * mini(2, Widgets.para_lines(problem, r.size.x - 48.0))
		Widgets.para(ci, r.position + Vector2(38, (r.size.y - h) * 0.5), r.size.x - 48.0, problem, TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
	else:
		var word := "ABFLUG" if ship else ("ÜBEN" if waiting else "STARTEN")
		var label: String = l["ok"] if on_launch else l["start"]
		var w := Widgets.text_width(word, Style.LARGE)
		var kw := Widgets.key_width(label) + 10.0 if label != "" else 0.0
		var x := r.position.x + (r.size.x - w - kw) * 0.5
		if label != "":
			Widgets.key(ci, Vector2(x, r.position.y + 13.0), label, 1.0, Controls.on_pad(view.player))
		elif not on_launch:
			# Ohne eigene Taste: ganz nach unten gehen
			Widgets.text(ci, r.position + Vector2(0, 41), "ganz nach unten", Style.SMALL, TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		Widgets.text(ci, Vector2(x + kw, r.position.y + (33.0 if label != "" else 24.0)), word, Style.LARGE)
	hangar.hits.append([r, hangar.try_launch])
	hangar.mark("start", r)


func _draw_part_info(r: Rect2, id: String, prog: Progress) -> void:
	if id == "":
		return
	var p := Parts.part(id)
	var tier: int = p.get("tier", 0)
	var info: String = Parts.info(id if Parts.PARTS.has(id) else Parts.base_of(id))
	# Erste Zeile: Name und Werte, darunter was das Teil kann
	var numbers: Array = [["gewicht", "%.2f t" % (p["mass"] + p.get("fuel", 0.0))]]
	if p.has("thrust"):
		numbers.append(["schub", "%d kN" % int(p["thrust"])])
		numbers.append(["effizienz", "%d m/s" % int(p["ve"])])
	if p.has("fuel"):
		numbers.append(["treibstoff", "%.2f t" % p["fuel"]])
	var title: String = p["name"].replace(" (Vakuum)", "")
	var y := r.position.y + 15.0
	Widgets.text(ci, Vector2(r.position.x, y), title, Style.SMALL, Market.TIER_COLORS[tier] if tier > 0 else TEXT)
	if tier > 0:
		Widgets.text(ci, Vector2(r.position.x, y), Market.TIERS[tier], Style.SMALL, Market.TIER_COLORS[tier], HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
	elif not prog.has_part(id):
		Widgets.value(ci, r.end.x - Widgets.value_width("im Labor"), y, "schloss", "im Labor", Style.SMALL, DIM)
	var x := r.position.x
	for n in numbers:
		x += Widgets.value(ci, x, y + 18.0, n[0], n[1], Style.SMALL, DIM, DIM) + 14.0
	if tier > 0:
		var traits := trait_text({"traits": p["traits"]}, r.size.x, 3)
		info = traits if Widgets.para_lines(traits + " · " + info, r.size.x) > 3 else traits + " · " + info
	Widgets.para(ci, r.position + Vector2(0, 37), r.size.x, info, TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3)


## Δv als Reichweite: Marken aus den bekannten Richtwerten, jede Stufe ein Abschnitt.
func _draw_reach(r: Rect2, stats: Array, ready: bool) -> void:
	var own := 0.0
	for st in stats:
		own += st["dv"]
	# Wer an der Werft beginnt, hat den Weg dorthin schon hinter sich
	var ahead: float = REACH[1][0] if view.prog.from_yard else 0.0
	var total := own + ahead
	var words := "Noch %d m/s bis zum Orbit" % ceili(REACH[0][0] - total)
	for m in REACH:
		if total >= m[0]:
			words = "Reicht " + m[2] if ready else "Würde reichen: " + m[1]
	Widgets.value(ci, r.position.x, r.position.y + 14.0, "dv", "Δv %d m/s" % int(own), Style.MEDIUM)
	Widgets.text(ci, Vector2(r.position.x, r.position.y + 14.0), words, Style.SMALL, TEXT if ready else DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
	var full := 3000.0
	var b := Rect2(r.position.x, r.position.y + 22.0, r.size.x, 10)
	ci.draw_rect(b, Color(1, 1, 1, 0.16))
	var x: float = b.position.x + b.size.x * ahead / full
	if ahead > 0.0:
		ci.draw_rect(Rect2(b.position, Vector2(x - b.position.x - 1.0, b.size.y)), Color(GOOD, 0.45))
	for i in stats.size():
		var w: float = minf(b.size.x * stats[i]["dv"] / full, b.end.x - x)
		ci.draw_rect(Rect2(x, b.position.y, maxf(w - 1.0, 0.0), b.size.y), TEXT.darkened(0.12 * (i % 2)))
		x += w
	if view.prog.moon_fuel:
		# Was der Mondtreibstoff dazu bringt, steht golden am Ende
		var plain: float = Parts.stage_stats(view.prog.stack, view.prog.levels).reduce(func(sum: float, st: Dictionary) -> float: return sum + st["dv"], ahead)
		var from: float = minf(plain / full, 1.0) * b.size.x
		ci.draw_rect(Rect2(b.position.x + from, b.position.y, minf(total / full, 1.0) * b.size.x - from, b.size.y), GOLD)
	for m in REACH:
		var mx: float = b.position.x + b.size.x * m[0] / full
		var got: bool = total >= m[0]
		ci.draw_line(Vector2(mx, b.position.y - 3.0), Vector2(mx, b.end.y + 3.0), Style.BACK, 4.0)
		ci.draw_line(Vector2(mx, b.position.y - 3.0), Vector2(mx, b.end.y + 3.0), GOOD if got else DIM, 2.0)
		var tw := Widgets.text_width(m[1], Style.SMALL)
		var tx: float = {"Orbit": mx - tw, "Station": mx - tw * 0.5 + 6.0, "Mond": mx - 4.0}[m[1]]
		Widgets.text(ci, Vector2(minf(tx, r.end.x - tw), b.end.y + 16.0), m[1], Style.SMALL, TEXT if got else DIM)
	x = r.position.x
	Widgets.text(ci, Vector2(x, r.end.y - 4.0), "Stufen", Style.SMALL, DIM)
	x += 54.0
	for i in mini(3, stats.size()):
		var weak: bool = stats[i]["twr"] < (1.05 if i == 0 and ahead == 0.0 else 0.4)
		# Je weniger Stufen, desto mehr steht ausgeschrieben da.
		var s := ("%d: %d m/s" if stats.size() < 3 else "%d: %d") % [i + 1, int(stats[i]["dv"])] + (", Schub/Gewicht" if stats.size() == 1 else "")
		Widgets.text(ci, Vector2(x, r.end.y - 4.0), s, Style.SMALL, DIM)
		x += Widgets.text_width(s, Style.SMALL) + 6.0
		x += 12.0 + Widgets.value(ci, x, r.end.y - 4.0, "warnung" if weak else "schub", "%.1f" % stats[i]["twr"], Style.SMALL, BAD if weak else DIM, BAD if weak else DIM)


func hint() -> String:
	var prog: Progress = view.prog
	var out: Array = []
	if view.camp.starts_left(view.player) <= 0:
		out.append("Üben ist kostenlos und zählt nicht.")
	if prog.levels.get("montag", 0) > 0 and prog.stack.any(func(id: String) -> bool: return Parts.part(id).has("monday")):
		out.append("Heute ist Montag: euer Montagsmodell hat weniger Schub.")
	if out.is_empty() and not on_launch:
		return "Links steht der Stapel, dort lassen sich Teile verschieben. Unter allem kommt der Startknopf." if in_palette else "Rechts geht es zur Teileauswahl. Unter dem Stapel kommt der Startknopf."
	return " ".join(out)


func help(l: Dictionary) -> Array:
	var out: Array = []
	if on_launch:
		out = [[l["ok"], "Start"], [l["move"], "umbauen"]] + ([[l["dup"], "Mondtreibstoff"]] if has_fuel() else []) + ([[l["remove"], "Boden/Werft"]] if has_yard() else [])
	elif in_palette:
		out = [[l["move"], "wählen"], [l["ok"], "anbauen"], [l["remove"], "entfernen"]]
	else:
		out = [[l["ok"], "ablegen" if grabbed else "verschieben"], [l["remove"], "entfernen"], [l["dup"], "doppeln"]]
	out.append([l["slot"], "Bauplan"])
	return out
