extends RefCounted
## Reiter „Station“: Grundriss einzeichnen, Wirkung sehen, Module bauen, benennen und Frachtlinien einrichten.
##
## Der Bauplatz gehört beiden, jeder hat nur seinen eigenen Zeiger. mode sagt, was OK gerade tut:
## raster (Feld wählen), menue (Knöpfe zum Feld), wahl (Modul aussuchen), greifen (versetzen), name (Buchstaben drehen).

const Station = preload("res://scripts/station.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Craft = preload("res://scripts/craft.gd")

const M := 12.0
const FIELD := 52.0                 # Feld des Rasters in Pixeln
const GRID := Vector2(364, 260)
const LETTERS := " ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ0123456789-"
const NAME_MAX := 10
const ROWS := [["frei", "Strom übrig"], ["platz", "Plätze"], ["docks", "Docks"], ["wissen", "Wissen/Woche"], ["geld", "€/Woche"], ["tank", "Tankfüllung %"], ["spin", "Drehung °/s"]]

var hangar                          # hangar.gd (ohne Typ wegen gegenseitigem Laden)
var ci: Control
var mode := "raster"
var at := Station.CORE
var button := 0                     # gewählter Knopf im Menü
var pick := 0                       # gewählte Modulart
var held := ""                      # Kennung des Moduls, das gerade versetzt wird
var letters := ""
var letter := 0


func reset() -> void:
	mode = "raster"
	at = Station.CORE
	button = 0
	pick = 0
	held = ""


## Der Bauplatz des Teams.
func st() -> Station:
	return hangar.view.camp.team.station


# --- Eingaben ---------------------------------------------------------------------

func step() -> void:
	var view = hangar.view
	# Hat der andere etwas geändert, passt der angefangene Schritt vielleicht nicht mehr.
	if mode == "greifen" and st().find(held).is_empty() or mode == "wahl" and not st().at(at).is_empty() or mode in ["menue", "name"] and st().at(at).is_empty():
		mode = "raster"
	var dx := int(view.pressed("right")) - int(view.pressed("left"))
	var dy := int(view.pressed("down")) - int(view.pressed("up"))
	if view.pressed("remove") and mode != "raster":
		_back()
		return
	match mode:
		"raster", "greifen":
			if dx != 0 or dy != 0:
				at = Vector2i(clampi(at.x + dx, 0, Station.COLS - 1), clampi(at.y + dy, 0, Station.ROWS - 1))
		"wahl":
			pick = posmod(pick + dx, st().allowed().size())
		"menue":
			button = posmod(button + dx, actions().size())
		"name":
			_turn_letter(dx, dy)
	if view.pressed("ok"):
		confirm()


func _back() -> void:
	hangar.view.sound("click")
	mode = "raster" if mode != "name" else "menue"
	held = ""


func confirm() -> void:
	var view = hangar.view
	match mode:
		"raster":
			button = 0
			if st().at(at).is_empty():
				var problem := st().place_problem("", at)
				if problem != "":
					hangar._say(problem, "kreuz")
					return
				pick = mini(pick, st().allowed().size() - 1)
				mode = "wahl"
			else:
				mode = "menue"
			view.sound("click")
		"wahl":
			var type: String = st().allowed()[pick]
			_answer(view.camp.add_module(view.player, type, at), "%s eingezeichnet. Mit „Bauen“ wird es Fracht für eine Rakete." % Station.TYPES[type]["name"])
		"greifen":
			var name: String = st().find(held)["name"]
			_answer(view.camp.move_module(view.player, held, at), "%s versetzt" % name)
			held = ""
		"menue":
			var a: Array = actions()[mini(button, actions().size() - 1)]
			a[1].call()
		"name":
			var m := st().at(at)
			var s := letters.strip_edges()
			m["name"] = s if s != "" else Station.TYPES[m["type"]]["name"]
			if m["state"] == "bereit":
				st().register(m)
			mode = "raster"
			_answer("", "Das Modul heißt jetzt %s" % m["name"])


func _answer(problem: String, good: String) -> void:
	mode = "raster"
	if problem != "":
		hangar._say(problem, "kreuz")
		return
	hangar.view.sound("buy")
	hangar._say(good, "haken")
	hangar.view.saved_state.emit()


## Knöpfe zum gewählten Feld: [Beschriftung, Aktion]
func actions() -> Array:
	var m := st().at(at)
	var out: Array = []
	if m.is_empty():
		return out
	var camp = hangar.view.camp
	var p: int = hangar.view.player
	if m["type"] == "kern":
		out.append(["Linie einrichten", func() -> void: _answer(camp.set_lines(p, 1), "Frachtlinie steht: Sie bringt zum Wochenende das nächste Modul")])
		if st().lines > 0:
			out.append(["Linie beenden", func() -> void: _answer(camp.set_lines(p, -1), "Eine Frachtlinie weniger")])
	else:
		if m["state"] == "plan":
			out.append(["Bauen %d €" % st().price(m["uid"], camp.team.supplies > 0), func() -> void: _answer(camp.build_module(p, m["uid"]), "%s ist gebaut. Es liegt in der Werkstatt bei den Spezialteilen." % m["name"])])
		out.append(["Versetzen", func() -> void:
			mode = "greifen"
			held = m["uid"]
			hangar.view.sound("click")])
		if m["state"] != "gebaut" and st().approaches(m["uid"]).size() > 1:
			out.append(["Von %s" % Station.DIR_NAMES[st().approach(m["uid"])], func() -> void: _next_side(m)])
	out.append(["Name", func() -> void:
		letters = m["name"].to_upper().left(NAME_MAX)
		letter = 0
		mode = "name"
		hangar.view.sound("click")])
	out.append(["Farbe", func() -> void:
		m["color"] = (int(m["color"]) + 1) % Station.COLORS
		hangar.view.sound("click")])
	if m["state"] != "gebaut":
		out.append(["Wegnehmen", func() -> void: _answer(camp.remove_module(p, m["uid"]), "%s gestrichen" % m["name"])])
	return out


## Andere Anflugseite. Fliegt das Modul schon, bleibt sie, wie sie ist.
func _next_side(m: Dictionary) -> void:
	if hangar.view.camp.module_aloft(0) == m["uid"] or hangar.view.camp.module_aloft(1) == m["uid"]:
		hangar._say("Dieses Modul fliegt gerade", "kreuz")
		return
	var all := st().approaches(m["uid"])
	m["side"] = all[(all.find(st().approach(m["uid"])) + 1) % all.size()]
	hangar.view.sound("click")


func _turn_letter(dx: int, dy: int) -> void:
	if dx != 0:
		letter = clampi(letter + dx, 0, mini(letters.length(), NAME_MAX - 1))
	if dy != 0:
		letters = letters.rpad(letter + 1)
		var i := LETTERS.find(letters[letter])
		letters[letter] = LETTERS[posmod(i + dy, LETTERS.length())]


## Grundriss, wie er nach dem angefangenen Schritt aussähe. Gibt den jetzigen zurück, wenn der Schritt nicht geht.
func preview() -> Array:
	var list: Array = st().modules
	if mode == "wahl" and st().place_problem("", at) == "":
		return list + [{"uid": "neu", "type": st().allowed()[pick], "x": at.x, "y": at.y, "name": "", "color": 0, "state": "plan"}]
	if mode == "greifen" and st().place_problem(held, at) == "":
		return list.map(func(m: Dictionary) -> Dictionary:
			if m["uid"] != held:
				return m
			var moved := m.duplicate()
			moved["x"] = at.x
			moved["y"] = at.y
			return moved)
	return list


func help(l: Dictionary) -> Array:
	match mode:
		"wahl": return [[l["move"], "Modul"], [l["ok"], "einzeichnen"], [l["remove"], "zurück"]]
		"menue": return [[l["move"], "wählen"], [l["ok"], "ausführen"], [l["remove"], "zurück"]]
		"greifen": return [[l["move"], "Feld"], [l["ok"], "absetzen"], [l["remove"], "zurück"]]
		"name": return [[l["move"], "Buchstabe drehen, weiter"], [l["ok"], "fertig"]]
	return [[l["move"], "Feld"], [l["ok"], "auswählen"]]


func hint() -> String:
	match mode:
		"wahl", "greifen": return "Die Spalte „geplant“ zeigt schon, was sich ändert. Versetzen kostet nichts."
	if st().manual < Station.LINE_AFTER:
		return "Bauen macht aus einem Plan Fracht. Dann fliegt ihr das Modul hoch und dockt es von Hand an seinen Platz."
	return "Frachtlinien bringen je Woche ein Modul für %d € plus Modulpreis. Ihr richtet sie am Kern ein." % Station.LINE_COST


# --- Zeichnen ------------------------------------------------------------------------

func draw(top: float, bottom: float) -> void:
	ci = hangar
	var origin := Vector2(M, top)
	var list := preview()
	var now := Station.measure(st().built())
	var then := Station.measure(list)
	_draw_grid(origin, list, then)
	_draw_values(Rect2(M + GRID.x + 10.0, top, ci.size.x - 2.0 * M - GRID.x - 10.0, GRID.y), now, then)
	_draw_card(Rect2(M, top + GRID.y + 8.0, ci.size.x - 2.0 * M, bottom - top - GRID.y - 8.0), then)


static func _box(origin: Vector2, c: Vector2i) -> Rect2:
	return Rect2(origin + Vector2(c) * FIELD, Vector2(FIELD, FIELD))


func _draw_grid(origin: Vector2, list: Array, then: Dictionary) -> void:
	ci.draw_rect(Rect2(origin, GRID), Style.SPACE)
	for i in 40:
		var h := absi(hash(i * 31 + 7))
		ci.draw_rect(Rect2(origin + Vector2(h % int(GRID.x - 2.0), (h >> 12) % int(GRID.y - 2.0)), Vector2(1.5, 1.5)), Color(1, 1, 1, 0.12 + 0.05 * (h % 5)))
	for x in Station.COLS:
		for y in Station.ROWS:
			var c := Vector2i(x, y)
			var r := _box(origin, c)
			if Station.find_at(list, c).is_empty() and st().place_problem(held, c) == "":
				ci.draw_rect(r.grow(-8.0), Style.DIVIDER, false, 1.0)
				ci.draw_line(r.get_center() - Vector2(4, 0), r.get_center() + Vector2(4, 0), Style.DIM, 1.0)
				ci.draw_line(r.get_center() - Vector2(0, 4), r.get_center() + Vector2(0, 4), Style.DIM, 1.0)
			hangar.hits.append([r, func() -> void: _click(c)])
	var middle := origin + (Vector2(Station.CORE) + Vector2(0.5, 0.5)) * FIELD
	Craft.station(ci, list, middle, FIELD / Station.CELL, 0.0, then["dark"])
	for m in list:
		var r := _box(origin, Station.cell(m))
		if m["state"] != "gebaut":
			ci.draw_rect(r.grow(-1.0), Color(Style.SPACE, 0.5 if m["state"] == "plan" else 0.2))
			_dashes(r.grow(-2.0), Style.TEXT if m["state"] == "bereit" else Style.DIM)
			if m["state"] == "bereit":
				var by := -1
				for p in 2:
					if hangar.view.camp.module_aloft(p) == m["uid"]:
						by = p
				if by >= 0:
					W.player_sign(ci, r.position + Vector2(10, 11), 5.0, by)
				else:
					Symbols.draw(ci, "gewicht", r.position + Vector2(10, 10), 6.0, Style.TEXT)
		if m["uid"] in then["dark"]:
			Symbols.draw(ci, "warnung", r.position + Vector2(FIELD - 11.0, 10), 7.0, Style.BAD)
	_draw_borders(origin, list)
	# Schwerpunkt: im Kreis um den Kern dreht sich nichts
	var off: Vector2 = then["off"]
	ci.draw_arc(middle, Station.CALM * FIELD, 0, TAU, 32, Color(Style.TEXT, 0.55), 1.0)
	var mark := middle + off * FIELD
	var tone := Style.GOOD if then["spin"] == 0.0 else Style.BAD
	ci.draw_circle(mark, 5.0, Style.SPACE)
	ci.draw_circle(mark, 3.5, tone)
	# Von hier kommt das gewählte Modul
	var chosen := Station.find_at(list, at)
	if not chosen.is_empty() and chosen["state"] != "gebaut" and chosen["uid"] != "neu" and mode != "greifen":
		var side := st().approach(chosen["uid"])
		if side >= 0:
			var d := Vector2(Station.DIRS[side])
			var tip := _box(origin, at).get_center() + d * FIELD * 0.62
			ci.draw_line(tip + d * 22.0, tip + d * 6.0, Style.TARGET, 3.0)
			ci.draw_colored_polygon(PackedVector2Array([tip, tip + d * 10.0 + d.orthogonal() * 7.0, tip + d * 10.0 - d.orthogonal() * 7.0]), Style.TARGET)
	var bad := mode == "greifen" and st().place_problem(held, at) != ""
	ci.draw_rect(_box(origin, at).grow(-1.0), Style.BAD if bad else (Color.WHITE if mode in ["raster", "greifen"] else hangar.view.color), false, 2.5)
	# Hier steht der andere gerade
	var other = _other()
	if other != null:
		W.player_sign(ci, _box(origin, other.at).end - Vector2(9, 9), 5.0, 1 - hangar.view.player)
	ci.draw_rect(Rect2(origin, GRID).grow(-0.5), Style.DIVIDER, false, 1.0)


## Bauplatz des anderen, wenn er gerade auch hier ist.
func _other():
	for v in hangar.view.get_parent().get_children():
		if v != hangar.view and v.get("hangar") != null and v.hangar.visible and v.hangar.tab == hangar.TABS.find("Station"):
			return v.hangar.yard
	return null


## Gute und schlechte Nachbarn, als Zeichen auf der gemeinsamen Kante.
func _draw_borders(origin: Vector2, list: Array) -> void:
	for m in list:
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var o := Station.find_at(list, Station.cell(m) + d)
			if o.is_empty():
				continue
			var kind := bond(m, o)
			if kind == 0:
				continue
			var p := _box(origin, Station.cell(m)).get_center() + Vector2(d) * FIELD * 0.5
			ci.draw_circle(p, 8.0, Style.BACK)
			ci.draw_arc(p, 8.0, 0, TAU, 24, Style.GOOD if kind > 0 else Style.BAD, 1.5)
			Symbols.draw(ci, "haken" if kind > 0 else "kreuz", p, 4.5, Style.GOOD if kind > 0 else Style.BAD)


## 1 = die beiden helfen einander, -1 = einer stört den anderen, 0 = egal.
static func bond(a: Dictionary, b: Dictionary) -> int:
	for k in [[a["type"], b["type"]], [b["type"], a["type"]]]:
		if k[0] in Station.LOUD and k[1] in Station.QUIET:
			return -1
		if k in [["garten", "wohnen"], ["dock", "tank"], ["tank", "werk"]]:
			return 1
	return 0


func _dashes(r: Rect2, col: Color) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		ci.draw_dashed_line(corners[i], corners[(i + 1) % 4], col, 1.5, 5.0)


func _click(c: Vector2i) -> void:
	var again := c == at
	if mode in ["menue", "wahl", "name"]:
		mode = "raster"
	at = c
	if again or mode == "greifen":
		confirm()


## Drei Spalten: was fertig ist, was der ganze Plan leistet und was das Projekt verlangt.
func _draw_values(r: Rect2, now: Dictionary, then: Dictionary) -> void:
	var pr: Dictionary = st().project
	W.card(ci, r)
	var x := r.position.x + 10.0
	var goals := {"frei": 0}
	if pr.is_empty():
		W.text(ci, Vector2(x, r.position.y + 21), "Noch kein Bauprojekt", Style.MEDIUM, Style.DIM)
		W.text(ci, Vector2(x, r.position.y + 40), "Baut trotzdem, was ihr wollt.", Style.SMALL, Style.DIM)
	else:
		goals.merge(st().goal(pr["kind"]))
		W.text(ci, Vector2(x, r.position.y + 21), Station.PROJECTS[pr["kind"]]["title"], Style.MEDIUM, Style.GOLD)
		W.player_sign(ci, Vector2(x + 6.0, r.position.y + 35), 5.0, pr["lead"])
		W.text(ci, Vector2(x + 18.0, r.position.y + 40), "Spieler %d leitet" % (pr["lead"] + 1), Style.SMALL, Style.DIM)
	var y := r.position.y + 62.0
	var cols := [r.end.x - 106.0, r.end.x - 48.0, r.end.x - 8.0]
	for k in 3:
		W.text(ci, Vector2(cols[k] - 60.0, y), ["fertig", "geplant", "Ziel"][k], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
	var before := then if mode not in ["wahl", "greifen"] else Station.measure(st().modules)
	for row in ROWS:
		y += 20.0
		W.text(ci, Vector2(x, y), row[1], Style.SMALL, Style.TEXT)
		var a := _amount(now, row[0])
		var b := _amount(then, row[0])
		var was := _amount(before, row[0])
		W.text(ci, Vector2(cols[0] - 60.0, y), _show(row[0], a), Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
		var tone := Style.TEXT
		if b != was:
			var better := b < was if row[0] == "spin" else b > was
			tone = Style.GOOD if better else Style.BAD
			ci.draw_rect(Rect2(cols[1] - 44.0, y - 15.0, 47, 20), Color(tone, 0.2))
			var up := -1.0 if b > was else 1.0
			ci.draw_colored_polygon(PackedVector2Array([Vector2(cols[1] - 40.0, y - 5.0 - 4.0 * -up), Vector2(cols[1] - 32.0, y - 5.0 - 4.0 * -up), Vector2(cols[1] - 36.0, y - 5.0 + 4.0 * up)]), tone)
		W.text(ci, Vector2(cols[1] - 60.0, y), _show(row[0], b), Style.SMALL, tone, HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
		if goals.has(row[0]):
			var met: bool = a >= goals[row[0]]
			W.text(ci, Vector2(cols[2] - 60.0, y), _show(row[0], goals[row[0]]), Style.SMALL, Style.GOOD if met else Style.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
	W.para(ci, Vector2(x, r.end.y - 42.0), r.size.x - 18.0, "Linien: %d. " % st().lines + "Erträge gelten, wenn überall jemand arbeitet.", Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)


static func _amount(m: Dictionary, key: String) -> float:
	match key:
		"frei": return m["strom"] - m["bedarf"]
		"spin": return absf(m["spin"])
	return m[key]


static func _show(key: String, v: float) -> String:
	return "%.1f" % v if key == "spin" else "%d" % int(v)


## Unter dem Raster: das gewählte Feld mit Knöpfen, die Modulauswahl oder die Buchstaben.
func _draw_card(r: Rect2, then: Dictionary) -> void:
	W.card(ci, r)
	if mode == "wahl":
		_draw_choice(r)
		return
	var m := st().at(at) if mode != "greifen" else st().find(held)
	if m.is_empty():
		var problem := st().place_problem("", at)
		W.text(ci, r.position + Vector2(16, 32), "Freies Feld", Style.MEDIUM)
		W.para(ci, r.position + Vector2(16, 46), r.size.x - 32.0, problem if problem != "" else "Hier passt ein Modul hin. OK zeigt, was ihr bauen könnt und was es bewirkt.", Style.DIM, HORIZONTAL_ALIGNMENT_LEFT, 2)
		_draw_reward(r)
		return
	var t: Dictionary = Station.TYPES[m["type"]]
	_picture(Rect2(r.position + Vector2(10, 10), Vector2(74, 74)), m["type"], m["color"])
	var x := r.position.x + 98.0
	if mode == "name":
		_draw_name(Vector2(x, r.position.y + 16.0))
		return
	var title: String = m["name"] if m["name"].to_upper() == t["name"].to_upper() else "%s (%s)" % [m["name"], t["name"]]
	W.text(ci, Vector2(x, r.position.y + 25), title, Style.MEDIUM)
	var state: String = {"plan": "eingezeichnet", "bereit": "gebaut, wartet auf den Flug", "gebaut": "angedockt"}[m["state"]]
	W.text(ci, Vector2(x, r.position.y + 25), "%s, %.1f t" % [state, t["mass"]], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.end.x - x - 12.0)
	var info: String = t["desc"]
	var notes: Array = then["notes"].get(m["uid"], [])
	W.para(ci, Vector2(x, r.position.y + 34), r.end.x - x - 12.0, info, Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
	var problem := ""
	if m["state"] == "plan":
		problem = hangar.view.camp.build_problem(m["uid"])
	if m["state"] != "gebaut" and st().approach(m["uid"]) < 0:
		problem = "Noch kein Weg dorthin: erst muss der Nachbar angedockt sein"
	if not notes.is_empty():
		W.text(ci, Vector2(x, r.position.y + 88), W.fit(". ".join(notes), Style.SMALL, r.end.x - x - 12.0), Style.SMALL, Style.TARGET)
	if problem != "":
		W.value(ci, x, r.position.y + 108, "kreuz", problem, Style.SMALL, Style.BAD, Style.BAD)
	elif m["type"] == "kern":
		W.text(ci, Vector2(x, r.position.y + 108), W.fit(_line_text(), Style.SMALL, r.end.x - x - 12.0), Style.SMALL, Style.DIM)
	elif m["state"] == "plan" and hangar.view.camp.team.supplies > 0 and not m["again"]:
		W.text(ci, Vector2(x, r.position.y + 108), "Halber Preis dank eurer Fracht", Style.SMALL, Style.GOOD)
	if mode == "greifen":
		var why := st().place_problem(held, at)
		W.text(ci, Vector2(r.position.x, r.end.y - 22.0), why if why != "" else "OK setzt das Modul hier ab", Style.MEDIUM, Style.BAD if why != "" else Style.GOOD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		return
	_draw_actions(Rect2(r.position.x + 10.0, r.end.y - 44.0, r.size.x - 20.0, 34))


func _line_text() -> String:
	var problem: String = hangar.view.camp.line_problem()
	if st().lines == 0 and problem != "":
		return problem
	return "%d Frachtlinie%s, je %d € und Woche plus Modulpreis" % [st().lines, "" if st().lines == 1 else "n", Station.LINE_COST]


func _draw_actions(r: Rect2) -> void:
	var list := actions()
	var w := minf(120.0, (r.size.x + 6.0) / list.size())
	for i in list.size():
		var b := Rect2(r.position.x + i * w, r.position.y, w - 6.0, r.size.y)
		var on := mode == "menue" and i == button
		W.button(ci, hangar.hits, b, list[i][0], Style.SMALL, 22.0, Style.SELECTED if on else Style.BACK, Color.WHITE if on else Style.DIVIDER, func() -> void:
			mode = "menue"
			button = i
			confirm(), Style.TEXT)


func _draw_reward(r: Rect2) -> void:
	if not st().project.is_empty():
		W.para(ci, Vector2(r.position.x + 16.0, r.end.y - 52.0), r.size.x - 32.0, Station.PROJECTS[st().project["kind"]]["reward"] + ".", Style.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 2)


func _draw_choice(r: Rect2) -> void:
	var list := st().allowed()
	var w := (r.size.x - 14.0) / list.size()
	for i in list.size():
		var t := Rect2(r.position.x + 10.0 + i * w, r.position.y + 10.0, w - 6.0, 84)
		var on := i == pick
		W.card(ci, t, on, Style.SELECTED if on else Style.BACK)
		_picture(Rect2(t.position + Vector2((t.size.x - 52.0) * 0.5, 4), Vector2(52, 52)), list[i], 0)
		W.text(ci, Vector2(t.position.x, t.end.y - 8.0), W.fit(Station.TYPES[list[i]]["name"], Style.SMALL, t.size.x - 4.0), Style.SMALL, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, t.size.x)
		hangar.hits.append([t, func() -> void:
			if pick == i:
				confirm()
			else:
				pick = i])
	pick = mini(pick, list.size() - 1)
	var type: String = list[pick]
	var d: Dictionary = Station.TYPES[type]
	var y := r.position.y + 118.0
	W.text(ci, Vector2(r.position.x + 14.0, y), d["name"], Style.MEDIUM)
	var x := r.position.x + 28.0 + W.text_width(d["name"], Style.MEDIUM)
	x += W.value(ci, x, y, "geld", "%d €" % (d["cost"] * (0.5 if hangar.view.camp.team.supplies > 0 else 1.0))) + 14.0
	x += W.value(ci, x, y, "gewicht", "%.1f t" % d["mass"]) + 14.0
	W.text(ci, Vector2(x, y), "braucht %d Strom" % d["need"], Style.SMALL, Style.DIM)
	W.para(ci, Vector2(r.position.x + 14.0, y + 10.0), r.size.x - 28.0, d["desc"], Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)


func _draw_name(pos: Vector2) -> void:
	W.text(ci, pos + Vector2(0, 12), "Wie soll das Modul heißen?", Style.SMALL, Style.DIM)
	for i in NAME_MAX:
		var b := Rect2(pos + Vector2(i * 34.0, 40), Vector2(30, 38))
		var on := i == letter
		W.card(ci, b, on, Style.SELECTED if on else Style.BACK)
		if i < letters.length():
			W.text(ci, b.position + Vector2(0, 27), letters[i], 22, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 30.0)
		if on:
			for up in [-1.0, 1.0]:
				var c := b.get_center() + Vector2(0, up * 26.0)
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, up * 5.0), c + Vector2(-6, -up * 2.0), c + Vector2(6, -up * 2.0)]), Style.TEXT)


func _picture(r: Rect2, type: String, color: int) -> void:
	ci.draw_rect(r, Style.SPACE)
	ci.draw_set_transform(r.get_center(), 0.0, Vector2.ONE * r.size.x / (Station.CELL + 0.6))
	Craft.module(ci, type, Craft.PAINT[color])
	ci.draw_set_transform(Vector2.ZERO)
