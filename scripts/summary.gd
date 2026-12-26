extends RefCounted
## Bilanz nach der letzten Woche: was das Team erreicht hat und was nicht, dazu die Zahlen jedes Spielers. Zeichnet auf main.overlay.

const Campaign = preload("res://scripts/campaign.gd")
const Parts = preload("res://scripts/parts.gd")
const Style = preload("res://scripts/style.gd")
const Symbols = preload("res://scripts/symbols.gd")
const Tex = preload("res://scripts/textures.gd")
const W = preload("res://scripts/widgets.gd")
const Report = preload("res://scripts/report.gd")

const READY := 1.5                  # frühestens ab hier geht es mit der Taste weiter
const SIDE := 268.0
const TOP := 150.0
const PROJECTS := 84.0              # Höhe der Leiste mit den Projekten, wenn es mehr als die Station gibt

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


func open() -> void:
	time = 0.0


func step(delta: float) -> void:
	time += delta


func press() -> bool:
	return time > READY


## Überschrift und Satz, ehrlich nach dem, was wirklich gelang.
static func verdict(camp: Campaign) -> Array:
	for r in RANKS:
		if camp.find(r[0])["done"] > 0:
			return [r[1], r[2]]
	return ["ZWÖLF WOCHEN SIND VORBEI", "Den Weltraum habt ihr diesmal nicht erreicht."]


func draw() -> void:
	var ci: Control = main.overlay
	var s := ci.size
	var camp: Campaign = main.camp
	ci.draw_rect(Rect2(Vector2.ZERO, s), Style.SPACE)
	for m in main.views[0].flight.world.stars:
		ci.draw_mesh(m, Tex.sheet(), Transform2D(0.0, s * 0.5), Color(1, 1, 1, 0.5))
	var center := HORIZONTAL_ALIGNMENT_CENTER
	var said := verdict(camp)
	W.text(ci, Vector2(0, 66), said[0], 44, Style.GOLD, center, s.x)
	var minutes := int(main.play_time / 60.0)
	W.text(ci, Vector2(0, 100), said[1], 20, Style.TEXT, center, s.x)
	W.text(ci, Vector2(0, 126), "Zwölf Wochen, %d Flüge, %d Minute%s Spielzeit" % [camp.progs[0].flights + camp.progs[1].flights, minutes, "" if minutes == 1 else "n"], Style.MEDIUM, Style.DIM, center, s.x)
	var wide := minf(1220.0, s.x - 40.0)
	var x0 := (s.x - wide) * 0.5
	var built := projects(camp)
	# Eine eigene Zeile für mehrere Projekte oder für eines, dessen Zahlen unten nicht in ihr Viertel passen
	var many := built.size() > 1 or built.size() == 1 and W.text_width(built[0][1], Style.MEDIUM) > wide / 4.0 - 12.0
	var high := s.y - TOP - 128.0 - (PROJECTS + 8.0 if many else 0.0)
	for i in 2:
		_draw_player(ci, camp, i, Rect2(x0 if i == 0 else x0 + wide - SIDE, TOP, SIDE, high))
	_draw_goals(ci, camp, Rect2(x0 + SIDE + 12.0, TOP, wide - 2.0 * SIDE - 24.0, high))
	_draw_total(ci, camp, Rect2(x0, TOP + high + 12.0, wide, 52), [] if many else built)
	if many:
		_draw_projects(ci, built, Rect2(x0, TOP + high + 72.0, wide, PROJECTS))
	if time > READY:
		Report.keys(ci, s.y - 44.0, "zum Titelbild")


## Was jedes Projekt über sich erzählt: [Name, Zahlen, schönster Satz]. Projekte, bei denen nichts passiert ist, fehlen.
static func projects(camp: Campaign) -> Array:
	var out: Array = []
	for p in camp.team.projects.values():
		var said: Array = p.summary()
		if not said.is_empty():
			out.append([p.name, said[0], said[1]])
	return out


