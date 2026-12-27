extends RefCounted
## Bilanz nach der letzten Woche. Oben steht in wenigen Sätzen, was aus der Runde und allen Beteiligten wurde: das Höchste, wie weit das
## Sternenschiff kam, wer mitflog und wer blieb. Darunter die Zahlen jedes Spielers mit seinem besten Flug, alle Meilensteine und die Projekte,
## die mit summary() für sich selbst sprechen. Zeichnet auf main.overlay.

const Campaign = preload("res://scripts/campaign.gd")
const Parts = preload("res://scripts/parts.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Tex = preload("res://scripts/textures.gd")
const W = preload("res://scripts/widgets.gd")
const Report = preload("res://scripts/report.gd")
const Crew = preload("res://scripts/crew.gd")
const Ending = preload("res://scripts/ending.gd")
const Starship = preload("res://scripts/projects/starship.gd")

const READY := 1.5                  # frühestens ab hier geht es mit der Taste weiter
const SIDE := 268.0
const TOP := 172.0
const PROJECTS := 34.0              # Höhe der Leiste mit den Projekten ohne deren Zahlen und Sätze, wenn es mehr als die Station gibt
const LINES := 6                    # so viele Zeilen haben Zahlen und Satz eines Projekts zusammen höchstens
const ROW := 20.0                   # Höhe einer dieser Zeilen
const LINE := 18.0                  # enger stehen die Meilensteine nie
const BUILT := "Bauprojekt "        # so beginnen Bauprojekte in der Chronik, siehe Campaign.check_project()

## Das Höchste zuerst: [Auftrag, Überschrift, Satz]
const RANKS := [
	["moon", "IHR WART AUF DEM MOND", "Eine Kapsel mit Besatzung ist sicher gelandet."],
	["s_probe", "EURE SONDE STEHT AUF DEM MOND", "Menschen waren noch nicht dort."],
	["s_flyby", "IHR WART AM MOND", "Gelandet seid ihr nicht."],
	["s_station", "IHR HABT DIE STATION BELIEFERT", "Bis zum Mond hat es nicht gereicht."],
	["s_orbit", "IHR WART IM ORBIT", "Weiter hinaus ging es diesmal nicht."],
	["s_space", "IHR WART IM WELTRAUM", "Für einen Orbit hat es nicht gereicht."],
]

var main                            # main.gd (ohne Typ wegen gegenseitigem Laden)
var time := 0.0
var said: Array = []                # jeder gezeichnete Text mit seiner Fläche und dem Platz, den er hat: [Text, Rect2, Breite], für den Test


func open() -> void:
	time = 0.0


func step(delta: float) -> void:
	time += delta


func press() -> bool:
	return time > READY


## Überschrift und Satz, ehrlich nach dem, was wirklich gelang. Ist das Sternenschiff unterwegs, erzählt der Satz, wie weit es kam.
static func verdict(camp: Campaign) -> Array:
	var out := ["ZWÖLF WOCHEN SIND VORBEI", "Den Weltraum habt ihr diesmal nicht erreicht."]
	for r in RANKS:
		if camp.find(r[0])["done"] > 0:
			out = [r[1], r[2]]
			break
	var gone := _departed(camp)
	if not gone.is_empty():
		out[1] = Starship.ending(gone["status"]) + "."
	return out


static func _departed(camp: Campaign) -> Dictionary:
	return camp.team.projects["starship"].departed


## Wer mitflog und wer blieb. Leer, wenn es keine Besatzung gab.
static func crew_line(camp: Campaign) -> String:
	var all: Array = camp.team.crew.members
	if all.is_empty():
		return ""
	if _departed(camp).is_empty():
		return "Eure Besatzung: %s." % _names(all)
	var gone: Array = all.filter(func(id: String) -> bool: return id in camp.team.projects["starship"].aboard)
	var here: Array = all.filter(func(id: String) -> bool: return not id in gone)
	var out := "Niemand aus eurer Besatzung flog mit."
	if not gone.is_empty():
		out = ("An Bord ist %s." if gone.size() == 1 else "An Bord sind %s.") % _names(gone)
	if not here.is_empty():
		out += " " + ("Zu Hause winkt %s." if here.size() == 1 else "Zu Hause winken %s.") % _names(here)
	return out


## Juno, Bo und Theo
static func _names(ids: Array) -> String:
	var names := ids.map(func(id: String) -> String: return Crew.first_name(id))
	return names[0] if names.size() == 1 else "%s und %s" % [", ".join(names.slice(0, -1)), names[-1]]


## Der wertvollste Meilenstein dieser Person: [Name, Woche]. Leer, wenn ihr keiner gelang.
static func best_flight(camp: Campaign, player: int) -> Array:
	var best := {}
	for c in camp.contracts:
		if c["expires"] == 0 and c["done"] > 0 and c["by"] == player and (best.is_empty() or c["money"] > best["money"]):
			best = c
	return [] if best.is_empty() else [best["name"], int(best["done"])]


## Wie Widgets.text(), merkt sich aber, was wo steht.
func _say(ci: CanvasItem, pos: Vector2, s: String, px := 16, col := Style.TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	if s == "":
		return
	W.text(ci, pos, s, px, col, align, width)
	var w := W.text_width(s, px)
	var x := pos.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x += (width - w) * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x += width - w
	said.append([s, Rect2(x, pos.y - px * 0.8, w, px), width])


## Dasselbe für umbrochenen Text in der Mitte, pos ist die linke obere Ecke. Gibt die Zahl der Zeilen zurück.
func _say_all(ci: CanvasItem, pos: Vector2, width: float, s: String, col: Color, most: int) -> int:
	if s == "" or most < 1:
		return 0
	W.para(ci, pos, width, s, col, HORIZONTAL_ALIGNMENT_CENTER, most)
	var n := W.para_lines(s, width)
	said.append([s, Rect2(pos, Vector2(width, n * ROW)), width])      # mit den Zeilen, die abgeschnitten wären
	return mini(n, most)


func draw() -> void:
	var ci: Control = main.overlay
	var s := ci.size
	var camp: Campaign = main.camp
	ci.draw_rect(Rect2(Vector2.ZERO, s), Style.SPACE)
	for m in main.views[0].flight.world.stars:
		ci.draw_mesh(m, Tex.sheet(), Transform2D(0.0, s * 0.5), Color(1, 1, 1, 0.5))
	var center := HORIZONTAL_ALIGNMENT_CENTER
	said.clear()
	var top := verdict(camp)
	_say(ci, Vector2(0, 60), top[0], 44, Style.GOLD, center, s.x)
	var minutes := int(main.play_time / 60.0)
	_say(ci, Vector2(0, 92), top[1], 20, Style.TEXT, center, s.x)
	_say(ci, Vector2(0, 120), crew_line(camp), Style.MEDIUM, Style.TEXT, center, s.x)
	_say(ci, Vector2(0, 148), "Zwölf Wochen, %d Flüge, %d Minute%s Spielzeit" % [camp.progs[0].flights + camp.progs[1].flights, minutes, "" if minutes == 1 else "n"], Style.MEDIUM, Style.DIM, center, s.x)
	var wide := minf(1220.0, s.x - 40.0)
	var x0 := (s.x - wide) * 0.5
	var built := projects(camp)
	# Eine eigene Zeile für mehrere Projekte oder für eines, dessen Zahlen unten nicht in ihr Viertel passen
	var many := built.size() > 1 or built.size() == 1 and W.text_width(built[0][1], Style.MEDIUM) > wide / 4.0 - 12.0
	var strip := 0.0
	if many:
		var room := wide / built.size() - 12.0
		for p in built:
			if p[0] == "Sternenschiff" and not _departed(camp).is_empty():
				p[2] = Ending.MESSAGES.get(camp.team.projects["starship"].dilemma_state, "")      # wie weit es kam, steht schon oben
				if W.para_lines(p[1], room) + W.para_lines(p[2], room) > LINES:
					p[2] = ""               # stand schon im Ende
			strip = maxf(strip, PROJECTS + mini(LINES, W.para_lines(p[1], room) + (W.para_lines(p[2], room) if p[2] != "" else 0)) * ROW)
	var high := s.y - TOP - 128.0 - (strip + 8.0 if many else 0.0)
	for i in 2:
		_draw_player(ci, camp, i, Rect2(x0 if i == 0 else x0 + wide - SIDE, TOP, SIDE, high))
	_draw_goals(ci, camp, Rect2(x0 + SIDE + 12.0, TOP, wide - 2.0 * SIDE - 24.0, high), many)
	_draw_total(ci, camp, Rect2(x0, TOP + high + 12.0, wide, 52), [] if many else built)
	if many:
		_draw_projects(ci, built, Rect2(x0, TOP + high + 72.0, wide, strip))
	if time > READY:
		Report.keys(ci, s.y - 44.0, "zum Titelbild")


## Was jedes Projekt über sich erzählt: [Name, Zahlen, schönster Satz]. Projekte, bei denen nichts passiert ist, fehlen.
static func projects(camp: Campaign) -> Array:
	var out: Array = []
	for p in camp.team.projects.values():
		var told: Array = p.summary()
		if not told.is_empty():
			out.append([p.name, told[0], told[1]])
	return out


## Name, Zahlen und Satz jedes Projekts nebeneinander.
func _draw_projects(ci: Control, list: Array, r: Rect2) -> void:
	ci.draw_rect(r, Style.FIELD)
	var w := r.size.x / list.size()
	for k in list.size():
		var at := r.position + Vector2(k * w, 0)
		if k > 0:
			ci.draw_rect(Rect2(at + Vector2(0, 10), Vector2(1, r.size.y - 20.0)), Style.DIVIDER)
		_say(ci, at + Vector2(0, 21), list[k][0], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		var used := _say_all(ci, at + Vector2(6, 26), w - 12.0, list[k][1], Style.TEXT, LINES)
		_say_all(ci, at + Vector2(6, 26.0 + used * ROW), w - 12.0, list[k][2], Style.GOLD, LINES - used)


func _draw_player(ci: Control, camp: Campaign, i: int, r: Rect2) -> void:
	var p = camp.progs[i]
	ci.draw_rect(r, Style.FIELD)
	ci.draw_rect(r, Color(Style.PLAYERS[i], 0.7), false, 2.0)
	W.player_sign(ci, r.position + Vector2(24, 27), 10.0, i)
	_say(ci, r.position + Vector2(44, 35), "Spieler %d" % (i + 1), 22, Style.PLAYERS[i])
	var st: Dictionary = p.stats
	var rows := [["Flüge", "%d" % st["flights"]], ["Sicher gelandet", "%d" % st["landed"]], ["Abgestürzt", "%d" % st["crashed"]], ["Aufträge", "%d" % st["contracts"]],
		["Verdient", "%d €" % st["money"]], ["Satelliten", "%d" % st["sats"]], ["Angedockt", "%d" % st["docks"]], ["Größte Höhe", main.views[i].dist(p.best_alt)]]
	var pitch := minf(38.0, (r.size.y - 110.0) / rows.size())
	for k in rows.size():
		var y := r.position.y + 52.0 + (k + 0.65) * pitch
		if pitch > 24.0:                # enger stünden die Striche in der Schrift
			ci.draw_rect(Rect2(r.position.x + 16.0, r.position.y + 52.0 + k * pitch, r.size.x - 32.0, 1), Style.DIVIDER)
		_say(ci, Vector2(r.position.x + 16.0, y), rows[k][0], 17, Style.DIM)
		_say(ci, Vector2(r.position.x + 16.0, y), rows[k][1], Style.MEDIUM, Style.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 32.0)
	var best := best_flight(camp, i)
	var foot := Vector2(r.position.x + 16.0, r.end.y - 34.0)
	ci.draw_rect(Rect2(foot - Vector2(0, 19), Vector2(r.size.x - 32.0, 1)), Style.DIVIDER)
	_say(ci, foot, "Bester Flug", 17, Style.DIM)
	if best.is_empty():
		best = ["%s hoch" % main.views[i].dist(p.best_alt) if st["flights"] > 0 else "nicht geflogen", 0]
	else:
		_say(ci, foot, "Woche %d" % best[1], 17, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 32.0)
	_say(ci, foot + Vector2(0, 23), W.fit(best[0], Style.MEDIUM, r.size.x - 32.0), Style.MEDIUM, Style.GOLD)


## Alle Meilensteine in der Reihenfolge, in der sie gelangen, danach die offenen. Wird es dafür zu eng, stehen die Bauprojekte nur unten
## in ihrer Leiste (listed).
func _draw_goals(ci: Control, camp: Campaign, r: Rect2, listed: bool) -> void:
	W.card(ci, r, false, Style.FIELD)
	var goals := camp.contracts.filter(func(c: Dictionary) -> bool: return c["expires"] == 0)
	var got := goals.filter(func(c: Dictionary) -> bool: return c["done"] > 0).size()      # die Chronik nennt auch Bauprojekte
	_say(ci, r.position + Vector2(18, 30), "Meilensteine: %d von %d" % [got, goals.size()], 20)
	var rows: Array = camp.chronicle.map(func(e: Array) -> Array: return [e[2], "Woche %d" % e[0], e[1]])
	for c in goals:
		if c["done"] == 0:
			rows.append([c["name"], "offen", -1])
	if listed and ceili(rows.size() / 2.0) * LINE > r.size.y - 52.0:
		rows = rows.filter(func(e: Array) -> bool: return not e[0].begins_with(BUILT))
	var down := ceili(rows.size() / 2.0)
	var pitch := minf(34.0, (r.size.y - 52.0) / down)
	var w := (r.size.x - 48.0) * 0.5
	for k in rows.size():
		var at := r.position + Vector2(18.0 + (k / down) * (w + 12.0), 46.0 + (k % down + 0.68) * pitch)
		var on: bool = rows[k][2] >= 0
		if on:
			W.player_sign(ci, at + Vector2(7, -5), 6.0, rows[k][2])
		else:
			Symbols.draw(ci, "kreuz", at + Vector2(7, -5), 5.0, Style.DIM)
		_say(ci, at + Vector2(22, 0), W.fit(rows[k][0], Style.SMALL, w - 30.0 - W.text_width(rows[k][1], Style.SMALL)), Style.SMALL, Style.TEXT if on else Style.DIM)
		_say(ci, at, rows[k][1], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, w)


func _draw_total(ci: Control, camp: Campaign, r: Rect2, built: Array) -> void:
	ci.draw_rect(r, Style.FIELD)
	var levels := 0
	var all := 0
	var open: Array = camp.progs[0].branches()                 # was ihr nie öffnen konntet, zählt nicht
	for q in Parts.RESEARCH.filter(func(r: Dictionary) -> bool: return r.get("branch", "") in [""] + open):
		levels += camp.team.level(q["id"])
		all += q["costs"].size()
	var cells := [["Zusammen verdient", "%d €" % camp.team.earned], ["Forschung", "%d von %d" % [levels, all]], ["Satelliten", "%d" % camp.team.sats]]
	# Ein einzelnes kurzes Projekt passt noch mit in diese Zeile, sonst stehen sie darunter.
	if built.size() == 1:
		cells.append([built[0][0], built[0][1]])
	var w := r.size.x / cells.size()
	for k in cells.size():
		_say(ci, r.position + Vector2(k * w, 21), cells[k][0], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		_say(ci, r.position + Vector2(k * w, 43), cells[k][1], Style.MEDIUM, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
