extends RefCounted
## Grundgerüst für alle Bauprojekte: Module auf einem Raster, was sie leisten, das laufende Projekt und die Fragen,
## die campaign.gd jedem Projekt stellt. Ein neues Projekt ist eine eigene Datei, die von hier erbt und nur ändert,
## was bei ihm anders ist. Die Anleitung steht in docs/koop-plan.md unter „Etwas Neues bauen“.
##
## Drei Regeln bestimmen, was ein Grundriss taugt. Ein Projekt tauscht höchstens eine davon aus:
## Strom (power): jedes Modul braucht welchen, Solar liefert nur mit freiem Platz daneben.
## Nachbarn (yields): laute Module stören Labor und Wohnen, manche Nachbarn helfen einander.
## Gleichgewicht (balance): Liegt der Schwerpunkt neben dem Kern, dreht sich das Ganze, und das Andocken wird schwerer.
##
## Zustände eines Moduls: "plan" (nur eingezeichnet), "bereit" (gebaut, liegt in der Werkstatt), "gebaut" (steht an seinem Platz).
## c ist überall die Kampagne aus campaign.gd. Sie bleibt ohne Typ, weil sich die Skripte sonst im Kreis laden.

const Parts = preload("res://scripts/parts.gd")
const Crew = preload("res://scripts/crew.gd")

const COLS := 7
const ROWS := 5
const CORE := Vector2i(3, 2)
const CELL := 6.0                   # Kantenlänge eines Moduls in Metern
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const DIR_NAMES: Array[String] = ["rechts", "unten", "links", "oben"]

const QUIET := ["labor", "sternwarte", "wohnen"]
## Gute Nachbarn: Modul -> [wer daneben hilft, Faktor]. Wohnen und Tank rechnen eigens.
const FRIENDS := {"werk": ["tank", 1.25]}
const NOISE := 0.25                 # so viel Ertrag kostet jeder laute Nachbar
const ALONE := 0.4                  # Ertrag, wenn niemand dort arbeitet
const CALM := 0.35                  # so weit darf der Schwerpunkt neben dem Kern liegen, in Feldern
const SPIN := 1.0                   # Grad je Sekunde für jedes Feld darüber
const SPIN_MAX := 1.5

const KINDS: Array[String] = ["forschung", "industrie", "menschen"]
const GOAL_NAMES := {"platz": "Plätze", "docks": "Docks", "wissen": "Wissen je Woche", "geld": "€ je Woche", "tank": " % Tankfüllung", "ketten": "Produktionsketten", "waren": "Waren je Woche", "sterne": "Sterne", "strom": "Strom reicht"}
## Reihenfolge der Fragen am Montag, die kleinste zuerst.
const DILEMMA := 0                  # etwas ist passiert und wartet auf eure Antwort
const FOLLOW := 1                   # zu einer Entscheidung fehlt noch etwas, etwa die Richtung
const START := 2                    # ein neues Projekt beginnt
const AGAIN := 3                    # nichts Neues da, also ein bestehendes erweitern

const COLORS := 6                   # Farben zum Aussuchen, siehe craft.gd

const LINE_AFTER := 2               # so viele Module müsst ihr von Hand bringen, dann gibt es Frachtlinien
const LINE_COST := 250              # je Linie und Woche

var key := ""                       # Name im Verzeichnis index.gd
var name := ""                      # so heißt es im Spiel
var prefix := ""                    # Anfang der Modulkennungen, bei jedem Projekt ein anderer
var types := {}                     # Modularten, siehe TYPES in station.gd
var order: Array = []               # ihre Reihenfolge beim Bauen
var loud: Array = []                # diese Arten stören Labor und Wohnen daneben
var projects := {}                  # die drei Richtungen, siehe PROJECTS in station.gd
var dilemma := {}                   # Zwickmühle zur Hälfte: Antwort -> {title, desc, gain, cost}, siehe SIGNAL in moonbase.gd
var dilemma_stage := ""             # ihr Name in der Besprechung
var dilemma_news := ""              # Meldung, sobald sie auftaucht
var basics := "Dazu genug Strom für alles."          # was jede Richtung außer ihren Zielen verlangt
var cols := COLS
var rows := ROWS

