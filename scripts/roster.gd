extends RefCounted
## Reiter „Besatzung“: wer ihr seid, wer womit beschäftigt ist und was die Einteilung bringt.

const Crew = preload("res://scripts/crew.gd")
const Project = preload("res://scripts/projects/project.gd")
const Goods = preload("res://scripts/goods.gd")
const Style = preload("res://scripts/style.gd")
const W = preload("res://scripts/widgets.gd")
const Symbols = preload("res://scripts/symbols.gd")

const M := 12.0
const LIST := 268.0                 # Breite der Namensliste
const ROW := 50.0
const JOB_ROW := 26.0
## Haut, Haar und Frisur (0 kurz, 1 lang, 2 Locken, 3 Dutt, 4 Bart, 5 Mütze) für die Bilder
const LOOKS := {
	"juno": [Color("f0c9a8"), Color("d9713a"), 1], "emeka": [Color("7a4c33"), Color("241a17"), 4], "bo": [Color("eec79c"), Color("2b2624"), 0], "sanna": [Color("f6d9c2"), Color("f0dc9a"), 3],
	"kaya": [Color("d9a57c"), Color("4a2d20"), 2], "theo": [Color("f0c6a4"), Color("8a8f99"), 5], "rosa": [Color("b97b52"), Color("1f1917"), 3], "ines": [Color("e9bd98"), Color("6b3a2a"), 1],
}

var hangar                          # hangar.gd (ohne Typ wegen gegenseitigem Laden)
var ci: Control
var cursor := 0
var job := 0
var mode := "liste"                 # liste, arbeit (Aufgabe wählen) oder lernen (Verbesserung wählen)


func reset() -> void:
	cursor = 0
	job = 0
	mode = "liste"


func crew() -> Crew:
	return hangar.view.camp.team.crew


func who() -> String:
	cursor = clampi(cursor, 0, maxi(0, crew().members.size() - 1))
	return crew().members[cursor] if not crew().members.is_empty() else ""


## Alle Projekte, bei denen schon etwas steht. Die Station ist immer dabei.
func places() -> Array:
	return hangar.view.camp.team.projects.values().filter(func(p: Project) -> bool: return p.key == "station" or not p.built().is_empty())


## Mögliche Aufgaben: [Kennung, Text]. Alles, was gerade nicht geht, fehlt.
func options(id: String) -> Array:
	var out := [["", "frei"]]
	if id != "rosa":
		for p in 2:
			out.append(["flug%d" % p, "fliegt mit Spieler %d" % (p + 1)])
	var homes := places()
	for st: Project in homes:
		for m in st.built():
			if st.types[m["type"]].has("job"):
				out.append([m["uid"], "%s: %s" % ["arbeitet" if homes.size() == 1 else st.name, m["name"]]])
	return out


# --- Eingaben -------------------------------------------------------------------------

func step() -> void:
	var view = hangar.view
	var id := who()
	if id == "":
		return
	if mode == "lernen" and crew().waiting(id) == "":
		mode = "liste"
	var dy := int(view.pressed("down")) - int(view.pressed("up"))
	var dx := int(view.pressed("right")) - int(view.pressed("left"))
	if view.pressed("remove") or dx < 0 and mode == "arbeit":
		mode = "liste"
		view.sound("click")
		return
	match mode:
		"liste":
			cursor = posmod(cursor + dy, crew().members.size())
			if view.pressed("ok") or dx > 0:
				open(cursor)
		"arbeit":
			job = posmod(job + dy, options(id).size())
			if view.pressed("ok"):
				assign(options(id)[mini(job, options(id).size() - 1)][0])
		"lernen":
			job = posmod(job + dx + dy, 2)
			if view.pressed("ok"):
				learn(job)


func open(i: int) -> void:
	cursor = i
	var id := who()
	mode = "lernen" if crew().waiting(id) != "" else "arbeit"
	job = 0
	if mode == "arbeit":
		for k in options(id).size():
			if options(id)[k][0] == crew().jobs[id]:
				job = k
	hangar.view.sound("click")


