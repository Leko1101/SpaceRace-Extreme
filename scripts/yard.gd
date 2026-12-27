extends RefCounted
## Der Bau-Editor für jedes Projekt: Grundriss einzeichnen, Wirkung sehen, Module bauen, benennen und Frachtlinien einrichten.
##
## Welches Projekt er zeigt, steht in site, wie es aussieht, in scripts/views/. Der Bauplatz gehört beiden, jeder hat nur seinen eigenen Zeiger. mode sagt, was OK gerade tut:
## raster (Feld wählen), menue (Knöpfe zum Feld), wahl (Modul aussuchen), greifen (versetzen), name (Buchstaben drehen), schmuck (Farbe, Fahne, Fenster und Licht).

const Project = preload("res://scripts/projects/project.gd")
const Views = preload("res://scripts/views/index.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Craft = preload("res://scripts/craft.gd")
const Decor = preload("res://scripts/decor.gd")

const M := 12.0
const FIELD := Views.View.FIELD
const GRID := Vector2(364, 260)
const LETTERS := " ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ0123456789-"
const NAME_MAX := 10
const LESS := ["spin", "taumeln"]    # hier ist weniger besser
const HALVES := ["waren", "sterne"]  # hier zählen auch halbe
const TIGHT := 160.0                # ist die Karte unten niedriger, rückt ihr Inhalt zusammen

var hangar                          # hangar.gd (ohne Typ wegen gegenseitigem Laden)
var ci: Control
var site := "station":              # Schlüssel des gezeigten Projekts, setzt der Reiter sites.gd
	set(v):
		if v != site:
			site = v
			look = Views.of(v)
			reset()
var look: Views.View = Views.of("station")
var mode := "raster"
var at := Project.CORE
var button := 0                     # gewählter Knopf im Menü
var pick := 0                       # gewählte Modulart
var held := ""                      # Kennung des Moduls, das gerade versetzt wird
var letters := ""
var letter := 0
var trim := 0                       # gewählte Zeile beim Schmücken, siehe Decor.KINDS


func reset() -> void:
	mode = "raster"
	at = st().core() if hangar != null and hangar.view.camp != null else Project.CORE
	button = 0
	pick = 0
	held = ""


## Das Projekt auf diesem Bauplatz.
func st() -> Project:
	return hangar.view.camp.team.projects[site]


# --- Eingaben ---------------------------------------------------------------------

func step() -> void:
	var view = hangar.view
	# Hat der andere etwas geändert, passt der angefangene Schritt vielleicht nicht mehr.
	if mode == "greifen" and st().find(held).is_empty() or mode == "wahl" and not st().at(at).is_empty() or mode in ["menue", "name", "schmuck"] and st().at(at).is_empty():
		mode = "raster"
	var dx := int(view.pressed("right")) - int(view.pressed("left"))
	var dy := int(view.pressed("down")) - int(view.pressed("up"))
	if view.pressed("remove") and mode != "raster":
		_back()
		return
	match mode:
		"raster", "greifen":
			if dx != 0 or dy != 0:
				at = st().walk(at, Vector2i(dx, dy))
		"wahl":
			pick = posmod(pick + dx, st().allowed().size())
		"menue":
			button = posmod(button + dx, actions().size())
		"name":
			_turn_letter(dx, dy)
		"schmuck":
			trim = posmod(trim + dy, Decor.KINDS.size())
			if dx != 0:
				_decorate(trim, Decor.index(st().at(at), Decor.KINDS[trim]) + dx)
	if view.pressed("ok"):
		confirm()


func _back() -> void:
	hangar.view.sound("click")
	if mode == "schmuck":
		hangar.view.saved_state.emit()
	mode = "menue" if mode in ["name", "schmuck"] else "raster"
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
			_answer(view.camp.add_module(view.player, type, at, st()), look.words()["drawn"] % st().types[type]["name"])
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
			m["name"] = s if s != "" else st().types[m["type"]]["name"]
			if m["state"] == "bereit":
				st().register(m)
			mode = "raster"
			_answer("", "Das Modul heißt jetzt %s" % m["name"])
		"schmuck":
			_back()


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
	var words := look.words()
	if look.freight() and st().is_core(m["uid"]) and m["state"] == "gebaut":
		out.append([words["line"], func() -> void: _answer(camp.set_lines(p, 1, st()), words["line_done"])])
		if st().lines > 0:
			out.append([words["line_off"], func() -> void: _answer(camp.set_lines(p, -1, st()), words["line_less"])])
	elif not st().is_core(m["uid"]):
		if m["state"] == "plan":
			out.append(["Bauen %d €" % camp.module_price(m["uid"]), func() -> void: _answer(camp.build_module(p, m["uid"]), words["made"] % m["name"])])
		out.append(["Versetzen", func() -> void:
			mode = "greifen"
			held = m["uid"]
			hangar.view.sound("click")])
		if look.freight() and m["state"] != "gebaut" and st().approaches(m["uid"]).size() > 1:
			out.append(["Von %s" % Project.DIR_NAMES[st().approach(m["uid"])], func() -> void: _next_side(m)])
	out.append_array(look.actions(self, m))
	out.append(["Name", func() -> void:
		letters = m["name"].to_upper().left(NAME_MAX)
		letter = 0
		mode = "name"
		hangar.view.sound("click")])
	out.append(["Aussehen", func() -> void:
		trim = 0
		mode = "schmuck"
		hangar.view.sound("click")])
	if st().remove_problem(m["uid"]) == "" or m["state"] in ["plan", "bereit"] and not st().is_core(m["uid"]):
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


## Wählt Möglichkeit i in einer Zeile des Schmucks. Ein Modul in der Werkstatt trägt seine Farbe auch im Teilekatalog.
func _decorate(row: int, i: int) -> void:
	var m := st().at(at)
	if m.is_empty():
		return
	trim = row
	Decor.choose(m, Decor.KINDS[row], i)
	if m["state"] == "bereit":
		st().register(m)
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
		return list + [{"uid": "neu", "type": st().allowed()[pick], "x": at.x, "y": at.y, "name": st().types[st().allowed()[pick]]["name"], "color": 0, "state": "plan"}]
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
		"schmuck": return [[l["move"], "Zeile, Auswahl"], [l["ok"], "fertig"]]
	return [[l["move"], "Feld"], [l["ok"], "auswählen"]]


func hint() -> String:
	if mode == "schmuck" or mode == "menue" and actions()[mini(button, actions().size() - 1)][0] == "Aussehen":
		return "Farbe, Fahne, Fenster und Licht kosten nichts und ändern keine Zahl. Im Flug sieht das Modul genauso aus."
	return look.hint(self)


# --- Zeichnen ------------------------------------------------------------------------

func draw(top: float, bottom: float) -> void:
	ci = hangar
	var origin := Vector2(M, top)
	var list := preview()
	var now := st().measure(st().built())
	var then := st().measure(list)
	_draw_grid(origin, list, then)
	_draw_values(Rect2(M + GRID.x + 10.0, top, ci.size.x - 2.0 * M - GRID.x - 10.0, GRID.y), now, then)
	_draw_card(Rect2(M, top + GRID.y + 8.0, ci.size.x - 2.0 * M, bottom - top - GRID.y - 8.0), then)


static func _box(origin: Vector2, c: Vector2i) -> Rect2:
	return Views.View.box(origin, c)


func _draw_grid(origin: Vector2, list: Array, then: Dictionary) -> void:
	var grid := Rect2(origin, GRID)
	look.background(self, grid)
	for x in st().cols:
		for y in st().rows:
			var c := Vector2i(x, y)
			var r := _box(origin, c)
			if Project.find_at(list, c).is_empty() and st().place_problem(held, c) == "":
				look.spot(self, r)
			hangar.hits.append([r, func() -> void: _click(c)])
	look.modules(self, grid, list, then["dark"])
	for m in list:
		var r := _box(origin, Project.cell(m))
		Decor.draw(ci, r, m, 0.0, not m["uid"] in then["dark"])
		if m["state"] != "gebaut":
			ci.draw_rect(r.grow(-1.0), Color(Style.SPACE, 0.5 if m["state"] == "plan" else 0.2))
			_dashes(r.grow(-2.0), Style.DIM if m["state"] == "plan" else Style.TEXT)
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
	# Hier steht der andere gerade
	var other = _other()
	if other != null:
		W.player_sign(ci, _box(origin, other.at).end - Vector2(9, 9), 5.0, 1 - hangar.view.player)
	look.marks(self, grid, list, then)
	var bad := mode == "greifen" and st().place_problem(held, at) != ""
	ci.draw_rect(_box(origin, at).grow(-1.0), Style.BAD if bad else (Color.WHITE if mode in ["raster", "greifen"] else hangar.view.color), false, 2.5)
	ci.draw_rect(Rect2(origin, GRID).grow(-0.5), Style.DIVIDER, false, 1.0)


## Bauplatz des anderen, wenn er gerade auch hier ist.
func _other():
	for v in hangar.view.get_parent().get_children():
		if v != hangar.view and v.get("hangar") != null and v.hangar.visible and v.hangar.tab == hangar.tabs.keys().find("sites") and v.hangar.yard.site == site:
			return v.hangar.yard
	return null


## Gute und schlechte Nachbarn, als Zeichen auf der gemeinsamen Kante.
func _draw_borders(origin: Vector2, list: Array) -> void:
	for m in list:
		for e in st().shared_edges(list, m):
			var kind := look.bond(st(), m, e[1])
			if kind == 0:
				continue
			var p := _box(origin, Project.cell(m)).get_center() + Vector2(e[0]) * FIELD * 0.5
			ci.draw_circle(p, 8.0, Style.BACK)
			ci.draw_arc(p, 8.0, 0, TAU, 24, Style.GOOD if kind > 0 else Style.BAD, 1.5)
			Symbols.draw(ci, "haken" if kind > 0 else "kreuz", p, 4.5, Style.GOOD if kind > 0 else Style.BAD)


func _dashes(r: Rect2, col: Color) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		ci.draw_dashed_line(corners[i], corners[(i + 1) % 4], col, 1.5, 5.0)


func _click(c: Vector2i) -> void:
	var again := c == at and mode != "schmuck"
	if mode == "schmuck":
		_back()
	if mode in ["menue", "wahl", "name"]:
		mode = "raster"
	at = c
	if again or mode == "greifen":
		confirm()


## Titel und Zeile darunter, wenn hier gerade kein Projekt läuft: das zuletzt fertige oder dass es noch keins gab.
func idle_head() -> Array:
	var done: Array = st().finished
	if done.is_empty():
		return ["Noch kein Bauprojekt", "Baut trotzdem, was ihr wollt."]
	return [st().projects[done[-1][0]]["title"], "Projekt fertig" if done.size() == 1 else "%d Projekte fertig" % done.size()]


## Drei Spalten: was fertig ist, was der ganze Plan leistet und was das Projekt verlangt.
func _draw_values(r: Rect2, now: Dictionary, then: Dictionary) -> void:
	var pr: Dictionary = st().project
	W.card(ci, r)
	var x := r.position.x + 10.0
	var goals := {"frei": 0}
	if pr.is_empty():
		var head := idle_head()
		var done := not st().finished.is_empty()
		W.slim(ci, Vector2(x, r.position.y + 21), head[0], Style.MEDIUM, Style.GOLD if done else Style.DIM, r.size.x - 20.0)
		if done:
			Symbols.draw(ci, "haken", Vector2(x + 6.0, r.position.y + 35), 5.0, Style.GOOD)
		W.text(ci, Vector2(x + (18.0 if done else 0.0), r.position.y + 40), head[1], Style.SMALL, Style.GOOD if done else Style.DIM)
	else:
		goals.merge(st().goal(pr["kind"]))
		W.slim(ci, Vector2(x, r.position.y + 21), st().projects[pr["kind"]]["title"], Style.MEDIUM, Style.GOLD, r.size.x - 20.0)
		W.player_sign(ci, Vector2(x + 6.0, r.position.y + 35), 5.0, pr["lead"])
		W.text(ci, Vector2(x + 18.0, r.position.y + 40), "Spieler %d leitet" % (pr["lead"] + 1), Style.SMALL, Style.DIM)
	var y := r.position.y + 62.0
	var cols := [r.end.x - 106.0, r.end.x - 48.0, r.end.x - 8.0]
	for k in 3:
		W.text(ci, Vector2(cols[k] - 60.0, y), ["fertig", "geplant", "Ziel"][k], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
	var before := then if mode not in ["wahl", "greifen"] else st().measure(st().modules)
	for row in look.rows():
		y += 20.0
		W.text(ci, Vector2(x, y), row[1], Style.SMALL, Style.TEXT)
		var a := _amount(now, row[0])
		var b := _amount(then, row[0])
		var was := _amount(before, row[0])
		W.text(ci, Vector2(cols[0] - 60.0, y), _show(row[0], a), Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
		var tone := Style.TEXT
		if b != was:
			var better := b < was if row[0] in LESS else b > was
			tone = Style.GOOD if better else Style.BAD
			ci.draw_rect(Rect2(cols[1] - 44.0, y - 15.0, 47, 20), Color(tone, 0.2))
			var up := -1.0 if b > was else 1.0
			ci.draw_colored_polygon(PackedVector2Array([Vector2(cols[1] - 40.0, y - 5.0 - 4.0 * -up), Vector2(cols[1] - 32.0, y - 5.0 - 4.0 * -up), Vector2(cols[1] - 36.0, y - 5.0 + 4.0 * up)]), tone)
		W.text(ci, Vector2(cols[1] - 60.0, y), _show(row[0], b), Style.SMALL, tone, HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
		if goals.has(row[0]):
			var met: bool = a >= goals[row[0]]
			W.text(ci, Vector2(cols[2] - 60.0, y), _show(row[0], goals[row[0]]), Style.SMALL, Style.GOOD if met else Style.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
	look.foot(self, Rect2(x, y + 6.0, r.size.x - 18.0, r.end.y - y - 6.0), now, then)


static func _amount(m: Dictionary, key: String) -> float:
	match key:
		"frei": return m["strom"] - m["bedarf"]
		"spin": return absf(m["spin"])
	return m.get(key, 0.0)


static func _show(key: String, v: float) -> String:
	return ("%.1f" % v).replace(".", ",") if key in LESS else W.number(v if key in HALVES else floorf(v))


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
	var t: Dictionary = st().types[m["type"]]
	_picture(Rect2(r.position + Vector2(10, 10), Vector2(74, 74)), m["type"], m["color"], m)
	var x := r.position.x + 98.0
	if mode == "name":
		_draw_name(Vector2(x, r.position.y + 16.0))
		return
	if mode == "schmuck":
		_draw_trim(Rect2(x, r.position.y + 6.0, r.end.x - x - 10.0, minf(r.size.y - 12.0, 120.0)), m)
		return
	var title: String = m["name"] if m["name"].to_upper() == t["name"].to_upper() else "%s (%s)" % [m["name"], t["name"]]
	W.text(ci, Vector2(x, r.position.y + 25), title, Style.MEDIUM)
	var state: String = look.words()[m["state"]]
	var tight := r.size.y < TIGHT
	W.text(ci, Vector2(x, r.position.y + 25), "%s, %.1f t" % [state, t["mass"]], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.end.x - x - 12.0)
	var info: String = t["desc"]
	var notes: Array = then["notes"].get(m["uid"], [])
	W.para(ci, Vector2(x, r.position.y + 34), r.end.x - x - 12.0, info, Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)
	var problem := ""
	if m["state"] == "plan":
		problem = hangar.view.camp.build_problem(m["uid"])
	if m["state"] != "gebaut" and st().approach(m["uid"]) < 0:
		problem = look.words()["blocked"]
	if not notes.is_empty():
		W.text(ci, Vector2(x, r.position.y + (85.0 if tight else 88.0)), W.fit(". ".join(notes), Style.SMALL, r.end.x - x - 12.0), Style.SMALL, Style.TARGET)
	var low := r.position.y + (102.0 if tight else 108.0)
	if problem != "":
		W.value(ci, x, low, "kreuz", problem, Style.SMALL, Style.BAD, Style.BAD)
	elif st().is_core(m["uid"]) and m["state"] == "gebaut":
		W.text(ci, Vector2(x, low), W.fit(look.line_text(self), Style.SMALL, r.end.x - x - 12.0), Style.SMALL, Style.DIM)
	elif m["state"] == "plan" and hangar.view.camp.delivery_helps(m["uid"]):
		W.text(ci, Vector2(x, low), "Halber Preis dank eurer Fracht", Style.SMALL, Style.GOOD)
	if mode == "greifen":
		var why := st().place_problem(held, at)
		W.text(ci, Vector2(r.position.x, r.end.y - 22.0), why if why != "" else "OK setzt das Modul hier ab", Style.MEDIUM, Style.BAD if why != "" else Style.GOOD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		return
	_draw_actions(Rect2(r.position.x + 10.0, r.end.y - 44.0, r.size.x - 20.0, 34))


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
		W.para(ci, Vector2(r.position.x + 16.0, r.end.y - 52.0), r.size.x - 32.0, st().projects[st().project["kind"]]["reward"] + ".", Style.GOLD, HORIZONTAL_ALIGNMENT_LEFT, 2)


func _draw_choice(r: Rect2) -> void:
	var list := st().allowed()
	var w := (r.size.x - 14.0) / list.size()
	# Ist es eng, stehen dort nur die Bilder. Den Namen des gewählten nennt die Zeile darunter.
	var named := r.size.y >= TIGHT and list.size() <= 8
	for i in list.size():
		var t := Rect2(r.position.x + 10.0 + i * w, r.position.y + (10.0 if named else 8.0), w - 6.0, 84.0 if named else 58.0)
		var side := minf(52.0, t.size.x - 4.0)
		var on := i == pick
		W.card(ci, t, on, Style.SELECTED if on else Style.BACK)
		_picture(Rect2(t.position + Vector2((t.size.x - side) * 0.5, 4.0 if named else 3.0), Vector2(side, side)), list[i], 0)
		if named:
			W.text(ci, Vector2(t.position.x, t.end.y - 8.0), W.fit(st().types[list[i]]["name"], Style.SMALL, t.size.x - 4.0), Style.SMALL, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, t.size.x)
		hangar.hits.append([t, func() -> void:
			if pick == i:
				confirm()
			else:
				pick = i])
	pick = mini(pick, list.size() - 1)
	var type: String = list[pick]
	var d: Dictionary = st().types[type]
	var y := r.position.y + (118.0 if named else 88.0)
	W.text(ci, Vector2(r.position.x + 14.0, y), d["name"], Style.MEDIUM)
	var x := r.position.x + 28.0 + W.text_width(d["name"], Style.MEDIUM)
	x += W.value(ci, x, y, "geld", "%d €" % choice_price(type)) + 14.0
	x += W.value(ci, x, y, "gewicht", "%.1f t" % d["mass"]) + 14.0
	if d["need"] > 0:
		W.text(ci, Vector2(x, y), "braucht %d Strom" % d["need"], Style.SMALL, Style.DIM)
	W.para(ci, Vector2(r.position.x + 14.0, y + 10.0), r.size.x - 28.0, d["desc"], Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 2)


## Was diese Art auf dem gewählten Feld kostet, mit Stützen am Hang, Geschenken und Fracht.
func choice_price(type: String) -> int:
	return 0 if st().gifts > 0 else int(st().types[type]["cost"] * look.ground(st(), at) * (0.5 if hangar.view.camp.delivery_helps() else 1.0))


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


## Je Zeile alle Möglichkeiten als Bild, rechts steht der Name der gewählten.
func _draw_trim(r: Rect2, m: Dictionary) -> void:
	var high := r.size.y / Decor.KINDS.size()
	for row in Decor.KINDS.size():
		var kind := Decor.KINDS[row]
		var y := r.position.y + row * high
		var on := row == trim
		var now := Decor.index(m, kind)
		if on:
			ci.draw_rect(Rect2(r.position.x, y, r.size.x, high), Style.SELECTED)
		W.text(ci, Vector2(r.position.x + 8.0, y + high * 0.5 + 5.0), Decor.TITLES[kind], Style.SMALL, Style.TEXT if on else Style.DIM)
		for i in Decor.names(kind).size():
			var b := Rect2(r.position.x + 74.0 + i * 38.0, y + 1.0, 34.0, high - 2.0)
			W.card(ci, b, i == now, Style.BACK)
			Decor.swatch(ci, b, kind, i)
			hangar.hits.append([b, _decorate.bind(row, i)])
		W.text(ci, Vector2(r.position.x + 74.0 + 6.0 * 38.0 + 8.0, y + high * 0.5 + 5.0), Decor.names(kind)[now], Style.SMALL, Style.TEXT if on else Style.DIM)


## Ein Modul in seinem Rahmen, m gibt den Schmuck dazu.
func _picture(r: Rect2, type: String, color: int, m := {}) -> void:
	ci.draw_rect(r, Style.SPACE)
	ci.draw_set_transform(r.get_center(), 0.0, Vector2.ONE * r.size.x / (Project.CELL + 0.6))
	look.module(ci, type, Craft.PAINT[color])
	ci.draw_set_transform(Vector2.ZERO)
	if not m.is_empty():
		Decor.draw(ci, Decor.field(r.get_center(), r.size.x / (Project.CELL + 0.6)), m)