var modules: Array = []
var count := 0                      # vergebene Kennungen
var project := {}                   # {"kind", "lead", "week"}, leer solange keins läuft
var finished: Array = []            # fertige Projekte: [Art, Woche]
var picked := false                 # als Zukunftsprojekt gewählt
var kind := ""                      # Richtung, bleibt nach dem Projekt
var dilemma_state := ""             # "", wartet oder die Antwort
var gifts := 0                      # so viele Module sind noch geschenkt
var manual := 0                     # von Hand angedockte Module
var lines := 0                      # laufende Frachtlinien
var phase := 0.0                    # Lage zur Weltzeit 0 in Grad, damit die Station beim Umbau nicht springt


## Trägt die Tabellen eines Projekts ein, gleich in seinem _init().
func setup(id: String, title: String, start: String, module_types := {}, module_order: Array = [], noisy: Array = [], directions := {}) -> void:
	key = id
	name = title
	prefix = start
	types = module_types
	order = module_order
	loud = noisy
	projects = directions
	dilemma_stage = "zwickmuehle_" + id


# --- Raster --------------------------------------------------------------------

## Feld des Kerns.
func core() -> Vector2i:
	return CORE


## Das erste Modul, an dem alles hängt. Es lässt sich nicht versetzen.
func is_core(uid: String) -> bool:
	return find(uid).get("type", "") == "kern"


static func cell(m: Dictionary) -> Vector2i:
	return Vector2i(m["x"], m["y"])


func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows


## Ein Schritt mit dem Zeiger im Editor. Am Rand ist Schluss, außer der Bauplatz geht rundherum.
func walk(c: Vector2i, d: Vector2i) -> Vector2i:
	return Vector2i(clampi(c.x + d.x, 0, cols - 1), clampi(c.y + d.y, 0, rows - 1))


## Die Module rechts und unterhalb, mit denen sich dieses eine Kante teilt: [Richtung, Modul]
func shared_edges(list: Array, m: Dictionary) -> Array:
	return [Vector2i.RIGHT, Vector2i.DOWN].map(func(d: Vector2i) -> Array: return [d, find_at(list, cell(m) + d)]).filter(func(e: Array) -> bool: return not e[1].is_empty())


func at(c: Vector2i) -> Dictionary:
	return find_at(modules, c)


static func find_at(list: Array, c: Vector2i) -> Dictionary:
	for m in list:
		if m["x"] == c.x and m["y"] == c.y:
			return m
	return {}


func find(uid: String) -> Dictionary:
	for m in modules:
		if m["uid"] == uid:
			return m
	return {}


func built() -> Array:
	return modules.filter(func(m: Dictionary) -> bool: return m["state"] == "gebaut")


## Hängen alle Module eines Grundrisses am Kern?
func connected(list: Array) -> bool:
	var open: Array = [core()]
	var seen := {core(): true}
	while not open.is_empty():
		var c: Vector2i = open.pop_back()
		for d in DIRS:
			if not seen.has(c + d) and not find_at(list, c + d).is_empty():
				seen[c + d] = true
				open.append(c + d)
	return seen.size() == list.size()


## Darf ein Modul auf dieses Feld? uid ist "" für ein neues. Leerer Text heißt: ja.
func place_problem(uid: String, c: Vector2i) -> String:
	if is_core(uid):
		return "Der Kern bleibt, wo er ist"
	if not inside(c):
		return "Außerhalb des Bauplatzes"
	var there := at(c)
	if not there.is_empty() and there["uid"] != uid:
		return "Hier steht schon etwas"
	var rest: Array = modules.filter(func(m: Dictionary) -> bool: return m["uid"] != uid)
	if not DIRS.any(func(d: Vector2i) -> bool: return not find_at(rest, c + d).is_empty()):
		return "Module müssen aneinander hängen"
	var me := find(uid)
	if me.is_empty():
		return ""
	var moved := me.duplicate()
	moved["x"] = c.x
	moved["y"] = c.y
	if not connected(rest + [moved]):
		return "Dann hinge ein Teil der Station lose im All"
	if me["state"] == "gebaut" and not connected(built().filter(func(m: Dictionary) -> bool: return m["uid"] != uid) + [moved]):
		return "Hier hätte es keinen Halt an fertigen Modulen"
	return ""