func _draw_projects(ci: Control, list: Array, r: Rect2) -> void:
	ci.draw_rect(r, Style.FIELD)
	var w := r.size.x / list.size()
	for k in list.size():
		var at := r.position + Vector2(k * w, 0)
		if k > 0:
			ci.draw_rect(Rect2(at + Vector2(0, 10), Vector2(1, r.size.y - 20.0)), Style.DIVIDER)
		W.text(ci, at + Vector2(0, 21), list[k][0], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		W.text(ci, at + Vector2(0, 41), W.fit(list[k][1], Style.SMALL, w - 12.0), Style.SMALL, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
		W.para(ci, at + Vector2(6, 45), w - 12.0, list[k][2], Style.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 2)


func _draw_player(ci: Control, camp: Campaign, i: int, r: Rect2) -> void:
	var p = camp.progs[i]
	ci.draw_rect(r, Style.FIELD)
	ci.draw_rect(r, Color(Style.PLAYERS[i], 0.7), false, 2.0)
	W.player_sign(ci, r.position + Vector2(24, 27), 10.0, i)
	W.text(ci, r.position + Vector2(44, 35), "Spieler %d" % (i + 1), 22, Style.PLAYERS[i])
	var st: Dictionary = p.stats
	var rows := [["Flüge", "%d" % st["flights"]], ["Sicher gelandet", "%d" % st["landed"]], ["Abgestürzt", "%d" % st["crashed"]], ["Aufträge", "%d" % st["contracts"]],
		["Verdient", "%d €" % st["money"]], ["Satelliten", "%d" % st["sats"]], ["Angedockt", "%d" % st["docks"]], ["Größte Höhe", main.views[i].dist(p.best_alt)]]
	var pitch := minf(41.0, (r.size.y - 58.0) / rows.size())
	for k in rows.size():
		var y := r.position.y + 52.0 + (k + 0.65) * pitch
		ci.draw_rect(Rect2(r.position.x + 16.0, r.position.y + 52.0 + k * pitch, r.size.x - 32.0, 1), Style.DIVIDER)
		W.text(ci, Vector2(r.position.x + 16.0, y), rows[k][0], 17, Style.DIM)
		W.text(ci, Vector2(r.position.x + 16.0, y), rows[k][1], Style.MEDIUM, Style.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 32.0)


## Alle Meilensteine in der Reihenfolge, in der sie gelangen, danach die offenen.
func _draw_goals(ci: Control, camp: Campaign, r: Rect2) -> void:
	W.card(ci, r, false, Style.FIELD)
	var goals := camp.contracts.filter(func(c: Dictionary) -> bool: return c["expires"] == 0)
	var got := goals.filter(func(c: Dictionary) -> bool: return c["done"] > 0).size()      # die Chronik nennt auch Bauprojekte
	W.text(ci, r.position + Vector2(18, 30), "Meilensteine: %d von %d" % [got, goals.size()], 20)
	var rows: Array = camp.chronicle.map(func(e: Array) -> Array: return [e[2], "Woche %d" % e[0], e[1]])
	for c in goals:
		if c["done"] == 0:
			rows.append([c["name"], "offen", -1])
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
		W.text(ci, at + Vector2(22, 0), W.fit(rows[k][0], Style.SMALL, w - 30.0 - W.text_width(rows[k][1], Style.SMALL)), Style.SMALL, Style.TEXT if on else Style.DIM)
		W.text(ci, at, rows[k][1], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, w)


func _draw_total(ci: Control, camp: Campaign, r: Rect2, built: Array) -> void:
	ci.draw_rect(r, Style.FIELD)
	var levels := 0
	var all := 0
	for q in Parts.RESEARCH:
		levels += camp.team.level(q["id"])
		all += q["costs"].size()
	var cells := [["Zusammen verdient", "%d €" % camp.team.earned], ["Forschung", "%d von %d" % [levels, all]], ["Satelliten", "%d" % camp.team.sats]]
	# Ein einzelnes kurzes Projekt passt noch mit in diese Zeile, sonst stehen sie darunter.
	if built.size() == 1:
		cells.append([built[0][0], built[0][1]])
	var w := r.size.x / cells.size()
	for k in cells.size():
		W.text(ci, r.position + Vector2(k * w, 21), cells[k][0], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_CENTER, w)
		W.text(ci, r.position + Vector2(k * w, 43), cells[k][1], Style.MEDIUM, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
