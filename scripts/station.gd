extends RefCounted
## Die Station des Teams: Module auf einem Raster, was sie leisten, und das laufende Bauprojekt.
##
## Drei Regeln bestimmen, was ein Grundriss taugt:
## Strom: jedes Modul braucht welchen, Solar liefert nur mit freiem Platz daneben.
## Nachbarn: Dock und Werk sind laut und stören Labor und Wohnen, manche Nachbarn helfen einander.
## Gleichgewicht: Liegt der Schwerpunkt neben dem Kern, dreht sich die Station, und das Andocken wird schwerer.
##
## Zustände eines Moduls: "plan" (nur eingezeichnet), "bereit" (gebaut, liegt in der Werkstatt), "gebaut" (angedockt).

const Parts = preload("res://scripts/parts.gd")
const Crew = preload("res://scripts/crew.gd")

const COLS := 7
const ROWS := 5
const CORE := Vector2i(3, 2)
const CELL := 6.0                   # Kantenlänge eines Moduls in Metern
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const DIR_NAMES: Array[String] = ["rechts", "unten", "links", "oben"]

## need = Strombedarf, base = Ertrag je Woche bei voller Leistung, job = braucht jemanden, der dort arbeitet.
const TYPES := {
	"kern": {"name": "Kern", "mass": 1.5, "cost": 0, "need": 0, "desc": "Mitte der Station: 2 Strom, 2 Plätze, 1 Dock."},
	"dock": {"name": "Dock", "mass": 0.5, "cost": 250, "need": 1, "desc": "Platz für eine Frachtlinie. Laut: stört Labor und Wohnen daneben."},
	"solar": {"name": "Solar", "mass": 0.4, "cost": 200, "need": 0, "desc": "2 Strom je freiem Feld daneben, höchstens 4."},
	"wohnen": {"name": "Wohnen", "mass": 0.7, "cost": 300, "need": 1, "desc": "2 Plätze. Mit Garten daneben 3, neben Lärm nur 1."},
	"labor": {"name": "Labor", "mass": 0.7, "cost": 350, "need": 2, "job": true, "wissen": 12, "desc": "12 Wissen je Woche. Will Ruhe."},
	"werk": {"name": "Werk", "mass": 0.9, "cost": 400, "need": 2, "job": true, "geld": 180, "desc": "180 € je Woche, mit Tank daneben 25 % mehr. Laut."},
	"tank": {"name": "Tank", "mass": 0.6, "cost": 300, "need": 1, "fuel": 0.5, "desc": "Füllt beim Ankommen die halbe Stufe auf, neben einem Dock drei Viertel."},
	"garten": {"name": "Garten", "mass": 0.6, "cost": 250, "need": 1, "job": true, "geld": 60, "desc": "60 € je Woche. Wohnen daneben bekommt einen Platz mehr."},
	"sternwarte": {"name": "Sternwarte", "mass": 1.0, "cost": 600, "need": 2, "job": true, "wissen": 22, "only": "forschung", "desc": "22 Wissen je Woche. Will Ruhe. Nur beim Projekt Forschung."},
	"raffinerie": {"name": "Raffinerie", "mass": 1.1, "cost": 600, "need": 2, "job": true, "geld": 260, "fuel": 0.5, "only": "industrie", "desc": "260 € je Woche und eine halbe Tankfüllung. Laut. Nur beim Projekt Industrie."},
	"kuppel": {"name": "Kuppel", "mass": 0.9, "cost": 600, "need": 1, "job": true, "geld": 200, "seats": 1, "only": "menschen", "desc": "200 € je Woche von Gästen und 1 Platz. Nur beim Projekt Menschen."},
}
const ORDER: Array[String] = ["solar", "wohnen", "labor", "dock", "werk", "tank", "garten", "sternwarte", "raffinerie", "kuppel"]
const LOUD := ["dock", "werk", "raffinerie"]
const QUIET := ["labor", "sternwarte", "wohnen"]
## Gute Nachbarn: Modul -> [wer daneben hilft, Faktor]. Wohnen und Tank rechnen eigens.
const FRIENDS := {"werk": ["tank", 1.25]}
const NOISE := 0.25                 # so viel Ertrag kostet jeder laute Nachbar
const ALONE := 0.4                  # Ertrag, wenn niemand dort arbeitet
const CALM := 0.35                  # so weit darf der Schwerpunkt neben dem Kern liegen, in Feldern
const SPIN := 1.0                   # Grad je Sekunde für jedes Feld darüber
const SPIN_MAX := 1.5