func remove_problem(uid: String) -> String:
	var m := find(uid)
	if m.is_empty() or m["state"] == "gebaut":
		return "Angedockte Module könnt ihr versetzen, aber nicht wegnehmen"
	if not connected(modules.filter(func(o: Dictionary) -> bool: return o["uid"] != uid)):
		return "Daran hängen noch andere Module"
	return ""


## Zeichnet ein neues Modul ein und gibt seine Kennung zurück, "" wenn es nicht geht.
func add(type: String, c: Vector2i) -> String:
	if place_problem("", c) != "" or not type in allowed():
		return ""
	count += 1
	var uid := "%s%d" % [prefix, count]
	modules.append({"uid": uid, "type": type, "x": c.x, "y": c.y, "name": types[type]["name"], "color": 0, "state": "plan", "by": -1, "side": -1, "again": false})
	return uid


## Diese Arten könnt ihr gerade bauen. Das besondere Modul gibt es nur, während sein Projekt läuft.
func allowed() -> Array:
	return order.filter(func(t: String) -> bool: return not types[t].has("only") or project.get("kind", "") == types[t]["only"])


## Was dagegen spricht, ein fertiges Modul gerade jetzt zu seinem Bauplatz zu fliegen. Leerer Text heißt: nichts.
func flight_problem(_c) -> String:
	return ""


# --- Anfliegen ---------------------------------------------------------------------

## Was außer Geld und Forschung dagegen spricht, dieses eingezeichnete Modul jetzt zu bauen, egal ob mit Geld oder aus Bauteilen.
## Leerer Text heißt: nichts.
func build_problem(_uid: String) -> String:
	return ""


## Seiten, von denen ein Modul auf dieses Feld geschoben werden kann, als Nummern aus DIRS.
## Gegenüber muss ein fertiges Modul stehen, und der Weg von außen muss frei sein.
func approaches(uid: String) -> Array:
	var c := cell(find(uid))
	var fixed := built()
	var out: Array = []
	for i in 4:
		if find_at(fixed, c - DIRS[i]).is_empty():
			continue
		var free := true
		var step := c + DIRS[i]
		while inside(step):
			free = free and find_at(fixed, step).is_empty()
			step += DIRS[i]
		if free:
			out.append(i)
	return out


## Von hier kommt das Modul: die gewählte Seite, sonst die erste freie. -1, wenn gerade kein Weg hinführt.
func approach(uid: String) -> int:
	var all := approaches(uid)
	if all.is_empty():
		return -1
	var want: int = find(uid)["side"]
	return want if want in all else all[0]


## Mitte eines Feldes in Metern vom Kern, y nach oben.
static func spot(c: Vector2i) -> Vector2:
	return Vector2(c.x - CORE.x, CORE.y - c.y) * CELL


## Alles, was docking.gd zum Anflug auf dieses Modul braucht. {} ohne Weg.
func berth(uid: String) -> Dictionary:
	var side := approach(uid)
	if side < 0:
		return {}
	var out := Vector2(DIRS[side].x, -DIRS[side].y)
	return {"uid": uid, "port": spot(cell(find(uid))) - out * CELL * 0.5, "normal": out, "spin": spin(), "phase": phase, "boxes": built().map(func(m: Dictionary) -> Vector2: return spot(cell(m)))}


## Drehung der fertigen Station in Grad je Sekunde, im Uhrzeigersinn negativ.
func spin() -> float:
	return measure(built(), {}, {})["spin"]


## Lage der Station zu einer Weltzeit, gegen den Uhrzeigersinn im Bogenmaß.
func angle_at(time: float) -> float:
	return deg_to_rad(fmod(phase + spin() * time, 360.0))


## Nach einem Umbau dreht sie sich vielleicht anders. Zu dieser Weltzeit liegt sie trotzdem so wie zuvor.
func hold_turn(angle: float, time: float) -> void:
	phase = fmod(rad_to_deg(angle) - spin() * time, 360.0)


# --- Was ein Grundriss leistet ---------------------------------------------------------