func assign(what: String) -> void:
	var id := who()
	var view = hangar.view
	var problem := crew().assign(id, what, view.camp.team.home(what))
	if problem != "":
		hangar._say(problem, "kreuz")
		return
	mode = "liste"
	view.sound("buy")
	hangar._say("%s: %s" % [Crew.first_name(id), job_text(id)], "haken")
	view.saved_state.emit()


func learn(k: int) -> void:
	var id := who()
	var what := crew().waiting(id)
	if what == "":
		return
	var pick: String = Crew.PICKS[what].keys()[k]
	crew().choose(id, pick)
	mode = "liste"
	hangar.view.sound("buy")
	hangar._say("%s hat gelernt: %s" % [Crew.first_name(id), Crew.PICKS[what][pick][0]], "haken")
	hangar.view.saved_state.emit()


func job_text(id: String) -> String:
	var j: String = crew().jobs[id]
	for o in options(id):
		if o[0] == j:
			return o[1]
	return "frei"


func help(l: Dictionary) -> Array:
	match mode:
		"arbeit": return [[l["move"], "Aufgabe"], [l["ok"], "einteilen"], [l["remove"], "zurück"]]
		"lernen": return [[l["move"], "wählen"], [l["ok"], "lernen"], [l["remove"], "zurück"]]
	return [[l["move"], "Person"], [l["ok"], "einteilen"]]


func hint() -> String:
	var homes := places()
	var full := homes.map(func(p: Project) -> String:
		var there := crew().members.filter(func(id: String) -> bool: return not p.find(crew().jobs[id]).is_empty()).size()
		var room: int = p.measure(p.built())["platz"]
		return "Auf der Station arbeiten %d von höchstens %d" % [there, room] if homes.size() == 1 else "%s %d von %d" % [p.name, there, room])
	return (", ".join(full) if homes.size() == 1 else "Plätze: " + ", ".join(full)) + ". Wer in dieser Woche geflogen ist, zählt erst ab der nächsten im Modul."


# --- Zeichnen --------------------------------------------------------------------------

func draw(top: float, bottom: float) -> void:
	ci = hangar
	if crew().members.is_empty():
		W.text(ci, Vector2(0, top + 80), "Noch niemand dabei", Style.LARGE, Style.TEXT, HORIZONTAL_ALIGNMENT_CENTER, ci.size.x)
		return
	var week: int = hangar.view.camp.week
	for i in crew().members.size():
		var id: String = crew().members[i]
		var r := Rect2(M, top + i * (ROW + 4.0), LIST, ROW)
		W.card(ci, r, i == cursor and mode == "liste", Style.SELECTED if i == cursor else Style.PANEL)
		portrait(ci, r.position + Vector2(26, 25), 20.0, id)
		W.text(ci, r.position + Vector2(54, 20), Crew.first_name(id), Style.MEDIUM)
		W.text(ci, r.position + Vector2(0, 20), Crew.PEOPLE[id]["role"], Style.SMALL, Style.DIM, HORIZONTAL_ALIGNMENT_RIGHT, LIST - 10.0)
		var away := crew().away(id, week)
		var line := away if away != "" else job_text(id)
		var tone := Style.BAD if away != "" else (Style.DIM if crew().jobs[id] == "" else Style.TEXT)
		if crew().waiting(id) != "":
			line = "kann etwas Neues lernen"
			tone = Style.GOLD
		W.text(ci, r.position + Vector2(54, 40), W.fit(line, Style.SMALL, LIST - 62.0), Style.SMALL, tone)
		hangar.hits.append([r, open.bind(i)])
	_draw_person(Rect2(M + LIST + 10.0, top, ci.size.x - 2.0 * M - LIST - 10.0, bottom - top))