## Bauprojekte: was die Station können muss, nicht wie sie aussieht. extra kommt je schon fertigem Projekt derselben Art dazu.
const PROJECTS := {
	"forschung": {"name": "Forschung", "title": "Forschungsstation", "special": "sternwarte", "goal": {"platz": 4, "docks": 2, "wissen": 40}, "extra": {"platz": 2, "wissen": 30},
		"desc": "Labore und eine Sternwarte.", "reward": "Zum Abschluss: 60 Wissen, und die günstigste offene Teileforschung geschenkt"},
	"industrie": {"name": "Industrie", "title": "Tankstelle", "special": "raffinerie", "goal": {"docks": 3, "tank": 100, "geld": 400}, "extra": {"docks": 1, "geld": 300},
		"desc": "Werk und Tanks. Raketen kommen leer an und fliegen voll weiter.", "reward": "Zum Abschluss: 2500 €"},
	"menschen": {"name": "Menschen", "title": "Wohnstation", "special": "kuppel", "goal": {"platz": 8, "docks": 2, "geld": 200}, "extra": {"platz": 4, "geld": 100},
		"desc": "Viel Platz, ein Garten und eine Aussichtskuppel.", "reward": "Zum Abschluss: noch jemand für eure Besatzung und 800 €"},
}
const KINDS: Array[String] = ["forschung", "industrie", "menschen"]
const GOAL_NAMES := {"platz": "Plätze", "docks": "Docks", "wissen": "Wissen je Woche", "geld": "€ je Woche", "tank": " % Tankfüllung", "ketten": "Produktionsketten", "waren": "Waren je Woche", "strom": "Strom reicht"}
const COLORS := 6                   # Farben zum Aussuchen, siehe craft.gd

const LINE_AFTER := 2               # so viele Module müsst ihr von Hand bringen, dann gibt es Frachtlinien
const LINE_COST := 250              # je Linie und Woche

var types: Dictionary = TYPES       # die Mondbasis in base.gd baut mit eigenen Arten
var order: Array = ORDER
var loud: Array = LOUD
var projects: Dictionary = PROJECTS
var prefix := "m"                   # Anfang der Kennungen, auf dem Mond "l"
var modules: Array = []
var count := 0                      # vergebene Kennungen
var project := {}                   # {"kind", "lead", "week"}, leer solange keins läuft
var finished: Array = []            # fertige Projekte: [Art, Woche]
var manual := 0                     # von Hand angedockte Module
var lines := 0                      # laufende Frachtlinien
var phase := 0.0                    # Lage zur Weltzeit 0 in Grad, damit die Station beim Umbau nicht springt


func _init() -> void:
	modules = [{"uid": "kern", "type": "kern", "x": CORE.x, "y": CORE.y, "name": "Kern", "color": 0, "state": "gebaut", "by": -1, "side": -1, "again": false}]


# --- Raster --------------------------------------------------------------------

## Feld des Kerns.
func core() -> Vector2i:
	return CORE


static func cell(m: Dictionary) -> Vector2i:
	return Vector2i(m["x"], m["y"])


static func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS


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
	if uid == "kern":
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