## Rechnet einen Grundriss durch. staff ordnet Modulen zu, wer dort arbeitet (uid -> Name aus crew.gd), crew ihre Eigenheiten.
## Ohne crew gilt überall eine Durchschnittskraft, so zählen die Projekte.
func measure(list: Array, staff := {}, crew = {}) -> Dictionary:
	var out := {"strom": 0, "bedarf": 0, "platz": 0, "docks": 0, "wissen": 0.0, "geld": 0.0, "tank": 0, "spin": 0.0, "off": Vector2.ZERO, "yield": {}, "dark": [], "notes": {}}
	power(list, staff, crew, out)
	yields(list, staff, crew, out)
	out["tank"] = mini(100, out["tank"])
	out["wissen"] = roundi(out["wissen"])
	out["geld"] = roundi(out["geld"])
	balance(list, out)
	return out


## Erste Regel: Wer liefert Strom, wer braucht ihn, was bleibt dunkel.
func power(list: Array, staff: Dictionary, crew, out: Dictionary) -> void:
	out["strom"] = 2
	var wants := {}
	for m in list:
		var need: int = types[m["type"]]["need"]
		if not crew is Dictionary and staff.has(m["uid"]):
			need = maxi(0, need - crew.count_pick(staff[m["uid"]], "modul", "spar"))
		wants[m["uid"]] = need
		out["bedarf"] += need
		if m["type"] == "solar":
			var free := DIRS.filter(func(d: Vector2i) -> bool: return find_at(list, cell(m) + d).is_empty()).size()
			out["strom"] += mini(4, free * 2)
			if free < 2:
				out["notes"][m["uid"]] = ["Zugebaut: liefert nur %d Strom" % (free * 2)]
	# Reicht der Strom nicht, bleiben die zuletzt eingezeichneten Module dunkel.
	var left: int = out["strom"]
	for m in list:
		if wants[m["uid"]] > left:
			out["dark"].append(m["uid"])
		else:
			left -= wants[m["uid"]]


## Zweite Regel: Ertrag, Plätze und Docks, je nach Nachbarn und Leuten.
func yields(list: Array, staff: Dictionary, crew, out: Dictionary) -> void:
	var plain: bool = crew is Dictionary
	var room := "" if plain else room_of(list, staff, "emeka")
	for m in list:
		var t: Dictionary = types[m["type"]]
		var uid: String = m["uid"]
		var notes: Array = out["notes"].get(uid, [])
		out["notes"][uid] = notes
		if uid in out["dark"]:
			notes.append("Kein Strom")
			out["yield"][uid] = 0.0
			continue
		var beside := around(list, m)
		var noise: Array = beside.filter(func(o: Dictionary) -> bool: return o["type"] in loud or o["uid"] == room)
		var f := 1.0
		if m["type"] in QUIET and not noise.is_empty():
			f -= NOISE * noise.size()
			for o in noise:
				notes.append("Lärm von nebenan: %s" % ("Emeka schnarcht" if o["uid"] == room else o["name"]))
		if FRIENDS.has(m["type"]) and beside.any(func(o: Dictionary) -> bool: return o["type"] == FRIENDS[m["type"]][0]):
			f *= FRIENDS[m["type"]][1]
			notes.append("%s daneben hilft" % types[FRIENDS[m["type"]][0]]["name"])
		if t.has("job") and not plain:
			f *= crew.output(m, beside, staff, notes)
		out["yield"][uid] = maxf(0.0, f)
		out["wissen"] += t.get("wissen", 0) * maxf(0.0, f)
		out["geld"] += t.get("geld", 0) * maxf(0.0, f)
		match m["type"]:
			"kern":
				out["platz"] += 2
				out["docks"] += 1
			"dock": out["docks"] += 1
			"wohnen":
				var beds := 2
				if beside.any(func(o: Dictionary) -> bool: return o["type"] == "garten"):
					beds += 1
					notes.append("Garten daneben: ein Platz mehr")
				if not noise.is_empty():
					beds -= 1
				out["platz"] += beds
			"tank":
				var by_dock := beside.any(func(o: Dictionary) -> bool: return o["type"] == "dock")
				out["tank"] += 75 if by_dock else 50
				if by_dock:
					notes.append("Dock daneben: füllt mehr")
		if m["type"] != "tank":
			out["tank"] += int(t.get("fuel", 0.0) * 100.0)
		out["platz"] += t.get("seats", 0)