func _draw_person(r: Rect2) -> void:
	W.card(ci, r)
	var id := who()
	var p: Dictionary = Crew.PEOPLE[id]
	portrait(ci, r.position + Vector2(44, 44), 34.0, id)
	W.text(ci, r.position + Vector2(90, 32), p["name"], Style.MEDIUM)
	W.text(ci, r.position + Vector2(90, 52), p["role"], Style.SMALL, Style.DIM)
	var x := r.position.x + 14.0
	var y := r.position.y + 92.0
	for k in ["good", "bad"]:
		Symbols.draw(ci, "haken" if k == "good" else "kreuz", Vector2(x + 6.0, y + 9.0), 6.0, Style.GOOD if k == "good" else Style.BAD)
		y += W.para(ci, Vector2(x + 22.0, y), r.size.x - 46.0, Crew.about(id, k), Style.TEXT, HORIZONTAL_ALIGNMENT_LEFT, 3) + 5.0
	y += 16.0
	for what in ["flug", "modul"]:
		var have: Array = crew().picks[id][what]
		var n: int = crew().xp[id][what]
		var next := "" if have.size() >= Crew.STEPS[what].size() else " von %d" % Crew.STEPS[what][have.size()]
		var s := "%s: %d%s" % ["Flüge" if what == "flug" else "Wochen im Modul", n, next]
		if not have.is_empty():
			s += " (%s)" % ", ".join(have.map(func(q: String) -> String: return Crew.PICKS[what][q][0]))
		W.text(ci, Vector2(x, y), W.fit(s, Style.SMALL, r.size.x - 28.0), Style.SMALL, Style.DIM)
		y += 19.0
	y += 4.0
	if mode == "lernen" or crew().waiting(id) != "":
		_draw_learn(Rect2(r.position.x, y, r.size.x, r.end.y - y), id)
	else:
		_draw_jobs(Rect2(r.position.x + 10.0, y, r.size.x - 20.0, r.end.y - y - 8.0), id)


func _draw_learn(r: Rect2, id: String) -> void:
	var what := crew().waiting(id)
	W.text(ci, r.position + Vector2(14, 14), "Übung macht sich bezahlt. Such eins aus:", Style.SMALL, Style.GOLD)
	for k in 2:
		var q: Array = Crew.PICKS[what].values()[k]
		var b := Rect2(r.position + Vector2(10, 26 + k * 66.0), Vector2(r.size.x - 20.0, 60))
		var on := mode == "lernen" and k == job
		W.card(ci, b, on, Style.SELECTED if on else Style.BACK)
		W.text(ci, b.position + Vector2(12, 24), q[0], Style.MEDIUM)
		W.text(ci, b.position + Vector2(12, 45), W.fit(q[1], Style.SMALL, b.size.x - 20.0), Style.SMALL, Style.DIM)
		hangar.hits.append([b, learn.bind(k)])


## Aufgaben mit dem, was sie dem Projekt in einer normalen Woche bringen, im Vergleich dazu, dass die Person frei hat.
func _draw_jobs(r: Rect2, id: String) -> void:
	var list := options(id)
	var rows := int(r.size.y / JOB_ROW)
	job = clampi(job, 0, list.size() - 1)
	var first := clampi(job - rows + 2, 0, maxi(0, list.size() - rows)) if mode == "arbeit" else 0
	for k in mini(rows, list.size() - first):
		var i := first + k
		var b := Rect2(r.position.x, r.position.y + k * JOB_ROW, r.size.x, JOB_ROW - 3.0)
		var mine: bool = crew().jobs[id] == list[i][0]
		var on := mode == "arbeit" and i == job
		W.card(ci, b, on, Style.SELECTED if on or mine else Style.BACK)
		var x := b.position.x + 8.0
		if list[i][0].begins_with("flug"):
			W.player_sign(ci, Vector2(x + 5.0, b.get_center().y), 5.0, int(list[i][0].right(1)))
			x += 16.0
		var note := ""
		var tone := Style.GOOD
		var other := crew().worker(list[i][0]) if list[i][0] != "" else ""
		if list[i][0] != "" and not list[i][0].begins_with("flug"):
			var st: Project = hangar.view.camp.team.home(list[i][0])
			var more := _income(id, list[i][0], st)
			var free := _income(id, "", st)
			var parts: Array = []
			for g in more.get("goods", {}):
				var extra: float = more["goods"][g] - free["goods"][g]
				if absf(extra) > 0.04:
					parts.append("%+.1f %s" % [extra, hangar.view.camp.team.base.chains.get(g, Goods.LIST[g])["name"]])
			for q in [["geld", "€"], ["wissen", "Wissen"]]:
				if more[q[0]] != free[q[0]]:
					parts.append("%+d %s" % [more[q[0]] - free[q[0]], q[1]])
			note = " ".join(parts)
			if note.begins_with("-"):
				tone = Style.BAD
		elif other != "" and other != id:
			note = "statt " + Crew.first_name(other)
			tone = Style.DIM
		var room := b.size.x - (x - b.position.x) - W.text_width(note, Style.SMALL) - 20.0
		W.text(ci, Vector2(x, b.position.y + 16.0), W.fit(list[i][1], Style.SMALL, room), Style.SMALL)
		W.text(ci, Vector2(b.position.x, b.position.y + 16.0), note, Style.SMALL, tone, HORIZONTAL_ALIGNMENT_RIGHT, b.size.x - 8.0)
		hangar.hits.append([b, assign.bind(list[i][0])])