# --- Anfliegen ---------------------------------------------------------------------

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
	var plain: bool = crew is Dictionary
	var out := {"strom": 2, "bedarf": 0, "platz": 0, "docks": 0, "wissen": 0.0, "geld": 0.0, "tank": 0, "spin": 0.0, "yield": {}, "dark": [], "notes": {}}
	var room := "" if plain else room_of(list, staff, "emeka")
	var power := {}
	for m in list:
		var need: int = types[m["type"]]["need"]
		if not plain and staff.has(m["uid"]):
			need = maxi(0, need - crew.count_pick(staff[m["uid"]], "modul", "spar"))
		power[m["uid"]] = need
		out["bedarf"] += need
		if m["type"] == "solar":
			var free := DIRS.filter(func(d: Vector2i) -> bool: return find_at(list, cell(m) + d).is_empty()).size()
			out["strom"] += mini(4, free * 2)
			if free < 2:
				out["notes"][m["uid"]] = ["Zugebaut: liefert nur %d Strom" % (free * 2)]
	# Reicht der Strom nicht, bleiben die zuletzt eingezeichneten Module dunkel.
	var left: int = out["strom"]
	for m in list:
		if power[m["uid"]] > left:
			out["dark"].append(m["uid"])
		else:
			left -= power[m["uid"]]
	var weight := 0.0
	var pull := Vector2.ZERO
	for m in list:
		var t: Dictionary = types[m["type"]]
		weight += t["mass"]
		pull += Vector2(cell(m) - core()) * t["mass"]
		var uid: String = m["uid"]
		var notes: Array = out["notes"].get(uid, [])
		out["notes"][uid] = notes
		if uid in out["dark"]:
			notes.append("Kein Strom")
			out["yield"][uid] = 0.0
			continue
		var around: Array = DIRS.map(func(d: Vector2i) -> Dictionary: return find_at(list, cell(m) + d)).filter(func(o: Dictionary) -> bool: return not o.is_empty())
		var noise: Array = around.filter(func(o: Dictionary) -> bool: return o["type"] in loud or o["uid"] == room)
		var f := 1.0
		if m["type"] in QUIET and not noise.is_empty():
			f -= NOISE * noise.size()
			for o in noise:
				notes.append("Lärm von nebenan: %s" % ("Emeka schnarcht" if o["uid"] == room else o["name"]))
		if FRIENDS.has(m["type"]) and around.any(func(o: Dictionary) -> bool: return o["type"] == FRIENDS[m["type"]][0]):
			f *= FRIENDS[m["type"]][1]
			notes.append("%s daneben hilft" % types[FRIENDS[m["type"]][0]]["name"])
		if t.has("job") and not plain:
			f *= crew.output(m, around, staff, notes)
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
				if around.any(func(o: Dictionary) -> bool: return o["type"] == "garten"):
					beds += 1
					notes.append("Garten daneben: ein Platz mehr")
				if not noise.is_empty():
					beds -= 1
				out["platz"] += beds
			"tank":
				var by_dock := around.any(func(o: Dictionary) -> bool: return o["type"] == "dock")
				out["tank"] += 75 if by_dock else 50
				if by_dock:
					notes.append("Dock daneben: füllt mehr")
		if m["type"] != "tank":
			out["tank"] += int(t.get("fuel", 0.0) * 100.0)
		out["platz"] += t.get("seats", 0)
	out["tank"] = mini(100, out["tank"])
	out["wissen"] = roundi(out["wissen"])
	out["geld"] = roundi(out["geld"])
	var off := pull / maxf(weight, 0.1)
	out["off"] = off
	if off.length() > CALM:
		out["spin"] = minf(SPIN_MAX, (off.length() - CALM) * SPIN + 0.2) * (-1.0 if off.x > 0.0 or off.x == 0.0 and off.y > 0.0 else 1.0)
	return out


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


# --- Module als Fracht ------------------------------------------------------------------

func price(uid: String) -> int:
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


func to_dict() -> Dictionary:
	return {"modules": modules, "count": count, "project": project, "finished": finished, "manual": manual, "lines": lines, "phase": phase}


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