## Dritte Regel: Neben dem Kern liegt der Schwerpunkt schlecht, dann dreht sich alles.
func balance(list: Array, out: Dictionary) -> void:
	var weight := 0.0
	var pull := Vector2.ZERO
	for m in list:
		var mass: float = types[m["type"]]["mass"]
		weight += mass
		pull += Vector2(cell(m) - core()) * mass
	var off := pull / maxf(weight, 0.1)
	out["off"] = off
	if off.length() > CALM:
		out["spin"] = minf(SPIN_MAX, (off.length() - CALM) * SPIN + 0.2) * (-1.0 if off.x > 0.0 or off.x == 0.0 and off.y > 0.0 else 1.0)


## Die Module auf den vier Feldern neben diesem.
func around(list: Array, m: Dictionary) -> Array:
	return DIRS.map(func(d: Vector2i) -> Dictionary: return find_at(list, cell(m) + d)).filter(func(o: Dictionary) -> bool: return not o.is_empty())


## Nur die Leute, die hier arbeiten. Station und Mondbasis teilen sich eine Besatzung.
func here(staff: Dictionary) -> Dictionary:
	var out := {}
	for uid in staff:
		if not find(uid).is_empty():
			out[uid] = staff[uid]
	return out


## Wo jemand schläft: im ersten Wohnmodul, sonst im Kern. "" wenn diese Person nicht auf der Station ist.
static func room_of(list: Array, staff: Dictionary, who: String) -> String:
	if not who in staff.values():
		return ""
	for m in list:
		if m["type"] == "wohnen":
			return m["uid"]
	return "kern"


# --- Projekt ------------------------------------------------------------------------

## Was eine Projektart gerade verlangt: Eigenschaft -> Wert.
func goal(kind: String) -> Dictionary:
	var n := finished.filter(func(f: Array) -> bool: return f[0] == kind).size()
	var out: Dictionary = projects[kind]["goal"].duplicate()
	for k in projects[kind]["extra"]:
		out[k] += projects[kind]["extra"][k] * n
	return out


## Zeilen für die Anzeige: [Eigenschaft, Stand, Ziel, erfüllt]. Der Strom muss immer reichen.
func checklist(list: Array) -> Array:
	if project.is_empty():
		return []
	var now := measure(list)
	var out: Array = []
	var want := goal(project["kind"])
	for k in want:
		out.append([k, now[k], want[k], now[k] >= want[k]])
	out.append(["strom", now["strom"], now["bedarf"], now["bedarf"] <= now["strom"]])
	return out


func complete() -> bool:
	return not project.is_empty() and checklist(built()).all(func(r: Array) -> bool: return r[3])


# --- Fragen der Kampagne --------------------------------------------------------------

## Was dieses Projekt am Montag wissen will: {"stage", "options", "rank"}, {} wenn nichts. stage ist der Name des Schritts in
## der Besprechung, options sind die Antworten, rank die Reihenfolge (DILEMMA, FOLLOW, START oder AGAIN).
func question(_c) -> Dictionary:
	if dilemma_state == "wartet":
		return {"stage": dilemma_stage, "options": dilemma.keys(), "rank": DILEMMA}
	if picked and kind == "":
		return {"stage": "richtung", "options": KINDS, "rank": FOLLOW}
	return {}


## Beide haben sich entschieden, who hat dieses Projekt geleitet.
func answer(c, stage: String, choice: String, who: int) -> void:
	if stage == dilemma_stage:
		dilemma_state = choice
		solve(c, choice)
	else:
		start(c, choice, who)


## Wird hier gebaut oder ist es schon beschlossen? Solange beginnt kein anderes Projekt.
func busy() -> bool:
	return not project.is_empty() or picked and kind == ""


## Baubeginn in dieser Richtung.
func start(c, what: String, who: int) -> void:
	kind = what
	project = {"kind": what, "lead": who, "week": c.week}


## Folgen der Zwickmühle.
func solve(_c, _choice: String) -> void:
	pass