## Was dieses Projekt in einer normalen Woche bringt, wenn diese Person die Aufgabe hätte.
func _income(id: String, what: String, st: Project) -> Dictionary:
	var there := {}
	for o in crew().members:
		if o != id and crew().jobs[o] != "" and crew().jobs[o] != what and not crew().jobs[o].begins_with("flug"):
			there[crew().jobs[o]] = o
	if what != "":
		there[what] = id
	return st.measure(st.built(), st.here(there), crew())


## Gesicht im Helm, r ist der Radius des Helms.
static func portrait(on: CanvasItem, c: Vector2, r: float, id: String) -> void:
	var look: Array = LOOKS[id]
	on.draw_circle(c, r, Style.METAL)
	on.draw_circle(c, r * 0.88, Style.SEA_DEEP)
	var face := c + Vector2(0, r * 0.12)
	var hair: Color = look[1]
	match look[2]:
		1:
			on.draw_circle(face + Vector2(0, -r * 0.1), r * 0.62, hair)
			on.draw_rect(Rect2(face + Vector2(-r * 0.62, -r * 0.1), Vector2(r * 1.24, r * 0.6)), hair)
		2:
			for k in 7:
				on.draw_circle(face + Vector2(0, -r * 0.1) + Vector2.from_angle(PI + PI * k / 6.0) * r * 0.48, r * 0.25, hair)
		3:
			on.draw_circle(face + Vector2(0, -r * 0.7), r * 0.2, hair)
			on.draw_circle(face + Vector2(0, -r * 0.1), r * 0.54, hair)
		_: on.draw_circle(face + Vector2(0, -r * 0.12), r * 0.53, hair)
	on.draw_circle(face, r * 0.48, look[0])
	match look[2]:
		4:
			on.draw_arc(face, r * 0.4, 0.15, PI - 0.15, 16, hair, r * 0.18)
		5:
			on.draw_rect(Rect2(face + Vector2(-r * 0.46, -r * 0.5), Vector2(r * 0.92, r * 0.24)), Color.WHITE)
			on.draw_circle(face + Vector2(0, -r * 0.56), r * 0.3, Color.WHITE)
		_:
			on.draw_arc(face, r * 0.4, PI + 0.35, TAU - 0.35, 16, hair, r * 0.17)
	for side in [-1.0, 1.0]:
		on.draw_circle(face + Vector2(side * r * 0.18, -r * 0.02), r * 0.06, Style.BACK)
	on.draw_arc(face + Vector2(0, r * 0.1), r * 0.16, 0.4, PI - 0.4, 10, Style.BACK, maxf(1.0, r * 0.05))
	on.draw_arc(c, r * 0.76, PI * 1.08, PI * 1.38, 10, Color(1, 1, 1, 0.55), r * 0.08)