## Ist das Projekt halb fertig? Dann kommt die Zwickmühle. Hier: Die Ziele sind im Schnitt halb erreicht.
func half() -> bool:
	if project.is_empty():
		return false
	var rows_now := checklist(built())
	return rows_now.reduce(func(sum: float, r: Array) -> float: return sum + minf(1.0, float(r[1]) / maxf(1.0, r[2])), 0.0) >= rows_now.size() * 0.5


## Meldet die Zwickmühle für den nächsten Montag an, wenn es so weit ist.
func check_dilemma(c) -> void:
	if not dilemma.is_empty() and dilemma_state == "" and not project.is_empty() and half():
		dilemma_state = "wartet"
		c.news.append([-1, dilemma_news])


## Eigene Aufträge für diese Woche, Einträge wie in campaign._weekly(). Lohn ist der Endbetrag. Höchstens
## campaign.PROJECT_OFFERS kommen auf die Tafel, jeder ersetzt einen gewöhnlichen. Eine neue Art braucht dazu "text"
## (die Beschreibung) und "need" (wie Advisor.need()).
func offers(_c) -> Array:
	return []


## Die Woche ist um: Einnahmen und Kosten kommen als Zeilen [Text, Geld] in lines, Waren und Ereignisse als [Text, Text]
## in made. staff sind alle, die gearbeitet haben. Gibt das Wissen zurück.
func week(c, staff: Dictionary, lines: Array, _made: Array) -> int:
	var out := measure(built(), here(staff), c.team.crew)
	if out["geld"] > 0:
		lines.append([name, out["geld"]])
	freight(c, lines)
	return out["wissen"]


## Frachtlinien bringen je ein eingezeichnetes Modul, wenn das Konto dafür reicht.
func freight(c, lines: Array) -> void:
	lines_fit()
	var spare: int = c.spare_money(lines)
	for i in self.lines:
		var uid := next_for_line()
		if uid == "":
			break
		var m := find(uid)
		var cost: int = LINE_COST + (0 if m["state"] == "bereit" else price(uid))
		if spare < cost:
			lines.append(["Frachtlinie wartet: zu wenig Geld", 0])
			break
		spare -= cost
		if m["state"] != "bereit" and gifts > 0:      # was schon gebaut ist, war bezahlt
			gifts -= 1
		lines.append(["Frachtlinie bringt %s" % m["name"], -cost])
		c.dock_module(-1, uid)


## Ohne Dock keine Frachtlinie, etwa nach einem Umbau.
func lines_fit() -> void:
	lines = mini(lines, measure(built())["docks"])


## Leerer Text heißt: Eine weitere Frachtlinie ist möglich.
func line_problem() -> String:
	if manual < LINE_AFTER:
		return "Erst zwei Module von Hand andocken, dann geht es auch automatisch"
	return "" if lines < measure(built())["docks"] else "Jede Frachtlinie braucht ein eigenes Dock"


## Hier liegen die Bauteile, aus denen Module ohne Flug entstehen.
func stock(c) -> Dictionary:
	return c.team.goods


## Ein geschenktes Modul wurde gebaut. true heißt: Es steht schon, niemand muss es fliegen.
func unpack(_c, _player: int, _uid: String) -> bool:
	return false


## Das Projekt ist fertig: zahlt aus, was in PROJECTS unter "pay" steht, und gibt den Text dazu zurück.
## pay: geld, wissen, teil (die günstigste offene Teileforschung geschenkt), leute (so viele kommen am Montag dazu).
func finish(c, what: String) -> String:
	var pay: Dictionary = projects[what].get("pay", {})
	var got: Array = []
	if pay.has("geld"):
		c.team.add_money(pay["geld"])
		got.append("+%d €" % pay["geld"])
	if pay.has("wissen"):
		c.team.wissen += pay["wissen"]
		got.append("+%d Wissen" % pay["wissen"])
	var text := ", ".join(got)
	if pay.has("teil"):
		var open := Parts.RESEARCH.filter(func(r: Dictionary) -> bool: return r.get("part", false) and c.team.level(r["id"]) == 0)
		open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["costs"][0][0] < b["costs"][0][0])
		if not open.is_empty():
			c.team.levels[open[0]["id"]] = 1
			text += " und %s geschenkt" % open[0]["name"]
	if pay.has("leute"):
		c.team.crew.hires += pay["leute"]
		text += ", und am Montag kommt jemand dazu"
	return text


## Für die Bilanz nach Woche 12: [Zahlen, der schönste Satz]. [] heißt: Hier ist nichts passiert.
func summary() -> Array:
	var many := built().filter(func(m: Dictionary) -> bool: return m["type"] != "kern").size()
	if many == 0 and finished.is_empty():
		return []
	var titles: Array[String] = []
	for f in finished:
		if not projects[f[0]]["title"] in titles:
			titles.append(projects[f[0]]["title"])
	var best := ""
	if not titles.is_empty():
		best = "Fertig: %s" % ", ".join(titles)
	elif not project.is_empty():
		best = "Angefangen: %s" % projects[project["kind"]]["title"]
	return ["%d Modul%s, %d Projekt%s" % [many, "" if many == 1 else "e", finished.size(), "" if finished.size() == 1 else "e"], best]


## Was dieses Projekt zum Sternenschiff beiträgt: rumpf, antrieb, energie, passagiere oder geld -> Wert. Nur was fertig ist, zählt.
func ship_part(_c) -> Dictionary:
	return {}


# --- Module als Fracht ------------------------------------------------------------------

## Preis eines Moduls. Der Ersatz für ein verlorenes kostet die Hälfte.
func price(uid: String) -> int:
	if gifts > 0:
		return 0
	var m := find(uid)
	return int(types[m["type"]]["cost"] * (0.5 if m["again"] else 1.0))


## So viele Bauteile vom Mond ersetzen Geld und Flug: Das Modul entsteht gleich an seinem Platz.
func parts_price(uid: String, fine := false) -> int:
	return maxi(1, ceili(types[find(uid)["type"]]["cost"] / 100.0) - int(fine))


## Trägt ein fertiges Modul in den Teilekatalog ein, damit es in Baupläne passt.
func register(m: Dictionary) -> void:
	var t: Dictionary = types[m["type"]]
	Parts.special[m["uid"]] = {"name": m["name"], "kind": "payload", "base": "modul", "module": m["type"], "color": m["color"], "mass": t["mass"], "place": prefix, "h": 2.2, "w": 1.7}


func ready_modules() -> Array:
	return modules.filter(func(m: Dictionary) -> bool: return m["state"] == "bereit").map(func(m: Dictionary) -> String: return m["uid"])


func is_ready(uid: String) -> bool:
	return uid.begins_with(prefix) and find(uid).get("state", "") == "bereit"


## Nächstes eingezeichnetes Modul, das eine Frachtlinie bringen könnte. "" wenn keins erreichbar ist.
func next_for_line() -> String:
	for m in modules:
		if m["state"] in ["plan", "bereit"] and approach(m["uid"]) >= 0:
			return m["uid"]
	return ""


## Speichert, was jedes Projekt hat. Eigene Werte hängt eine Projektdatei an und liest sie mit einem Vorgabewert zurück,
## siehe moonbase.gd. JSON kennt nur Kommazahlen, ganze Zahlen brauchen beim Laden int().
func to_dict() -> Dictionary:
	return {"modules": modules, "count": count, "project": project, "finished": finished, "manual": manual, "lines": lines, "phase": phase,
		"picked": picked, "kind": kind, "dilemma": dilemma_state, "gifts": gifts}


func from_dict(d: Dictionary) -> void:
	if not d.has("modules"):
		return
	modules = d["modules"]
	for m in modules:
		for k in ["x", "y", "color", "by", "side"]:
			m[k] = int(m[k])
		if m["state"] == "bereit":
			register(m)
	count = int(d["count"])
	project = d["project"]
	for k in ["lead", "week"]:
		if project.has(k):
			project[k] = int(project[k])
	finished = d["finished"].map(func(f: Array) -> Array: return [f[0], int(f[1])])
	manual = int(d["manual"])
	lines = int(d["lines"])
	phase = float(d.get("phase", 0.0))
	picked = d.get("picked", false)
	kind = d.get("kind", "")
	dilemma_state = d.get("dilemma", "")
	gifts = int(d.get("gifts", 0))
